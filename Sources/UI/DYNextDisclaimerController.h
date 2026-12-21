#import <UIKit/UIKit.h>

@interface DYNextDisclaimerController : UIViewController
@property(nonatomic, copy) void (^completion)(BOOL accepted);
@end
