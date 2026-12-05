#import <Cocoa/Cocoa.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <WebKit/WebKit.h>
#import "OpenWindows.h"
#import "../Language.h"

static void runHomeTool(NSURL *executable, NSArray *arguments, void (^completion)(BOOL,NSString *)) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        NSTask *task = [NSTask new];
        task.executableURL = executable;
        task.arguments = arguments;
        task.standardInput = NSFileHandle.fileHandleWithNullDevice;
        NSPipe *pipe = [NSPipe pipe];
        task.standardOutput = pipe;
        task.standardError = pipe;
        NSError *error = nil;
        BOOL ok = [task launchAndReturnError:&error];
        NSString *result = error.localizedDescription;
        if (ok) {
            NSData *bytes = [pipe.fileHandleForReading readDataToEndOfFile];
            [task waitUntilExit];
            result = [[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding]
                stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            ok = task.terminationReason == NSTaskTerminationReasonExit && task.terminationStatus == 0;
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(ok,result ?: @""); });
    });
}

@interface Panel : NSObject <NSApplicationDelegate, WKNavigationDelegate, WKScriptMessageHandler, WKURLSchemeHandler>
@property(strong) NSWindow *window;
@property(strong) WKWebView *web;
@property(nonatomic) BOOL actionsBusy;
@property BOOL isHome, pageReady, listPending, refreshAgain, adopted;
@property NSUInteger powerRevision;
@property(strong) NSTimer *titleTimer;
@property(strong) id lastList;
@property(copy) NSString *pageName;
@property(copy) NSString *title;
@property(copy) NSString *displayLanguage;
@property(copy) NSDictionary *panelCatalog;
@property(strong) NSURL *pageURL;
@end

@implementation Panel

- (instancetype)init {
    self = [super init];
    if (self) {
        _isHome = [[NSBundle.mainBundle objectForInfoDictionaryKey:@"ParallexPage"] isEqual:@"Home"];
        _pageName = _isHome ? @"Home" : @"Welcome";

        _pageURL = [NSURL URLWithString:_isHome ? @"parallex-home://local/Home.html" : @"parallex-guide://local/Welcome.html"];
    }
    return self;
}

- (BOOL)isBundledPage:(NSURL *)url {
    if (!url) return NO;
    NSURLComponents *parts = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    parts.fragment = nil;
    return [parts.URL isEqual:self.pageURL];
}

// WebKit can read the packaged page and its language script under exact URLs.
- (void)webView:(WKWebView *)web startURLSchemeTask:(id<WKURLSchemeTask>)task {
    NSURL *url = task.request.URL;
    NSData *page = nil;
    BOOL script = [url isEqual:[NSURL URLWithString:@"PanelLanguage.js" relativeToURL:self.pageURL].absoluteURL];
    if (web == self.web && (script || [self isBundledPage:url]) && [task.request.HTTPMethod isEqual:@"GET"]) {
        NSURL *file = [NSBundle.mainBundle URLForResource:script ? @"PanelLanguage" : self.pageName withExtension:script ? @"js" : @"html"];
        if (file) page = [NSData dataWithContentsOfURL:file];
    }
    if (!page.length) {
        [task didFailWithError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorResourceUnavailable userInfo:nil]];
        return;
    }
    NSDictionary *headers = @{
        @"Content-Type": script ? @"text/javascript; charset=utf-8" : @"text/html; charset=utf-8",
        @"Content-Security-Policy": [NSString stringWithFormat:@"default-src 'none'; script-src 'unsafe-inline' %@:; style-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'; frame-src 'none'", self.pageURL.scheme],
        @"X-Content-Type-Options": @"nosniff"
    };
    [task didReceiveResponse:[[NSHTTPURLResponse alloc] initWithURL:url statusCode:200 HTTPVersion:@"HTTP/1.1" headerFields:headers]];
    [task didReceiveData:page];
    [task didFinish];
}

- (void)webView:(WKWebView *)web stopURLSchemeTask:(id<WKURLSchemeTask>)task {
    // Both bundled resources are delivered synchronously.
}

