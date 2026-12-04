#import <Cocoa/Cocoa.h>
#import <math.h>
#import "../src/Language.h"
#import "DisplayPreferences.h"
#import "DocumentIcon.h"
#import "GuestMessages.h"
#import "DirectLink.h"
#import "DocumentFocus.h"
#import "ChildDocuments.h"
#import "OfficeClipboard.h"
#import "HwpShortcuts.h"

static NSDictionary *readJSON(NSURL *url) {
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (!data) return nil;
    id value = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}

static NSDictionary *keyEvent(NSInteger vk, BOOL down) {
    return @{@"type":@"key", @"vk":@(vk), @"down":@(down)};
}

#import "SaveStatus.h"

@interface DocumentView : NSView <NSTextInputClient, NSWindowDelegate, NSApplicationDelegate>
@property(strong) NSURL *session;
@property(copy) NSString *documentName;
@property(copy) NSString *documentFamily;
@property(strong) SaveStatus *saveStatus;
@property(strong) NSTitlebarAccessoryViewController *documentIconAccessory;
@property(copy) NSString *token;
@property(strong) NSImage *frameImage;
@property(strong) NSNumber *frameSeq;
@property(strong) NSNumber *clipSeq;
@property(assign) BOOL awaitingCopy;
@property(assign) BOOL officeClipboard;
@property(assign) BOOL nativeClipboardPaste;
@property(assign) NSInteger copyBoardChange;
@property(assign) NSInteger copyEarlyEmptyChange;
@property(copy) NSString *keyboardPlainPreview;
@property(copy) NSString *clipboardRequestID;
@property(copy) NSData *keyboardCopyPacket;
@property(assign) NSTimeInterval copyTime;
@property(copy) NSString *pointerClipboardID;
@property(copy) NSData *pointerCopyPacket;
@property(assign) NSInteger pointerBoardChange;
@property(assign) NSInteger pointerEarlyEmptyChange;
@property(copy) NSString *pointerPlainPreview;
@property(assign) NSTimeInterval pointerCopyDeadline;
@property(copy) NSData *publishedClipboardPacket;
@property(copy) NSString *publishedClipboardID;
@property(assign) NSInteger publishedClipboardChange;
@property(assign) NSTimeInterval publishedCopyStarted;
@property(assign) NSTimeInterval clipboardEchoDeadline;
@property(assign) NSTimeInterval clipboardEchoObservedAt;
@property(assign) NSInteger clipboardEchoObservedChange;
@property(assign) BOOL clipboardEchoMatchedText;
@property(strong) NSTimer *clipboardPreviewTimer;
@property(assign) NSInteger clipboardPreviewGeneration;
@property(strong) NSTitlebarAccessoryViewController *imageNotice;
@property(assign) NSTimeInterval imageNoticeDeadline;
@property(assign) NSSize pixels;
@property(assign) NSRect baseRect;
@property(assign) BOOL dialogFrame;
@property(assign) NSTimeInterval lastHeartbeat;
@property(copy) NSString *pulseName;
@property(assign) NSTimeInterval waitingSince;
@property(strong) NSButton *showWindowsButton;
@property(assign) NSUInteger inputSequence;
@property(assign) NSPoint cursor;
@property(assign) NSPoint guestCaret;
@property(assign) BOOL hasGuestCaret;
@property(assign) CGFloat pinchRemainder;
@property(assign) BOOL controlClick;
@property(assign) BOOL resizableFrame;
@property(assign) CGFloat guestDpi;
@property(assign) NSSize publishedViewport;
@property(copy) NSDictionary *acknowledgedViewport;
@property(assign) NSSize guestWorkArea;
@property(assign) BOOL guestSupportsScale;
@property(assign) NSTimeInterval nextViewportWrite;
@property(assign) NSTimeInterval viewportRetry;
@property(copy) NSString *marked;
@property(assign) NSRange selection;
@property(copy) NSString *guestLaunchMessage;
@property BOOL newHangulDocument;
@property(strong) NSMutableArray<NSDictionary *> *pending;
@property(copy) NSString *pendingToken;
@property(strong) NSTimer *timer;
@property(strong) DirectLink *link;
@property(assign) BOOL direct;
@property(assign) BOOL reportedDirectImage;
@property(assign) BOOL flushScheduled;
@property(assign) NSUInteger appliedInput;
@property(assign) NSUInteger lastUserInput;
@property(assign) NSUInteger lastSubmittedEvent;
@property(strong) NSURL *lastFallbackEvent;
@property(assign) BOOL uncertainDelivery;
@property(assign) BOOL waitingToClose;
@property(assign) BOOL confirmationVisible;
@property(assign) BOOL allowClose;
@property(assign) BOOL closing;
@property(assign) double closeStarted;
@property(assign) double sentAt;
@property(assign) double lastFrameLatencyMS;
@property(strong) NSMutableArray<NSNumber *> *latencySamples;
@property(assign) NSInteger requestedDisplayScale;
@property(copy) NSNumber *displayPreference;
@property(copy) NSString *workStem;
@property(copy) NSString *initialWorkName;
@property(copy) NSString *workingName;
@property(copy) NSString *closeRequest;
@property(copy) NSString *returnedCloseRequest;
@property(assign) BOOL closeDialogSeen;
@property(assign) BOOL hangulDocument;
@property(assign) BOOL nativeDocumentWindow;
@property(copy) NSString *nativeSharedRelative;
@property(assign) NSTimeInterval nativeSharedConfirmedAt;
@property(strong) NSFileHandle *childLease;
@property(strong) ChildDocumentLauncher *childLauncher;
@property(assign) NSTimeInterval nextChildScan;
@end

@implementation DocumentView
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)focusForPointerEvent {
    if (!NSApp.active) [NSApp activateIgnoringOtherApps:YES];
    if (!self.window.keyWindow) [self.window makeKeyWindow];
    [self.window makeFirstResponder:self];
    [self commitMarkedText];
}
- (NSURL *)child:(NSString *)name { return [self.session URLByAppendingPathComponent:name]; }

