//
//  StreamFrameViewController.m
//  Moonlight
//
//  Created by Diego Waxemberg on 1/18/14.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import "StreamFrameViewController.h"
#import "MainFrameViewController.h"
#import "VideoDecoderRenderer.h"
#import "StreamManager.h"
#import "ControllerSupport.h"
#import "DataManager.h"
#if !TARGET_OS_TV
#import "ProductivityMenuViewController.h"
#import "ProductivityNetworkMonitor.h"
#endif

#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <Limelight.h>

#if TARGET_OS_TV
#import <AVFoundation/AVDisplayCriteria.h>
#import <AVKit/AVDisplayManager.h>
#import <AVKit/UIWindow.h>
#endif

@interface AVDisplayCriteria()
@property(readonly) int videoDynamicRange;
@property(readonly, nonatomic) float refreshRate;
- (id)initWithRefreshRate:(float)arg1 videoDynamicRange:(int)arg2;
@end

#if !TARGET_OS_TV
// How far a swipe from the left edge must go to end the stream. Taps and short
// drags near the edge (like on a dock at the side of the host's desktop) stay
// well under this, while a deliberate swipe easily covers it.
static const CGFloat MIN_EXIT_SWIPE_DISTANCE = 100;
#endif

#if !TARGET_OS_TV
@interface StreamFrameViewController () <ProductivityMenuDelegate>
@end
#endif

@implementation StreamFrameViewController {
    ControllerSupport *_controllerSupport;
    StreamManager *_streamMan;
    TemporarySettings *_settings;
    NSTimer *_inactivityTimer;
    NSTimer *_statsUpdateTimer;
    UITapGestureRecognizer *_menuTapGestureRecognizer;
    UITapGestureRecognizer *_menuDoubleTapGestureRecognizer;
    UITapGestureRecognizer *_playPauseTapGestureRecognizer;
    UITextView *_overlayView;
    UILabel *_stageLabel;
    UILabel *_tipLabel;
    UIActivityIndicatorView *_spinner;
    StreamView *_streamView;
    UIScrollView *_scrollView;
    BOOL _userIsInteracting;
    CGSize _keyboardSize;
    
#if !TARGET_OS_TV
    UIScreenEdgePanGestureRecognizer *_exitSwipeRecognizer;
    NSArray<ProductivityDisplay*>* _displays;
    UIButton* _sessionHandle;
    ProductivityNetworkMonitor* _networkMonitor;
    UIView* _reconnectOverlay;
    UILabel* _reconnectLabel;
    NSTimer* _reconnectTimer;
    ProductivityReconnectPolicy _reconnectPolicy;
    NSOperationQueue* _streamQueue;
    BOOL _manualDisconnect;
    BOOL _connectionHasStarted;
    BOOL _everStartedSession;
    BOOL _initialStreamStarted;
    NSTimer *_initialStartTimer;
    uint32_t _networkInterfaces;
    NSInteger _lastHostIndex;
    NSUInteger _hostAddressAttempt;
    BOOL _monitorSwitchInProgress;
    BOOL _monitorFallbackInProgress;
    BOOL _resumeAfterBackground;
    NSString* _previousDisplayName;
    NSString* _monitorFailureMessage;
    BOOL _networkWasAvailable;
    BOOL _hasNetworkPath;
    int _baseWidth;
    int _baseHeight;
    int _baseFrameRate;
    int _baseBitRate;
    BOOL _baseOptimizeGameSettings;
    CGPoint _zoomAnchorInVideo;
    ProductivityQuality _requestedQuality;
#endif
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    
#if !TARGET_OS_TV
    [[self revealViewController] setPrimaryViewController:self];
#endif
}

#if TARGET_OS_TV
- (void)controllerPauseButtonPressed:(id)sender { }
- (void)controllerPauseButtonDoublePressed:(id)sender {
    Log(LOG_I, @"Menu double-pressed -- backing out of stream");
    [self returnToMainFrame];
}
- (void)controllerPlayPauseButtonPressed:(id)sender {
    Log(LOG_I, @"Play/Pause button pressed -- backing out of stream");
    [self returnToMainFrame];
}
#endif


- (void)viewDidLoad
{
    [super viewDidLoad];
    
    [self.navigationController setNavigationBarHidden:YES animated:YES];
    
    [UIApplication sharedApplication].idleTimerDisabled = YES;
    
    _settings = [[[DataManager alloc] init] getSettings];
#if !TARGET_OS_TV
    _baseWidth = self.streamConfig.width;
    _baseHeight = self.streamConfig.height;
    _baseFrameRate = self.streamConfig.frameRate;
    _baseBitRate = self.streamConfig.bitRate;
    _baseOptimizeGameSettings = self.streamConfig.optimizeGameSettings;
    _streamQueue = [[NSOperationQueue alloc] init];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    _requestedQuality = [defaults objectForKey:@"ProductivityQualityPreset"] == nil ?
        PRODUCTIVITY_QUALITY_WORK : (int)[defaults integerForKey:@"ProductivityQualityPreset"];
    self.streamConfig.userSelectedQuality = [defaults boolForKey:@"ProductivityQualityChosen"];
    self.streamConfig.displayName = [defaults stringForKey:[self monitorDefaultsKey]] ?: @"";
    self.streamConfig.allowDisplayFallback = YES;
    [self applySelectedQuality];
#endif
    
    _stageLabel = [[UILabel alloc] init];
    [_stageLabel setUserInteractionEnabled:NO];
    [_stageLabel setText:[NSString stringWithFormat:@"Starting %@...", self.streamConfig.appName]];
    [_stageLabel sizeToFit];
    _stageLabel.textAlignment = NSTextAlignmentCenter;
    _stageLabel.textColor = [UIColor whiteColor];
    _stageLabel.center = CGPointMake(self.view.frame.size.width / 2, self.view.frame.size.height / 2);
    
    _spinner = [[UIActivityIndicatorView alloc] init];
    [_spinner setUserInteractionEnabled:NO];
#if TARGET_OS_TV
    [_spinner setActivityIndicatorViewStyle:UIActivityIndicatorViewStyleLarge];
#else
    [_spinner setActivityIndicatorViewStyle:UIActivityIndicatorViewStyleMedium];
#endif
    [_spinner setColor:[UIColor whiteColor]];
    [_spinner sizeToFit];
    [_spinner startAnimating];
    _spinner.center = CGPointMake(self.view.frame.size.width / 2, self.view.frame.size.height / 2 - _stageLabel.frame.size.height - _spinner.frame.size.height);
    
    _controllerSupport = [[ControllerSupport alloc] initWithConfig:self.streamConfig delegate:self];
    _inactivityTimer = nil;
    
    _streamView = [[StreamView alloc] initWithFrame:self.view.frame];
    [_streamView setupStreamView:_controllerSupport interactionDelegate:self config:self.streamConfig];
    
#if TARGET_OS_TV
    if (!_menuTapGestureRecognizer || !_menuDoubleTapGestureRecognizer || !_playPauseTapGestureRecognizer) {
        _menuTapGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(controllerPauseButtonPressed:)];
        _menuTapGestureRecognizer.allowedPressTypes = @[@(UIPressTypeMenu)];

        _playPauseTapGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(controllerPlayPauseButtonPressed:)];
        _playPauseTapGestureRecognizer.allowedPressTypes = @[@(UIPressTypePlayPause)];
        
        _menuDoubleTapGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(controllerPauseButtonDoublePressed:)];
        _menuDoubleTapGestureRecognizer.numberOfTapsRequired = 2;
        [_menuTapGestureRecognizer requireGestureRecognizerToFail:_menuDoubleTapGestureRecognizer];
        _menuDoubleTapGestureRecognizer.allowedPressTypes = @[@(UIPressTypeMenu)];
    }
    
    [self.view addGestureRecognizer:_menuTapGestureRecognizer];
    [self.view addGestureRecognizer:_menuDoubleTapGestureRecognizer];
    [self.view addGestureRecognizer:_playPauseTapGestureRecognizer];

