#import <Foundation/Foundation.h>

BOOL WXParseRevokeXML(NSString *xml, NSString **outSession, long long *outSvrID);
NSString *WXRevokeNotice(BOOL isSender, unsigned int messageType, NSString *content);
