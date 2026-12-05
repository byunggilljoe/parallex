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

static NSUInteger latencyPercentile(NSArray<NSNumber *> *sorted, double percentile) {
    if (!sorted.count) return 0;
    NSUInteger index=(NSUInteger)ceil(sorted.count*percentile)-1;
    return (NSUInteger)lround(sorted[index].doubleValue);
}
