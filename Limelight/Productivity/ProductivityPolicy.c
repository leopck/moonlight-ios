#include "ProductivityPolicy.h"

#include <limits.h>
#include <math.h>

ProductivityQuality ProductivitySelectQuality(ProductivityQuality requested,
                                               bool userSelected,
                                               bool metered) {
    if (metered && !userSelected) {
        return PRODUCTIVITY_QUALITY_MOBILE;
    }
    return requested;
}

void ProductivityApplyQuality(ProductivityQuality quality,
                              int nativeWidth,
                              int nativeHeight,
                              ProductivityQualityConfig *config) {
    if (config == NULL) {
        return;
    }
    switch (quality) {
        case PRODUCTIVITY_QUALITY_WORK:
            config->width = nativeWidth;
            config->height = nativeHeight;
            config->frameRate = 60;
            config->bitRateKbps = 20000;
            config->optimizeGameSettings = false;
            break;
        case PRODUCTIVITY_QUALITY_MOBILE:
            if (config->width > 0 && config->height > 0 && config->width < 1280 && config->height < 720) {
                if ((int64_t)config->width * 720 >= (int64_t)config->height * 1280) {
                    config->height = (int)((int64_t)config->height * 1280 / config->width);
                    config->width = 1280;
                }
                else {
                    config->width = (int)((int64_t)config->width * 720 / config->height);
                    config->height = 720;
                }
            }
            if (config->width > 1920 || config->height > 1080) {
                if (config->width * 1080 >= config->height * 1920) {
                    config->height = config->width > 0 ? (int)((int64_t)config->height * 1920 / config->width) : 1080;
                    config->width = 1920;
                }
                else {
                    config->width = config->height > 0 ? (int)((int64_t)config->width * 1080 / config->height) : 1920;
                    config->height = 1080;
                }
            }
            config->width &= ~1;
            config->height &= ~1;
            if (config->frameRate > 60 || config->frameRate <= 0) {
                config->frameRate = 60;
            }
            config->bitRateKbps = 8000;
            config->optimizeGameSettings = false;
            break;
        case PRODUCTIVITY_QUALITY_GAME:
            break;
    }
}

void ProductivityReconnectStart(ProductivityReconnectPolicy *policy, uint64_t nowMs) {
    if (policy == NULL || policy->active) {
        return;
    }
    policy->startedAtMs = nowMs;
    policy->attempts = 0;
    policy->active = true;
}

void ProductivityReconnectStop(ProductivityReconnectPolicy *policy) {
    if (policy != NULL) {
        policy->active = false;
        policy->attempts = 0;
    }
}

bool ProductivityReconnectNextDelay(ProductivityReconnectPolicy *policy,
                                    uint64_t nowMs,
                                    unsigned int *delaySeconds) {
    static const unsigned int delays[] = {0, 1, 2, 4, 8};
    unsigned int delay;

    if (policy == NULL || !policy->active || delaySeconds == NULL || nowMs < policy->startedAtMs ||
        nowMs - policy->startedAtMs > 120000) {
        return false;
    }
    delay = policy->attempts < sizeof(delays) / sizeof(delays[0])
        ? delays[policy->attempts]
        : 10;
    policy->attempts++;
    *delaySeconds = delay;
    return true;
}

static ProductivityModifier *findModifier(ProductivityModifierState *state, int16_t keyCode) {
    size_t i;
    ProductivityModifier *freeSlot = NULL;
    for (i = 0; i < 4; i++) {
        if (state->modifiers[i].keyCode == keyCode) {
            return &state->modifiers[i];
        }
        if (state->modifiers[i].keyCode == 0 && freeSlot == NULL) {
            freeSlot = &state->modifiers[i];
        }
    }
    return freeSlot;
}

bool ProductivityIsModifier(int16_t keyCode) {
    return keyCode == 0xA2 || keyCode == 0xA4 || keyCode == 0xA0 || keyCode == 0x5B;
}

ProductivityModifier *ProductivityTapModifier(ProductivityModifierState *state,
                                               int16_t keyCode) {
    ProductivityModifier *modifier;
    if (state == NULL || !ProductivityIsModifier(keyCode)) {
        return NULL;
    }
    modifier = findModifier(state, keyCode);
    if (modifier == NULL) {
        return NULL;
    }
    if (!modifier->down) {
        modifier->keyCode = keyCode;
        modifier->down = true;
        modifier->locked = false;
    }
    else if (!modifier->locked) {
        modifier->locked = true;
    }
    else {
        modifier->down = false;
        modifier->locked = false;
        modifier->keyCode = 0;
    }
    return modifier;
}