- (void)webView:(WKWebView *)web decidePolicyForNavigationAction:(WKNavigationAction *)action
    decisionHandler:(void (^)(WKNavigationActionPolicy))decide {
    BOOL allow = web == self.web && action.targetFrame.isMainFrame && [self isBundledPage:action.request.URL]
        && [action.request.HTTPMethod isEqual:@"GET"] && !action.shouldPerformDownload;
    decide(allow ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}

- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    if (controller != self.web.configuration.userContentController || message.webView != self.web ||
        ![message.name isEqual:@"parallex"] || !message.frameInfo.isMainFrame || ![self isBundledPage:message.frameInfo.request.URL] ||
        ![self isBundledPage:self.web.URL] || ![message.body isKindOfClass:NSString.class]) return;
    [self performAction:message.body];
}

- (void)showError:(NSString *)title details:(NSString *)details {
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    alert.informativeText = details;
    [alert addButtonWithTitle:PXL(@"확인", @"OK")];
    [alert beginSheetModalForWindow:self.window completionHandler:nil];
}

- (void)setActionsBusy:(BOOL)busy {
    _actionsBusy = busy;
    self.window.subtitle = busy ? PXL(@"작업 진행 중", @"Working…") : @"";
    if (self.isHome) {
        [self.web evaluateJavaScript:busy ? @"window.setParallexBusy?.(true)" : @"window.setParallexBusy?.(false)" completionHandler:nil];
    }
}

- (void)chooseDocumentsWithApplication:(NSBundle *)app {
    NSMutableOrderedSet<UTType *> *types = [NSMutableOrderedSet orderedSet];
    for (NSDictionary *entry in [app objectForInfoDictionaryKey:@"CFBundleDocumentTypes"]) {
        for (NSString *extension in entry[@"CFBundleTypeExtensions"]) {
            UTType *type = [UTType typeWithFilenameExtension:extension];
            if (type) [types addObject:type];
        }
    }
    if (types.count == 0) {
        [self showError:PXL(@"지원하는 문서 형식을 찾을 수 없어요", @"No supported document types found") details:PXL(@"Parallex를 다시 설치한 뒤 열어 주세요.", @"Reinstall Parallex and open it again.")];
        return;
    }

    NSOpenPanel *picker = NSOpenPanel.openPanel;
    picker.message = PXL(@"Windows에서 열 문서를 선택하세요.", @"Choose the documents to open in Windows.");
    picker.prompt = PXL(@"열기", @"Open");
    picker.canChooseDirectories = NO;
    picker.canChooseFiles = YES;
    picker.allowsMultipleSelection = YES;
    picker.allowedContentTypes = types.array;
    [self setActionsBusy:YES];
    self.window.subtitle = PXL(@"문서 선택 중", @"Choosing documents…");
    [picker beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK || !picker.URLs.count) {
            [self setActionsBusy:NO];
            return;
        }
        self.window.subtitle = PXL(@"문서 여는 중", @"Opening documents…");
        [NSWorkspace.sharedWorkspace openURLs:picker.URLs withApplicationAtURL:app.bundleURL
            configuration:[NSWorkspaceOpenConfiguration configuration]
            completionHandler:^(__unused NSRunningApplication *application, NSError *error) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self setActionsBusy:NO];
                    if (error) [self showError:PXL(@"문서를 열 수 없어요", @"Couldn’t open the document") details:error.localizedDescription];
                });
            }];
    }];
}

