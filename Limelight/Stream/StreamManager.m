//
//  StreamManager.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/20/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "StreamManager.h"
#import "CryptoManager.h"
#import "HttpManager.h"
#import "Utils.h"

#import "StreamView.h"
#import "ServerInfoResponse.h"
#import "HttpResponse.h"
#import "HttpRequest.h"
#import "IdManager.h"
#import "TemporaryHost.h"
#if !TARGET_OS_TV
#import "ProductivityDisplay.h"
#import "ProductivityClipboard.h"
#endif

#include <Limelight.h>

@interface StreamManager () <ConnectionCallbacks>
@end

@implementation StreamManager {
    StreamConfiguration* _config;

    UIView* _renderView;
    id<ConnectionCallbacks> _callbacks;
    HttpManager* _httpManager;
    Connection* _connection;
}

- (id) initWithConfig:(StreamConfiguration*)config renderView:(UIView*)view connectionCallbacks:(id<ConnectionCallbacks>)callbacks {
    self = [super init];
    _config = config;
    _renderView = view;
    _callbacks = callbacks;
    _config.riKey = [Utils randomBytes:16];
    _config.riKeyId = arc4random();
    return self;
}

- (void)main {
    if (self.isCancelled) {
        return;
    }
#if !TARGET_OS_TV
    if (_config.hostCandidateIndex >= 0 && _config.hostCandidateIndex < (NSInteger)_config.hostCandidates.count) {
        _config.host = _config.hostCandidates[_config.hostCandidateIndex];
    }
#endif

    [CryptoManager generateKeyPairUsingSSL];
    
    BOOL isCaTrusted = [TemporaryHost isCaTrustedServerId:_config.serverId];
    HttpManager* hMan = [[HttpManager alloc] initWithAddress:_config.host
                                                   httpsPort:_config.httpsPort
                                                  serverCert:(isCaTrusted ? nil : _config.serverCert)
                                                  useTrueUid:NO
                                                 preferHttps:isCaTrusted];
    @synchronized (self) {
        if (self.isCancelled) {
            return;
        }
        _httpManager = hMan;
    }

    @try {
        ServerInfoResponse* serverInfoResp = [[ServerInfoResponse alloc] init];
        [hMan executeRequestSynchronously:[HttpRequest requestForResponse:serverInfoResp withUrlRequest:[hMan newServerInfoRequest:false]
                                           fallbackError:401 fallbackRequest:[hMan newHttpServerInfoRequest]]];
        if (self.isCancelled) {
            return;
        }

        NSString* pairStatus = [serverInfoResp getStringTag:@"PairStatus"];
        NSString* appversion = [serverInfoResp getStringTag:@"appversion"];
        NSString* gfeVersion = [serverInfoResp getStringTag:@"GfeVersion"];
        NSString* serverState = [serverInfoResp getStringTag:@"state"];
        if (![serverInfoResp isStatusOk]) {
            [self launchFailed:serverInfoResp.statusMessage];
            return;
        }
        else if (pairStatus == NULL || appversion == NULL || serverState == NULL) {
            [self launchFailed:@"Failed to connect to PC"];
            return;
        }

        // Preserve the shared placeholder UID for GFE, but allow non-GFE hosts
        // to identify and manage this client using its real persisted UID.
        [hMan setUseTrueUid:![serverState containsString:@"MJOLNIR"]];
        
        if (![pairStatus isEqualToString:@"1"]) {
#if !TARGET_OS_TV
            [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
                if ([callbacks respondsToSelector:@selector(pairingLost)]) {
                    [callbacks pairingLost];
                }
            }];
#endif
            [self launchFailed:@"Device not paired to PC"];
            return;
        }
        
        // Only perform this check on GFE (as indicated by MJOLNIR in state value)
        if ((_config.width > 4096 || _config.height > 4096) && [serverState containsString:@"MJOLNIR"]) {
            // Pascal added support for 8K HEVC encoding support. Maxwell 2 could encode HEVC but only up to 4K.
            // We can't directly identify Pascal, but we can look for HEVC Main10 which was added in the same generation.
            NSString* codecSupport = [serverInfoResp getStringTag:@"ServerCodecModeSupport"];
            if (codecSupport == nil || !([codecSupport intValue] & 0x200)) {
                [self launchFailed:@"Your host PC's GPU doesn't support streaming video resolutions over 4K."];
                return;
            }
        }
        
        // Populate the config's version fields from serverinfo
        _config.appVersion = appversion;
        _config.gfeVersion = gfeVersion;
#if !TARGET_OS_TV
        _config.allowDisplayParameter = ![serverState containsString:@"MJOLNIR"];
#endif
        
        // resumeApp and launchApp handle calling launchFailed
        NSString* sessionUrl;
        if (_config.resumeOnly) {
            if (![self resumeApp:hMan receiveSessionUrl:&sessionUrl]) {
                return;
            }
        }
        else if ([serverState hasSuffix:@"_SERVER_BUSY"]) {
            // App already running, resume it
            if (![self resumeApp:hMan receiveSessionUrl:&sessionUrl]) {
                return;
            }
        } else {
            // Start app
            if (![self launchApp:hMan receiveSessionUrl:&sessionUrl]) {
                return;
            }
        }
        
        if (self.isCancelled) {
            return;
        }
        
        // Populate RTSP session URL from launch/resume response
        _config.rtspSessionUrl = sessionUrl;
    }
    @finally {
        @synchronized (self) {
            _httpManager = nil;
        }
    }
    
    // Initializing the renderer must be done on the main thread
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.isCancelled) {
            return;
        }
        VideoDecoderRenderer* renderer = [[VideoDecoderRenderer alloc] initWithView:self->_renderView callbacks:self useFramePacing:self->_config.useFramePacing];
        Connection* connection = [[Connection alloc] initWithConfig:self->_config renderer:renderer connectionCallbacks:self];
        @synchronized (self) {
            if (self.isCancelled) {
                return;
            }
            self->_connection = connection;
        }
        [connection start];
    });
}

