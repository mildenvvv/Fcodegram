// Fcodegram v2.1 for iOS — Objective-C Runtime Hooks
// Fixes & Features:
//   1. Fixed keyboard black screen (never modifies UIWindow.backgroundColor / UIRemoteKeyboardWindow)
//   2. Fixed Anti-Delete for real: hooks MTGzip (+decompress: / +decompress:maxOutputLength:),
//      MTInternalMessageParser (+parseMessage:), MTRpcResultMessage, MTMessage, and MTIncomingMessage
//   3. Birthday banner untouched by default (never blocks taps on the × close button)
//   4. Rename "missedgram" / "Kurganium" -> "Fcodegram" + Settings tap opens Benzinogram Fcodegram Menu
//   5. Shadow Ban button directly on Profile (PeerInfoScreenImpl / ⋯ ContextController)
//   6. Live Profile Gift Search & Sort floating bar on PeerInfoGifts / GiftsPane
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "fcodegram_ios_tl.h"

extern void fcodegram_present_menu(void);

static NSString *const kFcodegramConfigKey      = @"fcodegram.config.v21";
static NSString *const kFcodegramShadowTermsKey = @"fcodegram.shadow_terms.v2";
static NSString *const kFcodegramDeletedKey     = @"fcodegram.deleted_msgs.v2";
static NSString *const kKurganiumMaskKey        = @"kurganium.maskUsername.v1";

static BOOL g_allow_native_masks_once = NO;
static NSString *g_active_profile_label = nil;

void fcodegram_set_allow_native_masks_once(BOOL allow) {
    g_allow_native_masks_once = allow;
}

// ---- Shadow Ban Terms ---------------------------------------------------------------------------
NSArray<NSString *> *fcodegram_get_shadow_terms(void) {
    NSArray *arr = [[NSUserDefaults standardUserDefaults] stringArrayForKey:kFcodegramShadowTermsKey];
    return arr ?: @[];
}

static void fc_sync_shadow_ids_to_c(NSArray<NSString *> *terms, FcodegramConfig *cfg) {
    cfg->shadow_ban_count = 0;
    for (NSString *t in terms) {
        if (cfg->shadow_ban_count >= FC_MAX_SHADOW_BAN_IDS) break;
        NSString *clean = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (clean.length == 0) continue;
        char *endp = NULL;
        long long val = strtoll(clean.UTF8String, &endp, 10);
        if (endp && *endp == '\0' && val > 0) {
            cfg->shadow_ban_ids[cfg->shadow_ban_count++] = (int64_t)val;
        }
    }
}

void fcodegram_set_shadow_terms(NSArray<NSString *> *terms) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:(terms ?: @[]) forKey:kFcodegramShadowTermsKey];
    [ud synchronize];
    FcodegramConfig cfg;
    fc_config_get(&cfg);
    fc_sync_shadow_ids_to_c(terms ?: @[], &cfg);
    fc_config_update(&cfg);
}

static BOOL fc_is_term_shadow_banned(NSString *term) {
    if (term.length == 0) return NO;
    NSString *low = [[term stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if ([low hasPrefix:@"@"]) low = [low substringFromIndex:1];
    for (NSString *t in fcodegram_get_shadow_terms()) {
        NSString *c = [[t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
        if ([c hasPrefix:@"@"]) c = [c substringFromIndex:1];
        if ([c isEqualToString:low]) return YES;
    }
    return NO;
}

static BOOL fc_toggle_shadow_term(NSString *term) {
    if (term.length == 0) return NO;
    NSMutableArray<NSString *> *arr = [fcodegram_get_shadow_terms() mutableCopy];
    NSString *low = [[term stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if ([low hasPrefix:@"@"]) low = [low substringFromIndex:1];
    NSInteger foundIdx = NSNotFound;
    for (NSInteger i = 0; i < (NSInteger)arr.count; i++) {
        NSString *c = [[arr[i] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
        if ([c hasPrefix:@"@"]) c = [c substringFromIndex:1];
        if ([c isEqualToString:low]) { foundIdx = i; break; }
    }
    BOOL nowBanned = NO;
    if (foundIdx != NSNotFound) {
        [arr removeObjectAtIndex:foundIdx];
        nowBanned = NO;
    } else {
        [arr addObject:term];
        nowBanned = YES;
    }
    fcodegram_set_shadow_terms(arr);
    return nowBanned;
}

// ---- Deleted Messages Store (Anti-Delete) -------------------------------------------------------
static NSMutableArray<NSDictionary *> *fc_deleted_store(void) {
    static NSMutableArray<NSDictionary *> *store = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:kFcodegramDeletedKey];
        store = saved ? [saved mutableCopy] : [NSMutableArray array];
    });
    return store;
}

NSArray<NSDictionary *> *fcodegram_get_deleted_records(void) {
    @synchronized (fc_deleted_store()) {
        return [fc_deleted_store() copy];
    }
}

void fcodegram_clear_deleted_records(void) {
    @synchronized (fc_deleted_store()) {
        [fc_deleted_store() removeAllObjects];
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:kFcodegramDeletedKey];
        [[NSUserDefaults standardUserDefaults] synchronize];
    }
}

// Lightweight toast helper (never steals keyboard window)
static UIWindow *fc_app_key_window(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            NSString *cls = NSStringFromClass([w class]);
            if ([cls containsString:@"Keyboard"] || [cls containsString:@"Effects"]) continue;
            if (!w.hidden && w.rootViewController != nil) return w;
        }
    }
    return nil;
}

static void fc_show_toast(NSString *msg) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = fc_app_key_window();
        if (!win) return;
        UILabel *lbl = [[UILabel alloc] init];
        lbl.text = [NSString stringWithFormat:@"  %@  ", msg];
        lbl.textColor = [UIColor whiteColor];
        lbl.backgroundColor = [[UIColor colorWithRed:0.11 green:0.11 blue:0.13 alpha:0.95] colorWithAlphaComponent:0.95];
        lbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.layer.cornerRadius = 16;
        lbl.layer.masksToBounds = YES;
        lbl.layer.borderWidth = 0.7;
        lbl.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
        lbl.userInteractionEnabled = NO;
        [lbl sizeToFit];
        CGFloat w = MIN(lbl.bounds.size.width + 20, win.bounds.size.width - 40);
        CGFloat h = 34;
        CGFloat topY = win.safeAreaInsets.top + 52;
        lbl.frame = CGRectMake((win.bounds.size.width - w) * 0.5, topY, w, h);
        lbl.alpha = 0;
        [win addSubview:lbl];
        [UIView animateWithDuration:0.22 animations:^{ lbl.alpha = 1; } completion:^(__unused BOOL f) {
            [UIView animateWithDuration:0.25 delay:1.8 options:0 animations:^{ lbl.alpha = 0; } completion:^(__unused BOOL f2) {
                [lbl removeFromSuperview];
            }];
        }];
    });
}

