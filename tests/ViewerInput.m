// From the project root, run:
//   test_dir=$(mktemp -d)
//   ./scripts/copy-locales.sh "$test_dir"
// xcrun clang -fobjc-arc -framework Cocoa -framework ImageIO -framework CoreGraphics \
//   tests/ViewerInput.m viewer/DirectLink.m -o "$test_dir/viewcheck" && "$test_dir/viewcheck"
#define main parallexViewerMain
#import "../viewer/Viewer.m"
#undef main

@interface InputProbe : DocumentView
@property(strong) NSMutableArray *recorded;
@end

@implementation InputProbe
- (void)focusForPointerEvent {}
- (void)queueEvents:(NSArray *)events { [self.recorded addObjectsFromArray:events]; }
- (void)openOfficeDraft { [self.recorded addObject:self.documentFamily]; }
@end

@interface RetinaTestWindow : NSWindow
@end
@implementation RetinaTestWindow
- (CGFloat)backingScaleFactor { return 2; }
@end

@interface ViewportProbe : InputProbe
@end
@implementation ViewportProbe
- (BOOL)sendPacket:(NSDictionary *)packet { [self.recorded addObject:packet[@"viewport"]]; return YES; }
@end

static BOOL checkDisplayQuality(void) {
    if (preferSharpCapture(nil,1,YES,YES) || preferSharpCapture(nil,2,NO,YES) ||
        preferSharpCapture(nil,2,YES,NO) || preferSharpCapture(@NO,2,YES,YES) ||
        !preferSharpCapture(@YES,1,NO,NO)) return NO;
    [NSApplication sharedApplication];
    NSRect bounds=NSMakeRect(0,0,640,400);
    NSWindow *window=[[RetinaTestWindow alloc] initWithContentRect:bounds styleMask:NSWindowStyleMaskBorderless
                                                           backing:NSBackingStoreBuffered defer:NO];
    ViewportProbe *view=[[ViewportProbe alloc] initWithFrame:bounds];
    window.contentView=view;
    view.session=[NSURL fileURLWithPath:@"/test/dpi-session"];
    view.recorded=[NSMutableArray array];
    view.resizableFrame=YES; view.token=@"frame"; view.direct=YES;
    NSDictionary *old=@{@"width":@640,@"height":@400,@"scale100":@0,@"lossless":@NO};
    [view showFrame:@{@"viewport":old,@"workArea":@{@"width":@1024,@"height":@700}} image:nil stale:NO];
    [view publishViewport];
    NSDictionary *sharp=@{@"session":@"dpi-session",@"width":@640,@"height":@400,@"scale100":@200,@"lossless":@YES};
    if (![view.recorded isEqual:@[sharp]] || !NSEqualSizes(view.guestWorkArea,NSMakeSize(1024,700))) return NO;
    // Acknowledging only the previous mode at the same size must not suppress retries.
    view.nextViewportWrite=0; view.viewportRetry=0; [view publishViewport];
    if (view.recorded.count!=2) return NO;
    [view showFrame:@{@"viewport":sharp} image:nil stale:NO];
    view.nextViewportWrite=0; view.viewportRetry=0; [view publishViewport];
    if (view.recorded.count!=2) return NO;
    view.direct=NO; [view publishViewport];
    return [view.recorded.lastObject[@"scale100"] isEqual:@0] && [view.recorded.lastObject[@"lossless"] isEqual:@NO];
}

@interface InputGesture : NSObject
@property(assign) CGFloat increment;
@property(assign) NSEventPhase stage;
@end
@implementation InputGesture
- (CGFloat)magnification { return self.increment; }
- (NSEventPhase)phase { return self.stage; }
- (CGFloat)scrollingDeltaX { return 12; }
- (CGFloat)scrollingDeltaY { return -7; }
- (BOOL)hasPreciseScrollingDeltas { return YES; }
- (NSPoint)locationInWindow { return NSMakePoint(80,80); }
@end

static BOOL checkHangulInput(void) {
    InputProbe *view=[[InputProbe alloc] initWithFrame:NSMakeRect(0,0,800,400)];
    view.recorded=[NSMutableArray array];
    view.hangulDocument=YES; view.token=@"document"; view.pixels=NSMakeSize(1600,800);
    view.frameImage=[[NSImage alloc] initWithSize:view.pixels]; view.resizableFrame=YES;
    InputGesture *event=[InputGesture new]; event.stage=NSEventPhaseBegan; event.increment=.05;
    [view magnifyWithEvent:(NSEvent *)event]; event.stage=NSEventPhaseChanged; [view magnifyWithEvent:(NSEvent *)event];
    if (view.recorded.count) return NO;
    [view magnifyWithEvent:(NSEvent *)event];
    if (![view.recorded isEqual:@[keyEvent(16,YES),keyEvent(107,YES),keyEvent(107,NO),keyEvent(16,NO)]]) return NO;
    [view.recorded removeAllObjects];
    [view scrollWheel:(NSEvent *)event];
    if (![[view.recorded valueForKey:@"type"] isEqual:@[@"hscroll",@"scroll"]] ||
        ![[view.recorded valueForKey:@"delta"] isEqual:@[@-36,@-21]]) return NO;
    view.hangulDocument=NO;
    NSMutableSet *preferences=[NSMutableSet setWithObject:documentShortcutKey(@"hwp")];
    for (NSString *family in @[@"word",@"excel",@"powerpoint"]) {
        [preferences addObject:documentShortcutKey(family)];
        view.documentFamily=family;
        [view.recorded removeAllObjects]; event.stage=NSEventPhaseBegan; event.increment=.2;
        [view magnifyWithEvent:(NSEvent *)event];
        if (view.recorded.count!=1 || ![view.recorded[0][@"type"] isEqual:@"zoom"] ||
            ![view.recorded[0][@"delta"] isEqual:@120]) return NO;
        view.dialogFrame=YES; [view magnifyWithEvent:(NSEvent *)event]; view.dialogFrame=NO;
        if (view.recorded.count!=1) return NO;
    }
    if (preferences.count!=4) return NO;
    view.cursor=NSMakePoint(30,20); view.hasGuestCaret=YES; view.guestCaret=NSMakePoint(600,240);
    if (!NSEqualPoints(view.compositionPoint,NSMakePoint(300,120))) return NO;
    view.hasGuestCaret=NO;
    if (!NSEqualPoints(view.compositionPoint,NSMakePoint(30,32))) return NO;
    return [hwpMacChord('J',NSEventModifierFlagCommand|NSEventModifierFlagShift) isEqual:@"Cmd+Shift+J"] &&
        [hwpChord(@"Ctrl+Alt+L",NO)[@"vk"] integerValue]=='L' && [hwpChord(@"F7",NO)[@"vk"] integerValue]==118 &&
        !hwpChord(@"Cmd+W",YES) && !hwpChord(@"Ctrl+F13",NO);
}

@interface CloseProbe : DocumentView
@property(strong) NSMutableArray *packets;
@end
@implementation CloseProbe
- (BOOL)sendPacket:(NSDictionary *)packet { [self.packets addObject:packet]; return YES; }
@end