#else
    _exitSwipeRecognizer = [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(edgeSwiped:)];
    _exitSwipeRecognizer.edges = UIRectEdgeLeft;
    
    // Only a finger can swipe to end the stream, so dragging a mouse
    // along the edge of the screen won't end it
    _exitSwipeRecognizer.allowedTouchTypes = @[@(UITouchTypeDirect)];
    
    _exitSwipeRecognizer.delaysTouchesBegan = NO;
    _exitSwipeRecognizer.delaysTouchesEnded = NO;
    
    [self.view addGestureRecognizer:_exitSwipeRecognizer];
#endif
    
    _tipLabel = [[UILabel alloc] init];
    [_tipLabel setUserInteractionEnabled:NO];
    
#if TARGET_OS_TV
    [_tipLabel setText:@"Tip: Tap the Play/Pause button on the Apple TV Remote to disconnect from your PC"];
#else
    [_tipLabel setText:@"Tip: Swipe from the left edge to disconnect from your PC"];
#endif
    
    [_tipLabel sizeToFit];
    _tipLabel.textColor = [UIColor whiteColor];
    _tipLabel.textAlignment = NSTextAlignmentCenter;
    _tipLabel.center = CGPointMake(self.view.frame.size.width / 2, self.view.frame.size.height * 0.9);
    
#if !TARGET_OS_TV
    [self startNetworkMonitoring];
    [self scheduleInitialStreamStart];
#else
    _streamMan = [[StreamManager alloc] initWithConfig:self.streamConfig
                                            renderView:_streamView
                                   connectionCallbacks:self];
    NSOperationQueue* opQueue = [[NSOperationQueue alloc] init];
    [opQueue addOperation:_streamMan];
#endif
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(applicationWillResignActive:)
                                                 name:UIApplicationWillResignActiveNotification
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(applicationDidBecomeActive:)
                                                 name: UIApplicationDidBecomeActiveNotification
                                               object: nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(applicationDidEnterBackground:)
                                                 name: UIApplicationDidEnterBackgroundNotification
                                               object: nil];

#if 0
    // FIXME: This doesn't work reliably on iPad for some reason. Showing and hiding the keyboard
    // several times in a row will not correctly restore the state of the UIScrollView.
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(keyboardWillShow:)
                                                 name: UIKeyboardWillShowNotification
                                               object: nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(keyboardWillHide:)
                                                 name: UIKeyboardWillHideNotification
                                               object: nil];
#endif
    
    // All work modes use the same 4x local picture zoom on iPhone and iPad.
    BOOL usePictureZoom = _settings.absoluteTouchMode;
#if !TARGET_OS_TV
    usePictureZoom = YES;
#endif
    if (usePictureZoom) {
        _scrollView = [[UIScrollView alloc] initWithFrame:self.view.frame];
#if !TARGET_OS_TV
        // A top-edge tap should click the host without moving the zoomed viewport.
        _scrollView.scrollsToTop = NO;
        [_scrollView.panGestureRecognizer setMinimumNumberOfTouches:2];
#endif
        [_scrollView setShowsHorizontalScrollIndicator:NO];
        [_scrollView setShowsVerticalScrollIndicator:NO];
        [_scrollView setDelegate:self];
        [_scrollView setMaximumZoomScale:4.0f];
        [_scrollView.panGestureRecognizer setEnabled:NO];
        
        // Add StreamView inside a UIScrollView for absolute mode
        [_scrollView addSubview:_streamView];
        [self.view addSubview:_scrollView];
    }
    else {
        // Add StreamView directly in relative mode
        [self.view addSubview:_streamView];
    }
    
    [self.view addSubview:_stageLabel];
    [self.view addSubview:_spinner];
    [self.view addSubview:_tipLabel];
#if !TARGET_OS_TV
    [self setupSessionChrome];
#endif
}

#if !TARGET_OS_TV
- (NSString *)monitorDefaultsKey {
    return [NSString stringWithFormat:@"ProductivityMonitor.%@", self.streamConfig.serverId ?: self.streamConfig.host];
}

- (void)applySelectedQuality {
    self.streamConfig.width = _baseWidth;
    self.streamConfig.height = _baseHeight;
    self.streamConfig.frameRate = _baseFrameRate;
    self.streamConfig.bitRate = _baseBitRate;
    self.streamConfig.optimizeGameSettings = _baseOptimizeGameSettings;
    self.streamConfig.qualityPreset = ProductivitySelectQuality(_requestedQuality,
                                                                 self.streamConfig.userSelectedQuality,
                                                                 self.streamConfig.mobileQualityHint);
    ProductivityQualityConfig quality = {
        self.streamConfig.width, self.streamConfig.height, self.streamConfig.frameRate,
        self.streamConfig.bitRate, self.streamConfig.optimizeGameSettings,
    };
    CGSize native = [Utils getDisplayResolutionForWindow:self.view.window safeArea:NO];
    ProductivityApplyQuality(self.streamConfig.qualityPreset, (int)native.width, (int)native.height, &quality);
    self.streamConfig.width = quality.width;
    self.streamConfig.height = quality.height;
    self.streamConfig.frameRate = quality.frameRate;
    self.streamConfig.bitRate = quality.bitRateKbps;
    self.streamConfig.optimizeGameSettings = quality.optimizeGameSettings;
}

