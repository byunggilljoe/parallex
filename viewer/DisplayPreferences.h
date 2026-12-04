// Store the user's display choice against the monitor's persistent CoreGraphics UUID.
static NSString *displayPreferenceKey(NSScreen *screen) {
    NSNumber *number=screen.deviceDescription[@"NSScreenNumber"];
    if (!number) return nil;
    CFUUIDRef uuid=CGDisplayCreateUUIDFromDisplayID(number.unsignedIntValue);
    if (!uuid) return nil;
    NSString *identifier=CFBridgingRelease(CFUUIDCreateString(NULL,uuid));
    CFRelease(uuid);
    return [@"ParallexSharpDisplay." stringByAppendingString:identifier];
}

static BOOL preferSharpCapture(NSNumber *choice, CGFloat backingScale, BOOL direct, BOOL guestSupportsScale) {
    return choice ? choice.boolValue : backingScale>1 && direct && guestSupportsScale;
}

static BOOL viewportMatches(NSDictionary *ack, NSSize size, NSInteger scale, BOOL lossless) {
    return [ack[@"width"] integerValue]==size.width && [ack[@"height"] integerValue]==size.height &&
        (!ack[@"scale100"] || [ack[@"scale100"] integerValue]==scale) &&
        (!ack[@"lossless"] || [ack[@"lossless"] boolValue]==lossless);
}

static NSUInteger latencyPercentile(NSArray<NSNumber *> *sorted, double percentile) {
    if (!sorted.count) return 0;
    NSUInteger index=(NSUInteger)ceil(sorted.count*percentile)-1;
    return (NSUInteger)lround(sorted[index].doubleValue);
}