// Writes to the page use WebKit's structured arguments so filenames remain data.
- (void)refreshOpenWindows {
    if (!self.pageReady || !self.isHome || !(self.window.occlusionState & NSWindowOcclusionStateVisible)) return;
    if (self.listPending) { self.refreshAgain = YES; return; }
    self.listPending = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        NSArray *rows = openDocumentRows();
        dispatch_async(dispatch_get_main_queue(), ^{
            self.listPending = NO;
            if (!self.pageReady || !(self.window.occlusionState & NSWindowOcclusionStateVisible)) return;
            id snapshot = rows ?: NSNull.null;
            if (![self.lastList isEqual:snapshot]) {
                self.lastList = snapshot;
                [self.web callAsyncJavaScript:@"window.updateOpenWindows?.(rows)"
                    arguments:@{@"rows":snapshot} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:nil];
            }
            if (rows && !rows.count) {
                [self.titleTimer invalidate];
                self.titleTimer = nil;
            } else if (!self.titleTimer) {
                // Launch/exit notifications handle membership. Only refresh titles while visible.
                self.titleTimer = [NSTimer scheduledTimerWithTimeInterval:3 repeats:YES block:^(__unused NSTimer *timer) {
                    [self refreshOpenWindows];
                }];
                self.titleTimer.tolerance = 0.8;
            }
            if (self.refreshAgain) {
                self.refreshAgain = NO;
                [self refreshOpenWindows];
            }
        });
    });
}

- (void)viewerChanged:(NSNotification *)notification {
    NSRunningApplication *app = notification.userInfo[NSWorkspaceApplicationKey];
    if ([app.bundleIdentifier isEqual:@"local.parallex.office.viewer"]) [self refreshOpenWindows];
}

- (void)visibilityChanged:(NSNotification *)notification {
    if (self.window.occlusionState & NSWindowOcclusionStateVisible) [self refreshOpenWindows];
    else { [self.titleTimer invalidate]; self.titleTimer = nil; }
}

- (NSURL *)resourcesDirectory {
    NSURL *resources = NSBundle.mainBundle.bundleURL.URLByDeletingLastPathComponent;
    NSURL *contents = resources.URLByDeletingLastPathComponent;
    NSBundle *app = [NSBundle bundleWithURL:contents.URLByDeletingLastPathComponent];
    if (![resources.lastPathComponent isEqual:@"Resources"] || ![contents.lastPathComponent isEqual:@"Contents"] ||
        ![app.bundleIdentifier isEqual:@"local.parallex.office"]) return nil;
    return resources;
}

- (void)runPower:(NSArray *)args completion:(void (^)(BOOL,NSString *))completion {
    NSURL *resources = [self resourcesDirectory];
    if (!resources) { completion(NO,PXL(@"Parallex 앱을 다시 열어 주세요.", @"Reopen the Parallex app.")); return; }
    NSArray *arguments = [@[[resources URLByAppendingPathComponent:@"power.rb"].path] arrayByAddingObjectsFromArray:args];
    runHomeTool([NSURL fileURLWithPath:@"/usr/bin/ruby"], arguments, completion);
}

- (void)refreshPower {
    if (!self.isHome || !self.pageReady) return;
    NSUInteger revision = ++self.powerRevision;
    [self runPower:@[@"get"] completion:^(BOOL ok, NSString *result) {
        if (revision != self.powerRevision || !self.pageReady) return;
        id enabled = ok && [result isEqual:@"true"] ? @YES :
                     ok && [result isEqual:@"false"] ? @NO : NSNull.null;
        [self.web callAsyncJavaScript:@"window.updateAutoPause?.(enabled)" arguments:@{@"enabled":enabled}
                             inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:nil];
    }];
}

- (void)focusOpenDocument:(NSString *)identifier resources:(NSURL *)resources {
    if (![[NSUUID alloc] initWithUUIDString:identifier]) return;
    NSArray *matches = [liveViewers(nil) filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"id == %@",identifier]];
    if (matches.count != 1) {
        [self refreshOpenWindows];
        [self showError:PXL(@"문서 창을 찾을 수 없어요", @"Document window not found") details:PXL(@"홈에서 열린 창 목록을 다시 확인해 주세요.", @"Check the list of open windows in Home.")];
        return;
    }
    NSURL *executable = [[NSBundle bundleWithURL:[resources URLByAppendingPathComponent:@"ParallexViewer.app"]] executableURL];
    if (!executable) { [self showError:PXL(@"문서 창을 찾을 수 없어요", @"Document window not found") details:PXL(@"Parallex를 다시 설치해 주세요.", @"Reinstall Parallex.")]; return; }
    [self setActionsBusy:YES];
    runHomeTool(executable,@[@"--focus-session",matches.firstObject[@"session"]],^(BOOL ok,__unused NSString *output){
        [self setActionsBusy:NO];
        [self refreshOpenWindows];
        if (!ok) [self showError:PXL(@"문서 창을 표시할 수 없어요", @"Couldn’t show the document window") details:PXL(@"문서 창이 열려 있으면 잠시 후 다시 선택하세요.", @"If the document is still open, try selecting it again.")];
    });
}