- (void)scheduleInitialStreamStart {
    if (_initialStreamStarted || _initialStartTimer != nil) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    _initialStartTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:NO block:^(NSTimer *timer) {
        [weakSelf startStreamManager];
    }];
}

- (void)startStreamManager {
    if (_manualDisconnect) {
        return;
    }
    _initialStreamStarted = YES;
    [_initialStartTimer invalidate];
    _initialStartTimer = nil;
    if (_everStartedSession) {
        // Recovery must resume an existing app, never launch it again.
        self.streamConfig.resumeOnly = YES;
    }
    [_reconnectTimer invalidate];
    _reconnectTimer = nil;
    [_streamView releaseAllInput];
    [_streamMan stopStream];
    _connectionHasStarted = NO;
    _displays = nil;
    _streamMan = [[StreamManager alloc] initWithConfig:self.streamConfig
                                            renderView:_streamView
                                   connectionCallbacks:self];
    [_streamQueue addOperation:_streamMan];
}

- (void)showQualityHint {
    if (self.streamConfig.mobileQualityHint) {
        _tipLabel.text = self.streamConfig.userSelectedQuality ?
            @"Mobile data is active. Your quality choice is in use." :
            @"Mobile data is active. 1080p, 60 fps, and 8 Mbps are in use.";
        _tipLabel.hidden = NO;
        [_tipLabel sizeToFit];
    }
    else if (_connectionHasStarted) {
        _tipLabel.hidden = YES;
    }
}

- (void)showReconnectOverlay:(NSString *)message {
    _streamView.alpha = 0.55;
    if (_reconnectOverlay == nil) {
        _reconnectOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
        _reconnectOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _reconnectOverlay.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.45];
        _reconnectLabel = [[UILabel alloc] init];
        _reconnectLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _reconnectLabel.textColor = [UIColor whiteColor];
        _reconnectLabel.numberOfLines = 0;
        _reconnectLabel.textAlignment = NSTextAlignmentCenter;
        _reconnectLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
        [_reconnectOverlay addSubview:_reconnectLabel];
        UIButton *cancel = [UIButton buttonWithType:UIButtonTypeSystem];
        cancel.translatesAutoresizingMaskIntoConstraints = NO;
        [cancel setTitle:@"Cancel" forState:UIControlStateNormal];
        [cancel addTarget:self action:@selector(cancelReconnect) forControlEvents:UIControlEventTouchUpInside];
        [_reconnectOverlay addSubview:cancel];
        [NSLayoutConstraint activateConstraints:@[
            [_reconnectLabel.centerXAnchor constraintEqualToAnchor:_reconnectOverlay.centerXAnchor],
            [_reconnectLabel.centerYAnchor constraintEqualToAnchor:_reconnectOverlay.centerYAnchor],
            [_reconnectLabel.widthAnchor constraintLessThanOrEqualToAnchor:_reconnectOverlay.widthAnchor multiplier:0.8],
            [cancel.centerXAnchor constraintEqualToAnchor:_reconnectLabel.centerXAnchor],
            [cancel.topAnchor constraintEqualToAnchor:_reconnectLabel.bottomAnchor constant:20],
        ]];
        [self.view addSubview:_reconnectOverlay];
    }
    else {
        [self.view bringSubviewToFront:_reconnectOverlay];
    }
    _reconnectLabel.text = message;
    _reconnectOverlay.hidden = NO;
}

- (void)hideReconnectOverlay {
    _reconnectOverlay.hidden = YES;
    _streamView.alpha = 1.0;
}

- (void)cancelReconnect {
    [self returnToMainFrame];
}

- (BOOL)scheduleReconnectAttempt {
    if (_manualDisconnect || _monitorSwitchInProgress ||
        !ProductivityShouldReconnectAfterFailure(_everStartedSession)) {
        return NO;
    }
    uint64_t now = (uint64_t)(CACurrentMediaTime() * 1000.0);
    if (!_reconnectPolicy.active) {
        _hostAddressAttempt = 0;
    }
    NSInteger count = (NSInteger)self.streamConfig.hostCandidates.count;
    if (count > 0) {
        self.streamConfig.hostCandidateIndex = (_lastHostIndex + (NSInteger)_hostAddressAttempt) % count;
        _hostAddressAttempt++;
    }
    ProductivityReconnectStart(&_reconnectPolicy, now);
    unsigned int delay = 0;
    if (!ProductivityReconnectNextDelay(&_reconnectPolicy, now, &delay)) {
        return NO;
    }
    self.streamConfig.resumeOnly = YES;
    self.streamConfig.allowDisplayFallback = YES;
    [self showReconnectOverlay:[NSString stringWithFormat:@"Reconnecting... next attempt in %u s. Cancel stops retrying.", delay]];
    __weak typeof(self) weakSelf = self;
    _reconnectTimer = [NSTimer scheduledTimerWithTimeInterval:delay repeats:NO block:^(NSTimer *timer) {
        [weakSelf startStreamManager];
    }];
    return YES;
}

- (void)beginNetworkReconnect {
    [_streamView releaseAllInput];
    [_streamMan stopStream];
    [self scheduleReconnectAttempt];
}

- (void)setupSessionChrome {
    UIButtonConfiguration *configuration = [UIButtonConfiguration grayButtonConfiguration];
    configuration.image = [UIImage systemImageNamed:@"ellipsis"];
    // Visible on a dark and on a light desktop.
    configuration.baseForegroundColor = [UIColor whiteColor];
    configuration.background.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.65];
    configuration.background.strokeColor = [UIColor colorWithWhite:1.0 alpha:0.5];
    _sessionHandle = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    _sessionHandle.accessibilityIdentifier = @"productivity.session.handle";
    _sessionHandle.accessibilityLabel = @"Session menu";
    _sessionHandle.bounds = CGRectMake(0, 0, 82, 36);
    // layoutSessionHandle puts it at the right edge the first time.
    _sessionHandle.center = CGPointZero;
    [_sessionHandle addTarget:self action:@selector(showSessionMenu) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *move = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(moveSessionHandle:)];
    [_sessionHandle addGestureRecognizer:move];
    [self.view addSubview:_sessionHandle];
    [self layoutSessionHandle];

    UITapGestureRecognizer *restore = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(restoreSessionHandle)];
    restore.numberOfTouchesRequired = 4;
    restore.allowedTouchTypes = @[@(UITouchTypeDirect)];
    [self.view addGestureRecognizer:restore];

}

