#import <UIKit/UIKit.h>

@interface ProductivityPages : UIViewController
- (instancetype)initWithAboutPage:(BOOL)aboutPage;
+ (void)openTailscale;
+ (void)showAboutFrom:(UIViewController *)presenter;
+ (void)showAwayHelpFrom:(UIViewController *)presenter;
@end
