#import "WXAntiRevoke.h"
#import "WXWeChatClasses.h"
#import "WXPref.h"
#import "WXRevokeParser.h"
#import "WXHooks.h"
#import <objc/runtime.h>

static void (*orig_onRevokeMsg)(id, SEL, CMessageWrap *);

static void WXHook_onRevokeMsg(id self, SEL _cmd, CMessageWrap *arg1) {
    if (!WXPrefBool(kWXModDomain, @"antiRevokeEnabled", YES)) {
        if (orig_onRevokeMsg) orig_onRevokeMsg(self, _cmd, arg1);
        return;
    }
    BOOL handled = NO;
    @try {
        NSString *xml = arg1.m_nsContent;
        if (![xml isKindOfClass:[NSString class]]) xml = nil;
        NSString *session = nil;
        long long svrID = 0;
        if (xml && WXParseRevokeXML(xml, &session, &svrID)) {
            CMessageMgr *mgr = (CMessageMgr *)self;
            CMessageWrap *original = [mgr GetMsg:session n64SvrID:svrID];
            Class wrapClass = NSClassFromString(@"CMessageWrap");
            if (original && wrapClass) {
                BOOL isSender = NO;
                if ([wrapClass respondsToSelector:@selector(isSenderFromMsgWrap:)]) {
                    isSender = [wrapClass isSenderFromMsgWrap:arg1];
                }
                CMessageWrap *wrap = [(CMessageWrap *)[wrapClass alloc] initWithMsgType:0x2710];
                if (wrap) {
                    [wrap setM_nsFromUsr:isSender ? arg1.m_nsToUsr : arg1.m_nsFromUsr];
                    [wrap setM_nsToUsr:isSender ? arg1.m_nsFromUsr : arg1.m_nsToUsr];
                    [wrap setM_uiStatus:0x4];
                    [wrap setM_nsContent:WXRevokeNotice(isSender, original.m_uiMessageType, original.m_nsContent)];
                    unsigned int createTime = original.m_uiCreateTime ? original.m_uiCreateTime : arg1.m_uiCreateTime;
                    [wrap setM_uiCreateTime:createTime];
                    if ([mgr respondsToSelector:@selector(AddLocalMsg:MsgWrap:fixTime:NewMsgArriveNotify:)]) {
                        [mgr AddLocalMsg:session MsgWrap:wrap fixTime:NO NewMsgArriveNotify:NO];
                        handled = YES;
                    }
                }
            }
        }
    } @catch (__unused NSException *exception) {
        handled = NO;
    }
    if (!handled && orig_onRevokeMsg) orig_onRevokeMsg(self, _cmd, arg1);
}

void WXInstallAntiRevokeHook(void) {
    orig_onRevokeMsg = (void (*)(id, SEL, CMessageWrap *))WXHookInstanceMethod(
        "CMessageMgr", @selector(onRevokeMsg:), (IMP)WXHook_onRevokeMsg);
}