- (void)startNetworkMonitoring {
    if (_networkMonitor != nil) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    _networkMonitor = [[ProductivityNetworkMonitor alloc] initWithChangeHandler:^(BOOL available, BOOL metered, uint32_t interfaces) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf networkPathAvailable:available metered:metered interfaces:interfaces];
        });
    }];
    [_networkMonitor start];
}

- (void)layoutSessionHandle {
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGRect bounds = self.view.bounds;
    CGPoint center = _sessionHandle.center;
    if (center.x <= 0 || center.y <= 0) {
        center.x = bounds.size.width - safe.right - 42;
        center.y = CGRectGetMidY(bounds);
    }
    center.x = MIN(MAX(center.x, safe.left + 41), bounds.size.width - safe.right - 41);
    center.y = MIN(MAX(center.y, safe.top + 18), bounds.size.height - safe.bottom - 18);
    _sessionHandle.center = center;
}

- (void)moveSessionHandle:(UIPanGestureRecognizer *)gesture {
    CGPoint translation = [gesture translationInView:self.view];
    _sessionHandle.center = CGPointMake(_sessionHandle.center.x + translation.x,
                                        _sessionHandle.center.y + translation.y);
    [gesture setTranslation:CGPointZero inView:self.view];
    if (gesture.state == UIGestureRecognizerStateEnded) {
        CGFloat left = _sessionHandle.center.x;
        CGFloat right = self.view.bounds.size.width - _sessionHandle.center.x;
        _sessionHandle.center = CGPointMake(left < right ? 41 : self.view.bounds.size.width - 41,
                                            _sessionHandle.center.y);
    }
    [self layoutSessionHandle];
}

- (void)restoreSessionHandle {
    _sessionHandle.hidden = NO;
}

- (void)networkPathAvailable:(BOOL)available metered:(BOOL)metered interfaces:(uint32_t)interfaces {
    BOOL interfaceChanged = _hasNetworkPath && _networkInterfaces != interfaces && available;
    BOOL pathCameBack = _hasNetworkPath && !_networkWasAvailable && available;
    _networkWasAvailable = available;
    _networkInterfaces = available ? interfaces : 0;
    _hasNetworkPath = YES;
    self.streamConfig.mobileQualityHint = metered;
    if (!self.streamConfig.userSelectedQuality) {
        [self applySelectedQuality];
    }
    [self showQualityHint];
    if (!_initialStreamStarted) {
        // The first path update and the bounded timer share this start gate.
        [self startStreamManager];
        return;
    }
    BOOL usesVpn = [Utils isActiveNetworkVPN];
    if (ProductivityShouldReconnectForNetworkChange(_everStartedSession, usesVpn, interfaceChanged, pathCameBack) &&
        !_manualDisconnect) {
        [_reconnectTimer invalidate];
        _reconnectTimer = nil;
        ProductivityReconnectStop(&_reconnectPolicy);
        [self beginNetworkReconnect];
    }
}

- (void)showSessionMenu {
    ProductivityMenuViewController *menu = [[ProductivityMenuViewController alloc] initWithDelegate:self];
    menu.displays = _displays;
    menu.directTouch = _streamView.directTouchMode;
    menu.mobileQualityHint = self.streamConfig.mobileQualityHint;
    menu.quality = self.streamConfig.qualityPreset;
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:menu];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)dismissSessionMenuThen:(dispatch_block_t)action {
    [self dismissViewControllerAnimated:YES completion:action];
}

- (void)menuChoseDisplay:(NSString *)displayName {
    if ([self.streamConfig.activeDisplayName isEqualToString:displayName]) {
        [self dismissSessionMenuThen:nil];
        return;
    }
    _previousDisplayName = self.streamConfig.activeDisplayName ?: self.streamConfig.displayName ?: @"";
    NSString* selectedDisplay = [displayName copy];
    _monitorFailureMessage = nil;
    _monitorFallbackInProgress = NO;
    _monitorSwitchInProgress = YES;
    self.streamConfig.displayName = selectedDisplay;
    self.streamConfig.resumeOnly = YES;
    self.streamConfig.allowDisplayFallback = NO;
    [self showReconnectOverlay:@"Changing monitor..."];
    [self dismissSessionMenuThen:^{ [self startStreamManager]; }];
}

- (void)menuChoseQuality:(ProductivityQuality)quality {
    _requestedQuality = quality;
    self.streamConfig.userSelectedQuality = YES;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:YES forKey:@"ProductivityQualityChosen"];
    [defaults setInteger:quality forKey:@"ProductivityQualityPreset"];
    [self applySelectedQuality];
    [self showReconnectOverlay:@"Changing quality..."];
    self.streamConfig.resumeOnly = _everStartedSession;
    [self dismissSessionMenuThen:^{ [self startStreamManager]; }];
}

- (void)menuRequestedKeyboard {
    [self dismissSessionMenuThen:^{ [self->_streamView toggleKeyboard]; }];
}


- (void)menuRequestedMouseMode {
    [self dismissSessionMenuThen:^{
        [self->_streamView setDirectTouchMode:!self->_streamView.directTouchMode];
    }];
}

- (void)menuRequestedDetails {
    [self dismissSessionMenuThen:^{ [self updateStatsOverlay]; }];
}

- (void)menuRequestedDisconnect {
    [self dismissSessionMenuThen:^{ [self returnToMainFrame]; }];
}

- (void)menuRequestedHideHandle {
    _sessionHandle.hidden = YES;
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)menuRequestedPaste {
    [self dismissSessionMenuThen:^{
        if (self->_connectionHasStarted) {
            [self->_streamMan pasteFromUserAction];
        }
    }];
}

