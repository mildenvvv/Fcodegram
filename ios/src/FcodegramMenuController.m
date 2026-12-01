// Fcodegram v2.0 for iOS — Native Benzinogram-Style In-App Settings UI (UIKit, iOS 15+)
// Pure OLED black (#000000), charcoal inset-grouped cards (#161618), white SF outline icons,
// green iOS switches (#34C759), drill-down sections matching the Benzinogram screenshots.
#import <UIKit/UIKit.h>
#import "fcodegram_ios_tl.h"

extern void fcodegram_save_config(const FcodegramConfig *cfg);
extern NSArray<NSString *> *fcodegram_get_shadow_terms(void);
extern void fcodegram_set_shadow_terms(NSArray<NSString *> *terms);
extern NSArray<NSDictionary *> *fcodegram_get_deleted_records(void);
extern void fcodegram_clear_deleted_records(void);
extern void fcodegram_set_allow_native_masks_once(BOOL allow);

static UIColor *fc_bg_oled(void)    { return [UIColor blackColor]; }
static UIColor *fc_card_bg(void)    { return [UIColor colorWithRed:0.086 green:0.086 blue:0.094 alpha:1.0]; } // #161618
static UIColor *fc_sep_color(void)  { return [UIColor colorWithRed:0.155 green:0.155 blue:0.168 alpha:1.0]; } // #27272B
static UIColor *fc_sub_color(void)  { return [UIColor colorWithWhite:0.56 alpha:1.0]; }
static UIColor *fc_green_sw(void)   { return [UIColor colorWithRed:0.204 green:0.780 blue:0.349 alpha:1.0]; } // #34C759

static UIImage *fc_sf_icon(NSString *name) {
    UIImageSymbolConfiguration *sym = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightRegular];
    UIImage *img = [UIImage systemImageNamed:name withConfiguration:sym];
    return [img imageWithTintColor:[UIColor whiteColor] renderingMode:UIImageRenderingModeAlwaysOriginal];
}

static void fc_style_nav(UINavigationController *nav) {
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    UINavigationBarAppearance *app = [[UINavigationBarAppearance alloc] init];
    [app configureWithOpaqueBackground];
    app.backgroundColor = fc_bg_oled();
    app.shadowColor = [UIColor clearColor];
    app.titleTextAttributes = @{
        NSForegroundColorAttributeName: [UIColor whiteColor],
        NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold],
    };
    nav.navigationBar.standardAppearance = app;
    nav.navigationBar.scrollEdgeAppearance = app;
    nav.navigationBar.tintColor = [UIColor whiteColor];
}

// =================================================================================================
// Shadow Ban Management Sub-Screen
// =================================================================================================
@interface FcodegramShadowBanController : UITableViewController
@end

@implementation FcodegramShadowBanController {
    NSMutableArray<NSString *> *_terms;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        self.title = @"Shadow Ban";
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        _terms = [fcodegram_get_shadow_terms() mutableCopy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = fc_bg_oled();
    self.tableView.backgroundColor = fc_bg_oled();
    self.tableView.separatorColor = fc_sep_color();
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                             target:self
                             action:@selector(addTapped)];
}

- (void)addTapped {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Добавить в Shadow Ban"
                                                                message:@"Введи User ID, @username или имя. Пользователь скроется из ЛС, групп и архива."
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"@username / ID / Имя";
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Скрыть" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        NSString *val = [ac.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
        if (val.length > 0 && ![self->_terms containsObject:val]) {
            [self->_terms addObject:val];
            fcodegram_set_shadow_terms(self->_terms);
            [self.tableView reloadData];
        }
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 1; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return MAX((NSInteger)_terms.count, 1); }

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return @"Скрывает сообщения и диалоги выбранных пользователей в ЛС, группах и архиве. Свайп влево для удаления.";
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = fc_card_bg();
    if (_terms.count == 0) {
        cell.textLabel.text = @"Список пуст — нажми + чтобы скрыть";
        cell.textLabel.textColor = fc_sub_color();
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        cell.textLabel.text = _terms[ip.row];
        cell.textLabel.textColor = [UIColor whiteColor];
        cell.imageView.image = fc_sf_icon(@"eye.slash");
    }
    return cell;
}

- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip {
    return _terms.count > 0;
}

- (void)tableView:(UITableView *)tv commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)ip {
    if (style == UITableViewCellEditingStyleDelete && ip.row < (NSInteger)_terms.count) {
        [_terms removeObjectAtIndex:ip.row];
        fcodegram_set_shadow_terms(_terms);
        [tv reloadData];
    }
}

@end

// =================================================================================================
// Saved Deleted Messages Log Sub-Screen (🧹)
// =================================================================================================
@interface FcodegramDeletedLogController : UITableViewController
@end

@implementation FcodegramDeletedLogController {
    NSArray<NSDictionary *> *_records;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        self.title = @"Удалённые 🧹";
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        _records = fcodegram_get_deleted_records();
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = fc_bg_oled();
    self.tableView.backgroundColor = fc_bg_oled();
    self.tableView.separatorColor = fc_sep_color();
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"Очистить"
                style:UIBarButtonItemStylePlain
               target:self
               action:@selector(clearTapped)];
}

- (void)clearTapped {
    fcodegram_clear_deleted_records();
    _records = @[];
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return MAX((NSInteger)_records.count, 1); }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = fc_card_bg();
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (_records.count == 0) {
        cell.textLabel.text = @"Пока нет перехваченных удалений";
        cell.textLabel.textColor = fc_sub_color();
    } else {
        NSDictionary *r = _records[ip.row];
        long long ch = [r[@"ch"] longLongValue];
        int mid = [r[@"id"] intValue];
        NSDate *dt = [NSDate dateWithTimeIntervalSince1970:[r[@"ts"] doubleValue]];
        NSDateFormatter *df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"dd.MM HH:mm:ss";
        cell.textLabel.text = ch ? [NSString stringWithFormat:@"🧹 Канал %lld · msg #%d", ch, mid]
                                 : [NSString stringWithFormat:@"🧹 Чат · msg #%d", mid];
        cell.textLabel.textColor = [UIColor whiteColor];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"Сохранено от удаления: %@", [df stringFromDate:dt]];
        cell.detailTextLabel.textColor = fc_sub_color();
    }
    return cell;
}

@end

// =================================================================================================
// Benzinogram-Style Section Detail Controller (Accounts / Messages / Gifts / Appearance / Misc / Settings)
// =================================================================================================
@interface FcodegramSectionController : UITableViewController
- (instancetype)initWithSectionId:(NSString *)secId title:(NSString *)title;
@end

@implementation FcodegramSectionController {
    NSString *_secId;
    FcodegramConfig _cfg;
    NSArray<NSDictionary *> *_groups;
}

- (instancetype)initWithSectionId:(NSString *)secId title:(NSString *)title {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _secId = [secId copy];
        self.title = title;
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = fc_bg_oled();
    self.tableView.backgroundColor = fc_bg_oled();
    self.tableView.separatorColor = fc_sep_color();
    [self reloadGroups];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadGroups];
}