- (void)refreshLanguage {
    NSString *language = PXLanguage();
    if (![self.displayLanguage isEqual:language]) {
        self.displayLanguage = language;
        NSURL *root = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"locales" isDirectory:YES];
        self.panelCatalog = PXReadCatalog(root, language, @"panels");
        self.title = self.isHome ? PXL(@"Parallex 홈", @"Parallex Home") : PXL(@"Parallex 처음 사용자 안내", @"Parallex Getting Started");
        self.window.title = self.title;
        if (self.actionsBusy) self.window.subtitle = PXL(@"작업 진행 중", @"Working…");
        self.web.accessibilityLabel = self.title;
        [self setUpMenu];
        self.lastList = nil;
    }
    if (self.pageReady) {
        [self.web callAsyncJavaScript:@"if (typeof panelLanguage !== 'undefined') panelLanguage.apply(language, setting, catalog)"
                            arguments:@{@"language":language, @"setting":PXLanguageSetting(), @"catalog":self.panelCatalog ?: @{}}
                              inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:nil];
        [self refreshOpenWindows];
    }
}

- (void)languageChanged:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        PXReloadLanguage();
        [self refreshLanguage];
    });
}

- (void)applicationDidBecomeActive:(NSNotification *)notification {
    PXReloadLanguage();
    [self refreshLanguage];
    [self refreshPower];
}