static void fc_on_deleted_msg_c(int64_t channel_id, int32_t msg_id) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSMutableArray *store = fc_deleted_store();
        @synchronized (store) {
            NSDictionary *rec = @{
                @"ch": @(channel_id),
                @"id": @(msg_id),
                @"ts": @((long long)[[NSDate date] timeIntervalSince1970]),
            };
            [store insertObject:rec atIndex:0];
            if (store.count > 500) {
                [store removeObjectsInRange:NSMakeRange(500, store.count - 500)];
            }
            [[NSUserDefaults standardUserDefaults] setObject:[store copy] forKey:kFcodegramDeletedKey];
        }
        FcodegramConfig cfg;
        fc_config_get(&cfg);
        if (cfg.dim_deleted_broom) {
            fc_show_toast([NSString stringWithFormat:@"🧹 Сообщение #%d сохранено от удаления", msg_id]);
        }
    });
}

// ---- MTProto Log Helper -------------------------------------------------------------------------
static void fc_append_log(NSString *line) {
    FcodegramConfig cfg;
    fc_config_get(&cfg);
    if (!cfg.mtproto_logger) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSArray<NSString *> *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
        if (!docs.count) return;
        NSString *path = [docs.firstObject stringByAppendingPathComponent:@"FcodegramMTProto.log"];
        NSString *entry = [NSString stringWithFormat:@"[%.2f] %@\n", [[NSDate date] timeIntervalSince1970], line];
        NSData *d = [entry dataUsingEncoding:NSUTF8StringEncoding];
        if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
            [d writeToFile:path atomically:YES];
        } else {
            NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
            [fh seekToEndOfFile];
            [fh writeData:d];
            [fh closeFile];
        }
    });
}

// ---- Config Persistence -------------------------------------------------------------------------
void fcodegram_load_config(void) {
    FcodegramConfig cfg;
    fc_config_set_defaults(&cfg);

    NSDictionary *saved = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kFcodegramConfigKey];
    if ([saved isKindOfClass:[NSDictionary class]]) {
        #define LOAD_BOOL(field) if (saved[@#field]) cfg.field = [saved[@#field] boolValue]
        LOAD_BOOL(unlimited_accounts);
        LOAD_BOOL(always_offline);
        LOAD_BOOL(no_phone_on_add);
        LOAD_BOOL(hide_self_phone);
        LOAD_BOOL(show_profile_id);
        LOAD_BOOL(show_dc);
        LOAD_BOOL(profile_mask_enabled);
        LOAD_BOOL(shadow_ban_enabled);
        LOAD_BOOL(keep_deleted_messages);
        LOAD_BOOL(dim_deleted_broom);
        LOAD_BOOL(disable_ttl);
        LOAD_BOOL(block_typing);
        LOAD_BOOL(block_read_receipts);
        LOAD_BOOL(local_drafts);
        LOAD_BOOL(strip_noforwards);
        LOAD_BOOL(disable_spoilers);
        LOAD_BOOL(gift_slug_render);
        LOAD_BOOL(gift_search_sort);
        LOAD_BOOL(benzinogram_oled_theme);
        LOAD_BOOL(hide_birthdays);
        LOAD_BOOL(disable_ads_telegram);
        LOAD_BOOL(disable_ads_proxy);
        LOAD_BOOL(hide_stories);
        LOAD_BOOL(rename_missedgram);
        LOAD_BOOL(mtproto_logger);
        #undef LOAD_BOOL
    }

    NSString *mask = [[NSUserDefaults standardUserDefaults] stringForKey:kKurganiumMaskKey] ?: @"";
    strlcpy(cfg.profile_mask_username, mask.UTF8String, sizeof(cfg.profile_mask_username));
    fc_sync_shadow_ids_to_c(fcodegram_get_shadow_terms(), &cfg);
    fc_config_update(&cfg);
}

