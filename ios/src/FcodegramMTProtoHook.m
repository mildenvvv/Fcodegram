// Fcodegram v2.0 for iOS — Objective-C Runtime Hooks
// - MtProtoKitFramework MTOutgoingMessage & MTIncomingMessage hooks (Layer 227)
// - Rename "missedgram" / "Kurganium" -> "Fcodegram" in Settings & UI
// - Intercept Settings -> Fcodegram row tap to open Benzinogram-style Fcodegram Menu
// - Anti-Delete persistent store + visual dim & broom icon (🧹)
// - Shadow Ban filter across DMs, Groups, Channels, and Archive
// - Hide Birthday Banner (MTProto + UI) & Benzinogram OLED Dark Theme
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "fcodegram_ios_tl.h"

extern void fcodegram_present_menu(void);

static NSString *const kFcodegramConfigKey      = @"fcodegram.config.v2";
static NSString *const kFcodegramShadowTermsKey = @"fcodegram.shadow_terms.v2";
static NSString *const kFcodegramDeletedKey     = @"fcodegram.deleted_msgs.v2";
static NSString *const kKurganiumMaskKey        = @"kurganium.maskUsername.v1";

static BOOL g_allow_native_masks_once = NO;

void fcodegram_set_allow_native_masks_once(BOOL allow) {
    g_allow_native_masks_once = allow;
}

// ---- Shadow Ban Terms (usernames / names / IDs) -------------------------------------------------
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
        if (saved[@"gift_multi_count"]) cfg.gift_multi_count = [saved[@"gift_multi_count"] intValue];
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
        @"gift_multi_count":       @(copy.gift_multi_count),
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

// ---- MTOutgoingMessage Swizzle (Outgoing MTProto TL Hook) ---------------------------------------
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
        // Harmless help.getNearestDc#1fb33026 keeps MTRequestMessageService balanced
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

// ---- MTIncomingMessage Swizzle (Incoming MTProto TL Hook) ---------------------------------------
static id (*orig_in_init)(id, SEL, int64_t, int32_t, int64_t, int64_t, int64_t, NSTimeInterval, NSInteger, id);

static id swz_in_init(id self, SEL _cmd, int64_t mid, int32_t seq, int64_t authKeyId, int64_t sessionId, int64_t salt, NSTimeInterval ts, NSInteger size, id body) {
    if ([body isKindOfClass:[NSData class]]) {
        NSData *raw = (NSData *)body;
        if (raw.length >= 8 && (raw.length & 3) == 0) {
            NSMutableData *mut = [raw mutableCopy];
            uint32_t ctor = 0;
            int rewrites = fc_process_incoming_tl((uint8_t *)mut.mutableBytes, mut.length, &ctor);
            if (rewrites > 0) {
                fc_append_log([NSString stringWithFormat:@"IN  REWRITE ctor=0x%08x count=%d", ctor, rewrites]);
                body = mut;
            }
        }
    }
    return orig_in_init(self, _cmd, mid, seq, authKeyId, sessionId, salt, ts, size, body);
}

// ---- UI Branding Hook ("missedgram" / "Kurganium" -> "Fcodegram") -------------------------------
static NSString *fc_rebrand_string(NSString *str) {
    if (!str) return nil;
    NSUInteger len = str.length;
    // Ultra-fast length gate so 99.9% of strings pay ~1ns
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

// ---- Settings Tap Interception (Tapping "Fcodegram" / old "missedgram" opens Benzinogram Menu) --
static void (*orig_vc_viewWillAppear)(id, SEL, BOOL);

static BOOL fc_is_profile_masks_vc(UIViewController *vc) {
    if (!vc) return NO;
    NSString *title = vc.title ?: vc.navigationItem.title;
    if (title && ([title isEqualToString:@"Kurganium"] ||
                  [title isEqualToString:@"missedgram"] ||
                  [title isEqualToString:@"Fcodegram"])) {
        NSString *clsName = NSStringFromClass([vc class]);
        // Only match Telegram's ItemListController (not our own FcodegramMenuController!)
        if (![clsName hasPrefix:@"Fcodegram"] && [clsName containsString:@"ItemList"]) {
            return YES;
        }
    }
    return NO;
}

static void swz_vc_viewWillAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    orig_vc_viewWillAppear(self, _cmd, animated);
    if (fc_is_profile_masks_vc(self)) {
        if (g_allow_native_masks_once) {
            g_allow_native_masks_once = NO;
            self.title = @"Profile Masking";
            return;
        }
        // Redirect tap on Settings -> "Fcodegram" (ex-missedgram) directly to our Benzinogram menu!
        UINavigationController *nav = self.navigationController;
        if (nav) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [nav popViewControllerAnimated:NO];
                fcodegram_present_menu();
            });
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{
                fcodegram_present_menu();
            });
        }
    }
}

