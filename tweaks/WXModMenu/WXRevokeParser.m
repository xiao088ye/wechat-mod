#import "WXRevokeParser.h"

static NSString *WXTrim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static BOOL WXExtractTag(NSString *xml, NSString *open, NSString *close, NSString **out) {
    NSRange r1 = [xml rangeOfString:open];
    if (r1.location == NSNotFound) return NO;
    NSUInteger start = r1.location + r1.length;
    if (start >= xml.length) return NO;
    NSRange r2 = [xml rangeOfString:close options:0 range:NSMakeRange(start, xml.length - start)];
    if (r2.location == NSNotFound || r2.location <= start) return NO;
    NSString *v = WXTrim([xml substringWithRange:NSMakeRange(start, r2.location - start)]);
    if ([v hasPrefix:@"<![CDATA["] && [v hasSuffix:@"]]>"]) {
        if (v.length < 12) return NO;
        v = WXTrim([v substringWithRange:NSMakeRange(9, v.length - 12)]);
    }
    if (v.length == 0) return NO;
    *out = v;
    return YES;
}

static BOOL WXIsDigits(NSString *s) {
    if (s.length == 0 || s.length > 19) return NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c < '0' || c > '9') return NO;
    }
    return YES;
}

BOOL WXParseRevokeXML(NSString *xml, NSString **outSession, long long *outSvrID) {
    if (![xml isKindOfClass:[NSString class]] || xml.length == 0) return NO;
    NSString *session = nil;
    NSString *idStr = nil;
    if (!WXExtractTag(xml, @"<session>", @"</session>", &session)) return NO;
    if (!WXExtractTag(xml, @"<newmsgid>", @"</newmsgid>", &idStr)) return NO;
    if (!WXIsDigits(idStr)) return NO;
    long long svrID = [idStr longLongValue];
    if (svrID <= 0) return NO;
    if (outSession) *outSession = session;
    if (outSvrID) *outSvrID = svrID;
    return YES;
}

NSString *WXRevokeNotice(BOOL isSender, unsigned int messageType, NSString *content) {
    NSString *prefix = isSender ? @"你撤回了一条消息" : @"对方撤回了一条消息";
    NSString *body = nil;
    if (messageType == 1 && [content isKindOfClass:[NSString class]] && content.length > 0) {
        body = content;
    } else {
        body = @"[非文本消息]";
    }
    return [NSString stringWithFormat:@"%@：%@", prefix, body];
}
