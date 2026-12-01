#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define FC_MAX_SHADOW_BAN_IDS 64

typedef void (*fc_deleted_msg_cb)(int64_t channel_id, int32_t msg_id);
typedef void (*fc_shadow_hit_cb)(int64_t user_id, int32_t msg_id);

typedef struct {
    // Accounts
    bool unlimited_accounts;
    bool always_offline;
    bool no_phone_on_add;
    bool hide_self_phone;
    bool show_profile_id;
    bool show_dc;
    bool profile_mask_enabled;
    char profile_mask_username[64];

    // Shadow Ban (hides user from DMs, groups, channels, and Archive)
    bool shadow_ban_enabled;
    int32_t shadow_ban_count;
    int64_t shadow_ban_ids[FC_MAX_SHADOW_BAN_IDS];

    // Messages
    bool keep_deleted_messages;
    bool dim_deleted_broom;
    bool disable_ttl;
    bool block_typing;
    bool block_read_receipts;
    bool local_drafts;
    bool strip_noforwards;
    bool disable_spoilers;

    // Gifts (old hidden limited gifts intentionally excluded so official new gifts always appear)
    bool gift_slug_render;
    bool gift_search_sort;
    int32_t gift_multi_count; // 1, 2, 5, 10 or custom

    // Appearance & Optimizations
    bool benzinogram_oled_theme;
    bool hide_birthdays;
    bool disable_ads_telegram;
    bool disable_ads_proxy;
    bool hide_stories;
    bool rename_missedgram;

    // Misc
    bool mtproto_logger;
} FcodegramConfig;

void fc_config_set_defaults(FcodegramConfig *cfg);
void fc_config_update(const FcodegramConfig *cfg);
void fc_config_get(FcodegramConfig *out_cfg);

void fc_set_deleted_callback(fc_deleted_msg_cb cb);
void fc_set_shadow_hit_callback(fc_shadow_hit_cb cb);

bool fc_is_shadow_banned_id(int64_t user_id);

// Process an outgoing MTProto TL body buffer in-place.
// Returns:
//   0 = forward unchanged
//   1 = forward (buffer modified in-place)
//   2 = DROP request (replaced with harmless noop by ObjC hook)
int fc_process_outgoing_tl(uint8_t *buf, size_t len, uint32_t *out_ctor);

// Process an incoming MTProto TL body buffer in-place:
//   - Anti-Delete: captures deleted msg IDs & zeroes msg_ids[] while keeping pts/pts_count intact
//   - Anti-Birthday: empties contacts.contactBirthdays if pushed
//   - Shadow Ban: neutralizes live updateShortMessage from banned user_ids & flags peerUser hits
//   - Privacy/Media: strips noforwards and media spoiler flags
// Returns number of local rewrites applied (0 = unchanged).
int fc_process_incoming_tl(uint8_t *buf, size_t len, uint32_t *out_ctor);

#ifdef __cplusplus
}
#endif