void fcodegram_save_config(const FcodegramConfig *cfg) {
    if (!cfg) return;
    FcodegramConfig copy = *cfg;
    fc_sync_shadow_ids_to_c(fcodegram_get_shadow_terms(), &copy);
    fc_config_update(&copy);

    NSDictionary *dict = @{
        @"unlimited_accounts":     @(copy.unlimited_accounts),
        @"always_offline":         @(copy.always_offline),
        @"no_phone_on_add":        @(copy.no_phone_on_add),
        @"hide_self_phone":        @(copy.hide_self_phone),
        @"show_profile_id":        @(copy.show_profile_id),
        @"show_dc":                @(copy.show_dc),
        @"profile_mask_enabled":   @(copy.profile_mask_enabled),
        @"shadow_ban_enabled":     @(copy.shadow_ban_enabled),
        @"keep_deleted_messages":  @(copy.keep_deleted_messages),
        @"dim_deleted_broom":      @(copy.dim_deleted_broom),
        @"disable_ttl":            @(copy.disable_ttl),
        @"block_typing":           @(copy.block_typing),
        @"block_read_receipts":    @(copy.block_read_receipts),
        @"local_drafts":           @(copy.local_drafts),
        @"strip_noforwards":       @(copy.strip_noforwards),
        @"disable_spoilers":       @(copy.disable_spoilers),
        @"gift_slug_render":       @(copy.gift_slug_render),
        @"gift_search_sort":       @(copy.gift_search_sort),
        @"benzinogram_oled_theme": @(copy.benzinogram_oled_theme),
        @"hide_birthdays":         @(copy.hide_birthdays),
        @"disable_ads_telegram":   @(copy.disable_ads_telegram),
        @"disable_ads_proxy":      @(copy.disable_ads_proxy),
        @"hide_stories":           @(copy.hide_stories),
        @"rename_missedgram":      @(copy.rename_missedgram),
        @"mtproto_logger":         @(copy.mtproto_logger),
    };
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:dict forKey:kFcodegramConfigKey];
    NSString *mask = [NSString stringWithUTF8String:copy.profile_mask_username];
    if (mask.length > 0) {
        [ud setObject:mask forKey:kKurganiumMaskKey];
    }
    [ud synchronize];
}

// ---- Outgoing MTProto TL Hook -------------------------------------------------------------------
static id (*orig_out_init4)(id, SEL, NSData *, id, NSString *, id);
static id (*orig_out_init6)(id, SEL, NSData *, id, NSString *, id, int64_t, int32_t);

static NSData *fc_rewrite_outgoing_data(NSData *data) {
    if (!data || data.length < 4) return data;
    NSMutableData *mut = [data mutableCopy];
    uint32_t ctor = 0;
    int action = fc_process_outgoing_tl((uint8_t *)mut.mutableBytes, mut.length, &ctor);
    if (action == 1) {
        fc_append_log([NSString stringWithFormat:@"OUT REWRITE ctor=0x%08x len=%lu", ctor, (unsigned long)mut.length]);
        return mut;
    }
    if (action == 2) {
        fc_append_log([NSString stringWithFormat:@"OUT DROP    ctor=0x%08x len=%lu", ctor, (unsigned long)data.length]);
        uint32_t noop_ctor = 0x1fb33026u;
        return [NSData dataWithBytes:&noop_ctor length:4];
    }
    return data;
}

static id swz_out_init4(id self, SEL _cmd, NSData *data, id meta, NSString *desc, id shortMeta) {
    return orig_out_init4(self, _cmd, fc_rewrite_outgoing_data(data), meta, desc, shortMeta);
}

static id swz_out_init6(id self, SEL _cmd, NSData *data, id meta, NSString *desc, id shortMeta, int64_t mid, int32_t seq) {
    return orig_out_init6(self, _cmd, fc_rewrite_outgoing_data(data), meta, desc, shortMeta, mid, seq);
}

// ---- Incoming MTProto TL Hooks (ALL paths: MTGzip, MTInternalMessageParser, MTRpcResult, MTMessage, MTIncomingMessage) ----
static NSData *fc_rewrite_incoming_data(NSData *raw, const char *srcTag) {
    if (!raw || ![raw isKindOfClass:[NSData class]]) return raw;
    if (raw.length < 8 || (raw.length & 3) != 0) return raw;
    NSMutableData *mut = [raw mutableCopy];
    uint32_t ctor = 0;
    int rewrites = fc_process_incoming_tl((uint8_t *)mut.mutableBytes, mut.length, &ctor);
    if (rewrites > 0) {
        fc_append_log([NSString stringWithFormat:@"IN[%s] REWRITE ctor=0x%08x count=%d len=%lu",
                       srcTag, ctor, rewrites, (unsigned long)mut.length]);
        return mut;
    }
    return raw;
}

// 1) +[MTGzip decompress:] & +[MTGzip decompress:maxOutputLength:] — catches ALL gzip_packed updates & RPC responses!
static NSData *(*orig_gzip_decomp1)(id, SEL, NSData *);
static NSData *swz_gzip_decomp1(id self, SEL _cmd, NSData *data) {
    NSData *out = orig_gzip_decomp1(self, _cmd, data);
    return fc_rewrite_incoming_data(out, "gzip1");
}

