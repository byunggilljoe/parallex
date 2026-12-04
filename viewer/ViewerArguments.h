// Read the session path and display title from an already-running viewer,
// without activating it or requiring Accessibility permission.
#import <Foundation/Foundation.h>
#import <sys/sysctl.h>

static NSArray<NSString *> *viewerArguments(pid_t pid) {
    int mib[] = {CTL_KERN, KERN_PROCARGS2, pid};
    size_t size = 0;
    if (sysctl(mib, 3, NULL, &size, NULL, 0) || size <= sizeof(int)) return nil;
    NSMutableData *data = [NSMutableData dataWithLength:size];
    if (sysctl(mib, 3, data.mutableBytes, &size, NULL, 0) || size <= sizeof(int)) return nil;
    const char *p = data.bytes, *end = p + size;
    int argc = 0;
    memcpy(&argc, p, sizeof(argc));
    p += sizeof(argc);
    while (p < end && *p) ++p; // Executable followed by padding, then argv.
    while (p < end && !*p) ++p;
    NSMutableArray *args = [NSMutableArray array];
    for (int i = 0; i < MIN(argc, 3); i++) {
        const char *nul = memchr(p, 0, end - p);
        if (!nul) return nil;
        if (i > 0) {
            NSString *arg = [[NSString alloc] initWithBytes:p length:nul-p encoding:NSUTF8StringEncoding];
            if (!arg) return nil;
            [args addObject:arg];
        }
        p = nul + 1;
    }
    return args;
}