- (void)reloadGroups {
    fc_config_get(&_cfg);
    if ([_secId isEqualToString:@"accounts"]) {
        NSString *maskSub = _cfg.profile_mask_username[0]
            ? [NSString stringWithFormat:@"@%s", _cfg.profile_mask_username]
            : @"Не задана";
        NSString *sbSub = [NSString stringWithFormat:@"Скрыто пользователей: %lu", (unsigned long)fcodegram_get_shadow_terms().count];
        _groups = @[
            @{@"header": @"", @"rows": @[
                @{@"title": @"Unlimited accounts", @"icon": @"infinity", @"key": @"unlimited_accounts", @"type": @"switch", @"val": @(_cfg.unlimited_accounts)},
                @{@"title": @"Always offline", @"icon": @"moon", @"key": @"always_offline", @"type": @"switch", @"val": @(_cfg.always_offline)},
                @{@"title": @"Don't share phone on add", @"icon": @"phone.down", @"key": @"no_phone_on_add", @"type": @"switch", @"val": @(_cfg.no_phone_on_add)},
            ]},
            @{@"header": @"PROFILE INFO", @"rows": @[
                @{@"title": @"Show Profile ID", @"icon": @"person.text.rectangle", @"key": @"show_profile_id", @"type": @"switch", @"val": @(_cfg.show_profile_id)},
                @{@"title": @"Show Data Center", @"icon": @"server.rack", @"key": @"show_dc", @"type": @"switch", @"val": @(_cfg.show_dc)},
                @{@"title": @"Hide Self Phone", @"icon": @"phone.fill.badge.minus", @"key": @"hide_self_phone", @"type": @"switch", @"val": @(_cfg.hide_self_phone)},
            ]},
            @{@"header": @"PRIVACY & MASKS", @"rows": @[
                @{@"title": @"Shadow Ban", @"sub": sbSub, @"icon": @"eye.slash", @"key": @"open_shadow_ban", @"type": @"push"},
                @{@"title": @"Shadow Ban Active", @"icon": @"shield", @"key": @"shadow_ban_enabled", @"type": @"switch", @"val": @(_cfg.shadow_ban_enabled)},
                @{@"title": @"Profile Masking", @"sub": maskSub, @"icon": @"theatermasks", @"key": @"profile_mask_username", @"type": @"action"},
            ]},
        ];
    } else if ([_secId isEqualToString:@"messages"]) {
        _groups = @[
            @{@"header": @"ANTI-DELETE & TTL", @"footer": @"Удалённые сообщения сохраняются в чате, затемняются и помечаются иконкой 🧹 рядом со временем.", @"rows": @[
                @{@"title": @"Keep Deleted Messages", @"icon": @"trash.slash", @"key": @"keep_deleted_messages", @"type": @"switch", @"val": @(_cfg.keep_deleted_messages)},
                @{@"title": @"Dim + Broom Icon 🧹", @"icon": @"sparkles", @"key": @"dim_deleted_broom", @"type": @"switch", @"val": @(_cfg.dim_deleted_broom)},
                @{@"title": @"Keep Disappearing (TTL)", @"icon": @"timer", @"key": @"disable_ttl", @"type": @"switch", @"val": @(_cfg.disable_ttl)},
            ]},
            @{@"header": @"GHOST & PROTECTION", @"rows": @[
                @{@"title": @"Block Typing Activity", @"icon": @"ellipsis.bubble", @"key": @"block_typing", @"type": @"switch", @"val": @(_cfg.block_typing)},
                @{@"title": @"Block Read Receipts", @"icon": @"checkmark.circle", @"key": @"block_read_receipts", @"type": @"switch", @"val": @(_cfg.block_read_receipts)},
                @{@"title": @"Local Drafts Only", @"icon": @"square.and.pencil", @"key": @"local_drafts", @"type": @"switch", @"val": @(_cfg.local_drafts)},
                @{@"title": @"Copy Protected Content", @"icon": @"doc.on.doc", @"key": @"strip_noforwards", @"type": @"switch", @"val": @(_cfg.strip_noforwards)},
                @{@"title": @"Disable Media Spoilers", @"icon": @"eye", @"key": @"disable_spoilers", @"type": @"switch", @"val": @(_cfg.disable_spoilers)},
            ]},
        ];
    } else if ([_secId isEqualToString:@"gifts"]) {
        NSString *multVal = [NSString stringWithFormat:@"%dx", _cfg.gift_multi_count > 0 ? _cfg.gift_multi_count : 1];
        _groups = @[
            @{@"header": @"GIFTS TOOLS", @"footer": @"Старые неработающие лимитированные подарки отключены — все новые официальные подарки Telegram отображаются без изменений.", @"rows": @[
                @{@"title": @"Gift Slug Renderer", @"sub": @"t.me/nft/<Slug>-<Num> · gift PlushPepe-1", @"icon": @"gift", @"key": @"gift_slug_render", @"type": @"switch", @"val": @(_cfg.gift_slug_render)},
                @{@"title": @"Profile Gift Search & Sort", @"sub": @"Поиск и сортировка подарков в профиле", @"icon": @"magnifyingglass", @"key": @"gift_search_sort", @"type": @"switch", @"val": @(_cfg.gift_search_sort)},
                @{@"title": @"Multi-Send Multiplier", @"sub": multVal, @"icon": @"square.grid.2x2", @"key": @"gift_multi_count", @"type": @"action"},
            ]},
        ];
    } else if ([_secId isEqualToString:@"appearance"]) {
        _groups = @[
            @{@"header": @"DESIGN & THEME", @"footer": @"Чисто-чёрная OLED-тема в стиле Benzinogram / Patchgram.", @"rows": @[
                @{@"title": @"Benzinogram OLED Theme", @"icon": @"paintbrush", @"key": @"benzinogram_oled_theme", @"type": @"switch", @"val": @(_cfg.benzinogram_oled_theme)},
                @{@"title": @"Rename missedgram → Fcodegram", @"icon": @"tag", @"key": @"rename_missedgram", @"type": @"switch", @"val": @(_cfg.rename_missedgram)},
            ]},
            @{@"header": @"CLEANUP", @"rows": @[
                @{@"title": @"Hide Birthday Banner", @"sub": @"Убирает плашку дней рождения контактов", @"icon": @"gift.circle", @"key": @"hide_birthdays", @"type": @"switch", @"val": @(_cfg.hide_birthdays)},
                @{@"title": @"Hide Stories", @"icon": @"circle.dashed", @"key": @"hide_stories", @"type": @"switch", @"val": @(_cfg.hide_stories)},
                @{@"title": @"Disable Telegram Ads", @"icon": @"megaphone", @"key": @"disable_ads_telegram", @"type": @"switch", @"val": @(_cfg.disable_ads_telegram)},
                @{@"title": @"Disable Proxy Sponsor", @"icon": @"network", @"key": @"disable_ads_proxy", @"type": @"switch", @"val": @(_cfg.disable_ads_proxy)},
            ]},
        ];
    } else if ([_secId isEqualToString:@"misc"]) {
        NSString *delSub = [NSString stringWithFormat:@"Перехвачено записей: %lu", (unsigned long)fcodegram_get_deleted_records().count];
        _groups = @[
            @{@"header": @"DIAGNOSTICS", @"rows": @[
                @{@"title": @"Saved Deleted Log 🧹", @"sub": delSub, @"icon": @"list.bullet.rectangle", @"key": @"open_deleted_log", @"type": @"push"},
                @{@"title": @"MTProto TL Logger", @"sub": @"Documents/FcodegramMTProto.log", @"icon": @"terminal", @"key": @"mtproto_logger", @"type": @"switch", @"val": @(_cfg.mtproto_logger)},
            ]},
        ];
    } else {
        _groups = @[
            @{@"header": @"CONFIGURATION", @"rows": @[
                @{@"title": @"Reset to Defaults", @"sub": @"Вернуть все переключатели Fcodegram по умолчанию", @"icon": @"arrow.counterclockwise", @"key": @"reset", @"type": @"action"},
            ]},
        ];
    }
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return (NSInteger)_groups.count; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)[_groups[s][@"rows"] count]; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    NSString *h = _groups[s][@"header"];
    return h.length ? h : nil;
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    return _groups[s][@"footer"];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row = _groups[ip.section][@"rows"][ip.row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = fc_card_bg();
    cell.textLabel.text = row[@"title"];
    cell.textLabel.textColor = [UIColor whiteColor];
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
    cell.detailTextLabel.text = row[@"sub"];
    cell.detailTextLabel.textColor = fc_sub_color();
    cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
    if (row[@"icon"]) cell.imageView.image = fc_sf_icon(row[@"icon"]);

    if ([row[@"type"] isEqualToString:@"switch"]) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = [row[@"val"] boolValue];
        sw.onTintColor = fc_green_sw();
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
    #define HANDLE_SW(field) if ([k isEqualToString:@#field]) _cfg.field = v
    HANDLE_SW(unlimited_accounts);
    else HANDLE_SW(always_offline);
    else HANDLE_SW(no_phone_on_add);
    else HANDLE_SW(hide_self_phone);
    else HANDLE_SW(show_profile_id);
    else HANDLE_SW(show_dc);
    else HANDLE_SW(shadow_ban_enabled);
    else HANDLE_SW(keep_deleted_messages);
    else HANDLE_SW(dim_deleted_broom);
    else HANDLE_SW(disable_ttl);
    else HANDLE_SW(block_typing);
    else HANDLE_SW(block_read_receipts);
    else HANDLE_SW(local_drafts);
    else HANDLE_SW(strip_noforwards);
    else HANDLE_SW(disable_spoilers);
    else HANDLE_SW(gift_slug_render);
    else HANDLE_SW(gift_search_sort);
    else HANDLE_SW(benzinogram_oled_theme);
    else HANDLE_SW(hide_birthdays);
    else HANDLE_SW(disable_ads_telegram);
    else HANDLE_SW(disable_ads_proxy);
    else HANDLE_SW(hide_stories);
    else HANDLE_SW(rename_missedgram);
    else HANDLE_SW(mtproto_logger);
    #undef HANDLE_SW
    fcodegram_save_config(&_cfg);
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *row = _groups[ip.section][@"rows"][ip.row];
    NSString *key = row[@"key"];

    if ([key isEqualToString:@"open_shadow_ban"]) {
        [self.navigationController pushViewController:[[FcodegramShadowBanController alloc] init] animated:YES];
    } else if ([key isEqualToString:@"open_deleted_log"]) {
        [self.navigationController pushViewController:[[FcodegramDeletedLogController alloc] init] animated:YES];
    } else if ([key isEqualToString:@"profile_mask_username"]) {
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Profile Masking"
                                                                    message:@"Введи @username маски (также работает тройной тап в чате)"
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
            [self reloadGroups];
        }]];
        [self presentViewController:ac animated:YES completion:nil];
    } else if ([key isEqualToString:@"gift_multi_count"]) {
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Multi-Send Multiplier"
                                                                       message:@"Количество подарков за отправку"
                                                                preferredStyle:UIAlertControllerStyleActionSheet];
        NSArray<NSNumber *> *opts = @[@1, @2, @5, @10];
        for (NSNumber *n in opts) {
            NSString *lbl = [NSString stringWithFormat:@"%dx%@", n.intValue, (self->_cfg.gift_multi_count == n.intValue ? @"  ✓" : @"")];
            [sheet addAction:[UIAlertAction actionWithTitle:lbl style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                self->_cfg.gift_multi_count = n.intValue;
                fcodegram_save_config(&self->_cfg);
                [self reloadGroups];
            }]];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:@"Custom..." style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Custom Multiplier" message:@"Введи число (1–100)" preferredStyle:UIAlertControllerStyleAlert];
            [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.keyboardType = UIKeyboardTypeNumberPad; }];
            [ac addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
            [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *ok) {
                int v = [ac.textFields.firstObject.text intValue];
                if (v >= 1 && v <= 100) {
                    self->_cfg.gift_multi_count = v;
                    fcodegram_save_config(&self->_cfg);
                    [self reloadGroups];
                }
            }]];
            [self presentViewController:ac animated:YES completion:nil];
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:sheet animated:YES completion:nil];
    } else if ([key isEqualToString:@"reset"]) {
        fc_config_set_defaults(&_cfg);
        fcodegram_save_config(&_cfg);
        [self reloadGroups];
    }
}

