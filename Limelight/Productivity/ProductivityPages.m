#import "ProductivityPages.h"
#import "Utils.h"

@implementation ProductivityPages {
    BOOL _aboutPage;
}

- (instancetype)initWithAboutPage:(BOOL)aboutPage {
    self = [super init];
    _aboutPage = aboutPage;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = _aboutPage ? @"About SecondDesk" : @"Away from home";
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePage)];

    NSString *body;
    if (_aboutPage) {
        body = @"SecondDesk is free software under the GNU General Public License version 3 (GPLv3).\n\n"
               @"SecondDesk is based on Moonlight. Thank you to the Moonlight Game Streaming Project.\n\n"
               @"SecondDesk is not affiliated with or endorsed by the Moonlight project.";
    }
    else {
        body = @"Use your home PC from another network.\n\n"
               @"1. Keep your home PC on. Install Sunshine and Tailscale on it. Join it to your Tailscale network.\n\n"
               @"2. Install the official Tailscale app on this iPhone or iPad. Sign in to the same Tailscale network and turn it on.\n\n"
               @"3. In SecondDesk, choose Add computer. Enter the PC's Tailscale machine name or its 100.x address.\n\n"
               @"4. Pair once with the Sunshine PIN, then start your PC desktop. Turn on Tailscale before each connection away from home.\n\n"
               @"SecondDesk does not run a VPN or send your stream through our server. Tailscale protects the connection.";
    }
    UITextView *text = [[UITextView alloc] init];
    text.translatesAutoresizingMaskIntoConstraints = NO;
    text.editable = NO;
    text.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    text.text = body;
    text.accessibilityIdentifier = @"productivity.page.body";
    [self.view addSubview:text];

    UIButton *primary = [UIButton buttonWithType:UIButtonTypeSystem];
    primary.translatesAutoresizingMaskIntoConstraints = NO;
    primary.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    [primary setTitle:_aboutPage ? @"Source code (GPLv3)" : @"Open Tailscale" forState:UIControlStateNormal];
    [primary addTarget:self action:@selector(primaryAction) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:primary];

    UIButton *project = [UIButton buttonWithType:UIButtonTypeSystem];
    project.translatesAutoresizingMaskIntoConstraints = NO;
    [project setTitle:_aboutPage ? @"Moonlight project" : @"Install Tailscale" forState:UIControlStateNormal];
    [project addTarget:self action:@selector(secondaryAction) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:project];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [primary.topAnchor constraintEqualToAnchor:safe.topAnchor constant:24],
        [primary.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],
        [project.topAnchor constraintEqualToAnchor:primary.bottomAnchor constant:12],
        [project.leadingAnchor constraintEqualToAnchor:primary.leadingAnchor],
        [text.topAnchor constraintEqualToAnchor:project.bottomAnchor constant:20],
        [text.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],
        [text.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20],
        [text.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-20],
    ]];
}

- (void)closePage {
    [self dismissViewControllerAnimated:YES completion:nil];
}

+ (void)openTailscale {
    // The scheme opens the official app. Versions which do not accept a bare
    // deep link can be opened from the App Store instead.
    NSURL *appURL = [NSURL URLWithString:@"tailscale://"];
    if ([[UIApplication sharedApplication] canOpenURL:appURL]) {
        [[UIApplication sharedApplication] openURL:appURL options:@{} completionHandler:nil];
    }
    else {
        [Utils launchUrl:@"https://apps.apple.com/us/app/tailscale/id1470499037"];
    }
}

- (void)primaryAction {
    if (_aboutPage) {
        [Utils launchUrl:@"https://github.com/leopck/moonlight-ios"];
    }
    else {
        [ProductivityPages openTailscale];
    }
}

- (void)secondaryAction {
    if (_aboutPage) {
        [Utils launchUrl:@"https://github.com/moonlight-stream"];
    }
    else {
        [Utils launchUrl:@"https://apps.apple.com/us/app/tailscale/id1470499037"];
    }
}

+ (void)presentPage:(ProductivityPages *)page from:(UIViewController *)presenter {
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:page];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [presenter presentViewController:navigation animated:YES completion:nil];
}

+ (void)showAboutFrom:(UIViewController *)presenter {
    [self presentPage:[[self alloc] initWithAboutPage:YES] from:presenter];
}

+ (void)showAwayHelpFrom:(UIViewController *)presenter {
    [self presentPage:[[self alloc] initWithAboutPage:NO] from:presenter];
}

@end
