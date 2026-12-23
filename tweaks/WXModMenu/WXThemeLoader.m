#import "WXThemeLoader.h"
#import "WXPref.h"
#import <dlfcn.h>

void WXLoadThemeIfEnabled(void) {
    if (!WXPrefBool(kWXModDomain, @"themeEnabled", YES)) {
        NSLog(@"[WXModMenu] theme disabled by preference");
        return;
    }
    NSString *path = [[[NSBundle mainBundle] bundlePath]
        stringByAppendingPathComponent:@"Frameworks/sutuplus.dylib"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        NSLog(@"[WXModMenu] sutuplus.dylib not found at %@", path);
        return;
    }
    void *handle = dlopen(path.fileSystemRepresentation, RTLD_NOW | RTLD_GLOBAL);
    if (!handle) {
        NSLog(@"[WXModMenu] theme dlopen failed: %s", dlerror());
    } else {
        NSLog(@"[WXModMenu] theme loaded: %@", path);
    }
}
