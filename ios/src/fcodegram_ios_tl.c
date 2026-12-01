// Fcodegram for iOS — Portable C MTProto TL Patch Engine (arm64 / iOS 15+)
// Shares the exact MTProto Layer 227 TL constructor IDs with Patchgram Windows/macOS.
// Old hidden limited-gift injection is intentionally excluded so new official Star Gifts always pass through.
#include "fcodegram_ios_tl.h"
#include <string.h>

// Outgoing TL request constructors (Layer 227 — identical across macOS, Windows, and iOS)
#define FC_TL_BOOL_TRUE                  0x997275b5u
#define FC_TL_ACCOUNT_UPDATE_STATUS      0x6628562cu
#define FC_TL_CONTACTS_ADD_CONTACT       0xd9ba2e54u
#define FC_TL_MESSAGES_SET_TYPING        0x58943ee2u
#define FC_TL_MESSAGES_SAVE_DRAFT        0xad0fa15cu
#define FC_TL_MESSAGES_READ_HISTORY      0x0e306d3au
#define FC_TL_CHANNELS_READ_HISTORY      0xcc104937u
#define FC_TL_MESSAGES_READ_CONTENTS     0x36a73f77u
#define FC_TL_MESSAGES_READ_DISCUSSION   0xf731a9f4u
#define FC_TL_GET_SPONSORED_MESSAGES     0x3d6ce850u
#define FC_TL_HELP_GET_PROMO_DATA        0xc0977421u
#define FC_TL_STORIES_GET_ALL            0xeeb0d625u
#define FC_TL_STORIES_GET_PEER           0x2c4ada50u
#define FC_TL_STORIES_GET_PEER_MAX_IDS   0x78499170u
#define FC_TL_STORIES_GET_PINNED         0x5821a5dcu
#define FC_TL_STORIES_GET_ARCHIVE        0xb4352016u
#define FC_TL_STORIES_GET_BY_ID          0x5774ca74u

// Incoming TL constructors for local privacy/media flag stripping
#define FC_TL_MESSAGE_V227               0x9815cec8u   // message (noforwards = flags bit 26)
#define FC_TL_MESSAGE_ALT1               0x9cb490e9u   // message (alt layer)
#define FC_TL_MESSAGE_ALT2               0x76bec211u   // message (alt layer)
#define FC_TL_CHANNEL_V227               0xfe685355u   // channel (noforwards = flags bit 27)
#define FC_TL_CHAT_V227                  0x41cbf256u   // chat (noforwards = flags bit 25)
#define FC_TL_MEDIA_PHOTO                0x695150d7u   // messageMediaPhoto (spoiler = flags bit 3)
#define FC_TL_MEDIA_DOCUMENT             0x52d8ccd9u   // messageMediaDocument (spoiler = flags bit 4)

static FcodegramConfig g_cfg = {
    .always_offline = false,
    .no_phone_on_add = false,
    .profile_mask_enabled = true,
    .profile_mask_username = "",
    .block_typing = false,
    .block_read_receipts = false,
    .local_drafts = false,
    .strip_noforwards = true,
    .disable_ttl = false,
    .disable_spoilers = false,
    .disable_ads_telegram = true,
    .disable_ads_proxy = true,
    .hide_stories = false,
    .gift_slug_render = true,
    .mtproto_logger = false,
};

static inline uint32_t fc_read_u32(const uint8_t *p) {
    uint32_t v = 0;
    memcpy(&v, p, 4);
    return v;
}

static inline void fc_write_u32(uint8_t *p, uint32_t v) {
    memcpy(p, &v, 4);
}

void fc_config_set_defaults(FcodegramConfig *cfg) {
    if (!cfg) return;
    memset(cfg, 0, sizeof(*cfg));
    cfg->profile_mask_enabled = true;
    cfg->strip_noforwards = true;
    cfg->disable_ads_telegram = true;
    cfg->disable_ads_proxy = true;
    cfg->gift_slug_render = true;
}

void fc_config_update(const FcodegramConfig *cfg) {
    if (!cfg) return;
    g_cfg = *cfg;
}

void fc_config_get(FcodegramConfig *out_cfg) {
    if (!out_cfg) return;
    *out_cfg = g_cfg;
}

