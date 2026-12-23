#import <Foundation/Foundation.h>

extern NSString * const kWXModDomain;
extern NSString * const kWXLocateDomain;

BOOL WXPrefBool(NSString *domain, NSString *key, BOOL defaultValue);
void WXPrefSetBool(NSString *domain, NSString *key, BOOL value);
double WXPrefDouble(NSString *domain, NSString *key, double defaultValue);
void WXPrefSetDouble(NSString *domain, NSString *key, double value);
NSString *WXPrefString(NSString *domain, NSString *key, NSString *defaultValue);
void WXPrefSetString(NSString *domain, NSString *key, NSString *value);