static NSData *(*orig_gzip_decomp2)(id, SEL, NSData *, NSUInteger);
static NSData *swz_gzip_decomp2(id self, SEL _cmd, NSData *data, NSUInteger maxLen) {
    NSData *out = orig_gzip_decomp2(self, _cmd, data, maxLen);
    return fc_rewrite_incoming_data(out, "gzip2");
}

// 2) +[MTInternalMessageParser parseMessage:] — catches ALL uncompressed updates & container packets!
static id (*orig_parser_parse)(id, SEL, NSData *);
static id swz_parser_parse(id self, SEL _cmd, NSData *data) {
    NSData *clean = fc_rewrite_incoming_data(data, "parse");
    id res = orig_parser_parse(self, _cmd, clean);
    if ([res isKindOfClass:[NSData class]]) {
        return fc_rewrite_incoming_data((NSData *)res, "parseOut");
    }
    return res;
}

// 3) -[MTRpcResultMessage initWithRequestMessageId:data:]
static id (*orig_rpc_init)(id, SEL, int64_t, NSData *);
static id swz_rpc_init(id self, SEL _cmd, int64_t reqId, NSData *data) {
    return orig_rpc_init(self, _cmd, reqId, fc_rewrite_incoming_data(data, "rpc"));
}

// 4) -[MTMessage initWithMessageId:seqNo:data:] (inner container messages)
static id (*orig_mtmsg_init)(id, SEL, int64_t, int32_t, NSData *);
static id swz_mtmsg_init(id self, SEL _cmd, int64_t mid, int32_t seq, NSData *data) {
    return orig_mtmsg_init(self, _cmd, mid, seq, fc_rewrite_incoming_data(data, "mtmsg"));
}

// 5) -[MTIncomingMessage initWithMessageId:...body:] (fallback)
static id (*orig_in_init)(id, SEL, int64_t, int32_t, int64_t, int64_t, int64_t, NSTimeInterval, NSInteger, id);
static id swz_in_init(id self, SEL _cmd, int64_t mid, int32_t seq, int64_t authKeyId, int64_t sessionId, int64_t salt, NSTimeInterval ts, NSInteger size, id body) {
    if ([body isKindOfClass:[NSData class]]) {
        body = fc_rewrite_incoming_data((NSData *)body, "in");
    }
    return orig_in_init(self, _cmd, mid, seq, authKeyId, sessionId, salt, ts, size, body);
}

// ---- UI Branding Hook ("missedgram" / "Kurganium" -> "Fcodegram") -------------------------------
static NSString *fc_rebrand_string(NSString *str) {
    if (!str) return nil;
    NSUInteger len = str.length;
    if (len != 9 && len != 10) return str;
    FcodegramConfig cfg;
    fc_config_get(&cfg);
    if (!cfg.rename_missedgram) return str;
    if ([str caseInsensitiveCompare:@"missedgram"] == NSOrderedSame ||
        [str caseInsensitiveCompare:@"Kurganium"] == NSOrderedSame) {
        return @"Fcodegram";
    }
    return str;
}

static id (*orig_attr_init)(id, SEL, NSString *, NSDictionary *);
static id swz_attr_init(id self, SEL _cmd, NSString *str, NSDictionary *attrs) {
    return orig_attr_init(self, _cmd, fc_rebrand_string(str), attrs);
}

static void (*orig_label_setText)(id, SEL, NSString *);
static void swz_label_setText(id self, SEL _cmd, NSString *text) {
    orig_label_setText(self, _cmd, fc_rebrand_string(text));
}

// ---- Floating Profile Shadow Ban Button & Live Profile Gift Search/Sort Bar ---------------------
@interface FcodegramOverlayManager : NSObject <UITextFieldDelegate>
+ (instancetype)shared;
- (void)updateProfileShadowButtonForName:(NSString *)name visible:(BOOL)visible;
- (void)updateGiftSearchBarForContainer:(UIView *)giftContainer visible:(BOOL)visible;
@end

@implementation FcodegramOverlayManager {
    UIButton *_shadowBtn;
    NSString *_shadowTarget;

    UIView *_giftBar;
    UITextField *_giftSearchField;
    UIButton *_giftSortBtn;
    NSInteger _giftSortMode; // 0=default, 1=num asc, 2=num desc, 3=A-Z
    __weak UIView *_giftContainer;
}

+ (instancetype)shared {
    static FcodegramOverlayManager *m = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ m = [FcodegramOverlayManager new]; });
    return m;
}

