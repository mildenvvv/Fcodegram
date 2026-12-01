// Fcodegram for iOS — Objective-C Runtime Hooks (MtProtoKitFramework + Kurganium ProfileMaskStore bridge)
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import "fcodegram_ios_tl.h"

extern void fcodegram_present_menu(void);

static NSString *const kFcodegramConfigKey = @"fcodegram.config.v1";
static NSString *const kKurganiumMaskKey   = @"kurganium.maskUsername.v1";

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

// ---- Persistence (NSUserDefaults <-> C FcodegramConfig + Kurganium ProfileMaskStore) ------------
void fcodegram_load_config(void) {
    FcodegramConfig cfg;
    fc_config_set_defaults(&cfg);

    NSDictionary *saved = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kFcodegramConfigKey];
    if ([saved isKindOfClass:[NSDictionary class]]) {
        if (saved[@"always_offline"])       cfg.always_offline       = [saved[@"always_offline"] boolValue];
        if (saved[@"no_phone_on_add"])      cfg.no_phone_on_add      = [saved[@"no_phone_on_add"] boolValue];
        if (saved[@"profile_mask_enabled"]) cfg.profile_mask_enabled = [saved[@"profile_mask_enabled"] boolValue];
        if (saved[@"block_typing"])         cfg.block_typing         = [saved[@"block_typing"] boolValue];
        if (saved[@"block_read_receipts"])  cfg.block_read_receipts  = [saved[@"block_read_receipts"] boolValue];
        if (saved[@"local_drafts"])         cfg.local_drafts         = [saved[@"local_drafts"] boolValue];
        if (saved[@"strip_noforwards"])     cfg.strip_noforwards     = [saved[@"strip_noforwards"] boolValue];
        if (saved[@"disable_ttl"])          cfg.disable_ttl          = [saved[@"disable_ttl"] boolValue];
        if (saved[@"disable_spoilers"])     cfg.disable_spoilers     = [saved[@"disable_spoilers"] boolValue];
        if (saved[@"disable_ads_telegram"]) cfg.disable_ads_telegram = [saved[@"disable_ads_telegram"] boolValue];
        if (saved[@"disable_ads_proxy"])    cfg.disable_ads_proxy    = [saved[@"disable_ads_proxy"] boolValue];
        if (saved[@"hide_stories"])         cfg.hide_stories         = [saved[@"hide_stories"] boolValue];
        if (saved[@"gift_slug_render"])     cfg.gift_slug_render     = [saved[@"gift_slug_render"] boolValue];
        if (saved[@"mtproto_logger"])       cfg.mtproto_logger       = [saved[@"mtproto_logger"] boolValue];
    }

    NSString *mask = [[NSUserDefaults standardUserDefaults] stringForKey:kKurganiumMaskKey] ?: @"";
    strlcpy(cfg.profile_mask_username, mask.UTF8String, sizeof(cfg.profile_mask_username));
    fc_config_update(&cfg);
}

void fcodegram_save_config(const FcodegramConfig *cfg) {
    if (!cfg) return;
    fc_config_update(cfg);
    NSDictionary *dict = @{
        @"always_offline":       @(cfg->always_offline),
        @"no_phone_on_add":      @(cfg->no_phone_on_add),
        @"profile_mask_enabled": @(cfg->profile_mask_enabled),
        @"block_typing":         @(cfg->block_typing),
        @"block_read_receipts":  @(cfg->block_read_receipts),
        @"local_drafts":         @(cfg->local_drafts),
        @"strip_noforwards":     @(cfg->strip_noforwards),
        @"disable_ttl":          @(cfg->disable_ttl),
        @"disable_spoilers":     @(cfg->disable_spoilers),
        @"disable_ads_telegram": @(cfg->disable_ads_telegram),
        @"disable_ads_proxy":    @(cfg->disable_ads_proxy),
        @"hide_stories":         @(cfg->hide_stories),
        @"gift_slug_render":     @(cfg->gift_slug_render),
        @"mtproto_logger":       @(cfg->mtproto_logger),
    };
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:dict forKey:kFcodegramConfigKey];
    NSString *mask = [NSString stringWithUTF8String:cfg->profile_mask_username];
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
        // Replace blocked request body with harmless help.getNearestDc#1fb33026 so MTRequestMessageService stays balanced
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

// ---- Gesture Handler (2-finger double tap opens Patchgram-style Fcodegram Menu) -----------------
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

static void fc_install_gestures(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *win in ((UIWindowScene *)scene).windows) {
                if (!win.isKeyWindow) continue;
                BOOL exists = NO;
                for (UIGestureRecognizer *g in win.gestureRecognizers) {
                    if ([g.name isEqualToString:@"FcodegramMenuGesture"]) { exists = YES; break; }
                }
                if (!exists) {
                    // 2-finger double tap opens Fcodegram menu (does NOT collide with Kurganium's 3-tap Profile Mask!)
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

        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(__unused NSNotification *note) {
                        fc_install_gestures();
                    }];
        fc_install_gestures();
    }
}