- (BOOL)handleMonitorFailure:(NSString *)message {
    if (!_monitorSwitchInProgress) {
        return NO;
    }
    [_streamMan stopStream];
    if (!_monitorFallbackInProgress) {
        _monitorFallbackInProgress = YES;
        _monitorFailureMessage = [NSString stringWithFormat:@"%@ Returning to the previous monitor.", message];
        self.streamConfig.displayName = _previousDisplayName ?: @"";
        self.streamConfig.allowDisplayFallback = YES;
        self.streamConfig.resumeOnly = YES;
        [self showReconnectOverlay:_monitorFailureMessage];
        [self startStreamManager];
    }
    else {
        _monitorSwitchInProgress = NO;
        [self hideReconnectOverlay];
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Monitor failed"
                                                                       message:_monitorFailureMessage
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self returnToMainFrame];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    }
    return YES;
}

- (void)displayListUpdated:(NSArray *)displays {
    _displays = displays;
}

- (void)displayAssignmentUpdated {
    if (self.streamConfig.hasDisplayAssignment && self.streamConfig.activeDisplayName.length > 0) {
        [[NSUserDefaults standardUserDefaults] setObject:self.streamConfig.activeDisplayName forKey:[self monitorDefaultsKey]];
    }
}

- (void)displayFellBackToDefault {
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:[self monitorDefaultsKey]];
    _tipLabel.text = @"The saved monitor is gone. Using the default monitor.";
    _tipLabel.hidden = NO;
}

- (void)sessionEndedOnHost {
    _manualDisconnect = YES;
    ProductivityReconnectStop(&_reconnectPolicy);
    [_reconnectTimer invalidate];
    [UIApplication sharedApplication].idleTimerDisabled = NO;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Session ended"
                                                                   message:@"The session on the PC has ended"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self returnToMainFrame];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)pairingLost {
    _manualDisconnect = YES;
    ProductivityReconnectStop(&_reconnectPolicy);
    [_reconnectTimer invalidate];
}

- (BOOL)canRetryTermination:(int)errorCode {
    switch (errorCode) {
        case ML_ERROR_GRACEFUL_TERMINATION:
        case ML_ERROR_NO_VIDEO_TRAFFIC:
        case ML_ERROR_NO_VIDEO_FRAME:
        case ML_ERROR_UNEXPECTED_EARLY_TERMINATION:
        case ML_ERROR_PROTECTED_CONTENT:
        case ML_ERROR_FRAME_CONVERSION:
            return NO;
        default:
            return YES;
    }
}

- (NSArray<UIKeyCommand *> *)keyCommands {
    return @[
        [UIKeyCommand keyCommandWithInput:@"m" modifierFlags:UIKeyModifierCommand action:@selector(showSessionMenu)],
        [UIKeyCommand keyCommandWithInput:@"k" modifierFlags:UIKeyModifierCommand action:@selector(hardwareKeyboard)],
        [UIKeyCommand keyCommandWithInput:@"q" modifierFlags:UIKeyModifierCommand action:@selector(showSessionMenu)],
        [UIKeyCommand keyCommandWithInput:@"i" modifierFlags:UIKeyModifierCommand action:@selector(updateStatsOverlay)],
        [UIKeyCommand keyCommandWithInput:@"w" modifierFlags:UIKeyModifierCommand | UIKeyModifierShift action:@selector(returnToMainFrame)],
    ];
}

- (void)hardwareKeyboard {
    [_streamView toggleKeyboard];
}
#endif

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    // Our view can change size mid-stream (rotation, iPad multitasking, or
    // folding and unfolding a foldable like iPhone Duo), so keep the stream
    // filling it. The StreamView will adapt the video and on-screen controls.
    CGRect bounds = self.view.bounds;
    if (_scrollView != nil) {
        if (!CGRectEqualToRect(_scrollView.frame, bounds)) {
            [_scrollView setZoomScale:1.0f animated:NO];
            _scrollView.frame = bounds;
            _streamView.frame = bounds;
            _scrollView.contentSize = bounds.size;
        }
    }
    else if (!CGRectEqualToRect(_streamView.frame, bounds)) {
        _streamView.frame = bounds;
    }

    _stageLabel.center = CGPointMake(bounds.size.width / 2, bounds.size.height / 2);
    _spinner.center = CGPointMake(bounds.size.width / 2, bounds.size.height / 2 - _stageLabel.frame.size.height - _spinner.frame.size.height);
    _tipLabel.center = CGPointMake(bounds.size.width / 2, bounds.size.height * 0.9);
    if (_overlayView != nil) {
        _overlayView.center = CGPointMake(bounds.size.width / 2, _overlayView.frame.size.height / 2);
    }
#if !TARGET_OS_TV
    [self layoutSessionHandle];
#endif
}

#if !TARGET_OS_TV
- (void)scrollViewWillBeginZooming:(UIScrollView *)scrollView withView:(UIView *)view {
    _zoomAnchorInVideo = [scrollView.pinchGestureRecognizer locationInView:_streamView];
}

- (void)scrollViewDidZoom:(UIScrollView *)scrollView {
    scrollView.panGestureRecognizer.enabled = scrollView.zoomScale > 1.001;
    if (scrollView.pinchGestureRecognizer.state == UIGestureRecognizerStateChanged) {
        CGPoint anchor = [scrollView.pinchGestureRecognizer locationInView:scrollView];
        scrollView.contentOffset = CGPointMake(_zoomAnchorInVideo.x * scrollView.zoomScale - anchor.x,
                                               _zoomAnchorInVideo.y * scrollView.zoomScale - anchor.y);
    }
}
#endif

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return _streamView;
}

- (void)willMoveToParentViewController:(UIViewController *)parent {
    // Only cleanup when we're being destroyed
    if (parent == nil) {
#if !TARGET_OS_TV
        _manualDisconnect = YES;
        [_initialStartTimer invalidate];
        [_reconnectTimer invalidate];
        [_networkMonitor stop];
        [_streamView releaseAllInput];
#endif
        [self updatePreferredDisplayMode:NO];
        [_statsUpdateTimer invalidate];
        _statsUpdateTimer = nil;
        [_streamMan stopStream];
        [_controllerSupport cleanup];
        [UIApplication sharedApplication].idleTimerDisabled = NO;
        if (_inactivityTimer != nil) {
            [_inactivityTimer invalidate];
            _inactivityTimer = nil;
        }
        [[NSNotificationCenter defaultCenter] removeObserver:self];
    }
}

#if 0
- (void)keyboardWillShow:(NSNotification *)notification {
    _keyboardSize = [[[notification userInfo] objectForKey:UIKeyboardFrameBeginUserInfoKey] CGRectValue].size;

    [UIView animateWithDuration:0.3 animations:^{
        CGRect frame = self->_scrollView.frame;
        frame.size.height -= self->_keyboardSize.height;
        self->_scrollView.frame = frame;
    }];
}