- (void)updateProfileShadowButtonForName:(NSString *)name visible:(BOOL)visible {
    UIWindow *win = fc_app_key_window();
    if (!win) return;
    if (!visible || name.length < 2) {
        _shadowBtn.hidden = YES;
        return;
    }
    _shadowTarget = [name copy];
    if (!_shadowBtn) {
        _shadowBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        _shadowBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        _shadowBtn.layer.cornerRadius = 16;
        _shadowBtn.layer.borderWidth = 0.7;
        _shadowBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;
        _shadowBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 12);
        [_shadowBtn addTarget:self action:@selector(shadowBtnTapped) forControlEvents:UIControlEventTouchUpInside];
    }
    BOOL banned = fc_is_term_shadow_banned(_shadowTarget);
    [_shadowBtn setTitle:(banned ? @"👁‍🗨 Снять бан" : @"👁‍🗨 Shadow Ban") forState:UIControlStateNormal];
    [_shadowBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _shadowBtn.backgroundColor = banned
        ? [UIColor colorWithRed:0.85 green:0.22 blue:0.22 alpha:0.92]
        : [UIColor colorWithRed:0.11 green:0.11 blue:0.13 alpha:0.92];
    [_shadowBtn sizeToFit];
    CGFloat w = MAX(_shadowBtn.bounds.size.width + 6, 118);
    CGFloat h = 32;
    CGFloat y = win.safeAreaInsets.top + 48;
    _shadowBtn.frame = CGRectMake(win.bounds.size.width - w - 14, y, w, h);
    _shadowBtn.hidden = NO;
    if (_shadowBtn.superview != win) [win addSubview:_shadowBtn];
    [win bringSubviewToFront:_shadowBtn];
}

- (void)shadowBtnTapped {
    if (_shadowTarget.length < 2) return;
    BOOL nowBanned = fc_toggle_shadow_term(_shadowTarget);
    [self updateProfileShadowButtonForName:_shadowTarget visible:YES];
    fc_show_toast(nowBanned
        ? [NSString stringWithFormat:@"Shadow Ban: %@ скрыт отовсюду", _shadowTarget]
        : [NSString stringWithFormat:@"Shadow Ban снят: %@", _shadowTarget]);
}

- (void)updateGiftSearchBarForContainer:(UIView *)giftContainer visible:(BOOL)visible {
    UIWindow *win = fc_app_key_window();
    if (!win) return;
    FcodegramConfig cfg;
    fc_config_get(&cfg);
    if (!cfg.gift_search_sort || !visible || !giftContainer) {
        if (_giftBar && !_giftSearchField.isFirstResponder) {
            _giftBar.hidden = YES;
        }
        return;
    }
    _giftContainer = giftContainer;
    if (!_giftBar) {
        _giftBar = [[UIView alloc] init];
        _giftBar.backgroundColor = [UIColor colorWithRed:0.086 green:0.086 blue:0.098 alpha:0.95];
        _giftBar.layer.cornerRadius = 18;
        _giftBar.layer.borderWidth = 0.8;
        _giftBar.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.15].CGColor;

        _giftSearchField = [[UITextField alloc] init];
        _giftSearchField.textColor = [UIColor whiteColor];
        _giftSearchField.font = [UIFont systemFontOfSize:14];
        _giftSearchField.attributedPlaceholder = [[NSAttributedString alloc]
            initWithString:@"🔍 Поиск подарков..."
                attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:0.55 alpha:1.0]}];
        _giftSearchField.returnKeyType = UIReturnKeyDone;
        _giftSearchField.clearButtonMode = UITextFieldViewModeWhileEditing;
        _giftSearchField.delegate = self;
        [_giftSearchField addTarget:self action:@selector(giftFilterChanged) forControlEvents:UIControlEventEditingChanged];

        _giftSortBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [_giftSortBtn setTitle:@"⇅ Сорт" forState:UIControlStateNormal];
        [_giftSortBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        _giftSortBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        _giftSortBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
        _giftSortBtn.layer.cornerRadius = 12;
        [_giftSortBtn addTarget:self action:@selector(giftSortTapped) forControlEvents:UIControlEventTouchUpInside];

        [_giftBar addSubview:_giftSearchField];
        [_giftBar addSubview:_giftSortBtn];
    }
    CGFloat barW = win.bounds.size.width - 28;
    CGFloat barH = 42;
    CGFloat barY = win.bounds.size.height - win.safeAreaInsets.bottom - barH - 12;
    _giftBar.frame = CGRectMake(14, barY, barW, barH);
    _giftSearchField.frame = CGRectMake(14, 4, barW - 102, 34);
    _giftSortBtn.frame = CGRectMake(barW - 82, 6, 74, 30);
    _giftBar.hidden = NO;
    if (_giftBar.superview != win) [win addSubview:_giftBar];
    [win bringSubviewToFront:_giftBar];
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf {
    [tf resignFirstResponder];
    return YES;
}

- (void)collectGiftCellsFrom:(UIView *)root into:(NSMutableArray<UIView *> *)out depth:(int)depth {
    if (!root || depth > 5) return;
    NSString *cls = NSStringFromClass([root class]);
    if ([cls containsString:@"StarGiftItem"] || [cls containsString:@"GiftItem"]) {
        [out addObject:root];
        return;
    }
    for (UIView *sub in root.subviews) {
        [self collectGiftCellsFrom:sub into:out depth:depth + 1];
    }
}

- (NSString *)textInView:(UIView *)v depth:(int)d {
    if (!v || d > 4) return @"";
    NSMutableString *s = [NSMutableString string];
    if (v.accessibilityLabel.length) [s appendFormat:@"%@ ", v.accessibilityLabel];
    if ([v isKindOfClass:[UILabel class]] && ((UILabel *)v).text.length) {
        [s appendFormat:@"%@ ", ((UILabel *)v).text];
    }
    for (UIView *sub in v.subviews) {
        [s appendString:[self textInView:sub depth:d + 1]];
    }
    return s;
}

