// Windows announces a new editor window to the viewer whose input opened it.
#import <Cocoa/Cocoa.h>
#import <sys/file.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <unistd.h>

static BOOL childUUID(NSString *value) {
    return [value isKindOfClass:NSString.class] && value.length==36 && [[NSUUID alloc] initWithUUIDString:value]!=nil;
}

static BOOL childPathIs(NSURL *url, mode_t type) {
    struct stat info;
    return lstat(url.fileSystemRepresentation,&info)==0 && (info.st_mode&S_IFMT)==type;
}

static NSDictionary *childMetadata(NSURL *url) {
    struct stat info;
    if (lstat(url.fileSystemRepresentation,&info) || !S_ISREG(info.st_mode) || info.st_size>8192) return nil;
    NSData *data=[NSData dataWithContentsOfURL:url];
    id value=data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}

static NSDictionary *childDocumentRequest(NSURL *session, NSString *parentID) {
    NSURL *root=session.URLByDeletingLastPathComponent;
    NSString *identifier=session.lastPathComponent;
    if (!childUUID(identifier) || !childUUID(parentID) || [identifier caseInsensitiveCompare:parentID]==NSOrderedSame ||
        ![root.lastPathComponent isEqual:@"Parallex View"] || !childPathIs(root,S_IFDIR) ||
        !childPathIs(session,S_IFDIR) || !childPathIs([session URLByAppendingPathComponent:@"input"],S_IFDIR)) return nil;
    NSDictionary *request=childMetadata([session URLByAppendingPathComponent:@"request.json"]);
    NSString *title=request[@"title"];
    NSURL *parent=[root URLByAppendingPathComponent:parentID isDirectory:YES];
    if (!childPathIs(parent,S_IFDIR)) return nil;
    NSDictionary *source=childMetadata([parent URLByAppendingPathComponent:@"request.json"]);
    NSString *family=request[@"family"];
    if (![request[@"session"] isEqual:identifier] || ![request[@"parentSession"] isEqual:parentID] ||
        ![source[@"session"] isEqual:parentID] || ![source[@"family"] isEqual:family] ||
        ![@[@"hwp",@"word",@"excel",@"powerpoint"] containsObject:family] ||
        ![title isKindOfClass:NSString.class] || !title.length || title.length>255 ||
        [title rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound ||
        [title containsString:@"/"] || [title containsString:@"\\"]) return nil;
    return request;
}

// A second launch can race the first after a viewer restart. A process-lifetime
// file lock makes claiming the child atomic and releases automatically on a crash.
static NSFileHandle *childViewerLease(NSURL *session, BOOL create) {
    NSURL *url=[session URLByAppendingPathComponent:@"viewer-ready"];
    int fd=open(url.fileSystemRepresentation,O_RDWR|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK|(create?O_CREAT:0),0600);
    if (fd<0) return nil;
    struct stat info;
    if (fstat(fd,&info) || !S_ISREG(info.st_mode) || flock(fd,LOCK_EX|LOCK_NB)) { close(fd); return nil; }
    return [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
}

@interface ChildDocumentLauncher : NSObject
@property(strong) NSURL *parent;
@property(strong) NSMutableSet<NSString *> *launching;
@property(strong) NSMutableDictionary<NSString *,NSRunningApplication *> *started;
- (void)poll;
- (void)launch:(NSURL *)session title:(NSString *)title;
@end

@implementation ChildDocumentLauncher
- (instancetype)init {
    self=[super init];
    if (self) { _launching=[NSMutableSet set]; _started=[NSMutableDictionary dictionary]; }
    return self;
}
- (void)poll {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSString *parentID=self.parent.lastPathComponent;
    for (NSString *name in [fm contentsOfDirectoryAtPath:self.parent.path error:nil]) {
        if (name.length!=49 || ![name hasPrefix:@"new-doc-"] || ![name hasSuffix:@".json"]) continue;
        NSString *identifier=[name substringWithRange:NSMakeRange(8,36)];
        if (!childUUID(identifier) || [self.launching containsObject:identifier]) continue;
        NSURL *notice=[self.parent URLByAppendingPathComponent:name];
        NSURL *session=[self.parent.URLByDeletingLastPathComponent URLByAppendingPathComponent:identifier isDirectory:YES];
        NSDictionary *request=childDocumentRequest(session,parentID);
        if (!request || ![childMetadata(notice)[@"session"] isEqual:identifier]) continue;
        if ([fm fileExistsAtPath:[session URLByAppendingPathComponent:@"closed"].path] ||
            [fm fileExistsAtPath:[session URLByAppendingPathComponent:@"document-closed"].path]) {
            [self.started removeObjectForKey:identifier];
            [fm removeItemAtURL:notice error:nil];
            continue;
        }
        // A macOS privacy prompt can suspend the process before it acquires the lease.
        NSRunningApplication *app=self.started[identifier];
        if (app && !app.terminated) continue;
        [self.started removeObjectForKey:identifier];
        if ([fm fileExistsAtPath:[session URLByAppendingPathComponent:@"viewer-ready"].path]) {
            NSFileHandle *lease=childViewerLease(session,NO);
            if (!lease) continue;
            [lease closeFile]; // The previous child crashed. Launch a replacement for its same session.
        }
        [self launch:session title:request[@"title"]];
    }
}
- (void)launch:(NSURL *)session title:(NSString *)title {
    NSURL *app=NSBundle.mainBundle.bundleURL;
    if (![NSBundle.mainBundle.bundleIdentifier isEqual:@"local.parallex.office.viewer"] ||
        ![app.pathExtension isEqual:@"app"]) return;
    NSString *identifier=session.lastPathComponent;
    [self.launching addObject:identifier];
    NSWorkspaceOpenConfiguration *configuration=[NSWorkspaceOpenConfiguration configuration];
    configuration.createsNewApplicationInstance=YES;
    configuration.arguments=@[session.path,title];
    [NSWorkspace.sharedWorkspace openApplicationAtURL:app configuration:configuration
        completionHandler:^(NSRunningApplication *application,NSError *error){
            if (error) NSLog(@"Could not open new document window: %@",error.localizedDescription);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{
                if (application && !application.terminated) self.started[identifier]=application;
                [self.launching removeObject:identifier];
            });
        }];
}
@end
