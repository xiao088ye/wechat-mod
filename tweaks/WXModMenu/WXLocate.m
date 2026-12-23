#import "WXLocate.h"
#import "WXPref.h"
#import "WXHooks.h"
#import <CoreLocation/CoreLocation.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static BOOL WXLocateEnabled(void) {
    return WXPrefBool(kWXLocateDomain, @"enabled", NO);
}

static CLLocationCoordinate2D WXSavedCoordinate(void) {
    double lat = WXPrefDouble(kWXLocateDomain, @"latitude", 0.0);
    double lng = WXPrefDouble(kWXLocateDomain, @"longitude", 0.0);
    return CLLocationCoordinate2DMake(lat, lng);
}

static double WXSavedAltitude(void) {
    return WXPrefDouble(kWXLocateDomain, @"altitude", 0.0);
}

static CLLocation *WXLocateFakeLocation(void) {
    CLLocationCoordinate2D coord = WXSavedCoordinate();
    if (coord.latitude == 0.0 && coord.longitude == 0.0) return nil;
    return [[CLLocation alloc] initWithCoordinate:coord
                                         altitude:WXSavedAltitude()
                               horizontalAccuracy:5.0
                                 verticalAccuracy:10.0
                                           timestamp:[NSDate date]];
}

@interface WXLocateProxy : NSObject <CLLocationManagerDelegate>
@property (nonatomic, weak) id target;
@end

@implementation WXLocateProxy

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    if (WXLocateEnabled()) {
        CLLocation *fake = WXLocateFakeLocation();
        if (fake) {
            if (WXSavedAltitude() == 0.0 && locations.count > 0) {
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

static NSMapTable *WXProxyMap(void) {
    static NSMapTable *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = [NSMapTable strongToStrongObjectsMapTable];
    });
    return map;
}

static IMP orig_setDelegate = NULL;
static IMP orig_location = NULL;
static IMP orig_textCoordinate = NULL;
static IMP orig_startMonitoringSignificant = NULL;
static IMP orig_tx_startUpdating = NULL;

static void WXHook_setDelegate(id self, SEL _cmd, id delegate) {
    if (!orig_setDelegate) return;
    if (delegate && ![delegate isKindOfClass:[WXLocateProxy class]]) {
        WXLocateProxy *proxy = [[WXLocateProxy alloc] init];
        proxy.target = delegate;
        [WXProxyMap() setObject:proxy forKey:self];
        ((void (*)(id, SEL, id))orig_setDelegate)(self, _cmd, proxy);
    } else {
        ((void (*)(id, SEL, id))orig_setDelegate)(self, _cmd, delegate);
    }
}

static CLLocation *WXHook_location(id self, SEL _cmd) {
    if (WXLocateEnabled()) {
        CLLocation *fake = WXLocateFakeLocation();
        if (fake) return fake;
    }
    return orig_location ? ((CLLocation *(*)(id, SEL))orig_location)(self, _cmd) : nil;
}

static CLLocationCoordinate2D WXHook_textCoordinate(id self, SEL _cmd) {
    if (WXLocateEnabled()) {
        CLLocationCoordinate2D coord = WXSavedCoordinate();
        if (coord.latitude != 0.0 || coord.longitude != 0.0) return coord;
    }
    if (orig_textCoordinate) return ((CLLocationCoordinate2D (*)(id, SEL))orig_textCoordinate)(self, _cmd);
    return CLLocationCoordinate2DMake(0.0, 0.0);
}

static void WXInjectFakeViaDelegate(id manager) {
    if (!WXLocateEnabled()) return;
    CLLocation *loc = WXLocateFakeLocation();
    if (!loc) return;
    __weak id weakManager = manager;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        id strong = weakManager;
        if (!strong) return;
        id delegate = [strong valueForKey:@"delegate"];
        if (delegate && [delegate respondsToSelector:@selector(locationManager:didUpdateLocations:)]) {
            [delegate locationManager:strong didUpdateLocations:@[loc]];
        }
    });
}

static void WXHook_startMonitoringSignificant(id self, SEL _cmd) {
    if (orig_startMonitoringSignificant) ((void (*)(id, SEL))orig_startMonitoringSignificant)(self, _cmd);
    WXInjectFakeViaDelegate(self);
}

static void WXHook_tx_startUpdating(id self, SEL _cmd) {
    if (orig_tx_startUpdating) ((void (*)(id, SEL))orig_tx_startUpdating)(self, _cmd);
    WXInjectFakeViaDelegate(self);
}

void WXInstallLocateHooks(void) {
    orig_setDelegate = WXHookInstanceMethod("CLLocationManager", @selector(setDelegate:), (IMP)WXHook_setDelegate);
    orig_location = WXHookInstanceMethod("CLLocationManager", @selector(location), (IMP)WXHook_location);
    orig_startMonitoringSignificant = WXHookInstanceMethod("CLLocationManager",
        @selector(startMonitoringSignificantLocationChanges), (IMP)WXHook_startMonitoringSignificant);
    orig_tx_startUpdating = WXHookInstanceMethod("TencentLBSLocationManager", @selector(startUpdatingLocation), (IMP)WXHook_tx_startUpdating);
    orig_textCoordinate = WXHookInstanceMethod("TencentLBSLocation", @selector(coordinate), (IMP)WXHook_textCoordinate);
}