- (void)giftFilterChanged {
    UIView *container = _giftContainer;
    if (!container) return;
    NSString *q = [[_giftSearchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString] ?: @"";
    NSMutableArray<UIView *> *cells = [NSMutableArray array];
    [self collectGiftCellsFrom:container into:cells depth:0];
    if (cells.count == 0) {
        // Fallback: direct square-like subviews of scrollView
        for (UIView *sub in container.subviews) {
            if (sub.bounds.size.width > 60 && sub.bounds.size.width < 180 && sub.bounds.size.height > 60) {
                [cells addObject:sub];
            }
        }
    }
    for (UIView *cell in cells) {
        if (q.length == 0) {
            cell.alpha = 1.0;
            cell.hidden = NO;
        } else {
            NSString *txt = [[self textInView:cell depth:0] lowercaseString];
            BOOL hit = [txt containsString:q];
            cell.alpha = hit ? 1.0 : 0.12;
        }
    }
}

- (void)giftSortTapped {
    _giftSortMode = (_giftSortMode + 1) % 4;
    NSArray<NSString *> *labels = @[@"⇅ По ум.", @"⇅ # ↑", @"⇅ # ↓", @"⇅ А-Я"];
    [_giftSortBtn setTitle:labels[_giftSortMode] forState:UIControlStateNormal];

    UIView *container = _giftContainer;
    if (!container) return;
    NSMutableArray<UIView *> *cells = [NSMutableArray array];
    [self collectGiftCellsFrom:container into:cells depth:0];
    if (cells.count < 2) {
        fc_show_toast([NSString stringWithFormat:@"Сортировка: %@", labels[_giftSortMode]]);
        return;
    }
    NSMutableArray<NSValue *> *frames = [NSMutableArray arrayWithCapacity:cells.count];
    for (UIView *c in cells) [frames addObject:[NSValue valueWithCGRect:c.frame]];
    // Sort frames top-to-bottom, left-to-right so visual grid stays aligned
    [frames sortUsingComparator:^NSComparisonResult(NSValue *a, NSValue *b) {
        CGRect ra = a.CGRectValue, rb = b.CGRectValue;
        if (fabs(ra.origin.y - rb.origin.y) > 8) return ra.origin.y < rb.origin.y ? NSOrderedAscending : NSOrderedDescending;
        return ra.origin.x < rb.origin.x ? NSOrderedAscending : NSOrderedDescending;
    }];
    NSArray<UIView *> *sorted = [cells sortedArrayUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        NSString *ta = [self textInView:a depth:0];
        NSString *tb = [self textInView:b depth:0];
        if (self->_giftSortMode == 3) return [ta localizedCaseInsensitiveCompare:tb];
        NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:@"#(\\d+)" options:0 error:nil];
        NSTextCheckingResult *ma = [rx firstMatchInString:ta options:0 range:NSMakeRange(0, ta.length)];
        NSTextCheckingResult *mb = [rx firstMatchInString:tb options:0 range:NSMakeRange(0, tb.length)];
        long long na = ma ? [[ta substringWithRange:[ma rangeAtIndex:1]] longLongValue] : 999999999LL;
        long long nb = mb ? [[tb substringWithRange:[mb rangeAtIndex:1]] longLongValue] : 999999999LL;
        if (self->_giftSortMode == 1) return na < nb ? NSOrderedAscending : (na > nb ? NSOrderedDescending : NSOrderedSame);
        if (self->_giftSortMode == 2) return na > nb ? NSOrderedAscending : (na < nb ? NSOrderedDescending : NSOrderedSame);
        return NSOrderedSame;
    }];
    [UIView animateWithDuration:0.25 animations:^{
        for (NSUInteger i = 0; i < sorted.count && i < frames.count; i++) {
            sorted[i].frame = frames[i].CGRectValue;
        }
    }];
    fc_show_toast([NSString stringWithFormat:@"Сортировка подарков: %@", labels[_giftSortMode]]);
}

@end

// ---- Settings Tap Interception & Profile Detection ----------------------------------------------
static void (*orig_vc_viewWillAppear)(id, SEL, BOOL);
static void (*orig_vc_viewDidAppear)(id, SEL, BOOL);

static BOOL fc_is_profile_masks_vc(UIViewController *vc) {
    if (!vc) return NO;
    NSString *clsName = NSStringFromClass([vc class]);
    if ([clsName hasPrefix:@"Fcodegram"]) return NO;
    if (![clsName containsString:@"ItemList"]) return NO;
    NSString *title = vc.title ?: vc.navigationItem.title ?: @"";
    if ([title isEqualToString:@"Kurganium"] ||
        [title isEqualToString:@"missedgram"] ||
        [title isEqualToString:@"Fcodegram"] ||
        [title isEqualToString:@"Profile Masks"] ||
        [title isEqualToString:@"Отображение профилей"] ||
        [title isEqualToString:@"Profile Appearance"]) {
        return YES;
    }
    return NO;
}

static void fc_handle_settings_redirect(UIViewController *vc) {
    if (!fc_is_profile_masks_vc(vc)) return;
    if (g_allow_native_masks_once) {
        g_allow_native_masks_once = NO;
        vc.title = @"Profile Masking";
        return;
    }
    UINavigationController *nav = vc.navigationController;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (nav && nav.topViewController == vc) {
            [nav popViewControllerAnimated:NO];
        }
        fcodegram_present_menu();
    });
}

