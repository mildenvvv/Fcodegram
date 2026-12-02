#include "fcodegram/fcodegram_desktop.h"

#include "ayu/ayu_settings.h"
#include "ayu/features/filters/filters_cache_controller.h"
#include "ayu/utils/telegram_helpers.h"
#include "base/unixtime.h"
#include "data/data_channel.h"
#include "data/data_chat.h"
#include "data/data_peer.h"
#include "data/data_session.h"
#include "data/data_user.h"
#include "history/history.h"
#include "history/history_item.h"
#include "history/history_item_components.h"
#include "main/main_session.h"
#include "styles/style_boxes.h"
#include "styles/style_layers.h"
#include "styles/style_menu_icons.h"
#include "styles/style_settings.h"
#include "styles/style_widgets.h"
#include "ui/layers/generic_box.h"
#include "ui/painter.h"
#include "ui/vertical_list.h"
#include "ui/widgets/buttons.h"
#include "ui/widgets/fields/input_field.h"
#include "ui/widgets/labels.h"
#include "ui/widgets/popup_menu.h"
#include "ui/wrap/vertical_layout.h"
#include "window/window_session_controller.h"

#include <QtCore/QDateTime>
#include <QtGui/QClipboard>
#include <QtGui/QCursor>
#include <QtGui/QPainterPath>
#include <QtGui/QPen>
#include <QtWidgets/QApplication>
#include <deque>
#include <mutex>
#include <unordered_map>

