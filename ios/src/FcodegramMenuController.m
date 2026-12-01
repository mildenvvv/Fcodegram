// Fcodegram for iOS — Native Patchgram-styled In-App Settings Menu (UIKit)
// 5 Patchgram sections (Accounts, Messages, Optimizations, Gifts, Misc) + Kurganium Profile Masking & Gift Slug Renderer
#import <UIKit/UIKit.h>
#import "fcodegram_ios_tl.h"

extern void fcodegram_save_config(const FcodegramConfig *cfg);

@interface FcodegramMenuController : UITableViewController
@end

@implementation FcodegramMenuController {
    FcodegramConfig _cfg;
    NSArray<NSDictionary *> *_sections;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        fc_config_get(&_cfg);
        self.title = @"Fcodegram";
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.094 green:0.094 blue:0.102 alpha:1.0];
    self.tableView.backgroundColor = self.view.backgroundColor;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                             target:self
                             action:@selector(closeTapped)];
    [self reloadModel];
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)reloadModel {
    fc_config_get(&_cfg);
    NSString *maskVal = _cfg.profile_mask_username[0]
        ? [NSString stringWithFormat:@"@%s", _cfg.profile_mask_username]
        : @"Не задана (тап для настройки)";

    _sections = @[
        @{
            @"title": @"ACCOUNTS",
            @"rows": @[
                @{@"title": @"Always offline", @"sub": @"account.updateStatus → offline", @"key": @"always_offline", @"type": @"switch", @"val": @(_cfg.always_offline)},
                @{@"title": @"Don't share phone on add", @"sub": @"contacts.addContact privacy", @"key": @"no_phone_on_add", @"type": @"switch", @"val": @(_cfg.no_phone_on_add)},
                @{@"title": @"Profile Masking (Kurganium)", @"sub": maskVal, @"key": @"profile_mask_username", @"type": @"action"},
            ]
        },
        @{
            @"title": @"MESSAGES",
            @"rows": @[
                @{@"title": @"Block typing activity", @"sub": @"messages.setTyping", @"key": @"block_typing", @"type": @"switch", @"val": @(_cfg.block_typing)},
                @{@"title": @"Block read receipts", @"sub": @"messages.readHistory / channels", @"key": @"block_read_receipts", @"type": @"switch", @"val": @(_cfg.block_read_receipts)},
                @{@"title": @"Local drafts", @"sub": @"Не синхронизировать черновики", @"key": @"local_drafts", @"type": @"switch", @"val": @(_cfg.local_drafts)},
                @{@"title": @"Copy/save protect content", @"sub": @"Снимает запрет копирования (noforwards)", @"key": @"strip_noforwards", @"type": @"switch", @"val": @(_cfg.strip_noforwards)},
                @{@"title": @"Disable media spoilers", @"sub": @"Показывает фото/видео без спойлера", @"key": @"disable_spoilers", @"type": @"switch", @"val": @(_cfg.disable_spoilers)},
                @{@"title": @"Disable TTL timers", @"sub": @"Сброс таймеров самоуничтожения", @"key": @"disable_ttl", @"type": @"switch", @"val": @(_cfg.disable_ttl)},
            ]
        },
        @{
            @"title": @"OPTIMIZATIONS",
            @"rows": @[
                @{@"title": @"Disable Telegram Ads", @"sub": @"messages.getSponsoredMessages", @"key": @"disable_ads_telegram", @"type": @"switch", @"val": @(_cfg.disable_ads_telegram)},
                @{@"title": @"Disable Proxy Sponsor", @"sub": @"help.getPromoData", @"key": @"disable_ads_proxy", @"type": @"switch", @"val": @(_cfg.disable_ads_proxy)},
                @{@"title": @"Hide Stories", @"sub": @"Блокирует stories.* запросы", @"key": @"hide_stories", @"type": @"switch", @"val": @(_cfg.hide_stories)},
            ]
        },
        @{
            @"title": @"GIFTS",
            @"rows": @[
                @{@"title": @"Gift Slug Renderer (Kurganium)", @"sub": @"t.me/nft/<Slug>-<Num> · Новые официальные подарки всегда работают", @"key": @"gift_slug_render", @"type": @"switch", @"val": @(_cfg.gift_slug_render)},
            ]
        },
        @{
            @"title": @"MISC",
            @"rows": @[
                @{@"title": @"MTProto TL Logger", @"sub": @"Documents/FcodegramMTProto.log", @"key": @"mtproto_logger", @"type": @"switch", @"val": @(_cfg.mtproto_logger)},
                @{@"title": @"Сбросить настройки по умолчанию", @"sub": @"Вернуть стандартные переключатели", @"key": @"reset", @"type": @"action"},
            ]
        },
    ];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)_sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[_sections[section][@"rows"] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _sections[section][@"title"];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = _sections[indexPath.section][@"rows"][indexPath.row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = [UIColor colorWithRed:0.133 green:0.133 blue:0.145 alpha:1.0];
    cell.textLabel.text = row[@"title"];
    cell.textLabel.textColor = [UIColor whiteColor];
    cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    cell.detailTextLabel.text = row[@"sub"];
    cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.62 alpha:1.0];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:12];

    if ([row[@"type"] isEqualToString:@"switch"]) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = [row[@"val"] boolValue];
        sw.onTintColor = [UIColor colorWithRed:0.039 green:0.518 blue:1.0 alpha:1.0];
        sw.accessibilityIdentifier = row[@"key"];
        [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    } else {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (void)switchChanged:(UISwitch *)sw {
    NSString *k = sw.accessibilityIdentifier;
    BOOL v = sw.on;
    if ([k isEqualToString:@"always_offline"])       _cfg.always_offline = v;
    else if ([k isEqualToString:@"no_phone_on_add"]) _cfg.no_phone_on_add = v;
    else if ([k isEqualToString:@"block_typing"])    _cfg.block_typing = v;
    else if ([k isEqualToString:@"block_read_receipts"]) _cfg.block_read_receipts = v;
    else if ([k isEqualToString:@"local_drafts"])    _cfg.local_drafts = v;
    else if ([k isEqualToString:@"strip_noforwards"]) _cfg.strip_noforwards = v;
    else if ([k isEqualToString:@"disable_spoilers"]) _cfg.disable_spoilers = v;
    else if ([k isEqualToString:@"disable_ttl"])     _cfg.disable_ttl = v;
    else if ([k isEqualToString:@"disable_ads_telegram"]) _cfg.disable_ads_telegram = v;
    else if ([k isEqualToString:@"disable_ads_proxy"]) _cfg.disable_ads_proxy = v;
    else if ([k isEqualToString:@"hide_stories"])    _cfg.hide_stories = v;
    else if ([k isEqualToString:@"gift_slug_render"]) _cfg.gift_slug_render = v;
    else if ([k isEqualToString:@"mtproto_logger"])  _cfg.mtproto_logger = v;
    fcodegram_save_config(&_cfg);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *row = _sections[indexPath.section][@"rows"][indexPath.row];
    NSString *key = row[@"key"];
    if ([key isEqualToString:@"profile_mask_username"]) {
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Profile Masking"
                                                                    message:@"Введи @username маски для Kurganium ProfileMaskStore (также работает тройной тап)"
                                                             preferredStyle:UIAlertControllerStyleAlert];
        [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
            tf.placeholder = @"username (без @)";
            tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
            tf.autocorrectionType = UITextAutocorrectionTypeNo;
            if (self->_cfg.profile_mask_username[0]) {
                tf.text = [NSString stringWithUTF8String:self->_cfg.profile_mask_username];
            }
        }];
        [ac addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
        [ac addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *act) {
            NSString *val = [ac.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
            if ([val hasPrefix:@"@"]) val = [val substringFromIndex:1];
            strlcpy(self->_cfg.profile_mask_username, val.UTF8String, sizeof(self->_cfg.profile_mask_username));
            fcodegram_save_config(&self->_cfg);
            [self reloadModel];
        }]];
        [self presentViewController:ac animated:YES completion:nil];
    } else if ([key isEqualToString:@"reset"]) {
        fc_config_set_defaults(&_cfg);
        fcodegram_save_config(&_cfg);
        [self reloadModel];
    }
}

@end

static UIViewController *fc_top_vc(void) {
    UIWindow *keyWin = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isKeyWindow) { keyWin = w; break; }
        }
        if (keyWin) break;
    }
    UIViewController *vc = keyWin.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

void fcodegram_present_menu(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = fc_top_vc();
        if (!top || [top isKindOfClass:[UINavigationController class]] &&
            [[((UINavigationController *)top) topViewController] isKindOfClass:[FcodegramMenuController class]]) {
            return;
        }
        FcodegramMenuController *menu = [[FcodegramMenuController alloc] init];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:menu];
        nav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [top presentViewController:nav animated:YES completion:nil];
    });
}