- (void)performAction:(NSString *)action {
    if ([action hasPrefix:@"language:"]) {
        NSString *setting = [action substringFromIndex:@"language:".length];
        if (!PXSupportedLanguage(setting) && ![setting isEqual:@"system"]) return;
        if (!PXSetLanguageSetting(setting)) {
            [self showError:PXL(@"언어를 저장할 수 없어요", @"Couldn’t save the language setting")
                    details:PXL(@"잠시 후 다시 선택하세요.", @"Try selecting the language again.")];
        }
        [self refreshLanguage];
        return;
    }
    if (self.actionsBusy || self.window.attachedSheet) return;
    NSDictionary *downloads = @{ @"utm-download": @"https://getutm.app/",
        @"windows-download": @"https://www.microsoft.com/software-download/windows11arm64" };
    NSString *address = self.isHome ? nil : downloads[action];
    if (address) {
        if (![NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:address]]) {
            [self showError:PXL(@"다운로드 페이지를 열 수 없어요", @"Couldn’t open the download page") details:[PXL(@"브라우저 주소창에 이 주소를 입력하세요.\n", @"Open this address in your browser.\n") stringByAppendingString:address]];
        }
        return;
    }
    NSArray *allowedActions = self.isHome ?
        @[@"open-document", @"new-hwp", @"new-word", @"new-excel", @"new-powerpoint", @"guide",
          @"install-helpers", @"start-windows", @"printer", @"default-printer", @"snapshots", @"setup",
          @"shutdown-windows", @"vm-status", @"auto-logon", @"auto-logon-status", @"connect-vm", @"large-files", @"show-windows", @"helper-files", @"install-guide"] :
        @[@"create-vm", @"connect-vm", @"show-windows", @"guest-tools", @"install-helpers", @"open-document", @"menu"];
    BOOL focus = self.isHome && [action hasPrefix:@"focus-window:"];
    BOOL power = self.isHome && ( [action isEqual:@"auto-pause-on"] || [action isEqual:@"auto-pause-off"] );
    if (!focus && !power && ![allowedActions containsObject:action]) return;
    // Always use the action runner from the enclosing installation.
    NSURL *resources = [self resourcesDirectory];
    if (!resources) {
        [self showError:PXL(@"Parallex 앱을 찾을 수 없어요", @"Parallex app not found") details:PXL(@"설치된 Parallex 앱을 다시 열어 주세요.", @"Reopen Parallex from your Applications folder.")];
        return;
    }
    if (focus) {
        [self focusOpenDocument:[action substringFromIndex:@"focus-window:".length] resources:resources];
        return;
    }
    if (power) {
        [self setActionsBusy:YES];
        ++self.powerRevision;
        [self runPower:@[@"set",[action isEqual:@"auto-pause-on"] ? @"on" : @"off"] completion:^(BOOL ok,NSString *result){
            [self setActionsBusy:NO];
            [self refreshPower];
            if (!ok) [self showError:PXL(@"자동 일시 정지 설정을 바꿀 수 없어요", @"Couldn’t change the automatic pause setting") details:result];
        }];
        return;
    }
    if (self.isHome && [action isEqual:@"open-document"]) {
        [self chooseDocumentsWithApplication:[NSBundle bundleWithURL:resources.URLByDeletingLastPathComponent.URLByDeletingLastPathComponent]];
        return;
    }
    NSURL *runner = [resources URLByAppendingPathComponent:self.isHome ? @"home-action.applescript" : @"guide-action.applescript"];
    if (![runner checkResourceIsReachableAndReturnError:nil]) {
        [self showError:PXL(@"Parallex 구성 요소를 찾을 수 없어요", @"Parallex component not found") details:PXL(@"Parallex를 다시 설치한 뒤 열어 주세요.", @"Reinstall Parallex and open it again.")];
        return;
    }
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/osascript"];
    task.arguments = @[runner.path, resources.path, action];
    task.standardInput = NSFileHandle.fileHandleWithNullDevice;
    NSPipe *output = [NSPipe pipe];
    task.standardOutput = output;
    task.standardError = output;
    NSError *failure = nil;
    if (![task launchAndReturnError:&failure]) {
        [self showError:PXL(@"작업을 시작할 수 없어요", @"Couldn’t start this action") details:failure.localizedDescription ?: PXL(@"Parallex를 다시 열고 시도하세요.", @"Reopen Parallex and try again.")];
        return;
    }
    [self setActionsBusy:YES];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSMutableData *diagnostic = [NSMutableData data];
        for (;;) {
            NSData *part = [output.fileHandleForReading readDataOfLength:2048];
            if (!part.length) break;
            [diagnostic appendBytes:part.bytes length:MIN(part.length, 4096 - diagnostic.length)];
        }
        [task waitUntilExit];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setActionsBusy:NO];
            NSString *details = [[NSString alloc] initWithData:diagnostic encoding:NSUTF8StringEncoding];
            if (task.terminationReason == NSTaskTerminationReasonExit && task.terminationStatus == 0) {
                NSString *result = [details stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                if ([action isEqual:@"menu"] && [result isEqual:@"done"]) [self.window performClose:nil];
                else if ([action isEqual:@"menu"] && ![result isEqual:@"cancelled"]) {
                    [self showError:PXL(@"Parallex 홈을 열 수 없어요", @"Couldn’t open Parallex Home") details:PXL(@"안내 창에서 ‘Parallex 홈으로’를 다시 선택하세요.", @"Choose Go to Home in the guide and try again.")];
                }
            } else {
                if ([details containsString:@"(-128)"]) return; // User cancelled an AppleScript dialog.
                if (!details.length) details = [NSString stringWithFormat:PXL(@"Parallex를 다시 열고 이 단계를 시도하세요. (종료 코드 %d)", @"Reopen Parallex and try this step again. (Exit code %d)"), task.terminationStatus];
                [self showError:PXL(@"이 단계를 완료할 수 없어요", @"Couldn’t complete this step") details:details];
            }
        });
    });
}