- (void) dispatchToCallbacks:(void (^)(id<ConnectionCallbacks> callbacks))block
{
    if (self.isCancelled) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.isCancelled) {
            return;
        }
        id<ConnectionCallbacks> callbacks;
        @synchronized (self) {
            callbacks = self->_callbacks;
        }
        if (callbacks != nil) {
            block(callbacks);
        }
    });
}

- (void) terminateConnection
{
    Connection* connection;
    @synchronized (self) {
        connection = _connection;
        _connection = nil;
    }
    [connection terminate];
}

- (void) cancel
{
    [super cancel];
    HttpManager* httpManager;
    @synchronized (self) {
        httpManager = _httpManager;
    }
    [httpManager cancel];
}

- (void) stopStream
{
    [self cancel];
    @synchronized (self) {
        _callbacks = nil;
    }
    [self terminateConnection];
}

- (void) connectionStarted {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks connectionStarted];
    }];
#if !TARGET_OS_TV
    [self fetchDisplayList];
#endif
}

- (void) connectionTerminated:(int)errorCode portTestResults:(unsigned int)portTestResults {
    [self terminateConnection];
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks connectionTerminated:errorCode portTestResults:portTestResults];
    }];
}

- (void) stageStarting:(const char*)stageName {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks stageStarting:stageName];
    }];
}

- (void) stageComplete:(const char*)stageName {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks stageComplete:stageName];
    }];
}

- (void) stageFailed:(const char*)stageName withError:(int)errorCode portTestFlags:(int)portTestFlags portTestResults:(unsigned int)portTestResults {
    [self terminateConnection];
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks stageFailed:stageName withError:errorCode portTestFlags:portTestFlags portTestResults:portTestResults];
    }];
}

- (void) launchFailed:(NSString*)message {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks launchFailed:message];
    }];
}

#if !TARGET_OS_TV
- (void)sessionEndedOnHost {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        if ([callbacks respondsToSelector:@selector(sessionEndedOnHost)]) {
            [callbacks sessionEndedOnHost];
        }
    }];
}
#endif

- (void) rumble:(unsigned short)controllerNumber lowFreqMotor:(unsigned short)lowFreqMotor highFreqMotor:(unsigned short)highFreqMotor {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks rumble:controllerNumber lowFreqMotor:lowFreqMotor highFreqMotor:highFreqMotor];
    }];
}

