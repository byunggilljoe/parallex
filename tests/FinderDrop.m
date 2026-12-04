// Run while the Mac is unlocked and allows Accessibility and event posting.
// xcrun clang -fobjc-arc -mmacosx-version-min=12.0 -framework Cocoa -framework ApplicationServices \
//   -framework CoreGraphics -framework ImageIO tests/FinderDrop.m viewer/DirectLink.m -o /tmp/parallex-drop && /tmp/parallex-drop
// Uses a temporary Finder *window* and a private viewer; never opens a Windows document.
#import <ApplicationServices/ApplicationServices.h>
#define main parallexViewerMain
#import "../viewer/Viewer.m"
#undef main

@interface DropTarget : DocumentView
@property(strong) NSData *expected;
@property(assign) BOOL delivered;
@end
@implementation DropTarget
- (BOOL)pastePacket:(NSData *)packet dropAt:(NSValue *)point origin:(NSString *)origin {
    self.delivered=point && [packet isEqual:makeClipboardPacket(ClipPNG,nil,self.expected)] &&
        NSPointInRect(point.pointValue,NSMakeRect(0,0,self.pixels.width,self.pixels.height));
    return self.delivered;
}
@end

static id axValue(AXUIElementRef element, NSString *name) {
    CFTypeRef value=NULL;
    if (AXUIElementCopyAttributeValue(element,(__bridge CFStringRef)name,&value)!=kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}
static BOOL fileIcon(AXUIElementRef element, NSURL *png, CGPoint *point, unsigned depth) {
    id url=axValue(element,@"AXURL");
    NSString *title=axValue(element,@"AXTitle");
    if (([url isKindOfClass:NSURL.class] && [((NSURL *)url).lastPathComponent isEqual:png.lastPathComponent]) ||
        ([axValue(element,@"AXRole") isEqual:@"AXImage"] &&
         ([title isEqual:png.lastPathComponent] || [title isEqual:png.lastPathComponent.stringByDeletingPathExtension]))) {
        id pos=axValue(element,@"AXPosition"),size=axValue(element,@"AXSize");
        CGPoint p; CGSize s;
        if (pos && size && AXValueGetValue((__bridge AXValueRef)pos,kAXValueCGPointType,&p) &&
            AXValueGetValue((__bridge AXValueRef)size,kAXValueCGSizeType,&s) && s.width>0 && s.height>0) {
            *point=CGPointMake(p.x+s.width/2,p.y+MIN(s.height/2,24)); return YES;
        }
    }
    if (depth<12) for (id child in axValue(element,@"AXChildren"))
        if (fileIcon((__bridge AXUIElementRef)child,png,point,depth+1)) return YES;
    return NO;
}
static void pump(double duration) {
    NSDate *until=[NSDate dateWithTimeIntervalSinceNow:duration];
    do {
        NSEvent *event=[NSApp nextEventMatchingMask:NSEventMaskAny untilDate:until inMode:NSDefaultRunLoopMode dequeue:YES];
        if (event) [NSApp sendEvent:event];
        [NSApp updateWindows];
    } while (until.timeIntervalSinceNow>0);
}
static pid_t processAtPoint(CGPoint p) {
    AXUIElementRef system=AXUIElementCreateSystemWide(),element=NULL;
    pid_t pid=0;
    if (AXUIElementCopyElementAtPosition(system,p.x,p.y,&element)==kAXErrorSuccess && element) {
        AXUIElementGetPid(element,&pid); CFRelease(element);
    }
    CFRelease(system);
    return pid;
}
static void postMouse(CGEventType type,CGPoint p) {
    CGEventRef e=CGEventCreateMouseEvent(NULL,type,p,kCGMouseButtonLeft);
    CGEventSetIntegerValueField(e,kCGMouseEventClickState,1); CGEventPost(kCGHIDEventTap,e); CFRelease(e);
}
int main(void) {
    @autoreleasepool {
        if (!AXIsProcessTrusted() || !CGPreflightPostEventAccess()) {
            fprintf(stderr,"Finder drag requires Accessibility and event posting.\n"); return 2;
        }
        [NSApplication sharedApplication];
        NSRunningApplication *previous=NSWorkspace.sharedWorkspace.frontmostApplication;
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        [NSApp finishLaunching];
        NSFileManager *fm=NSFileManager.defaultManager;
        NSURL *temp=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
        NSString *folder=[@"ParallexDrag-" stringByAppendingString:NSUUID.UUID.UUIDString];
        NSURL *source=[temp URLByAppendingPathComponent:folder], *png=[source URLByAppendingPathComponent:@"ParallexSample.png"];
        NSURL *session=[temp URLByAppendingPathComponent:@"test-session"];
        id testWindow=nil;
        NSArray *previousFinderWindows=nil;
        CGEventRef pointer=CGEventCreate(NULL); CGPoint original=CGEventGetLocation(pointer); CFRelease(pointer);
        @try {
            if (![fm createDirectoryAtURL:source withIntermediateDirectories:YES attributes:nil error:nil] ||
                ![fm createDirectoryAtURL:session withIntermediateDirectories:NO attributes:nil error:nil]) return 1;
            NSBitmapImageRep *image=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:12 pixelsHigh:12
                bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace
                bytesPerRow:0 bitsPerPixel:0]; memset(image.bitmapData,255,image.bytesPerRow*image.pixelsHigh);
            NSData *bytes=[image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            if (![bytes writeToURL:png atomically:YES]) return 1;
            [[NSJSONSerialization dataWithJSONObject:@{@"family":@"hwp",@"title":@"test.hwpx"} options:0 error:nil]
                writeToURL:[session URLByAppendingPathComponent:@"request.json"] atomically:YES];
            NSRect screen=NSScreen.screens.firstObject.frame, visible=NSScreen.screens.firstObject.visibleFrame;
            CGFloat width=MIN(420,NSWidth(visible)*0.43);
            NSRect destination=NSMakeRect(NSMaxX(visible)-width-10,NSMidY(visible)-150,width,300);
            NSWindow *win=[[NSWindow alloc] initWithContentRect:destination styleMask:NSWindowStyleMaskTitled
                backing:NSBackingStoreBuffered defer:NO];
            DropTarget *target=[[DropTarget alloc] initWithFrame:NSMakeRect(0,0,width,300)];
            win.contentView=target; target.session=session; target.documentName=@"Parallex PNG drop test"; target.expected=bytes;
            [target start]; [target.timer invalidate]; target.token=@"test"; target.officeClipboard=YES;
            target.pixels=NSMakeSize(width,300); target.frameImage=[[NSImage alloc] initWithSize:target.pixels];
            win.level=NSFloatingWindowLevel; [win orderFrontRegardless]; pump(.25);
            NSRunningApplication *finder=[NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.finder"].firstObject;
            if (!finder) return 1;
            AXUIElementRef ax=AXUIElementCreateApplication(finder.processIdentifier);
            previousFinderWindows=axValue(ax,@"AXWindows");
            [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[png]];
            CGPoint start=CGPointZero;
            BOOL found=NO;
            for (int n=0;n<30 && !found;n++) {
                pump(.1);
                for (id w in axValue(ax,@"AXWindows")) {
                    if (![axValue((__bridge AXUIElementRef)w,@"AXTitle") isEqual:folder]) continue;
                    if (!testWindow) {
                        if ([previousFinderWindows containsObject:w]) {
                            fprintf(stderr,"Finder reused a pre-existing window. Skipping pointer input.\n"); CFRelease(ax); return 2;
                        }
                        testWindow=w;
                        CGPoint location=CGPointMake(15,90); CGSize size=CGSizeMake(NSWidth(screen)*.46,370);
                        AXValueRef pos=AXValueCreate(kAXValueCGPointType,&location), dim=AXValueCreate(kAXValueCGSizeType,&size);
                        AXUIElementSetAttributeValue((__bridge AXUIElementRef)w,kAXPositionAttribute,pos);
                        AXUIElementSetAttributeValue((__bridge AXUIElementRef)w,kAXSizeAttribute,dim);
                        CFRelease(pos); CFRelease(dim); pump(.2);
                    }
                    found=fileIcon((__bridge AXUIElementRef)w,png,&start,0);
                    if (found) break;
                }
            }
            CFRelease(ax);
            if (!found) { fprintf(stderr,"Could not locate the generated Finder item.\n"); return 1; }
            CGPoint end=CGPointMake(NSMidX(destination),NSMaxY(screen)-NSMidY(destination));
            [finder activateWithOptions:NSApplicationActivateIgnoringOtherApps];
            AXUIElementPerformAction((__bridge AXUIElementRef)testWindow,kAXRaiseAction);
            pump(.35);
            if (processAtPoint(start)!=finder.processIdentifier || processAtPoint(end)!=getpid()) {
                fprintf(stderr,"A different app covers the test windows. Skipping pointer input.\n"); return 2;
            }
            postMouse(kCGEventMouseMoved,start); pump(.12); postMouse(kCGEventLeftMouseDown,start); pump(.24);
            for (int i=1;i<=24;i++) {
                CGFloat t=i/24.0;
                postMouse(kCGEventLeftMouseDragged,CGPointMake(start.x+(end.x-start.x)*t,start.y+(end.y-start.y)*t)); pump(.04);
            }
            pump(.3);
            if (processAtPoint(end)!=getpid()) { postMouse(kCGEventLeftMouseUp,start); return 2; }
            postMouse(kCGEventLeftMouseUp,end);
            for (int i=0;i<30 && !target.delivered;i++) pump(.1);
            [target.link stop];
            puts(target.delivered ? "Finder delivered original PNG bytes and an in-document drop position." : "Finder drop did not arrive.");
            return target.delivered ? 0 : 1;
        } @finally {
            if (testWindow && ![previousFinderWindows containsObject:testWindow]) {
                id button=axValue((__bridge AXUIElementRef)testWindow,@"AXCloseButton");
                if (button) AXUIElementPerformAction((__bridge AXUIElementRef)button,kAXPressAction);
            }
            CGWarpMouseCursorPosition(original);
            [previous activateWithOptions:0]; [fm removeItemAtURL:temp error:nil];
        }
    }
}
