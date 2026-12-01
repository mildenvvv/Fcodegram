#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "../src/fcodegram_ios_tl.h"

static void put32(uint8_t *b, size_t off, uint32_t v) { memcpy(b + off, &v, 4); }
static uint32_t get32(const uint8_t *b, size_t off) { uint32_t v = 0; memcpy(&v, b + off, 4); return v; }

int main(void) {
    FcodegramConfig cfg;
    fc_config_set_defaults(&cfg);
    cfg.always_offline = true;
    cfg.no_phone_on_add = true;
    cfg.block_typing = true;
    cfg.block_read_receipts = true;
    cfg.disable_ads_telegram = true;
    cfg.hide_stories = true;
    cfg.strip_noforwards = true;
    cfg.disable_spoilers = true;
    fc_config_update(&cfg);

    uint32_t ctor = 0;
    uint8_t buf[16];

    // 1. Always offline rewrites boolFalse -> boolTrue
    put32(buf, 0, 0x6628562cu);
    put32(buf, 4, 0xbc799737u); // boolFalse
    assert(fc_process_outgoing_tl(buf, 8, &ctor) == 1);
    assert(get32(buf, 4) == 0x997275b5u);

    // 2. Block typing drops request
    put32(buf, 0, 0x58943ee2u);
    assert(fc_process_outgoing_tl(buf, 8, &ctor) == 2);

    // 3. Official payments.getStarGifts MUST pass through untouched!
    put32(buf, 0, 0xc4563590u);
    assert(fc_process_outgoing_tl(buf, 8, &ctor) == 0);

    // 4. Incoming noforwards + spoiler flag stripping
    put32(buf, 0, 0x9815cec8u);
    put32(buf, 4, (1u << 26) | 1u);
    put32(buf, 8, 0x695150d7u);
    put32(buf, 12, (1u << 3) | 2u);
    assert(fc_process_incoming_tl(buf, 16, &ctor) == 2);
    assert(get32(buf, 4) == 1u);
    assert(get32(buf, 12) == 2u);

    printf("ALL FCODEGRAM IOS TL ENGINE TESTS PASSED!\n");
    return 0;
}
