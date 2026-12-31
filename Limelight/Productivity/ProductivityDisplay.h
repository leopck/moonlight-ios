#import <Foundation/Foundation.h>

@interface ProductivityDisplay : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *friendlyName;
@property (nonatomic) NSInteger x;
@property (nonatomic) NSInteger y;
@property (nonatomic) NSInteger width;
@property (nonatomic) NSInteger height;
@property (nonatomic) NSInteger desktopX;
@property (nonatomic) NSInteger desktopY;
@property (nonatomic) NSInteger desktopWidth;
@property (nonatomic) NSInteger desktopHeight;
@property (nonatomic) BOOL primary;
@property (nonatomic) BOOL active;

// Nil assignment means the host does not support pinned monitors.
+ (ProductivityDisplay *)assignmentFromXML:(NSData *)data;
// Nil means HTTP success did not contain a valid display list.
+ (NSArray<ProductivityDisplay *> *)displayListFromXML:(NSData *)data;
@end
