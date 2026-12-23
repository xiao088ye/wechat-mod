#import "WXModSettingsVC.h"
#import "WXPref.h"
#import "WXMapVC.h"
#import <CoreLocation/CoreLocation.h>

typedef NS_ENUM(NSInteger, WXSettingsSection) {
    WXSectionTheme = 0,
    WXSectionLocate = 1,
    WXSectionAntiRevoke = 2,
    WXSectionAbout = 3,
};

@implementation WXModSettingsVC

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"微信助手";
    self.tableView.rowHeight = 48;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 4;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case WXSectionTheme: return 1;
        case WXSectionLocate: return 3;
        case WXSectionAntiRevoke: return 1;
        case WXSectionAbout: return 1;
    }
    return 0;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case WXSectionTheme: return @"主题";
        case WXSectionLocate: return @"虚拟定位";
        case WXSectionAntiRevoke: return @"防撤回";
        case WXSectionAbout: return @"关于";
    }
    return nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case WXSectionTheme:
            return @"开启后启动微信时加载酸果主题插件；切换后需重启微信生效。";
        case WXSectionLocate:
            return @"开启后，微信内定位（朋友圈、附近的人等）会使用下方选择的位置。修改后无需重启，重新进入页面即可。";
        case WXSectionAntiRevoke:
            return @"对方撤回消息后，聊天中会保留原文提示；关闭后恢复微信默认行为。";
    }
    return nil;
}

- (UITableViewCell *)switchCellWithTitle:(NSString *)title
                                   on:(BOOL)on
                               action:(SEL)action
                           identifier:(NSString *)identifier {
    UITableViewCell *cell = [self.tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:identifier];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [[UISwitch alloc] init];
        [sw addTarget:self action:action forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    }
    cell.textLabel.text = title;
    cell.textLabel.font = [UIFont systemFontOfSize:16];
    ((UISwitch *)cell.accessoryView).on = on;
    return cell;
}

- (UITableViewCell *)valueCellWithTitle:(NSString *)title
                                 detail:(NSString *)detail
                             identifier:(NSString *)identifier
                           accessoryType:(UITableViewCellAccessoryType)accessoryType {
    UITableViewCell *cell = [self.tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                      reuseIdentifier:identifier];
    }
    cell.textLabel.text = title;
    cell.textLabel.font = [UIFont systemFontOfSize:16];
    cell.detailTextLabel.text = detail;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.accessoryType = accessoryType;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == WXSectionTheme) {
        return [self switchCellWithTitle:@"启用主题（酸果）"
                                      on:WXPrefBool(kWXModDomain, @"themeEnabled", YES)
                                  action:@selector(themeSwitchChanged:)
                              identifier:@"themeSwitchCell"];
    }
    if (indexPath.section == WXSectionLocate) {
        if (indexPath.row == 0) {
            return [self switchCellWithTitle:@"启用虚拟定位"
                                          on:WXPrefBool(kWXLocateDomain, @"enabled", NO)
                                      action:@selector(locateSwitchChanged:)
                                  identifier:@"locateSwitchCell"];
        }
        if (indexPath.row == 1) {
            NSString *address = WXPrefString(kWXLocateDomain, @"address", nil);
            if (address.length == 0) {
                double lat = WXPrefDouble(kWXLocateDomain, @"latitude", 0.0);
                double lng = WXPrefDouble(kWXLocateDomain, @"longitude", 0.0);
                address = (lat == 0.0 && lng == 0.0) ? @"未设置" : [NSString stringWithFormat:@"%.5f, %.5f", lat, lng];
            }
            return [self valueCellWithTitle:@"选择位置"
                                     detail:address
                                 identifier:@"locateAddressCell"
                               accessoryType:UITableViewCellAccessoryDisclosureIndicator];
        }
        NSString *altitude = [NSString stringWithFormat:@"%.1f 米", WXPrefDouble(kWXLocateDomain, @"altitude", 0.0)];
        return [self valueCellWithTitle:@"海拔高度"
                                 detail:altitude
                             identifier:@"locateAltitudeCell"
                           accessoryType:UITableViewCellAccessoryDisclosureIndicator];
    }
    if (indexPath.section == WXSectionAntiRevoke) {
        return [self switchCellWithTitle:@"开启防撤回"
                                      on:WXPrefBool(kWXModDomain, @"antiRevokeEnabled", YES)
                                  action:@selector(antiRevokeSwitchChanged:)
                              identifier:@"antiRevokeSwitchCell"];
    }
    return [self valueCellWithTitle:@"微信助手版本"
                             detail:@"1.0.0"
                         identifier:@"aboutVersionCell"
                       accessoryType:UITableViewCellAccessoryNone];
}

- (void)themeSwitchChanged:(UISwitch *)sender {
    WXPrefSetBool(kWXModDomain, @"themeEnabled", sender.on);
}

- (void)locateSwitchChanged:(UISwitch *)sender {
    WXPrefSetBool(kWXLocateDomain, @"enabled", sender.on);
}

- (void)antiRevokeSwitchChanged:(UISwitch *)sender {
    WXPrefSetBool(kWXModDomain, @"antiRevokeEnabled", sender.on);
}

- (void)openMapPicker {
    WXMapVC *mapVC = [[WXMapVC alloc] init];
    __weak typeof(self) weakSelf = self;
    mapVC.onLocationPicked = ^(CLLocationCoordinate2D coord, NSString *name) {
        WXPrefSetDouble(kWXLocateDomain, @"latitude", coord.latitude);
        WXPrefSetDouble(kWXLocateDomain, @"longitude", coord.longitude);
        WXPrefSetString(kWXLocateDomain, @"address", name ?: @"");
        [weakSelf.tableView reloadData];
    };
    if (self.navigationController) {
        [self.navigationController pushViewController:mapVC animated:YES];
    } else {
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:mapVC];
        [self presentViewController:nav animated:YES completion:nil];
    }
}

- (void)editAltitude {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"海拔高度"
                                                                   message:@"单位：米（可留空设为 0）"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    double current = WXPrefDouble(kWXLocateDomain, @"altitude", 0.0);
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
        textField.text = [NSString stringWithFormat:@"%.1f", current];
    }];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = weakAlert.textFields.firstObject.text ?: @"";
        double value = text.doubleValue;
        if (value > 100000.0) value = 100000.0;
        if (value < -100000.0) value = -100000.0;
        WXPrefSetDouble(kWXLocateDomain, @"altitude", value);
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == WXSectionLocate) {
        if (indexPath.row == 1) [self openMapPicker];
        else if (indexPath.row == 2) [self editAltitude];
    }
}

@end
