#import "ProductivityDisplay.h"

@interface ProductivityDisplayParser : NSObject <NSXMLParserDelegate>
@property (nonatomic) NSMutableArray<ProductivityDisplay *> *displays;
@property (nonatomic) ProductivityDisplay *assignment;
@property (nonatomic) ProductivityDisplay *current;
@property (nonatomic) NSMutableString *text;
@property (nonatomic) NSString *element;
@property (nonatomic) BOOL inAssignment;
@property (nonatomic) BOOL inDisplayList;
@property (nonatomic) BOOL validRoot;
@end

@implementation ProductivityDisplayParser

static BOOL setInteger(NSInteger *target, NSString *text) {
    NSScanner *scanner = [NSScanner scannerWithString:text];
    long long value;
    if (![scanner scanLongLong:&value] || !scanner.isAtEnd || value < NSIntegerMin || value > NSIntegerMax) {
        return NO;
    }
    *target = (NSInteger)value;
    return YES;
}

- (instancetype)init {
    self = [super init];
    _displays = [NSMutableArray array];
    _text = [NSMutableString string];
    return self;
}

- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)elementName
  namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName
    attributes:(NSDictionary<NSString *,NSString *> *)attributeDict {
    self.element = elementName;
    [self.text setString:@""];
    if ([elementName isEqualToString:@"root"]) {
        self.validRoot = [attributeDict[@"status_code"] isEqualToString:@"200"];
    }
    else if ([elementName isEqualToString:@"ProductivityDisplay"]) {
        self.inAssignment = YES;
        self.assignment = [ProductivityDisplay new];
        self.assignment.active = YES;
        self.current = self.assignment;
    }
    else if ([elementName isEqualToString:@"Display"] && !self.inAssignment) {
        self.inDisplayList = YES;
        self.current = [ProductivityDisplay new];
        self.current.active = YES;
        [self.displays addObject:self.current];
    }
}

- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)string {
    [self.text appendString:string];
}

- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)elementName
  namespaceURI:(NSString *)namespaceURI qualifiedName:(NSString *)qName {
    ProductivityDisplay *display = self.current;
    NSString *value = [self.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    BOOL valid = YES;
    if ((self.inAssignment || self.inDisplayList) && display != nil) {
        if ([elementName isEqualToString:@"Name"]) {
            display.name = self.text;
        }
        else if ([elementName isEqualToString:@"FriendlyName"]) {
            display.friendlyName = self.text;
        }
        else if ([elementName isEqualToString:@"X"] ||
                 [elementName isEqualToString:@"Y"] ||
                 [elementName isEqualToString:@"Width"] ||
                 [elementName isEqualToString:@"Height"] ||
                 [elementName isEqualToString:@"DesktopX"] ||
                 [elementName isEqualToString:@"DesktopY"] ||
                 [elementName isEqualToString:@"DesktopWidth"] ||
                 [elementName isEqualToString:@"DesktopHeight"]) {
            NSInteger number = 0;
            valid = setInteger(&number, value);
            if ([elementName isEqualToString:@"X"]) display.x = number;
            else if ([elementName isEqualToString:@"Y"]) display.y = number;
            else if ([elementName isEqualToString:@"Width"]) display.width = number;
            else if ([elementName isEqualToString:@"Height"]) display.height = number;
            else if ([elementName isEqualToString:@"DesktopX"]) display.desktopX = number;
            else if ([elementName isEqualToString:@"DesktopY"]) display.desktopY = number;
            else if ([elementName isEqualToString:@"DesktopWidth"]) display.desktopWidth = number;
            else display.desktopHeight = number;
        }
        else if ([elementName isEqualToString:@"Active"]) {
            display.active = value.integerValue != 0;
        }
        else if ([elementName isEqualToString:@"Primary"]) {
            display.primary = value.integerValue != 0;
        }
    }
    if (!valid) {
        [parser abortParsing];
        self.validRoot = NO;
    }
    if ([elementName isEqualToString:@"ProductivityDisplay"]) {
        self.inAssignment = NO;
        self.current = nil;
    }
    else if ([elementName isEqualToString:@"Display"]) {
        self.inDisplayList = NO;
        self.current = nil;
    }
    self.element = nil;
}

@end

@implementation ProductivityDisplay

+ (ProductivityDisplayParser *)parse:(NSData *)data {
    if (data.length == 0 || data.length > 256 * 1024) {
        return nil;
    }
    ProductivityDisplayParser *delegate = [ProductivityDisplayParser new];
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:data];
    parser.delegate = delegate;
    parser.shouldResolveExternalEntities = NO;
    if (![parser parse] || !delegate.validRoot) {
        return nil;
    }
    return delegate;
}

+ (ProductivityDisplay *)assignmentFromXML:(NSData *)data {
    ProductivityDisplayParser *parser = [self parse:data];
    ProductivityDisplay *display = parser.assignment;
    if (display.name.length == 0 || display.width <= 0 || display.height <= 0 ||
        display.desktopWidth <= 0 || display.desktopHeight <= 0) {
        return nil;
    }
    return display;
}

+ (NSArray<ProductivityDisplay *> *)displayListFromXML:(NSData *)data {
    ProductivityDisplayParser *parser = [self parse:data];
    if (parser == nil || parser.displays.count == 0) {
        return nil;
    }
    NSMutableArray *valid = [NSMutableArray array];
    for (ProductivityDisplay *display in parser.displays) {
        if (display.active && display.name.length > 0 && display.width > 0 && display.height > 0) {
            [valid addObject:display];
        }
    }
    return valid.count > 0 ? valid : nil;
}

@end
