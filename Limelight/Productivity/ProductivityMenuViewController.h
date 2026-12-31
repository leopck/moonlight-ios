#import <UIKit/UIKit.h>
#import "ProductivityDisplay.h"
#import "ProductivityPolicy.h"

@protocol ProductivityMenuDelegate <NSObject>
- (void)menuChoseDisplay:(NSString *)displayName;
- (void)menuChoseQuality:(ProductivityQuality)quality;
- (void)menuRequestedKeyboard;
- (void)menuRequestedPaste;
- (void)menuRequestedMouseMode;
- (void)menuRequestedDetails;
- (void)menuRequestedDisconnect;
- (void)menuRequestedHideHandle;
@end

@interface ProductivityMenuViewController : UIViewController
@property (nonatomic, weak) id<ProductivityMenuDelegate> menuDelegate;
@property (nonatomic, copy) NSArray<ProductivityDisplay *> *displays;
@property (nonatomic) BOOL directTouch;
@property (nonatomic) BOOL mobileQualityHint;
@property (nonatomic) ProductivityQuality quality;
- (instancetype)initWithDelegate:(id<ProductivityMenuDelegate>)delegate;
@end
