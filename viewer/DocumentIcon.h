#import <Cocoa/Cocoa.h>

// Untitled Windows documents have a family but no filename extension.
static NSString *documentIconResource(id family, id requestTitle, NSString *displayTitle) {
    NSDictionary *families = @{@"hwp":@"HWP", @"word":@"Word", @"excel":@"Excel", @"powerpoint":@"PowerPoint"};
    if ([family isKindOfClass:NSString.class] && families[family]) return families[family];
    NSDictionary *extensions = @{@"hwp":@"HWP", @"hwpx":@"HWP", @"doc":@"Word", @"docx":@"Word",
                                 @"xls":@"Excel", @"xlsx":@"Excel", @"ppt":@"PowerPoint", @"pptx":@"PowerPoint"};
    for (id name in @[requestTitle ?: @"", displayTitle ?: @""]) {
        if (![name isKindOfClass:NSString.class]) continue;
        NSString *icon = extensions[[name pathExtension].lowercaseString];
        if (icon) return icon;
        if ([name isEqual:@"한글 새 문서"]) return @"HWP";
    }
    return @"Viewer";
}