- (void)updateDocumentIconPath:(NSString *)path {
    if (!self.documentIconAccessory) return;
    NSWindow *window = self.window;
    // Only the Mac's save registry supplies a file proxy. A new Windows document
    // has no Mac file to drag or reveal, so show its type as a titlebar image.
    if (path.isAbsolutePath) {
        if ([window.representedURL.path isEqual:path]) return;
        if ([window.titlebarAccessoryViewControllers containsObject:self.documentIconAccessory])
            [self.documentIconAccessory removeFromParentViewController];
        window.representedURL = [NSURL fileURLWithPath:path isDirectory:NO];
        NSImageView *imageView = (NSImageView *)self.documentIconAccessory.view;
        [window standardWindowButton:NSWindowDocumentIconButton].image = imageView.image;
    } else {
        if (window.representedURL) window.representedURL = nil;
        if (![window.titlebarAccessoryViewControllers containsObject:self.documentIconAccessory])
            [window addTitlebarAccessoryViewController:self.documentIconAccessory];
    }
}
- (void)installDocumentIcon:(NSImage *)icon label:(NSString *)label {
    if (!icon.valid) return;
    NSApp.applicationIconImage = icon;
    NSImage *small = [icon copy];
    small.size = NSMakeSize(16,16);
    NSImageView *imageView = [NSImageView imageViewWithImage:small];
    imageView.imageScaling = NSImageScaleNone;
    imageView.frame = NSMakeRect(0,0,24,24);
    imageView.accessibilityLabel = label;
    self.documentIconAccessory = [NSTitlebarAccessoryViewController new];
    self.documentIconAccessory.layoutAttribute = NSLayoutAttributeLeading;
    self.documentIconAccessory.view = imageView;
    [self updateDocumentIconPath:nil];
}
- (void)setUpMenus {
    NSMenu *bar = [NSMenu new];
    NSMenu *appMenu = [NSMenu new];
    [bar addItemWithTitle:@"Parallex" action:NULL keyEquivalent:@""].submenu = appMenu;
    [appMenu addItemWithTitle:PXL(@"Parallex 문서 닫기", @"Close Parallex Document") action:@selector(performClose:) keyEquivalent:@"q"];
    if (documentShortcutKey(self.documentFamily)) {
        NSString *shortcuts = [shortcutTitle(self.documentFamily) stringByAppendingString:@"…"];
        [appMenu addItemWithTitle:shortcuts action:@selector(configureShortcuts:) keyEquivalent:@""].target = self;
    }

    NSMenu *file = [[NSMenu alloc] initWithTitle:PXL(@"파일", @"File")];
    [bar addItemWithTitle:file.title action:NULL keyEquivalent:@""].submenu = file;
    [file addItemWithTitle:PXL(@"새 문서", @"New Document") action:@selector(newDocument:) keyEquivalent:@"n"].target = self;

    NSMenu *window = [[NSMenu alloc] initWithTitle:PXL(@"창", @"Window")];
    [bar addItemWithTitle:window.title action:NULL keyEquivalent:@""].submenu = window;
    [window addItemWithTitle:PXL(@"창 닫기", @"Close Window") action:@selector(performClose:) keyEquivalent:@"w"];
    [window addItemWithTitle:PXL(@"최소화", @"Minimize") action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [window addItemWithTitle:PXL(@"Windows 화면 보기", @"Show Windows Desktop") action:@selector(showWindows:) keyEquivalent:@""];

    NSMenu *display = [[NSMenu alloc] initWithTitle:PXL(@"화면", @"Display")];
    [bar addItemWithTitle:display.title action:NULL keyEquivalent:@""].submenu = display;
    NSArray *modes = @[PXL(@"이 디스플레이에서 기본 배율", @"Default Scaling on This Display"),
                       PXL(@"이 디스플레이에서 선명하게", @"Sharper on This Display")];
    for (NSString *title in modes) {
        NSMenuItem *mode = [display addItemWithTitle:title action:@selector(chooseDisplayMode:) keyEquivalent:@""];
        mode.target = self;
        mode.tag = display.numberOfItems - 1;
    }
    [display addItemWithTitle:PXL(@"화면 및 입력 지연 정보", @"Display and Input Latency…")
                       action:@selector(showDisplayInfo:) keyEquivalent:@""].target = self;
    NSApp.mainMenu = bar;
}
- (NSString *)documentIconLabel:(NSString *)resource {
    NSDictionary *labels = @{@"HWP":PXL(@"한글 문서", @"Hangul Document"), @"Word":PXL(@"Word 문서", @"Word Document"), @"Excel":PXL(@"Excel 통합 문서", @"Excel Workbook"),
                             @"PowerPoint":PXL(@"PowerPoint 프레젠테이션", @"PowerPoint Presentation"), @"Viewer":PXL(@"Parallex 문서", @"Parallex Document")};
    return labels[resource];
}
- (NSString *)displayDocumentName {
    if (self.workingName && ![self.workingName isEqual:self.initialWorkName]) return self.workingName;
    if (self.newHangulDocument) return PXL(@"한글 새 문서", @"New Hangul Document");
    return self.documentName ?: PXL(@"Parallex 문서", @"Parallex Document");
}
- (void)languageChanged:(NSNotification *)notification {
    PXReloadLanguage();
    [self setUpMenus];
    self.showWindowsButton.title = PXL(@"Windows 화면 보기", @"Show Windows Desktop");
    if (!self.dialogFrame) self.window.title = [self displayDocumentName];
    NSString *resource = documentIconResource(self.documentFamily, self.initialWorkName, self.documentName);
    self.documentIconAccessory.view.accessibilityLabel = [self documentIconLabel:resource];
    if (self.imageNotice) [self updateCopyNoticeLabel];
    self.saveStatus.nextRead = 0;
    [self.saveStatus refreshForFile:self.workingName ?: self.initialWorkName];
    self.needsLayout = YES;
    self.needsDisplay = YES;
}
- (void)startWithRequest:(NSDictionary *)request {
    self.pending = [NSMutableArray array];
    NSString *name=request[@"title"];
    self.documentFamily=request[@"family"];
    NSString *resource = documentIconResource(self.documentFamily, name, self.documentName);
    [self installDocumentIcon:[NSBundle.mainBundle imageForResource:resource] label:[self documentIconLabel:resource]];
    self.hangulDocument=[self.documentFamily isEqual:@"hwp"];
    self.newHangulDocument = self.hangulDocument && [request[@"launchBlank"] isEqual:@YES];
    self.nativeDocumentWindow = request[@"parentSession"] || self.newHangulDocument;
    self.saveStatus=[[SaveStatus alloc] initWithWindow:self.window
        editID:request[@"editSession"] ?: self.session.lastPathComponent];
    self.childLauncher=[ChildDocumentLauncher new];
    self.childLauncher.parent=self.session;
    [self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    self.initialWorkName=name;
    self.workStem=([name isKindOfClass:NSString.class] ? name : self.documentName).stringByDeletingPathExtension.lowercaseString;
    self.link=[[DirectLink alloc] initWithSession:self.session];
    __weak DocumentView *weakSelf=self;
    self.link.received=^(NSDictionary *header, NSImage *image){ [weakSelf receiveDirect:header image:image]; };
    self.link.disconnected=^{ [weakSelf lostDirectLink]; };
    [self.link start];
    self.window.title = [self displayDocumentName];
    self.window.delegate = self;
    self.window.acceptsMouseMovedEvents = YES;
    self.waitingSince = NSProcessInfo.processInfo.systemUptime;
    self.showWindowsButton = [NSButton buttonWithTitle:PXL(@"Windows 화면 보기", @"Show Windows Desktop") target:self action:@selector(showWindows:)];
    self.showWindowsButton.hidden = YES;
    [self addSubview:self.showWindowsButton];
    self.timer = [NSTimer timerWithTimeInterval:0.075 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
    [self tick:nil];
}

- (void)tick:(NSTimer *)timer {
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (self.saveStatus && now >= self.saveStatus.nextRead) {
        [self.saveStatus refreshForFile:self.workingName ?: self.initialWorkName];
        [self updateDocumentIconPath:self.saveStatus.path];
    }
    if (self.childLauncher && now>=self.nextChildScan) {
        self.nextChildScan=now+0.5;
        [self.childLauncher poll];
    }
    if (!self.direct && (now - self.lastHeartbeat >= 3 || !self.lastHeartbeat)) {
        [NSData.data writeToURL:[self child:@"heartbeat"] atomically:YES];
        // Windows WebDAV can cache a file's last-write time; rotation is visible in a directory listing.
        NSString *name = [NSString stringWithFormat:@"alive-%lld.pulse",(long long)(NSDate.date.timeIntervalSince1970*1000)];
        if ([NSData.data writeToURL:[self child:name] atomically:YES]) {
            if (self.pulseName && ![self.pulseName isEqual:name])
                [NSFileManager.defaultManager removeItemAtURL:[self child:self.pulseName] error:nil];
            self.pulseName = name;
        }
        self.lastHeartbeat = now;
    }
    if (!self.direct) {
        NSURL *frameURL=[self child:@"frame.json"];
        NSDictionary *f=readJSON(frameURL);
        NSDate *modified=nil;
        [frameURL getResourceValue:&modified forKey:NSURLContentModificationDateKey error:nil];
        [self showFrame:f image:nil stale:!modified || modified.timeIntervalSinceNow < -12];
        if (self.awaitingCopy || (self.nativeClipboardPaste && self.pointerClipboardID))
            [self acceptClipboard:readJSON([self child:@"clipboard.json"])];
    }
    [self pollClipboard:now];
    [self flushInput];
    [self publishViewport];
    if (self.waitingToClose && !self.confirmationVisible) {
        if (![self hasOutstandingInput]) [self.window performClose:nil];
        else if (now-self.closeStarted>3) [self deliveryNotice:YES];
    }
    if (self.closeRequest && !self.confirmationVisible && !self.closeDialogSeen && now-self.closeStarted>12)
        [self closeUnavailable];
}
- (void)writeStatus:(NSDictionary *)status {
    NSData *data=[NSJSONSerialization dataWithJSONObject:status options:0 error:nil];
    [data writeToURL:[self child:@"direct-status.json"] atomically:YES];
}
- (void)receiveDirect:(NSDictionary *)header image:(NSImage *)image {
    if ([header[@"type"] isEqual:@"clipboard"]) { [self acceptClipboard:header]; return; }
    if (![header[@"type"] isEqual:@"frame"]) return;
    BOOL first=!self.direct;
    if (first) {
        self.frameSeq=nil;
        self.direct=YES;
        self.publishedViewport=NSZeroSize;
    }
    self.appliedInput=MAX(self.appliedInput,[header[@"applied"] unsignedIntegerValue]);
    [self showFrame:header image:image stale:NO];
    if (first || (image && !self.reportedDirectImage)) {
        self.reportedDirectImage=(image!=nil);
        [self writeStatus:@{@"connected":@YES,@"rendered":@(image!=nil),@"width":@(self.pixels.width),@"height":@(self.pixels.height)}];
    }
    if (self.lastUserInput && self.appliedInput>=self.lastUserInput && image) {
        self.lastFrameLatencyMS=(NSProcessInfo.processInfo.systemUptime-self.sentAt)*1000;
        if (!self.latencySamples) self.latencySamples=[NSMutableArray array];
        if (self.latencySamples.count>=200) [self.latencySamples removeObjectAtIndex:0];
        [self.latencySamples addObject:@(self.lastFrameLatencyMS)];
        self.lastUserInput=0;
    }
    [self publishViewport];
}
- (void)lostDirectLink {
    if (!self.direct) return;
    self.direct=NO; self.reportedDirectImage=NO; self.lastHeartbeat=0; self.frameSeq=nil;
    self.uncertainDelivery |= self.lastSubmittedEvent>self.appliedInput;
    self.lastUserInput=0;
    self.lastSubmittedEvent=0;
    if (self.uncertainDelivery && !self.waitingToClose) [self deliveryNotice:NO];
    [self writeStatus:@{@"connected":@NO,@"rendered":@NO}];
    [self showFrame:nil image:nil stale:YES];
}
- (NSPasteboard *)officePasteboard { return NSPasteboard.generalPasteboard; }
- (NSPasteboard *)viewerCopyPasteboard { return [NSPasteboard pasteboardWithName:@"local.parallex.office.viewer-copy"]; }
// Each document is a separate Mac process. Share the guest copy ID without
// replacing Mac clipboard data while Office renders the selection.
- (void)recordViewerCopy:(NSString *)identifier generation:(NSInteger)generation started:(NSTimeInterval)started
               confirmed:(BOOL)confirmed empty:(BOOL)empty {
    NSString *root=self.session.URLByDeletingLastPathComponent.path;
    if (!root || !childUUID(identifier)) return;
    NSPasteboard *board=self.viewerCopyPasteboard;
    NSDictionary *previous=[board propertyListForType:officeClipboardOrigin];
    if ([previous isKindOfClass:NSDictionary.class]) {
        if ([previous[@"started"] isKindOfClass:NSNumber.class] && [previous[@"started"] doubleValue]>started) return;
        if ([previous[@"id"] isEqual:identifier] && [previous[@"generation"] isEqual:@(generation)] &&
            [previous[@"empty"] isEqual:@YES]) empty=YES;
    }
    NSDictionary *copy=@{@"root":root, @"source":self.session.lastPathComponent, @"id":identifier, @"generation":@(generation),
                         @"started":@(started), @"confirmed":@(confirmed), @"empty":@(empty)};
    if ([copy isEqual:previous]) return;
    NSPasteboardItem *item=[NSPasteboardItem new];
    [item setPropertyList:copy forType:officeClipboardOrigin];
    [board clearContents];
    [board writeObjects:@[item]];
}
- (BOOL)viewerCopySuperseded:(NSString *)identifier started:(NSTimeInterval)started {
    if (!self.nativeClipboardPaste) return NO;
    NSDictionary *other=[self.viewerCopyPasteboard propertyListForType:officeClipboardOrigin];
    return [other isKindOfClass:NSDictionary.class] && ![other[@"id"] isEqual:identifier] &&
        [other[@"started"] isKindOfClass:NSNumber.class] && [other[@"started"] doubleValue]>started;
}
- (NSDictionary *)viewerPasteAtGeneration:(NSInteger)generation emptyPreview:(BOOL)emptyPreview {
    NSDictionary *copy=[self.viewerCopyPasteboard propertyListForType:officeClipboardOrigin];
    if (![copy isKindOfClass:NSDictionary.class] || !childUUID(copy[@"id"]) || !childUUID(copy[@"source"]) ||
        ![copy[@"started"] isKindOfClass:NSNumber.class] ||
        ![copy[@"generation"] isKindOfClass:NSNumber.class] ||
        ![self.session.URLByDeletingLastPathComponent.path isEqual:copy[@"root"]]) return nil;
    BOOL source=[copy[@"source"] isEqual:self.session.lastPathComponent];
    BOOL confirmed=[copy[@"confirmed"] isEqual:@YES];
    NSTimeInterval age=NSProcessInfo.processInfo.systemUptime-[copy[@"started"] doubleValue];
    NSInteger recorded=[copy[@"generation"] integerValue];
    if (generation!=recorded) {
        // SPICE can advertise Excel text and bitmap previews and clear both
        // between ticks or after publishing Office's response. An empty Mac
        // board has no portable fallback. Windows still verifies its current
        // clipboard owner and generation when a peer uses this copy ID.
        NSArray *types=self.officePasteboard.types;
        if (source || generation<recorded || (!confirmed && (age<0 || age>=1)) ||
            (!emptyPreview && (!types || types.count)) || self.officePasteboard.changeCount!=generation) return nil;
    } else {
        // An owner can fill an empty pasteboard without another changeCount bump.
        if ([copy[@"empty"] isEqual:@YES] && self.officePasteboard.types.count && !emptyPreview) return nil;
        // Copy with no selection can leave the old clipboard intact. Within its
        // source window keep normal paste semantics until Windows confirms a copy.
        if (!confirmed && (source || age<0 || age>=5)) return nil;
    }
    return @{@"type":@"paste", @"origin":copy[@"id"], @"copySession":copy[@"source"]};
}
- (BOOL)clipboardViewerActive { return NSApp.active; }
- (NSString *)beginPointerClipboardGesture {
    self.pointerClipboardID=nil;
    self.pointerPlainPreview=nil;
    self.pointerCopyPacket=nil;
    if (!self.officeClipboard || !self.token.length || self.dialogFrame || self.confirmationVisible || self.waitingToClose) return nil;
    self.pointerClipboardID=NSUUID.UUID.UUIDString;
    self.pointerBoardChange=self.officePasteboard.changeCount;
    self.pointerEarlyEmptyChange=self.pointerBoardChange;
    self.pointerCopyDeadline=NSProcessInfo.processInfo.systemUptime+5;
    return self.pointerClipboardID;
}
- (void)hideImageCopyNotice {
    self.imageNotice.hidden=YES;
    self.imageNoticeDeadline=0;
}
- (void)updateCopyNoticeLabel {
    NSTextField *label = (NSTextField *)self.imageNotice.view;
    label.stringValue = PXL(@"그림 복사됨", @"Image Copied");
    label.accessibilityLabel = PXL(@"맥 클립보드에 그림이 복사됨", @"Image copied to the Mac clipboard");
    [label sizeToFit];
    [label setFrameSize:NSMakeSize(label.frame.size.width + 14, label.frame.size.height)];
}
- (void)showImageCopyNotice:(NSTimeInterval)now {
    if (!self.window || self.closing) return;
    if (!self.imageNotice) {
        NSTextField *label=[NSTextField labelWithString:@""];
        label.alignment=NSTextAlignmentCenter;
        label.font=[NSFont systemFontOfSize:NSFont.smallSystemFontSize];
        self.imageNotice=[NSTitlebarAccessoryViewController new];
        self.imageNotice.layoutAttribute=NSLayoutAttributeRight;
        self.imageNotice.view=label;
        [self updateCopyNoticeLabel];
        [self.window addTitlebarAccessoryViewController:self.imageNotice];
    }
    self.imageNotice.hidden=NO;
    self.imageNoticeDeadline=now+2.0;
    if (self.window.keyWindow) NSAccessibilityPostNotificationWithUserInfo(self.window,NSAccessibilityAnnouncementRequestedNotification,
        @{NSAccessibilityAnnouncementKey:self.imageNotice.view.accessibilityLabel,NSAccessibilityPriorityKey:@(NSAccessibilityPriorityMedium)});
}
// The SPICE clipboard bridge can clear the general pasteboard as the same
// Windows copy is being delivered.
static BOOL boardIsEmptyAt(NSPasteboard *board,NSInteger generation) {
    NSArray *types=board.types;
    return types && types.count==0 && board.changeCount==generation;
}
- (BOOL)officeTextPreview { return [self.documentFamily isEqual:@"excel"] || [self.documentFamily isEqual:@"powerpoint"]; }
static BOOL bitmapPreview(NSPasteboard *board,NSInteger generation) {
    NSArray *items=board.pasteboardItems;
    if (items.count!=1) return NO;
    NSArray *types=[items.firstObject types];
    for (NSString *type in types) {
        if (![type isEqual:NSPasteboardTypePNG] && ![type isEqual:NSPasteboardTypeTIFF] && ![type isEqual:@"NeXT TIFF v4.0 pasteboard type"]) return NO;
    }
    return types.count && board.changeCount==generation;
}
static NSInteger observeEarlyClear(NSPasteboard *board,NSInteger base,NSInteger prior,BOOL withinWindow,NSString *__strong *plainPreview) {
    NSInteger current=board.changeCount;
    if (prior<0 || current==base || current==prior) return prior;
    NSArray *types=board.types;
    if (!types || board.changeCount!=current) return prior;
    BOOL early=withinWindow && current>base;
    // Plain text observed during this gesture can authenticate a longer chain
    // once the matching Windows packet arrives. Empty changes alone cannot.
    if (!types.count) return early && (current-base<=3 || (plainPreview && *plainPreview)) ? current : prior;
    if (plainPreview && early) {
        NSString *text=plainClipboardText(board,current);
        if (text) {
            if (*plainPreview && ![*plainPreview isEqual:text]) return -1;
            *plainPreview=text;
            return prior;
        }
    }
    // UTM first advertises the picture, then may replace it with an
    // unreadable representation a few milliseconds later.
    return bitmapPreview(board,current) ? prior : -1;
}
- (BOOL)receiveCopy:(NSString *)identifier packet:(NSData *)inlinePacket boardChange:(NSInteger)originalChange earlyEmpty:(NSInteger)earlyEmpty {
    NSURL *file=clipFile(self.session,@"out",identifier);
    NSData *data=inlinePacket ?: readClipFile(file,clipLimit+13);
    // A WebDAV rename may appear on the Mac as an empty or partly filled
    // destination before the whole Windows packet is visible.
    if (!completeClipboardPacket(data)) return NO;
    NSPasteboard *board=self.officePasteboard;
    BOOL image=((const uint8_t *)data.bytes)[4]==ClipPNG;
    NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
    NSTimeInterval started=[identifier isEqual:self.pointerClipboardID] ? self.pointerCopyDeadline-5 : self.copyTime;
    if ([self viewerCopySuperseded:identifier started:started]) {
        [NSFileManager.defaultManager removeItemAtURL:file error:nil];
        return YES;
    }
    // Excel cells and PowerPoint text also offer a bitmap of the selection.
    // SPICE may clear the Mac pasteboard while translating that preview.
    BOOL preview=image || self.officeTextPreview;
    if (preview && now-started<0.20) return NO;
    NSInteger before=board.changeCount;
    NSString *interim=[identifier isEqual:self.pointerClipboardID] ? self.pointerPlainPreview : self.keyboardPlainPreview;
    BOOL clearedWhileCopying=preview && before==earlyEmpty && before!=originalChange && boardIsEmptyAt(board,before) &&
        (!interim || packetMatchesText(data,interim));
    BOOL plainEcho=!image && (earlyEmpty>=0 || !self.officeTextPreview) && (!interim || packetMatchesText(data,interim)) &&
        before!=originalChange && now-started<1 && samePlainClipboard(data,board,before);
    if (preview && earlyEmpty>=0 && before!=originalChange && !clearedWhileCopying && !plainEcho && now-started<=0.6) return NO;
    if ((before==originalChange || clearedWhileCopying || plainEcho) && publishClipboardPacket(data,board,identifier)) {
        if (self.nativeClipboardPaste)
            [self recordViewerCopy:identifier generation:before started:started confirmed:YES empty:NO];
        self.publishedClipboardPacket=preview ? data : nil;
        self.publishedClipboardID=preview ? identifier : nil;
        self.publishedClipboardChange=board.changeCount;
        self.publishedCopyStarted=started;
        self.clipboardEchoObservedAt=0;
        self.clipboardEchoObservedChange=board.changeCount;
        self.clipboardEchoMatchedText=NO;
        self.clipboardEchoDeadline=now+0.6;
        if (image) [self showImageCopyNotice:now]; else [self hideImageCopyNotice];
        // A newer menu click may already be waiting. Our own prior keyboard
        // copy mustn't prevent that later selection from replacing this one.
        if ([identifier isEqual:self.clipboardRequestID] && self.pointerClipboardID && self.pointerBoardChange==originalChange)
            self.pointerBoardChange=board.changeCount;
    } else if (self.nativeClipboardPaste && (boardIsEmptyAt(board,before) || emptyTextPreview(board,before))) {
        // Keep the authenticated Windows object available to another viewer
        // even when the public projection never stabilizes enough to publish.
        [self recordViewerCopy:identifier generation:before started:started confirmed:YES empty:YES];
    }
    [NSFileManager.defaultManager removeItemAtURL:file error:nil];
    return YES;
}
- (void)settlePublishedClipboard:(NSTimeInterval)now {
    if (!self.publishedClipboardPacket) return;
    NSPasteboard *board=self.officePasteboard;
    NSInteger change=board.changeCount;
    if (now<=self.clipboardEchoDeadline && change==self.publishedClipboardChange) return;
    if (now<=self.clipboardEchoDeadline && change>self.publishedClipboardChange) {
        if ([self viewerCopySuperseded:self.publishedClipboardID started:self.publishedCopyStarted]) {
            self.publishedClipboardPacket=nil;
            return;
        }
        BOOL empty=boardIsEmptyAt(board,change);
        BOOL plain=self.officeTextPreview && samePlainClipboard(self.publishedClipboardPacket,board,change);
        if (self.clipboardEchoObservedChange!=change) {
            self.clipboardEchoObservedChange=change;
            self.clipboardEchoObservedAt=now;
        }
        BOOL knownClear=empty && (change==self.publishedClipboardChange+1 || self.clipboardEchoMatchedText);
        if (self.nativeClipboardPaste && knownClear)
            [self recordViewerCopy:self.publishedClipboardID generation:change started:self.publishedCopyStarted confirmed:YES empty:YES];
        if (plain) self.clipboardEchoMatchedText=YES;
        if (self.clipboardEchoMatchedText && !self.clipboardViewerActive) {
            // Leave another Mac app's clipboard alone. SPICE can still clear
            // several transient representations before the destination pastes.
            if (!self.nativeClipboardPaste || (!plain && !empty && !bitmapPreview(board,change)))
                self.publishedClipboardPacket=nil;
            return;
        }
        if (!plain && !knownClear) {
            // A late matching text preview can be followed by a bitmap and a
            // final clear. Never replace the bitmap while it is on the board.
            if (self.clipboardEchoMatchedText && bitmapPreview(board,change)) return;
            self.publishedClipboardPacket=nil;
            return;
        }
        // Some SPICE copies stop at plain text. Allow time for the bitmap
        // first; promote identical text only while this viewer is active.
        if (now-self.clipboardEchoObservedAt<(plain ? .18 : .04)) return;
        if (publishClipboardPacket(self.publishedClipboardPacket,board,self.publishedClipboardID)) {
            self.publishedClipboardChange=board.changeCount;
            if (((const uint8_t *)self.publishedClipboardPacket.bytes)[4]==ClipPNG) [self showImageCopyNotice:now];
        }
    }
    self.publishedClipboardPacket=nil;
}
- (void)observePendingClipboard:(NSTimeInterval)now {
    if (self.awaitingCopy && self.clipboardRequestID) {
        NSInteger prior=self.copyEarlyEmptyChange;
        self.copyEarlyEmptyChange=observeEarlyClear(self.officePasteboard,self.copyBoardChange,self.copyEarlyEmptyChange,now-self.copyTime<=0.6,self.officeTextPreview ? &_keyboardPlainPreview : NULL);
        if (self.nativeClipboardPaste && self.copyEarlyEmptyChange!=prior && self.copyEarlyEmptyChange>self.copyBoardChange)
            [self recordViewerCopy:self.clipboardRequestID generation:self.copyEarlyEmptyChange started:self.copyTime confirmed:NO empty:YES];
    }
    if (self.pointerClipboardID)
        self.pointerEarlyEmptyChange=observeEarlyClear(self.officePasteboard,self.pointerBoardChange,self.pointerEarlyEmptyChange,
            now<=self.pointerCopyDeadline-4.4,self.officeTextPreview ? &_pointerPlainPreview : NULL);
}
- (void)sampleClipboardPreview:(NSTimer *)timer {
    NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
    BOOL pending=(self.awaitingCopy && self.clipboardRequestID && now-self.copyTime<=.6) ||
        (self.pointerCopyPacket && now<=self.pointerCopyDeadline-4.4);
    if (self.closing || (!pending && (!self.publishedClipboardPacket || now>self.clipboardEchoDeadline))) {
        [timer invalidate];
        self.clipboardPreviewTimer=nil;
        return;
    }
    NSInteger generation=self.officePasteboard.changeCount;
    if (generation==self.clipboardPreviewGeneration) return;
    self.clipboardPreviewGeneration=generation;
    [self observePendingClipboard:now];
    [self settlePublishedClipboard:now];
}
- (void)startClipboardPreviewSampler {
    if (!self.officeTextPreview || self.clipboardPreviewTimer) return;
    // Excel's plain-text preview can last less than one frame of the normal
    // 75 ms viewer poll. Sample changes briefly, without polling shared files.
    self.clipboardPreviewGeneration=self.officePasteboard.changeCount;
    self.clipboardPreviewTimer=[NSTimer timerWithTimeInterval:.012 target:self selector:@selector(sampleClipboardPreview:)
        userInfo:nil repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:self.clipboardPreviewTimer forMode:NSRunLoopCommonModes];
}
- (void)pollClipboard:(NSTimeInterval)now {
    [self settlePublishedClipboard:now];
    if (self.imageNoticeDeadline && (now>self.imageNoticeDeadline || self.officePasteboard.changeCount!=self.publishedClipboardChange))
        [self hideImageCopyNotice];
    [self observePendingClipboard:now];
    if (self.awaitingCopy && (now-self.copyTime>12 ||
            (self.clipboardRequestID && [self receiveCopy:self.clipboardRequestID packet:self.keyboardCopyPacket boardChange:self.copyBoardChange earlyEmpty:self.copyEarlyEmptyChange]))) {
        if (self.clipboardRequestID && now-self.copyTime>12)
            [NSFileManager.defaultManager removeItemAtURL:clipFile(self.session,@"out",self.clipboardRequestID) error:nil];
        self.awaitingCopy=NO;
        self.clipboardRequestID=nil;
        self.keyboardCopyPacket=nil;
        self.keyboardPlainPreview=nil;
    }
    if (self.pointerClipboardID && (now>self.pointerCopyDeadline ||
            [self receiveCopy:self.pointerClipboardID packet:self.pointerCopyPacket boardChange:self.pointerBoardChange earlyEmpty:self.pointerEarlyEmptyChange])) {
        if (now>self.pointerCopyDeadline)
            [NSFileManager.defaultManager removeItemAtURL:clipFile(self.session,@"out",self.pointerClipboardID) error:nil];
        self.pointerClipboardID=nil;
        self.pointerCopyPacket=nil;
        self.pointerPlainPreview=nil;
    }
}
- (void)acceptClipboard:(NSDictionary *)clip {
    if (clip[@"clip"]) {
        BOOL matches=clip[@"gesture"] ? ([self.pointerClipboardID isEqual:clip[@"gesture"]] && [self.pointerClipboardID isEqual:clip[@"clip"]]) :
            (self.awaitingCopy && [self.clipboardRequestID isEqual:clip[@"clip"]]);
        if (matches) {
            if ([clip[@"nativeOnly"] isEqual:@YES]) {
                BOOL pointer=clip[@"gesture"]!=nil;
                [self observePendingClipboard:NSProcessInfo.processInfo.systemUptime];
                NSInteger generation=pointer ? self.pointerBoardChange : self.copyBoardChange;
                NSInteger current=self.officePasteboard.changeCount;
                if (current==generation || boardIsEmptyAt(self.officePasteboard,current) || emptyTextPreview(self.officePasteboard,current))
                    [self recordViewerCopy:clip[@"clip"] generation:current
                                   started:pointer ? self.pointerCopyDeadline-5 : self.copyTime
                                 confirmed:YES empty:current!=generation || self.officePasteboard.types.count==0];
                if (pointer) {
                    self.pointerClipboardID=nil;
                    self.pointerCopyPacket=nil;
                } else {
                    self.awaitingCopy=NO;
                    self.clipboardRequestID=nil;
                    self.keyboardCopyPacket=nil;
                }
                return;
            }
            NSData *packet=clip[@"packet"];
            if ([packet isKindOfClass:NSData.class] && completeClipboardPacket(packet)) {
                if (clip[@"gesture"]) self.pointerCopyPacket=packet;
                else self.keyboardCopyPacket=packet;
                [self startClipboardPreviewSampler];
            }
            [self pollClipboard:NSProcessInfo.processInfo.systemUptime];
        }
        return;
    }
    if (!self.awaitingCopy || self.clipboardRequestID || !clip[@"seq"] || [clip[@"seq"] isEqual:self.clipSeq] ||
        ![clip[@"text"] isKindOfClass:NSString.class]) return;
    NSPasteboard *board=self.officePasteboard;
    if (board.changeCount==self.copyBoardChange) {
        [board clearContents]; [board setString:clip[@"text"] forType:NSPasteboardTypeString];
    }
    self.awaitingCopy=NO;
}
- (int)nativeFocusStatusForPath:(NSString *)relative {
    if (!self.nativeDocumentWindow || !relative.length || ![relative isEqual:self.nativeSharedRelative]) return 0;
    if (self.closing || !self.nativeSharedConfirmedAt ||
        NSProcessInfo.processInfo.systemUptime-self.nativeSharedConfirmedAt>12) return 2;
    return 1;
}
- (void)showFrame:(NSDictionary *)f image:(NSImage *)image stale:(BOOL)stale {
    NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
    if (!stale && f) {
        self.officeClipboard=[f[@"officeClipboard"] isEqual:@YES];
        self.nativeClipboardPaste=[f[@"nativeClipboardPaste"] isEqual:@YES];
    }
    if (!stale && [f[@"documentEnded"] isEqual:@YES] &&
        (self.nativeDocumentWindow || [self.session.lastPathComponent isEqual:f[@"endedSession"]])) {
        [self closeConfirmedDocument];
        return;
    }
    if (!stale && ([self.closeRequest isEqual:f[@"closeRequest"]] || [self.returnedCloseRequest isEqual:f[@"closeRequest"]])) {
        if ([f[@"closeState"] isEqual:@"closed"]) {
            [self closeConfirmedDocument];
            return;
        }
        BOOL returnedToDocument=self.closeDialogSeen && [f[@"closeState"] isEqual:@"sent"] &&
            [f[@"dialog"] isEqual:@NO] && ![f[@"inactive"] boolValue];
        if (([f[@"closeState"] isEqual:@"returned"] || returnedToDocument) && self.closeRequest) {
            // The user can edit again after Cancel. Slow saves may still finish
            // closing after the dialog disappears, so remember this acknowledgement.
            self.returnedCloseRequest=self.closeRequest;
            self.closeRequest=nil;
            self.closeDialogSeen=NO;
        } else if ([f[@"closeState"] isEqual:@"rejected"] && self.closeRequest) {
            self.closeRequest=nil;
            [self closeUnavailable];
        } else if ([f[@"dialog"] boolValue]) {
            self.closeDialogSeen=YES;
        }
    }
    NSString *working=f[@"workingName"];
    if (self.nativeDocumentWindow && (stale || [f[@"inactive"] boolValue])) self.nativeSharedConfirmedAt=0;
    if (self.nativeDocumentWindow && !stale && ![f[@"inactive"] boolValue] && f[@"nativeSharedPath"]) {
        self.nativeSharedConfirmedAt=now;
        NSString *path=[f[@"nativeSharedPath"] isKindOfClass:NSString.class] ? f[@"nativeSharedPath"] : nil;
        if (path.length==0 || path.length>32768 || path.isAbsolutePath || [path containsString:@"\\"] ||
            [path.pathComponents containsObject:@".."] || [path.pathComponents containsObject:@"."]) path=nil;
        if (![self.nativeSharedRelative isEqual:path] && (path || self.nativeSharedRelative)) {
            NSURL *marker=[self child:@"native-shared.json"];
            if (path) {
                NSData *data=[NSJSONSerialization dataWithJSONObject:@{@"path":path} options:0 error:nil];
                if (![data writeToURL:marker atomically:YES]) path=nil;
            } else [NSFileManager.defaultManager removeItemAtURL:marker error:nil];
            self.nativeSharedRelative=path;
        }
    }
    if (!stale && [working isKindOfClass:NSString.class] && working.length && [working isEqual:working.lastPathComponent] &&
        ![self.workingName isEqual:working]) {
        self.workingName=working;
        self.workStem=working.stringByDeletingPathExtension.lowercaseString;
        [working writeToURL:[self child:@"working-name"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
    NSDictionary *caret=[f[@"caret"] isKindOfClass:NSDictionary.class] ? f[@"caret"] : nil;
    BOOL freshCaret=!stale && ![f[@"inactive"] boolValue] && [caret[@"x"] isKindOfClass:NSNumber.class] &&
        [caret[@"y"] isKindOfClass:NSNumber.class];
    NSPoint pos=freshCaret ? NSMakePoint([caret[@"x"] doubleValue],[caret[@"y"] doubleValue]) : NSZeroPoint;
    if (self.hasGuestCaret!=freshCaret || !NSEqualPoints(self.guestCaret,pos)) {
        self.hasGuestCaret=freshCaret; self.guestCaret=pos;
        [self.inputContext invalidateCharacterCoordinates];
        if (self.hasMarkedText) self.needsDisplay=YES;
    }
    NSDictionary *ack = [f[@"viewport"] isKindOfClass:NSDictionary.class] ? f[@"viewport"] : nil;
    self.acknowledgedViewport=ack;
    NSDictionary *area=[f[@"workArea"] isKindOfClass:NSDictionary.class] ? f[@"workArea"] : nil;
    self.guestWorkArea=NSMakeSize([area[@"width"] integerValue],[area[@"height"] integerValue]);
    self.guestSupportsScale=area!=nil || (ack[@"scale100"]!=nil && ack[@"lossless"]!=nil);
    if (stale || [f[@"inactive"] boolValue]) {
        if (self.frameImage) self.waitingSince = now;
        self.frameImage = nil;
        self.frameSeq = nil;
        self.token = nil;
        self.dialogFrame = NO;
        self.resizableFrame = NO;
        self.publishedViewport = NSZeroSize;
        [self.pending removeAllObjects];
        self.marked = nil;
        if (!self.clipboardRequestID) self.awaitingCopy=NO;
        NSString *launchError=f[@"launchError"];
        self.guestLaunchMessage = !stale && [launchError isKindOfClass:NSString.class] && launchError.length<=300 ? launchError : nil;
        self.showWindowsButton.hidden = now-self.waitingSince<=10;
        self.needsDisplay = YES;
    } else if ([f[@"seq"] isKindOfClass:NSNumber.class] &&
               (![self.frameSeq isEqual:f[@"seq"]] || ![self.token isEqual:f[@"window"]])) {
        NSString *name = f[@"image"];
        NSInteger w = [f[@"width"] integerValue], h = [f[@"height"] integerValue];
        if ((image || (!self.direct && [name isKindOfClass:NSString.class] && [name isEqual:name.lastPathComponent] && ([name.pathExtension.lowercaseString isEqual:@"jpg"] || [name.pathExtension.lowercaseString isEqual:@"png"]))) &&
            [f[@"window"] isKindOfClass:NSString.class] && w > 0 && h > 0 && w <= 16384 && h <= 16384) {
            NSImage *im = image ?: [[NSImage alloc] initWithContentsOfURL:[self child:name]];
            if (im.valid) {
                self.frameImage = im;
                self.pixels = NSMakeSize(w,h);
                self.frameSeq = f[@"seq"];
                self.token = f[@"window"];
                self.showWindowsButton.hidden = YES;
                NSString *title = f[@"title"];
                if (![title isKindOfClass:NSString.class]) title = @"";
                NSString *stem = self.workStem;
                BOOL dialog = f[@"dialog"] ? [f[@"dialog"] boolValue] :
                    (title.length && stem.length && ![title.lowercaseString hasPrefix:stem.lowercaseString]);
                self.window.title = dialog && title.length ? title : [self displayDocumentName];
                NSDictionary *base = [f[@"baseRect"] isKindOfClass:NSDictionary.class] ? f[@"baseRect"] : nil;
                NSRect rect = NSMakeRect([base[@"x"] integerValue], [base[@"y"] integerValue],
                                         [base[@"width"] integerValue], [base[@"height"] integerValue]);
                self.baseRect = !NSIsEmptyRect(rect) && NSContainsRect(NSMakeRect(0,0,w,h),rect) ? rect : NSZeroRect;
                self.dialogFrame = dialog;
                self.resizableFrame = [f[@"resizable"] boolValue] && !dialog;
                self.guestDpi = [f[@"dpi"] doubleValue];
                self.needsDisplay = YES;
            }
        }
    }
}
- (void)publishViewport {
    if (!self.resizableFrame || !self.token || self.window.miniaturized) return;
    NSSize size = NSMakeSize(round(NSWidth(self.bounds)), round(NSHeight(self.bounds)));
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (size.width < 1 || size.height < 1 || now < self.nextViewportWrite) return;
    NSInteger scale = self.sharpDisplay ? (NSInteger)lround(MAX(1,self.window.backingScaleFactor)*100) : 0;
    if (scale==self.requestedDisplayScale && NSEqualSizes(size, self.publishedViewport) &&
        (viewportMatches(self.acknowledgedViewport,size,scale,self.sharpDisplay) || now < self.viewportRetry)) return;
    // AppKit points stay stable when moving between Retina and non-Retina displays.
    // The guest converts them to pixels at the document window's own Windows DPI.
    NSDictionary *viewport = @{@"session": self.session.lastPathComponent,
                               @"width": @(size.width), @"height": @(size.height), @"scale100":@(scale), @"lossless":@(self.sharpDisplay)};
    if ([self sendPacket:@{@"viewport":viewport}]) {
        self.publishedViewport = size; self.requestedDisplayScale=scale;
        self.nextViewportWrite = now + 0.15;
        self.viewportRetry = now + 2;
    } else {
        self.nextViewportWrite = now + 1;
    }
}
- (BOOL)sharpDisplay {
    return preferSharpCapture(self.displayPreference,self.window.backingScaleFactor,self.direct,self.guestSupportsScale);
}
- (void)loadDisplayPreference {
    NSString *key=displayPreferenceKey(self.window.screen);
    self.displayPreference=key ? [NSUserDefaults.standardUserDefaults objectForKey:key] : nil;
    self.publishedViewport=NSZeroSize;
    [self publishViewport];
}
- (void)windowDidChangeScreen:(NSNotification *)note { [self loadDisplayPreference]; }
- (void)windowDidChangeBackingProperties:(NSNotification *)note { [self loadDisplayPreference]; }
- (void)chooseDisplayMode:(NSMenuItem *)item {
    NSString *key=displayPreferenceKey(self.window.screen);
    if (!key) return;
    [NSUserDefaults.standardUserDefaults setBool:(item.tag==1) forKey:key];
    [self loadDisplayPreference];
}
- (void)showDisplayInfo:(id)sender {
    NSArray *sorted=[self.latencySamples sortedArrayUsingSelector:@selector(compare:)];
    NSString *timing=sorted.count ? [NSString stringWithFormat:PXL(@"최근 %lu회 입력 후 변경 화면 수신까지 중앙값 %lu ms · 95백분위 %lu ms", @"Input to updated frame, last %lu events: median %lu ms · 95th percentile %lu ms"),
        (unsigned long)sorted.count,(unsigned long)latencyPercentile(sorted,.5),(unsigned long)latencyPercentile(sorted,.95)] : PXL(@"키보드나 마우스로 편집하면 직접 연결 지연을 측정합니다.", @"Type or click in the document to measure direct connection latency.");
    NSAlert *alert=[NSAlert new]; alert.messageText=PXL(@"문서 화면 정보", @"Document Display Information");
    NSMutableArray<NSString *> *details=[NSMutableArray array];
    if (self.resizableFrame && self.publishedViewport.width>0 && self.guestDpi>0) {
        CGFloat scale=self.requestedDisplayScale>0 ? self.requestedDisplayScale/100.0 : self.guestDpi/96.0;
        NSSize target=NSMakeSize(round(self.publishedViewport.width*scale),round(self.publishedViewport.height*scale));
        [details addObject:[NSString stringWithFormat:PXL(@"요청한 문서 창 %.0f × %.0f px", @"Requested document window %.0f × %.0f px"),target.width,target.height]];
        if (self.guestWorkArea.width>0 && self.guestWorkArea.height>0) {
            [details addObject:[NSString stringWithFormat:PXL(@"Windows 작업 영역 %.0f × %.0f px", @"Windows work area %.0f × %.0f px"),self.guestWorkArea.width,self.guestWorkArea.height]];
            if (target.width>self.guestWorkArea.width || target.height>self.guestWorkArea.height)
                [details addObject:PXL(@"Windows 설정 → 시스템 → 디스플레이에서 디스플레이 해상도를 높이세요. UTM에서 자동 해상도를 사용한다면 UTM의 Windows 화면 창을 더 크게 열어 보세요.", @"Increase the display resolution in Windows Settings → System → Display. If UTM uses Auto Resolution, enlarge the UTM window showing Windows.")];
        }
    }
    [details addObject:timing];
    alert.informativeText=[NSString stringWithFormat:PXL(@"%@ · 맥 %.1f× · Windows 화면 %.0f × %.0f px\n%@ · %@\n%@", @"%@ · Mac %.1f× · Windows %.0f × %.0f px\n%@ · %@\n%@"),
        self.window.screen.localizedName ?: PXL(@"디스플레이", @"Display"),self.window.backingScaleFactor,self.pixels.width,self.pixels.height,
        self.direct ? PXL(@"VM 직접 연결", @"Direct VM connection") : PXL(@"공유 폴더 연결", @"Shared folder connection"),self.sharpDisplay ? PXL(@"선명하게", @"Sharper") : PXL(@"기본 배율", @"Default scaling"),[details componentsJoinedByString:@"\n"]];
    [alert addButtonWithTitle:PXL(@"확인", @"OK")];
    [alert beginSheetModalForWindow:self.window completionHandler:nil];
}
- (void)windowDidEndLiveResize:(NSNotification *)notification {
    self.nextViewportWrite = 0;
    [self publishViewport];
}
- (void)layout {
    [super layout];
    [self.showWindowsButton sizeToFit];
    NSSize size = self.showWindowsButton.frame.size;
    self.showWindowsButton.frame = NSMakeRect(NSMidX(self.bounds)-size.width/2,NSMidY(self.bounds)+20,size.width,size.height);
}
- (void)showWindows:(id)sender {
    NSURL *resources=NSBundle.mainBundle.bundleURL.URLByDeletingLastPathComponent;
    NSTask *show=[NSTask new];
    show.executableURL=[NSURL fileURLWithPath:@"/usr/bin/osascript"];
    show.arguments=@[[resources URLByAppendingPathComponent:@"home-action.applescript"].path,
                     resources.path, @"show-windows"];
    [show launchAndReturnError:nil];
}

- (NSRect)imageRect {
    NSRect b = self.bounds;
    if (!self.frameImage || self.pixels.width <= 0 || self.pixels.height <= 0) return NSZeroRect;
    double scale = MIN(NSWidth(b)/self.pixels.width, NSHeight(b)/self.pixels.height);
    BOOL knownBase = !NSIsEmptyRect(self.baseRect);
    if ((knownBase ? self.dialogFrame : !self.resizableFrame) && self.guestDpi >= 48)
        scale = MIN(scale, 96.0/self.guestDpi);
    NSSize s = NSMakeSize(self.pixels.width*scale, self.pixels.height*scale);
    NSRect base = knownBase ? self.baseRect : NSMakeRect(0,0,self.pixels.width,self.pixels.height);
    // Keep the parent centered as menus expand, moving only enough to fit the full menu.
    CGFloat x = MAX(NSMinX(b), MIN(NSMaxX(b)-s.width, NSMidX(b)-NSMidX(base)*scale));
    CGFloat y = MAX(NSMinY(b), MIN(NSMaxY(b)-s.height, NSMidY(b)-NSMidY(base)*scale));
    return NSMakeRect(x,y,s.width,s.height);
}
- (NSDictionary *)labelStyle {
    return @{ NSFontAttributeName:[NSFont systemFontOfSize:15], NSForegroundColorAttributeName:NSColor.labelColor };
}
- (NSString *)waitingStatus {
    if (self.guestLaunchMessage.length) return localizedGuestLaunchMessage(self.guestLaunchMessage);
    if (NSProcessInfo.processInfo.systemUptime - self.waitingSince > 10)
        return PXL(@"Windows 로그인과 문서 창 도우미 설치를 확인해 주세요.", @"Sign in to Windows and check that the document helper is installed.");
    return PXL(@"Windows에서 문서 창을 기다리는 중…", @"Waiting for the Windows document window…");
}
- (void)drawRect:(NSRect)dirty {
    [NSColor.windowBackgroundColor setFill]; NSRectFill(dirty);
    if (self.frameImage) {
        [self.frameImage drawInRect:self.imageRect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
                           fraction:1 respectFlipped:YES hints:nil];
    } else {
        NSString *status = [self waitingStatus];
        CGFloat width = MAX(1, NSWidth(self.bounds) - 32);
        NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
        paragraph.alignment = NSTextAlignmentCenter;
        paragraph.lineBreakMode = NSLineBreakByWordWrapping;
        NSMutableDictionary *style = [self.labelStyle mutableCopy];
        style[NSParagraphStyleAttributeName] = paragraph;
        NSStringDrawingOptions options = NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading;
        NSRect measured = [status boundingRectWithSize:NSMakeSize(width, CGFLOAT_MAX)
                                               options:options attributes:style context:nil];
        CGFloat height = ceil(NSHeight(measured));
        CGFloat y = NSMidY(self.bounds) - (self.showWindowsButton.hidden ? height/2 : height - 7);
        [status drawWithRect:NSMakeRect(16, y, width, height) options:options attributes:style context:nil];
    }
    if (self.hasMarkedText) {
        NSString *text = self.marked;
        NSSize s = [text sizeWithAttributes:self.labelStyle];
        NSPoint p = [self compositionPoint];
        NSRect bubble = NSMakeRect(p.x,p.y,s.width+12,s.height+6);
        [NSColor.controlBackgroundColor setFill]; NSRectFill(bubble);
        [NSColor.keyboardFocusIndicatorColor setStroke]; NSFrameRect(bubble);
        [text drawAtPoint:NSMakePoint(p.x+6,p.y+3) withAttributes:self.labelStyle];
    }
}

- (void)queueEvents:(NSArray *)events {
    if (self.waitingToClose || !self.token.length || !events.count) return;
    if (![self.pendingToken isEqual:self.token]) [self.pending removeAllObjects];
    self.pendingToken = self.token;
    [self.pending addObjectsFromArray:events];
    BOOL motion=events.count==1 && [events[0][@"action"] isEqual:@"move"];
    if (!motion) { [self flushInput]; return; }
    if (!self.flushScheduled) {
        self.flushScheduled=YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,16*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            self.flushScheduled=NO;
            [self flushInput];
        });
    }
}
- (BOOL)sendPacket:(NSDictionary *)packet {
    self.inputSequence = MAX(self.inputSequence + 1, (NSUInteger)(NSDate.date.timeIntervalSince1970 * 1000000));
    if (self.link.authenticated) {
        NSMutableDictionary *message=[packet mutableCopy];
        message[@"type"]=@"input"; message[@"inputSeq"]=@(self.inputSequence);
        if (![self.link send:message]) return NO;
        if (message[@"events"]) {
            self.lastSubmittedEvent=self.inputSequence; self.lastUserInput=self.inputSequence; self.sentAt=NSProcessInfo.processInfo.systemUptime;
        }
        return YES;
    }
    NSString *name = [NSString stringWithFormat:@"input/%020llu.json",(unsigned long long)self.inputSequence];
    NSData *data = [NSJSONSerialization dataWithJSONObject:packet options:0 error:nil];
    NSError *error = nil;
    NSURL *file=[self child:name];
    if ([data writeToURL:file options:NSDataWritingAtomic error:&error]) {
        if (packet[@"events"]) self.lastFallbackEvent=file;
        return YES;
    }
    NSLog(@"Could not queue document input: %@", error.localizedDescription);
    return NO;
}
- (void)flushInput {
    if (!self.pending.count) return;
    if ([self.pendingToken isEqual:self.token]) {
        NSDictionary *packet = @{@"events":[self.pending copy], @"window":self.token};
        if (![self sendPacket:packet]) {
            self.window.title = PXL(@"문서 입력을 전달할 수 없어요", @"Couldn’t send input to the document");
        }
    }
    [self.pending removeAllObjects];
}

- (NSPoint)pointForEvent:(NSEvent *)event clamp:(BOOL)clamp valid:(BOOL *)valid {
    return [self guestPoint:event.locationInWindow clamp:clamp valid:valid];
}
- (NSPoint)guestPoint:(NSPoint)location clamp:(BOOL)clamp valid:(BOOL *)valid {
    NSPoint p = [self convertPoint:location fromView:nil];
    NSRect rect = self.imageRect;
    *valid = NSWidth(rect) > 0 && NSHeight(rect) > 0 && (clamp || NSPointInRect(p,rect));
    if (!*valid) return NSZeroPoint;
    self.cursor = p;
    return NSMakePoint(MAX(0,MIN(self.pixels.width-1, floor((p.x-rect.origin.x)*self.pixels.width/NSWidth(rect)))),
                       MAX(0,MIN(self.pixels.height-1,floor((p.y-rect.origin.y)*self.pixels.height/NSHeight(rect)))));
}
- (void)mouse:(NSEvent *)e action:(NSString *)action button:(NSString *)button {
    BOOL valid; NSPoint p = [self pointForEvent:e clamp:([action isEqual:@"up"] || e.type==NSEventTypeLeftMouseDragged || e.type==NSEventTypeRightMouseDragged) valid:&valid];
    if (!valid) return;
    BOOL shift = [button isEqual:@"left"] && e.type!=NSEventTypeMouseMoved && (e.modifierFlags & NSEventModifierFlagShift);
    NSMutableDictionary *event = [@{@"type":@"mouse",@"action":action,@"button":button,@"x":@(p.x),@"y":@(p.y),@"shift":@(shift)} mutableCopy];
    if ([button isEqual:@"left"]) {
        if ([action isEqual:@"down"]) {
            event[@"clip"]=[self beginPointerClipboardGesture];
            if (event[@"clip"] && self.direct) event[@"directClip"]=@YES;
        }
        else if ([action isEqual:@"up"]) event[@"clip"]=self.pointerClipboardID;
    }
    if ([action isEqual:@"move"] && [self.pending.lastObject[@"action"] isEqual:@"move"]) [self.pending removeLastObject];
    [self queueEvents:@[event]];
}
- (void)mouseDown:(NSEvent *)e {
    [self focusForPointerEvent];
    self.controlClick = (e.modifierFlags & NSEventModifierFlagControl) != 0;
    [self mouse:e action:@"down" button:self.controlClick ? @"right" : @"left"];
}
- (void)mouseUp:(NSEvent *)e {
    [self mouse:e action:@"up" button:self.controlClick ? @"right" : @"left"];
    self.controlClick = NO;
}
- (void)mouseMoved:(NSEvent *)e { [self mouse:e action:@"move" button:@"left"]; }
- (void)mouseDragged:(NSEvent *)e { [self mouse:e action:@"move" button:self.controlClick ? @"right" : @"left"]; }
- (void)rightMouseDown:(NSEvent *)e {
    [self focusForPointerEvent];
    [self mouse:e action:@"down" button:@"right"];
}
- (void)rightMouseUp:(NSEvent *)e { [self mouse:e action:@"up" button:@"right"]; }
- (void)rightMouseDragged:(NSEvent *)e { [self mouse:e action:@"move" button:@"right"]; }
- (void)scrollWheel:(NSEvent *)e {
    BOOL valid; NSPoint p = [self pointForEvent:e clamp:NO valid:&valid];
    if (!valid) return;
    CGFloat scale=e.hasPreciseScrollingDeltas ? 3 : 120;
    NSInteger dy=lround(e.scrollingDeltaY*scale);
    NSInteger dx=-lround(e.scrollingDeltaX*scale);
    if (dx) [self queueEvents:@[@{@"type":@"hscroll",@"delta":@(dx),@"x":@(p.x),@"y":@(p.y)}]];
    if (dy) [self queueEvents:@[@{@"type":@"scroll",@"delta":@(dy),@"x":@(p.x),@"y":@(p.y)}]];
}

- (void)magnifyWithEvent:(NSEvent *)e {
    if (self.dialogFrame || !self.token) return;
    if (e.phase==NSEventPhaseBegan) self.pinchRemainder=0;
    if (e.phase!=NSEventPhaseCancelled && isfinite(e.magnification)) {
        self.pinchRemainder+=log1p(MAX(-0.9,e.magnification));
        NSInteger steps=MAX(-5,MIN(5,(NSInteger)(self.pinchRemainder/log(1.15))));
        self.pinchRemainder-=steps*log(1.15);
        if (self.hangulDocument) {
            for (NSInteger i=0;i<labs(steps);i++)
                [self sendVK:steps>0 ? 107 : 109 flags:NSEventModifierFlagShift]; // Hancom: Shift + numeric keypad +/−
        } else if (steps) {
            BOOL valid;
            NSPoint p=[self pointForEvent:e clamp:NO valid:&valid];
            if (valid) [self queueEvents:@[@{@"type":@"zoom",@"delta":@(120*steps),@"x":@(p.x),@"y":@(p.y)}]];
        }
    }
    if (e.phase==NSEventPhaseEnded || e.phase==NSEventPhaseCancelled) self.pinchRemainder=0;
}

- (void)sendVK:(NSInteger)vk flags:(NSEventModifierFlags)flags {
    NSMutableArray *events = [NSMutableArray array];
    NSMutableArray *modifiers = [NSMutableArray array];
    if (flags & (NSEventModifierFlagCommand|NSEventModifierFlagControl)) [modifiers addObject:@17];
    if (flags & NSEventModifierFlagOption) [modifiers addObject:@18];
    if (flags & NSEventModifierFlagShift) [modifiers addObject:@16];
    for (NSNumber *k in modifiers) [events addObject:keyEvent(k.integerValue,YES)];
    [events addObject:keyEvent(vk,YES)]; [events addObject:keyEvent(vk,NO)];
    for (NSNumber *k in modifiers.reverseObjectEnumerator) [events addObject:keyEvent(k.integerValue,NO)];
    [self queueEvents:events];
}
- (NSInteger)specialVK:(unsigned short)key {
    switch (key) {
        case 36: case 76: return 13; case 48:return 9; case 51:return 8;
        case 53:return 27; case 115:return 36; case 116:return 33;
        case 117:return 46; case 119:return 35; case 121:return 34;
        case 123:return 37; case 124:return 39; case 125:return 40; case 126:return 38;
        case 122:return 112; case 120:return 113; case 99:return 114; case 118:return 115;
        case 96:return 116; case 97:return 117; case 98:return 118; case 100:return 119;
        case 101:return 120; case 109:return 121; case 103:return 122; case 111:return 123;
        default:return 0;
    }
}
- (void)paste:(id)sender {
    NSPasteboard *board=self.officePasteboard;
    if (self.officeClipboard && !self.dialogFrame) {
        if (!self.token || self.waitingToClose || self.confirmationVisible) return;
        // Read one stable generation. SPICE can replace a preview during a
        // pasteboard read, so retry only before dispatching any guest input.
        for (int attempt=0; attempt<3; attempt++) {
            NSInteger generation=board.changeCount;
            NSDictionary *native=self.nativeClipboardPaste ? [self viewerPasteAtGeneration:generation emptyPreview:NO] : nil;
            if (!native) {
                NSString *origin=[board stringForType:officeClipboardOrigin];
                NSData *packet=packetFromPasteboard(board,[self.documentFamily isEqual:@"excel"]);
                if (board.changeCount!=generation) continue;
                if ([self pastePacket:packet dropAt:nil origin:origin]) return;
                if (!packet && !origin && self.nativeClipboardPaste && emptyTextPreview(board,generation))
                    native=[self viewerPasteAtGeneration:generation emptyPreview:YES];
                else if (self.nativeClipboardPaste && childUUID(origin))
                    native=@{@"type":@"paste", @"origin":origin};
            }
            if (board.changeCount!=generation) continue;
            if (native) {
                [self queueEvents:@[native]];
                return;
            }
            break;
        }
        NSBeep();
        return;
    }
    NSString *text = [board stringForType:NSPasteboardTypeString];
    if (text.length) [self insertText:text replacementRange:NSMakeRange(NSNotFound,0)];
}
- (BOOL)pastePacket:(NSData *)packet dropAt:(NSValue *)point origin:(NSString *)origin {
    if (!packet || !self.token || self.waitingToClose || self.confirmationVisible) return NO;
    NSString *identifier=NSUUID.UUID.UUIDString;
    NSURL *file=clipFile(self.session,@"in",identifier);
    if (![packet writeToURL:file options:NSDataWritingAtomic error:nil]) return NO;
    NSMutableDictionary *event=[@{@"type":point ? @"dropImage" : @"paste",@"clip":identifier} mutableCopy];
    if (childUUID(origin)) event[@"origin"]=origin;
    if (point) { event[@"x"]=@((NSInteger)point.pointValue.x); event[@"y"]=@((NSInteger)point.pointValue.y); }
    [self queueEvents:@[event]];
    // A stale frame can legitimately reject this event before opening its file.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,90*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        [NSFileManager.defaultManager removeItemAtURL:file error:nil];
    });
    return YES;
}
- (NSURL *)droppedPNG:(id<NSDraggingInfo>)sender {
    if (!self.officeClipboard || !self.token || self.dialogFrame || self.confirmationVisible) return nil;
    NSArray *urls=[sender.draggingPasteboard readObjectsForClasses:@[NSURL.class]
        options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    NSURL *url=urls.count==1 ? urls.firstObject : nil;
    return [url.pathExtension.lowercaseString isEqual:@"png"] ? url : nil;
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender { return [self draggingUpdated:sender]; }
- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
    BOOL valid; [self guestPoint:sender.draggingLocation clamp:NO valid:&valid];
    return valid && [self droppedPNG:sender] ? NSDragOperationCopy : NSDragOperationNone;
}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSURL *url=[self droppedPNG:sender];
    BOOL valid; NSPoint point=[self guestPoint:sender.draggingLocation clamp:NO valid:&valid];
    if (!url || !valid) return NO;
    NSData *png=readClipFile(url,clipLimit);
    if (!validClipPNG(png)) return NO;
    [self commitMarkedText];
    return [self pastePacket:makeClipboardPacket(ClipPNG,nil,png) dropAt:[NSValue valueWithPoint:point] origin:nil];
}
- (void)copy:(id)sender {
    self.pointerClipboardID=nil;
    self.pointerPlainPreview=nil;
    self.pointerCopyPacket=nil;
    self.keyboardCopyPacket=nil;
    self.publishedClipboardPacket=nil;
    [self hideImageCopyNotice];
    self.clipSeq = self.direct ? nil : readJSON([self child:@"clipboard.json"])[@"seq"];
    self.copyBoardChange=self.officePasteboard.changeCount;
    self.copyEarlyEmptyChange=self.copyBoardChange;
    self.keyboardPlainPreview=nil;
    self.clipboardRequestID=self.officeClipboard ? NSUUID.UUID.UUIDString : nil;
    self.copyTime = NSProcessInfo.processInfo.systemUptime;
    self.awaitingCopy = YES;
    if (self.nativeClipboardPaste && self.token && !self.dialogFrame && !self.confirmationVisible && !self.waitingToClose)
        [self recordViewerCopy:self.clipboardRequestID generation:self.copyBoardChange started:self.copyTime
                     confirmed:NO empty:self.officePasteboard.types.count==0];
    if (self.clipboardRequestID) [self startClipboardPreviewSampler];
    NSMutableDictionary *event=[@{@"type":@"copy"} mutableCopy];
    event[@"clip"]=self.clipboardRequestID;
    if (self.clipboardRequestID && self.direct) event[@"directClip"]=@YES;
    [self queueEvents:@[event]];
}
- (void)configureShortcuts:(id)sender { editDocumentShortcuts(self.window,self.documentFamily); }
- (void)openOfficeDraft {
    NSURL *viewer=NSBundle.mainBundle.bundleURL;
    NSURL *launcher=viewer.URLByDeletingLastPathComponent.URLByDeletingLastPathComponent.URLByDeletingLastPathComponent;
    NSURL *route=[NSURL URLWithString:[@"parallex://app/" stringByAppendingString:self.documentFamily]];
    [NSWorkspace.sharedWorkspace openURLs:@[route] withApplicationAtURL:launcher
        configuration:NSWorkspaceOpenConfiguration.configuration completionHandler:^(NSRunningApplication *application __unused,NSError *error) {
            if (error) dispatch_async(dispatch_get_main_queue(),^{
                NSAlert *alert=[NSAlert new];
                alert.informativeText = error.localizedDescription;
                alert.messageText=PXL(@"맥에 새 문서를 만들 수 없어요", @"Couldn’t create a document on your Mac");
                [alert addButtonWithTitle:PXL(@"확인", @"OK")];
                [alert beginSheetModalForWindow:self.window completionHandler:nil];
            });
        }];
}
- (void)newDocument:(id)sender {
    if (self.dialogFrame || !self.token || self.confirmationVisible || self.closeRequest) return;
    [self commitMarkedText];
    if (self.hangulDocument) [self sendVK:'N' flags:NSEventModifierFlagOption];
    else if (documentShortcutKey(self.documentFamily)) [self openOfficeDraft];
}
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item.action==@selector(chooseDisplayMode:)) {
        item.state=((item.tag==1)==self.sharpDisplay) ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    if (item.action==@selector(newDocument:))
        return self.token && !self.dialogFrame && !self.confirmationVisible && !self.closeRequest;
    return YES;
}
- (BOOL)shortcut:(NSEvent *)e {
    NSEventModifierFlags f = e.modifierFlags;
    if (!(f & (NSEventModifierFlagCommand|NSEventModifierFlagControl))) return NO;
    // Character-independent hardware positions keep Command-S working with a Korean layout.
    NSDictionary *letters = @{@0:@65,@1:@83,@2:@68,@3:@70,@4:@72,@5:@71,@6:@90,@7:@88,
        @8:@67,@9:@86,@11:@66,@12:@81,@13:@87,@14:@69,@15:@82,@16:@89,@17:@84,
        @31:@79,@32:@85,@34:@73,@35:@80,@37:@76,@38:@74,@40:@75,@45:@78,@46:@77};
    NSInteger vk = [letters[@(e.keyCode)] integerValue];
    if (!vk) vk = [self specialVK:e.keyCode];
    if (!vk) return NO;
    NSEventModifierFlags commandMods=f & (NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagShift|NSEventModifierFlagOption);
    NSString *settingsKey=documentShortcutKey(self.documentFamily);
    if (settingsKey) {
        NSString *chord=hwpMacChord(vk,commandMods);
        NSString *target=chord ? [NSUserDefaults.standardUserDefaults dictionaryForKey:settingsKey][chord] : nil;
        NSDictionary *custom=[target isKindOfClass:NSString.class] ? hwpChord(target,NO) : nil;
        if (custom) {
            [self commitMarkedText];
            [self sendVK:[custom[@"vk"] integerValue] flags:[custom[@"flags"] unsignedIntegerValue]];
            return YES;
        }
    }
    if (vk=='N' && commandMods==NSEventModifierFlagCommand) {
        [self newDocument:nil];
        return YES;
    }
    if (vk=='W' && commandMods==NSEventModifierFlagCommand && self.window) {
        [self.window performClose:nil];
        return YES;
    }
    if (f & NSEventModifierFlagCommand && (vk=='Q' || vk=='W' || vk=='H' || vk=='M')) return NO;
    [self commitMarkedText];
    NSEventModifierFlags shortcuts = f & (NSEventModifierFlagCommand|NSEventModifierFlagShift|NSEventModifierFlagControl|NSEventModifierFlagOption);
    if (vk=='S' && !self.dialogFrame) self.saveStatus.saveRequested=NSProcessInfo.processInfo.systemUptime;
    if (vk=='S' && shortcuts==(NSEventModifierFlagCommand|NSEventModifierFlagShift) && !self.dialogFrame) {
        if (self.hangulDocument) [self sendVK:'V' flags:NSEventModifierFlagOption];
        else [self sendVK:123 flags:0]; // Office uses F12 for Save As.
    } else if (vk=='V') [self paste:nil];
    else if (vk=='C') [self copy:nil];
    else [self sendVK:vk flags:f];
    return YES;
}
- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if (event.type==NSEventTypeKeyDown && [self shortcut:event]) return YES;
    return [super performKeyEquivalent:event];
}
- (void)keyDown:(NSEvent *)e {
    if ([self shortcut:e]) return;
    NSInteger vk = [self specialVK:e.keyCode];
    if (vk && !self.hasMarkedText) { [self sendVK:vk flags:e.modifierFlags]; return; }
    [self interpretKeyEvents:@[e]];
}
- (void)doCommandBySelector:(SEL)selector {
    NSInteger vk = [self specialVK:NSApp.currentEvent.keyCode];
    if (vk) [self sendVK:vk flags:NSApp.currentEvent.modifierFlags];
}
- (BOOL)hasMarkedText { return self.marked.length>0; }
- (NSRange)markedRange { return self.hasMarkedText ? NSMakeRange(0,self.marked.length) : NSMakeRange(NSNotFound,0); }
- (NSRange)selectedRange { return self.hasMarkedText ? self.selection : NSMakeRange(0,0); }
- (void)setMarkedText:(id)value selectedRange:(NSRange)selection replacementRange:(NSRange)replacement {
    self.marked = [value isKindOfClass:NSAttributedString.class] ? [value string] : value;
    self.selection = selection; self.needsDisplay = YES;
}
- (void)unmarkText {
    if (self.hasMarkedText) [self insertText:self.marked replacementRange:NSMakeRange(NSNotFound,0)];
}
- (void)commitMarkedText {
    if (!self.hasMarkedText) return;
    [self unmarkText];
    [self.inputContext discardMarkedText];
}
- (void)insertText:(id)value replacementRange:(NSRange)replacement {
    NSString *text = [value isKindOfClass:NSAttributedString.class] ? [value string] : value;
    self.marked = nil;
    self.needsDisplay = YES;
    // AppKit reuses its text buffer after this callback. The socket encoder runs asynchronously.
    if (text.length) [self queueEvents:@[@{@"type":@"text",@"text":[text copy]}]];
}
- (NSArray *)validAttributesForMarkedText { return @[]; }
- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)range actualRange:(NSRangePointer)actual {
    if (!self.hasMarkedText || range.location>=self.marked.length) return nil;
    NSRange r = NSIntersectionRange(range,self.markedRange);
    if (actual) *actual = r;
    return [[NSAttributedString alloc] initWithString:[self.marked substringWithRange:r]];
}
- (NSUInteger)characterIndexForPoint:(NSPoint)p { return NSNotFound; }
- (NSPoint)compositionPoint {
    NSPoint p=NSMakePoint(self.cursor.x,self.cursor.y+12);
    if (self.hasGuestCaret && self.pixels.width>0 && self.pixels.height>0) {
        NSRect image=self.imageRect;
        p=NSMakePoint(NSMinX(image)+self.guestCaret.x*NSWidth(image)/self.pixels.width,
                      NSMinY(image)+self.guestCaret.y*NSHeight(image)/self.pixels.height);
    }
    return NSMakePoint(MIN(MAX(p.x,10),MAX(10,NSWidth(self.bounds)-150)),
                       MIN(MAX(p.y,10),MAX(10,NSHeight(self.bounds)-32)));
}
- (NSRect)firstRectForCharacterRange:(NSRange)range actualRange:(NSRangePointer)actual {
    if (actual) *actual = self.markedRange;
    NSPoint p = [self compositionPoint];
    return [self.window convertRectToScreen:[self convertRect:NSMakeRect(p.x,p.y,16,20) toView:nil]];
}
- (BOOL)hasOutstandingInput {
    if (self.uncertainDelivery || self.lastSubmittedEvent>self.appliedInput) return YES;
    return self.lastFallbackEvent && [NSFileManager.defaultManager fileExistsAtPath:self.lastFallbackEvent.path];
}
- (void)deliveryNotice:(BOOL)closing {
    if (self.confirmationVisible || !self.window.isVisible) return;
    self.confirmationVisible=YES;
    NSAlert *alert=[NSAlert new];
    alert.messageText=PXL(@"마지막 입력의 전달 여부를 확인할 수 없어요.", @"Parallex couldn’t confirm that Windows received your last input.");
    alert.informativeText=PXL(@"Windows 문서에서 마지막으로 입력한 내용과 저장 상태를 확인해 주세요.", @"Check your last edit and save status in the Windows document.");
    [alert addButtonWithTitle:closing ? PXL(@"계속 열어 두기", @"Keep Open") : PXL(@"확인", @"OK")];
    if (closing) [alert addButtonWithTitle:PXL(@"그래도 맥 창 닫기", @"Close Mac Window Anyway")];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response){
        self.confirmationVisible=NO;
        self.waitingToClose=NO;
        self.uncertainDelivery=NO; // The user was informed; never replay ambiguous input.
        if (closing && response==NSAlertSecondButtonReturn) {
            self.allowClose=YES;
            [self.window performClose:nil];
        }
    }];
}
- (void)closeConfirmedDocument {
    [NSData.data writeToURL:[self child:@"document-closed"] atomically:YES];
    self.closeRequest=nil;
    self.returnedCloseRequest=nil;
    self.allowClose=YES;
    if (self.confirmationVisible && self.window.attachedSheet) [self.window endSheet:self.window.attachedSheet];
    [self.window performClose:nil];
}
- (BOOL)windowShouldClose:(NSWindow *)sender {
    if (self.allowClose) return YES;
    if (self.confirmationVisible) return NO;
    if (self.closeRequest) {
        if (!self.dialogFrame && NSProcessInfo.processInfo.systemUptime-self.closeStarted>3) [self closeUnavailable];
        else NSBeep();
        return NO;
    }
    [self commitMarkedText];
    [self flushInput];
    if ([self hasOutstandingInput]) {
        if (!self.waitingToClose) {
            self.waitingToClose=YES;
            self.closeStarted=NSProcessInfo.processInfo.systemUptime;
        }
        return NO;
    }
    self.waitingToClose=NO;
    if (!self.token || !self.workingName) { [self closeUnavailable]; return NO; }
    if (self.dialogFrame) { NSBeep(); return NO; }
    NSString *request=NSUUID.UUID.UUIDString;
    if (![self sendPacket:@{@"closeDocument":request,@"window":self.token,@"workingName":self.workingName}]) {
        [self closeUnavailable]; return NO;
    }
    self.closeRequest=request;
    self.returnedCloseRequest=nil;
    self.closeDialogSeen=NO;
    self.closeStarted=NSProcessInfo.processInfo.systemUptime;
    return NO;
}
- (void)closeUnavailable {
    if (self.confirmationVisible || !self.window.isVisible) return;
    self.confirmationVisible=YES;
    NSAlert *alert=[NSAlert new];
    alert.messageText=PXL(@"Windows 문서가 닫혔는지 확인할 수 없어요.", @"Parallex couldn’t confirm that the Windows document closed.");
    alert.informativeText=PXL(@"연결을 기다리거나 맥 창만 닫을 수 있어요. Windows 문서 상태는 창 메뉴의 ‘Windows 화면 보기’에서 확인할 수 있어요.", @"Wait for the connection or close just the Mac window. To check the document in Windows, choose Window → Show Windows Desktop.");
    [alert addButtonWithTitle:PXL(@"계속 열어 두기", @"Keep Open")];
    [alert addButtonWithTitle:PXL(@"맥 창만 닫기", @"Close Mac Window Only")];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response){
        self.confirmationVisible=NO; self.waitingToClose=NO;
        if (self.closeRequest) self.returnedCloseRequest=self.closeRequest;
        self.closeRequest=nil;
        if (response==NSAlertSecondButtonReturn || self.allowClose) {
            self.allowClose=YES; [self.window performClose:nil];
        }
    }];
}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    if (self.closing) return NSTerminateNow;
    dispatch_async(dispatch_get_main_queue(),^{ [self.window performClose:nil]; });
    return NSTerminateCancel;
}
- (void)windowWillClose:(NSNotification *)note {
    if (self.nativeDocumentWindow) [NSFileManager.defaultManager removeItemAtURL:[self child:@"native-shared.json"] error:nil];
    self.closing=YES;
    [NSDistributedNotificationCenter.defaultCenter removeObserver:self];
    [NSNotificationCenter.defaultCenter removeObserver:self name:NSCurrentLocaleDidChangeNotification object:nil];
    [self.childLauncher poll]; // A newly announced child can outlive the parent.
    [self.timer invalidate];
    [self.clipboardPreviewTimer invalidate];
    if (self.direct) [self writeStatus:@{@"connected":@NO,@"rendered":@NO}];
    [self.link stop];
    NSURL *inputDir = [self child:@"input"];
    NSFileManager *fm = NSFileManager.defaultManager;
    [NSData.data writeToURL:[self child:@"closed"] atomically:YES];
    [fm removeItemAtURL:[self child:@"heartbeat"] error:nil];
    if (self.pulseName) [fm removeItemAtURL:[self child:self.pulseName] error:nil];
    // Clean only a session created by Parallex, never a directory passed accidentally on the command line.
    if ([[NSUUID alloc] initWithUUIDString:self.session.lastPathComponent] &&
        [self.session.URLByDeletingLastPathComponent.lastPathComponent isEqual:@"Parallex View"] &&
        [readJSON([self child:@"request.json"])[@"session"] isEqual:self.session.lastPathComponent]) {
        for (NSURL *file in [fm contentsOfDirectoryAtURL:self.session includingPropertiesForKeys:nil options:0 error:nil]) {
            if ([file.pathExtension isEqual:@"jpg"] || [file.pathExtension isEqual:@"png"] || ([file.lastPathComponent hasPrefix:@"clip-"] && [file.pathExtension isEqual:@"bin"]) ||
                [@[@"frame.json",@"clipboard.json"] containsObject:file.lastPathComponent])
                [fm removeItemAtURL:file error:nil];
        }
        for (NSURL *file in [fm contentsOfDirectoryAtURL:inputDir includingPropertiesForKeys:nil options:0 error:nil])
            if ([file.pathExtension isEqual:@"json"]) [fm removeItemAtURL:file error:nil];
    }
    [NSApp terminate:nil];
}
@end

