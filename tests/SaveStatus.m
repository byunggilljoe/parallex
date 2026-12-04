// From the project root, run:
//   test_dir=$(mktemp -d)
//   ./scripts/copy-locales.sh "$test_dir"
//   xcrun clang -fobjc-arc -mmacosx-version-min=12 -framework Cocoa tests/SaveStatus.m -o "$test_dir/savecheck" && "$test_dir/savecheck"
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
            if (window.titlebarAccessoryViewControllers.count!=1 || ![control.button.title isEqual:PXL(@"맥 원본 연결됨", @"Mac Original Linked")]) return 1;
            control.nextRead=0;
            [control refreshForFile:@"수정본.hwpx"];
            if (![control.button.title isEqual:PXL(@"별도 사본 보존", @"Saved a Separate Copy")] || ![control.path isEqual:copy] ||
                ![control.original isEqual:original] || !control.detail.length) return 1;
            control.nextRead=0;
            [control refreshForFile:@"새 이름.hwpx"];
            if (![control.button.title isEqual:PXL(@"맥 저장 확인 중", @"Checking Save")]) return 1;
            NSMutableDictionary *unavailable=[entry mutableCopy]; unavailable[@"syncError"]=@"시험 오류";
            [[NSJSONSerialization dataWithJSONObject:unavailable options:0 error:nil] writeToURL:record atomically:YES];
            control.nextRead=0;
            [control refreshForFile:@"원본.hwpx"];
            if (![control.button.title isEqual:PXL(@"맥 저장 오류", @"Mac Save Error")] || ![control.detail isEqual:@"시험 오류"]) return 1;
            NSString *expectedError=@{@"en":@"Check the save folder on your Mac.", @"ko":@"맥 저장 폴더의 위치를 확인해 주세요.",
                @"zh-Hans":@"请检查 Mac 上的保存文件夹。", @"zh-Hant":@"請檢查 Mac 上的儲存檔案夾。",
                @"ja":@"Mac の保存先フォルダを確認してください。", @"es":@"Comprueba la carpeta de guardado en el Mac.",
                @"de":@"Prüfe den Speicherordner auf dem Mac."}[PXLanguage()];
            for (NSString *historical in @[@"Check the save folder on your Mac.", @"맥 저장 폴더의 위치를 확인해 주세요."]) {
                unavailable[@"syncError"]=historical;
                [[NSJSONSerialization dataWithJSONObject:unavailable options:0 error:nil] writeToURL:record atomically:YES];
                control.nextRead=0;
                [control refreshForFile:@"원본.hwpx"];
                if (![control.detail isEqual:expectedError] ||
                    NSWidth(control.button.frame)<control.button.intrinsicContentSize.width) return 1;
            }
        } @finally { [NSFileManager.defaultManager removeItemAtURL:record error:nil]; }
    }
    return 0;
}
