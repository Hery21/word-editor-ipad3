#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@protocol WEFindBarDelegate <NSObject>
- (void)findBarSearchFor:(NSString *)words; ///< every change, as it is typed
- (void)findBarStep:(NSInteger)step;        ///< 1 for the next match, -1 for the one before
- (void)findBarClosed;
- (void)findBarReplaceWith:(NSString *)words all:(BOOL)all;
@end

/// The strip under the title bar for finding words: field, match count, previous, next, done.
@interface WEFindBar : UIView
@property (nonatomic, weak, nullable) id<WEFindBarDelegate> delegate;
/// "2 of 7", "Not found", or empty.
- (void)showMatch:(NSUInteger)match of:(NSUInteger)count;
- (void)start;
/// Shows or hides the row that replaces; the bar's height is then 44 or 88.
- (void)setReplacing:(BOOL)replacing;
@end

NS_ASSUME_NONNULL_END
