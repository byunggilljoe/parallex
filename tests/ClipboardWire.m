// xcrun clang -fobjc-arc -mmacosx-version-min=12.0 -framework Cocoa -framework ImageIO \
//   -framework CoreGraphics tests/ClipboardWire.m -o /tmp/parallex-clipboard-wire && /tmp/parallex-clipboard-wire
#import "../viewer/DirectLink.m"

static NSDictionary *roundTrip(NSDictionary *header, uint32_t declaredSize, NSData *bytes,
                               NSData **received) {
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair) != 0) abort();
    NSData *json=[NSJSONSerialization dataWithJSONObject:header options:0 error:nil];
    uint32_t length=htonl((uint32_t)json.length), bodyLength=htonl(declaredSize);
    if (!writeAll(pair[0],&length,4) || !writeAll(pair[0],json.bytes,json.length) ||
        !writeAll(pair[0],&bodyLength,4)) abort();
    int sender=pair[0];
    int yes=1;
    setsockopt(sender,SOL_SOCKET,SO_NOSIGPIPE,&yes,sizeof(yes));
    dispatch_group_t sent=dispatch_group_create();
    dispatch_group_async(sent,dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{
        if (bytes.length) writeAll(sender,bytes.bytes,bytes.length);
        shutdown(sender,SHUT_WR);
    });
    NSDictionary *result=receiveRecord(pair[1],received);
    shutdown(pair[1],SHUT_RDWR);
    dispatch_group_wait(sent,DISPATCH_TIME_FOREVER);
    close(pair[0]); close(pair[1]);
    return result;
}

int main(void) {
    @autoreleasepool {
        NSDictionary *clip=@{@"type":@"clipboard",@"clip":NSUUID.UUID.UUIDString,@"directClip":@YES};
        NSData *packet=[@"PXC1\x00\x00\x00\x00\x01\x00\x00\x00\x00X" dataUsingEncoding:NSUTF8StringEncoding];
        NSData *body=nil;
        if (![roundTrip(clip,(uint32_t)packet.length,packet,&body) isEqual:clip] || ![body isEqual:packet]) return 1;
        // Clipboard records may be bigger than the video frame budget.
        NSData *large=[NSMutableData dataWithLength:16777217];
        if (![roundTrip(clip,(uint32_t)large.length,large,&body) isEqual:clip] || ![body isEqual:large]) return 1;
        if (roundTrip(clip,24*1024*1024+14,nil,&body) || roundTrip(clip,5,nil,&body) ||
            roundTrip(clip,(uint32_t)packet.length+1,packet,&body) || roundTrip(clip,0,nil,NULL)) return 1;
        NSDictionary *frame=@{@"type":@"frame"};
        if (![roundTrip(frame,0,nil,&body) isEqual:frame] || roundTrip(frame,16777217,nil,&body)) return 1;
        puts("Direct clipboard record, frame and handshake bounds passed.");
    }
    return 0;
}