@end

// =================================================================================================
// Main Benzinogram-Style Fcodegram Root Menu Controller
// =================================================================================================
@interface FcodegramMenuController : UITableViewController
@end

@implementation FcodegramMenuController {
    NSArray<NSDictionary *> *_items;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = fc_bg_oled();
    self.tableView.backgroundColor = fc_bg_oled();
    self.tableView.separatorColor = fc_sep_color();
    self.tableView.rowHeight = 52.0;

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithImage:fc_sf_icon(@"chevron.left")
                style:UIBarButtonItemStylePlain
               target:self
               action:@selector(closeTapped)];

    // Top Header (Benzinogram style: centered minimal logo + "Fcodegram" + "13.2 (v2.0)")
    UIView *hdr = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 138)];
    hdr.backgroundColor = fc_bg_oled();

    UIImageView *logo = [[UIImageView alloc] initWithImage:fc_sf_icon(@"bolt.shield.fill")];
    logo.translatesAutoresizingMaskIntoConstraints = NO;
    logo.contentMode = UIViewContentModeScaleAspectFit;
    logo.tintColor = [UIColor whiteColor];

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    titleLbl.text = @"Fcodegram";
    titleLbl.textColor = [UIColor whiteColor];
    titleLbl.font = [UIFont systemFontOfSize:26 weight:UIFontWeightBold];
    titleLbl.textAlignment = NSTextAlignmentCenter;

    UILabel *verLbl = [[UILabel alloc] init];
    verLbl.translatesAutoresizingMaskIntoConstraints = NO;
    verLbl.text = @"13.2 (2.0)";
    verLbl.textColor = fc_sub_color();
    verLbl.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
    verLbl.textAlignment = NSTextAlignmentCenter;

    [hdr addSubview:logo];
    [hdr addSubview:titleLbl];
    [hdr addSubview:verLbl];
    [NSLayoutConstraint activateConstraints:@[
        [logo.topAnchor constraintEqualToAnchor:hdr.topAnchor constant:12],
        [logo.centerXAnchor constraintEqualToAnchor:hdr.centerXAnchor],
        [logo.widthAnchor constraintEqualToConstant:46],
        [logo.heightAnchor constraintEqualToConstant:46],
        [titleLbl.topAnchor constraintEqualToAnchor:logo.bottomAnchor constant:12],
        [titleLbl.centerXAnchor constraintEqualToAnchor:hdr.centerXAnchor],
        [verLbl.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:4],
        [verLbl.centerXAnchor constraintEqualToAnchor:hdr.centerXAnchor],
    ]];
    self.tableView.tableHeaderView = hdr;

    _items = @[
        @{@"id": @"accounts",   @"title": @"Accounts",   @"icon": @"person"},
        @{@"id": @"messages",   @"title": @"Messages",   @"icon": @"bubble.left.and.bubble.right"},
        @{@"id": @"gifts",      @"title": @"Gifts",      @"icon": @"gift"},
        @{@"id": @"appearance", @"title": @"Appearance", @"icon": @"paintbrush"},
        @{@"id": @"misc",       @"title": @"Misc",       @"icon": @"eyedropper"},
        @{@"id": @"settings",   @"title": @"Settings",   @"icon": @"gearshape"},
    ];
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 1; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)_items.count; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return @"FUNCTIONS"; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *it = _items[ip.row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = fc_card_bg();
    cell.textLabel.text = it[@"title"];
    cell.textLabel.textColor = [UIColor whiteColor];
    cell.textLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightRegular];
    cell.imageView.image = fc_sf_icon(it[@"icon"]);
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *it = _items[ip.row];
    FcodegramSectionController *sec = [[FcodegramSectionController alloc] initWithSectionId:it[@"id"] title:it[@"title"]];
    [self.navigationController pushViewController:sec animated:YES];
}

@end

// =================================================================================================
// Public Presenter
// =================================================================================================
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
        if (!top) return;
        if ([top isKindOfClass:[UINavigationController class]] &&
            [[((UINavigationController *)top) topViewController] isKindOfClass:[FcodegramMenuController class]]) {
            return;
        }
        FcodegramMenuController *menu = [[FcodegramMenuController alloc] init];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:menu];
        fc_style_nav(nav);
        nav.modalPresentationStyle = UIModalPresentationFullScreen;
        [top presentViewController:nav animated:YES completion:nil];
    });
}
