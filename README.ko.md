# Parallex

[English](README.md) · **한국어** · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [日本語](README.ja.md) · [Español](README.es.md) · [Deutsch](README.de.md) · [맥용 설치 파일](https://github.com/byunggilljoe/parallex/releases/latest)

Apple Silicon 맥에서 UTM의 Windows VM을 시작하고 맥의 한글·Word·Excel·PowerPoint 문서를 Windows 앱으로 엽니다. Windows 프로그램의 문서 창을 macOS 창에 표시합니다. Windows 설치 미디어와 오피스 프로그램은 별도로 준비합니다.

## 한글 문서 열기와 저장

![Finder에서 연 HWPX 문서는 별도 맥 창에 보이고, 그 뒤에서는 UTM의 Windows 가상 머신이 한글을 실행합니다. ⌘S를 누르면 맥의 원본 파일에 저장됩니다.](docs/images/document-workflow.png)

Finder에서 HWPX 파일의 **다음으로 열기 → Parallex**를 선택하면 한글 문서가 별도 맥 창에 열립니다. 같은 맥의 백그라운드에서는 UTM의 Windows 가상 머신이 한글을 실행합니다. 폴더 전체를 공유할 필요 없이 ⌘S로 원본에 저장할 수 있습니다.

<details>
<summary>실제 한글 창과 Finder 화면 보기</summary>

공유 폴더로 옮기지 않고 한글에서 편집

[![한글 편집 창에 열린 Weekly Plan.hwpx와 맥 원본 경로를 보여 주는 저장 상태 메뉴](docs/screenshots/hangul-editor.png)](docs/screenshots/hangul-editor.png)

⌘S로 저장한 뒤, 저장 상태 메뉴에서 맥 원본을 Finder에 표시합니다.

[![Finder의 원래 폴더에 있는 저장된 Weekly Plan.hwpx 문서](docs/screenshots/finder-original.png)](docs/screenshots/finder-original.png)

</details>

## Windows 앱 사용 방식 비교

| 선택 기준 | Parallex | WinDinghy | Parallels Desktop (Standard) |
|---|:---:|:---:|:---:|
| **기간 제한 없이 무료로 사용** | **O** | **O** | **X** · 14일 체험 |
| **폴더 전체를 공유하지 않고, 선택한 문서 하나만 편집해 맥 원본에 저장** | **O** | — | — |
| Finder에서 문서를 바로 Windows 앱으로 열기 | **O** | **X** · 기본 실행기는 앱만 실행 | **O** |
| Windows 바탕화면 없이 필요한 앱 창만 맥에 표시 | **O** · 한글·Word·Excel·PowerPoint | **O** | **O** |
| 이미 설치한 UTM의 Windows를 그대로 사용 | **O** | **O** · 고급 설정 | **X** · 자체 VM 사용 |

**O**는 지원, **X**는 미지원, **—**는 해당 동작을 확인하지 못했다는 뜻입니다. 무료 여부는 앱 자체 기준이며 Windows·한글·MS Office 라이선스는 별도입니다. [WinDinghy 사용 설명서](https://github.com/chrisskurda/windinghy/blob/7b65b3a050fefcba629f38b4d6a25f4148e3ea61/README.md) · [Parallels Desktop 무료 체험 안내](https://www.parallels.com/products/desktop/trial/)

## 맥에 설치하기

1. [GitHub 릴리스](https://github.com/byunggilljoe/parallex/releases)에서 `Parallex-…-arm64.dmg`를 다운로드합니다. **0.4.0 설치 파일은 Apple Silicon과 macOS 27.2 이상**이 필요합니다.
2. DMG를 열고 **Parallex**를 옆에 있는 **Applications(응용 프로그램)** 폴더로 드래그합니다. 복사가 끝나면 디스크 이미지를 추출합니다.
3. **응용 프로그램 → Parallex**를 엽니다. 처음 사용자 안내에서 기존 Windows VM을 연결하거나 새 VM을 만들고, Windows에서 사용할 한글 또는 Microsoft Office를 설치합니다.

현재 배포본은 임시 서명을 사용하며 Apple 공증을 받기 전의 빌드입니다. 다운로드한 앱의 개발자를 확인할 수 없다는 메시지가 나오면 배포 출처를 확인하고 해당 앱에 대한 macOS 안내를 따르세요. [Apple의 앱 열기 안내](https://support.apple.com/ko-kr/102445)

## 언어 선택

**한국어**, **English**, **简体中文**(중국어 간체), **繁體中文**(중국어 번체), **日本語**, **Español**, **Deutsch**를 지원합니다. 처음 실행하면 macOS 선호 언어 목록에서 가장 앞에 있는 지원 언어를 사용하고, 해당하는 언어가 없으면 영어로 표시합니다. 중국어는 간체·번체 설정을 우선하고, 문자 체계 지정이 없으면 지역을 따릅니다.

**처음 사용자 안내 → 언어** 또는 **홈 → 설정 및 도구 → 언어**에서 바꾸면 열린 Parallex 창에도 바로 반영됩니다. 선택은 다음 실행에도 유지되며, **시스템 기본값**을 선택하면 다시 macOS 설정을 따릅니다. Windows와 한글·Microsoft Office의 표시 언어는 각 프로그램에서 설정합니다.

## 사용자의 책임

- **소프트웨어 사용권.** 사용할 Windows와 한글·Microsoft Office의 설치 미디어 및 사용권은 직접 준비하세요. 각 제품의 정품 인증과 이용 조건, 소속 조직의 보안·라이선스 정책을 확인할 책임은 사용자에게 있습니다.
- **공유하는 문서.** Windows와 문서 도우미는 UTM에 연결한 맥 폴더를 읽고 쓸 수 있습니다. 업무 문서나 다른 사람의 자료는 권한을 확인하고 필요한 폴더만 공유하세요.
- **백업과 저장 확인.** 중요한 파일은 별도로 백업하세요. Windows 작업본을 삭제하거나 VM 복구 지점을 복원하기 전에 뷰어의 저장 상태와 맥 원본을 확인하세요. 복구 지점을 복원하면 이후 Windows에서 작업한 내용이 사라질 수 있습니다.

## Parallex 홈

설정을 마친 맥에서 Parallex를 열면 **문서** 화면이 나타납니다. **문서 열기**(⌘O)로 기존 파일을 고르거나 한글·Word·Excel·PowerPoint를 선택해 새 문서를 만드세요. 왼쪽의 **Windows**에서는 VM을 시작하거나 Windows 화면과 복구 지점을 열 수 있습니다. **설정 및 도구**에는 공유 폴더, 대용량 파일 전송, 프린터와 설치 도우미가 있습니다.

**열린 창**에는 현재 맥에서 열려 있는 Parallex 문서가 표시됩니다. 이름을 누르면 해당 창이 앞으로 오고, Dock에 최소화한 창도 다시 펼쳐집니다.

같은 Windows VM에 연결된 문서 창 사이에서는 **⌘C → 다른 창에서 ⌘V**로 Excel 수식, 서식 있는 텍스트, 그림을 옮길 수 있습니다. 기존 버전에서 업데이트했다면 **설정 및 도구 → Windows 설치 도우미 → 문서 도우미 설치 및 갱신**을 한 번 실행한 뒤 문서 창을 다시 여세요.

Windows 시작 시 자동으로 로그인하려면 Windows에 한 번 로그인한 뒤 **홈 → Windows → Windows 자동 로그인 → Windows에서 Autologon 열기**를 선택하세요. VM 안의 Microsoft Autologon에 Windows 계정 암호를 입력하고 **Enable**을 누릅니다. 해제할 때는 같은 화면에서 **Disable**을 누르세요. 자동 로그인을 켜면 이 VM을 시작할 수 있는 사람이 해당 계정을 사용할 수 있습니다. [Microsoft Autologon 안내](https://learn.microsoft.com/ko-kr/sysinternals/downloads/autologon)

**Windows → 배터리 → Windows 자동 일시 정지**는 기본으로 켜져 있습니다. 마지막 문서 창을 닫고 1분이 지나면 저장·전송 완료를 확인한 뒤 연결된 Windows VM을 메모리에 일시 정지합니다. 홈을 닫아도 동작하며, 다음 문서를 열면 Windows가 자동으로 재개됩니다. Windows를 계속 사용하려면 이 스위치를 끄세요. **Windows → VM 상태 확인**에서 현재 상태를 볼 수 있습니다. 이전 버전에서 업데이트한 경우 **설정 및 도구 → Windows 설치 도우미 → 문서 도우미 설치 및 갱신**을 실행하면 저장 완료 확인이 활성화됩니다.

## 설치 도우미

처음 Parallex를 실행하면 **처음 사용자 안내**가 열립니다. 안내 창에서 UTM과 Windows 설치 파일을 준비하고, 새 Windows를 만들거나 기존 VM을 연결한 뒤 첫 문서를 열 수 있습니다. 이미 설정한 맥에서는 **Parallex 홈 → 처음 사용자 안내**로 다시 엽니다.

홈의 **설정 및 도구 → Windows 설치 도우미**를 엽니다. 여기에서 VM 상태, Windows 로그인 및 문서 도우미의 실행 상태를 확인할 수 있습니다.

1. UTM을 설치하고 Microsoft의 Windows 11 ARM64 ISO를 준비합니다. 도우미에서 두 다운로드 페이지를 열 수 있습니다.
2. **설치 ISO로 VM 만들기**에서 ISO와 맥 공유 폴더, 새 VM 이름을 지정합니다. 도우미가 ARM64 VM, 64 GiB 시스템 디스크, 설치 미디어, TPM과 공유 폴더를 구성하고 VM을 시작합니다. 첫 부팅에서는 설치 ISO의 키 입력 요청도 처리합니다. 기존 VM은 홈의 **설정 및 도구 → VM 및 공유 폴더 연결**에서 연결합니다.
3. Windows 화면에서 설치와 로그인을 진행합니다. **게스트 도구 설치 디스크 연결**을 선택하고 Windows에서 게스트 도구를 설치한 뒤 재시작합니다.
4. Windows에 사용할 오피스 앱을 설치합니다. 도우미에서 **문서 도우미 설치 및 갱신**을 선택하면 로그인한 Windows 계정에 도우미를 등록하고 실행 상태를 확인합니다. **첫 문서 열기**로 임시 문서를 열어 봅니다.

## 수동 설정

1. UTM에서 새 VM을 만들고 Virtualize → Windows를 선택합니다. Microsoft Windows 11 ARM64 ISO를 선택해 Windows 설치와 사용자 로그인을 마칩니다. UTM의 Windows Guest Tools를 설치하고 재시작합니다. 엔진과 설치 이미지 안내는 https://docs.getutm.app/guides/windows/ 에 있습니다.
2. VM 설정의 Sharing에서 SPICE WebDAV를 사용하고 맥의 문서 폴더 하나를 읽기·쓰기로 공유합니다. Windows 탐색기에서 이 공유 폴더를 열고 파일을 만들 수 있는지 확인합니다. 드라이브 문자를 사용한다면 다시 로그인해도 같은 문자로 연결되도록 합니다.
3. 홈의 ‘설정 및 도구 → Windows 도우미 파일 보기’를 눌러 표시되는 Install-Parallex.cmd와 Parallex.ps1 두 파일을 선택한 **공유 폴더의 최상위**로 복사합니다. 같은 위치에 EditSync.ps1과 Install-EditSync.cmd도 복사한 뒤 WindowView.ps1, WindowView.cs, Install-WindowView.cmd도 같은 위치에 복사합니다. Windows 탐색기에서 Install-Parallex.cmd, Install-EditSync.cmd, Install-WindowView.cmd를 각각 한 번 실행합니다. 설치기는 현재 Windows 계정의 시작프로그램에 문서 열기 도우미를 등록하고 바로 실행합니다. 공유 폴더를 바꿨다면 새 위치에서 다시 실행합니다.
4. Windows에 사용할 오피스 앱을 설치합니다. HWP/HWPX는 한글, DOC/DOCX는 Word, XLS/XLSX는 Excel, PPT/PPTX는 PowerPoint에 연결합니다.
5. 맥에서 Parallex.app을 열고 ‘설정 및 도구 → VM 및 공유 폴더 연결’을 선택합니다. 위 Windows VM과 동일한 맥 폴더를 지정합니다. macOS가 UTM 제어 권한을 물으면 허용합니다.

## 문서 열기와 저장

Finder에서 열려는 문서를 우클릭하고 ‘다음으로 열기 → Parallex’를 선택합니다. 같은 형식을 항상 이 앱으로 열려면 Finder의 ‘정보 가져오기 → 다음으로 열기 → 모두 변경’을 사용합니다. 홈의 ‘문서 열기’와 앱 아이콘으로 드래그도 지원합니다.

문서를 열면 문서 형식에 맞는 Windows 앱의 편집 창이 맥에 표시됩니다. Finder에서 같은 파일을 다시 열면 편집 중인 창을 앞으로 가져옵니다. 꺼진 VM은 자동으로 시작됩니다. Windows 로그인이나 설정이 필요할 때는 홈에서 ‘Windows → Windows 화면 보기’를 선택합니다.

공유 폴더 밖의 문서, Finder에서 연 Word 문서, 50 MB(50,000,000바이트)를 넘는 문서는 Windows 로컬 작업본으로 엽니다. ⌘S로 저장하면 변경 내용을 맥 원본에 반영합니다. 공유 폴더 안의 50 MB 이하 한글·Excel·PowerPoint 파일은 해당 위치에서 편집합니다. 맥과 Windows에서 같은 파일을 각각 수정했을 때는 Windows 버전을 원본 옆에 따로 보존합니다.

**맥 원본 옆에 다른 이름으로 저장하려면** ⌘⇧S를 누르고 Windows 저장 창에서 현재 작업본이 있는 폴더에 새 이름을 입력합니다. 한글 문서, Word 문서, Excel 통합 문서와 PowerPoint 프레젠테이션의 사본이 맥 원본 옆에 나타나고, 그 뒤 ⌘S로 저장한 내용도 새 파일에 반영됩니다. 같은 이름의 맥 파일이 이미 있으면 이름에 `(Windows …)`를 붙여 둘 다 보존합니다. Windows 다운로드 등 다른 폴더를 직접 선택하면 파일은 선택한 위치에 저장됩니다.

맥 재로그인 뒤에는 Parallex로 문서를 열면 보류된 동기화가 재개됩니다. 한글에서 공유 경로에 직접 저장할 때 오류가 발생하면 Windows 다운로드 폴더에 저장한 뒤 편집본을 맥으로 복사할 수 있습니다.

UTM의 공유 네트워크를 사용하면 맥 문서 창과 Windows 도우미가 세션마다 서로 인증하고 VM 전용 네트워크를 통해 키보드·마우스 입력과 화면을 직접 주고받습니다. 직접 연결을 사용할 수 없으면 공유 폴더로 전환되며 입력 반응이 느려질 수 있습니다. 문서 열기와 저장 동기화에는 기존 공유 폴더를 사용합니다.

맥 문서 창의 가장자리나 모서리를 드래그하면 Windows 문서 창의 크기도 바뀝니다. Windows 앱의 최소 크기와 가상 디스플레이의 작업 영역 내에서 조절됩니다.

맥 문서 창에서 ⌘S는 Windows의 저장입니다. 한글·Word·Excel·PowerPoint에서는 ⌘C·⌘V로 텍스트와 그림을 양쪽으로 복사할 수 있고, Finder의 PNG를 열린 문서의 원하는 위치에 드롭할 수 있습니다. 한글 그림을 웹 편집기에 붙이려면 그림을 마우스 오른쪽 버튼으로 눌러 **복사하기**를 선택합니다. 한글 창에 **그림 복사됨**이 표시되면 노션 페이지 본문처럼 그림을 받는 편집 영역에서 ⌘V를 누릅니다. 웹 편집기에는 PNG가 전달됩니다.

빨간 닫기 버튼과 ⌘W는 표시 중인 Windows 문서에 닫기를 요청합니다. 앱이 저장 여부를 물으면 같은 문서 창에서 저장, 저장 안 함 또는 취소를 선택합니다. 연결이 끊겼을 때는 맥 창만 닫을 수도 있습니다. 로그인이나 Office 계정 안내가 필요한 경우 문서 창의 창 메뉴에서 ‘Windows 화면 보기’를 선택합니다.

처음에는 복사한 문서로 입력·저장·다시 열기를 확인하세요. 열기 요청이 남아 있으면 Windows에서 공유 드라이브 연결, 도우미 실행, 파일 연결 순으로 확인합니다. 실패한 요청은 Inbox 안에 .failed로 남습니다. 같은 문서를 다시 열어 재시도할 수 있습니다.

### 대용량 파일 전송 방식

홈의 **설정 및 도구 → 대용량 파일 전송 방식**에서 현재 방식을 확인하고 변경할 수 있습니다. 이 선택은 50 MB를 넘는 문서에 적용됩니다. 기본값인 **Parallex 스트리밍**은 Windows의 공유 드라이브 한도를 바꾸지 않고 큰 문서를 전송합니다.

Windows의 공유 드라이브(WebDAV)를 통해 큰 문서를 전송하려면 다음과 같이 설정합니다.

1. 맥의 **대용량 파일 전송 방식 → Windows 기본 전송 → 설정 파일 준비**를 선택합니다. `Parallex-Set-WebDAV-Limit.cmd`가 공유 폴더의 최상위에 생깁니다.
2. Windows 탐색기에서 공유 드라이브(보통 `Z:`)를 열고 이 파일을 **Windows 바탕 화면**으로 복사합니다. 바탕 화면의 파일을 우클릭해 **관리자 권한으로 실행**을 선택하고 권한 요청을 승인합니다. 스크립트가 공유 드라이브의 파일 한도를 최소 **1 GB(1,000,000,000바이트)**로 설정하고 실제 값을 표시합니다. 이미 더 높은 값이면 그 값을 유지합니다.
3. 완료 메시지를 확인하고 열어 둔 공유 문서를 저장한 뒤 닫습니다. Windows에서 **시작 → 전원 → 다시 시작**을 선택해 설정을 적용합니다.
4. Windows에 다시 로그인하고 맥의 **대용량 파일 전송 방식 → Windows 기본 전송 → Windows 방식 적용**을 선택합니다. 이미 한도를 높이고 재시작한 VM은 이 단계부터 진행할 수 있습니다.

기본 방식으로 돌아가려면 같은 메뉴에서 **Parallex 스트리밍 (기본값)**을 선택합니다.

## 문서 창과 맥에서의 편집

- **새 문서** — 열린 문서 창에서 ⌘N을 누르면 같은 앱의 새 문서가 별도 맥 창에 열립니다. Word·Excel·PowerPoint의 맥 단축키와 **파일 → 새 문서**는 맥의 `문서/Parallex`에 빈 파일을 만들고 연결합니다. ⌘S로 그 파일에 저장합니다. Windows 리본에서 만든 문서와 한글의 빈 문서는 해당 앱의 저장 대화상자에서 처음 저장할 위치를 선택합니다. 이 VM의 Word는 공유 드라이브에 직접 저장할 때 업로드 오류를 표시할 수 있습니다. 맥에 저장할 새 Word 문서는 맥 창의 ⌘N으로 만들면 됩니다.
- **원본 이동과 저장 결과** — 같은 맥 볼륨 안에서 Finder로 원본을 이동하거나 이름을 바꾸면 새 위치를 추적합니다. 제목 막대의 저장 상태를 눌러 반영한 파일이나 충돌 사본을 Finder에서 확인합니다.
- **트랙패드와 입력** — 트랙패드에서 두 손가락으로 가로 스크롤하고, 손가락을 벌리거나 오므려 문서 배율을 조절합니다. 한글을 조합할 때 Windows 앱이 커서 위치를 제공하면 그 위치에 조합 중인 글자를 표시합니다. 문서 창의 앱별 단축키 설정에서 맥 단축키와 Windows 키 조합을 지정합니다.
- **화면 선명도.** Retina 디스플레이에서 호환되는 Windows 도우미에 직접 연결하면 뷰어가 고해상도 화면을 자동으로 요청합니다. **화면** 메뉴에서 이전에 고른 설정이 있으면 그 선택을 따릅니다. **화면 → 화면 및 입력 지연 정보**에서 요청한 크기와 실제 받은 픽셀을 확인하세요. Windows 작업 영역이 더 작다면 **Windows 설정 → 시스템 → 디스플레이 → 디스플레이 해상도**를 높이세요. UTM의 **Auto resolution**과 Windows 게스트 도구를 사용하면 UTM 창을 크게 할 때 Windows 해상도도 따라갑니다. [UTM 화면 설정 안내](https://docs.getutm.app/guest-support/dynamic-resolution/)

## Dock과 Spotlight

홈의 **설정 및 도구 → Dock·Spotlight용 앱 설치**를 선택하면 계정의 응용 프로그램 폴더에 **한글 (Windows)**, **Word (Windows)**, **Excel (Windows)**, **PowerPoint (Windows)**가 추가됩니다. Spotlight에서 이름을 검색하거나 Dock에 고정할 수 있습니다. 한글은 빈 문서를 엽니다. Word·Excel·PowerPoint는 맥의 문서 폴더 아래 `Parallex`에 각각 새 DOCX·XLSX·PPTX를 만들어 엽니다. Finder에서 XLS·XLSX·PPT·PPTX도 Parallex로 바로 열 수 있습니다.

## 프린터와 VM 복구

- **프린터 연결**에서 맥에 등록한 프린터를 선택하면 Windows 인쇄 창에 IPP 프린터가 추가됩니다. 직접 연결할 수 있는 IPP·IPPS 프린터를 지원하며, USB·Bonjour 프린터는 macOS 시스템 설정의 프린터 공유와 VM에서 접근할 수 있는 공유 네트워크가 필요합니다. 기본값을 맞추려면 **맥 기본 프린터를 Windows 기본으로 설정**을 선택합니다.
- **복구 지점**에서 VM 상태를 저장하고 목록에서 선택해 복원할 수 있습니다. 복원하면 그 뒤의 Windows 변경 내용이 사라질 수 있으므로 열린 문서를 저장한 후 실행합니다. 복원 전의 Windows 작업본이 맥 파일과 달라진 경우 별도 사본으로 보존합니다.

## 빌드

Apple Silicon 맥에서 Xcode Command Line Tools를 설치한 뒤 프로젝트 최상위에서 `./build.sh`를 실행하면 `Parallex.app`이 만들어집니다. 빌드에는 macOS의 osacompile과 Ruby, Command Line Tools의 clang을 사용합니다. 앱을 사용할 때는 UTM을 `/Applications` 또는 `~/Applications`에 설치합니다.

`./scripts/package.sh`를 실행하면 `VERSION`의 버전으로 앱을 새로 빌드하고 `dist/`에 DMG와 SHA-256 확인 파일을 만듭니다. 패키지는 빌드한 맥의 AppleScript 실행기를 포함하므로 최소 macOS 버전은 빌드 환경에 따라 달라집니다.

Developer ID로 배포할 때는 키체인의 `Developer ID Application` 인증서 이름을 `PARALLEX_SIGN_IDENTITY`에 지정합니다. 공증까지 진행하려면 `notarytool` 키체인 프로필 이름을 `PARALLEX_NOTARY_PROFILE`에 함께 지정하고 같은 명령을 실행합니다.

Windows 도우미를 제거하려면 Windows 시작프로그램의 Parallex 바로 가기를 삭제하고 로그아웃한 뒤 `%LOCALAPPDATA%\Parallex` 폴더를 삭제합니다.
