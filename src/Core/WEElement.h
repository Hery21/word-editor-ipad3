// A small element tree over WEXMLScanner, for the parts read whole: properties, styles, numbering
// and theme. Each element keeps its byte range, so it can be copied or spliced. Text is not kept.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WEElement : NSObject {
  @private
    NSString *_name;
    NSDictionary *_attributes;
    NSMutableArray *_children;
    NSRange _range;
}
/// The root element of a part or fragment, or nil if the bytes are not well formed.
+ (nullable instancetype)rootOfData:(nullable NSData *)data;

@property (nonatomic, retain) NSString *name; ///< as written, such as "w:p"
@property (nonatomic, retain) NSDictionary<NSString *, NSString *> *attributes; ///< decoded
@property (nonatomic, retain) NSMutableArray<WEElement *> *children;
@property (nonatomic, assign) NSRange range; ///< in bytes, from < to the > of the end tag

- (nullable WEElement *)child:(NSString *)name; ///< the first child called `name`
/// The w:val of the first child called `name`, or nil.
- (nullable NSString *)valueOf:(NSString *)name;

@end

NS_ASSUME_NONNULL_END
