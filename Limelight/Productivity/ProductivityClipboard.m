#import "ProductivityClipboard.h"
#import "ClipboardSnapshot.h"
#import "Limelight.h"
#import "Logger.h"

#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <unistd.h>
#import <sys/stat.h>

static NSData *readClipboardDescriptor(int fd) {
    struct stat status;
    NSData *result = nil;
    uint8_t *bytes = NULL;
    size_t size = 0;
    size_t offset = 0;

    if (fd < 0) {
        return nil;
    }
    // This path owns the descriptor for every format and every early return.
    if (fstat(fd, &status) != 0 || status.st_size < 0 ||
        (uint64_t)status.st_size > LI_CLIP_MAX_SNAPSHOT_BYTES) {
        close(fd);
        return nil;
    }
    size = (size_t)status.st_size;
    if (size > 0) {
        bytes = malloc(size);
        if (bytes == NULL) {
            close(fd);
            return nil;
        }
        while (offset < size) {
            ssize_t count = read(fd, bytes + offset, size - offset);
            if (count < 0 && errno == EINTR) {
                continue;
            }
            if (count <= 0) {
                free(bytes);
                close(fd);
                return nil;
            }
            offset += (size_t)count;
        }
        result = [NSData dataWithBytes:bytes length:size];
        free(bytes);
    }
    else {
        result = [NSData data];
    }
    if (close(fd) != 0) {
        Log(LOG_W, @"Failed to close incoming clipboard descriptor");
    }
    return result;
}

@implementation ProductivityClipboard {
    volatile bool _shutdown;
    ProductivityClipboardNewer _newer;
    NSInteger _pasteboardChangeCount;
}


- (instancetype)init {
    self = [super init];
    _newer = PRODUCTIVITY_CLIP_PHONE;
    _pasteboardChangeCount = NSNotFound;
    return self;
}

- (void)noteHostClipboardTransfer {
    @synchronized (self) {
        ProductivityClipboardNoteEvent(&_newer, PRODUCTIVITY_CLIP_FROM_HOST);
    }
}

- (ProductivityClipboardNewer)newerSide {
    @synchronized (self) {
        return _newer;
    }
}

- (void)refreshLocalChangeCount {
    NSAssert([NSThread isMainThread], @"Reading pasteboard generation needs the main thread");
    NSInteger changeCount = UIPasteboard.generalPasteboard.changeCount;
    if (_pasteboardChangeCount != NSNotFound && changeCount != _pasteboardChangeCount) {
        @synchronized (self) {
            ProductivityClipboardNoteEvent(&_newer, PRODUCTIVITY_CLIP_LOCAL_CHANGED);
        }
    }
    // Reads of the generation do not expose clipboard content.
    _pasteboardChangeCount = changeCount;
}

- (void)receiveDescriptor:(int)fd {
    NSData *data = readClipboardDescriptor(fd);
    if (data != nil) {
        [self receiveSnapshotData:data];
    }
}

- (void)receiveSnapshotData:(NSData *)input {
    [self noteHostClipboardTransfer];
    if (_shutdown) {
        return;
    }
    // Common-c owns input only for its callback. This snapshot is immutable and
    // can safely move to the main thread without copying its bytes again.
    NSData *data = [input copy];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_shutdown) {
            return;
        }
        [self applySnapshot:data];
    });
}

- (void)applySnapshot:(NSData *)data {
    LI_CLIP_ITEM items[LI_CLIP_MAX_ITEMS];
    int count = LiClipboardParseSnapshot(data.bytes, data.length, items);
    if (count < 0) {
        Log(LOG_W, @"Discarding malformed clipboard snapshot");
        return;
    }

    UIPasteboard *pasteboard = [UIPasteboard generalPasteboard];
    for (int i = 0; i < count; i++) {
        if (items[i].kind == LI_CLIP_TEXT) {
            size_t units = LiClipboardDecodeText(items[i].data, items[i].size, NULL, 0);
            if (units > NSIntegerMax / sizeof(unichar)) {
                continue;
            }
            NSMutableData *textData = [NSMutableData dataWithLength:units * sizeof(unichar)];
            LiClipboardDecodeText(items[i].data, items[i].size, textData.mutableBytes, units);
            pasteboard.string = [[NSString alloc] initWithCharacters:textData.bytes length:units];
            break;
        }
    }

    // Prefer PNG, then JPEG/JFIF, and finally DIB converted to a BMP file.
    const uint32_t preference[] = {LI_CLIP_PNG, LI_CLIP_JPEG, LI_CLIP_JFIF, LI_CLIP_DIB};
    // DIB is last. Failed image conversion never removes text already applied.
    for (size_t p = 0; p < sizeof(preference) / sizeof(preference[0]); p++) {
        for (int i = 0; i < count; i++) {
            if (items[i].kind != preference[p]) {
                continue;
            }
            NSData *imageData = nil;
            if (items[i].kind == LI_CLIP_DIB) {
                uint8_t header[LI_CLIP_BMP_HEADER_BYTES];
                if (LiClipboardBmpHeader(items[i].data, items[i].size, header) == 0) {
                    NSMutableData *bmp = [NSMutableData dataWithBytes:header length:sizeof(header)];
                    [bmp appendBytes:items[i].data length:items[i].size];
                    imageData = bmp;
                }
            }
            else {
                imageData = [NSData dataWithBytesNoCopy:(void *)items[i].data length:items[i].size freeWhenDone:NO];
            }
            UIImage *image = imageData != nil ? [UIImage imageWithData:imageData] : nil;
            if (image != nil) {
                pasteboard.image = image;
            }
            _pasteboardChangeCount = pasteboard.changeCount;
            return;
        }
    }
    _pasteboardChangeCount = pasteboard.changeCount;
}

