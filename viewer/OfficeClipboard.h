// One bounded, immutable transfer in the document's existing shared directory.
// Header: PXC1, format byte, then two big-endian lengths (UTF-8 text and native data).
#import <Cocoa/Cocoa.h>
#import <ImageIO/ImageIO.h>
#import <arpa/inet.h>
#import <sys/stat.h>

enum { ClipPlain, ClipRTF, ClipHTML, ClipPNG };
static const NSUInteger clipLimit=24*1024*1024;

static uint32_t clipUInt(const unsigned char *p) { uint32_t v; memcpy(&v,p,4); return ntohl(v); }

static BOOL validClipPNGBytes(const unsigned char *p,NSUInteger length) {
    static const unsigned char end[]={0,0,0,0,'I','E','N','D',0xAE,0x42,0x60,0x82};
    if (length<45 || length>clipLimit || memcmp(p+length-sizeof(end),end,sizeof(end))) return NO;
    if (memcmp(p,"\x89PNG\r\n\x1a\n",8) || clipUInt(p+8)!=13 || memcmp(p+12,"IHDR",4)) return NO;
    uint32_t w=clipUInt(p+16),h=clipUInt(p+20);
    return w>0 && h>0 && w<=16384 && h<=16384 && (uint64_t)w*h<=24000000;
}
static BOOL validClipPNG(NSData *data) { return validClipPNGBytes(data.bytes,data.length); }

static NSData *clipboardPNG(NSPasteboard *board) {
    NSData *png=[board dataForType:NSPasteboardTypePNG];
    if (validClipPNG(png)) return png;
    NSData *tiff=[board dataForType:NSPasteboardTypeTIFF];
    if (!tiff.length || tiff.length>clipLimit) return nil;
    CGImageSourceRef source=CGImageSourceCreateWithData((__bridge CFDataRef)tiff,NULL);
    if (!source) return nil;
    NSDictionary *properties=CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source,0,NULL));
    NSInteger w=[properties[(__bridge NSString *)kCGImagePropertyPixelWidth] integerValue];
    NSInteger h=[properties[(__bridge NSString *)kCGImagePropertyPixelHeight] integerValue];
    NSMutableData *out=[NSMutableData data];
    if (w>0 && h>0 && w<=16384 && h<=16384 && w*h<=24000000) {
        CGImageDestinationRef dest=CGImageDestinationCreateWithData((__bridge CFMutableDataRef)out,CFSTR("public.png"),1,NULL);
        if (dest) {
            CGImageDestinationAddImageFromSource(dest,source,0,NULL);
            if (!CGImageDestinationFinalize(dest)) out=nil;
            CFRelease(dest);
        }
    }
    CFRelease(source);
    return validClipPNG(out) ? out : nil;
}

static NSData *makeClipboardPacket(uint8_t kind,NSString *plain,NSData *native) {
    if (native.length>clipLimit || plain.length>clipLimit ||
        [plain lengthOfBytesUsingEncoding:NSUTF8StringEncoding]>clipLimit-native.length || kind>ClipPNG) return nil;
    NSData *text=[plain dataUsingEncoding:NSUTF8StringEncoding];
    if (text.length+native.length>clipLimit || (kind==ClipPlain ? !text.length : !native.length)) return nil;
    uint32_t lengths[]={htonl((uint32_t)text.length),htonl((uint32_t)native.length)};
    NSMutableData *packet=[NSMutableData dataWithBytes:"PXC1" length:4];
    [packet appendBytes:&kind length:1]; [packet appendBytes:lengths length:8];
    if (text) [packet appendData:text];
    if (native) [packet appendData:native];
    return packet;
}

static NSData *packetFromPasteboard(NSPasteboard *board, BOOL excel) {
    NSString *text=[board stringForType:NSPasteboardTypeString];
    NSData *rtf=[board dataForType:NSPasteboardTypeRTF];
    if (excel && text.length && rtf.length) {
        // Excel accepts HTML for formatted cells but pastes RTF as plain text.
        NSData *fragment=[[board stringForType:NSPasteboardTypeHTML] dataUsingEncoding:NSUTF8StringEncoding];
        if (!fragment.length && rtf.length<=clipLimit) {
            NSAttributedString *attributed=[[NSAttributedString alloc] initWithRTF:rtf documentAttributes:nil];
            fragment=[attributed dataFromRange:NSMakeRange(0,attributed.length) documentAttributes:@{
                NSDocumentTypeDocumentAttribute:NSHTMLTextDocumentType,NSCharacterEncodingDocumentAttribute:@(NSUTF8StringEncoding),
                NSExcludedElementsDocumentAttribute:@[@"xml",@"html",@"head",@"body",@"style"]
            } error:nil];
        }
        if (fragment.length) {
            NSData *packet=makeClipboardPacket(ClipHTML,text,fragment);
            if (packet) return packet;
        }
    }
    if (rtf.length && (text.length || ![board availableTypeFromArray:@[NSPasteboardTypePNG,NSPasteboardTypeTIFF]]))
        return makeClipboardPacket(ClipRTF,text,rtf);
    NSData *png=clipboardPNG(board);
    if (png) return makeClipboardPacket(ClipPNG,text,png);
    NSString *html=[board stringForType:NSPasteboardTypeHTML];
    if (html.length) return makeClipboardPacket(ClipHTML,text,[html dataUsingEncoding:NSUTF8StringEncoding]);
    return makeClipboardPacket(ClipPlain,text,nil);
}

