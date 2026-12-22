// The formatting bar above the keyboard and its menus (PLAN.md Phase 5).
#import <UIKit/UIKit.h>

#import "WEEditSession.h"

NS_ASSUME_NONNULL_BEGIN

@interface WEFormatting : NSObject
- (instancetype)initWithSession:(WEEditSession *)session
                      presenter:(UIViewController *)presenter
                          width:(CGFloat)width;
/// The bar itself, to hang above the keyboard.
@property (nonatomic, readonly) UIView *bar;
@end

NS_ASSUME_NONNULL_END
