#import "ProductivityKeyBar.h"

@implementation ProductivityKeyBar {
    NSMutableDictionary<NSNumber *, UIButton *> *_buttons;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:CGRectMake(0, 0, frame.size.width, 46)];
    _buttons = [NSMutableDictionary dictionary];
    self.backgroundColor = [UIColor secondarySystemBackgroundColor];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.showsHorizontalScrollIndicator = NO;
    [self addSubview:scroll];
    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.spacing = 5;
    [scroll addSubview:stack];
    UILayoutGuide *content = scroll.contentLayoutGuide;
    UILayoutGuide *outer = self.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:outer.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:outer.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:self.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:6],
        [stack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-6],
        [stack.topAnchor constraintEqualToAnchor:content.topAnchor constant:5],
        [stack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-5],
        [stack.heightAnchor constraintEqualToConstant:36],
    ]];

    NSArray<NSNumber *> *codes = @[@0, @0x1B, @9, @0xA2, @0xA4, @0xA0, @0x5B,
                                   @0x25, @0x26, @0x27, @0x28, @0x24, @0x23, @0x21,
                                   @0x22, @0x2E, @0x70, @0x71, @0x72, @0x73, @0x74,
                                   @0x75, @0x76, @0x77, @0x78, @0x79, @0x7A, @0x7B];
    NSArray<NSString *> *titles = @[@"Done", @"Esc", @"Tab", @"Ctrl", @"Alt", @"Shift", @"Win",
                                    @"Left", @"Up", @"Right", @"Down", @"Home", @"End", @"PgUp", @"PgDn", @"Del",
                                    @"F1", @"F2", @"F3", @"F4", @"F5", @"F6", @"F7", @"F8", @"F9", @"F10", @"F11", @"F12"];
    for (NSUInteger i = 0; i < codes.count; i++) {
        UIButtonConfiguration *configuration = [UIButtonConfiguration plainButtonConfiguration];
        configuration.title = titles[i];
        configuration.contentInsets = NSDirectionalEdgeInsetsMake(0, 9, 0, 9);
        UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
        button.tag = [codes[i] integerValue];
        button.accessibilityLabel = titles[i];
        [button addTarget:self action:@selector(keyTapped:) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:button];
        if (button.tag != 0) {
            _buttons[@(button.tag)] = button;
        }
    }
    return self;
}

- (void)keyTapped:(UIButton *)button {
    if (button.tag == 0) {
        [self.keyDelegate productivityKeyboardDone];
    }
    else {
        [self.keyDelegate productivityKeyPressed:button.tag];
    }
}

- (void)updateModifierState:(ProductivityModifierState *)state {
    for (UIButton *button in _buttons.allValues) {
        UIButtonConfiguration *configuration = button.configuration;
        configuration.background.backgroundColor = [UIColor clearColor];
        configuration.baseForegroundColor = [UIColor labelColor];
        configuration.title = button.accessibilityLabel;
        button.accessibilityValue = nil;
        button.configuration = configuration;
    }
    for (size_t i = 0; i < 4; i++) {
        ProductivityModifier modifier = state->modifiers[i];
        if (!modifier.down) {
            continue;
        }
        UIButton *button = _buttons[@(modifier.keyCode)];
        UIButtonConfiguration *configuration = button.configuration;
        configuration.background.backgroundColor = [UIColor systemBlueColor];
        configuration.baseForegroundColor = [UIColor whiteColor];
        // A dot shows that the key stays down until it is tapped again.
        configuration.title = [button.accessibilityLabel stringByAppendingString:modifier.locked ? @" \u2022" : @""];
        button.accessibilityValue = modifier.locked ? @"Held" : @"For the next key";
        button.configuration = configuration;
    }
}

@end
