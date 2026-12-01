#include "../fcodegram/fcodegram_rules.h"

#include <cassert>
#include <iostream>

using namespace Fcodegram::Rules;

int main() {
	AntiDeleteConfig cfg;
	cfg.enabled = true;
	cfg.saveForBots = false;
	cfg.saveInChannels = true;
	cfg.groupWindowMinutes = 5;

	const int64_t now = 1700000000;

	// 1. DMs: save ALL messages regardless of age
	assert(isMessageSavable(ChatKind::PrivateDM, now - 86400 * 30, now, false, cfg));
	assert(!isMessageSavable(ChatKind::PrivateDM, now - 10, now, true, cfg));

	// 2. Groups: save strictly within 5 minutes (300s)
	assert(isMessageSavable(ChatKind::Group, now - 299, now, false, cfg));
	assert(isMessageSavable(ChatKind::Group, now - 300, now, false, cfg));
	assert(!isMessageSavable(ChatKind::Group, now - 301, now, false, cfg));
	assert(!isMessageSavable(ChatKind::Group, now - 3600, now, false, cfg));

	// 3. Channels: save when enabled
	assert(isMessageSavable(ChatKind::Channel, now - 86400, now, false, cfg));
	cfg.saveInChannels = false;
	assert(!isMessageSavable(ChatKind::Channel, now - 10, now, false, cfg));
	cfg.saveInChannels = true;

	// 4. Two-step own message deletion
	// 1st delete of own message with revoke -> keep marked locally
	assert(shouldKeepOnFirstLocalDelete(ChatKind::PrivateDM, true, false, true, cfg));
	// 2nd delete when alreadyDeleted -> remove permanently
	assert(!shouldKeepOnFirstLocalDelete(ChatKind::PrivateDM, true, true, true, cfg));
	// Delete only for self (revoke=false) -> remove locally
	assert(!shouldKeepOnFirstLocalDelete(ChatKind::PrivateDM, true, false, false, cfg));
	// Group own delete -> remove directly
	assert(!shouldKeepOnFirstLocalDelete(ChatKind::Group, true, false, true, cfg));

	// 5. Tooltip formatting
	const auto tip = formatDeletedTooltipUtf8(now);
	assert(tip.find("Удалено в ") == 0);
	assert(tip.find(':') != std::string::npos);

	// 6. Gifts filter + sort engine
	std::vector<GiftItemView> gifts = {
		{1, 0, "Plush Pepe", "PlushPepe-42", 42, 1000, 50000, 5, true, "Cozy", "Midnight", "Star", "Pepe"},
		{2, 1, "Vintage Cigar", "VintageCigar-7", 7, 2000, 12000, 20, true, "Gold", "Ruby", "Crown", "Cigar"},
		{3, 2, "Birthday Cake", "", 0, 3000, 50, 0, false, "", "", "", ""},
	};

	auto nftOnly = filterAndSortGifts(gifts, "", GiftSortMode::NumberAsc, GiftTypeFilter::CollectiblesOnly);
	assert(nftOnly.size() == 2);
	assert(nftOnly[0] == 1); // #7
	assert(nftOnly[1] == 0); // #42

	auto searchModel = filterAndSortGifts(gifts, "midnight", GiftSortMode::DateDesc, GiftTypeFilter::All);
	assert(searchModel.size() == 1 && searchModel[0] == 0);

	auto searchNum = filterAndSortGifts(gifts, "#7", GiftSortMode::DateDesc, GiftTypeFilter::All);
	assert(searchNum.size() == 1 && searchNum[0] == 1);

	auto uniqueFirst = filterAndSortGifts(gifts, "", GiftSortMode::UniqueFirst, GiftTypeFilter::All);
	assert(uniqueFirst.size() == 3);
	assert(uniqueFirst[0] == 1); // newest unique
	assert(uniqueFirst[1] == 0); // older unique
	assert(uniqueFirst[2] == 2); // regular

	auto regularOnly = filterAndSortGifts(gifts, "", GiftSortMode::DateDesc, GiftTypeFilter::RegularOnly);
	assert(regularOnly.size() == 1 && regularOnly[0] == 2);

	// 7. NFT slug extraction
	assert(extractNftSlug("Check https://t.me/nft/PlushPepe-42 now!") == "PlushPepe-42");
	assert(extractNftSlug("t.me/nft/LolPop-1024") == "LolPop-1024");
	assert(extractNftSlug("hello world").empty());

	std::cout << "ALL_FCODEGRAM_RULES_TESTS_PASSED\n";
	return 0;
}
