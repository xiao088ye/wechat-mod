#import "WXHooks.h"

IMP WXHookInstanceMethod(const char *className, SEL selector, IMP replacement) {
    Class cls = objc_getClass(className);
    if (!cls) {
        NSLog(@"[WXModMenu] class %s not found", className);
        return NULL;
    }
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) {
        NSLog(@"[WXModMenu] selector %s not found on %s", sel_getName(selector), className);
        return NULL;
    }
    return method_setImplementation(method, replacement);
}