-(void)keyboardWillHide:(NSNotification *)notification {
    // NOTE: UIKeyboardFrameEndUserInfoKey returns a different keyboard size
    // than UIKeyboardFrameBeginUserInfoKey, so it's unsuitable for use here
    // to undo the changes made by keyboardWillShow.
    
    [UIView animateWithDuration:0.3 animations:^{
        CGRect frame = self->_scrollView.frame;
        frame.size.height += self->_keyboardSize.height;
        self->_scrollView.frame = frame;
    }];
}
#endif

- (void)updateStatsOverlay {
    NSString* overlayText = [_streamMan getStatsOverlayText];
    [self updateOverlayText:overlayText];
}

- (void)updateOverlayText:(NSString*)text {
    if (_overlayView == nil) {
        _overlayView = [[UITextView alloc] init];
#if !TARGET_OS_TV
        [_overlayView setEditable:NO];
#endif
        [_overlayView setUserInteractionEnabled:NO];
        [_overlayView setSelectable:NO];
        [_overlayView setScrollEnabled:NO];
        
        // HACK: If not using stats overlay, center the text
        if (_statsUpdateTimer == nil) {
            [_overlayView setTextAlignment:NSTextAlignmentCenter];
        }
        
        [_overlayView setTextColor:[UIColor lightGrayColor]];
        [_overlayView setBackgroundColor:[UIColor blackColor]];
#if TARGET_OS_TV
        [_overlayView setFont:[UIFont systemFontOfSize:24]];
#else
        [_overlayView setFont:[UIFont systemFontOfSize:12]];
#endif
        [_overlayView setAlpha:0.5];
        [self.view addSubview:_overlayView];
    }
    
    if (text != nil) {
        // We set our bounds to the maximum width in order to work around a bug where
        // sizeToFit interacts badly with the UITextView's line breaks, causing the
        // width to get smaller and smaller each time as more line breaks are inserted.
        [_overlayView setBounds:CGRectMake(self.view.frame.origin.x,
                                           _overlayView.frame.origin.y,
                                           self.view.frame.size.width,
                                           _overlayView.frame.size.height)];
        [_overlayView setText:text];
        [_overlayView sizeToFit];
        [_overlayView setCenter:CGPointMake(self.view.frame.size.width / 2, _overlayView.frame.size.height / 2)];
        [_overlayView setHidden:NO];
    }
    else {
        [_overlayView setHidden:YES];
    }
}

- (void) returnToMainFrame {
#if !TARGET_OS_TV
    _manualDisconnect = YES;
    ProductivityReconnectStop(&_reconnectPolicy);
    [_reconnectTimer invalidate];
    _reconnectTimer = nil;
    [_streamView releaseAllInput];
#endif
    [self.navigationController popToRootViewControllerAnimated:YES];
}

// This will fire if the user opens control center or gets a low battery message
- (void)applicationWillResignActive:(NSNotification *)notification {
#if !TARGET_OS_TV
    [_streamView releaseAllInput];
#endif
    if (_inactivityTimer != nil) {
        [_inactivityTimer invalidate];
    }
    
#if !TARGET_OS_TV
    // Terminate the stream if the app is inactive for 60 seconds
    Log(LOG_I, @"Starting inactivity termination timer");
    _inactivityTimer = [NSTimer scheduledTimerWithTimeInterval:60
                                                      target:self
                                                    selector:@selector(inactiveTimerExpired:)
                                                    userInfo:nil
                                                     repeats:NO];
#endif
}

- (void)inactiveTimerExpired:(NSTimer*)timer {
    Log(LOG_I, @"Terminating stream after inactivity");

    [self returnToMainFrame];
    
    _inactivityTimer = nil;
}

- (void)applicationDidBecomeActive:(NSNotification *)notification {
#if !TARGET_OS_TV
    if (_resumeAfterBackground && !_manualDisconnect && _everStartedSession) {
        _resumeAfterBackground = NO;
        ProductivityReconnectStop(&_reconnectPolicy);
        [self beginNetworkReconnect];
    }
#endif
    // Stop the background timer, since we're foregrounded again
    if (_inactivityTimer != nil) {
        Log(LOG_I, @"Stopping inactivity timer after becoming active again");
        [_inactivityTimer invalidate];
        _inactivityTimer = nil;
    }
}

// This fires when the home button is pressed
- (void)applicationDidEnterBackground:(UIApplication *)application {
#if !TARGET_OS_TV
    Log(LOG_I, @"Pausing stream for backgrounding");
    [_streamView releaseAllInput];
    [_streamMan resetRendererAfterBackground];
    _resumeAfterBackground = !_manualDisconnect && _everStartedSession;
    [_streamMan stopStream];
#endif

    if (_inactivityTimer != nil) {
        [_inactivityTimer invalidate];
        _inactivityTimer = nil;
    }
    
#if TARGET_OS_TV
    [self returnToMainFrame];
#endif
}

#if !TARGET_OS_TV
- (void)edgeSwiped:(UIScreenEdgePanGestureRecognizer*)gesture {
    // Wait for a deliberate swipe, so a tap or short drag near the edge of
    // the screen (like on a dock at the side of the host's desktop) doesn't
    // end the stream
    if (gesture.state != UIGestureRecognizerStateEnded ||
        [gesture translationInView:self.view].x < MIN_EXIT_SWIPE_DISTANCE) {
        return;
    }
    
    Log(LOG_I, @"User swiped to end stream");
    
    [self returnToMainFrame];
}
#endif