static void swz_vc_viewWillAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    orig_vc_viewWillAppear(self, _cmd, animated);
    fc_handle_settings_redirect(self);
}

static void swz_vc_viewDidAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    orig_vc_viewDidAppear(self, _cmd, animated);
    fc_handle_settings_redirect(self);
}

// ---- UI Sweep (Shadow Ban hiding + Profile button + Gift Search/Sort — NEVER touches UIWindow bg!) ----
static BOOL fc_view_contains_any_term(UIView *v, NSArray<NSString *> *terms, int depth) {
    if (!v || depth > 5 || terms.count == 0) return NO;
    if ([v isKindOfClass:[UILabel class]]) {
        NSString *t = ((UILabel *)v).text;
        if (t.length > 0) {
            NSString *low = t.lowercaseString;
            for (NSString *term in terms) {
                if (term.length >= 2 && [low containsString:term]) return YES;
            }
        }
    }
    NSString *acc = v.accessibilityLabel;
    if (acc.length > 0) {
        NSString *low = acc.lowercaseString;
        for (NSString *term in terms) {
            if (term.length >= 2 && [low containsString:term]) return YES;
        }
    }
    for (UIView *sub in v.subviews) {
        if (fc_view_contains_any_term(sub, terms, depth + 1)) return YES;
    }
    return NO;
}

static NSString *fc_extract_profile_name(UIView *root, int depth) {
    if (!root || depth > 6) return nil;
    if (root.accessibilityLabel.length >= 2 && root.accessibilityLabel.length <= 48) {
        NSString *lbl = root.accessibilityLabel;
        if (![lbl containsString:@"Back"] && ![lbl containsString:@"Назад"] &&
            ![lbl containsString:@"Edit"] && ![lbl containsString:@"Call"] &&
            ![lbl containsString:@"More"] && ![lbl containsString:@"Search"]) {
            return lbl;
        }
    }
    for (UIView *sub in root.subviews) {
        if (sub.hidden || sub.alpha < 0.1) continue;
        NSString *found = fc_extract_profile_name(sub, depth + 1);
        if (found.length >= 2) return found;
    }
    return nil;
}

static void fc_sweep_view_tree(UIView *root, NSArray<NSString *> *shadowTerms, UIView **foundProfileView, UIView **foundGiftsView, int depth) {
    if (!root || depth > 9 || root.hidden) return;
    NSString *cls = NSStringFromClass([root class]);

    // 1. Detect active Profile screen (PeerInfoScreenImpl) for Shadow Ban button
    if (!*foundProfileView && [cls containsString:@"PeerInfoScreen"]) {
        *foundProfileView = root;
    }

    // 2. Detect active Profile Gifts pane (PeerInfoGifts / GiftsPane) for Gift Search & Sort bar
    if (!*foundGiftsView && ([cls containsString:@"PeerInfoGifts"] || [cls containsString:@"GiftsPane"])) {
        if (root.bounds.size.height > 120 && root.alpha > 0.5) {
            *foundGiftsView = root;
        }
    }

    // 3. Shadow Ban: hide chat list items (main + Archive) and group/DM messages matching banned terms
    if (shadowTerms.count > 0 && ([cls containsString:@"ChatListItem"] || [cls containsString:@"ChatMessageItem"])) {
        BOOL match = fc_view_contains_any_term(root, shadowTerms, 0);
        if (match) {
            root.hidden = YES;
            root.alpha = 0.0;
        }
        return;
    }

    for (UIView *sub in root.subviews) {
        fc_sweep_view_tree(sub, shadowTerms, foundProfileView, foundGiftsView, depth + 1);
    }
}

static void fc_run_ui_sweep(void) {
    FcodegramConfig cfg;
    fc_config_get(&cfg);
    NSArray<NSString *> *rawTerms = cfg.shadow_ban_enabled ? fcodegram_get_shadow_terms() : @[];
    NSMutableArray<NSString *> *lowerTerms = [NSMutableArray arrayWithCapacity:rawTerms.count];
    for (NSString *t in rawTerms) {
        NSString *c = [[t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
        if ([c hasPrefix:@"@"]) c = [c substringFromIndex:1];
        if (c.length >= 2) [lowerTerms addObject:c];
    }

    UIWindow *win = fc_app_key_window();
    if (!win) return;

    UIView *profileView = nil;
    UIView *giftsView = nil;
    fc_sweep_view_tree(win, lowerTerms, &profileView, &giftsView, 0);

    if (profileView) {
        NSString *name = fc_extract_profile_name(profileView, 0);
        if (name.length >= 2) g_active_profile_label = name;
        [[FcodegramOverlayManager shared] updateProfileShadowButtonForName:g_active_profile_label visible:YES];
    } else {
        [[FcodegramOverlayManager shared] updateProfileShadowButtonForName:nil visible:NO];
    }

    [[FcodegramOverlayManager shared] updateGiftSearchBarForContainer:giftsView visible:(giftsView != nil)];
}

// ---- Gesture Handler (2-finger double tap opens Fcodegram Menu, NEVER blocks 1-finger taps) -----
@interface FcodegramGestureHandler : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)handleMenuGesture:(UITapGestureRecognizer *)gr;
@end

@implementation FcodegramGestureHandler
+ (instancetype)shared {
    static FcodegramGestureHandler *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ inst = [FcodegramGestureHandler new]; });
    return inst;
}
- (void)handleMenuGesture:(UITapGestureRecognizer *)gr {
    if (gr.state == UIGestureRecognizerStateEnded) {
        fcodegram_present_menu();
    }
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
@end

static void fc_install_gestures_and_timer(void) {
    static BOOL timerStarted = NO;
    if (!timerStarted) {
        timerStarted = YES;
        [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:YES block:^(__unused NSTimer *t) {
            fc_run_ui_sweep();
        }];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIWindow *win = fc_app_key_window();
        if (!win) return;
        BOOL exists = NO;
        for (UIGestureRecognizer *g in win.gestureRecognizers) {
            if ([g.name isEqualToString:@"FcodegramMenuGesture"]) { exists = YES; break; }
        }
        if (!exists) {
            UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
                initWithTarget:[FcodegramGestureHandler shared]
                        action:@selector(handleMenuGesture:)];
            tap.numberOfTouchesRequired = 2;
            tap.numberOfTapsRequired = 2;
            tap.cancelsTouchesInView = NO;
            tap.delaysTouchesBegan = NO;
            tap.delaysTouchesEnded = NO;
            tap.delegate = [FcodegramGestureHandler shared];
            tap.name = @"FcodegramMenuGesture";
            [win addGestureRecognizer:tap];
        }
    });
}

