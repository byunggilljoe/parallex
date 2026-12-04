#import <Cocoa/Cocoa.h>

// Callbacks and input submission run on the AppKit thread. Socket I/O and JPEG decoding run off it.
@interface DirectLink : NSObject
@property(nonatomic,readonly) BOOL authenticated;
@property(nonatomic,copy) void (^received)(NSDictionary *header, NSImage *image);
@property(nonatomic,copy) void (^disconnected)(void);
- (instancetype)initWithSession:(NSURL *)directory;
- (void)start;
- (BOOL)send:(NSDictionary *)packet;
- (void)stop;
@end