- (void)connectionStarted {
    Log(LOG_I, @"Connection started");
#if !TARGET_OS_TV
    _everStartedSession = YES;
    _connectionHasStarted = YES;
    _lastHostIndex = self.streamConfig.hostCandidateIndex;
    ProductivityReconnectStop(&_reconnectPolicy);
    [self hideReconnectOverlay];
    if (_monitorSwitchInProgress) {
        _monitorSwitchInProgress = NO;
        if (_monitorFailureMessage != nil) {
            NSString *message = _monitorFailureMessage;
            _monitorFailureMessage = nil;
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Monitor restored" message:message preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        }
    }
#endif

    // Leave the spinner spinning until it's obscured by
    // the first frame of video.
    _stageLabel.hidden = YES;
    _tipLabel.hidden = YES;
#if !TARGET_OS_TV
    [self showQualityHint];
#endif
    
    [_streamView showOnScreenControls];
    
    [_controllerSupport connectionEstablished];
    
    if (_settings.statsOverlay) {
        [_statsUpdateTimer invalidate];
        __weak typeof(self) weakSelf = self;
        _statsUpdateTimer = [NSTimer scheduledTimerWithTimeInterval:1.0f
                                                            repeats:YES
                                                              block:^(NSTimer *timer) {
            StreamFrameViewController* strongSelf = weakSelf;
            if (strongSelf == nil) {
                [timer invalidate];
                return;
            }
            [strongSelf updateStatsOverlay];
        }];
    }
}

- (void)connectionTerminated:(int)errorCode portTestResults:(unsigned int)portTestResults {
    Log(LOG_I, @"Connection terminated: %d", errorCode);
#if !TARGET_OS_TV
    _connectionHasStarted = NO;
    if (errorCode != ML_ERROR_GRACEFUL_TERMINATION && [self handleMonitorFailure:@"The selected monitor did not start."]) {
        return;
    }
    if (!_manualDisconnect && [self canRetryTermination:errorCode] && [self scheduleReconnectAttempt]) {
        return;
    }
#endif

    // Allow the display to go to sleep now
    [UIApplication sharedApplication].idleTimerDisabled = NO;
    
    NSString* title;
    NSString* message;
    unsigned int portFlags = LiGetPortFlagsFromTerminationErrorCode(errorCode);
    
    if (portTestResults != ML_TEST_RESULT_INCONCLUSIVE && portTestResults != 0) {
        title = @"Connection Error";
        message = @"Your device's network connection is blocking Moonlight. Streaming may not work while connected to this network.";
    }
    else {
        switch (errorCode) {
            case ML_ERROR_GRACEFUL_TERMINATION:
                [self returnToMainFrame];
                return;
                
            case ML_ERROR_NO_VIDEO_TRAFFIC:
                title = @"Connection Error";
                message = @"No video received from host.";
                if (portFlags != 0) {
                    char failingPorts[256];
                    LiStringifyPortFlags(portFlags, "\n", failingPorts, sizeof(failingPorts));
                    message = [message stringByAppendingString:[NSString stringWithFormat:@"\n\nCheck your firewall and port forwarding rules for port(s):\n%s", failingPorts]];
                }
                break;
                
            case ML_ERROR_NO_VIDEO_FRAME:
                title = @"Connection Error";
                message = @"Your network connection isn't performing well. Reduce your video bitrate setting or try a faster connection.";
                break;
                
            case ML_ERROR_UNEXPECTED_EARLY_TERMINATION:
            case ML_ERROR_PROTECTED_CONTENT:
                title = @"Connection Error";
                message = @"Something went wrong on your host PC when starting the stream.\n\nMake sure you don't have any DRM-protected content open on your host PC. You can also try restarting your host PC.\n\nIf the issue persists, try reinstalling your GPU drivers and GeForce Experience.";
                break;
                
            case ML_ERROR_FRAME_CONVERSION:
                title = @"Connection Error";
                message = @"The host PC reported a fatal video encoding error.\n\nTry disabling HDR mode, changing the streaming resolution, or changing your host PC's display resolution.";
                break;
                
            default:
            {
                NSString* errorString;
                if (abs(errorCode) > 1000) {
                    // We'll assume large errors are hex values
                    errorString = [NSString stringWithFormat:@"%08X", (uint32_t)errorCode];
                }
                else {
                    // Smaller values will just be printed as decimal (probably errno.h values)
                    errorString = [NSString stringWithFormat:@"%d", errorCode];
                }
                
                title = @"Connection Terminated";
                message = [NSString stringWithFormat: @"The connection was terminated\n\nError code: %@", errorString];
                break;
            }
        }
    }
    
    UIAlertController* conTermAlert = [UIAlertController alertControllerWithTitle:title
                                                                          message:message
                                                                   preferredStyle:UIAlertControllerStyleAlert];
    [Utils addHelpOptionToDialog:conTermAlert];
    [conTermAlert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
        [self returnToMainFrame];
    }]];
    [self presentViewController:conTermAlert animated:YES completion:nil];
}

- (void) stageStarting:(const char*)stageName {
    Log(LOG_I, @"Starting %s", stageName);
    NSString* lowerCase = [NSString stringWithFormat:@"%s in progress...", stageName];
    NSString* titleCase = [[[lowerCase substringToIndex:1] uppercaseString] stringByAppendingString:[lowerCase substringFromIndex:1]];
    [_stageLabel setText:titleCase];
    [_stageLabel sizeToFit];
    _stageLabel.center = CGPointMake(self.view.frame.size.width / 2, _stageLabel.center.y);
}

- (void) stageComplete:(const char*)stageName {
}

