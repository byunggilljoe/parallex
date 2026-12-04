// A viewer has one Mac window. Address it by session path so two documents with
// the same title, including ones displayed by different app bundles, stay distinct.
#import <Cocoa/Cocoa.h>
#import "ViewerArguments.h"

@protocol SharedHwpFocus
- (int)nativeFocusStatusForPath:(NSString *)relative;
@end

static NSString *focusPortName(NSString *session) {
    NSString *identifier = session.lastPathComponent;
    if (![[NSUUID alloc] initWithUUIDString:identifier]) return nil;
    return [@"local.parallex.focus." stringByAppendingString:identifier];
}

static CFDataRef focusWindow(CFMessagePortRef port, SInt32 message, CFDataRef payload, void *context) {
    (void)port;
    NSWindow *window = (__bridge NSWindow *)context;
    NSString *expected = [NSProcessInfo.processInfo.arguments objectAtIndex:1];
    NSString *path = [[NSString alloc] initWithData:(__bridge NSData *)payload encoding:NSUTF8StringEncoding];
    if (message==2) {
        id request=[NSJSONSerialization JSONObjectWithData:(__bridge NSData *)payload options:0 error:nil];
        id view=window.contentView;
        if (![request isKindOfClass:NSDictionary.class] || ![request[@"session"] isEqual:expected] ||
            ![request[@"path"] isKindOfClass:NSString.class] || ![view respondsToSelector:@selector(nativeFocusStatusForPath:)])
            return CFBridgingRetain([NSData dataWithBytes:"0" length:1]);
        int status=[(id<SharedHwpFocus>)view nativeFocusStatusForPath:request[@"path"]];
        if (status!=1) return CFBridgingRetain([NSData dataWithBytes:status==2 ? "2" : "0" length:1]);
    } else if (message!=1 || ![expected isEqual:path]) return NULL;
    [NSApp activateIgnoringOtherApps:YES];
    if (window.miniaturized) [window deminiaturize:nil];
    [window makeKeyAndOrderFront:nil];
    return CFBridgingRetain([NSData dataWithBytes:"1" length:1]);
}

static void registerDocumentFocus(NSWindow *window, NSString *session) {
    NSString *name = focusPortName(session);
    if (!name) return;
    CFMessagePortContext context = {0, (__bridge void *)window, NULL, NULL, NULL};
    CFMessagePortRef port = CFMessagePortCreateLocal(NULL, (__bridge CFStringRef)name, focusWindow, &context, NULL);
    if (!port) return;
    CFRunLoopSourceRef source = CFMessagePortCreateRunLoopSource(NULL, port, 0);
    CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
    CFRelease(source);
    CFRelease(port);
}

// A running pre-upgrade viewer has no focus port. Identify it by its exact
// session argument before activating it. Process IDs and document titles alone
// can refer to another document.
static BOOL hasSessionArgument(pid_t pid, NSString *session) {
    return [viewerArguments(pid).firstObject isEqual:session];
}

static int focusMatchingDocument(NSString *session,NSString *relative) {
    NSString *name = focusPortName(session);
    if (!name) return 1;
    CFMessagePortRef port = CFMessagePortCreateRemote(NULL, (__bridge CFStringRef)name);
    if (port) {
        CFDataRef reply = NULL;
        NSData *payload=relative ? [NSJSONSerialization dataWithJSONObject:@{@"session":session,@"path":relative} options:0 error:nil] :
            [session dataUsingEncoding:NSUTF8StringEncoding];
        SInt32 result = CFMessagePortSendRequest(port, relative ? 2 : 1, (__bridge CFDataRef)payload,
                                                 1, 2, kCFRunLoopDefaultMode, &reply);
        BOOL acknowledged = result == kCFMessagePortSuccess && reply && CFDataGetLength(reply) == 1;
        UInt8 status=acknowledged ? *CFDataGetBytePtr(reply) : '2';
        if (reply) CFRelease(reply);
        CFRelease(port);
        // A busy viewer must not cause another copy of the document to open.
        return status=='1' ? 0 : (status=='0' ? 1 : 2);
    }
    if (relative) return 1; // A legacy viewer cannot verify the actual open path.
    for (NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:@"local.parallex.office.viewer"]) {
        if (hasSessionArgument(app.processIdentifier, session)) {
            return [app activateWithOptions:NSApplicationActivateIgnoringOtherApps | NSApplicationActivateAllWindows] ? 0 : 2;
        }
    }
    return 1;
}

static int focusDocumentSession(NSString *session) { return focusMatchingDocument(session,nil); }
