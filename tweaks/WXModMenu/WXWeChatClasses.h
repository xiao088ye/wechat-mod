#import <Foundation/Foundation.h>

@interface CMessageWrap : NSObject
@property (nonatomic, assign) unsigned int m_uiMessageType;
@property (nonatomic, copy) NSString *m_nsContent;
@property (nonatomic, assign) unsigned int m_uiCreateTime;
@property (nonatomic, copy) NSString *m_nsFromUsr;
@property (nonatomic, copy) NSString *m_nsToUsr;
- (instancetype)initWithMsgType:(long long)msgType;
- (void)setM_uiStatus:(NSUInteger)status;
- (void)setM_nsContent:(NSString *)content;
- (void)setM_uiCreateTime:(unsigned int)createTime;
- (void)setM_nsFromUsr:(NSString *)fromUsr;
- (void)setM_nsToUsr:(NSString *)toUsr;
+ (BOOL)isSenderFromMsgWrap:(CMessageWrap *)wrap;
@end

@interface CMessageMgr : NSObject
- (CMessageWrap *)GetMsg:(id)session n64SvrID:(long long)svrID;
- (void)onRevokeMsg:(CMessageWrap *)msg;
- (void)AddLocalMsg:(id)session MsgWrap:(CMessageWrap *)wrap fixTime:(BOOL)fixTime NewMsgArriveNotify:(BOOL)notify;
@end