@interface ChildLaunchProbe : ChildDocumentLauncher
@property(strong) NSMutableArray *titles;
@end
@implementation ChildLaunchProbe
- (void)launch:(NSURL *)session title:(NSString *)title { [self.titles addObject:title]; }
@end

static BOOL checkDocumentIcons(void) {
    NSArray *cases = @[
        @[@"hwp",@"빈 문서 2",@"",@"HWP"], @[@"word",@"문서1",@"",@"Word"],
        @[@"excel",@"통합 문서1",@"",@"Excel"], @[@"powerpoint",@"프레젠테이션1",@"",@"PowerPoint"],
        @[@"",@"",@"원본.HWP",@"HWP"], @[@"",@"원본.hwpx",@"",@"HWP"],
        @[@"",@"원본.DOC",@"",@"Word"], @[@"",@"",@"원본.docx",@"Word"],
        @[@"",@"표.XLS",@"",@"Excel"], @[@"",@"",@"표.xlsx",@"Excel"],
        @[@"",@"발표.ppt",@"",@"PowerPoint"], @[@"",@"",@"발표.PPTX",@"PowerPoint"],
        @[@"",@"한글 새 문서",@"",@"HWP"], @[@"excel",@"이전 이름.pptx",@"",@"Excel"],
        @[@42,NSNull.null,@"제목 없음",@"Viewer"]
    ];
    for (NSArray *c in cases)
        if (![documentIconResource(c[0], c[1], c[2]) isEqual:c[3]]) return NO;

    [NSApplication sharedApplication];
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,400,260)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
    w.title = @"시험 문서";
    DocumentView *view = [DocumentView new];
    w.contentView = view;
    NSImage *icon = [NSImage imageNamed:NSImageNameInfo];
    NSImage *original = NSApp.applicationIconImage;
    @try {
        [view installDocumentIcon:icon label:@"한글 문서"];
        NSImageView *imageView = (NSImageView *)view.documentIconAccessory.view;
        if (w.representedURL || w.titlebarAccessoryViewControllers.count != 1 ||
            ![imageView.accessibilityLabel isEqual:@"한글 문서"] ||
            !NSEqualSizes(imageView.image.size,NSMakeSize(16,16))) return NO;
        NSString *fixture = NSBundle.mainBundle.executablePath;
        [view updateDocumentIconPath:fixture];
        NSButton *proxy = [w standardWindowButton:NSWindowDocumentIconButton];
        if (![w.representedURL.path isEqual:fixture] || ![w.title isEqual:@"시험 문서"] ||
            w.titlebarAccessoryViewControllers.count || ![proxy.image isEqual:imageView.image]) return NO;
        [view updateDocumentIconPath:nil];
        [view updateDocumentIconPath:nil];
        return !w.representedURL && w.titlebarAccessoryViewControllers.count == 1;
    } @finally { NSApp.applicationIconImage = original; }
}

static BOOL checkChildDocuments(void) {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *temp=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
    NSURL *root=[temp URLByAppendingPathComponent:@"Parallex View"];
    NSString *parent=NSUUID.UUID.UUIDString, *child=NSUUID.UUID.UUIDString;
    NSURL *a=[root URLByAppendingPathComponent:parent], *b=[root URLByAppendingPathComponent:child];
    NSURL *input=[b URLByAppendingPathComponent:@"input"];
    ChildLaunchProbe *probe=[ChildLaunchProbe new];
    probe.parent=a; probe.titles=[NSMutableArray array];
    @try {
        if (![fm createDirectoryAtURL:a withIntermediateDirectories:YES attributes:nil error:nil] ||
            ![fm createDirectoryAtURL:input withIntermediateDirectories:YES attributes:nil error:nil]) return NO;
        if (![[NSJSONSerialization dataWithJSONObject:@{@"family":@"hwp",@"session":parent} options:0 error:nil]
            writeToURL:[a URLByAppendingPathComponent:@"request.json"] atomically:YES]) return NO;
        NSURL *notice=[a URLByAppendingPathComponent:[NSString stringWithFormat:@"new-doc-%@.json",child]];
        NSData *info=[NSJSONSerialization dataWithJSONObject:@{@"session":child} options:0 error:nil];
        if (![info writeToURL:notice atomically:YES]) return NO;
        NSDictionary *req=@{@"family":@"hwp",@"session":child,@"parentSession":parent,@"title":@"빈 문서 2"};
        NSData *data=[NSJSONSerialization dataWithJSONObject:req options:0 error:nil];
        NSURL *request=[b URLByAppendingPathComponent:@"request.json"];
        if (![data writeToURL:request atomically:YES] || childDocumentRequest(b,NSUUID.UUID.UUIDString)) return NO;
        [probe poll];
        if (![probe.titles isEqual:@[@"빈 문서 2"]]) return NO;
        // The launched process may be waiting for Desktop access before creating viewer-ready.
        probe.started[child]=NSRunningApplication.currentApplication;
        [probe poll]; [probe poll];
        if (probe.titles.count!=1) return NO;
        [probe.started removeObjectForKey:child];

        // A live child's lock prevents duplicate launches. A crashed viewer releases the lock.
        NSFileHandle *owner=childViewerLease(b,YES);
        if (!owner || childViewerLease(b,YES)) return NO;
        [probe poll];
        if (probe.titles.count!=1) return NO;
        [owner closeFile]; [probe poll];
        if (probe.titles.count!=2) return NO;

        [fm removeItemAtURL:input error:nil];
        [fm createSymbolicLinkAtURL:input withDestinationURL:temp error:nil];
        [probe poll];
        if (probe.titles.count!=2) return NO;
        [fm removeItemAtURL:input error:nil];
        [fm createDirectoryAtURL:input withIntermediateDirectories:NO attributes:nil error:nil];

        CloseProbe *view=[CloseProbe new]; view.session=b;
        NSDictionary *ended=@{@"documentEnded":@YES,@"inactive":@YES};
        [view showFrame:ended image:nil stale:NO];
        if (view.allowClose) return NO; // A parent ignores an unsolicited child lifetime event.
        view.childLease=childViewerLease(b,YES);
        view.nativeDocumentWindow=YES;
        NSURL *marker=[b URLByAppendingPathComponent:@"native-shared.json"];
        NSString *saved=@"작업/문서.hwpx";
        [view showFrame:@{@"nativeSharedPath":saved} image:nil stale:NO];
        if ([view nativeFocusStatusForPath:saved]!=1 || [view nativeFocusStatusForPath:@"다른/문서.hwpx"]!=0 ||
            ![fm fileExistsAtPath:marker.path]) return NO;
        [view showFrame:@{@"inactive":@YES} image:nil stale:NO];
        if ([view nativeFocusStatusForPath:saved]!=2) return NO;
        [view showFrame:@{@"nativeSharedPath":NSNull.null} image:nil stale:NO];
        if ([view nativeFocusStatusForPath:saved]!=0 || [fm fileExistsAtPath:marker.path]) return NO;
        [view showFrame:ended image:nil stale:YES];
        if (view.allowClose) return NO;
        [view showFrame:ended image:nil stale:NO];
        [probe poll];
        if (!view.allowClose || probe.titles.count!=2 || [fm fileExistsAtPath:notice.path]) return NO;
        for (NSString *family in @[@"word",@"excel",@"powerpoint"]) {
            NSMutableDictionary *office=[req mutableCopy]; office[@"family"]=family;
            NSData *changed=[NSJSONSerialization dataWithJSONObject:office options:0 error:nil];
            if (![changed writeToURL:request atomically:YES] || childDocumentRequest(b,parent)) return NO;
            NSData *source=[NSJSONSerialization dataWithJSONObject:@{@"family":family,@"session":parent} options:0 error:nil];
            if (![source writeToURL:[a URLByAppendingPathComponent:@"request.json"] atomically:YES] ||
                !childDocumentRequest(b,parent)) return NO;
        }
        return YES;
    } @finally { [fm removeItemAtURL:temp error:nil]; }
}

