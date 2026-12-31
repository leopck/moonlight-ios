#include "../Limelight/Productivity/ProductivityPolicy.h"

#include <assert.h>
#include <stdio.h>
#include <string.h>

static void testQuality(void) {
    ProductivityQualityConfig config = {3840, 2160, 120, 50000, true};
    assert(ProductivitySelectQuality(PRODUCTIVITY_QUALITY_WORK, false, true) == PRODUCTIVITY_QUALITY_MOBILE);
    assert(ProductivitySelectQuality(PRODUCTIVITY_QUALITY_GAME, true, true) == PRODUCTIVITY_QUALITY_GAME);
    ProductivityApplyQuality(PRODUCTIVITY_QUALITY_MOBILE, 0, 0, &config);
    assert(config.width == 1920 && config.height == 1080);
    assert(config.frameRate == 60 && config.bitRateKbps == 8000 && !config.optimizeGameSettings);
    ProductivityApplyQuality(PRODUCTIVITY_QUALITY_WORK, 3024, 1964, &config);
    assert(config.width == 3024 && config.height == 1964 && config.frameRate == 60);
    assert(config.bitRateKbps == 20000 && !config.optimizeGameSettings);
    config.frameRate = 75;
    ProductivityApplyQuality(PRODUCTIVITY_QUALITY_GAME, 0, 0, &config);
    assert(config.frameRate == 75 && config.width == 3024);
    config.width = 640;
    config.height = 360;
    ProductivityApplyQuality(PRODUCTIVITY_QUALITY_MOBILE, 0, 0, &config);
    assert(config.width == 1280 && config.height == 720);
}

static void testReconnect(void) {
    ProductivityReconnectPolicy policy = {0};
    unsigned int delay;
    const unsigned int expected[] = {0, 1, 2, 4, 8, 10, 10};
    size_t i;
    assert(!ProductivityReconnectNextDelay(&policy, 0, &delay));
    ProductivityReconnectStart(&policy, 1000);
    ProductivityReconnectStart(&policy, 5000);
    for (i = 0; i < sizeof(expected) / sizeof(expected[0]); i++) {
        assert(ProductivityReconnectNextDelay(&policy, 1000, &delay));
        assert(delay == expected[i]);
    }
    ProductivityReconnectStart(&policy, 10000); // Active policy must not reset its deadline.
    assert(ProductivityReconnectNextDelay(&policy, 121000, &delay));
    assert(!ProductivityReconnectNextDelay(&policy, 121001, &delay));
    ProductivityReconnectStop(&policy);
    assert(!ProductivityReconnectNextDelay(&policy, 122000, &delay));
    memset(&policy, 0, sizeof(policy));
    ProductivityReconnectStart(&policy, 200000);
    assert(ProductivityReconnectNextDelay(&policy, 200000, &delay) && delay == 0);
}

static void testModifiers(void) {
    ProductivityModifierState state = {0};
    ProductivityModifier *modifier;
    int16_t keys[4];
    assert(ProductivityIsModifier(0xA2));
    assert(!ProductivityIsModifier('A'));
    modifier = ProductivityTapModifier(&state, 0xA2);
    assert(modifier && modifier->down && !modifier->locked);
    ProductivityTapModifier(&state, 0xA0);
    assert(ProductivityReleaseLatched(&state, keys) == 2);
    assert(!modifier->down);
    modifier = ProductivityTapModifier(&state, 0xA2);
    modifier = ProductivityTapModifier(&state, 0xA2);
    assert(modifier->down && modifier->locked);
    assert(ProductivityReleaseLatched(&state, keys) == 0);
    assert(ProductivityReleaseAllModifiers(&state, keys) == 1 && keys[0] == 0xA2);
    modifier = ProductivityTapModifier(&state, 0xA2);
    modifier = ProductivityTapModifier(&state, 0xA2);
    modifier = ProductivityTapModifier(&state, 0xA2);
    assert(modifier && !modifier->down && modifier->keyCode == 0);
}

static void testDisplayMapping(void) {
    ProductivityDisplayGeometry geometry = {-1920, 100, 1920, 1080, -1920, -120, 5760, 2280};
    int16_t x, y;
    assert(ProductivityMapDisplayPoint(&geometry, 960, 540, 1920, 1080, &x, &y));
    assert(x == 960 && y == 760);
    assert(ProductivityMapDisplayPoint(&geometry, -100, 5000, 1920, 1080, &x, &y));
    assert(x == 0 && y == 1300);
    assert(!ProductivityMapDisplayPoint(&geometry, 0, 0, 0, 1080, &x, &y));
    assert(ProductivityDefaultDirectTouch(true));
    assert(!ProductivityDefaultDirectTouch(false));
}


static void testClipboardDirectionAndActions(void) {
    ProductivityClipboardNewer newer = PRODUCTIVITY_CLIP_PHONE;
    assert(ProductivityChoosePasteAction(newer, true, false, true) == PRODUCTIVITY_PASTE_SEND_AND_CTRL_V);
    ProductivityClipboardNoteEvent(&newer, PRODUCTIVITY_CLIP_FROM_HOST);
    assert(newer == PRODUCTIVITY_CLIP_PC);
    assert(ProductivityChoosePasteAction(newer, true, false, true) == PRODUCTIVITY_PASTE_CTRL_V_ONLY);
    ProductivityClipboardNoteEvent(&newer, PRODUCTIVITY_CLIP_LOCAL_CHANGED);
    assert(newer == PRODUCTIVITY_CLIP_PHONE);
    assert(ProductivityChoosePasteAction(newer, false, false, true) == PRODUCTIVITY_PASTE_CTRL_V_ONLY);
    assert(ProductivityChoosePasteAction(newer, false, true, true) == PRODUCTIVITY_PASTE_SEND_AND_CTRL_V);
    ProductivityClipboardNoteEvent(&newer, PRODUCTIVITY_CLIP_SENT);
    assert(newer == PRODUCTIVITY_CLIP_PHONE);
    assert(ProductivityChoosePasteAction(newer, true, false, false) == PRODUCTIVITY_PASTE_TYPE_TEXT);
    ProductivityClipboardNoteEvent(&newer, PRODUCTIVITY_CLIP_FROM_HOST);
    assert(ProductivityChoosePasteAction(newer, false, false, false) == PRODUCTIVITY_PASTE_NONE);
}

static void testConnectionGates(void) {
    assert(!ProductivityShouldReconnectAfterFailure(false));
    assert(ProductivityShouldReconnectAfterFailure(true));
    assert(!ProductivityShouldReconnectForNetworkChange(true, true, true, true));
    assert(!ProductivityShouldReconnectForNetworkChange(true, false, false, false));
    assert(!ProductivityShouldReconnectForNetworkChange(false, false, true, true));
    assert(ProductivityShouldReconnectForNetworkChange(true, false, true, false));
    assert(ProductivityShouldReconnectForNetworkChange(true, false, false, true));
}

int main(void) {
    testQuality();
    testClipboardDirectionAndActions();
    testConnectionGates();
    testReconnect();
    testModifiers();
    testDisplayMapping();
    puts("ProductivityPolicyTests: all tests passed");
    return 0;
}
