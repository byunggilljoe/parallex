// xcrun clang -fobjc-arc -mmacosx-version-min=12 -framework Cocoa tests/SaveStatus.m -o /tmp/parallex-save-status && /tmp/parallex-save-status
#import <Cocoa/Cocoa.h>
static NSDictionary *readJSON(NSURL *url) {
    return [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:url] options:0 error:nil];
}
#import "../viewer/SaveStatus.h"

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSURL *record=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
        NSString *original=@"/tmp/원본.hwpx", *copy=@"/tmp/다른 폴더/수정본.hwpx";
        NSDictionary *entry=@{@"source":original, @"stage":@"/share/open-1/원본.hwpx",
            @"saveAs":@{@"output":@{@"name":@"수정본.hwpx",@"source":copy,@"applied":@"h1",
                @"status":@{@"kind":@"conflict",@"path":copy,@"time":@1200000,@"revision":@"h1"}}}};
        [[NSJSONSerialization dataWithJSONObject:entry options:0 error:nil] writeToURL:record atomically:YES];
        @try {
            NSWindow *window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,400,260)
                styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
            SaveStatus *control=[[SaveStatus alloc] initWithWindow:window record:record];
            [control refreshForFile:@"원본.hwpx"];
            if (window.titlebarAccessoryViewControllers.count!=1 || ![control.button.title isEqual:@"맥 원본 연결됨"]) return 1;
            control.nextRead=0;
            [control refreshForFile:@"수정본.hwpx"];
            if (![control.button.title isEqual:@"별도 사본 보존"] || ![control.path isEqual:copy] ||
                ![control.original isEqual:original] || !control.detail.length) return 1;
            control.nextRead=0;
            [control refreshForFile:@"새 이름.hwpx"];
            if (![control.button.title isEqual:@"맥 저장 확인 중"]) return 1;
            NSMutableDictionary *unavailable=[entry mutableCopy]; unavailable[@"syncError"]=@"시험 오류";
            [[NSJSONSerialization dataWithJSONObject:unavailable options:0 error:nil] writeToURL:record atomically:YES];
            control.nextRead=0;
            [control refreshForFile:@"원본.hwpx"];
            if (![control.button.title isEqual:@"맥 저장 오류"] || ![control.detail isEqual:@"시험 오류"]) return 1;
        } @finally { [NSFileManager.defaultManager removeItemAtURL:record error:nil]; }
    }
    return 0;
}