static BOOL checkDocumentClose(void) {
    [NSApplication sharedApplication];
    NSWindow *sender = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,100,100)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
    CloseProbe *view = [CloseProbe new];
    view.session = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
    if (![NSFileManager.defaultManager createDirectoryAtURL:view.session withIntermediateDirectories:NO attributes:nil error:nil]) return NO;
    @try {
        view.token=@"frame1"; view.workingName=@"테스트.hwpx"; view.initialWorkName=view.workingName;
        view.packets=[NSMutableArray array]; view.pending=[NSMutableArray array];
        if ([view windowShouldClose:sender] || view.packets.count!=1) return NO;
        NSString *request=view.packets[0][@"closeDocument"];
        if (!request.length || ![view.packets[0][@"workingName"] isEqual:view.workingName]) return NO;
        [view showFrame:@{@"closeRequest":@"different", @"closeState":@"closed"} image:nil stale:NO];
        if (view.allowClose) return NO;
        [view showFrame:@{@"closeRequest":request, @"closeState":@"sent", @"dialog":@YES} image:nil stale:NO];
        if (!view.closeDialogSeen || view.waitingToClose) return NO;
        // Save/Discard/Cancel must still accept normal input while close is pending.
        [view queueEvents:@[keyEvent(27,YES),keyEvent(27,NO)]];
        if (view.packets.count!=2 || !view.packets.lastObject[@"events"]) return NO;
        [view showFrame:@{@"closeRequest":request, @"closeState":@"returned"} image:nil stale:NO];
        if (view.allowClose || view.closeRequest) return NO;
        if ([view windowShouldClose:sender] || view.packets.count!=3) return NO;
        NSString *again=view.closeRequest;
        [view showFrame:@{@"closeRequest":request, @"closeState":@"closed"} image:nil stale:NO];
        if (view.allowClose) return NO;
        [view showFrame:@{@"closeRequest":again, @"closeState":@"closed", @"inactive":@YES} image:nil stale:NO];
        if (!view.allowClose || ![NSFileManager.defaultManager fileExistsAtPath:[view child:@"document-closed"].path]) return NO;
        CloseProbe *external=[CloseProbe new];
        external.session=view.session;
        NSDictionary *ended=@{@"documentEnded":@YES,@"endedSession":view.session.lastPathComponent};
        [external showFrame:@{@"documentEnded":@YES,@"endedSession":NSUUID.UUID.UUIDString} image:nil stale:NO];
        [external showFrame:ended image:nil stale:YES];
        if (external.allowClose) return NO;
        [external showFrame:ended image:nil stale:NO];
        return external.allowClose;
    } @finally {
        [NSFileManager.defaultManager removeItemAtURL:view.session error:nil];
    }
}

static NSEvent *pointer(NSEventType type, NSEventModifierFlags flags) {
    return [NSEvent mouseEventWithType:type location:NSMakePoint(125,90) modifierFlags:flags
        timestamp:0 windowNumber:0 context:nil eventNumber:1 clickCount:1 pressure:1];
}

@interface ClipboardProbe : InputProbe
@property(strong) NSPasteboard *testBoard;
@property(strong) NSPasteboard *testViewerBoard;
@property(assign) BOOL anotherAppActive;
@end
@implementation ClipboardProbe
- (NSPasteboard *)officePasteboard { return self.testBoard; }
- (NSPasteboard *)viewerCopyPasteboard { return self.testViewerBoard; }
- (BOOL)clipboardViewerActive { return !self.anotherAppActive; }
@end