- (void) connectionStatusUpdate:(int)status {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks connectionStatusUpdate:status];
    }];
}

- (void) setHdrMode:(bool)enabled {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks setHdrMode:enabled];
    }];
}

- (void) rumbleTriggers:(uint16_t)controllerNumber leftTrigger:(uint16_t)leftTrigger rightTrigger:(uint16_t)rightTrigger {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks rumbleTriggers:controllerNumber leftTrigger:leftTrigger rightTrigger:rightTrigger];
    }];
}

- (void) setMotionEventState:(uint16_t)controllerNumber motionType:(uint8_t)motionType reportRateHz:(uint16_t)reportRateHz {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks setMotionEventState:controllerNumber motionType:motionType reportRateHz:reportRateHz];
    }];
}

- (void) setControllerLed:(uint16_t)controllerNumber r:(uint8_t)r g:(uint8_t)g b:(uint8_t)b {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks setControllerLed:controllerNumber r:r g:g b:b];
    }];
}

- (void) videoContentShown {
    [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
        [callbacks videoContentShown];
    }];
}

- (BOOL) launchApp:(HttpManager*)hMan receiveSessionUrl:(NSString**)sessionUrl {
    return [self launchOrResumeApp:hMan verb:@"launch" receiveSessionUrl:sessionUrl];
}

- (BOOL) launchOrResumeApp:(HttpManager*)hMan
                       verb:(NSString*)verb
          receiveSessionUrl:(NSString**)sessionUrl {
#if !TARGET_OS_TV
    BOOL usedFallback = NO;
#endif
    // A pending launch or capture restart is not a reconnect failure.
    for (int attempt = 0; attempt <= 20; attempt++) {
        HttpResponse* response = [[HttpResponse alloc] init];
        [hMan executeRequestSynchronously:[HttpRequest requestForResponse:response
                                                           withUrlRequest:[hMan newLaunchOrResumeRequest:verb config:_config]]];
        if (self.isCancelled) {
            return FALSE;
        }
        if (response.statusCode == 503 && attempt < 20) {
            [NSThread sleepForTimeInterval:0.5];
            continue;
        }
#if !TARGET_OS_TV
        if (response.statusCode == 404 && !usedFallback && _config.allowDisplayFallback && _config.displayName.length > 0) {
            usedFallback = YES;
            _config.displayName = @"";
            [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
                if ([callbacks respondsToSelector:@selector(displayFellBackToDefault)]) {
                    [callbacks displayFellBackToDefault];
                }
            }];
            continue;
        }
#endif
        NSString *successValue = [response getStringTag:[verb isEqualToString:@"launch"] ? @"gamesession" : @"resume"];
        if (![response isStatusOk]) {
            [self launchFailed:response.statusMessage];
            Log(LOG_E, @"Failed %@ response: %@", verb, response.statusMessage);
            return FALSE;
        }
        if (successValue == NULL || [successValue isEqualToString:@"0"]) {
#if !TARGET_OS_TV
            if ([verb isEqualToString:@"resume"] && [successValue isEqualToString:@"0"]) {
                [self sessionEndedOnHost];
                return FALSE;
            }
#endif
            [self launchFailed:[NSString stringWithFormat:@"Failed to %@ app", verb]];
            return FALSE;
        }
        *sessionUrl = [response getStringTag:@"sessionUrl0"];
#if !TARGET_OS_TV
        ProductivityDisplay* assignment = [ProductivityDisplay assignmentFromXML:response.data];
        _config.hasDisplayAssignment = assignment != nil;
        if (assignment != nil) {
            _config.activeDisplayName = assignment.name;
            _config.displayX = (int)assignment.x;
            _config.displayY = (int)assignment.y;
            _config.displayWidth = (int)assignment.width;
            _config.displayHeight = (int)assignment.height;
            _config.desktopX = (int)assignment.desktopX;
            _config.desktopY = (int)assignment.desktopY;
            _config.desktopWidth = (int)assignment.desktopWidth;
            _config.desktopHeight = (int)assignment.desktopHeight;
        }
        [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
            if ([callbacks respondsToSelector:@selector(displayAssignmentUpdated)]) {
                [callbacks displayAssignmentUpdated];
            }
        }];
