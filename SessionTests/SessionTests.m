// Uses the app the way a person does, against a real Sunshine host on the same Mac.
// ci/session/run.sh starts the host, enters the PIN on it and freezes it on request.
#import <XCTest/XCTest.h>

@interface SessionTests : XCTestCase
@end

@implementation SessionTests {
    XCUIApplication *_app;
    NSString *_folder;
}

- (void)setUp {
    self.continueAfterFailure = NO;
    _folder = NSProcessInfo.processInfo.environment[@"SESSION_FOLDER"];
    XCTAssertNotNil(_folder);
    _app = [[XCUIApplication alloc] init];
}

- (void)save:(NSString *)name {
    NSData *png = [XCUIScreen mainScreen].screenshot.PNGRepresentation;
    [png writeToFile:[_folder stringByAppendingPathComponent:[name stringByAppendingString:@".png"]] atomically:YES];
}

- (void)tell:(NSString *)name text:(NSString *)text {
    XCTAssertTrue([text writeToFile:[_folder stringByAppendingPathComponent:name]
                         atomically:YES encoding:NSUTF8StringEncoding error:nil]);
}

- (XCUIElement *)waitFor:(XCUIElement *)element seconds:(NSTimeInterval)seconds {
    if (![element waitForExistenceWithTimeout:seconds]) {
        [self save:@"failed"];
        [self tell:@"failed.txt" text:_app.debugDescription];
        XCTFail(@"Not on the screen in time: %@", element);
    }
    return element;
}

// A message that fades out still covers the handle for a moment.
- (void)openSessionMenu {
    XCUIElement *handle = _app.buttons[@"productivity.session.handle"];
    for (int i = 0; i < 30 && !handle.hittable; i++) {
        [NSThread sleepForTimeInterval:1];
    }
    [handle tap];
}

- (void)savePicture:(NSString *)name {
    [self save:[name stringByAppendingString:@"-1"]];
    [NSThread sleepForTimeInterval:1];
    [self save:[name stringByAppendingString:@"-2"]];
}

- (void)testSession {
    NSString *address = NSProcessInfo.processInfo.environment[@"SESSION_HOST"];
    // The small test machine cannot encode a full-size picture. These are the settings
    // that "Quality: Mobile data" writes.
    _app.launchArguments = @[@"-ProductivityQualityPreset", @"2", @"-ProductivityQualityChosen", @"1"];
    [_app launch];

    XCUIElement *add = [self waitFor:_app.buttons[@"Add computer"] seconds:120];
    [self save:@"01-computers"];
    [add tap];
    XCUIElement *field = [self waitFor:_app.alerts.textFields.firstMatch seconds:60];
    [field tap];
    [self waitFor:_app.keyboards.firstMatch seconds:60];
    [field typeText:address];
    [self save:@"02-add"];
    [_app.alerts.buttons[@"OK"] tap];

    // The machine is slow. Try again if the first try takes too long, as a person would.
    for (int i = 0; i < 3 && ![_app.buttons[@"fixture"] waitForExistenceWithTimeout:30]; i++) {
        if (_app.alerts.buttons[@"Try again"].exists) {
            [self save:[NSString stringWithFormat:@"02-try-again-%d", i]];
            [_app.alerts.buttons[@"Try again"] tap];
            // The address is still there.
            [self waitFor:_app.alerts.textFields.firstMatch seconds:10];
            [_app.alerts.buttons[@"OK"] tap];
        }
    }
    [[self waitFor:_app.buttons[@"fixture"] seconds:5] tap];
    XCUIElement *pairing = [self waitFor:_app.alerts[@"Pairing"] seconds:30];
    [self save:@"03-pin"];
    NSString *message = nil;
    for (XCUIElement *text in pairing.staticTexts.allElementsBoundByIndex) {
        if ([text.label containsString:@"PIN"]) {
            message = text.label;
        }
    }
    NSRange digits = [message rangeOfString:@"[0-9]{4}" options:NSRegularExpressionSearch];
    XCTAssertNotEqual(digits.location, NSNotFound);
    [self tell:@"pin" text:[message substringWithRange:digits]];

    // On this small machine the first picture sometimes takes longer than the app waits.
    XCUIElement *handle = _app.buttons[@"productivity.session.handle"];
    for (int i = 0; i < 6; i++) {
        // After a failed try, the app may be back at the list of computers.
        XCUIElement *desktop = _app.buttons[@"Desktop"];
        for (int j = 0; j < 6 && ![desktop waitForExistenceWithTimeout:20]; j++) {
            // The app offers "Wake PC" while the host is still starting again.
            if (_app.buttons[@"Wake PC"].exists) {
                [[_app coordinateWithNormalizedOffset:CGVectorMake(0.5, 0.95)] tap];
            }
            else if (_app.buttons[@"fixture"].hittable) {
                [_app.buttons[@"fixture"] tap];
            }
        }
        [self waitFor:desktop seconds:5];
        [self save:@"04-apps"];
        [desktop tap];
        if (i > 0 && [_app.buttons[@"Resume App"] waitForExistenceWithTimeout:10]) {
            [_app.buttons[@"Resume App"] tap];
        }
        [self waitFor:handle seconds:60];
        if (![_app.alerts.firstMatch waitForExistenceWithTimeout:40]) {
            break;
        }
        [self save:[NSString stringWithFormat:@"04-no-picture-%d", i]];
        [_app.alerts.buttons[@"OK"] tap];
        [NSThread sleepForTimeInterval:15];
    }
    [self savePicture:@"stream"];

    [self openSessionMenu];
    XCUIElement *keyboard = [self waitFor:_app.buttons[@"productivity.Keyboard"] seconds:20];
    [self save:@"05-session-menu"];
    [keyboard tap];
    XCUIElement *ctrl = [self waitFor:_app.buttons[@"Ctrl"] seconds:20];
    [ctrl tap];
    [NSThread sleepForTimeInterval:1];
    [self save:@"06-key-bar"];
    [[self waitFor:_app.keys[@"b"] seconds:20] tap];
    [NSThread sleepForTimeInterval:3];
    [self save:@"07-after-key"];
    [_app.buttons[@"Done"] tap];

    // run.sh has put "zebra" on the clipboard of the device.
    [self openSessionMenu];
    [[self waitFor:_app.buttons[@"productivity.Paste"] seconds:20] tap];
    XCUIApplication *system = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.apple.springboard"];
    if ([system.buttons[@"Allow Paste"] waitForExistenceWithTimeout:20]) {
        [self save:@"08-allow-paste"];
        [system.buttons[@"Allow Paste"] tap];
    }
    [NSThread sleepForTimeInterval:8];
    [self save:@"09-pasted"];
    XCTAssertFalse(_app.buttons[@"productivity.Paste"].exists, @"The menu stays open after Paste");

    [self openSessionMenu];
    [[self waitFor:_app.buttons[@"productivity.Disconnect"] seconds:20] tap];
    [self waitFor:_app.buttons[@"Desktop"] seconds:60];
    [self save:@"10-disconnected"];
}

@end
