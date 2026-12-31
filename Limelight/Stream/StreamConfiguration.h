//
//  StreamConfiguration.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/20/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

@interface StreamConfiguration : NSObject

@property NSString* host;
@property unsigned short httpsPort;
@property NSString* appVersion;
@property NSString* gfeVersion;
@property NSString* appID;
@property NSString* appName;
@property NSString* rtspSessionUrl;
@property int serverCodecModeSupport;
@property int width;
@property int height;
@property int frameRate;
@property int bitRate;
@property int riKeyId;
@property NSData* riKey;
@property int gamepadMask;
@property BOOL optimizeGameSettings;
@property BOOL playAudioOnPC;
@property BOOL swapABXYButtons;
@property int audioConfiguration;
@property int supportedVideoFormats;
@property BOOL multiController;
@property BOOL useFramePacing;
@property NSData* serverCert;
@property NSString* serverId;

// Productivity state is kept with each attempt so resume uses the same display.
@property NSString* displayName;
@property NSString* activeDisplayName;
@property BOOL hasDisplayAssignment;
@property int displayX;
@property int displayY;
@property int displayWidth;
@property int displayHeight;
@property int desktopX;
@property int desktopY;
@property int desktopWidth;
@property int desktopHeight;
@property BOOL allowDisplayParameter;
@property NSArray<NSString *> *hostCandidates;
@property NSInteger hostCandidateIndex;
@property BOOL resumeOnly;
@property BOOL allowDisplayFallback;
@property int qualityPreset;
@property BOOL userSelectedQuality;
@property BOOL mobileQualityHint;

@end