- (WKWebView *)makeWebView {
    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    config.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    config.preferences.tabFocusesLinks = YES;
    config.preferences.javaScriptCanOpenWindowsAutomatically = NO;
    NSData *selection = [NSJSONSerialization dataWithJSONObject:@[PXLanguage(), PXLanguageSetting(), self.panelCatalog ?: @{}] options:0 error:nil];
    NSString *json = [[NSString alloc] initWithData:selection encoding:NSUTF8StringEncoding];
    WKUserScript *language = [[WKUserScript alloc] initWithSource:[@"window.parallexInitialLanguage = " stringByAppendingString:json]
        injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES];
    [config.userContentController addUserScript:language];
    [config setURLSchemeHandler:self forURLScheme:self.pageURL.scheme];
    [config.userContentController addScriptMessageHandler:self name:@"parallex"];
    WKWebView *web = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:config];
    web.navigationDelegate = self;
    web.allowsMagnification = YES;
    [web setAccessibilityLabel:self.title];
    return web;
}

- (void)webView:(WKWebView *)web didFinishNavigation:(WKNavigation *)navigation {
    if (!self.window.firstResponder || self.window.firstResponder == self.window) [self.window makeFirstResponder:web];
    if (self.actionsBusy) [self setActionsBusy:YES];
    self.pageReady = YES;
    self.lastList = nil;
    [self refreshLanguage];
    if (self.isHome) {
        [self refreshPower];
        if (!self.adopted) {
            self.adopted = YES;
            [self runPower:@[@"adopt"] completion:^(BOOL ok, NSString *message) {
                if (!ok) NSLog(@"Parallex idle observer: %@",message);
            }];
        }
    }
}

- (void)webView:(WKWebView *)web didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if ([error.domain isEqual:NSURLErrorDomain] && error.code == NSURLErrorCancelled) return;
    [self showError:self.isHome ? PXL(@"홈을 불러올 수 없어요", @"Couldn’t load Home") : PXL(@"처음 사용자 안내를 불러올 수 없어요", @"Couldn’t load Getting Started")
           details:PXL(@"Parallex 앱을 다시 열어 보세요. 문제가 계속되면 Parallex를 다시 설치하세요.", @"Reopen Parallex. If the problem continues, reinstall the app.")];
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)web {
    self.pageReady = NO;
    [web loadRequest:[NSURLRequest requestWithURL:self.pageURL]];
}

- (void)zoomIn:(id)sender { self.web.pageZoom = MIN(3.0, self.web.pageZoom * 1.2); }
- (void)zoomOut:(id)sender { self.web.pageZoom = MAX(0.5, self.web.pageZoom / 1.2); }
- (void)actualSize:(id)sender { self.web.magnification = 1.0; self.web.pageZoom = 1.0; }
- (void)openDocument:(id)sender { [self performAction:@"open-document"]; }

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    return item.action != @selector(openDocument:) || (!self.actionsBusy && !self.window.attachedSheet);
}

