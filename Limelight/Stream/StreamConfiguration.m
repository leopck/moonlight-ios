//
//  StreamConfiguration.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/20/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "StreamConfiguration.h"

@implementation StreamConfiguration
@synthesize host, httpsPort, appID, width, height, frameRate, bitRate, riKeyId, riKey, gamepadMask, appName, optimizeGameSettings, playAudioOnPC, swapABXYButtons, audioConfiguration, supportedVideoFormats, multiController, serverCert, serverId, rtspSessionUrl, serverCodecModeSupport;
@synthesize displayName, activeDisplayName, hasDisplayAssignment, displayX, displayY, displayWidth, displayHeight, desktopX, desktopY, desktopWidth, desktopHeight;
@synthesize resumeOnly, allowDisplayFallback, qualityPreset, userSelectedQuality, mobileQualityHint;
@synthesize allowDisplayParameter, hostCandidates, hostCandidateIndex;
@end
