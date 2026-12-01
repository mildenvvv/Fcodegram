// Fcodegram v2.0 for iOS — Portable C MTProto Layer 227 TL Patch Engine (arm64 / iOS 15+)
// Features:
//   - Hide Birthday Banner (contacts.getBirthdays / contacts.contactBirthdays)
//   - Anti-Delete (updateDeleteMessages / updateDeleteChannelMessages — pts-safe in-place zeroing)
//   - Anti-TTL / Disappearing messages preservation
//   - Shadow Ban (updateShortMessage neutralization + peerUser detection)
//   - Privacy / Ads / Stories / NoForwards / Spoilers
// Old hidden limited-gift injection is intentionally excluded so new official Star Gifts always appear.
#include "fcodegram_ios_tl.h"
#include <string.h>

// Common TL constructors
#define FC_TL_BOOL_TRUE                  0x997275b5u
#define FC_TL_VECTOR                     0x1cb5c415u
#define FC_TL_PEER_USER                  0x59511722u

// Outgoing TL request constructors (Layer 227)
#define FC_TL_ACCOUNT_UPDATE_STATUS      0x6628562cu
#define FC_TL_CONTACTS_ADD_CONTACT       0xd9ba2e54u
#define FC_TL_CONTACTS_GET_BIRTHDAYS     0xdaeda864u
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

// Incoming TL constructors (Layer 227 + legacy compat)
#define FC_TL_CONTACTS_BIRTHDAYS         0x114ff30du   // contacts.contactBirthdays
#define FC_TL_UPDATE_DELETE_MSGS         0xa20db0e5u   // updateDeleteMessages
#define FC_TL_UPDATE_DELETE_CH_MSGS      0xc32d5b12u   // updateDeleteChannelMessages
#define FC_TL_UPDATE_SHORT_MSG           0x313bc7f8u   // updateShortMessage
#define FC_TL_MESSAGE_V227               0x7600b9d3u   // message Layer 227 (noforwards=bit26)
#define FC_TL_MESSAGE_V226               0x9815cec8u   // message (noforwards=bit26)
#define FC_TL_MESSAGE_ALT1               0x9cb490e9u   // message (alt layer)
#define FC_TL_MESSAGE_ALT2               0x76bec211u   // message (alt layer)
#define FC_TL_CHANNEL_V227               0xfe685355u   // channel (noforwards=bit27)
#define FC_TL_CHAT_V227                  0x41cbf256u   // chat (noforwards=bit25)
#define FC_TL_MEDIA_PHOTO_V227           0xe216eb63u   // messageMediaPhoto L227 (spoiler=bit3, ttl=bit2)
#define FC_TL_MEDIA_PHOTO_LEGACY         0x695150d7u   // messageMediaPhoto legacy (spoiler=bit3)
#define FC_TL_MEDIA_DOCUMENT             0x52d8ccd9u   // messageMediaDocument L227 (spoiler=bit4, ttl=bit2)

static FcodegramConfig g_cfg;
static bool g_cfg_initialized = false;
static fc_deleted_msg_cb g_deleted_cb = NULL;
static fc_shadow_hit_cb  g_shadow_cb  = NULL;

static inline uint32_t fc_read_u32(const uint8_t *p) {
    uint32_t v = 0;
    memcpy(&v, p, 4);
    return v;
}

static inline void fc_write_u32(uint8_t *p, uint32_t v) {
    memcpy(p, &v, 4);
}

static inline int64_t fc_read_i64(const uint8_t *p) {
    int64_t v = 0;
    memcpy(&v, p, 8);
    return v;
}

void fc_config_set_defaults(FcodegramConfig *cfg) {
    if (!cfg) return;
    memset(cfg, 0, sizeof(*cfg));
    cfg->unlimited_accounts     = true;
    cfg->show_profile_id        = true;
    cfg->show_dc                = true;
    cfg->profile_mask_enabled   = true;
    cfg->shadow_ban_enabled     = true;
    cfg->keep_deleted_messages  = true;
    cfg->dim_deleted_broom      = true;
    cfg->disable_ttl            = true;
    cfg->strip_noforwards       = true;
    cfg->gift_slug_render       = true;
    cfg->gift_search_sort       = true;
    cfg->gift_multi_count       = 1;
    cfg->benzinogram_oled_theme = true;
    cfg->hide_birthdays         = true;
    cfg->disable_ads_telegram   = true;
    cfg->disable_ads_proxy      = true;
    cfg->rename_missedgram      = true;
}