static void fc_swizzle_inst(Class cls, SEL sel, IMP newImp, IMP *outOrig) {
    if (!cls) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    *outOrig = method_getImplementation(m);
    method_setImplementation(m, newImp);
}

static void fc_swizzle_cls(Class cls, SEL sel, IMP newImp, IMP *outOrig) {
    if (!cls) return;
    Method m = class_getClassMethod(cls, sel);
    if (!m) return;
    *outOrig = method_getImplementation(m);
    method_setImplementation(m, newImp);
}

__attribute__((constructor))
static void fcodegram_tweak_init(void) {
    @autoreleasepool {
        fcodegram_load_config();
        fc_set_deleted_callback(fc_on_deleted_msg_c);

        // Outgoing MTProto Hooks
        Class outCls = NSClassFromString(@"MTOutgoingMessage");
        fc_swizzle_inst(outCls,
                        @selector(initWithData:metadata:additionalDebugDescription:shortMetadata:),
                        (IMP)swz_out_init4, (IMP *)&orig_out_init4);
        fc_swizzle_inst(outCls,
                        @selector(initWithData:metadata:additionalDebugDescription:shortMetadata:messageId:messageSeqNo:),
                        (IMP)swz_out_init6, (IMP *)&orig_out_init6);

        // Incoming MTProto Hooks (covers gzip_packed, containers, RPC results, and raw updates!)
        Class gzipCls = NSClassFromString(@"MTGzip");
        fc_swizzle_cls(gzipCls, @selector(decompress:), (IMP)swz_gzip_decomp1, (IMP *)&orig_gzip_decomp1);
        fc_swizzle_cls(gzipCls, @selector(decompress:maxOutputLength:), (IMP)swz_gzip_decomp2, (IMP *)&orig_gzip_decomp2);

        Class parserCls = NSClassFromString(@"MTInternalMessageParser");
        fc_swizzle_cls(parserCls, @selector(parseMessage:), (IMP)swz_parser_parse, (IMP *)&orig_parser_parse);

        Class rpcCls = NSClassFromString(@"MTRpcResultMessage");
        fc_swizzle_inst(rpcCls, @selector(initWithRequestMessageId:data:), (IMP)swz_rpc_init, (IMP *)&orig_rpc_init);

        Class mtMsgCls = NSClassFromString(@"MTMessage");
        fc_swizzle_inst(mtMsgCls, @selector(initWithMessageId:seqNo:data:), (IMP)swz_mtmsg_init, (IMP *)&orig_mtmsg_init);

        Class inCls = NSClassFromString(@"MTIncomingMessage");
        fc_swizzle_inst(inCls,
                        @selector(initWithMessageId:seqNo:authKeyId:sessionId:salt:timestamp:size:body:),
                        (IMP)swz_in_init, (IMP *)&orig_in_init);

        // UI Rebrand ("missedgram" / "Kurganium" -> "Fcodegram")
        Class concreteAttrCls = NSClassFromString(@"NSConcreteAttributedString") ?: [NSAttributedString class];
        fc_swizzle_inst(concreteAttrCls, @selector(initWithString:attributes:), (IMP)swz_attr_init, (IMP *)&orig_attr_init);
        fc_swizzle_inst([UILabel class], @selector(setText:), (IMP)swz_label_setText, (IMP *)&orig_label_setText);

        // Settings Tap -> Benzinogram-style Fcodegram Menu
        fc_swizzle_inst([UIViewController class], @selector(viewWillAppear:), (IMP)swz_vc_viewWillAppear, (IMP *)&orig_vc_viewWillAppear);
        fc_swizzle_inst([UIViewController class], @selector(viewDidAppear:), (IMP)swz_vc_viewDidAppear, (IMP *)&orig_vc_viewDidAppear);

        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(__unused NSNotification *note) {
                        fc_install_gestures_and_timer();
                    }];
        fc_install_gestures_and_timer();
    }
}
