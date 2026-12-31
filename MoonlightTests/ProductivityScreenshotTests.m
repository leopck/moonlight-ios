#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>
#import "ProductivityPages.h"
#import "ProductivityMenuViewController.h"

@interface ProductivityScreenshotTests : XCTestCase
@end

@implementation ProductivityScreenshotTests

- (void)saveView:(UIView *)view name:(NSString *)name directory:(NSURL *)directory {
    view.frame = CGRectMake(0, 0, 1024, 768);
    [view setNeedsLayout];
    [view layoutIfNeeded];
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:view.bounds.size];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [view.layer renderInContext:context.CGContext];
    }];
    NSData *png = UIImagePNGRepresentation(image);
    XCTAssertNotNil(png);
    XCTAssertTrue([png writeToURL:[directory URLByAppendingPathComponent:[name stringByAppendingPathExtension:@"png"]] atomically:YES]);
}

- (void)testMainPagesAndSessionMenuScreenshots {
    NSString *path = NSProcessInfo.processInfo.environment[@"SECONDDESK_SCREENSHOT_DIR"];
    if (path.length == 0) {
        return;
    }
    NSURL *directory = [NSURL fileURLWithPath:path isDirectory:YES];
    XCTAssertTrue([[NSFileManager defaultManager] createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:nil]);
    [self saveView:[[ProductivityPages alloc] initWithAboutPage:NO].view name:@"Away from home" directory:directory];
    [self saveView:[[ProductivityPages alloc] initWithAboutPage:YES].view name:@"About" directory:directory];

    ProductivityMenuViewController *menu = [[ProductivityMenuViewController alloc] initWithDelegate:nil];
    menu.displays = @[[ProductivityDisplay new]];
    menu.displays.firstObject.name = @"\\\\.\\DISPLAY1";
    menu.displays.firstObject.width = 1920;
    menu.displays.firstObject.height = 1080;
    menu.directTouch = YES;
    menu.quality = PRODUCTIVITY_QUALITY_WORK;
    [self saveView:menu.view name:@"Session menu" directory:directory];

    UIWindow *window = UIApplication.sharedApplication.keyWindow;
    if (window == nil) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if ([scene isKindOfClass:UIWindowScene.class]) {
                window = ((UIWindowScene *)scene).keyWindow ?: ((UIWindowScene *)scene).windows.firstObject;
                if (window != nil) break;
            }
        }
    }
    if (window != nil) {
        [self saveView:window name:@"Computers" directory:directory];
    }
    else {
        XCTFail(@"The host application's main window is unavailable");
    }
}

@end
