// Test helper: builds zip files in memory so tests can craft good and corrupt archives.
#import <Foundation/Foundation.h>

@interface RDZipBuilder : NSObject
/// Each entry: @"name" (NSString), @"data" (NSData), optional @"deflate" (NSNumber BOOL),
/// @"method" and @"flags" (NSNumber) to write unusual headers.
+ (NSData *)zipWithEntries:(NSArray *)entries comment:(NSString *)comment;
@end
