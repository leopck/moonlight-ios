#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    PRODUCTIVITY_QUALITY_WORK = 0,
    PRODUCTIVITY_QUALITY_GAME = 1,
    PRODUCTIVITY_QUALITY_MOBILE = 2,
} ProductivityQuality;

typedef struct {
    int width;
    int height;
    int frameRate;
    int bitRateKbps;
    bool optimizeGameSettings;
} ProductivityQualityConfig;

ProductivityQuality ProductivitySelectQuality(ProductivityQuality requested,
                                               bool userSelected,
                                               bool metered);
void ProductivityApplyQuality(ProductivityQuality quality,
                              int nativeWidth,
                              int nativeHeight,
                              ProductivityQualityConfig *config);

// The sequence is the delay before each attempt. Attempts after 15 seconds use
// 10 seconds, and no attempt starts after two minutes.
typedef struct {
    uint64_t startedAtMs;
    unsigned int attempts;
    bool active;
} ProductivityReconnectPolicy;

void ProductivityReconnectStart(ProductivityReconnectPolicy *policy, uint64_t nowMs);
void ProductivityReconnectStop(ProductivityReconnectPolicy *policy);
bool ProductivityReconnectNextDelay(ProductivityReconnectPolicy *policy,
                                    uint64_t nowMs,
                                    unsigned int *delaySeconds);

typedef struct {
    int16_t keyCode;
    bool down;
    bool locked;
} ProductivityModifier;

typedef struct {
    ProductivityModifier modifiers[4];
} ProductivityModifierState;

bool ProductivityIsModifier(int16_t keyCode);
ProductivityModifier *ProductivityTapModifier(ProductivityModifierState *state,
                                               int16_t keyCode);
// Locked modifiers stay down. Latched modifiers are released after one key.
size_t ProductivityReleaseLatched(ProductivityModifierState *state,
                                  int16_t releasedKeys[4]);
size_t ProductivityReleaseAllModifiers(ProductivityModifierState *state,
                                       int16_t releasedKeys[4]);

bool ProductivityDefaultDirectTouch(bool tablet);

typedef struct {
    double displayX;
    double displayY;
    double displayWidth;
    double displayHeight;
    double desktopX;
    double desktopY;
    double desktopWidth;
    double desktopHeight;
} ProductivityDisplayGeometry;

// Maps a point in the visible picture to virtual desktop coordinates. The host
// uses DisplayGeometry only when launch returned ProductivityDisplay.
bool ProductivityMapDisplayPoint(const ProductivityDisplayGeometry *geometry,
                                 double localX,
                                 double localY,
                                 double localWidth,
                                 double localHeight,
                                 int16_t *hostX,
                                 int16_t *hostY);

#ifdef __cplusplus
}
#endif
