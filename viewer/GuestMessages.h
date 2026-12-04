#import "../src/Language.h"

// Existing Windows helpers send these fixed Korean messages. Translate them at
// display time so switching the Mac UI also updates an in-progress document.
static NSString *localizedGuestLaunchMessage(NSString *message) {
    if (![PXLanguage() isEqual:@"en"]) return message;
    static NSDictionary *english;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        english = @{
            @"Windows로 문서를 복사하고 있어요…": @"Copying the document to Windows…",
            @"작업 파일을 준비하지 못해 다시 시도하고 있어요. Windows 공유 폴더의 연결과 디스크 공간을 확인해 주세요.":
                @"Retrying the transfer. Check the Windows shared folder connection and available disk space.",
            @"Windows 공유 폴더의 크기 제한으로 문서를 복사하지 못했어요. 전송을 다시 시도하고 있어요.":
                @"The document exceeds the Windows shared folder’s size limit. Retrying the transfer…",
            @"Windows에서 문서에 접근할 권한이 없어 다시 시도하고 있어요. 폴더 권한을 확인해 주세요.":
                @"Windows couldn’t access the document. Check the folder permissions while Parallex retries.",
            @"Windows에서 문서 프로그램을 열지 못해 다시 시도하고 있어요. 프로그램 설치와 파일 연결을 확인해 주세요.":
                @"Windows couldn’t open the editor. Check that the app is installed and associated with this file type.",
            @"Windows 작업 파일이나 열기 요청을 확인할 수 없어요. Finder에서 문서를 다시 열어 주세요.":
                @"Windows couldn’t read the working file or open request. Reopen the document from Finder.",
            @"Windows에서 Excel 통합 문서를 열지 못했어요. Excel 상태를 확인해 주세요.":
                @"Windows couldn’t open the workbook. Check Excel in Windows.",
            @"Windows에서 한글을 시작하지 못했어요. 한글 설치와 로그인을 확인해 주세요.":
                @"Windows couldn’t start Hangul. Check that you’re signed in to Windows and that Hangul is installed."
        };
    });
    return english[message] ?: message;
}
