#import "WXMenuInject.h"
#import "WXModSettingsVC.h"
#import "WXHooks.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static const void *kWXProxyKey = &kWXProxyKey;

@interface WXTableProxy : NSObject <UITableViewDelegate, UITableViewDataSource>
@property (nonatomic, strong) id target;
@property (nonatomic, weak) UIViewController *sourceVC;
@property (nonatomic, assign) NSInteger totalSections;
@property (nonatomic, assign) BOOL insertAtTop;
@end

@implementation WXTableProxy

- (NSInteger)_ourSection {
    return self.insertAtTop ? 0 : MAX(0, self.totalSections - 1);
}

- (BOOL)_isOurRow:(NSIndexPath *)indexPath {
    return indexPath.section == [self _ourSection] && indexPath.row == 0;
}

- (NSIndexPath *)_adjustIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == [self _ourSection] && indexPath.row > 0) {
        return [NSIndexPath indexPathForRow:indexPath.row - 1 inSection:indexPath.section];
    }
    return indexPath;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if (!self.target) return 0;
    NSInteger count = 1;
    if ([self.target respondsToSelector:@selector(numberOfSectionsInTableView:)]) {
        count = [self.target numberOfSectionsInTableView:tableView];
    }
    self.totalSections = count;
    return count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (!self.target) return 0;
    NSInteger count = [self.target tableView:tableView numberOfRowsInSection:section];
    if (section == [self _ourSection]) return count + 1;
    return count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self _isOurRow:indexPath]) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"WXModMenuEntryCell"];
        if (!cell) {
            Class cellClass = NSClassFromString(@"MMTableViewCell");
            if (!cellClass) cellClass = [UITableViewCell class];
            cell = [[cellClass alloc] initWithStyle:UITableViewCellStyleDefault
                                    reuseIdentifier:@"WXModMenuEntryCell"];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            if (@available(iOS 13.0, *)) {
                UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration
                    configurationWithPointSize:22 weight:UIImageSymbolWeightRegular];
                UIImage *icon = [UIImage systemImageNamed:@"wrench.and.screwdriver.fill"
                                       withConfiguration:cfg];
                cell.imageView.image = [icon imageWithTintColor:[UIColor systemBlueColor]
                                                 renderingMode:UIImageRenderingModeAlwaysOriginal];
            }
        }
        cell.textLabel.text = @"微信助手";
        cell.textLabel.font = [UIFont systemFontOfSize:17];
        cell.textLabel.textColor = [UIColor labelColor];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        return cell;
    }
    if (!self.target) return [[UITableViewCell alloc] init];
    return [self.target tableView:tableView cellForRowAtIndexPath:[self _adjustIndexPath:indexPath]];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self _isOurRow:indexPath]) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        WXModSettingsVC *vc = [[WXModSettingsVC alloc] init];
        UIViewController *host = self.sourceVC;
        if (host.navigationController) {
            [host.navigationController pushViewController:vc animated:YES];
        } else if (host) {
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
            [host presentViewController:nav animated:YES completion:nil];
        }
        return;
    }
    NSIndexPath *adjusted = [self _adjustIndexPath:indexPath];
    if ([self.target respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
        [self.target tableView:tableView didSelectRowAtIndexPath:adjusted];
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self _isOurRow:indexPath]) return 48;
    NSIndexPath *adjusted = [self _adjustIndexPath:indexPath];
    if ([self.target respondsToSelector:@selector(tableView:heightForRowAtIndexPath:)]) {
        return [self.target tableView:tableView heightForRowAtIndexPath:adjusted];
    }
    return 44;
}

- (BOOL)respondsToSelector:(SEL)aSelector {
    return [super respondsToSelector:aSelector] || [self.target respondsToSelector:aSelector];
}

- (id)forwardingTargetForSelector:(SEL)aSelector {
    if ([self.target respondsToSelector:aSelector]) return self.target;
    return [super forwardingTargetForSelector:aSelector];
}

@end

static BOOL WXIsTargetPage(NSString *cls) {
    static NSSet<NSString *> *names = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        names = [NSSet setWithArray:@[
            @"MoreViewController", @"MMMoreViewController",
            @"NewSettingViewController", @"WCSettingsViewController",
            @"SettingViewController"
        ]];
    });
    return [names containsObject:cls];
}

static UITableView *WXFindTableView(UIView *root) {
    if ([root isKindOfClass:[UITableView class]]) return (UITableView *)root;
    for (UIView *sub in root.subviews) {
        UITableView *found = WXFindTableView(sub);
        if (found) return found;
    }
    return nil;
}

static void WXAttachProxy(UITableView *tv, UIViewController *vc, BOOL insertAtTop) {
    WXTableProxy *proxy = [[WXTableProxy alloc] init];
    proxy.target = tv.dataSource;
    proxy.sourceVC = vc;
    proxy.insertAtTop = insertAtTop;
    objc_setAssociatedObject(tv, kWXProxyKey, proxy, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    tv.dataSource = proxy;
    tv.delegate = proxy;
    [tv reloadData];
}

static void WXInjectIntoVC(UIViewController *vc) {
    if (!vc) return;
    NSString *cls = NSStringFromClass([vc class]);
    if (!WXIsTargetPage(cls)) return;
    UITableView *tv = WXFindTableView(vc.view);
    if (!tv) return;
    if ([tv.dataSource isKindOfClass:[WXTableProxy class]]) return;
    BOOL insertAtTop = [cls isEqualToString:@"NewSettingViewController"]
                    || [cls isEqualToString:@"WCSettingsViewController"];
    if (!tv.dataSource) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!tv.dataSource || [tv.dataSource isKindOfClass:[WXTableProxy class]]) return;
            WXAttachProxy(tv, vc, insertAtTop);
        });
        return;
    }
    WXAttachProxy(tv, vc, insertAtTop);
}

static void (*orig_viewWillAppear)(id, SEL, BOOL);

static void WXHook_viewWillAppear(id self, SEL _cmd, BOOL animated) {
    if (orig_viewWillAppear) orig_viewWillAppear(self, _cmd, animated);
    if ([self isKindOfClass:[UIViewController class]]) {
        WXInjectIntoVC((UIViewController *)self);
    }
}

void WXInstallMenuInjectionHook(void) {
    orig_viewWillAppear = (void (*)(id, SEL, BOOL))WXHookInstanceMethod(
        "UIViewController", @selector(viewWillAppear:), (IMP)WXHook_viewWillAppear);
}