static NSData *sampleClipboardPNG(void) {
    NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:3 pixelsHigh:2
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    memset(rep.bitmapData,0xCC,rep.bytesPerRow*rep.pixelsHigh);
    return [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}

// A nil fallback expects a native-only event; otherwise verify the actual
// packet in the receiving document's session, including its format and bytes.
static BOOL checkPeerPaste(ClipboardProbe *destination, NSString *origin, NSData *fallback) {
    [destination.recorded removeAllObjects];
    [destination paste:nil];
    NSDictionary *event=destination.recorded.firstObject;
    if (destination.recorded.count!=1 || ![event[@"type"] isEqual:@"paste"] ||
        (origin ? ![event[@"origin"] isEqual:origin] : event[@"origin"]!=nil)) return NO;
    if (!fallback) return !event[@"clip"];
    NSURL *file=clipFile(destination.session,@"in",event[@"clip"]);
    return [readClipFile(file,clipLimit+13) isEqual:fallback];
}

static BOOL checkPeerClipboard(void) {
    NSPasteboard *general=[NSPasteboard pasteboardWithUniqueName], *peer=[NSPasteboard pasteboardWithUniqueName];
    NSURL *temp=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
    ClipboardProbe *source=[ClipboardProbe new], *target=[ClipboardProbe new], *otherVM=[ClipboardProbe new];
    NSFileManager *fm=NSFileManager.defaultManager;
    @try {
        for (ClipboardProbe *view in @[source,target,otherVM]) {
            NSURL *root=[temp URLByAppendingPathComponent:view==otherVM ? @"other/Parallex View" : @"local/Parallex View"];
            view.session=[root URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
            if (![fm createDirectoryAtURL:view.session withIntermediateDirectories:YES attributes:nil error:nil]) return NO;
            view.testBoard=general; view.testViewerBoard=peer; view.recorded=[NSMutableArray array];
            view.token=@"frame"; view.officeClipboard=YES; view.nativeClipboardPaste=YES;
            view.documentFamily=view==source ? @"hwp" : @"word";
        }
        NSString *old=@"old Mac clipboard", *newer=@"새로 복사한 Mac 텍스트";
        NSData *oldPacket=makeClipboardPacket(ClipPlain,old,nil), *newPacket=makeClipboardPacket(ClipPlain,newer,nil);
        [general setString:old forType:NSPasteboardTypeString];
        source.nativeClipboardPaste=NO;
        [source copy:nil];
        if (!checkPeerPaste(target,nil,oldPacket)) return NO;
        source.nativeClipboardPaste=YES;
        [source copy:nil];
        NSString *request=source.recorded.lastObject[@"clip"];
        if (!childUUID(request) || ![request isEqual:source.clipboardRequestID] ||
            !checkPeerPaste(target,request,nil) || ![target.recorded.lastObject[@"copySession"] isEqual:source.session.lastPathComponent] ||
            !checkPeerPaste(target,request,nil)) return NO;
        // Copy with no selection may never generate a guest response. Paste
        // in the same document must still use the previous Mac clipboard.
        if (!checkPeerPaste(source,nil,oldPacket)) return NO;
        if (!checkPeerPaste(otherVM,nil,oldPacket)) return NO;
        target.nativeClipboardPaste=NO;
        if (!checkPeerPaste(target,nil,oldPacket)) return NO;
        target.nativeClipboardPaste=YES;
        [general clearContents];
        [source pollClipboard:NSProcessInfo.processInfo.systemUptime];
        if (!checkPeerPaste(target,request,nil)) return NO;
        // An app can finish writing after the source observes the clear, with
        // no further changeCount increment from the pasteboard server.
        [general setString:newer forType:NSPasteboardTypeString];
        if (!checkPeerPaste(target,nil,newPacket)) return NO;

        // The receiving process can see SPICE clear the Mac board before the
        // copying process gets another run-loop turn to observe that change.
        for (NSNumber *startedEmpty in @[@NO,@YES]) {
            NSData *macPNG=sampleClipboardPNG();
            [general clearContents];
            if (!startedEmpty.boolValue) [general setString:old forType:NSPasteboardTypeString];
            [source copy:nil];
            request=source.clipboardRequestID;
            [general clearContents];
            if (!startedEmpty.boolValue) {
                [general setString:@"preview" forType:NSPasteboardTypeString];
                [general clearContents]; [general setData:macPNG forType:NSPasteboardTypePNG];
                [general clearContents]; [general clearContents];
            }
            if (!checkPeerPaste(target,request,nil)) return NO;
            // A real, newer Mac image can follow either clear in this same generation.
            [general setData:macPNG forType:NSPasteboardTypePNG];
            if (!checkPeerPaste(target,nil,makeClipboardPacket(ClipPNG,nil,macPNG))) return NO;
        }

        // SPICE can declare the plain-text format before it supplies any bytes.
        [source copy:nil];
        request=source.clipboardRequestID;
        [general declareTypes:@[NSPasteboardTypeString] owner:nil];
        NSInteger declared=general.changeCount;
        if (![general.types containsObject:NSPasteboardTypeString] || [general dataForType:NSPasteboardTypeString].length ||
            !checkPeerPaste(target,request,nil)) return NO;
        [general setString:newer forType:NSPasteboardTypeString];
        if (general.changeCount!=declared || !checkPeerPaste(target,nil,newPacket)) return NO;
        [general declareTypes:@[NSPasteboardTypeFileURL] owner:nil];
        [general setString:@"file:///tmp/parallex-clipboard.txt" forType:NSPasteboardTypeFileURL];
        [target.recorded removeAllObjects];
        [target paste:nil];
        if (target.recorded.count) return NO;

        NSData *rtf=[@"{\\rtf1\\ansi{\\b Peer}}" dataUsingEncoding:NSASCIIStringEncoding];
        NSData *rich=makeClipboardPacket(ClipRTF,@"Peer",rtf);
        // Two document processes can start copies before either response arrives.
        // An older response must not replace the pending newer copy.
        [target copy:nil];
        NSString *superseded=target.clipboardRequestID;
        [source copy:nil];
        request=source.clipboardRequestID;
        NSInteger beforeReply=general.changeCount;
        [target acceptClipboard:@{@"clip":superseded,@"packet":oldPacket}];
        if (general.changeCount!=beforeReply || !checkPeerPaste(target,request,nil)) return NO;
        [source acceptClipboard:@{@"clip":request,@"packet":rich}];
        if (source.awaitingCopy || ![[general dataForType:NSPasteboardTypeRTF] isEqual:rtf] ||
            !checkPeerPaste(target,request,rich)) return NO;
        // Once the guest has confirmed the copy, loss of its public projection
        // after the short provisional window must still allow a later paste.
        [NSThread sleepForTimeInterval:1.05];
        [general clearContents];
        if (!checkPeerPaste(target,request,nil) || !checkPeerPaste(target,request,nil)) return NO;

        // Menu copies are identified only after Windows reports a clipboard change.
        NSString *gesture=[target beginPointerClipboardGesture];
        if (!childUUID(gesture) || !checkPeerPaste(target,request,nil)) return NO;
        NSData *png=sampleClipboardPNG();
        NSData *picture=makeClipboardPacket(ClipPNG,nil,png);
        [target acceptClipboard:@{@"clip":gesture,@"gesture":gesture,@"packet":picture}];
        // The first real poll after the image preview grace period publishes it.
        [NSThread sleepForTimeInterval:.21];
        [target pollClipboard:NSProcessInfo.processInfo.systemUptime];
        if (!checkPeerPaste(source,gesture,picture)) return NO;

        // A new Mac copy that looks identical must no longer claim the guest's original.
        [general clearContents]; [general setData:png forType:NSPasteboardTypePNG];
        if (!checkPeerPaste(source,nil,picture)) return NO;

        // A native-only Office object can be pasted repeatedly after a menu copy
        // without putting a placeholder on the Mac clipboard.
        gesture=[target beginPointerClipboardGesture];
        beforeReply=general.changeCount;
        [target acceptClipboard:@{@"clip":gesture,@"gesture":gesture,@"nativeOnly":@YES}];
        if (target.pointerClipboardID || general.changeCount!=beforeReply ||
            !checkPeerPaste(source,gesture,nil) || !checkPeerPaste(source,gesture,nil) ||
            !checkPeerPaste(target,gesture,nil)) return NO;
        [target copy:nil];
        request=target.clipboardRequestID;
        [general clearContents]; [general setString:newer forType:NSPasteboardTypeString];
        [target acceptClipboard:@{@"clip":request,@"nativeOnly":@YES}];
        if (target.awaitingCopy || !checkPeerPaste(source,nil,newPacket)) return NO;

        source.documentFamily=@"excel";
        for (NSNumber *alreadyInactive in @[@NO,@YES]) {
            source.anotherAppActive=NO;
            [source copy:nil];
            request=source.clipboardRequestID;
            [NSThread sleepForTimeInterval:.21];
            [source acceptClipboard:@{@"clip":request,@"packet":rich}];
            if (![[general stringForType:officeClipboardOrigin] isEqual:request]) return NO;

            // SPICE replaces the exported selection with a matching text echo
            // and then clears it. Focus may move before or after the echo.
            NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
            source.anotherAppActive=alreadyInactive.boolValue;
            [general clearContents]; [general setString:@"Peer" forType:NSPasteboardTypeString];
            [source pollClipboard:now];
            source.anotherAppActive=YES;
            [general clearContents];
            [source pollClipboard:now+.05]; [source pollClipboard:now+.15];
            if (general.types.count || !checkPeerPaste(target,request,nil)) return NO;
            [general setString:newer forType:NSPasteboardTypeString];
            if (!checkPeerPaste(target,nil,newPacket)) return NO;
        }
        return YES;
    } @finally {
        [general releaseGlobally]; [peer releaseGlobally]; [fm removeItemAtURL:temp error:nil];
    }
}

static BOOL checkOfficeClipboard(void) {
    NSPasteboard *source=[NSPasteboard pasteboardWithUniqueName], *target=[NSPasteboard pasteboardWithUniqueName];
    NSURL *file=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
    NSFileManager *fm=NSFileManager.defaultManager;
    @try {
        NSString *plain=@"한글\n제목";
        NSData *rtf=[@"{\\rtf1\\ansi{\\b test}}" dataUsingEncoding:NSASCIIStringEncoding];
        [source setString:plain forType:NSPasteboardTypeString]; [source setData:rtf forType:NSPasteboardTypeRTF];
        NSData *packet=packetFromPasteboard(source,NO);
        NSData *excelPacket=packetFromPasteboard(source,YES);
        if (!completeClipboardPacket(excelPacket) || ((const uint8_t *)excelPacket.bytes)[4]!=ClipHTML ||
            !publishClipboardPacket(excelPacket,target,nil) || ![[target stringForType:NSPasteboardTypeHTML] containsString:@"<b>test</b>"]) return NO;
        [target clearContents];
        [target setString:plain forType:NSPasteboardTypeString];
        NSString *origin=NSUUID.UUID.UUIDString;
        if (!samePlainClipboard(packet,target,target.changeCount) ||
            !publishClipboardPacket(packet,target,origin) || ![[target stringForType:officeClipboardOrigin] isEqual:origin] ||
            samePlainClipboard(packet,target,target.changeCount) || ![[target stringForType:NSPasteboardTypeString] isEqual:plain] ||
            ![[target dataForType:NSPasteboardTypeRTF] isEqual:rtf]) return NO;
        NSMutableData *truncated=[packet mutableCopy]; truncated.length--;
        if (publishClipboardPacket(truncated,target,nil) || ![[target dataForType:NSPasteboardTypeRTF] isEqual:rtf]) return NO;
        ClipboardProbe *view=[ClipboardProbe new];
        NSWindow *copyWindow=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,400,220)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
        copyWindow.contentView=view;
        view.testBoard=target; view.session=file.URLByDeletingLastPathComponent;
        view.awaitingCopy=YES; view.copyTime=NSProcessInfo.processInfo.systemUptime;
        view.copyBoardChange=target.changeCount; view.clipboardRequestID=NSUUID.UUID.UUIDString;
        [view acceptClipboard:@{@"clip":NSUUID.UUID.UUIDString,@"seq":@1}];
        if (!view.awaitingCopy) return NO;
        if (![packet writeToURL:clipFile(view.session,@"out",view.clipboardRequestID) atomically:YES]) return NO;
        [target clearContents]; [target setString:@"새로 복사한 값" forType:NSPasteboardTypeString];
        [view acceptClipboard:@{@"clip":view.clipboardRequestID,@"seq":@2}];
        if (view.awaitingCopy || ![[target stringForType:NSPasteboardTypeString] isEqual:@"새로 복사한 값"]) return NO;
        // A document goes inactive or the direct connection drops as the user
        // switches to another app to paste. The committed payload is enough.
        view.awaitingCopy=YES; view.copyTime=NSProcessInfo.processInfo.systemUptime-0.25;
        view.clipboardRequestID=NSUUID.UUID.UUIDString;
        view.copyBoardChange=target.changeCount;
        NSData *png=sampleClipboardPNG(), *picture=makeClipboardPacket(ClipPNG,nil,png);
        [view showFrame:@{@"inactive":@YES} image:nil stale:YES];
        NSURL *partial=clipFile(view.session,@"out",view.clipboardRequestID);
        if (!view.awaitingCopy) return NO;
        for (NSNumber *length in @[@0,@7,@(picture.length-1)]) {
            if (![[picture subdataWithRange:NSMakeRange(0,length.unsignedIntegerValue)] writeToURL:partial atomically:YES]) return NO;
            [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
            if (!view.awaitingCopy || view.imageNotice || ![fm fileExistsAtPath:partial.path]) return NO;
        }
        NSMutableData *unfinished=[picture mutableCopy];
        [unfinished resetBytesInRange:NSMakeRange(unfinished.length-12,12)];
        if (![unfinished writeToURL:partial atomically:YES]) return NO;
        [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
        if (!view.awaitingCopy || view.imageNotice || ![fm fileExistsAtPath:partial.path]) return NO;
        if (![picture writeToURL:partial atomically:YES]) return NO;
        [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
        if (view.awaitingCopy || ![[target dataForType:NSPasteboardTypePNG] isEqual:png] ||
            !view.imageNotice || view.imageNotice.hidden || ![((NSTextField *)view.imageNotice.view).stringValue isEqual:PXL(@"그림 복사됨", @"Image Copied")]) return NO;
        NSTextView *editor=[[NSTextView alloc] initWithFrame:NSMakeRect(0,0,250,100)];
        editor.richText=YES; editor.importsGraphics=YES;
        if (![editor readSelectionFromPasteboard:target] || editor.textStorage.length!=1 ||
            ![editor.textStorage attribute:NSAttachmentAttributeName atIndex:0 effectiveRange:NULL]) return NO;
        NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
        [target clearContents]; [view pollClipboard:now]; [view pollClipboard:now+.08];
        if (![[target dataForType:NSPasteboardTypePNG] isEqual:png]) return NO;
        [target clearContents]; [view pollClipboard:now+.15]; [view pollClipboard:now+.25];
        if (target.types.count) return NO; // The correction applied once.

        // UTM can publish a transient PNG and a second, unreadable format
        // before the authenticated HWP result arrives on the Mac.
        view.awaitingCopy=YES; view.copyTime=NSProcessInfo.processInfo.systemUptime-0.25;
        view.copyBoardChange=target.changeCount; view.copyEarlyEmptyChange=view.copyBoardChange;
        view.clipboardRequestID=NSUUID.UUID.UUIDString;
        if (![picture writeToURL:clipFile(view.session,@"out",view.clipboardRequestID) atomically:YES]) return NO;
        [target clearContents]; [target setData:png forType:NSPasteboardTypePNG]; [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
        if (!view.awaitingCopy) return NO;
        [target clearContents]; [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
        if (view.awaitingCopy || ![[target dataForType:NSPasteboardTypePNG] isEqual:png]) return NO;
        now=NSProcessInfo.processInfo.systemUptime;
        [target clearContents]; [view pollClipboard:now];
        [target setString:@"사용자가 맥에서 복사한 텍스트" forType:NSPasteboardTypeString]; [view pollClipboard:now+.08];
        if (!view.imageNotice.hidden || ![[target stringForType:NSPasteboardTypeString] isEqual:@"사용자가 맥에서 복사한 텍스트"]) return NO;
        // An intervening screen capture is another valid image. It keeps its
        // place on the clipboard when no empty format follows.
        view.awaitingCopy=YES; view.copyTime=NSProcessInfo.processInfo.systemUptime-0.8;
        view.copyBoardChange=target.changeCount; view.copyEarlyEmptyChange=view.copyBoardChange;
        view.clipboardRequestID=NSUUID.UUID.UUIDString;
        if (![picture writeToURL:clipFile(view.session,@"out",view.clipboardRequestID) atomically:YES]) return NO;
        [target clearContents]; [target setData:png forType:NSPasteboardTypePNG];
        NSInteger newerGeneration=target.changeCount;
        [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
        if (view.awaitingCopy || target.changeCount!=newerGeneration) return NO;
        view.officeClipboard=YES; view.token=@"valid-frame";
        NSString *older=[view beginPointerClipboardGesture], *latest=[view beginPointerClipboardGesture];
        if (!latest || [latest isEqual:older]) return NO;
        [view acceptClipboard:@{@"clip":older,@"gesture":older,@"seq":@3}];
        if (![view.pointerClipboardID isEqual:latest]) return NO;
        [view acceptClipboard:@{@"clip":latest,@"gesture":latest,@"seq":@4}];
        if (![view.pointerClipboardID isEqual:latest] ||
            ![packet writeToURL:clipFile(view.session,@"out",latest) atomically:YES]) return NO;
        [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
        if (view.pointerClipboardID || ![[target dataForType:NSPasteboardTypeRTF] isEqual:rtf]) return NO;
        latest=[view beginPointerClipboardGesture];
        [target clearContents]; [target setString:@"이후에 복사한 값" forType:NSPasteboardTypeString];
        if (![picture writeToURL:clipFile(view.session,@"out",latest) atomically:YES]) return NO;
        view.pointerCopyDeadline-=0.25;
        [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
        if (view.pointerClipboardID || ![[target stringForType:NSPasteboardTypeString] isEqual:@"이후에 복사한 값"]) return NO;
        [view beginPointerClipboardGesture]; [view pollClipboard:view.pointerCopyDeadline+1];
        if (view.pointerClipboardID) return NO;

        latest=[view beginPointerClipboardGesture]; view.pointerCopyDeadline-=.25;
        [view acceptClipboard:@{@"clip":older,@"gesture":older,@"packet":picture}];
        if (!view.pointerClipboardID || view.pointerCopyPacket || !view.imageNotice.hidden) return NO;
        [view acceptClipboard:@{@"clip":latest,@"gesture":latest,@"packet":picture}];
        if (view.pointerClipboardID || view.pointerCopyPacket || view.imageNotice.hidden ||
            ![[target dataForType:NSPasteboardTypePNG] isEqual:png]) return NO;
        newerGeneration=target.changeCount;
        [view acceptClipboard:@{@"clip":latest,@"gesture":latest,@"packet":picture}];
        [view pollClipboard:view.imageNoticeDeadline+.1];
        if (!view.imageNotice.hidden || target.changeCount!=newerGeneration) return NO;
        view.awaitingCopy=YES; view.copyTime=NSProcessInfo.processInfo.systemUptime;
        view.clipboardRequestID=NSUUID.UUID.UUIDString; view.copyBoardChange=newerGeneration; view.copyEarlyEmptyChange=newerGeneration;
        [view acceptClipboard:@{@"clip":view.clipboardRequestID,@"packet":picture}];
        if (!view.awaitingCopy || !view.keyboardCopyPacket) return NO;
        [view pollClipboard:view.copyTime+13];
        if (view.awaitingCopy || view.keyboardCopyPacket || target.changeCount!=newerGeneration) return NO;
        // Excel ranges expose a bitmap preview even if their primary representation is a table.
        view.documentFamily=@"excel"; view.awaitingCopy=YES; view.copyTime=NSProcessInfo.processInfo.systemUptime-.25;
        view.copyBoardChange=target.changeCount; view.copyEarlyEmptyChange=view.copyBoardChange;
        view.clipboardRequestID=NSUUID.UUID.UUIDString;
        [target clearContents]; [view acceptClipboard:@{@"clip":view.clipboardRequestID,@"packet":packet}];
        if (view.awaitingCopy || ![[target dataForType:NSPasteboardTypeRTF] isEqual:rtf] || !view.imageNotice.hidden) return NO;
        // Trace from a live Excel formula copy: clear, plain text, two clears.
        // Restore the verified payload only when the intermediate text matches.
        for (NSString *interim in @[plain,@"a different Mac copy"]) {
            view.awaitingCopy=YES; view.copyTime=NSProcessInfo.processInfo.systemUptime-.25;
            view.copyBoardChange=target.changeCount; view.copyEarlyEmptyChange=view.copyBoardChange;
            view.clipboardRequestID=NSUUID.UUID.UUIDString; view.keyboardPlainPreview=nil;
            [target clearContents]; [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
            [target clearContents]; [target setString:interim forType:NSPasteboardTypeString];
            [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
            [target clearContents]; [target clearContents];
            [view acceptClipboard:@{@"clip":view.clipboardRequestID,@"packet":packet}];
            view.copyTime=NSProcessInfo.processInfo.systemUptime-.7;
            [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
            if (view.awaitingCopy || ([interim isEqual:plain] != [[target dataForType:NSPasteboardTypeRTF] isEqual:rtf])) return NO;
        }
        // Repeated Excel copies can advance five or more generations: initial
        // clears, plain LF, PNG, empty. Each rich result belongs to its own UUID.
        NSString *windowsText=@"D4 formatted\r\n", *spiceText=@"D4 formatted\n";
        NSData *htmlCell=[@"<b>D4 formatted</b>" dataUsingEncoding:NSUTF8StringEncoding];
        NSData *cell=makeClipboardPacket(ClipHTML,windowsText,htmlCell);
        for (NSUInteger trial=0;trial<3;trial++) {
            view.publishedClipboardPacket=nil;
            NSString *request=NSUUID.UUID.UUIDString;
            view.awaitingCopy=YES; view.copyTime=NSProcessInfo.processInfo.systemUptime-.25;
            view.clipboardRequestID=request;
            view.copyBoardChange=target.changeCount; view.copyEarlyEmptyChange=view.copyBoardChange;
            for (NSUInteger i=0;i<2+trial;i++) [target clearContents];
            [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
            [target clearContents]; [target setString:spiceText forType:NSPasteboardTypeString];
            [view sampleClipboardPreview:nil];
            [target clearContents]; [target setData:png forType:NSPasteboardTypePNG];
            [view sampleClipboardPreview:nil];
            [target clearContents];
            if (target.changeCount-view.copyBoardChange<5) return NO;
            [view acceptClipboard:@{@"clip":request,@"packet":cell}];
            if (view.awaitingCopy || ![[target stringForType:officeClipboardOrigin] isEqual:request] ||
                ![[target dataForType:NSPasteboardTypeHTML] isEqual:htmlCell] ||
                ![[target stringForType:NSPasteboardTypeString] isEqual:windowsText]) return NO;
        }
        // If the authenticated packet won the race first, a *matching* late
        // plain/bitmap/empty burst can be repaired once. The PNG stays intact.
        NSString *settledID=view.publishedClipboardID;
        now=NSProcessInfo.processInfo.systemUptime;
        [target clearContents]; [target setString:spiceText forType:NSPasteboardTypeString]; [view sampleClipboardPreview:nil];
        [target clearContents]; [target setData:png forType:NSPasteboardTypePNG]; [view sampleClipboardPreview:nil];
        if (![[target dataForType:NSPasteboardTypePNG] isEqual:png]) return NO;
        [target clearContents]; [view pollClipboard:now+.08]; [view pollClipboard:now+.16];
        if (![[target stringForType:officeClipboardOrigin] isEqual:settledID] ||
            ![[target dataForType:NSPasteboardTypeHTML] isEqual:htmlCell]) return NO;
        // A plain-only echo may be the last format SPICE delivers. A copy
        // in a different Mac app can have the very same text and must stay plain.
        for (NSNumber *switchApp in @[@NO,@YES]) {
            NSString *request=NSUUID.UUID.UUIDString;
            view.awaitingCopy=YES; view.copyTime=NSProcessInfo.processInfo.systemUptime-.25;
            view.clipboardRequestID=request;
            view.copyBoardChange=target.changeCount; view.copyEarlyEmptyChange=view.copyBoardChange;
            [view acceptClipboard:@{@"clip":request,@"packet":cell}];
            if (![[target stringForType:officeClipboardOrigin] isEqual:request]) return NO;
            now=NSProcessInfo.processInfo.systemUptime;
            [target clearContents]; [target setString:spiceText forType:NSPasteboardTypeString];
            [view pollClipboard:now];
            view.anotherAppActive=switchApp.boolValue;
            [view pollClipboard:now+.25];
            if (switchApp.boolValue) {
                if ([target dataForType:NSPasteboardTypeHTML] || [target stringForType:officeClipboardOrigin] ||
                    ![[target stringForType:NSPasteboardTypeString] isEqual:spiceText]) return NO;
            } else if (![[target stringForType:officeClipboardOrigin] isEqual:request] ||
                       ![[target dataForType:NSPasteboardTypeHTML] isEqual:htmlCell]) return NO;
            view.anotherAppActive=NO;
        }
        // Extra unobserved clears or an intervening Mac image with HTML
        // cannot authorize replacing the board, even after a valid preview.
        for (NSNumber *otherCopy in @[@NO,@YES]) {
            view.awaitingCopy=YES; view.copyTime=NSProcessInfo.processInfo.systemUptime-.25;
            view.clipboardRequestID=NSUUID.UUID.UUIDString;
            view.copyBoardChange=target.changeCount; view.copyEarlyEmptyChange=view.copyBoardChange;
            if (otherCopy.boolValue) {
                [target clearContents]; [target setString:spiceText forType:NSPasteboardTypeString]; [view sampleClipboardPreview:nil];
                [target clearContents]; [target setData:png forType:NSPasteboardTypePNG];
                [target setString:@"<img>" forType:NSPasteboardTypeHTML]; [view sampleClipboardPreview:nil];
            }
            for (NSUInteger i=0;i<6;i++) [target clearContents];
            [view acceptClipboard:@{@"clip":view.clipboardRequestID,@"packet":cell}];
            view.copyTime=NSProcessInfo.processInfo.systemUptime-.7;
            [view pollClipboard:NSProcessInfo.processInfo.systemUptime];
            if (view.awaitingCopy || target.types.count) return NO;
        }
        // Browser image copies may offer a plain URL and HTML alongside PNG.
        [source clearContents]; [source setData:png forType:NSPasteboardTypePNG];
        [source setString:@"a picture" forType:NSPasteboardTypeString]; [source setString:@"<img alt='a picture'>" forType:NSPasteboardTypeHTML];
        NSData *browserImage=packetFromPasteboard(source,YES);
        if (!completeClipboardPacket(browserImage) || ((const uint8_t *)browserImage.bytes)[4]!=ClipPNG) return NO;
        [source clearContents];
        NSString *html=@"<b>한글</b>";
        [source setString:html forType:NSPasteboardTypeHTML];
        if (!publishClipboardPacket(packetFromPasteboard(source,NO),target,nil) ||
            ![[target stringForType:NSPasteboardTypeHTML] isEqual:html]) return NO;
        int fd=open(file.fileSystemRepresentation,O_CREAT|O_EXCL|O_WRONLY,0600);
        if (fd<0) return NO;
        BOOL oversized=ftruncate(fd,clipLimit+14)==0; close(fd);
        if (!oversized || readClipFile(file,clipLimit+13) || clipFile(file,@"in",@"../../contents")) return NO;
        NSData *badPNG=[@"not PNG" dataUsingEncoding:NSUTF8StringEncoding];
        return !publishClipboardPacket(makeClipboardPacket(ClipPNG,nil,badPNG),target,nil);
    } @finally {
        [source releaseGlobally]; [target releaseGlobally]; [fm removeItemAtURL:file error:nil];
    }
}

static BOOL checkViewerLocale(void) {
    [NSApplication sharedApplication];
    DocumentView *view = [DocumentView new];
    view.documentFamily = @"hwp";
    view.newHangulDocument = YES;
    view.initialWorkName = @"한글 새 문서";
    view.guestLaunchMessage = @"Windows로 문서를 복사하고 있어요…";
    [view languageChanged:nil];
    NSArray *expected = @{
        @"ko":@[@"파일", @"새 문서", @"한글 새 문서", @"Windows로 문서를 복사하고 있어요…", @"한글 단축키 설정…"],
        @"en":@[@"File", @"New Document", @"New Hangul Document", @"Copying the document to Windows…", @"Hangul Keyboard Shortcuts…"],
        @"zh-Hans":@[@"文件", @"新建文档", @"新建 Hangul 文档", @"正在将文档复制到 Windows…", @"Hangul 键盘快捷键…"],
        @"zh-Hant":@[@"檔案", @"新增文件", @"新增 Hangul 文件", @"正在將文件拷貝到 Windows…", @"Hangul 鍵盤快速鍵…"],
        @"ja":@[@"ファイル", @"新規書類", @"新規 Hangul 書類", @"書類を Windows にコピー中…", @"Hangul のキーボードショートカット…"],
        @"es":@[@"Archivo", @"Nuevo documento", @"Nuevo documento de Hangul", @"Copiando el documento a Windows…", @"Funciones rápidas de Hangul…"],
        @"de":@[@"Ablage", @"Neues Dokument", @"Neues Hangul-Dokument", @"Dokument wird nach Windows kopiert…", @"Tastaturkurzbefehle für Hangul…"]
    }[PXLanguage()];
    if (!expected || ![[NSApp.mainMenu itemWithTitle:expected[0]].submenu itemWithTitle:expected[1]] ||
        ![[view displayDocumentName] isEqual:expected[2]] || ![[view waitingStatus] isEqual:expected[3]] ||
        ![[NSApp.mainMenu itemAtIndex:0].submenu itemWithTitle:expected[4]]) return NO;
    view.guestLaunchMessage=@"sample.exe: 0x123";
    if (![[view waitingStatus] isEqual:view.guestLaunchMessage]) return NO;
    view.workingName = @"예산 Revenue.hwpx";
    return [[view displayDocumentName] isEqual:view.workingName];
}

int main(void) {
    @autoreleasepool {
        if (!checkViewerLocale()) { NSLog(@"Viewer menu or status localization failed"); return 1; }
        if (!checkDisplayQuality()) { NSLog(@"Display scaling, transport default or viewport acknowledgement failed"); return 1; }
        if (!checkDocumentIcons()) { NSLog(@"Document family or titlebar icon test failed"); return 1; }
        if (!checkDocumentClose()) { NSLog(@"Document close acknowledgement test failed"); return 1; }
        if (!checkHangulInput()) { NSLog(@"Hangul gesture, caret and shortcut test failed"); return 1; }
        if (!checkChildDocuments()) { NSLog(@"Child document discovery test failed"); return 1; }
        if (!checkOfficeClipboard()) { NSLog(@"Native clipboard format or limit test failed"); return 1; }
        if (!checkPeerClipboard()) { NSLog(@"Copying between viewer sessions failed"); return 1; }
        InputProbe *view = [InputProbe new];
        view.recorded = [NSMutableArray array];
        NSMutableAttributedString *composition = [[NSMutableAttributedString alloc] initWithString:@"한"];
        NSRange replacement = NSMakeRange(NSNotFound, 0);
        [view insertText:composition replacementRange:replacement];
        [composition.mutableString setString:@"글"];
        [view insertText:composition replacementRange:replacement];
        [composition.mutableString setString:@""];

        // The input method has already reused its buffer when the socket serializes the events.
        NSArray *expected = @[@{@"type":@"text", @"text":@"한"}, @{@"type":@"text", @"text":@"글"}];
        if (![view.recorded isEqual:expected]) {
            NSLog(@"Expected %@, got %@", expected, view.recorded);
            return 1;
        }
        // macOS uses one Save As shortcut for both apps, which have different Windows shortcuts.
        NSEvent *saveAs = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
            modifierFlags:NSEventModifierFlagCommand|NSEventModifierFlagShift timestamp:0 windowNumber:0
            context:nil characters:@"S" charactersIgnoringModifiers:@"s" isARepeat:NO keyCode:1];
        for (NSString *name in @[@"샘플.hwpx", @"sample.docx"]) {
            [view.recorded removeAllObjects];
            view.documentName = name;
            view.hangulDocument = [name.pathExtension isEqual:@"hwpx"];
            NSArray *keys = [name.pathExtension isEqual:@"hwpx"]
                ? @[keyEvent(18,YES),keyEvent('V',YES),keyEvent('V',NO),keyEvent(18,NO)]
                : @[keyEvent(123,YES),keyEvent(123,NO)];
            if (![view shortcut:saveAs] || ![view.recorded isEqual:keys]) return 1;
        }
        NSEvent *newDoc=[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
            modifierFlags:NSEventModifierFlagCommand timestamp:0 windowNumber:0 context:nil
            characters:@"n" charactersIgnoringModifiers:@"n" isARepeat:NO keyCode:45];
        view.hangulDocument=YES; view.documentName=@"빈 문서 2"; view.token=@"window";
        [view.recorded removeAllObjects];
        if (![view shortcut:newDoc] ||
            ![view.recorded isEqual:@[keyEvent(18,YES),keyEvent('N',YES),keyEvent('N',NO),keyEvent(18,NO)]]) return 1;
        [view.recorded removeAllObjects]; view.dialogFrame=YES;
        if (![view shortcut:newDoc] || view.recorded.count) return 1;
        view.dialogFrame=NO;
        view.hangulDocument=NO;
        for (NSString *family in @[@"word",@"excel",@"powerpoint"]) {
            view.documentFamily=family; [view.recorded removeAllObjects];
            if (![view shortcut:newDoc] || ![view.recorded isEqual:@[family]]) return 1;
            view.dialogFrame=YES; [view shortcut:newDoc]; view.dialogFrame=NO;
            if (view.recorded.count!=1) return 1;
        }
        [view.recorded removeAllObjects]; view.hangulDocument=YES;
        if (![view shortcut:saveAs] ||
            ![view.recorded isEqual:@[keyEvent(18,YES),keyEvent('V',YES),keyEvent('V',NO),keyEvent(18,NO)]]) return 1;
        // A dialog and its dropdown both fit inside the Mac window. Keep the dialog in place.
        view.frame = NSMakeRect(0,0,900,700);
        view.frameImage = [[NSImage alloc] initWithSize:NSMakeSize(400,300)];
        view.dialogFrame = YES;
        view.guestDpi = 96;
        view.pixels = NSMakeSize(400,300);
        view.baseRect = NSMakeRect(0,0,400,300);
        NSRect parent = view.imageRect;
        view.pixels = NSMakeSize(530,360);
        view.baseRect = NSMakeRect(80,60,400,300);
        NSRect menu = view.imageRect;
        NSPoint origin = NSMakePoint(NSMinX(menu)+80,NSMinY(menu)+60);
        if (!NSEqualPoints(origin,parent.origin) || !NSContainsRect(view.bounds,menu)) {
            NSLog(@"Dialog moved when its dropdown opened: %@ -> %@",NSStringFromRect(parent),NSStringFromRect(menu));
            return 1;
        }
        // Opening a ribbon must preserve the document's Retina scale if the popup fits inside it.
        view.dialogFrame = NO;
        view.pixels = NSMakeSize(450,350);
        view.baseRect = NSMakeRect(0,0,450,350);
        view.guestDpi = 192;
        view.resizableFrame = NO;
        if (!NSEqualRects(view.imageRect,view.bounds)) return 1;

        [view.recorded removeAllObjects];
        [view mouseDown:pointer(NSEventTypeLeftMouseDown,NSEventModifierFlagShift)];
        [view mouseDragged:pointer(NSEventTypeLeftMouseDragged,NSEventModifierFlagShift)];
        [view mouseUp:pointer(NSEventTypeLeftMouseUp,0)]; // Shift released before the button.
        [view mouseDown:pointer(NSEventTypeLeftMouseDown,0)];
        [view mouseUp:pointer(NSEventTypeLeftMouseUp,0)];
        [view mouseDown:pointer(NSEventTypeLeftMouseDown,NSEventModifierFlagControl|NSEventModifierFlagShift)];
        [view mouseUp:pointer(NSEventTypeLeftMouseUp,0)];
        if (![[view.recorded valueForKey:@"shift"] isEqual:@[@YES,@YES,@NO,@NO,@NO,@NO,@NO]] ||
            ![[view.recorded valueForKey:@"button"] isEqual:@[@"left",@"left",@"left",@"left",@"left",@"right",@"right"]]) {
            NSLog(@"Unexpected modified mouse event sequence: %@",view.recorded);
            return 1;
        }
    }
    return 0;
}
