#import "WCLocateSettingsVC.h"
#import "WCLocateMapVC.h"
#import <CoreLocation/CoreLocation.h>

static NSString * const kDomain     = @"WCLocate";
static NSString * const kKeyEnabled  = @"enabled";
static NSString * const kKeyLat      = @"latitude";
static NSString * const kKeyLng      = @"longitude";
static NSString * const kKeyAddr     = @"address";
static NSString * const kKeyAltitude = @"altitude";

@interface WCLocateSettingsVC () <UITableViewDelegate, UITableViewDataSource>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIView *headerView;
@end

@implementation WCLocateSettingsVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"WCLocate";

    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds
                                                  style:UITableViewStyleInsetGrouped];
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tableView.delegate = self;
    self.tableView.dataSource = self;
    [self.view addSubview:self.tableView];

    // ── 顶部 Header ──
    CGFloat w = self.view.bounds.size.width;
    if (w <= 0) w = [UIScreen mainScreen].bounds.size.width;

    self.headerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 150)];
    self.headerView.backgroundColor = [UIColor clearColor];

    // 图标
    UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 48, 48)];
    icon.image = [self headerIcon];
    icon.center = CGPointMake(w / 2.0, 44);
    icon.layer.cornerRadius = 12;
    icon.clipsToBounds = YES;
    [self.headerView addSubview:icon];

    // 标题
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(0, 80, w, 24)];
    title.text = @"WCLocate";
    title.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    title.textAlignment = NSTextAlignmentCenter;
    title.textColor = [UIColor labelColor];
    [self.headerView addSubview:title];

    // 副标题
    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(0, 108, w, 18)];
    sub.text = @"微信虚拟定位";
    sub.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    sub.textAlignment = NSTextAlignmentCenter;
    sub.textColor = [UIColor secondaryLabelColor];
    [self.headerView addSubview:sub];

    self.tableView.tableHeaderView = self.headerView;

    // ── 底部 Footer ──
    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 44)];
    UILabel *version = [[UILabel alloc] initWithFrame:CGRectMake(0, 12, w, 20)];
    version.text = @"WCLocate 4.0.0";
    version.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    version.textAlignment = NSTextAlignmentCenter;
    version.textColor = [UIColor tertiaryLabelColor];
    [footer addSubview:version];

    self.tableView.tableFooterView = footer;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

#pragma mark - Header Icon (程序绘制)

- (UIImage *)headerIcon {
    CGFloat s = 96;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(s, s), NO, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();

    // 蓝色渐变背景
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[(__bridge id)[UIColor colorWithRed:0.0 green:0.48 blue:1.0 alpha:1.0].CGColor,
                        (__bridge id)[UIColor colorWithRed:0.0 green:0.30 blue:0.75 alpha:1.0].CGColor];
    CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, NULL);
    CGContextDrawLinearGradient(c, grad, CGPointMake(0, 0), CGPointMake(s, s), 0);
    CGGradientRelease(grad);
    CGColorSpaceRelease(cs);

    // 白色定位标记
    CGContextSetFillColorWithColor(c, [UIColor whiteColor].CGColor);
    CGContextFillEllipseInRect(c, CGRectMake(s*0.26, s*0.14, s*0.36, s*0.36));

    CGContextSetFillColorWithColor(c, (__bridge CGColorRef)colors[0]);
    CGContextFillEllipseInRect(c, CGRectMake(s*0.32, s*0.20, s*0.24, s*0.24));

    CGContextSetFillColorWithColor(c, [UIColor whiteColor].CGColor);
    CGContextMoveToPoint(c, s*0.44, s*0.48);
    CGContextAddLineToPoint(c, s*0.72, s*0.72);
    CGContextAddLineToPoint(c, s*0.64, s*0.82);
    CGContextAddLineToPoint(c, s*0.36, s*0.58);
    CGContextClosePath(c);
    CGContextFillPath(c);

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

#pragma mark - Preferences

- (BOOL)isEnabled {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kKeyEnabled,
                                                     (__bridge CFStringRef)kDomain);
    BOOL r = v ? [(__bridge NSNumber *)v boolValue] : NO;
    if (v) CFRelease(v);
    return r;
}

- (void)setEnabled:(BOOL)enabled {
    CFPreferencesSetAppValue((__bridge CFStringRef)kKeyEnabled,
                             (__bridge CFPropertyListRef)@(enabled),
                             (__bridge CFStringRef)kDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);
}

- (NSString *)savedAddress {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kKeyAddr,
                                                     (__bridge CFStringRef)kDomain);
    NSString *s = v ? [(__bridge NSString *)v copy] : nil;
    if (v) CFRelease(v);
    return s.length ? s : @"未设置，点击选择";
}

- (BOOL)hasSavedLocation {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kKeyLat,
                                                     (__bridge CFStringRef)kDomain);
    if (v) {
        double lat = [(__bridge NSNumber *)v doubleValue];
        CFRelease(v);
        v = CFPreferencesCopyAppValue((__bridge CFStringRef)kKeyLng,
                                       (__bridge CFStringRef)kDomain);
        double lng = v ? [(__bridge NSNumber *)v doubleValue] : 0.0;
        if (v) CFRelease(v);
        return (lat != 0.0 || lng != 0.0);
    }
    return NO;
}

