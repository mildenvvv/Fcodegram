#pragma once

#include "fcodegram/fcodegram_rules.h"
#include "ui/rp_widget.h"

#include <QString>
#include <cstdint>
#include <functional>
#include <vector>

class HistoryItem;
class PeerData;

namespace Main {
class Session;
} // namespace Main

namespace Ui {
class GenericBox;
class InputField;
class PopupMenu;
class RoundButton;
} // namespace Ui

namespace Window {
class SessionController;
} // namespace Window

namespace Fcodegram {

struct DmEditRecord {
	int64_t dialogId = 0;
	int64_t messageId = 0;
	QString peerName;
	QString oldText;
	QString newText;
	int64_t editedAt = 0;
};

[[nodiscard]] Rules::AntiDeleteConfig CurrentAntiDeleteConfig();
[[nodiscard]] Rules::ChatKind ClassifyPeer(not_null<PeerData*> peer);
[[nodiscard]] bool IsMessageSavable(not_null<HistoryItem*> item);
[[nodiscard]] bool ShouldKeepOnFirstLocalDelete(
	not_null<HistoryItem*> item,
	bool revoke);

void RecordDeletedTime(not_null<HistoryItem*> item);
[[nodiscard]] int64_t DeletedTime(not_null<const HistoryItem*> item);
void ForgetDeletedTime(not_null<const HistoryItem*> item);
[[nodiscard]] QString FormatDeletedTooltip(not_null<const HistoryItem*> item);

void RecordDmEdit(not_null<HistoryItem*> item, const QString &oldText);
[[nodiscard]] std::vector<DmEditRecord> RecentDmEdits();
void ClearDmEdits();

[[nodiscard]] bool IsPeerShadowBanned(PeerData *peer);
[[nodiscard]] bool IsItemShadowBanned(not_null<const HistoryItem*> item);
void ToggleShadowBan(not_null<PeerData*> peer);

void AddShadowBanMessageAction(
	not_null<Ui::PopupMenu*> menu,
	not_null<HistoryItem*> item);
void AddCopyPlainTextAction(
	not_null<Ui::PopupMenu*> menu,
	not_null<HistoryItem*> item);
void AddCopyNftSlugAction(
	not_null<Ui::PopupMenu*> menu,
	not_null<HistoryItem*> item);

void ShowDmEditsHistoryBox(
	not_null<Window::SessionController*> controller);

class GiftsFilterHeader final : public Ui::RpWidget {
public:
	struct State {
		QString query;
		Rules::GiftSortMode sort = Rules::GiftSortMode::DateDesc;
		Rules::GiftTypeFilter filter = Rules::GiftTypeFilter::All;
	};

	GiftsFilterHeader(
		QWidget *parent,
		std::function<void(const State&)> onChange);

	void setCounts(int total, int shown, int nftCount);
	[[nodiscard]] const State &state() const { return _state; }

protected:
	int resizeGetHeight(int newWidth) override;
	void paintEvent(QPaintEvent *e) override;

private:
	void notifyChanged();
	void updateButtonLabels();
	void showSortMenu();

	State _state;
	std::function<void(const State&)> _onChange;
	Ui::InputField *_search = nullptr;
	Ui::RoundButton *_sortBtn = nullptr;
	Ui::RoundButton *_allBtn = nullptr;
	Ui::RoundButton *_nftBtn = nullptr;
	Ui::RoundButton *_regBtn = nullptr;
	int _total = 0;
	int _shown = 0;
	int _nftCount = 0;
};

} // namespace Fcodegram
