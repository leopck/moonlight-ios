#import <Foundation/Foundation.h>

typedef void (^ProductivityNetworkChange)(BOOL available, BOOL metered, BOOL usesCellular);

@interface ProductivityNetworkMonitor : NSObject
@property (nonatomic, readonly) BOOL available;
@property (nonatomic, readonly) BOOL metered;
@property (nonatomic, readonly) BOOL usesCellular;
- (instancetype)initWithChangeHandler:(ProductivityNetworkChange)handler;
- (void)start;
- (void)stop;
@end