- (void) stageFailed:(const char*)stageName withError:(int)errorCode portTestFlags:(int)portTestFlags portTestResults:(unsigned int)portTestResults {
    Log(LOG_I, @"Stage %s failed: %d", stageName, errorCode);
#if !TARGET_OS_TV
    if ([self handleMonitorFailure:@"The selected monitor did not start."]) {
        return;
    }
    if (!_manualDisconnect && [self canRetryTermination:errorCode] && [self scheduleReconnectAttempt]) {
        return;
    }
#endif

    // Allow the display to go to sleep now
    [UIApplication sharedApplication].idleTimerDisabled = NO;
    
    NSString* message = [NSString stringWithFormat:@"%s failed with error %d", stageName, errorCode];
    if (portTestFlags != 0) {
        char failingPorts[256];
        LiStringifyPortFlags(portTestFlags, "\n", failingPorts, sizeof(failingPorts));
        message = [message stringByAppendingString:[NSString stringWithFormat:@"\n\nCheck your firewall and port forwarding rules for port(s):\n%s", failingPorts]];
    }
    if (portTestResults != ML_TEST_RESULT_INCONCLUSIVE && portTestResults != 0) {
        message = [message stringByAppendingString:@"\n\nYour device's network connection is blocking Moonlight. Streaming may not work while connected to this network."];
    }
    
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:@"Connection Failed"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [Utils addHelpOptionToDialog:alert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
        [self returnToMainFrame];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void) launchFailed:(NSString*)message {
    Log(LOG_I, @"Launch failed: %@", message);
#if !TARGET_OS_TV
    if ([self handleMonitorFailure:message]) {
        return;
    }
    if (!_manualDisconnect && [self scheduleReconnectAttempt]) {
        return;
    }
#endif

    // Allow the display to go to sleep now
    [UIApplication sharedApplication].idleTimerDisabled = NO;
    
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:@"Connection Error"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [Utils addHelpOptionToDialog:alert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
        [self returnToMainFrame];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)rumble:(unsigned short)controllerNumber lowFreqMotor:(unsigned short)lowFreqMotor highFreqMotor:(unsigned short)highFreqMotor {
    Log(LOG_I, @"Rumble on gamepad %d: %04x %04x", controllerNumber, lowFreqMotor, highFreqMotor);
    
    [_controllerSupport rumble:controllerNumber lowFreqMotor:lowFreqMotor highFreqMotor:highFreqMotor];
}

- (void) rumbleTriggers:(uint16_t)controllerNumber leftTrigger:(uint16_t)leftTrigger rightTrigger:(uint16_t)rightTrigger {
    Log(LOG_I, @"Trigger rumble on gamepad %d: %04x %04x", controllerNumber, leftTrigger, rightTrigger);
    
    [_controllerSupport rumbleTriggers:controllerNumber leftTrigger:leftTrigger rightTrigger:rightTrigger];
}

- (void) setMotionEventState:(uint16_t)controllerNumber motionType:(uint8_t)motionType reportRateHz:(uint16_t)reportRateHz {
    Log(LOG_I, @"Set motion state on gamepad %d: %02x %u Hz", controllerNumber, motionType, reportRateHz);
    
    [_controllerSupport setMotionEventState:controllerNumber motionType:motionType reportRateHz:reportRateHz];
}

- (void) setControllerLed:(uint16_t)controllerNumber r:(uint8_t)r g:(uint8_t)g b:(uint8_t)b {
    Log(LOG_I, @"Set controller LED on gamepad %d: l%02x%02x%02x", controllerNumber, r, g, b);
    
    [_controllerSupport setControllerLed:controllerNumber r:r g:g b:b];
}

- (void)connectionStatusUpdate:(int)status {
    Log(LOG_W, @"Connection status update: %d", status);

    // The stats overlay takes precedence over these warnings
    if (_statsUpdateTimer != nil) {
        return;
    }
    
    switch (status) {
        case CONN_STATUS_OKAY:
            [self updateOverlayText:nil];
            break;
            
        case CONN_STATUS_POOR:
            if (_streamConfig.bitRate > 5000) {
                [self updateOverlayText:@"Slow connection to PC\nReduce your bitrate"];
            }
            else {
                [self updateOverlayText:@"Poor connection to PC"];
            }
            break;
    }
}

- (void) updatePreferredDisplayMode:(BOOL)streamActive {
#if TARGET_OS_TV
    UIWindow* window = self.view.window;
    if (window == nil) {
        window = [[[UIApplication sharedApplication] delegate] window];
    }
    if (window == nil) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                window = ((UIWindowScene*)scene).windows.firstObject;
                if (window != nil) {
                    break;
                }
            }
        }
    }
    AVDisplayManager* displayManager = [window avDisplayManager];
    
    // This logic comes from Kodi and MrMC
    if (streamActive) {
        int dynamicRange;
        
        if (LiGetCurrentHostDisplayHdrMode()) {
            dynamicRange = 2; // HDR10
        }
        else {
            dynamicRange = 0; // SDR
        }
        
        AVDisplayCriteria* displayCriteria = [[AVDisplayCriteria alloc] initWithRefreshRate:[_settings.framerate floatValue]
                                                                          videoDynamicRange:dynamicRange];
        displayManager.preferredDisplayCriteria = displayCriteria;
    }
    else {
        // Switch back to the default display mode
        displayManager.preferredDisplayCriteria = nil;
    }
#endif
}

- (void) setHdrMode:(bool)enabled {
    Log(LOG_I, @"HDR is now: %s", enabled ? "active" : "inactive");
    [self updatePreferredDisplayMode:YES];
}

- (void) videoContentShown {
    [_spinner stopAnimating];
    [self.view setBackgroundColor:[UIColor blackColor]];
}

- (void)didReceiveMemoryWarning
{
    [super didReceiveMemoryWarning];
    // Dispose of any resources that can be recreated.
}

- (void)gamepadPresenceChanged {
#if !TARGET_OS_TV
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
#endif
}

- (void)mousePresenceChanged {
#if !TARGET_OS_TV
    [self setNeedsUpdateOfPrefersPointerLocked];
#endif
}

- (void) streamExitRequested {
    Log(LOG_I, @"Gamepad combo requested stream exit");
    
    [self returnToMainFrame];
}

- (void)userInteractionBegan {
    // Disable hiding home bar when user is interacting.
    // iOS will force it to be shown anyway, but it will
    // also discard our edges deferring system gestures unless
    // we willingly give up home bar hiding preference.
    _userIsInteracting = YES;
#if !TARGET_OS_TV
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
#endif
}

- (void)userInteractionEnded {
    // Enable home bar hiding again if conditions allow
    _userIsInteracting = NO;
#if !TARGET_OS_TV
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
#endif
}

#if !TARGET_OS_TV
// Require a confirmation when streaming to activate a system gesture
- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures {
    return UIRectEdgeAll;
}

- (BOOL)prefersHomeIndicatorAutoHidden {
    if ([_controllerSupport getConnectedGamepadCount] > 0 &&
        [_streamView getCurrentOscState] == OnScreenControlsLevelOff &&
        _userIsInteracting == NO) {
        // Autohide the home bar when a gamepad is connected
        // and the on-screen controls are disabled. We can't
        // do this all the time because any touch on the display
        // will cause the home indicator to reappear, and our
        // preferredScreenEdgesDeferringSystemGestures will also
        // be suppressed (leading to possible errant exits of the
        // stream).
        return YES;
    }
    
    return NO;
}

#if defined(__IPHONE_27_1) && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_27_1
- (UIVerticalBarBehavior)preferredVerticalBarBehavior API_AVAILABLE(ios(27.1)) {
    // The stream is fullscreen video, so keep the vertical bar on
    // displays like the inner display of iPhone Duo out of the way
    return UIVerticalBarBehaviorDisabled;
}
#endif

- (BOOL)prefersPointerLocked {
    // Pointer lock breaks the UIKit mouse APIs, which is a problem because
    // GCMouse is horribly broken on iOS 14.0 for certain mice. Only lock
    // the cursor if there is a GCMouse present.
    return [GCMouse mice].count > 0;
}
#endif

@end
