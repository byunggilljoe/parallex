// The edit registry is private to the Mac. Paths displayed or revealed in
// Finder come from that registry, never from a guest frame.
#import "../src/Language.h"

@interface SaveStatus : NSObject
@property(strong) NSURL *record;
@property(strong) NSButton *button;
@property(copy) NSString *path, *original, *otherPath, *detail, *revision;
@property(assign) NSTimeInterval nextRead, saveRequested;
- (instancetype)initWithWindow:(NSWindow *)window editID:(NSString *)editID;
- (instancetype)initWithWindow:(NSWindow *)window record:(NSURL *)record;
- (void)refreshForFile:(NSString *)name;
@end

@implementation SaveStatus
- (instancetype)initWithWindow:(NSWindow *)window editID:(NSString *)editID {
    if (![[NSUUID alloc] initWithUUIDString:editID]) return nil;
    NSURL *support=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                        inDomains:NSUserDomainMask].firstObject;
    NSURL *record=[[[support URLByAppendingPathComponent:@"Parallex/Edits"] URLByAppendingPathComponent:editID]
                   URLByAppendingPathExtension:@"json"];
    return [self initWithWindow:window record:record];
}
- (instancetype)initWithWindow:(NSWindow *)window record:(NSURL *)record {
    if (![NSFileManager.defaultManager fileExistsAtPath:record.path]) return nil;
    if ((self=[super init])) {
        self.record=record;
        self.button=[NSButton buttonWithTitle:PXL(@"맥 저장 위치", @"Mac Save Location") target:self action:@selector(showResult:)];
        self.button.bezelStyle=NSBezelStyleInline;
        self.button.font=[NSFont systemFontOfSize:NSFont.smallSystemFontSize];
        [self setStatusTitle:self.button.title];
        NSTitlebarAccessoryViewController *control=[NSTitlebarAccessoryViewController new];
        control.layoutAttribute=NSLayoutAttributeRight;
        control.view=self.button;
        [window addTitlebarAccessoryViewController:control];
    }
    return self;
}
- (void)setStatusTitle:(NSString *)title {
    self.button.title=title;
    self.button.accessibilityLabel=title;
    [self.button setFrameSize:NSMakeSize(MAX(134,ceil(self.button.intrinsicContentSize.width)),24)];
}
- (void)refreshForFile:(NSString *)name {
    NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
    if (now<self.nextRead) return;
    self.nextRead=now+1;
    NSDictionary *entry=readJSON(self.record);
    if (!entry) { [self setStatusTitle:PXL(@"저장 기록 확인 중", @"Reading Save Status")]; return; }
    NSString *stage=entry[@"stage"];
    NSDictionary *state=entry;
    if (name.length && [stage isKindOfClass:NSString.class] &&
        [name caseInsensitiveCompare:stage.lastPathComponent]!=NSOrderedSame) {
        state=nil;
        for (NSDictionary *candidate in [entry[@"saveAs"] allValues]) {
            if ([name caseInsensitiveCompare:candidate[@"name"]]==NSOrderedSame) { state=candidate; break; }
        }
    }
    NSDictionary *result=state[@"status"];
    self.path=result[@"path"] ?: state[@"source"];
    self.original=entry[@"source"];
    self.otherPath=state[@"otherPath"];
    NSString *kind=result[@"kind"], *error=entry[@"syncError"] ?: result[@"message"];
    NSString *revision=result[@"revision"];
    if (revision && ![revision isEqual:self.revision]) self.saveRequested=0;
    self.revision=revision;
    if (error.length) [self setStatusTitle:PXL(@"맥 저장 오류", @"Mac Save Error")];
    else if ([kind isEqual:@"conflict"]) [self setStatusTitle:PXL(@"별도 사본 보존", @"Saved a Separate Copy")];
    else if (!state || [kind isEqual:@"pending"] || (self.saveRequested && now-self.saveRequested<10))
        [self setStatusTitle:PXL(@"맥 저장 확인 중", @"Checking Save")];
    else if (!state[@"applied"]) [self setStatusTitle:PXL(@"맥 원본 연결됨", @"Mac Original Linked")];
    else [self setStatusTitle:PXL(@"최근 맥 반영 완료", @"Saved to Mac")];
    // Save records survive app restarts and can contain a helper's previous language.
    self.detail=error ?: @"";
    if (error.length) {
        NSArray *messages = @[
            @[@"맥 저장 폴더의 위치를 확인해 주세요.", @"Check the save folder on your Mac."],
            @[@"공유 폴더의 작업 파일을 찾을 수 없어요.", @"The working file is missing from the shared folder."],
            @[@"전송한 파일의 내용을 다시 확인하고 있어요.", @"Verifying the transferred file again."]
        ];
        for (NSArray *pair in messages) {
            if ([pair containsObject:error]) { self.detail=PXL(pair[0], pair[1]); break; }
        }
    }
    if (!error.length && result[@"time"] && ([kind isEqual:@"saved"] || [kind isEqual:@"conflict"])) {
        NSDateFormatter *formatter=[NSDateFormatter new];
        formatter.locale=[NSLocale localeWithLocaleIdentifier:PXLanguage()];
        formatter.dateStyle=NSDateFormatterShortStyle;
        formatter.timeStyle=NSDateFormatterMediumStyle;
        NSString *when=[formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:[result[@"time"] doubleValue]]];
        self.detail=[PXL(@"마지막 맥 반영  ", @"Last saved to Mac  ") stringByAppendingString:when];
    }
    self.button.toolTip=self.path ?: self.original;
}
- (void)reveal:(NSMenuItem *)item {
    NSString *path=item.representedObject;
    if (path.isAbsolutePath && [NSFileManager.defaultManager fileExistsAtPath:path])
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[[NSURL fileURLWithPath:path]]];
}
- (void)addPath:(NSString *)path label:(NSString *)label menu:(NSMenu *)menu {
    if (!path.isAbsolutePath) return;
    [menu addItemWithTitle:path action:NULL keyEquivalent:@""];
    NSMenuItem *item=[menu addItemWithTitle:label action:@selector(reveal:) keyEquivalent:@""];
    item.target=self;
    item.representedObject=path;
    item.enabled=[NSFileManager.defaultManager fileExistsAtPath:path];
}
- (void)showResult:(id)sender {
    NSMenu *menu=[NSMenu new]; menu.autoenablesItems=NO;
    NSString *summary=self.detail.length ? self.detail : self.button.title;
    NSMenuItem *label=[menu addItemWithTitle:summary action:NULL keyEquivalent:@""];
    label.enabled=NO;
    [self addPath:self.path label:PXL(@"저장 위치를 Finder에서 보기", @"Show Save Location in Finder") menu:menu];
    if (self.otherPath && ![self.otherPath isEqual:self.path] && ![self.otherPath isEqual:self.original]) {
        [menu addItem:NSMenuItem.separatorItem];
        [self addPath:self.otherPath label:PXL(@"맥에서 보존한 파일 보기", @"Show Preserved Copy in Finder") menu:menu];
    }
    if (self.original && ![self.original isEqual:self.path]) {
        [menu addItem:NSMenuItem.separatorItem];
        [self addPath:self.original label:PXL(@"원본을 Finder에서 보기", @"Show Original in Finder") menu:menu];
    }
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,NSMinY(self.button.bounds)) inView:self.button];
}
@end
