#import "WXPref.h"

NSString * const kWXModDomain = @"WXModMenu";
NSString * const kWXLocateDomain = @"WCLocate";

static id WXPrefCopy(NSString *domain, NSString *key) {
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                     (__bridge CFStringRef)domain);
    return v ? (__bridge_transfer id)v : nil;
}

static void WXPrefWrite(NSString *domain, NSString *key, id value) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key,
                             (__bridge CFPropertyListRef)value,
                             (__bridge CFStringRef)domain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)domain);
}

BOOL WXPrefBool(NSString *domain, NSString *key, BOOL defaultValue) {
    id v = WXPrefCopy(domain, key);
    return [v isKindOfClass:[NSNumber class]] ? [v boolValue] : defaultValue;
}

void WXPrefSetBool(NSString *domain, NSString *key, BOOL value) {
    WXPrefWrite(domain, key, @(value));
}

double WXPrefDouble(NSString *domain, NSString *key, double defaultValue) {
    id v = WXPrefCopy(domain, key);
    return [v isKindOfClass:[NSNumber class]] ? [v doubleValue] : defaultValue;
}

void WXPrefSetDouble(NSString *domain, NSString *key, double value) {
    WXPrefWrite(domain, key, @(value));
}

NSString *WXPrefString(NSString *domain, NSString *key, NSString *defaultValue) {
    id v = WXPrefCopy(domain, key);
    return [v isKindOfClass:[NSString class]] ? v : defaultValue;
}

void WXPrefSetString(NSString *domain, NSString *key, NSString *value) {
    WXPrefWrite(domain, key, value ?: @"");
}