static NSData *readClipFile(NSURL *url, NSUInteger limit) {
    if (!url) return nil;
    int fd=open(url.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW|O_NONBLOCK|O_CLOEXEC);
    if (fd<0) return nil;
    struct stat st;
    NSData *result=nil;
    if (!fstat(fd,&st) && S_ISREG(st.st_mode) && st.st_size>=0 && (uint64_t)st.st_size<=limit) {
        NSMutableData *bytes=[NSMutableData dataWithLength:(NSUInteger)st.st_size];
        NSUInteger offset=0;
        while (offset<bytes.length) {
            ssize_t n=read(fd,(unsigned char *)bytes.mutableBytes+offset,bytes.length-offset);
            if (n<0 && errno==EINTR) continue;
            if (n<=0) break;
            offset+=(NSUInteger)n;
        }
        if (offset==bytes.length) result=bytes;
    }
    close(fd);
    return result;
}

static BOOL completeClipboardPacket(NSData *packet) {
    const unsigned char *p=packet.bytes;
    if (packet.length<13 || packet.length>clipLimit+13 || memcmp(p,"PXC1",4) || p[4]>ClipPNG) return NO;
    NSUInteger tl=clipUInt(p+5),bl=clipUInt(p+9);
    if (tl+bl+13!=packet.length || (p[4]==ClipPlain ? (!tl || bl) : !bl)) return NO;
    return p[4]!=ClipPNG || validClipPNGBytes(p+13+tl,bl);
}
static NSString *const officeClipboardOrigin=@"local.parallex.office.copy-id";
static BOOL plainOfficePasteboardType(NSString *type) {
    return [@[NSPasteboardTypeString,@"NSStringPboardType",@"public.utf16-external-plain-text",
              @"public.utf16-plain-text",@"com.apple.traditional-mac-plain-text"] containsObject:type];
}
// SPICE sometimes leaves only declared text types on the pasteboard. Require
// every representation to be empty so a newer Mac file or image still wins.
static BOOL emptyTextPreview(NSPasteboard *board,NSInteger generation) {
    NSArray *types=board.types;
    if (!types.count) return NO;
    for (NSString *type in types) if (!plainOfficePasteboardType(type)) return NO;
    for (NSString *type in types) if ([board dataForType:type].length) return NO;
    return board.changeCount==generation;
}
// A SPICE peer may publish just the plain text before the document's rich
// copy arrives. Keep other Mac copies intact, including items with richer types.
static NSString *plainClipboardText(NSPasteboard *board, NSInteger generation) {
    NSPasteboardItem *item=board.pasteboardItems.firstObject;
    if (board.pasteboardItems.count!=1 || !item.types.count) return nil;
    for (NSString *type in item.types) if (!plainOfficePasteboardType(type)) return nil;
    NSString *actual=[board stringForType:NSPasteboardTypeString];
    return board.changeCount==generation && actual.length<=clipLimit ? actual : nil;
}
static BOOL packetMatchesText(NSData *packet,NSString *actual) {
    const unsigned char *p=packet.bytes;
    NSUInteger textLength=clipUInt(p+5);
    if (!actual || p[4]==ClipPNG || !textLength) return NO;
    NSString *expected=[[NSString alloc] initWithBytes:p+13 length:textLength encoding:NSUTF8StringEncoding];
    return [actual isEqual:expected] || (expected &&
        [[actual stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"]
         isEqual:[expected stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"]]);
}
static BOOL samePlainClipboard(NSData *packet, NSPasteboard *board, NSInteger generation) {
    return packetMatchesText(packet,plainClipboardText(board,generation));
}
static BOOL publishClipboardPacket(NSData *packet, NSPasteboard *board,NSString *origin) {
    if (!completeClipboardPacket(packet)) return NO;
    const unsigned char *p=packet.bytes;
    NSUInteger tl=clipUInt(p+5),bl=clipUInt(p+9);
    NSPasteboardItem *item=[NSPasteboardItem new];
    if (tl) {
        NSString *s=[[NSString alloc] initWithBytes:p+13 length:tl encoding:NSUTF8StringEncoding];
        if (!s || ![item setString:s forType:NSPasteboardTypeString]) return NO;
    }
    if (bl) {
        NSData *native=[packet subdataWithRange:NSMakeRange(13+tl,bl)];
        NSArray *types=@[NSPasteboardTypeString,NSPasteboardTypeRTF,NSPasteboardTypeHTML,NSPasteboardTypePNG];
        if (![item setData:native forType:types[p[4]]]) return NO;
    }
    if (origin && ![item setString:origin forType:officeClipboardOrigin]) return NO;
    [board clearContents];
    return [board writeObjects:@[item]];
}

static NSURL *clipFile(NSURL *session, NSString *direction, NSString *identifier) {
    if (!childUUID(identifier)) return nil;
    return [session URLByAppendingPathComponent:[NSString stringWithFormat:@"clip-%@-%@.bin",direction,identifier]];
}
