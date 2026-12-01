#pragma once

#include <algorithm>
#include <cctype>
#include <cstdint>
#include <ctime>
#include <iomanip>
#include <sstream>
#include <string>
#include <unordered_set>
#include <vector>

namespace Fcodegram::Rules {

enum class ChatKind {
	PrivateDM,
	Group,
	Channel,
};

struct AntiDeleteConfig {
	bool enabled = true;
	bool saveForBots = false;
	bool saveInChannels = true;
	int groupWindowMinutes = 5; // 0 = no time limit
};

inline bool isMessageSavable(
		ChatKind kind,
		int64_t messageTimestamp,
		int64_t nowTimestamp,
		bool isBotPeer,
		const AntiDeleteConfig &cfg) {
	if (!cfg.enabled) {
		return false;
	}
	switch (kind) {
	case ChatKind::PrivateDM:
		if (isBotPeer && !cfg.saveForBots) {
			return false;
		}
		// DMs: save ALL deleted messages regardless of count or age.
		return true;
	case ChatKind::Group: {
		if (cfg.groupWindowMinutes <= 0) {
			return true;
		}
		const int64_t ageSeconds = nowTimestamp - messageTimestamp;
		if (ageSeconds < 0) {
			return true;
		}
		return ageSeconds <= static_cast<int64_t>(cfg.groupWindowMinutes) * 60;
	}
	case ChatKind::Channel:
		return cfg.saveInChannels;
	}
	return false;
}

// Two-step own message deletion:
// - 1st delete of an own message in DM with revoke=true: deletes for the peer
//   on the server, keeps it marked locally with broom icon.
// - 2nd delete when alreadyDeleted==true: permanently deletes locally.
inline bool shouldKeepOnFirstLocalDelete(
		ChatKind kind,
		bool isOwnMessage,
		bool alreadyDeleted,
		bool revokeForEveryone,
		const AntiDeleteConfig &cfg) {
	if (!cfg.enabled || alreadyDeleted) {
		return false;
	}
	return (kind == ChatKind::PrivateDM) && isOwnMessage && revokeForEveryone;
}

inline std::string formatDeletedTooltipUtf8(int64_t deletedAtUnix) {
	if (deletedAtUnix <= 0) {
		return "Удалено";
	}
	std::time_t t = static_cast<std::time_t>(deletedAtUnix);
	std::tm localTm{};
#if defined(_WIN32)
	localtime_s(&localTm, &t);
#else
	localtime_r(&t, &localTm);
#endif
	std::ostringstream oss;
	oss << "Удалено в "
		<< std::setfill('0')
		<< std::setw(2) << localTm.tm_hour << ':'
		<< std::setw(2) << localTm.tm_min << ':'
		<< std::setw(2) << localTm.tm_sec << " ("
		<< std::setw(2) << localTm.tm_mday << '.'
		<< std::setw(2) << (localTm.tm_mon + 1) << '.'
		<< (localTm.tm_year + 1900) << ')';
	return oss.str();
}

enum class GiftSortMode {
	DateDesc = 0,
	DateAsc,
	NumberAsc,
	NumberDesc,
	PriceDesc,
	UniqueFirst,
	CollectionAsc,
};

enum class GiftTypeFilter {
	All = 0,
	CollectiblesOnly,
	RegularOnly,
};

struct GiftItemView {
	uint64_t id = 0;
	int index = 0;
	std::string title;
	std::string slug;
	int number = 0;
	int64_t date = 0;
	int64_t starsPrice = 0;
	int rarityPermille = 0;
	bool isUnique = false;
	std::string modelName;
	std::string backdropName;
	std::string patternName;
	std::string collectionName;
};

inline std::string toLowerAscii(std::string s) {
	for (auto &ch : s) {
		if (ch >= 'A' && ch <= 'Z') {
			ch = static_cast<char>(ch - 'A' + 'a');
		}
	}
	return s;
}

inline bool giftMatchesQuery(const GiftItemView &g, const std::string &rawQuery) {
	if (rawQuery.empty()) {
		return true;
	}
	std::string q = toLowerAscii(rawQuery);
	// Trim whitespace
	while (!q.empty() && std::isspace(static_cast<unsigned char>(q.front()))) q.erase(q.begin());
	while (!q.empty() && std::isspace(static_cast<unsigned char>(q.back()))) q.pop_back();
	if (q.empty()) {
		return true;
	}
	const std::string numStr = "#" + std::to_string(g.number);
	const std::string plainNum = std::to_string(g.number);
	auto contains = [&](const std::string &hay) {
		return toLowerAscii(hay).find(q) != std::string::npos;
	};
	return contains(g.title)
		|| contains(g.slug)
		|| (g.number > 0 && (contains(numStr) || contains(plainNum)))
		|| contains(g.modelName)
		|| contains(g.backdropName)
		|| contains(g.patternName)
		|| contains(g.collectionName);
}

inline std::vector<int> filterAndSortGifts(
		const std::vector<GiftItemView> &items,
		const std::string &query,
		GiftSortMode sortMode,
		GiftTypeFilter typeFilter) {
	std::vector<int> indices;
	indices.reserve(items.size());
	for (int i = 0; i < static_cast<int>(items.size()); ++i) {
		const auto &g = items[i];
		if (typeFilter == GiftTypeFilter::CollectiblesOnly && !g.isUnique) {
			continue;
		}
		if (typeFilter == GiftTypeFilter::RegularOnly && g.isUnique) {
			continue;
		}
		if (!giftMatchesQuery(g, query)) {
			continue;
		}
		indices.push_back(i);
	}

	std::stable_sort(indices.begin(), indices.end(), [&](int aIdx, int bIdx) {
		const auto &a = items[aIdx];
		const auto &b = items[bIdx];
		switch (sortMode) {
		case GiftSortMode::DateDesc:
			return a.date > b.date;
		case GiftSortMode::DateAsc:
			return a.date < b.date;
		case GiftSortMode::NumberAsc: {
			const int na = a.number > 0 ? a.number : INT32_MAX;
			const int nb = b.number > 0 ? b.number : INT32_MAX;
			return na < nb;
		}
		case GiftSortMode::NumberDesc:
			return a.number > b.number;
		case GiftSortMode::PriceDesc:
			if (a.starsPrice != b.starsPrice) {
				return a.starsPrice > b.starsPrice;
			}
			return a.rarityPermille < b.rarityPermille;
		case GiftSortMode::UniqueFirst:
			if (a.isUnique != b.isUnique) {
				return a.isUnique && !b.isUnique;
			}
			return a.date > b.date;
		case GiftSortMode::CollectionAsc: {
			const auto ca = toLowerAscii(a.collectionName.empty() ? a.title : a.collectionName);
			const auto cb = toLowerAscii(b.collectionName.empty() ? b.title : b.collectionName);
			if (ca != cb) {
				return ca < cb;
			}
			return a.number < b.number;
		}
		}
		return false;
	});
	return indices;
}

inline std::string extractNftSlug(const std::string &text) {
	const std::string marker = "t.me/nft/";
	const std::string lower = toLowerAscii(text);
	const auto pos = lower.find(marker);
	if (pos == std::string::npos) {
		return {};
	}
	std::size_t start = pos + marker.size();
	std::size_t end = start;
	while (end < text.size()) {
		const unsigned char c = static_cast<unsigned char>(text[end]);
		if (std::isalnum(c) || c == '-' || c == '_') {
			++end;
		} else {
			break;
		}
	}
	if (end <= start) {
		return {};
	}
	return text.substr(start, end - start);
}

} // namespace Fcodegram::Rules
