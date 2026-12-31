#import <XCTest/XCTest.h>
#import "ProductivityPolicy.h"

@interface ProductivityPolicyTests : XCTestCase
@end

@implementation ProductivityPolicyTests

- (void)testQualityChoiceAndPresets {
    ProductivityQualityConfig config = {3840, 2160, 120, 50000, true};
    XCTAssertEqual(ProductivitySelectQuality(PRODUCTIVITY_QUALITY_WORK, false, true), PRODUCTIVITY_QUALITY_MOBILE);
    XCTAssertEqual(ProductivitySelectQuality(PRODUCTIVITY_QUALITY_GAME, true, true), PRODUCTIVITY_QUALITY_GAME);
    ProductivityApplyQuality(PRODUCTIVITY_QUALITY_MOBILE, 0, 0, &config);
    XCTAssertEqual(config.width, 1920);
    XCTAssertEqual(config.height, 1080);
    XCTAssertEqual(config.bitRateKbps, 8000);
    ProductivityApplyQuality(PRODUCTIVITY_QUALITY_WORK, 3024, 1964, &config);
    XCTAssertEqual(config.width, 3024);
    XCTAssertEqual(config.height, 1964);
    XCTAssertEqual(config.frameRate, 60);
    XCTAssertFalse(config.optimizeGameSettings);
    config.width = 640;
    config.height = 360;
    ProductivityApplyQuality(PRODUCTIVITY_QUALITY_MOBILE, 0, 0, &config);
    XCTAssertEqual(config.width, 1280);
    XCTAssertEqual(config.height, 720);
}

- (void)testReconnectScheduleAndDeadline {
    ProductivityReconnectPolicy policy = {0};
    const unsigned int expected[] = {0, 1, 2, 4, 8, 10, 10};
    unsigned int delay = 99;
    ProductivityReconnectStart(&policy, 1000);
    for (size_t i = 0; i < sizeof(expected) / sizeof(expected[0]); i++) {
        XCTAssertTrue(ProductivityReconnectNextDelay(&policy, 1000, &delay));
        XCTAssertEqual(delay, expected[i]);
    }
    ProductivityReconnectStart(&policy, 9000);
    XCTAssertTrue(ProductivityReconnectNextDelay(&policy, 121000, &delay));
    XCTAssertFalse(ProductivityReconnectNextDelay(&policy, 121001, &delay));
    ProductivityReconnectStop(&policy);
    XCTAssertFalse(ProductivityReconnectNextDelay(&policy, 121000, &delay));
}

- (void)testModifierLatchLockAndCleanup {
    ProductivityModifierState state = {0};
    int16_t keys[4];
    ProductivityModifier *modifier = ProductivityTapModifier(&state, 0xA2);
    XCTAssertTrue(modifier->down);
    XCTAssertFalse(modifier->locked);
    XCTAssertEqual(ProductivityReleaseLatched(&state, keys), 1u);
    modifier = ProductivityTapModifier(&state, 0xA2);
    modifier = ProductivityTapModifier(&state, 0xA2);
    XCTAssertTrue(modifier->locked);
    XCTAssertEqual(ProductivityReleaseLatched(&state, keys), 0u);
    XCTAssertEqual(ProductivityReleaseAllModifiers(&state, keys), 1u);
    XCTAssertEqual(keys[0], 0xA2);
    XCTAssertFalse(ProductivityTapModifier(&state, 0xA0)->locked);
}

- (void)testVirtualDesktopMouseMapping {
    ProductivityDisplayGeometry geometry = {-1920, 100, 1920, 1080, -1920, -120, 5760, 2280};
    int16_t x = 0, y = 0;
    XCTAssertTrue(ProductivityMapDisplayPoint(&geometry, 960, 540, 1920, 1080, &x, &y));
    XCTAssertEqual(x, 960);
    XCTAssertEqual(y, 760);
    XCTAssertTrue(ProductivityMapDisplayPoint(&geometry, -10, 2000, 1920, 1080, &x, &y));
    XCTAssertEqual(x, 0);
    XCTAssertEqual(y, 1300);
    XCTAssertFalse(ProductivityMapDisplayPoint(&geometry, 0, 0, 0, 10, &x, &y));
}

@end
