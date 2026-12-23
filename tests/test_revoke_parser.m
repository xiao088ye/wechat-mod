#import <Foundation/Foundation.h>
#import "WXRevokeParser.h"

static int failures = 0;

#define CHECK(cond) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); \
        failures++; \
    } \
} while (0)

int main(void) {
    @autoreleasepool {
        NSString *session = nil;
        long long svrID = 0;

        NSString *valid = @"<sysmsg type=\"revokemsg\"><revokemsg><session>wxid_abc123</session>"
                          @"<newmsgid>1234567890123456789</newmsgid></revokemsg></sysmsg>";
        CHECK(WXParseRevokeXML(valid, &session, &svrID));
        CHECK([session isEqualToString:@"wxid_abc123"]);
        CHECK(svrID == 1234567890123456789LL);

        session = nil; svrID = 0;
        NSString *whitespace = @"<revokemsg>\n  <session>  wxid_xyz  </session>\n"
                               @"  <newmsgid>\n 42 \n</newmsgid>\n</revokemsg>";
        CHECK(WXParseRevokeXML(whitespace, &session, &svrID));
        CHECK([session isEqualToString:@"wxid_xyz"]);
        CHECK(svrID == 42);

        session = nil; svrID = 0;
        NSString *cdata = @"<revokemsg><session><![CDATA[wxid_cdata]]></session>"
                          @"<newmsgid><![CDATA[77]]></newmsgid></revokemsg>";
        CHECK(WXParseRevokeXML(cdata, &session, &svrID));
        CHECK([session isEqualToString:@"wxid_cdata"]);
        CHECK(svrID == 77);

        session = nil; svrID = 0;
        CHECK(!WXParseRevokeXML(@"<revokemsg><newmsgid>123</newmsgid></revokemsg>", &session, &svrID));
        CHECK(session == nil && svrID == 0);

        CHECK(!WXParseRevokeXML(@"<revokemsg><session>wxid_1</session></revokemsg>", &session, &svrID));
        CHECK(!WXParseRevokeXML(@"<revokemsg><session></session><newmsgid>1</newmsgid></revokemsg>", &session, &svrID));
        CHECK(!WXParseRevokeXML(@"<revokemsg><session>wxid_1</session><newmsgid>abc</newmsgid></revokemsg>", &session, &svrID));
        CHECK(!WXParseRevokeXML(@"<revokemsg><session>wxid_1</session><newmsgid>-5</newmsgid></revokemsg>", &session, &svrID));
        CHECK(!WXParseRevokeXML(@"<revokemsg><session>wxid_1</session><newmsgid>0</newmsgid></revokemsg>", &session, &svrID));
        CHECK(!WXParseRevokeXML(@"<revokemsg><session>wxid_1</session><newmsgid>123", &session, &svrID));
        CHECK(!WXParseRevokeXML(nil, &session, &svrID));
        CHECK(!WXParseRevokeXML((id)@123, &session, &svrID));

        CHECK([WXRevokeNotice(YES, 1, @"你好") isEqualToString:@"你撤回了一条消息：你好"]);
        CHECK([WXRevokeNotice(NO, 1, @"你好") isEqualToString:@"对方撤回了一条消息：你好"]);
        CHECK([WXRevokeNotice(NO, 1, @"") isEqualToString:@"对方撤回了一条消息：[非文本消息]"]);
        CHECK([WXRevokeNotice(NO, 3, @"img") isEqualToString:@"对方撤回了一条消息：[非文本消息]"]);
        CHECK([WXRevokeNotice(YES, 1, nil) isEqualToString:@"你撤回了一条消息：[非文本消息]"]);

        if (failures) {
            fprintf(stderr, "%d test(s) failed\n", failures);
            return 1;
        }
        printf("All revoke parser tests passed.\n");
    }
    return 0;
}
