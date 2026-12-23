#import <CoreLocation/CoreLocation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "WCLocateSettingsVC.h"

static NSString * const kDomain     = @"WCLocate";
static NSString * const kKeyEnabled  = @"enabled";
static NSString * const kKeyLat     = @"latitude";
static NSString * const kKeyLng     = @"longitude";
static NSString * const kKeyAltitude = @"altitude";

// ── 偏好读取 ────────────────────────────────────────────
static BOOL isFakeLocEnabled(void) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kKeyEnabled,
                                                     (__bridge CFStringRef)kDomain);
    BOOL r = v ? [(__bridge NSNumber *)v boolValue] : NO;
    if (v) CFRelease(v);
    return r;
}

static CLLocationCoordinate2D savedCoordinate(void) {
    double lat = 0, lng = 0;
    CFPropertyListRef v;
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);

    v = CFPreferencesCopyAppValue((__bridge CFStringRef)kKeyLat, (__bridge CFStringRef)kDomain);
    if (v) { lat = [(__bridge NSNumber *)v doubleValue]; CFRelease(v); }

    v = CFPreferencesCopyAppValue((__bridge CFStringRef)kKeyLng, (__bridge CFStringRef)kDomain);
    if (v) { lng = [(__bridge NSNumber *)v doubleValue]; CFRelease(v); }

    return CLLocationCoordinate2DMake(lat, lng);
}

static double savedAltitude(void) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDomain);
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kKeyAltitude,
                                                     (__bridge CFStringRef)kDomain);
    double r = v ? [(__bridge NSNumber *)v doubleValue] : 0.0;
    if (v) CFRelease(v);
    return r;
}

static CLLocation *fakeLocation(void) {
    CLLocationCoordinate2D coord = savedCoordinate();
    if (coord.latitude == 0.0 && coord.longitude == 0.0) return nil;
    return [[CLLocation alloc] initWithCoordinate:coord
                                         altitude:savedAltitude()
                               horizontalAccuracy:5.0
                                 verticalAccuracy:10.0
                                           timestamp:[NSDate date]];
}

// ── ====== 代理拦截器: 透明转发，拦截坐标 ====== ──

@interface WCLocateProxy : NSObject <CLLocationManagerDelegate>
@property (nonatomic, weak) id<CLLocationManagerDelegate> target;
@end

@implementation WCLocateProxy

- (void)locationManager:(CLLocationManager *)manager
     didUpdateLocations:(NSArray<CLLocation *> *)locations
{
    if (isFakeLocEnabled()) {
        CLLocation *fake = fakeLocation();
        if (fake) {
            // 海拔设为 0 时，取真实海拔
            if (savedAltitude() == 0.0 && locations.count > 0) {
                CLLocation *real = locations.firstObject;
                fake = [[CLLocation alloc] initWithCoordinate:fake.coordinate
                                                     altitude:real.altitude
                                           horizontalAccuracy:5.0
                                             verticalAccuracy:real.verticalAccuracy
                                                    timestamp:[NSDate date]];
            }
            locations = @[fake];
        }
    }
    if ([self.target respondsToSelector:@selector(locationManager:didUpdateLocations:)]) {
        [self.target locationManager:manager didUpdateLocations:locations];
    }
}

// 其它 delegate 方法透明转发
- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    if ([self.target respondsToSelector:@selector(locationManager:didFailWithError:)]) {
        [self.target locationManager:manager didFailWithError:error];
    }
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    if ([self.target respondsToSelector:@selector(locationManagerDidChangeAuthorization:)]) {
        [self.target locationManagerDidChangeAuthorization:manager];
    }
}

- (void)locationManager:(CLLocationManager *)manager didUpdateHeading:(CLHeading *)newHeading {
    if ([self.target respondsToSelector:@selector(locationManager:didUpdateHeading:)]) {
        [self.target locationManager:manager didUpdateHeading:newHeading];
    }
}

- (BOOL)respondsToSelector:(SEL)aSelector {
    if (aSelector == @selector(locationManager:didUpdateLocations:)) return YES;
    return [self.target respondsToSelector:aSelector] ? YES : [super respondsToSelector:aSelector];
}

// 慢速路径：未显式实现的方法走完整转发
- (NSMethodSignature *)methodSignatureForSelector:(SEL)sel {
    NSMethodSignature *sig = [super methodSignatureForSelector:sel];
    if (!sig) sig = [(id)self.target methodSignatureForSelector:sel];
    return sig;
}

- (void)forwardInvocation:(NSInvocation *)invocation {
    if ([self.target respondsToSelector:invocation.selector]) {
        [invocation invokeWithTarget:self.target];
    } else {
        [super forwardInvocation:invocation];
    }
}

