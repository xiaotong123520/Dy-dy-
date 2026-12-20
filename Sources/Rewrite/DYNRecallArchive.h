// DYNext clean-room rewrite (batch B). Own implementation.
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Local archive for recalled messages. Stores text snapshots only;
/// integration layer feeds it from the host recall hook.
@interface DYNRecallArchive : NSObject
+ (instancetype)shared;
- (void)archiveMessageID:(NSString *)messageID
          conversationID:(NSString *)conversationID
              senderName:(nullable NSString *)senderName
                    text:(nullable NSString *)text;
- (NSArray<NSDictionary *> *)entriesForConversation:(NSString *)conversationID;
- (void)clearAll;
@end
NS_ASSUME_NONNULL_END
