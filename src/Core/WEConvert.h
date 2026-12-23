// Turns an .odt or .rtf into a new .docx for the import (PLAN.md D28, D30 to D33, task 9.6): picks
// the reader, writes the .docx, and checks that it opens for editing before anyone keeps it. Safe
// to call off the main thread: it touches no shared state.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Whether a file of this name is converted rather than stored as it is: .odt and .rtf.
BOOL WEIsConvertible(NSString *name);

/// The new .docx, or nil with a message a person can read. `report` gets what was left out or
/// simplified (WEImportReport's message), empty when nothing was.
NSData *_Nullable WEConvertToDocx(NSData *data, NSString *name, NSString *_Nullable *_Nullable report,
                                  NSString *_Nullable *_Nullable why);

/// The largest file converted (D33): bigger ones would not fit in this iPad's memory.
extern const NSUInteger WEConvertLargest;

NS_ASSUME_NONNULL_END