@end

// ── 代理存活表 (防止 proxy 被提前释放) ──
static NSMapTable *proxyMap(void) {
    static NSMapTable *m = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        m = [NSMapTable strongToStrongObjectsMapTable];
    });
    return m;
}

// ── ============ CLLocationManager Hook ============ ──

%hook CLLocationManager

- (void)setDelegate:(id<CLLocationManagerDelegate>)delegate {
    if (delegate && ![delegate isKindOfClass:[WCLocateProxy class]]) {
        WCLocateProxy *proxy = [[WCLocateProxy alloc] init];
        proxy.target = delegate;
        [proxyMap() setObject:proxy forKey:self];
        %orig(proxy);
    } else {
        %orig;
    }
}

// 保持 %orig 调用以保证内部状态正确，代理层负责替换坐标
- (void)startUpdatingLocation {
    %orig;
}

- (void)requestLocation {
    %orig;
}

- (CLLocation *)location {
    if (isFakeLocEnabled()) {
        CLLocation *fake = fakeLocation();
        if (fake) return fake;
    }
    return %orig;
}

// 无代理时(罕见情况)的兜底：开始定位后追加假坐标
- (void)startMonitoringSignificantLocationChanges {
    %orig;
    if (!isFakeLocEnabled()) return;
    CLLocation *loc = fakeLocation();
    if (!loc) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        id d = self.delegate;
        if ([d respondsToSelector:@selector(locationManager:didUpdateLocations:)]) {
            [d locationManager:self didUpdateLocations:@[loc]];
        }
    });
}

- (void)startMonitoringForRegion:(CLRegion *)region
          desiredAccuracy:(CLLocationAccuracy)accuracy {
    %orig;
}

- (void)startMonitoringVisits {
    %orig;
}

%end

// ── ============ TencentLBS ====================== ──

%hook TencentLBSLocationManager
- (void)startUpdatingLocation {
    %orig;
    if (!isFakeLocEnabled()) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        id d = [(id)self performSelector:@selector(delegate)];
        if (d && [d respondsToSelector:@selector(locationManager:didUpdateLocations:)]) {
            CLLocation *loc = fakeLocation();
            if (loc) [d locationManager:(id)self didUpdateLocations:@[loc]];
        }
    });
}
- (void)requestLocation {
    %orig;
}
%end

%hook TencentLBSLocation
- (CLLocationCoordinate2D)coordinate {
    if (isFakeLocEnabled()) {
        CLLocationCoordinate2D c = savedCoordinate();
        if (c.latitude != 0.0 || c.longitude != 0.0) return c;
    }
    return %orig;
}
%end

%hook TxLbsLocationManager
- (void)startUpdatingLocation {
    %orig;
}
%end

// ── ============ 微信「我」页面注入入口 ============ ──
// 若无「插件管理」，在「我」页面的设置上方插入 WCLocate 入口

@interface _WCLocateTableProxy : NSObject <UITableViewDelegate, UITableViewDataSource>
@property (nonatomic, strong) id target;
@property (nonatomic, weak) UIViewController *sourceVC;
@property (nonatomic, assign) NSInteger totalSections;
@end

@implementation _WCLocateTableProxy

- (BOOL)_isLastSection:(NSInteger)section {
    return section == self.totalSections - 1;
}

- (NSIndexPath *)_adjustIndexPath:(NSIndexPath *)indexPath {
    if ([self _isLastSection:indexPath.section] && indexPath.row > 0) {
        return [NSIndexPath indexPathForRow:indexPath.row - 1 inSection:indexPath.section];
    }
    return indexPath;
}

// ── Data Source ──

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    NSInteger count = 1;
    if (self.target && [self.target respondsToSelector:@selector(numberOfSectionsInTableView:)]) {
        count = [self.target numberOfSectionsInTableView:tableView];
    }
    self.totalSections = count;
    return self.target ? count : 0;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (!self.target) return 1;
    NSInteger count = [self.target tableView:tableView numberOfRowsInSection:section];
    if ([self _isLastSection:section]) return count + 1;
    return count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self _isLastSection:indexPath.section] && indexPath.row == 0) {
        Class wechatCellClass = NSClassFromString(@"MMTableViewCell");
        if (!wechatCellClass) wechatCellClass = [UITableViewCell class];
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"_WCLocate"];
        if (!cell) {
            cell = [[wechatCellClass alloc] initWithStyle:UITableViewCellStyleDefault
                                          reuseIdentifier:@"_WCLocate"];
        }
        cell.textLabel.text = @"WCLocate 虚拟定位";
        cell.textLabel.font = [UIFont systemFontOfSize:17];
        cell.textLabel.textColor = [UIColor labelColor];
        if (@available(iOS 13.0, *)) {
            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration
                configurationWithPointSize:22 weight:UIImageSymbolWeightRegular];
            UIImage *icon = [UIImage systemImageNamed:@"location.fill" withConfiguration:cfg];
            cell.imageView.image = [icon imageWithTintColor:[UIColor systemBlueColor]
                                               renderingMode:UIImageRenderingModeAlwaysOriginal];
        }
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (!self.target) return [[UITableViewCell alloc] init];
    return [self.target tableView:tableView
            cellForRowAtIndexPath:[self _adjustIndexPath:indexPath]];
}