int fc_process_outgoing_tl(uint8_t *buf, size_t len, uint32_t *out_ctor) {
    if (!buf || len < 4) return 0;
    uint32_t ctor = fc_read_u32(buf);
    if (out_ctor) *out_ctor = ctor;

    // 1) Always offline: force account.updateStatus { offline:Bool } -> boolTrue
    if (g_cfg.always_offline && ctor == FC_TL_ACCOUNT_UPDATE_STATUS && len >= 8) {
        if (fc_read_u32(buf + 4) != FC_TL_BOOL_TRUE) {
            fc_write_u32(buf + 4, FC_TL_BOOL_TRUE);
            return 1;
        }
        return 0;
    }

    // 2) Don't share phone when adding contacts: clear add_phone_privacy_exception (flags.0)
    if (g_cfg.no_phone_on_add && ctor == FC_TL_CONTACTS_ADD_CONTACT && len >= 8) {
        uint32_t flags = fc_read_u32(buf + 4);
        if (flags & 1u) {
            fc_write_u32(buf + 4, flags & ~1u);
            return 1;
        }
        return 0;
    }

    // 3) Block typing activity
    if (g_cfg.block_typing && ctor == FC_TL_MESSAGES_SET_TYPING) {
        return 2;
    }

    // 4) Local drafts (never sync drafts to server)
    if (g_cfg.local_drafts && ctor == FC_TL_MESSAGES_SAVE_DRAFT) {
        return 2;
    }

    // 5) Block read receipts
    if (g_cfg.block_read_receipts && (
            ctor == FC_TL_MESSAGES_READ_HISTORY ||
            ctor == FC_TL_CHANNELS_READ_HISTORY ||
            ctor == FC_TL_MESSAGES_READ_CONTENTS ||
            ctor == FC_TL_MESSAGES_READ_DISCUSSION)) {
        return 2;
    }

    // 6) Disable Telegram Ads & Proxy Sponsor
    if ((g_cfg.disable_ads_telegram && ctor == FC_TL_GET_SPONSORED_MESSAGES) ||
        (g_cfg.disable_ads_proxy && ctor == FC_TL_HELP_GET_PROMO_DATA)) {
        return 2;
    }

    // 7) Hide Stories
    if (g_cfg.hide_stories && (
            ctor == FC_TL_STORIES_GET_ALL ||
            ctor == FC_TL_STORIES_GET_PEER ||
            ctor == FC_TL_STORIES_GET_PEER_MAX_IDS ||
            ctor == FC_TL_STORIES_GET_PINNED ||
            ctor == FC_TL_STORIES_GET_ARCHIVE ||
            ctor == FC_TL_STORIES_GET_BY_ID)) {
        return 2;
    }

    return 0;
}

int fc_process_incoming_tl(uint8_t *buf, size_t len, uint32_t *out_ctor) {
    if (!buf || len < 8 || (len & 3u)) return 0;
    if (out_ctor) *out_ctor = fc_read_u32(buf);

    if (!g_cfg.strip_noforwards && !g_cfg.disable_spoilers) return 0;

    int rewrites = 0;
    const size_t nwords = len / 4;
    const size_t scan_lim = (nwords < 16384) ? nwords : 16384;

    for (size_t i = 0; i + 1 < scan_lim; i++) {
        uint32_t w = fc_read_u32(buf + i * 4);
        if (g_cfg.strip_noforwards) {
            if (w == FC_TL_MESSAGE_V227 || w == FC_TL_MESSAGE_ALT1 || w == FC_TL_MESSAGE_ALT2) {
                uint32_t flags = fc_read_u32(buf + (i + 1) * 4);
                if (flags & (1u << 26)) {
                    fc_write_u32(buf + (i + 1) * 4, flags & ~(1u << 26));
                    rewrites++;
                }
            } else if (w == FC_TL_CHANNEL_V227) {
                uint32_t flags = fc_read_u32(buf + (i + 1) * 4);
                if (flags & (1u << 27)) {
                    fc_write_u32(buf + (i + 1) * 4, flags & ~(1u << 27));
                    rewrites++;
                }
            } else if (w == FC_TL_CHAT_V227) {
                uint32_t flags = fc_read_u32(buf + (i + 1) * 4);
                if (flags & (1u << 25)) {
                    fc_write_u32(buf + (i + 1) * 4, flags & ~(1u << 25));
                    rewrites++;
                }
            }
        }
        if (g_cfg.disable_spoilers) {
            if (w == FC_TL_MEDIA_PHOTO) {
                uint32_t flags = fc_read_u32(buf + (i + 1) * 4);
                if (flags & (1u << 3)) {
                    fc_write_u32(buf + (i + 1) * 4, flags & ~(1u << 3));
                    rewrites++;
                }
            } else if (w == FC_TL_MEDIA_DOCUMENT) {
                uint32_t flags = fc_read_u32(buf + (i + 1) * 4);
                if (flags & (1u << 4)) {
                    fc_write_u32(buf + (i + 1) * 4, flags & ~(1u << 4));
                    rewrites++;
                }
            }
        }
    }
    return rewrites;
}
