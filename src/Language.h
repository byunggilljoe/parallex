#pragma once
#import <Foundation/Foundation.h>

// All Parallex bundles share one choice, including before a VM is configured.
static inline NSString *PXLanguagePreferencePath(void) {
    NSString *home = NSProcessInfo.processInfo.environment[@"HOME"] ?: NSHomeDirectory();
    return [home stringByAppendingPathComponent:@"Library/Application Support/Parallex/language"];
}

static inline BOOL PXSupportedLanguage(NSString *value) {
    return [value isEqualToString:@"ko"] || [value isEqualToString:@"en"];
}

static inline NSString *PXMatchLanguages(NSArray<NSString *> *preferences) {
    for (NSString *identifier in preferences) {
        if (![identifier isKindOfClass:NSString.class]) continue;
        NSString *code = [[identifier stringByReplacingOccurrencesOfString:@"_" withString:@"-"]
                          componentsSeparatedByString:@"-"].firstObject.lowercaseString;
        if (PXSupportedLanguage(code)) return code;
    }
    return @"en";
}

static NSString *PXStoredChoice;
static NSString *PXEffectiveLanguage;

static inline void PXReloadLanguage(void) {
    @synchronized (NSProcessInfo.processInfo) {
        NSString *raw = [NSString stringWithContentsOfFile:PXLanguagePreferencePath() encoding:NSUTF8StringEncoding error:nil];
        NSString *value = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        PXStoredChoice = PXSupportedLanguage(value) ? value : @"system";
        if (PXSupportedLanguage(value)) {
            PXEffectiveLanguage = value;
        } else {
            // All bundle IDs consult the same macOS list. Honor Cocoa's launch
            // argument for previews and isolated localization tests.
            NSArray *languages = [NSUserDefaults.standardUserDefaults volatileDomainForName:NSArgumentDomain][@"AppleLanguages"];
            if (!languages) languages = CFBridgingRelease(CFPreferencesCopyValue(CFSTR("AppleLanguages"),
                kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
            PXEffectiveLanguage = PXMatchLanguages([languages isKindOfClass:NSArray.class] ? languages : NSLocale.preferredLanguages);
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
    return [PXLanguage() isEqualToString:@"ko"] ? korean : english;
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