// ── Delegate ──

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self _isLastSection:indexPath.section] && indexPath.row == 0) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        WCLocateSettingsVC *vc = [[WCLocateSettingsVC alloc] init];
        [self.sourceVC.navigationController pushViewController:vc animated:YES];
        return;
    }
    NSIndexPath *adj = [self _adjustIndexPath:indexPath];
    if ([self.target respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
        [self.target tableView:tableView didSelectRowAtIndexPath:adj];
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self _isLastSection:indexPath.section] && indexPath.row == 0) return 44;
    NSIndexPath *adj = [self _adjustIndexPath:indexPath];
    if ([self.target respondsToSelector:@selector(tableView:heightForRowAtIndexPath:)]) {
        return [self.target tableView:tableView heightForRowAtIndexPath:adj];
    }
    return 44;
}

// ── Forwarding ──

- (BOOL)respondsToSelector:(SEL)aSelector {
    return [super respondsToSelector:aSelector] || [self.target respondsToSelector:aSelector];
}

- (id)forwardingTargetForSelector:(SEL)aSelector {
    if ([self.target respondsToSelector:aSelector]) return self.target;
    return [super forwardingTargetForSelector:aSelector];
}

@end

// 递归查找 UITableView
static UITableView *_findTableView(UIView *root) {
    if ([root isKindOfClass:[UITableView class]]) return (UITableView *)root;
    for (UIView *sub in root.subviews) {
        UITableView *found = _findTableView(sub);
        if (found) return found;
    }
    return nil;
}

%hook UIViewController

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (NSClassFromString(@"WCPluginsMgr")) return;

    // 匹配微信「我」页面的类名
    NSString *cls = NSStringFromClass([self class]);
    BOOL isMePage = [cls isEqualToString:@"MoreViewController"]
                 || [cls isEqualToString:@"MMMoreViewController"];
    if (!isMePage) return;

    UIViewController *vc = (UIViewController *)self;
    UITableView *tv = _findTableView(vc.view);
    if (!tv) return;
    if ([tv.dataSource isKindOfClass:[_WCLocateTableProxy class]]) return;

    // 如果 dataSource 尚未设置，延迟到下一 runloop 再试；避免在 nil target 时注入导致 Me 页变空白
    if (!tv.dataSource) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!tv.dataSource || [tv.dataSource isKindOfClass:[_WCLocateTableProxy class]]) return;
            _WCLocateTableProxy *proxy = [[_WCLocateTableProxy alloc] init];
            proxy.target = tv.dataSource;
            proxy.sourceVC = vc;
            objc_setAssociatedObject(tv, @selector(viewWillAppear:), proxy, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            tv.dataSource = proxy;
            tv.delegate = proxy;
            [tv reloadData];
        });
        return;
    }
    _WCLocateTableProxy *proxy = [[_WCLocateTableProxy alloc] init];
    proxy.target = tv.dataSource;
    proxy.sourceVC = vc;
    objc_setAssociatedObject(tv, @selector(viewWillAppear:), proxy, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    tv.dataSource = proxy;
    tv.delegate = proxy;
    [tv reloadData];
}

%end

// ── ============ %ctor ============================ ──

%ctor {
    @autoreleasepool {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            Class mgrClass = NSClassFromString(@"WCPluginsMgr");
            if (!mgrClass) {
                NSLog(@"[WCLocate] WCPluginsMgr not found — 微信设置页入口已注入");
                return;
            }
            id mgr = [mgrClass performSelector:@selector(sharedInstance)];
            if (!mgr) return;

            SEL sel = NSSelectorFromString(@"registerControllerWithTitle:version:controller:");
            if ([mgr respondsToSelector:sel]) {
                ((void (*)(id, SEL, NSString *, NSString *, NSString *))objc_msgSend)(
                    mgr, sel, @"WCLocate", @"4.0.0", @"WCLocateSettingsVC"
                );
                NSLog(@"[WCLocate] Registered with WCPluginsMgr");
            }
        });
    }
}