- (double)savedAltitude {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kKeyAltitude,
                                                     (__bridge CFStringRef)kDomain);
    double r = v ? [(__bridge NSNumber *)v doubleValue] : 0.0;
    if (v) CFRelease(v);
    return r;
}

- (void)setAltitude:(double)altitude {
    CFPreferencesSetAppValue((__bridge CFStringRef)kKeyAltitude,
                             (__bridge CFPropertyListRef)@(altitude),
                             (__bridge CFStringRef)kDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);
    [self.tableView reloadData];
}

#pragma mark - TableView

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? nil : nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return section == 0 ? 8 : 20;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) {
        return @"开启后微信定位将被替换为上方设定的坐标。\n海拔设为 0 时使用手机真实海拔。\n若未生效请重启微信。";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        // ── 启用开关 ──
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                                       reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];

        // 图标
        UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 29, 29)];
        icon.image = [self cellIconNamed:@"location.fill" color:[UIColor systemBlueColor]];
        cell.imageView.image = icon.image;

        cell.textLabel.text = @"启用虚拟定位";
        cell.textLabel.font = [UIFont systemFontOfSize:16];

        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = [self isEnabled];
        [sw addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        return cell;
    } else {
        if (indexPath.row == 0) {
            // ── 选择目标定位 ──
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                                           reuseIdentifier:nil];
            cell.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];

            UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 29, 29)];
            icon.image = [self cellIconNamed:@"mappin.and.ellipse" color:[UIColor systemRedColor]];
            cell.imageView.image = icon.image;

            cell.textLabel.text = @"选择目标定位";
            cell.textLabel.font = [UIFont systemFontOfSize:16];
            cell.detailTextLabel.text = [self savedAddress];
            cell.detailTextLabel.font = [UIFont systemFontOfSize:12];
            cell.detailTextLabel.textColor = [self hasSavedLocation]
                ? [UIColor systemBlueColor]
                : [UIColor tertiaryLabelColor];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        } else {
            // ── 海拔高度 ──
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                                           reuseIdentifier:nil];
            cell.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];

            UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 29, 29)];
            icon.image = [self cellIconNamed:@"arrow.up.and.down" color:[UIColor systemTealColor]];
            cell.imageView.image = icon.image;

            cell.textLabel.text = @"海拔高度";
            cell.textLabel.font = [UIFont systemFontOfSize:16];

            double alt = [self savedAltitude];
            if (alt == 0.0) {
                cell.detailTextLabel.text = @"使用真实海拔";
                cell.detailTextLabel.textColor = [UIColor systemGreenColor];
            } else {
                cell.detailTextLabel.text = [NSString stringWithFormat:@"%.0f m", alt];
                cell.detailTextLabel.textColor = [UIColor labelColor];
            }
            cell.detailTextLabel.font = [UIFont systemFontOfSize:14];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        }
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            [self openMapPicker];
        } else {
            [self editAltitude];
        }
    }
}

#pragma mark - Actions

- (void)openMapPicker {
    WCLocateMapVC *mapVC = [[WCLocateMapVC alloc] init];
    __weak typeof(self) weakSelf = self;
    mapVC.onLocationPicked = ^(CLLocationCoordinate2D coord, NSString *name) {
        CFPreferencesSetAppValue((__bridge CFStringRef)kKeyLat,
                                 (__bridge CFPropertyListRef)@(coord.latitude),
                                 (__bridge CFStringRef)kDomain);
        CFPreferencesSetAppValue((__bridge CFStringRef)kKeyLng,
                                 (__bridge CFPropertyListRef)@(coord.longitude),
                                 (__bridge CFStringRef)kDomain);
        CFPreferencesSetAppValue((__bridge CFStringRef)kKeyAddr,
                                 (__bridge CFPropertyListRef)(name ?: @""),
                                 (__bridge CFStringRef)kDomain);
        CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);
        [weakSelf.tableView reloadData];
    };
    [self.navigationController pushViewController:mapVC animated:YES];
}

- (void)editAltitude {
    double cur = [self savedAltitude];
    NSString *curStr = (cur == 0.0) ? @"0" : [NSString stringWithFormat:@"%.0f", cur];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"海拔高度"
                                                                   message:@"单位: 米\n设为 0 使用手机真实海拔"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = @"0 = 使用真实海拔";
        textField.text = curStr;
        textField.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = alert.textFields.firstObject.text;
        double alt = [text doubleValue];
        // 用户清空输入也视为 0
        if (text.length == 0) alt = 0;
        [self setAltitude:alt];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)toggleChanged:(UISwitch *)sender {
    [self setEnabled:sender.on];
}

#pragma mark - SF Symbols 图标 (iOS 13+)

- (UIImage *)cellIconNamed:(NSString *)name color:(UIColor *)color {
    if (@available(iOS 13.0, *)) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:22
                                                                                         weight:UIImageSymbolWeightMedium];
        UIImage *img = [UIImage systemImageNamed:name withConfiguration:cfg];
        return [img imageWithTintColor:color renderingMode:UIImageRenderingModeAlwaysOriginal];
    }
    // iOS 12 fallback: 返回空白
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(29, 29), NO, 0);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

@end