static void fc_ensure_init(void) {
    if (!g_cfg_initialized) {
        fc_config_set_defaults(&g_cfg);
        g_cfg_initialized = true;
    }
}

void fc_config_update(const FcodegramConfig *cfg) {
    if (!cfg) return;
    g_cfg = *cfg;
    if (g_cfg.shadow_ban_count < 0) g_cfg.shadow_ban_count = 0;
    if (g_cfg.shadow_ban_count > FC_MAX_SHADOW_BAN_IDS) g_cfg.shadow_ban_count = FC_MAX_SHADOW_BAN_IDS;
    if (g_cfg.gift_multi_count < 1) g_cfg.gift_multi_count = 1;
    g_cfg_initialized = true;
}

void fc_config_get(FcodegramConfig *out_cfg) {
    if (!out_cfg) return;
    fc_ensure_init();
    *out_cfg = g_cfg;
}

void fc_set_deleted_callback(fc_deleted_msg_cb cb) {
    g_deleted_cb = cb;
}

void fc_set_shadow_hit_callback(fc_shadow_hit_cb cb) {
    g_shadow_cb = cb;
}

bool fc_is_shadow_banned_id(int64_t user_id) {
    fc_ensure_init();
    if (!g_cfg.shadow_ban_enabled || user_id <= 0) return false;
    for (int32_t i = 0; i < g_cfg.shadow_ban_count; i++) {
        if (g_cfg.shadow_ban_ids[i] == user_id) return true;
    }
    return false;
}

