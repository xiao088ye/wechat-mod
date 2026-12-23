#import <Foundation/Foundation.h>
#import <objc/runtime.h>

IMP WXHookInstanceMethod(const char *className, SEL selector, IMP replacement);