int main(int argc,const char *argv[]) {
    @autoreleasepool {
        if (argc<2) return 2;
        if (argc==4 && strcmp(argv[1],"--focus-native-session")==0)
            return focusMatchingDocument([NSString stringWithUTF8String:argv[2]],[NSString stringWithUTF8String:argv[3]]);
        if (argc==3 && strcmp(argv[1],"--focus-session")==0)
            return focusDocumentSession([NSFileManager.defaultManager stringWithFileSystemRepresentation:argv[2] length:strlen(argv[2])]);
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSRect visible = NSScreen.mainScreen.visibleFrame;
        NSRect box = NSMakeRect(0,0,MIN(1080,visible.size.width*0.88),MIN(760,visible.size.height*0.86));
        NSWindow *win = [[NSWindow alloc] initWithContentRect:box styleMask:(NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable|NSWindowStyleMaskMiniaturizable) backing:NSBackingStoreBuffered defer:NO];
        win.releasedWhenClosed = NO; win.minSize = NSMakeSize(320,220);
        DocumentView *view = [[DocumentView alloc] initWithFrame:box];
        view.session = [NSURL fileURLWithFileSystemRepresentation:argv[1] isDirectory:YES relativeToURL:nil];
        view.documentName = argc>2 ? [NSString stringWithUTF8String:argv[2]] : nil;
        NSDictionary *request=readJSON([view child:@"request.json"]);
        if (request[@"parentSession"]) {
            if (!childDocumentRequest(view.session,request[@"parentSession"]) ||
                [NSFileManager.defaultManager fileExistsAtPath:[view child:@"closed"].path]) return 1;
            view.childLease=childViewerLease(view.session,YES);
            if (!view.childLease) return 1;
        }
        win.contentView=view; win.initialFirstResponder=view; app.delegate=view;
        [view startWithRequest:request];
        [view setUpMenus];
        [NSDistributedNotificationCenter.defaultCenter addObserver:view selector:@selector(languageChanged:)
            name:@"local.parallex.office.languageChanged" object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
        [NSNotificationCenter.defaultCenter addObserver:view selector:@selector(languageChanged:)
            name:NSCurrentLocaleDidChangeNotification object:nil];
        NSRect restored=argc>3 ? NSRectFromString([NSString stringWithUTF8String:argv[3]]) : NSZeroRect;
        BOOL visibleFrame=NO;
        for (NSScreen *screen in NSScreen.screens)
            if (NSIntersectsRect(screen.visibleFrame,restored)) { visibleFrame=YES; break; }
        if (visibleFrame && isfinite(restored.origin.x) && isfinite(restored.origin.y) &&
            restored.size.width>=320 && restored.size.width<=16384 && restored.size.height>=220 && restored.size.height<=16384)
            [win setFrame:restored display:NO];
        else [win center];
        [win makeKeyAndOrderFront:nil]; [win makeFirstResponder:view];
        [view loadDisplayPreference];
        registerDocumentFocus(win,view.session.path);
        [app activateIgnoringOtherApps:YES];
        [app run];
    }
    return 0;
}
