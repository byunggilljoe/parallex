// clang -fobjc-arc -framework Cocoa tests/HomeOpenWindows.m -o /tmp/home-open-windows && /tmp/home-open-windows
#import "../src/guide/OpenWindows.h"

static void check(BOOL value, NSString *message) {
    if (!value) [NSException raise:@"HomeOpenWindows" format:@"%@",message];
}

static void inspectSession(NSArray<NSString *> *args) {
    NSString *session = args[1], *title = args[2], *id = session.lastPathComponent;
    [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyProhibited];
    NSArray *running = @[NSRunningApplication.currentApplication];
    NSString *share = session.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent;
    NSArray *sessions = sessionsForViewers(running,share);
    check(sessions.count == 1 && [sessions.firstObject[@"id"] isEqual:id],@"Running session not counted");
    check(!sessionsForViewers(running,[share stringByAppendingPathComponent:@"other"]).count,@"Another VM was counted");
    NSDictionary *row = documentListEntry(sessions.firstObject);
    check([row[@"title"] isEqual:title] && [row[@"family"] isEqual:@"hwp"],@"Wrong display name for the staging copy");
    NSString *working = [session stringByAppendingPathComponent:@"working-name"];
    [@"새 이름.hwp" writeToFile:working atomically:YES encoding:NSUTF8StringEncoding error:nil];
    check([documentListEntry(sessions.firstObject)[@"title"] isEqual:@"새 이름.hwp"],@"Save As did not update the title");
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm removeItemAtPath:working error:nil];
    [fm createSymbolicLinkAtPath:working withDestinationPath:@"/etc/hosts" error:nil];
    check([documentListEntry(sessions.firstObject)[@"title"] isEqual:title],@"Invalid working-name must fall back to original title");
    check(sessionsForViewers(@[],share).count == 0,@"Stale session survived its last process");
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc == 3) { inspectSession(NSProcessInfo.processInfo.arguments); return 0; }
        NSFileManager *fm = NSFileManager.defaultManager;
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        NSString *id = NSUUID.UUID.UUIDString;
        NSString *session = [[root stringByAppendingPathComponent:@"Parallex View"] stringByAppendingPathComponent:id];
        @try {
            check([fm createDirectoryAtPath:session withIntermediateDirectories:YES attributes:nil error:nil],@"Cannot create test share");
            NSString *staged = @"보고서-2.hwpx", *display = @"보고서.hwpx";
            NSData *request = [NSJSONSerialization dataWithJSONObject:@{@"session":id,@"title":staged,@"family":@"hwp"} options:0 error:nil];
            check([request writeToFile:[session stringByAppendingPathComponent:@"request.json"] atomically:YES],@"Cannot publish request");
            [staged writeToFile:[session stringByAppendingPathComponent:@"working-name"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
            NSTask *child = [NSTask new];
            child.executableURL = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[0]]];
            child.arguments = @[session,display];
            check([child launchAndReturnError:nil],@"Cannot start test process");
            [child waitUntilExit];
            check(child.terminationStatus == 0,@"Session regression test failed");
        } @finally { [fm removeItemAtPath:root error:nil]; }
        puts("PASS Home window inventory");
    }
    return 0;
}
