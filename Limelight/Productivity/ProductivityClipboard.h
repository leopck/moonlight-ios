#import <Foundation/Foundation.h>
#import "ProductivityPolicy.h"

@interface ProductivityClipboard : NSObject
// These receive methods are called from common-c worker threads.
- (void)receiveSnapshotData:(NSData *)data;
- (void)receiveDescriptor:(int)fd;
// Read the system pasteboard only after an explicit user action, on the main thread.
- (void)pasteFromUserAction;
- (void)noteHostClipboardTransfer;
- (void)shutdown;
@end
