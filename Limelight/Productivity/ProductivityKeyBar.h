#import <UIKit/UIKit.h>
#import "ProductivityPolicy.h"

@protocol ProductivityKeyBarDelegate <NSObject>
- (void)productivityKeyPressed:(NSInteger)keyCode;
- (void)productivityKeyboardDone;
@end

@interface ProductivityKeyBar : UIView
@property (nonatomic, weak) id<ProductivityKeyBarDelegate> keyDelegate;
- (void)updateModifierState:(ProductivityModifierState *)state;
@end
