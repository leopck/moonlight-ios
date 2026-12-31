#import "ProductivityMenuViewController.h"

@implementation ProductivityMenuViewController {
    UIStackView *_stack;
}

- (instancetype)initWithDelegate:(id<ProductivityMenuDelegate>)delegate {
    self = [super init];
    _menuDelegate = delegate;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"SecondDesk session";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(closeMenu)];
    self.view.accessibilityIdentifier = @"productivity.session.menu";

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];
    _stack = [[UIStackView alloc] init];
    _stack.translatesAutoresizingMaskIntoConstraints = NO;
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.spacing = 12;
    [scroll addSubview:_stack];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    UILayoutGuide *content = scroll.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:24],
        [_stack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-24],
        [_stack.topAnchor constraintEqualToAnchor:content.topAnchor constant:24],
        [_stack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-24],
        [_stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor constant:-48],
    ]];

    if (_mobileQualityHint) {
        UILabel *hint = [[UILabel alloc] init];
        hint.text = @"Mobile data is active. The 8 Mbps mobile preset is in use unless you chose another quality.";
        hint.numberOfLines = 0;
        [_stack addArrangedSubview:hint];
    }
    [self addButton:@"Monitor" action:@selector(showMonitors) enabled:_displays.count > 0];
    [self addButton:@"Keyboard" action:@selector(requestKeyboard) enabled:YES];
    [self addPasteControl];
    [self addButton:_directTouch ? @"Mouse: Direct touch" : @"Mouse: Trackpad" action:@selector(requestMouseMode) enabled:YES];
    NSString *quality = _quality == PRODUCTIVITY_QUALITY_WORK ? @"Work" :
        (_quality == PRODUCTIVITY_QUALITY_GAME ? @"Game" : @"Mobile data");
    [self addButton:[NSString stringWithFormat:@"Quality: %@", quality] action:@selector(showQuality) enabled:YES];
    [self addButton:@"Show details" action:@selector(requestDetails) enabled:YES];
    [self addButton:@"Hide menu handle (four fingers to restore)" action:@selector(requestHideHandle) enabled:YES];
    [self addButton:@"Disconnect" action:@selector(requestDisconnect) enabled:YES];
}

- (void)addButton:(NSString *)title action:(SEL)action enabled:(BOOL)enabled {
    UIButtonConfiguration *configuration = [UIButtonConfiguration grayButtonConfiguration];
    configuration.title = title;
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(12, 16, 12, 16);
    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    button.enabled = enabled;
    button.accessibilityIdentifier = [NSString stringWithFormat:@"productivity.%@", [title componentsSeparatedByString:@":"].firstObject];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [_stack addArrangedSubview:button];
}

- (void)addPasteControl {
    if (@available(iOS 16.0, *)) {
        UIPasteControl *paste = [[UIPasteControl alloc] init];
        paste.accessibilityLabel = @"Paste";
        paste.accessibilityIdentifier = @"productivity.Paste";
        [paste addTarget:self action:@selector(requestPaste) forControlEvents:UIControlEventTouchUpInside];
        [_stack addArrangedSubview:paste];
    }
    else {
        [self addButton:@"Paste" action:@selector(requestPaste) enabled:YES];
    }
}

- (UIAlertController *)sheetWithTitle:(NSString *)title {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    return sheet;
}

- (void)showMonitors {
    UIAlertController *sheet = [self sheetWithTitle:@"Monitor"];
    for (ProductivityDisplay *display in self.displays) {
        NSString *title = display.friendlyName.length > 0 ?
            [NSString stringWithFormat:@"%@ (%@)", display.friendlyName, display.name] : display.name;
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self.menuDelegate menuChoseDisplay:display.name];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)showQuality {
    UIAlertController *sheet = [self sheetWithTitle:@"Quality"];
    NSArray<NSString *> *names = @[@"Work", @"Game", @"Mobile data"];
    for (NSUInteger i = 0; i < names.count; i++) {
        [sheet addAction:[UIAlertAction actionWithTitle:names[i] style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self.menuDelegate menuChoseQuality:(ProductivityQuality)i];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)closeMenu { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)requestKeyboard { [self.menuDelegate menuRequestedKeyboard]; }
- (void)requestPaste { [self.menuDelegate menuRequestedPaste]; }
- (void)requestMouseMode { [self.menuDelegate menuRequestedMouseMode]; }
- (void)requestDetails { [self.menuDelegate menuRequestedDetails]; }
- (void)requestDisconnect { [self.menuDelegate menuRequestedDisconnect]; }
- (void)requestHideHandle { [self.menuDelegate menuRequestedHideHandle]; }

@end
