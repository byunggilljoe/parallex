// Per-app shortcuts map the hardware letter on a Mac keyboard to one Windows chord.
#import <Cocoa/Cocoa.h>

static NSString *documentShortcutKey(NSString *family) {
    return family ? @{@"hwp":@"HwpShortcutMappings",@"word":@"WordShortcutMappings",
                      @"excel":@"ExcelShortcutMappings",@"powerpoint":@"PowerPointShortcutMappings"}[family] : nil;
}
static NSString *shortcutTitle(NSString *family) {
    NSString *appName=@{@"hwp":@"한글",@"word":@"Word",@"excel":@"Excel",@"powerpoint":@"PowerPoint"}[family];
    return [NSString stringWithFormat:@"%@ 단축키 설정",appName];
}

static NSString *hwpMacChord(NSInteger vk,NSEventModifierFlags flags) {
    if (!(flags&NSEventModifierFlagCommand) || (flags&NSEventModifierFlagControl) || vk<'A' || vk>'Z') return nil;
    return [NSString stringWithFormat:@"Cmd+%@%@%C",(flags&NSEventModifierFlagOption)?@"Option+":@"",
        (flags&NSEventModifierFlagShift)?@"Shift+":@"",(unichar)vk];
}

// Return virtual key and AppKit modifier bits used by sendVK:flags:.
static NSDictionary *hwpChord(NSString *text,BOOL mac) {
    NSArray *tokens=[[[text stringByReplacingOccurrencesOfString:@" " withString:@""] uppercaseString] componentsSeparatedByString:@"+"];
    NSString *key=tokens.lastObject;
    NSInteger vk=0;
    if (key.length==1 && [key characterAtIndex:0]>='A' && [key characterAtIndex:0]<='Z') vk=[key characterAtIndex:0];
    else if (!mac && [key hasPrefix:@"F"]) {
        NSInteger number=[[key substringFromIndex:1] integerValue];
        if (number>=1 && number<=12 && [key isEqual:[NSString stringWithFormat:@"F%ld",(long)number]]) vk=111+number;
    }
    if (!vk) return nil;
    NSDictionary *mods=mac ? @{@"CMD":@(NSEventModifierFlagCommand),@"OPTION":@(NSEventModifierFlagOption),@"SHIFT":@(NSEventModifierFlagShift)}
        : @{@"CTRL":@(NSEventModifierFlagControl),@"ALT":@(NSEventModifierFlagOption),@"SHIFT":@(NSEventModifierFlagShift)};
    NSEventModifierFlags flags=0;
    for (NSUInteger i=0;i+1<tokens.count;i++) {
        NSUInteger modifier=[mods[tokens[i]] unsignedIntegerValue];
        if (!modifier || (flags&modifier)) return nil;
        flags|=modifier;
    }
    if (mac && (!(flags&NSEventModifierFlagCommand) || [@"QWHM" containsString:key] ||
        (vk=='N' && flags==NSEventModifierFlagCommand))) return nil;
    return @{@"vk":@(vk),@"flags":@(flags)};
}

static void editDocumentShortcuts(NSWindow *window,NSString *family) {
    NSString *settingsKey=documentShortcutKey(family);
    if (!settingsKey) return;
    NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
    NSDictionary *current=[prefs dictionaryForKey:settingsKey] ?: @{};
    NSMutableArray *lines=[NSMutableArray array];
    for (NSString *key in [[current allKeys] sortedArrayUsingSelector:@selector(compare:)])
        [lines addObject:[NSString stringWithFormat:@"%@ = %@",key,current[key]]];
    NSAlert *alert=[NSAlert new];
    alert.messageText=shortcutTitle(family);
    alert.informativeText=@"한 줄에 Cmd+J = F7처럼 입력하세요. 맥에서는 Cmd와 영문 글쇠에 Option·Shift를 더할 수 있고, Windows에서는 Ctrl·Alt·Shift와 영문 글쇠 또는 F1~F12를 조합할 수 있어요. 줄을 지우면 기본 동작으로 돌아갑니다.";
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(0,0,360,105)];
    scroll.hasVerticalScroller=YES; scroll.borderType=NSBezelBorder;
    NSTextView *editor=[[NSTextView alloc] initWithFrame:scroll.contentView.bounds];
    editor.richText=NO; editor.automaticQuoteSubstitutionEnabled=NO; editor.automaticSpellingCorrectionEnabled=NO;
    editor.font=[NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightRegular];
    editor.string=[lines componentsJoinedByString:@"\n"]; scroll.documentView=editor; alert.accessoryView=scroll;
    [alert addButtonWithTitle:@"적용"]; [alert addButtonWithTitle:@"취소"];
    [alert.window setInitialFirstResponder:editor];
    // Re-display invalid input so the user can correct the same text.
    while ([alert runModal]==NSAlertFirstButtonReturn) {
        NSMutableDictionary *next=[NSMutableDictionary dictionary]; NSUInteger i=0; BOOL valid=YES;
        for (NSString *line in [editor.string componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
            i++;
            NSString *trimmed=[line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (!trimmed.length) continue;
            NSArray *pair=[trimmed componentsSeparatedByString:@"="];
            NSDictionary *mac=pair.count==2 ? hwpChord(pair[0],YES) : nil;
            NSString *guest=pair.count==2 ? [pair[1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] : nil;
            NSString *key=mac ? hwpMacChord([mac[@"vk"] integerValue],[mac[@"flags"] unsignedIntegerValue]) : nil;
            if (!key || !hwpChord(guest,NO) || next[key]) { valid=NO; break; }
            next[key]=guest;
        }
        if (valid) { [prefs setObject:next forKey:settingsKey]; break; }
        alert.informativeText=[NSString stringWithFormat:@"%lu번째 줄을 확인하세요. 예시는 Cmd+J = F7 또는 Cmd+Shift+B = Ctrl+Alt+B입니다. Cmd+N 및 Cmd+Q/W/H/M은 맥 창에 사용됩니다.",(unsigned long)i];
    }
    [window makeKeyAndOrderFront:nil];
}