- (void)setUpMenu {
    NSMenu *main = [NSMenu new];
    NSMenu *app = [[NSMenu alloc] initWithTitle:self.title];
    [[main addItemWithTitle:app.title action:nil keyEquivalent:@""] setSubmenu:app];
    [app addItemWithTitle:self.isHome ? PXL(@"Parallex 홈 종료", @"Quit Parallex Home") : PXL(@"처음 사용자 안내 종료", @"Quit Getting Started") action:@selector(terminate:) keyEquivalent:@"q"];
    if (self.isHome) {
        NSMenu *file = [[NSMenu alloc] initWithTitle:PXL(@"파일", @"File")];
        [[main addItemWithTitle:file.title action:nil keyEquivalent:@""] setSubmenu:file];
        [file addItemWithTitle:PXL(@"문서 열기…", @"Open Document…") action:@selector(openDocument:) keyEquivalent:@"o"].target = self;
    }
    NSMenu *edit = [[NSMenu alloc] initWithTitle:PXL(@"편집", @"Edit")];
    [[main addItemWithTitle:edit.title action:nil keyEquivalent:@""] setSubmenu:edit];
    [edit addItemWithTitle:PXL(@"복사", @"Copy") action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:PXL(@"모두 선택", @"Select All") action:@selector(selectAll:) keyEquivalent:@"a"];
    NSMenu *view = [[NSMenu alloc] initWithTitle:PXL(@"보기", @"View")];
    [[main addItemWithTitle:view.title action:nil keyEquivalent:@""] setSubmenu:view];
    [view addItemWithTitle:PXL(@"확대", @"Zoom In") action:@selector(zoomIn:) keyEquivalent:@"+"].target = self;
    NSMenuItem *unshiftedZoom = [view addItemWithTitle:PXL(@"확대", @"Zoom In") action:@selector(zoomIn:) keyEquivalent:@"="];
    unshiftedZoom.target = self;
    unshiftedZoom.hidden = YES;
    unshiftedZoom.allowsKeyEquivalentWhenHidden = YES;
    [view addItemWithTitle:PXL(@"축소", @"Zoom Out") action:@selector(zoomOut:) keyEquivalent:@"-"].target = self;
    [view addItemWithTitle:PXL(@"실제 크기", @"Actual Size") action:@selector(actualSize:) keyEquivalent:@"0"].target = self;
    NSMenu *window = [[NSMenu alloc] initWithTitle:PXL(@"윈도우", @"Window")];
    [[main addItemWithTitle:window.title action:nil keyEquivalent:@""] setSubmenu:window];
    [window addItemWithTitle:PXL(@"창 닫기", @"Close Window") action:@selector(performClose:) keyEquivalent:@"w"];
    [window addItemWithTitle:PXL(@"최소화", @"Minimize") action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    NSApp.mainMenu = main;
    NSApp.windowsMenu = window;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [self refreshLanguage];
    [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(languageChanged:)
        name:@"local.parallex.office.languageChanged" object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(languageChanged:)
        name:NSCurrentLocaleDidChangeNotification object:nil];
    NSRect screen = NSScreen.mainScreen.visibleFrame;
    NSRect frame = NSMakeRect(0, 0, MIN(960, NSWidth(screen) - 32), MIN(self.isHome ? 680 : 720, NSHeight(screen) - 64));
    self.window = [[NSWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
        NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    self.window.title = self.title;
    self.window.releasedWhenClosed = NO;
    self.window.tabbingMode = NSWindowTabbingModeDisallowed;
    self.window.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
    self.window.contentMinSize = NSMakeSize(360, 280);
    [self.window center];
    [self.window setFrameAutosaveName:self.isHome ? @"ParallexHome" : @"ParallexGuide"];
    self.web = [self makeWebView];
    self.window.contentView = self.web;
    [self.window makeFirstResponder:self.web];
    if (self.isHome) {
        NSNotificationCenter *center = NSWorkspace.sharedWorkspace.notificationCenter;
        [center addObserver:self selector:@selector(viewerChanged:) name:NSWorkspaceDidLaunchApplicationNotification object:nil];
        [center addObserver:self selector:@selector(viewerChanged:) name:NSWorkspaceDidTerminateApplicationNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(visibilityChanged:) name:NSWindowDidChangeOcclusionStateNotification object:self.window];
    }
    [self.window makeKeyAndOrderFront:nil];
    [self.web loadRequest:[NSURLRequest requestWithURL:self.pageURL]];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible {
    if (self.window.miniaturized) [self.window deminiaturize:nil];
    [self.window makeKeyAndOrderFront:nil];
    return YES;
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app { return YES; }
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc == 3 && !strcmp(argv[1],"--window-count")) {
            NSString *share = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:argv[2] length:strlen(argv[2])];
            if (!share.isAbsolutePath) return 2;
            NSArray *viewers = liveViewers(share);
            if (!viewers) return 2;
            printf("%lu\n",(unsigned long)viewers.count);
            return 0;
        }
        if (argc == 2 && !strcmp(argv[1],"--utm-running")) {
            puts([NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.utmapp.UTM"].count > 0 ? "true" : "false");
            return 0;
        }
        if (argc == 2 && !strcmp(argv[1],"--utm-active")) {
            NSString *front = NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier;
            if (!front) return 2;
            puts([front isEqual:@"com.utmapp.UTM"] ? "true" : "false");
            return 0;
        }
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) Panel *panel = [Panel new];
        app.delegate = panel;
        [app run];
        (void)panel;
    }
    return 0;
}
