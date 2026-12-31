#import <XCTest/XCTest.h>
#import "ClipboardSnapshot.h"

@interface ProductivitySnapshotTests : XCTestCase
@end

@implementation ProductivitySnapshotTests

- (void)testCommonClipboardCodecRoundTrip {
    const uint16_t source[] = {'A', '\n', 0xD83D, 0xDE00, 0};
    size_t textBytes = LiClipboardEncodeText(source, 4, NULL, 0);
    NSMutableData *text = [NSMutableData dataWithLength:textBytes];
    XCTAssertEqual(LiClipboardEncodeText(source, 4, text.mutableBytes, text.length), textBytes);
    LI_CLIP_ITEM item = {.kind = LI_CLIP_TEXT, .data = text.bytes, .size = text.length};
    size_t size = LiClipboardBuildSnapshot(&item, 1, NULL, 0);
    NSMutableData *snapshot = [NSMutableData dataWithLength:size];
    XCTAssertEqual(LiClipboardBuildSnapshot(&item, 1, snapshot.mutableBytes, size), size);
    LI_CLIP_ITEM parsed[LI_CLIP_MAX_ITEMS];
    XCTAssertEqual(LiClipboardParseSnapshot(snapshot.bytes, snapshot.length, parsed), 1);
    XCTAssertEqual(parsed[0].kind, LI_CLIP_TEXT);
    uint16_t decoded[8] = {0};
    size_t units = LiClipboardDecodeText(parsed[0].data, parsed[0].size, decoded, 8);
    XCTAssertEqual(units, 4u);
    XCTAssertEqual(decoded[1], '\n');
    XCTAssertEqual(decoded[2], source[2]);
}

@end