- (NSData *)encodedText:(NSString *)string {
    if (string.length == 0) {
        return nil;
    }
    NSData *utf16 = [string dataUsingEncoding:NSUTF16LittleEndianStringEncoding];
    size_t size = LiClipboardEncodeText(utf16.bytes, utf16.length / 2, NULL, 0);
    if (size == 0 || size > LI_CLIP_MAX_SNAPSHOT_BYTES) {
        return nil;
    }
    NSMutableData *result = [NSMutableData dataWithLength:size];
    if (LiClipboardEncodeText(utf16.bytes, utf16.length / 2, result.mutableBytes, size) != size) {
        return nil;
    }
    return result;
}

- (void)pasteFromUserAction {
    NSAssert([NSThread isMainThread], @"Clipboard decisions need the main thread");
    [self refreshLocalChangeCount];
    ProductivityClipboardNewer newer = [self newerSide];
    BOOL negotiated = LiIsClipboardNegotiated();

    // Never ask for content merely to decide that the PC is newer.
    if (newer != PRODUCTIVITY_CLIP_PHONE) {
        if (negotiated) {
            [self sendPasteShortcut];
        }
        return;
    }

    UIPasteboard *pasteboard = [UIPasteboard generalPasteboard];
    BOOL hasStrings = NO;
    BOOL hasImages = NO;
    if (@available(iOS 14.0, *)) {
        // These metadata queries do not expose clipboard content.
        hasStrings = pasteboard.hasStrings;
        hasImages = pasteboard.hasImages;
    }
    else {
        hasStrings = YES;
        hasImages = YES;
    }
    ProductivityPasteAction action = ProductivityChoosePasteAction(newer, hasStrings, hasImages, negotiated);
    if (action == PRODUCTIVITY_PASTE_NONE) {
        return;
    }
    if (action == PRODUCTIVITY_PASTE_CTRL_V_ONLY) {
        [self sendPasteShortcut];
        return;
    }

    NSString *text = pasteboard.string;
    if (action == PRODUCTIVITY_PASTE_TYPE_TEXT) {
        if (text.length > 0) {
            NSData *utf8 = [text dataUsingEncoding:NSUTF8StringEncoding];
            if (LiSendUtf8TextEvent(utf8.bytes, (unsigned int)MIN(utf8.length, UINT32_MAX)) == 0) {
                @synchronized (self) {
                    ProductivityClipboardNoteEvent(&_newer, PRODUCTIVITY_CLIP_SENT);
                }
            }
        }
        // Typing already entered the text. Do not paste it a second time.
        return;
    }

    LI_CLIP_ITEM items[2];
    int count = 0;
    NSData *encodedText = [self encodedText:text];
    if (encodedText != nil) {
        items[count++] = (LI_CLIP_ITEM){.kind = LI_CLIP_TEXT, .data = encodedText.bytes, .size = encodedText.length};
    }
    NSData *png = pasteboard.image != nil ? UIImagePNGRepresentation(pasteboard.image) : nil;
    if (png != nil) {
        items[count++] = (LI_CLIP_ITEM){.kind = LI_CLIP_PNG, .data = png.bytes, .size = png.length};
    }
    if (count == 0) {
        return;
    }
    size_t snapshotSize = LiClipboardBuildSnapshot(items, count, NULL, 0);
    if (snapshotSize == 0) {
        Log(LOG_W, @"Clipboard is too large or has an unsupported format");
        return;
    }
    NSMutableData *snapshot = [NSMutableData dataWithLength:snapshotSize];
    if (LiClipboardBuildSnapshot(items, count, snapshot.mutableBytes, snapshot.length) == snapshotSize &&
        LiSendClipboardBuffer(LI_CLIPBOARD_FORMAT_SNAPSHOT, snapshot.bytes, snapshot.length) == 0) {
        @synchronized (self) {
            ProductivityClipboardNoteEvent(&_newer, PRODUCTIVITY_CLIP_SENT);
        }
        // There is no apply acknowledgement. A fixed 150 ms delay lets the host
        // process the snapshot before the normal Ctrl+V shortcut arrives.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(150 * NSEC_PER_MSEC)),
                       dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            if (!self->_shutdown) {
                LiSendKeyboardEvent(0xA2, KEY_ACTION_DOWN, MODIFIER_CTRL);
                LiSendKeyboardEvent('V', KEY_ACTION_DOWN, MODIFIER_CTRL);
                LiSendKeyboardEvent('V', KEY_ACTION_UP, MODIFIER_CTRL);
                LiSendKeyboardEvent(0xA2, KEY_ACTION_UP, MODIFIER_CTRL);
            }
        });
    }
}

- (void)sendPasteShortcut {
    LiSendKeyboardEvent(0xA2, KEY_ACTION_DOWN, MODIFIER_CTRL);
    LiSendKeyboardEvent('V', KEY_ACTION_DOWN, MODIFIER_CTRL);
    LiSendKeyboardEvent('V', KEY_ACTION_UP, MODIFIER_CTRL);
    LiSendKeyboardEvent(0xA2, KEY_ACTION_UP, MODIFIER_CTRL);
}

- (void)shutdown {
    _shutdown = true;
}

@end