// ---- UI Sweep (Shadow Ban hiding + Birthday banner hiding + Benzinogram OLED tint) --------------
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

static void fc_sweep_view_tree(UIView *root, NSArray<NSString *> *shadowTerms, BOOL hideBdays, BOOL oledTheme, int depth) {
    if (!root || depth > 8) return;
    NSString *cls = NSStringFromClass([root class]);

    // 1. Hide Birthday Banner in Chat List / Profiles if cached in Postbox
    if (hideBdays && ([cls containsString:@"Birthday"] || [cls containsString:@"Notice"])) {
        if ([cls containsString:@"Birthday"]) {
            root.hidden = YES;
            return;
        }
    }

    // 2. Shadow Ban: hide chat list items (main + Archive) and message items matching banned terms
    if (shadowTerms.count > 0 && ([cls containsString:@"ChatListItem"] || [cls containsString:@"ChatMessageItem"])) {
        BOOL match = fc_view_contains_any_term(root, shadowTerms, 0);
        if (match && !root.hidden) {
            root.hidden = YES;
            root.alpha = 0.0;
        }
        return;
    }

    // 3. Benzinogram OLED pure black window tint
    if (oledTheme && depth == 0 && [root isKindOfClass:[UIWindow class]]) {
        root.backgroundColor = [UIColor blackColor];
    }

    for (UIView *sub in root.subviews) {
        fc_sweep_view_tree(sub, shadowTerms, hideBdays, oledTheme, depth + 1);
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
    if (lowerTerms.count == 0 && !cfg.hide_birthdays && !cfg.benzinogram_oled_theme) return;

    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *win in ((UIWindowScene *)scene).windows) {
            if (win.hidden) continue;
            fc_sweep_view_tree(win, lowerTerms, cfg.hide_birthdays, cfg.benzinogram_oled_theme, 0);
        }
    }
}

// ---- Gesture Handler (2-finger double tap opens Benzinogram-style Fcodegram Menu) ---------------
@interface FcodegramGestureHandler : NSObject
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
@end

static void fc_install_gestures_and_timer(void) {
    static BOOL timerStarted = NO;
    if (!timerStarted) {
        timerStarted = YES;
        [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(__unused NSTimer *t) {
            fc_run_ui_sweep();
        }];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *win in ((UIWindowScene *)scene).windows) {
                if (!win.isKeyWindow) continue;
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
                    tap.name = @"FcodegramMenuGesture";
                    [win addGestureRecognizer:tap];
                }
            }
        }
    });
}

static void fc_swizzle(Class cls, SEL sel, IMP newImp, IMP *outOrig) {
    if (!cls) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    *outOrig = method_getImplementation(m);
    method_setImplementation(m, newImp);
}

__attribute__((constructor))
static void fcodegram_tweak_init(void) {
    @autoreleasepool {
        fcodegram_load_config();
        fc_set_deleted_callback(fc_on_deleted_msg_c);

        // MTProto Layer 227 Hooks
        Class outCls = NSClassFromString(@"MTOutgoingMessage");
        fc_swizzle(outCls,
                   @selector(initWithData:metadata:additionalDebugDescription:shortMetadata:),
                   (IMP)swz_out_init4, (IMP *)&orig_out_init4);
        fc_swizzle(outCls,
                   @selector(initWithData:metadata:additionalDebugDescription:shortMetadata:messageId:messageSeqNo:),
                   (IMP)swz_out_init6, (IMP *)&orig_out_init6);

        Class inCls = NSClassFromString(@"MTIncomingMessage");
        fc_swizzle(inCls,
                   @selector(initWithMessageId:seqNo:authKeyId:sessionId:salt:timestamp:size:body:),
                   (IMP)swz_in_init, (IMP *)&orig_in_init);

        // UI Rebrand ("missedgram" / "Kurganium" -> "Fcodegram")
        Class concreteAttrCls = NSClassFromString(@"NSConcreteAttributedString") ?: [NSAttributedString class];
        fc_swizzle(concreteAttrCls,
                   @selector(initWithString:attributes:),
                   (IMP)swz_attr_init, (IMP *)&orig_attr_init);
        fc_swizzle([UILabel class],
                   @selector(setText:),
                   (IMP)swz_label_setText, (IMP *)&orig_label_setText);

        // Settings Tap -> Benzinogram-style Fcodegram Menu
        fc_swizzle([UIViewController class],
                   @selector(viewWillAppear:),
                   (IMP)swz_vc_viewWillAppear, (IMP *)&orig_vc_viewWillAppear);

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
