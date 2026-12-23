#import <Foundation/Foundation.h>
#import "WXAntiRevoke.h"
#import "WXLocate.h"
#import "WXMenuInject.h"
#import "WXThemeLoader.h"

__attribute__((constructor)) static void WXModMenuInit(void) {
    @autoreleasepool {
        WXInstallAntiRevokeHook();
        WXInstallLocateHooks();
        WXInstallMenuInjectionHook();
        WXLoadThemeIfEnabled();
    }
}