namespace Fcodegram {
namespace {

struct MsgKey {
	int64_t dialogId = 0;
	int64_t msgId = 0;
	bool operator==(const MsgKey &o) const = default;
};

struct MsgKeyHash {
	std::size_t operator()(const MsgKey &k) const noexcept {
		return std::hash<int64_t>{}(k.dialogId)
			^ (std::hash<int64_t>{}(k.msgId) << 1);
	}
};

std::mutex gMutex;
std::unordered_map<MsgKey, int64_t, MsgKeyHash> gDeletedAt;
std::deque<DmEditRecord> gDmEdits;
constexpr std::size_t kMaxDmEdits = 300;

QString SortModeLabel(Rules::GiftSortMode mode) {
	switch (mode) {
	case Rules::GiftSortMode::DateDesc: return QString::fromUtf8("Дата ↓");
	case Rules::GiftSortMode::DateAsc: return QString::fromUtf8("Дата ↑");
	case Rules::GiftSortMode::NumberAsc: return QString::fromUtf8("№ ↑");
	case Rules::GiftSortMode::NumberDesc: return QString::fromUtf8("№ ↓");
	case Rules::GiftSortMode::PriceDesc: return QString::fromUtf8("Цена/Редк.");
	case Rules::GiftSortMode::UniqueFirst: return QString::fromUtf8("NFT сверху");
	case Rules::GiftSortMode::CollectionAsc: return QString::fromUtf8("Коллекция");
	}
	return QString::fromUtf8("Сорт.");
}

} // namespace

Rules::AntiDeleteConfig CurrentAntiDeleteConfig() {
	const auto &s = AyuSettings::getInstance();
	return Rules::AntiDeleteConfig{
		.enabled = s.saveDeletedMessages(),
		.saveForBots = s.saveForBots(),
		.saveInChannels = true,
		.groupWindowMinutes = 5,
	};
}

Rules::ChatKind ClassifyPeer(not_null<PeerData*> peer) {
	if (peer->isUser()) {
		return Rules::ChatKind::PrivateDM;
	}
	if (const auto channel = peer->asChannel()) {
		return channel->isBroadcast()
			? Rules::ChatKind::Channel
			: Rules::ChatKind::Group;
	}
	return Rules::ChatKind::Group;
}

bool IsMessageSavable(not_null<HistoryItem*> item) {
	const auto peer = item->history()->peer;
	const auto kind = ClassifyPeer(peer);
	const auto user = peer->asUser();
	const auto isBot = (user && user->isBot());
	return Rules::isMessageSavable(
		kind,
		static_cast<int64_t>(item->date()),
		static_cast<int64_t>(base::unixtime::now()),
		isBot,
		CurrentAntiDeleteConfig());
}

bool ShouldKeepOnFirstLocalDelete(
		not_null<HistoryItem*> item,
		bool revoke) {
	const auto kind = ClassifyPeer(item->history()->peer);
	return Rules::shouldKeepOnFirstLocalDelete(
		kind,
		item->out(),
		item->isDeleted(),
		revoke,
		CurrentAntiDeleteConfig());
}

void RecordDeletedTime(not_null<HistoryItem*> item) {
	const auto key = MsgKey{
		.dialogId = getDialogIdFromPeer(item->history()->peer),
		.msgId = item->id.bare,
	};
	std::lock_guard lock(gMutex);
	if (!gDeletedAt.contains(key)) {
		gDeletedAt.emplace(key, static_cast<int64_t>(base::unixtime::now()));
	}
}

int64_t DeletedTime(not_null<const HistoryItem*> item) {
	const auto key = MsgKey{
		.dialogId = getDialogIdFromPeer(item->history()->peer),
		.msgId = item->id.bare,
	};
	std::lock_guard lock(gMutex);
	const auto it = gDeletedAt.find(key);
	return (it != gDeletedAt.end()) ? it->second : 0;
}

void ForgetDeletedTime(not_null<const HistoryItem*> item) {
	const auto key = MsgKey{
		.dialogId = getDialogIdFromPeer(item->history()->peer),
		.msgId = item->id.bare,
	};
	std::lock_guard lock(gMutex);
	gDeletedAt.erase(key);
}

QString FormatDeletedTooltip(not_null<const HistoryItem*> item) {
	const auto ts = DeletedTime(item);
	return QString::fromStdString(Rules::formatDeletedTooltipUtf8(ts));
}

void RecordDmEdit(not_null<HistoryItem*> item, const QString &oldText) {
	if (!item->history()->peer->isUser() || oldText.trimmed().isEmpty()) {
		return;
	}
	DmEditRecord rec;
	rec.dialogId = getDialogIdFromPeer(item->history()->peer);
	rec.messageId = item->id.bare;
	rec.peerName = item->history()->peer->name();
	rec.oldText = oldText;
	rec.newText = item->originalText().text;
	rec.editedAt = static_cast<int64_t>(base::unixtime::now());
	std::lock_guard lock(gMutex);
	gDmEdits.push_front(std::move(rec));
	while (gDmEdits.size() > kMaxDmEdits) {
		gDmEdits.pop_back();
	}
}

std::vector<DmEditRecord> RecentDmEdits() {
	std::lock_guard lock(gMutex);
	return { gDmEdits.begin(), gDmEdits.end() };
}

void ClearDmEdits() {
	std::lock_guard lock(gMutex);
	gDmEdits.clear();
}

bool IsPeerShadowBanned(PeerData *peer) {
	if (!peer) {
		return false;
	}
	if (const auto user = peer->asUser(); user && user->isSelf()) {
		return false;
	}
	return AyuSettings::getInstance().isShadowBanned(getDialogIdFromPeer(peer));
}

bool IsItemShadowBanned(not_null<const HistoryItem*> item) {
	if (IsPeerShadowBanned(item->history()->peer)) {
		return true;
	}
	if (IsPeerShadowBanned(item->from())) {
		return true;
	}
	if (const auto fwd = item->Get<HistoryMessageForwarded>()) {
		if (IsPeerShadowBanned(fwd->originalSender)) {
			return true;
		}
	}
	if (const auto reply = item->Get<HistoryMessageReply>()) {
		if (const auto replyMsg = item->history()->owner().message(
				reply->externalPeerId()
					? reply->externalPeerId()
					: item->history()->peer->id,
				reply->messageId())) {
			if (IsPeerShadowBanned(replyMsg->from())) {
				return true;
			}
		}
	}
	return false;
}

void ToggleShadowBan(not_null<PeerData*> peer) {
	if (const auto user = peer->asUser(); user && user->isSelf()) {
		return;
	}
	const auto realId = getDialogIdFromPeer(peer);
	auto &settings = AyuSettings::getInstance();
	if (settings.isShadowBanned(realId)) {
		settings.removeShadowBan(realId);
	} else {
		settings.addShadowBan(realId);
	}
	if (const auto history = peer->owner().historyLoaded(peer)) {
		history->updateChatListExistence();
	}
	FiltersCacheController::rebuildCache();
	FiltersCacheController::fireUpdate();
}

void AddShadowBanMessageAction(
		not_null<Ui::PopupMenu*> menu,
		not_null<HistoryItem*> item) {
	const auto author = item->from();
	if (!(author->isUser() || author->isBroadcast())) {
		return;
	}
	if (const auto user = author->asUser(); user && user->isSelf()) {
		return;
	}
	const auto banned = IsPeerShadowBanned(author);
	menu->addAction(
		banned
			? QString::fromUtf8("Убрать из Shadow Ban")
			: QString::fromUtf8("Shadow Ban пользователя"),
		[=] { ToggleShadowBan(author); },
		banned ? &st::menuIconShowInChat : &st::menuIconStealth);
}

void AddCopyPlainTextAction(
		not_null<Ui::PopupMenu*> menu,
		not_null<HistoryItem*> item) {
	const auto plain = item->originalText().text;
	if (plain.isEmpty()) {
		return;
	}
	menu->addAction(
		QString::fromUtf8("Копировать без форматирования"),
		[plain] {
			if (auto *cb = QApplication::clipboard()) {
				cb->setText(plain);
			}
		},
		&st::menuIconCopy);
}

void AddCopyNftSlugAction(
		not_null<Ui::PopupMenu*> menu,
		not_null<HistoryItem*> item) {
	const auto slug = Rules::extractNftSlug(
		item->originalText().text.toStdString());
	if (slug.empty()) {
		return;
	}
	const auto qSlug = QString::fromStdString(slug);
	menu->addAction(
		QString::fromUtf8("Копировать NFT slug (%1)").arg(qSlug),
		[qSlug] {
			if (auto *cb = QApplication::clipboard()) {
				cb->setText(qSlug);
			}
		},
		&st::menuIconCopy);
}

void ShowDmEditsHistoryBox(not_null<Window::SessionController*> controller) {
	controller->show(Box([=](not_null<Ui::GenericBox*> box) {
		box->setTitle(rpl::single(QString::fromUtf8("Последние изменения (ЛС)")));
		const auto records = RecentDmEdits();
		if (records.empty()) {
			box->addRow(object_ptr<Ui::FlatLabel>(
				box,
				rpl::single(QString::fromUtf8("Пока нет зафиксированных правок в личных чатах.")),
				st::boxLabel));
		} else {
			for (const auto &rec : records) {
				const auto dt = QDateTime::fromSecsSinceEpoch(rec.editedAt)
					.toString(QStringLiteral("dd.MM HH:mm:ss"));
				const auto summary = QString::fromUtf8("%1 · %2\nБыло: %3")
					.arg(rec.peerName, dt, rec.oldText);
				box->addRow(object_ptr<Ui::FlatLabel>(
					box,
					rpl::single(summary),
					st::boxLabel));
				Ui::AddSkip(box->verticalLayout());
			}
			box->addLeftButton(
				rpl::single(QString::fromUtf8("Очистить")),
				[=] {
					ClearDmEdits();
					box->closeBox();
				});
		}
		box->addButton(
			rpl::single(QString::fromUtf8("Закрыть")),
			[=] { box->closeBox(); });
	}));
}

GiftsFilterHeader::GiftsFilterHeader(
		QWidget *parent,
		std::function<void(const State&)> onChange)
	: Ui::RpWidget(parent)
	, _onChange(std::move(onChange)) {
	_search = Ui::CreateChild<Ui::InputField>(
		this,
		st::defaultInputField,
		rpl::single(QString::fromUtf8("Поиск подарков (#номер, модель, фон...)")));
	_search->changes() | rpl::on_next([=] {
		_state.query = _search->getLastText();
		notifyChanged();
	}, lifetime());

	_sortBtn = Ui::CreateChild<Ui::RoundButton>(
		this,
		rpl::single(SortModeLabel(_state.sort)),
		st::defaultBoxButton);
	_sortBtn->setClickedCallback([=] { showSortMenu(); });

	_allBtn = Ui::CreateChild<Ui::RoundButton>(
		this,
		rpl::single(QString::fromUtf8("Все")),
		st::defaultBoxButton);
	_allBtn->setClickedCallback([=] {
		_state.filter = Rules::GiftTypeFilter::All;
		updateButtonLabels();
		notifyChanged();
	});

	_nftBtn = Ui::CreateChild<Ui::RoundButton>(
		this,
		rpl::single(QString::fromUtf8("NFT")),
		st::defaultBoxButton);
	_nftBtn->setClickedCallback([=] {
		_state.filter = Rules::GiftTypeFilter::CollectiblesOnly;
		updateButtonLabels();
		notifyChanged();
	});

	_regBtn = Ui::CreateChild<Ui::RoundButton>(
		this,
		rpl::single(QString::fromUtf8("Обычные")),
		st::defaultBoxButton);
	_regBtn->setClickedCallback([=] {
		_state.filter = Rules::GiftTypeFilter::RegularOnly;
		updateButtonLabels();
		notifyChanged();
	});

	updateButtonLabels();
}

void GiftsFilterHeader::setCounts(int total, int shown, int nftCount) {
	_total = total;
	_shown = shown;
	_nftCount = nftCount;
	updateButtonLabels();
}

void GiftsFilterHeader::updateButtonLabels() {
	const auto mark = [](bool active, const QString &label) {
		return active ? (QString::fromUtf8("● ") + label) : label;
	};
	_sortBtn->setText(rpl::single(SortModeLabel(_state.sort)));
	_allBtn->setText(rpl::single(mark(
		_state.filter == Rules::GiftTypeFilter::All,
		QString::fromUtf8("Все (%1)").arg(_total))));
	_nftBtn->setText(rpl::single(mark(
		_state.filter == Rules::GiftTypeFilter::CollectiblesOnly,
		QString::fromUtf8("NFT (%1)").arg(_nftCount))));
	_regBtn->setText(rpl::single(mark(
		_state.filter == Rules::GiftTypeFilter::RegularOnly,
		QString::fromUtf8("Обычные (%1)").arg(std::max(0, _total - _nftCount)))));
}

void GiftsFilterHeader::showSortMenu() {
	auto *menu = new Ui::PopupMenu(this, st::popupMenuWithIcons);
	menu->setAttribute(Qt::WA_DeleteOnClose);
	const std::pair<Rules::GiftSortMode, QString> modes[] = {
		{ Rules::GiftSortMode::DateDesc, QString::fromUtf8("Сначала новые") },
		{ Rules::GiftSortMode::DateAsc, QString::fromUtf8("Сначала старые") },
		{ Rules::GiftSortMode::NumberAsc, QString::fromUtf8("По номеру # (меньше → больше)") },
		{ Rules::GiftSortMode::NumberDesc, QString::fromUtf8("По номеру # (больше → меньше)") },
		{ Rules::GiftSortMode::PriceDesc, QString::fromUtf8("По цене / редкости") },
		{ Rules::GiftSortMode::UniqueFirst, QString::fromUtf8("Сначала коллекционные (NFT)") },
		{ Rules::GiftSortMode::CollectionAsc, QString::fromUtf8("По коллекции (А–Я)") },
	};
	for (const auto &[mode, label] : modes) {
		menu->addAction(label, [=] {
			_state.sort = mode;
			updateButtonLabels();
			notifyChanged();
		});
	}
	menu->popup(QCursor::pos());
}

void GiftsFilterHeader::notifyChanged() {
	if (_onChange) {
		_onChange(_state);
	}
}

int GiftsFilterHeader::resizeGetHeight(int newWidth) {
	const int pad = 10;
	const int gap = 8;
	const int sortW = 104;
	const int innerW = std::max(120, newWidth - pad * 2);
	const int searchW = std::max(80, innerW - sortW - gap);

	_search->resizeToWidth(searchW);
	_search->moveToLeft(pad, pad);

	_sortBtn->resizeToWidth(sortW);
	_sortBtn->moveToLeft(pad + searchW + gap, pad + 2);

	const int row2Y = pad + std::max(_search->height(), _sortBtn->height()) + gap;
	const int pillW = std::max(60, (innerW - gap * 2) / 3);
	_allBtn->resizeToWidth(pillW);
	_allBtn->moveToLeft(pad, row2Y);
	_nftBtn->resizeToWidth(pillW);
	_nftBtn->moveToLeft(pad + pillW + gap, row2Y);
	_regBtn->resizeToWidth(pillW);
	_regBtn->moveToLeft(pad + (pillW + gap) * 2, row2Y);

	return row2Y + _allBtn->height() + pad;
}

void GiftsFilterHeader::paintEvent(QPaintEvent *e) {
	Painter p(this);
	auto hq = PainterHighQualityEnabler(p);
	QPainterPath path;
	path.addRoundedRect(rect().adjusted(4, 2, -4, -2), 14, 14);
	QColor glassBg = st::windowBgOver->c;
	glassBg.setAlpha(215);
	p.fillPath(path, glassBg);
	QColor border = st::windowSubTextFg->c;
	border.setAlpha(45);
	p.setPen(QPen(border, 1));
	p.drawPath(path);
}

} // namespace Fcodegram
