#import "DirectLink.h"
#import <CommonCrypto/CommonHMAC.h>
#import <ImageIO/ImageIO.h>
#import <arpa/inet.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <netinet/tcp.h>
#import <sys/socket.h>
#import <unistd.h>

static NSString *hexBytes(const unsigned char *b, size_t length) {
    NSMutableString *s = [NSMutableString stringWithCapacity:length*2];
    for (size_t n=0; n<length; n++) [s appendFormat:@"%02x",b[n]];
    return s;
}
static NSString *proof(NSData *key, NSString *role, NSString *session, NSString *guest, NSString *host) {
    NSData *data = [[NSString stringWithFormat:@"%@:%@:%@:%@",role,session,guest,host] dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CCHmac(kCCHmacAlgSHA256,key.bytes,key.length,data.bytes,data.length,hash);
    return hexBytes(hash,sizeof(hash));
}
static BOOL readAll(int fd, void *bytes, size_t count) {
    uint8_t *cursor = bytes;
    while (count) {
        ssize_t n = recv(fd,cursor,count,0);
        if (n<0 && errno==EINTR) continue;
        if (n<=0) return NO;
        cursor+=n; count-=(size_t)n;
    }
    return YES;
}
static BOOL writeAll(int fd, const void *bytes, size_t count) {
    const uint8_t *cursor = bytes;
    while (count) {
        ssize_t n=send(fd,cursor,count,0);
        if (n<0 && errno==EINTR) continue;
        if (n<=0) return NO;
        cursor+=n; count-=(size_t)n;
    }
    return YES;
}
static BOOL inlineClipboard(NSDictionary *header) {
    return [header[@"type"] isEqual:@"clipboard"] && [header[@"directClip"] isEqual:@YES];
}
static NSDictionary *receiveRecord(int fd, NSData **body) {
    uint32_t size=0;
    if (!readAll(fd,&size,4)) return nil;
    size=ntohl(size);
    if (!size || size>(body?4194304u:2048u)) return nil;
    NSMutableData *json=[NSMutableData dataWithLength:size];
    if (!readAll(fd,json.mutableBytes,size) || !readAll(fd,&size,4)) return nil;
    size=ntohl(size);
    id result=[NSJSONSerialization JSONObjectWithData:json options:0 error:nil];
    if (![result isKindOfClass:NSDictionary.class]) return nil;
    BOOL clipboard=inlineClipboard(result);
    uint32_t limit=body ? (clipboard ? 24u*1024*1024+13 : 16777216u) : 0;
    if (size>limit || (clipboard && size<13)) return nil;
    if (size) {
        NSMutableData *data=[NSMutableData dataWithLength:size];
        if (!readAll(fd,data.mutableBytes,size)) return nil;
        *body=data;
    }
    return result;
}
static BOOL sendJSON(int fd, NSDictionary *value) {
    NSData *data=[NSJSONSerialization dataWithJSONObject:value options:0 error:nil];
    if (!data.length || data.length>4194304) return NO;
    uint32_t length=htonl((uint32_t)data.length), zero=0;
    NSMutableData *record=[NSMutableData dataWithCapacity:data.length+8];
    [record appendBytes:&length length:4]; [record appendData:data]; [record appendBytes:&zero length:4];
    return writeAll(fd,record.bytes,record.length);
}
static NSImage *decodeFrameImage(NSData *data, NSDictionary *header) {
    CGImageSourceRef source=CGImageSourceCreateWithData((__bridge CFDataRef)data,NULL);
    if (!source) return nil;
    CFStringRef format=CGImageSourceGetType(source);
    if (!format || (!CFEqual(format,CFSTR("public.jpeg")) && !CFEqual(format,CFSTR("public.png")))) {
        CFRelease(source); return nil;
    }
    NSDictionary *properties=CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source,0,NULL));
    NSInteger w=[properties[(__bridge NSString *)kCGImagePropertyPixelWidth] integerValue];
    NSInteger h=[properties[(__bridge NSString *)kCGImagePropertyPixelHeight] integerValue];
    CGImageRef image=NULL;
    if (w>0 && h>0 && w<=8192 && h<=8192 && w*h<=20000000 && w==[header[@"width"] integerValue] && h==[header[@"height"] integerValue]) {
        NSDictionary *options=@{(__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES};
        image=CGImageSourceCreateImageAtIndex(source,0,(__bridge CFDictionaryRef)options);
    }
    CFRelease(source);
    if (!image) return nil;
    NSImage *decoded=[[NSImage alloc] initWithCGImage:image size:NSMakeSize(w,h)];
    CGImageRelease(image);
    return decoded;
}
static BOOL virtualBridge(NSString *name) {
    // Exclude physical and bridged LANs. Shared-mode UTM attaches only vmnet virtual ports.
    if (![name hasPrefix:@"bridge"]) return NO;
    NSTask *task=[NSTask new]; task.executableURL=[NSURL fileURLWithPath:@"/sbin/ifconfig"];
    task.arguments=@[name]; NSPipe *pipe=[NSPipe pipe]; task.standardOutput=pipe;
    if (![task launchAndReturnError:nil]) return NO;
    NSString *config=[[NSString alloc] initWithData:pipe.fileHandleForReading.readDataToEndOfFile encoding:NSUTF8StringEncoding];
    [task waitUntilExit];
    BOOL member=NO;
    for (NSString *line in [config componentsSeparatedByString:@"\n"]) {
        NSString *trim=[line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (![trim hasPrefix:@"member: "]) continue;
        if (![trim hasPrefix:@"member: vmenet"]) return NO;
        member=YES;
    }
    return member && task.terminationStatus==0;
}

@interface LinkPeer : NSObject
@property(assign) int fd;
@end
@implementation LinkPeer
- (void)dealloc { if (_fd>=0) close(_fd); }
@end

@interface DirectLink ()
@property(strong) NSURL *directory;
@property(strong) NSURL *advertisement;
@property(strong) NSData *secret;
@property(strong) LinkPeer *activePeer; // accessed on main thread only
@property(strong) dispatch_queue_t outgoing;
@property(atomic,assign) BOOL stopped;
@property(atomic,assign) int listener;
@end

@implementation DirectLink
- (instancetype)initWithSession:(NSURL *)directory {
    if ((self=[super init])) {
        _directory=directory; _listener=-1;
        _outgoing=dispatch_queue_create("local.parallex.viewer.input",DISPATCH_QUEUE_SERIAL);
        unsigned char secret[32]; arc4random_buf(secret,sizeof(secret));
        _secret=[NSData dataWithBytes:secret length:sizeof(secret)];
    }
    return self;
}
- (void)start {
    if (![[NSUUID alloc] initWithUUIDString:self.directory.lastPathComponent]) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        while (!self.stopped) {
            @autoreleasepool { [self listen]; }
            if (!self.stopped) [NSThread sleepForTimeInterval:4];
        }
    });
}
- (void)listen {
    struct ifaddrs *interfaces=NULL;
    if (getifaddrs(&interfaces)!=0) return;
    int fd=-1;
    struct sockaddr_in endpoint={0}; in_addr_t mask=0;
    for (struct ifaddrs *i=interfaces; i; i=i->ifa_next) {
        if (!i->ifa_addr || !i->ifa_netmask || i->ifa_addr->sa_family!=AF_INET || !(i->ifa_flags&IFF_UP)) continue;
        if (!virtualBridge([NSString stringWithUTF8String:i->ifa_name])) continue;
        endpoint=*(struct sockaddr_in *)i->ifa_addr; endpoint.sin_port=0;
        mask=((struct sockaddr_in *)i->ifa_netmask)->sin_addr.s_addr;
        unsigned int index=if_nametoindex(i->ifa_name); fd=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);
        if (fd>=0 && index && setsockopt(fd,IPPROTO_IP,IP_BOUND_IF,&index,sizeof(index))==0 &&
            bind(fd,(const struct sockaddr *)&endpoint,sizeof(endpoint))==0 && listen(fd,4)==0) break;
        if (fd>=0) close(fd);
        fd=-1;
    }
    freeifaddrs(interfaces);
    if (fd<0) return;
    socklen_t len=sizeof(endpoint); self.listener=fd;
    if (!self.stopped && getsockname(fd,(struct sockaddr *)&endpoint,&len)==0) {
        char ip[INET_ADDRSTRLEN]; inet_ntop(AF_INET,&endpoint.sin_addr,ip,sizeof(ip));
        unsigned int port=ntohs(endpoint.sin_port);
        NSString *name=[NSString stringWithFormat:@"direct-%u.json",port];
        self.advertisement=[self.directory URLByAppendingPathComponent:name];
        NSDictionary *cfg=@{@"host":[NSString stringWithUTF8String:ip], @"port":@(port),
                             @"secret":hexBytes(self.secret.bytes,self.secret.length)};
        NSData *data=[NSJSONSerialization dataWithJSONObject:cfg options:0 error:nil];
        NSString *tmp=[self.directory.path stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        if ([NSFileManager.defaultManager createFileAtPath:tmp contents:data attributes:@{NSFilePosixPermissions:@0600}] &&
            rename(tmp.fileSystemRepresentation,self.advertisement.fileSystemRepresentation)==0) {
            while (!self.stopped) {
                @autoreleasepool {
                    struct sockaddr_in remote={0}; len=sizeof(remote);
                    int client=accept(fd,(struct sockaddr *)&remote,&len);
                    if (client<0) { if (errno==EINTR) continue; break; }
                    LinkPeer *peer=[LinkPeer new]; peer.fd=client;
                    if ((remote.sin_addr.s_addr&mask)!=(endpoint.sin_addr.s_addr&mask)) continue;
                    [self serve:peer];
                }
            }
        }
        unlink(tmp.fileSystemRepresentation);
        unlink(self.advertisement.fileSystemRepresentation);
    }
    self.listener=-1; close(fd);
}
- (void)serve:(LinkPeer *)peer {
    int fd=peer.fd, yes=1;
    setsockopt(fd,IPPROTO_TCP,TCP_NODELAY,&yes,sizeof(yes)); setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&yes,sizeof(yes));
    struct timeval timeout={2,0};
    setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&timeout,sizeof(timeout)); setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&timeout,sizeof(timeout));
    NSDictionary *hello=receiveRecord(fd,NULL);
    NSString *guest=hello[@"nonce"], *session=self.directory.lastPathComponent;
    if (![hello[@"type"] isEqual:@"hello"] || ![hello[@"session"] isEqual:session] ||
        ![guest isKindOfClass:NSString.class] || guest.length!=32 ||
        [guest rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"].invertedSet].location!=NSNotFound) return;
    unsigned char nonce[16]; arc4random_buf(nonce,sizeof(nonce)); NSString *host=hexBytes(nonce,sizeof(nonce));
    if (!sendJSON(fd,@{@"type":@"auth",@"nonce":host,@"proof":proof(self.secret,@"host",session,guest,host)})) return;
    NSDictionary *ready=receiveRecord(fd,NULL);
    NSString *actual=ready[@"proof"], *expected=proof(self.secret,@"guest",session,guest,host);
    NSData *a=[actual isKindOfClass:NSString.class] ? [actual.lowercaseString dataUsingEncoding:NSUTF8StringEncoding] : nil;
    NSData *b=[expected dataUsingEncoding:NSUTF8StringEncoding];
    if (![ready[@"type"] isEqual:@"ready"] || a.length!=b.length || timingsafe_bcmp(a.bytes,b.bytes,b.length)!=0) return;
    timeout.tv_sec=12; setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&timeout,sizeof(timeout));
    dispatch_sync(dispatch_get_main_queue(), ^{ if (!self.stopped) self.activePeer=peer; });
    while (!self.stopped) {
        @autoreleasepool {
            NSData *body=nil; NSDictionary *header=receiveRecord(fd,&body);
            if (!header) break;
            NSImage *image=nil;
            if (inlineClipboard(header)) {
                NSMutableDictionary *clip=[header mutableCopy];
                clip[@"packet"]=body;
                header=clip;
            } else if (body.length) {
                if (![header[@"type"] isEqual:@"frame"]) break;
                image=decodeFrameImage(body,header);
                if (!image) break;
            }
            dispatch_sync(dispatch_get_main_queue(), ^{
                if (!self.stopped && self.activePeer==peer && self.received) self.received(header,image);
            });
        }
    }
    shutdown(fd,SHUT_RDWR);
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.activePeer==peer) {
            self.activePeer=nil;
            if (!self.stopped && self.disconnected) self.disconnected();
        }
    });
}
- (BOOL)authenticated { return self.activePeer!=nil && !self.stopped; }
- (BOOL)send:(NSDictionary *)packet {
    LinkPeer *peer=self.activePeer;
    if (!peer || self.stopped) return NO;
    dispatch_async(self.outgoing, ^{ if (!sendJSON(peer.fd,packet)) shutdown(peer.fd,SHUT_RDWR); });
    return YES;
}
- (void)stop {
    self.stopped=YES;
    if (self.listener>=0) shutdown(self.listener,SHUT_RDWR);
    if (self.activePeer) shutdown(self.activePeer.fd,SHUT_RDWR);
    if (self.advertisement) [NSFileManager.defaultManager removeItemAtURL:self.advertisement error:nil];
}
@end
