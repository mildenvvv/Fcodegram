#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    // Accounts
    bool always_offline;
    bool no_phone_on_add;
    bool profile_mask_enabled;
    char profile_mask_username[64];

    // Messages
    bool block_typing;
    bool block_read_receipts;
    bool local_drafts;
    bool strip_noforwards;
    bool disable_ttl;
    bool disable_spoilers;

    // Optimizations
    bool disable_ads_telegram;
    bool disable_ads_proxy;
    bool hide_stories;

    // Gifts (old hidden limited gifts intentionally excluded so official new gifts always appear)
    bool gift_slug_render;

    // Misc
    bool mtproto_logger;
} FcodegramConfig;

// Initialize defaults and load JSON config string. Safe to call repeatedly on live toggle.
void fc_config_set_defaults(FcodegramConfig *cfg);
void fc_config_update(const FcodegramConfig *cfg);
void fc_config_get(FcodegramConfig *out_cfg);

// Process an outgoing MTProto TL body buffer in-place.
// Returns:
//   0 = forward unchanged
//   1 = forward (buffer modified in-place)
//   2 = DROP request (blocked privacy/ads/stories request)
int fc_process_outgoing_tl(uint8_t *buf, size_t len, uint32_t *out_ctor);

// Process an incoming MTProto TL body buffer in-place (strips noforwards / spoilers / TTL flags).
// Returns number of local flag/field rewrites applied (0 = unchanged).
int fc_process_incoming_tl(uint8_t *buf, size_t len, uint32_t *out_ctor);

#ifdef __cplusplus
}
#endif
