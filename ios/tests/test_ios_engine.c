#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "../src/fcodegram_ios_tl.h"

static void put32(uint8_t *b, size_t off, uint32_t v) { memcpy(b + off, &v, 4); }
static void put64(uint8_t *b, size_t off, int64_t v)  { memcpy(b + off, &v, 8); }
static uint32_t get32(const uint8_t *b, size_t off) { uint32_t v = 0; memcpy(&v, b + off, 4); return v; }

static int g_del_calls = 0;
static int64_t g_last_del_ch = -1;
static int32_t g_last_del_mid = 0;
static void on_del(int64_t ch, int32_t mid) {
    g_del_calls++;
    g_last_del_ch = ch;
    g_last_del_mid = mid;
}

static int g_shadow_calls = 0;
static int64_t g_last_shadow_uid = 0;
static void on_shadow(int64_t uid, int32_t mid) {
    (void)mid;
    g_shadow_calls++;
    g_last_shadow_uid = uid;
}

int main(void) {
    FcodegramConfig cfg;
    fc_config_set_defaults(&cfg);
    cfg.always_offline = true;
    cfg.no_phone_on_add = true;
    cfg.block_typing = true;
    cfg.block_read_receipts = true;
    cfg.disable_ads_telegram = true;
    cfg.hide_stories = true;
    cfg.hide_birthdays = true;
    cfg.keep_deleted_messages = true;
    cfg.strip_noforwards = true;
    cfg.disable_spoilers = true;
    cfg.shadow_ban_enabled = true;
    cfg.shadow_ban_count = 1;
    cfg.shadow_ban_ids[0] = 123456789LL;
    fc_config_update(&cfg);
    fc_set_deleted_callback(on_del);
    fc_set_shadow_hit_callback(on_shadow);

    uint32_t ctor = 0;
    uint8_t buf[64];

    // 1. Always offline rewrites boolFalse -> boolTrue
    put32(buf, 0, 0x6628562cu);
    put32(buf, 4, 0xbc799737u);
    assert(fc_process_outgoing_tl(buf, 8, &ctor) == 1);
    assert(get32(buf, 4) == 0x997275b5u);

    // 2. Hide Birthday Banner drops contacts.getBirthdays#daeda864
    put32(buf, 0, 0xdaeda864u);
    assert(fc_process_outgoing_tl(buf, 4, &ctor) == 2);

    // 3. Block typing drops request
    put32(buf, 0, 0x58943ee2u);
    assert(fc_process_outgoing_tl(buf, 8, &ctor) == 2);

    // 4. Official payments.getStarGifts MUST pass through untouched!
    put32(buf, 0, 0xc4563590u);
    assert(fc_process_outgoing_tl(buf, 8, &ctor) == 0);

    // 5. Incoming noforwards (Layer 227 0x7600b9d3) + spoiler (Layer 227 0xe216eb63)
    put32(buf, 0, 0x7600b9d3u);
    put32(buf, 4, (1u << 26) | 1u);
    put32(buf, 8, 0xe216eb63u);
    put32(buf, 12, (1u << 3) | 2u);
    assert(fc_process_incoming_tl(buf, 16, &ctor) == 2);
    assert(get32(buf, 4) == 1u);
    assert(get32(buf, 12) == 2u);

    // 6. Anti-Delete: updateDeleteMessages#a20db0e5 captures msg_ids & zeroes them while preserving pts
    memset(buf, 0, sizeof(buf));
    put32(buf, 0,  0xa20db0e5u); // updateDeleteMessages
    put32(buf, 4,  0x1cb5c415u); // vector
    put32(buf, 8,  2u);          // count=2
    put32(buf, 12, 4201u);       // msg_id 1
    put32(buf, 16, 4202u);       // msg_id 2
    put32(buf, 20, 999u);        // pts
    put32(buf, 24, 2u);          // pts_count
    assert(fc_process_incoming_tl(buf, 28, &ctor) == 2);
    assert(g_del_calls == 2 && g_last_del_ch == 0 && g_last_del_mid == 4202);
    assert(get32(buf, 12) == 0u && get32(buf, 16) == 0u);
    assert(get32(buf, 20) == 999u && get32(buf, 24) == 2u); // pts untouched!

    // 7. Anti-Delete: updateDeleteChannelMessages#c32d5b12
    memset(buf, 0, sizeof(buf));
    put32(buf, 0,  0xc32d5b12u); // updateDeleteChannelMessages
    put64(buf, 4,  777888999LL); // channel_id
    put32(buf, 12, 0x1cb5c415u); // vector
    put32(buf, 16, 1u);          // count=1
    put32(buf, 20, 5555u);       // msg_id
    put32(buf, 24, 100u);        // pts
    put32(buf, 28, 1u);          // pts_count
    assert(fc_process_incoming_tl(buf, 32, &ctor) == 1);
    assert(g_del_calls == 3 && g_last_del_ch == 777888999LL && g_last_del_mid == 5555);
    assert(get32(buf, 20) == 0u && get32(buf, 24) == 100u);

    // 8. Shadow Ban: updateShortMessage#313bc7f8 mutes banned user & fires callback
    memset(buf, 0, sizeof(buf));
    put32(buf, 0,  0x313bc7f8u);
    put32(buf, 4,  (1u << 4));   // mentioned
    put32(buf, 8,  888u);        // msg_id
    put64(buf, 12, 123456789LL); // banned user_id
    assert(fc_process_incoming_tl(buf, 24, &ctor) == 1);
    assert(g_shadow_calls >= 1 && g_last_shadow_uid == 123456789LL);
    assert((get32(buf, 4) & (1u << 13)) != 0 && (get32(buf, 4) & (1u << 4)) == 0);

    printf("ALL FCODEGRAM v2.0 IOS TL ENGINE TESTS PASSED!\n");
    return 0;
}