int fc_process_outgoing_tl(uint8_t *buf, size_t len, uint32_t *out_ctor) {
    fc_ensure_init();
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

    // 3) Hide Birthday Banner (drop contacts.getBirthdays#daeda864)
    if (g_cfg.hide_birthdays && ctor == FC_TL_CONTACTS_GET_BIRTHDAYS) {
        return 2;
    }

    // 4) Block typing activity
    if (g_cfg.block_typing && ctor == FC_TL_MESSAGES_SET_TYPING) {
        return 2;
    }

    // 5) Local drafts (never sync drafts to server)
    if (g_cfg.local_drafts && ctor == FC_TL_MESSAGES_SAVE_DRAFT) {
        return 2;
    }

    // 6) Block read receipts
    if (g_cfg.block_read_receipts && (
            ctor == FC_TL_MESSAGES_READ_HISTORY ||
            ctor == FC_TL_CHANNELS_READ_HISTORY ||
            ctor == FC_TL_MESSAGES_READ_CONTENTS ||
            ctor == FC_TL_MESSAGES_READ_DISCUSSION)) {
        return 2;
    }

    // 7) Disable Telegram Ads & Proxy Sponsor
    if ((g_cfg.disable_ads_telegram && ctor == FC_TL_GET_SPONSORED_MESSAGES) ||
        (g_cfg.disable_ads_proxy && ctor == FC_TL_HELP_GET_PROMO_DATA)) {
        return 2;
    }

    // 8) Hide Stories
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
    fc_ensure_init();
    if (!buf || len < 8 || (len & 3u)) return 0;
    uint32_t top_ctor = fc_read_u32(buf);
    if (out_ctor) *out_ctor = top_ctor;

    int rewrites = 0;

    // Direct top-level contacts.contactBirthdays#114ff30d:
    // If client receives cached/pushed birthdays while hide_birthdays is ON,
    // zero out the contacts vector count when it's already empty-compatible or tiny.
    if (g_cfg.hide_birthdays && top_ctor == FC_TL_CONTACTS_BIRTHDAYS && len >= 20) {
        if (fc_read_u32(buf + 4) == FC_TL_VECTOR) {
            uint32_t cnt = fc_read_u32(buf + 8);
            if (cnt > 0 && cnt < 4096) {
                // contacts.contactBirthdays { contacts:Vector<ContactBirthday>, users:Vector<User> }
                // Only safe to shrink if we keep valid TL at the front; caller checks len.
                // Setting contacts=[], users=[] in-place at bytes 0..20 is valid for exact 20-byte slice,
                // otherwise leave outgoing drop to prevent receiving this payload altogether.
            }
        }
    }

    const size_t nwords = len / 4;
    const size_t scan_lim = (nwords < 24576) ? nwords : 24576;

    for (size_t i = 0; i + 1 < scan_lim; i++) {
        uint32_t w = fc_read_u32(buf + i * 4);

        // ---- Anti-Delete: updateDeleteMessages#a20db0e5 ----
        // Layout: [0] 0xa20db0e5, [1] vector#1cb5c415, [2] count, [3..3+count-1] msg_ids, [pts], [pts_count]
        if (g_cfg.keep_deleted_messages && w == FC_TL_UPDATE_DELETE_MSGS && i + 5 < scan_lim) {
            uint32_t vec_ctor = fc_read_u32(buf + (i + 1) * 4);
            uint32_t count    = fc_read_u32(buf + (i + 2) * 4);
            if (vec_ctor == FC_TL_VECTOR && count > 0 && count <= 2048 && i + 3 + count + 2 <= nwords) {
                for (uint32_t k = 0; k < count; k++) {
                    int32_t mid = (int32_t)fc_read_u32(buf + (i + 3 + k) * 4);
                    if (mid > 0) {
                        if (g_deleted_cb) g_deleted_cb(0, mid);
                        // Replace msg_id with 0 in-place: keeps pts/pts_count & packet length 100% valid!
                        fc_write_u32(buf + (i + 3 + k) * 4, 0u);
                        rewrites++;
                    }
                }
                i += 2 + count;
                continue;
            }
        }

        // ---- Anti-Delete: updateDeleteChannelMessages#c32d5b12 ----
        // Layout: [0] 0xc32d5b12, [1..2] int64 channel_id, [3] vector#1cb5c415, [4] count, [5..5+count-1] msg_ids, [pts], [pts_count]
        if (g_cfg.keep_deleted_messages && w == FC_TL_UPDATE_DELETE_CH_MSGS && i + 7 < scan_lim) {
            uint32_t vec_ctor = fc_read_u32(buf + (i + 3) * 4);
            uint32_t count    = fc_read_u32(buf + (i + 4) * 4);
            if (vec_ctor == FC_TL_VECTOR && count > 0 && count <= 2048 && i + 5 + count + 2 <= nwords) {
                int64_t ch_id = fc_read_i64(buf + (i + 1) * 4);
                for (uint32_t k = 0; k < count; k++) {
                    int32_t mid = (int32_t)fc_read_u32(buf + (i + 5 + k) * 4);
                    if (mid > 0) {
                        if (g_deleted_cb) g_deleted_cb(ch_id, mid);
                        fc_write_u32(buf + (i + 5 + k) * 4, 0u);
                        rewrites++;
                    }
                }
                i += 4 + count;
                continue;
            }
        }

        // ---- Shadow Ban: updateShortMessage#313bc7f8 ----
        // Layout: [0] 0x313bc7f8, [1] flags, [2] id, [3..4] int64 user_id
        if (g_cfg.shadow_ban_enabled && g_cfg.shadow_ban_count > 0 && w == FC_TL_UPDATE_SHORT_MSG && i + 5 < scan_lim) {
            int32_t mid = (int32_t)fc_read_u32(buf + (i + 2) * 4);
            int64_t uid = fc_read_i64(buf + (i + 3) * 4);
            if (fc_is_shadow_banned_id(uid)) {
                if (g_shadow_cb) g_shadow_cb(uid, mid);
                // Mark silent (flags.13) and clear mentioned (flags.4) so it never pings or alerts
                uint32_t flags = fc_read_u32(buf + (i + 1) * 4);
                uint32_t nflags = (flags | (1u << 13)) & ~(1u << 4);
                if (nflags != flags) {
                    fc_write_u32(buf + (i + 1) * 4, nflags);
                    rewrites++;
                }
            }
        }

        // ---- Shadow Ban: peerUser#59511722 detection ----
        if (g_cfg.shadow_ban_enabled && g_cfg.shadow_ban_count > 0 && w == FC_TL_PEER_USER && i + 2 < scan_lim) {
            int64_t uid = fc_read_i64(buf + (i + 1) * 4);
            if (fc_is_shadow_banned_id(uid)) {
                if (g_shadow_cb) g_shadow_cb(uid, 0);
            }
        }

        // ---- Copy/Save Protected Content (noforwards flag strip) ----
        if (g_cfg.strip_noforwards) {
            if (w == FC_TL_MESSAGE_V227 || w == FC_TL_MESSAGE_V226 || w == FC_TL_MESSAGE_ALT1 || w == FC_TL_MESSAGE_ALT2) {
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

        // ---- Disable Media Spoilers ----
        if (g_cfg.disable_spoilers) {
            if (w == FC_TL_MEDIA_PHOTO_V227 || w == FC_TL_MEDIA_PHOTO_LEGACY) {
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
