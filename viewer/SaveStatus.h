// The edit registry is private to the Mac. Paths displayed or revealed in
// Finder come from that registry, never from a guest frame.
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
        self.button=[NSButton buttonWithTitle:@"맥 저장 위치" target:self action:@selector(showResult:)];
        self.button.bezelStyle=NSBezelStyleInline;
        self.button.font=[NSFont systemFontOfSize:NSFont.smallSystemFontSize];
        [self.button setFrameSize:NSMakeSize(108,24)];
        NSTitlebarAccessoryViewController *control=[NSTitlebarAccessoryViewController new];
        control.layoutAttribute=NSLayoutAttributeRight;
        control.view=self.button;
        [window addTitlebarAccessoryViewController:control];
    }
    return self;
}
- (void)refreshForFile:(NSString *)name {
    NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
    if (now<self.nextRead) return;
    self.nextRead=now+1;
    NSDictionary *entry=readJSON(self.record);
    if (!entry) { self.button.title=@"저장 기록 확인 중"; return; }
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
    if (error.length) self.button.title=@"맥 저장 오류";
    else if ([kind isEqual:@"conflict"]) self.button.title=@"별도 사본 보존";
    else if (!state || [kind isEqual:@"pending"] || (self.saveRequested && now-self.saveRequested<10))
        self.button.title=@"맥 저장 확인 중";
    else if (!state[@"applied"]) self.button.title=@"맥 원본 연결됨";
    else self.button.title=@"최근 맥 반영 완료";
    self.detail=error ?: @"";
    if (!error.length && result[@"time"] && ([kind isEqual:@"saved"] || [kind isEqual:@"conflict"])) {
        NSString *when=[NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:[result[@"time"] doubleValue]]
            dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterMediumStyle];
        self.detail=[@"마지막 맥 반영  " stringByAppendingString:when];
    }
    self.button.toolTip=self.path ?: self.original;
    self.button.accessibilityLabel=self.button.title;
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
    [self addPath:self.path label:@"저장 위치를 Finder에서 보기" menu:menu];
    if (self.otherPath && ![self.otherPath isEqual:self.path] && ![self.otherPath isEqual:self.original]) {
        [menu addItem:NSMenuItem.separatorItem];
        [self addPath:self.otherPath label:@"맥에서 보존한 파일 보기" menu:menu];
    }
    if (self.original && ![self.original isEqual:self.path]) {
        [menu addItem:NSMenuItem.separatorItem];
        [self addPath:self.original label:@"원본을 Finder에서 보기" menu:menu];
    }
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,NSMinY(self.button.bounds)) inView:self.button];
}
@end
