#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>
#import "ProductivityClipboard.h"
#include "ClipboardSnapshot.h"

@interface ProductivityClipboard (TestApply)
- (void)applySnapshot:(NSData *)data;
@end

@interface ProductivityClipboardTests : XCTestCase
@end

@implementation ProductivityClipboardTests

- (NSData *)snapshotWithPng:(BOOL)includePng {
    const uint16_t text[] = {'T','e','s','t',0};
    size_t textBytes = LiClipboardEncodeText(text, 4, NULL, 0);
    NSMutableData *encoded = [NSMutableData dataWithLength:textBytes];
    LiClipboardEncodeText(text, 4, encoded.mutableBytes, encoded.length);
    const char malformedDib[] = {'b','a','d'};
    NSData *tinyPng = [[NSData alloc] initWithBase64EncodedString:@"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=" options:0];
    LI_CLIP_ITEM items[3];
    items[0] = (LI_CLIP_ITEM) {.kind = LI_CLIP_DIB, .data = malformedDib, .size = sizeof(malformedDib)};
    items[1] = (LI_CLIP_ITEM) {.kind = LI_CLIP_TEXT, .data = encoded.bytes, .size = encoded.length};
    int count = 2;
    if (includePng) {
        // Put PNG after DIB and text to prove selection follows preference,
        // not the order in the host snapshot.
        items[count++] = (LI_CLIP_ITEM) {.kind = LI_CLIP_PNG, .data = tinyPng.bytes, .size = tinyPng.length};
    }
    size_t snapshotSize = LiClipboardBuildSnapshot(items, count, NULL, 0);
    NSMutableData *snapshot = [NSMutableData dataWithLength:snapshotSize];
    XCTAssertEqual(LiClipboardBuildSnapshot(items, count, snapshot.mutableBytes, snapshot.length), snapshotSize);
    return snapshot;
}

- (void)testMalformedDibDoesNotEraseText {
    ProductivityClipboard *clipboard = [ProductivityClipboard new];
    [clipboard applySnapshot:[self snapshotWithPng:NO]];
    XCTAssertEqualObjects(UIPasteboard.generalPasteboard.string, @"Test");
}

- (void)testPngPreferredOverEarlierDibAndTextIsRetained {
    ProductivityClipboard *clipboard = [ProductivityClipboard new];
    [clipboard applySnapshot:[self snapshotWithPng:YES]];
    XCTAssertEqualObjects(UIPasteboard.generalPasteboard.string, @"Test");
    XCTAssertNotNil(UIPasteboard.generalPasteboard.image);
}

@end
