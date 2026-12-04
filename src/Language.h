#pragma once
#import <Foundation/Foundation.h>

// All Parallex bundles share one choice, including before a VM is configured.
static inline NSString *PXLanguagePreferencePath(void) {
    NSString *home = NSProcessInfo.processInfo.environment[@"HOME"] ?: NSHomeDirectory();
    return [home stringByAppendingPathComponent:@"Library/Application Support/Parallex/language"];
}

static inline BOOL PXSupportedLanguage(NSString *value) {
    return value && [@[@"ko", @"en", @"ja", @"es", @"de", @"zh-Hans", @"zh-Hant"] containsObject:value];
}

static inline NSString *PXMatchLanguages(NSArray<NSString *> *preferences) {
    for (NSString *identifier in preferences) {
        if (![identifier isKindOfClass:NSString.class]) continue;
        NSArray<NSString *> *parts = [[identifier.lowercaseString stringByReplacingOccurrencesOfString:@"_" withString:@"-"]
                                      componentsSeparatedByString:@"-"];
        NSString *code = parts.firstObject;
        if ([code isEqualToString:@"zh"]) {
            BOOL traditionalRegion = NO;
            for (NSString *part in parts) {
                if (part.length == 1) break; // Ignore BCP 47 extension and private-use subtags.
                if ([part isEqualToString:@"hant"]) return @"zh-Hant";
                if ([part isEqualToString:@"hans"]) return @"zh-Hans";
                if ([@[@"tw", @"hk", @"mo"] containsObject:part]) traditionalRegion = YES;
            }
            return traditionalRegion ? @"zh-Hant" : @"zh-Hans";
        }
        if (PXSupportedLanguage(code)) return code;
    }
    return @"en";
}

static NSString *PXStoredChoice;
static NSString *PXEffectiveLanguage;
static NSDictionary<NSString *, NSString *> *PXMessages;

static inline NSDictionary<NSString *, NSString *> *PXReadCatalog(NSURL *localesRoot, NSString *code, NSString *domain) {
    if (!localesRoot || !PXSupportedLanguage(code) || ![@[@"panels", @"viewer", @"helpers"] containsObject:domain]) return @{};
    NSURL *folder = [localesRoot URLByAppendingPathComponent:code isDirectory:YES];
    NSURL *file = [folder URLByAppendingPathComponent:[domain stringByAppendingPathExtension:@"json"]];
    NSData *data = [NSData dataWithContentsOfURL:file];
    id strings = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [strings isKindOfClass:NSDictionary.class] ? strings : @{};
}

static inline NSDictionary *PXMessagesForLanguage(NSString *code) {
    if ([code isEqualToString:@"en"] || [code isEqualToString:@"ko"]) return @{};
    NSBundle *bundle = NSBundle.mainBundle;
    NSURL *folder = [bundle.resourceURL URLByAppendingPathComponent:@"locales" isDirectory:YES];
    BOOL panel = [@[@"local.parallex.office.home", @"local.parallex.office.guide"] containsObject:(bundle.bundleIdentifier ?: @"")];
    // Shared labels can differ by context. The displayed component has the final say.
    NSArray *domains = panel ? @[@"helpers", @"viewer", @"panels"] : @[@"helpers", @"panels", @"viewer"];
    NSMutableDictionary *catalog = [NSMutableDictionary dictionary];
    for (NSString *domain in domains) [catalog addEntriesFromDictionary:PXReadCatalog(folder, code, domain)];
    return catalog;
}

static inline void PXReloadLanguage(void) {
    @synchronized (NSProcessInfo.processInfo) {
        NSString *raw = [NSString stringWithContentsOfFile:PXLanguagePreferencePath() encoding:NSUTF8StringEncoding error:nil];
        NSString *value = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        PXStoredChoice = PXSupportedLanguage(value) ? value : @"system";
        NSString *effective;
        if (PXSupportedLanguage(value)) {
            effective = value;
        } else {
            // All bundle IDs consult the same macOS list. Honor Cocoa's launch
            // argument for previews and isolated localization tests.
            NSArray *languages = [NSUserDefaults.standardUserDefaults volatileDomainForName:NSArgumentDomain][@"AppleLanguages"];
            if (!languages) languages = CFBridgingRelease(CFPreferencesCopyValue(CFSTR("AppleLanguages"),
                kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
            effective = PXMatchLanguages([languages isKindOfClass:NSArray.class] ? languages : NSLocale.preferredLanguages);
        }
        if (![PXEffectiveLanguage isEqualToString:effective]) {
            PXMessages = PXMessagesForLanguage(effective);
            PXEffectiveLanguage = effective;
        }
    }
}

static inline NSString *PXLanguage(void) {
    @synchronized (NSProcessInfo.processInfo) {
        if (!PXEffectiveLanguage) PXReloadLanguage();
        return PXEffectiveLanguage;
    }
}

static inline NSString *PXLanguageSetting(void) {
    @synchronized (NSProcessInfo.processInfo) {
        if (!PXStoredChoice) PXReloadLanguage();
        return PXStoredChoice;
    }
}

static inline NSString *PXL(NSString *korean, NSString *english) {
    @synchronized (NSProcessInfo.processInfo) {
        if ([PXLanguage() isEqualToString:@"ko"]) return korean;
        NSString *message = PXMessages[english];
        return [message isKindOfClass:NSString.class] ? message : english;
    }
}

static inline BOOL PXSetLanguageSetting(NSString *setting) {
    if (!PXSupportedLanguage(setting) && ![setting isEqualToString:@"system"]) return NO;
    NSString *path = PXLanguagePreferencePath();
    if (![NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent
                                 withIntermediateDirectories:YES attributes:nil error:nil] ||
        ![setting writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil]) return NO;
    PXReloadLanguage();
    [NSDistributedNotificationCenter.defaultCenter postNotificationName:@"local.parallex.office.languageChanged"
                                                                object:nil userInfo:nil deliverImmediately:YES];
    return YES;
}
