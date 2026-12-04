#import <Cocoa/Cocoa.h>
#import <fcntl.h>
#import <sys/stat.h>
#import "../../viewer/ViewerArguments.h"
#import "../Language.h"

// The process is the lifetime of a document window, including when minimized.
// Request folders outlive their viewers and cannot be used as the inventory.
static NSArray<NSDictionary *> *sessionsForViewers(NSArray<NSRunningApplication *> *apps, NSString *share) {
    NSString *root = [share.stringByStandardizingPath stringByAppendingPathComponent:@"Parallex View"];
    NSMutableArray *viewers = [NSMutableArray array];
    for (NSRunningApplication *app in apps) {
        if (app.terminated) continue;
        NSArray *args = viewerArguments(app.processIdentifier);
        if (!args && app.terminated) continue;
        NSString *path = args.firstObject;
        if ([path hasPrefix:@"--focus-"]) continue; // Short-lived focus command.
        NSString *identifier = path.lastPathComponent;
        NSString *directory = path.stringByDeletingLastPathComponent;
        if (!path.isAbsolutePath || ![[NSUUID alloc] initWithUUIDString:identifier] ||
            ![directory.lastPathComponent isEqual:@"Parallex View"]) return nil;
        if (root && [directory.stringByStandardizingPath caseInsensitiveCompare:root] != NSOrderedSame) continue;
        [viewers addObject:@{@"id":identifier, @"session":path, @"display":args.count > 1 ? args[1] : @""}];
    }
    return viewers;
}

static NSArray<NSDictionary *> *liveViewers(NSString *share) {
    return sessionsForViewers([NSRunningApplication runningApplicationsWithBundleIdentifier:@"local.parallex.office.viewer"],share);
}

static NSData *readViewerMetadata(int directory, const char *name, size_t limit) {
    int fd = openat(directory, name, O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK);
    if (fd < 0) return nil;
    struct stat info;
    NSMutableData *data = nil;
    if (fstat(fd,&info) == 0 && S_ISREG(info.st_mode) && info.st_size > 0 && (uint64_t)info.st_size <= limit) {
        data = [NSMutableData dataWithLength:(NSUInteger)info.st_size];
        if (read(fd,data.mutableBytes,data.length) != (ssize_t)data.length) data = nil;
    }
    close(fd);
    return data;
}

static BOOL isDocumentTitle(id title) {
    return [title isKindOfClass:NSString.class] && [title length] > 0 && [title length] <= 255 &&
        [title isEqual:[title lastPathComponent]] && [title rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static NSDictionary *documentListEntry(NSDictionary *viewer) {
    NSString *title = viewer[@"display"];
    NSString *family = nil;
    NSString *path = viewer[@"session"];
    int parent = open(path.stringByDeletingLastPathComponent.fileSystemRepresentation,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC);
    if (parent >= 0) {
        int dir = openat(parent,path.lastPathComponent.fileSystemRepresentation,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC);
        close(parent);
        if (dir >= 0) {
            NSData *data = readViewerMetadata(dir,"request.json",16384);
            id request = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            if ([request isKindOfClass:NSDictionary.class] && [request[@"session"] isEqual:viewer[@"id"]]) {
                family = request[@"family"];
                NSData *bytes = readViewerMetadata(dir,"working-name",2048);
                NSString *name = bytes ? [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] : nil;
                if (isDocumentTitle(name) && ![name isEqual:request[@"title"]]) title = name;
                else if ([request[@"launchBlank"] isEqual:@YES] && [family isEqual:@"hwp"] &&
                         [request[@"title"] isEqual:@"한글 새 문서"])
                    title = PXL(@"한글 새 문서", @"New Hangul Document");
                else if (!isDocumentTitle(title)) title = request[@"title"];
            }
            close(dir);
        }
    }
    if (!isDocumentTitle(title)) title = PXL(@"문서", @"Document");
    if (![@[@"hwp",@"word",@"excel",@"powerpoint"] containsObject:family ?: @""]) {
        NSDictionary *formats = @{@"hwp":@"hwp",@"hwpx":@"hwp",@"doc":@"word",@"docx":@"word",
                                  @"xls":@"excel",@"xlsx":@"excel",@"ppt":@"powerpoint",@"pptx":@"powerpoint"};
        family = formats[title.pathExtension.lowercaseString] ?: ([title isEqual:@"한글 새 문서"] ? @"hwp" : @"");
    }
    return @{@"id":viewer[@"id"], @"title":title, @"family":family};
}

static NSArray *openDocumentRows(void) {
    NSArray *viewers = liveViewers(nil);
    if (!viewers) return nil;
    NSMutableArray *rows = [NSMutableArray arrayWithCapacity:viewers.count];
    for (NSDictionary *viewer in viewers) [rows addObject:documentListEntry(viewer)];
    return [rows sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSComparisonResult order = [a[@"title"] localizedStandardCompare:b[@"title"]];
        return order == NSOrderedSame ? [a[@"id"] compare:b[@"id"]] : order;
    }];
}