#endif
        return TRUE;
    }
    [self launchFailed:@"The host display did not become ready"];
    return FALSE;
}

#if !TARGET_OS_TV
- (HttpManager*) newHttpManager {
    BOOL isCaTrusted = [TemporaryHost isCaTrustedServerId:_config.serverId];
    return [[HttpManager alloc] initWithAddress:_config.host
                                      httpsPort:_config.httpsPort
                                     serverCert:(isCaTrusted ? nil : _config.serverCert)
                                     useTrueUid:YES
                                    preferHttps:isCaTrusted];
}

- (void) fetchDisplayList {
    if (!_config.hasDisplayAssignment) {
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        HttpManager* manager = [self newHttpManager];
        @synchronized (self) {
            if (self.isCancelled) {
                return;
            }
            self->_httpManager = manager;
        }
        NSArray* displays = nil;
        for (int attempt = 0; attempt < 20 && !self.isCancelled; attempt++) {
            NSError* error = nil;
            NSData* data = [manager executeRawRequestWithPath:@"/displaylist"
                                                        query:nil
                                                    useHttps:YES
                                                     postBody:nil
                                                  contentType:nil
                                                    timeoutMs:2000
                                             pinnedCert:_config.serverCert
                                                        error:&error];
            if (data != nil) {
                displays = [ProductivityDisplay displayListFromXML:data];
                break;
            }
            if (error.code != 503) {
                break;
            }
            [NSThread sleepForTimeInterval:0.5];
        }
        @synchronized (self) {
            if (self->_httpManager == manager) {
                self->_httpManager = nil;
            }
        }
        [self dispatchToCallbacks:^(id<ConnectionCallbacks> callbacks) {
            if ([callbacks respondsToSelector:@selector(displayListUpdated:)]) {
                [callbacks displayListUpdated:displays];
            }
        }];
    });
}
#endif

- (void) pasteFromUserAction {
#if !TARGET_OS_TV
    Connection* connection;
    @synchronized (self) {
        connection = _connection;
    }
    [connection.clipboard pasteFromUserAction];
#endif
}

- (void) resetRendererAfterBackground {
#if !TARGET_OS_TV
    Connection* connection;
    @synchronized (self) {
        connection = _connection;
    }
    [connection resetRendererAfterBackground];
#endif
}


- (BOOL) resumeApp:(HttpManager*)hMan receiveSessionUrl:(NSString**)sessionUrl {
    return [self launchOrResumeApp:hMan verb:@"resume" receiveSessionUrl:sessionUrl];
}

- (NSString*) getStatsOverlayText {
    video_stats_t stats;
    
    Connection* connection;
    @synchronized (self) {
        connection = _connection;
    }
    if (!connection) {
        return nil;
    }
    
    if (![connection getVideoStats:&stats]) {
        return nil;
    }
    
    uint32_t rtt, variance;
    NSString* latencyString;
    if (LiGetEstimatedRttInfo(&rtt, &variance)) {
        latencyString = [NSString stringWithFormat:@"%u ms (variance: %u ms)", rtt, variance];
    }
    else {
        latencyString = @"N/A";
    }
    
    NSString* hostProcessingString;
    if (stats.framesWithHostProcessingLatency != 0) {
        hostProcessingString = [NSString stringWithFormat:@"\nHost processing latency min/max/avg: %.1f/%.1f/%.1f ms",
                                stats.minHostProcessingLatency / 10.f,
                                stats.maxHostProcessingLatency / 10.f,
                                (float)stats.totalHostProcessingLatency / stats.framesWithHostProcessingLatency / 10.f];
    }
    else {
        hostProcessingString = @"";
    }
    
    float interval = stats.endTime - stats.startTime;
    return [NSString stringWithFormat:@"Video stream: %dx%d %.2f FPS (Codec: %@)\nFrames dropped by your network connection: %.2f%%\nAverage network latency: %@%@",
            _config.width,
            _config.height,
            stats.totalFrames / interval,
            [connection getActiveCodecName],
            (float)stats.networkDroppedFrames / stats.totalFrames * 100,
            latencyString,
            hostProcessingString];
}

@end
