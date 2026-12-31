#import <Foundation/Foundation.h>

typedef void (^ProductivityNetworkChange)(BOOL available, BOOL metered, uint32_t interfaceTypes);

@interface ProductivityNetworkMonitor : NSObject
@property (nonatomic, readonly) BOOL available;
@property (nonatomic, readonly) BOOL metered;
@property (nonatomic, readonly) uint32_t interfaceTypes;
- (instancetype)initWithChangeHandler:(ProductivityNetworkChange)handler;
- (void)start;
- (void)stop;
@end