size_t ProductivityReleaseLatched(ProductivityModifierState *state,
                                  int16_t releasedKeys[4]) {
    size_t i, count = 0;
    if (state == NULL || releasedKeys == NULL) {
        return 0;
    }
    for (i = 0; i < 4; i++) {
        if (state->modifiers[i].down && !state->modifiers[i].locked) {
            releasedKeys[count++] = state->modifiers[i].keyCode;
            state->modifiers[i].keyCode = 0;
            state->modifiers[i].down = false;
        }
    }
    return count;
}

size_t ProductivityReleaseAllModifiers(ProductivityModifierState *state,
                                       int16_t releasedKeys[4]) {
    size_t i, count = 0;
    if (state == NULL || releasedKeys == NULL) {
        return 0;
    }
    for (i = 0; i < 4; i++) {
        if (state->modifiers[i].down) {
            releasedKeys[count++] = state->modifiers[i].keyCode;
        }
        state->modifiers[i].keyCode = 0;
        state->modifiers[i].down = false;
        state->modifiers[i].locked = false;
    }
    return count;
}


void ProductivityClipboardNoteEvent(ProductivityClipboardNewer *newer,
                                    ProductivityClipboardEvent event) {
    if (newer == NULL) {
        return;
    }
    switch (event) {
        case PRODUCTIVITY_CLIP_LOCAL_CHANGED:
        case PRODUCTIVITY_CLIP_SENT:
            *newer = PRODUCTIVITY_CLIP_PHONE;
            break;
        case PRODUCTIVITY_CLIP_FROM_HOST:
            *newer = PRODUCTIVITY_CLIP_PC;
            break;
    }
}

ProductivityPasteAction ProductivityChoosePasteAction(ProductivityClipboardNewer newer,
                                                       bool hasStrings,
                                                       bool hasImages,
                                                       bool negotiated) {
    if (!negotiated) {
        return newer == PRODUCTIVITY_CLIP_PHONE && hasStrings ? PRODUCTIVITY_PASTE_TYPE_TEXT : PRODUCTIVITY_PASTE_NONE;
    }
    if (newer == PRODUCTIVITY_CLIP_PHONE && (hasStrings || hasImages)) {
        return PRODUCTIVITY_PASTE_SEND_AND_CTRL_V;
    }
    return PRODUCTIVITY_PASTE_CTRL_V_ONLY;
}

bool ProductivityShouldReconnectAfterFailure(bool connectionStarted) {
    return connectionStarted;
}

bool ProductivityShouldReconnectForNetworkChange(bool connectionStarted,
                                                 bool usesVpn,
                                                 bool interfaceChanged,
                                                 bool pathCameBack) {
    return connectionStarted && !usesVpn && (interfaceChanged || pathCameBack);
}

bool ProductivityDefaultDirectTouch(bool tablet) {
    return tablet;
}

static int16_t clampHostCoordinate(double value) {
    if (value < SHRT_MIN) {
        return SHRT_MIN;
    }
    if (value > SHRT_MAX) {
        return SHRT_MAX;
    }
    return (int16_t)lround(value);
}

bool ProductivityMapDisplayPoint(const ProductivityDisplayGeometry *geometry,
                                 double localX,
                                 double localY,
                                 double localWidth,
                                 double localHeight,
                                 int16_t *hostX,
                                 int16_t *hostY) {
    double x, y;
    if (geometry == NULL || hostX == NULL || hostY == NULL || localWidth <= 0 || localHeight <= 0 ||
        geometry->displayWidth <= 0 || geometry->displayHeight <= 0 ||
        geometry->desktopWidth <= 0 || geometry->desktopHeight <= 0 ||
        geometry->desktopWidth > SHRT_MAX || geometry->desktopHeight > SHRT_MAX) {
        return false;
    }
    if (localX < 0) {
        localX = 0;
    }
    else if (localX > localWidth) {
        localX = localWidth;
    }
    if (localY < 0) {
        localY = 0;
    }
    else if (localY > localHeight) {
        localY = localHeight;
    }
    x = localX * geometry->displayWidth / localWidth + geometry->displayX - geometry->desktopX;
    y = localY * geometry->displayHeight / localHeight + geometry->displayY - geometry->desktopY;
    if (!isfinite(x) || !isfinite(y)) {
        return false;
    }
    *hostX = clampHostCoordinate(x);
    *hostY = clampHostCoordinate(y);
    return true;
}
