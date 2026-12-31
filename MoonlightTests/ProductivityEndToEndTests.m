#import <XCTest/XCTest.h>
#import "PairManager.h"
#import "StreamManager.h"
#import "StreamView.h"
#import "AppListResponse.h"
#import "ServerInfoResponse.h"
#import "CryptoManager.h"
#import "TemporaryApp.h"

// This test is opt-in. CI supplies a real localhost Sunshine instance and an
// external pairing helper. A rendered IDR sample does not prove Windows-only
// clipboard, monitor hot-switching, or input behavior.
@interface ProductivityEndToEndTests : XCTestCase <PairCallback, ConnectionCallbacks>
@property (nonatomic) TemporaryHost *host;
@property (nonatomic) PairManager *pairManager;
@property (nonatomic) StreamManager *streamManager;
@property (nonatomic) StreamView *streamView;
@property (nonatomic) XCTestExpectation *pairExpectation;
@property (nonatomic) XCTestExpectation *frameExpectation;
@property (nonatomic) NSString *failure;
@end

@implementation ProductivityEndToEndTests

- (void)startPairing:(NSString *)pin {
    NSString *path = NSProcessInfo.processInfo.environment[@"SECONDDESK_E2E_PIN_FILE"];
    NSError *error = nil;
    if (path.length == 0 || ![pin writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:&error]) {
        self.failure = @"The CI pairing helper did not receive the PIN";
        [self.pairExpectation fulfill];
    }
}

- (void)pairSuccessful:(NSData *)serverCert forHost:(TemporaryHost *)host {
    host.serverCert = serverCert;
    host.pairState = PairStatePaired;
    self.host = host;
    [self.pairExpectation fulfill];
}

- (void)pairFailed:(NSString *)message {
    self.failure = message;
    [self.pairExpectation fulfill];
}

- (void)alreadyPairedForHost:(TemporaryHost *)host {
    self.failure = @"The CI host must be unpaired before the test starts";
    [self.pairExpectation fulfill];
}

- (void)fetchFirstApp {
    HttpManager *manager = [[HttpManager alloc] initWithHost:self.host];
    AppListResponse *response = [AppListResponse new];
    [manager executeRequestSynchronously:[HttpRequest requestForResponse:response withUrlRequest:[manager newAppListRequest]]];
    TemporaryApp *app = response.getAppList.anyObject;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (app == nil) {
            self.failure = @"No app is available on the Sunshine host";
            [self.frameExpectation fulfill];
            return;
        }
        [self startStreamWithApp:app];
    });
}

- (void)startStreamWithApp:(TemporaryApp *)app {
    StreamConfiguration *config = [StreamConfiguration new];
    config.host = self.host.activeAddress;
    config.httpsPort = self.host.httpsPort;
    config.serverCert = self.host.serverCert;
    config.serverId = self.host.serverId;
    config.appID = app.id;
    config.appName = app.name;
    config.width = 1280;
    config.height = 720;
    config.frameRate = 30;
    config.bitRate = 8000;
    config.supportedVideoFormats = VIDEO_FORMAT_H264;
    config.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
    config.displayName = @"";
    config.allowDisplayFallback = YES;
    self.streamView = [[StreamView alloc] initWithFrame:CGRectMake(0, 0, 1280, 720)];
    self.streamManager = [[StreamManager alloc] initWithConfig:config
                                                     renderView:self.streamView
                                            connectionCallbacks:self];
    NSOperationQueue *queue = [NSOperationQueue new];
    queue.name = @"SecondDesk e2e";
    [queue addOperation:self.streamManager];
}

- (void)testRealSunshinePairStartStreamAndRender {
    NSString *address = NSProcessInfo.processInfo.environment[@"SECONDDESK_E2E_HOST"];
    if (address.length == 0) {
        XCTSkip(@"No real Sunshine host is configured; no pairing or decoded frame was tested");
    }
    self.pairExpectation = [self expectationWithDescription:@"Pair with localhost Sunshine"];
    self.host = [TemporaryHost new];
    self.host.activeAddress = address;
    self.host.address = address;
    self.host.name = @"CI Sunshine";
    self.host.httpsPort = 47984;
    [CryptoManager generateKeyPairUsingSSL];
    HttpManager *manager = [[HttpManager alloc] initWithHost:self.host];
    self.pairManager = [[PairManager alloc] initWithManager:manager
                                                       host:self.host
                                                 clientCert:[CryptoManager readCertFromFile]
                                                   callback:self];
    NSOperationQueue *queue = [NSOperationQueue new];
    [queue addOperation:self.pairManager];
    [self waitForExpectations:@[self.pairExpectation] timeout:90];
    XCTAssertNil(self.failure);
    if (self.failure != nil || self.host.serverCert == nil) {
        return;
    }

    self.frameExpectation = [self expectationWithDescription:@"Decode and enqueue one real IDR frame"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        [self fetchFirstApp];
    });
    [self waitForExpectations:@[self.frameExpectation] timeout:90];
    [self.streamManager stopStream];
    XCTAssertNil(self.failure);
}

- (void)connectionStarted {}
- (void)videoContentShown { [self.frameExpectation fulfill]; }
- (void)connectionTerminated:(int)errorCode portTestResults:(unsigned int)portTestResults {
    self.failure = [NSString stringWithFormat:@"Stream ended with error %d", errorCode];
    [self.frameExpectation fulfill];
}
- (void)stageStarting:(const char*)stageName {}
- (void)stageComplete:(const char*)stageName {}
- (void)stageFailed:(const char*)stageName withError:(int)errorCode portTestFlags:(int)portTestFlags portTestResults:(unsigned int)portTestResults {
    self.failure = [NSString stringWithFormat:@"%s failed: %d", stageName, errorCode];
    [self.frameExpectation fulfill];
}
- (void)launchFailed:(NSString *)message {
    self.failure = message;
    [self.frameExpectation fulfill];
}
- (void)rumble:(unsigned short)controllerNumber lowFreqMotor:(unsigned short)lowFreqMotor highFreqMotor:(unsigned short)highFreqMotor {}
- (void)connectionStatusUpdate:(int)status {}
- (void)setHdrMode:(bool)enabled {}
- (void)rumbleTriggers:(uint16_t)controllerNumber leftTrigger:(uint16_t)leftTrigger rightTrigger:(uint16_t)rightTrigger {}
- (void)setMotionEventState:(uint16_t)controllerNumber motionType:(uint8_t)motionType reportRateHz:(uint16_t)reportRateHz {}
- (void)setControllerLed:(uint16_t)controllerNumber r:(uint8_t)r g:(uint8_t)g b:(uint8_t)b {}
- (void)displayListUpdated:(NSArray *)displays {}
- (void)displayAssignmentUpdated {}
- (void)displayFellBackToDefault {}
- (void)pairingLost {
    self.failure = @"Pairing was lost";
    [self.frameExpectation fulfill];
}

@end
