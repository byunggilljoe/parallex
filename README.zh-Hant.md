# Parallex

[English](README.md) · [한국어](README.ko.md) · [简体中文](README.zh-Hans.md) · **繁體中文** · [日本語](README.ja.md) · [Español](README.es.md) · [Deutsch](README.de.md)

從 Mac 的 Finder 開啟文件，使用 Windows 版辦公軟體編輯。Parallex 透過 UTM 在配備 Apple 晶片的 Mac 上執行 Windows，並將編輯視窗顯示為 Mac 視窗。HWP、HWPX 以 Hancom Hangul 開啟，DOC、DOCX 以 Word 開啟，XLS、XLSX 以 Excel 開啟，PPT、PPTX 則以 PowerPoint 開啟。

## 編輯與儲存 Hangul 文件

![從 Finder 開啟的 HWPX 文件顯示在獨立的 Mac 視窗中，Hancom Hangul 在背景的 UTM Windows 虛擬機器中執行。按 ⌘S 即可儲存到原始檔案。](docs/images/document-workflow.png)

在 Finder 中對 HWPX 檔案選擇「打開檔案的應用程式」→「Parallex」，即可在獨立的 Mac 視窗中編輯文件。Hancom Hangul 由 UTM 中的 Windows 虛擬機器在這台 Mac 的背景執行。按 ⌘S 即可儲存到原始檔案，無須共享整個檔案夾。

<details>
<summary>查看 Hancom Hangul 和 Finder 的實際畫面</summary>

直接在 Hangul 中編輯，無須將檔案移到共享資料夾

[![Mac 上的 Hancom Hangul 編輯視窗中開啟了 Weekly Plan.hwpx，儲存狀態選單顯示 Mac 上原始檔案的路徑](docs/screenshots/hangul-editor.png)](docs/screenshots/hangul-editor.png)

按 ⌘S 儲存後，可透過儲存狀態選單在 Finder 中顯示更新後的原始檔案。

[![Finder 中原資料夾裡已儲存的 Weekly Plan.hwpx 文件](docs/screenshots/finder-original.png)](docs/screenshots/finder-original.png)

</details>

## 功能比較

| 選擇標準 | Parallex | WinDinghy | Parallels Desktop（官網版） |
| --- | :---: | :---: | :---: |
| **可長期免費使用** | **O** | **O** | **X** · 可試用 14 天 |
| **無須共享整個資料夾，即可編輯選取的單一文件，並將變更儲存到 Mac 上的原始檔案** | **O** | — | — |
| 從 Finder 直接用 Windows 應用程式開啟文件 | **O** | **X** · 預設啟動器只能啟動應用程式 | **O** |
| 在 Mac 上只顯示需要的應用程式視窗，隱藏 Windows 桌面 | **O** · Hancom Hangul、Word、Excel、PowerPoint | **O** | **O** |
| 繼續使用已在 UTM 中安裝的 Windows | **O** | **O** · 需使用進階設定 | **X** · 使用自己的虛擬機器 |

**O** 表示支援，**X** 表示不支援，**—** 表示尚未確認。免費僅指應用程式本身，Windows、Hancom Hangul 和 Microsoft Office 需要另行取得授權。[WinDinghy 使用說明](https://github.com/chrisskurda/windinghy/blob/7b65b3a050fefcba629f38b4d6a25f4148e3ea61/README.md) · [Parallels Desktop 試用說明](https://www.parallels.com/products/desktop/trial/)

## 安裝並連接 Windows

1. 在配備 Apple 晶片並執行 macOS 27.2 或以上版本的 Mac 上開啟 arm64 版 DMG，將 Parallex 拖入「應用程式」資料夾。退出磁碟映像檔後，開啟安裝好的 App。目前的預覽版採用臨時簽署，尚未取得 Apple 公證。[下載安裝檔與校驗檔](https://github.com/byunggilljoe/parallex/releases/latest)
2. 依照初次使用指南安裝 UTM。你可以連接現有的 Windows 11 Arm 虛擬機器，也可以用 Arm64 ISO 建立新的虛擬機器。[UTM](https://getutm.app/) · [Windows 11 Arm64](https://www.microsoft.com/software-download/windows11arm64)
3. 在 UTM 透過 SPICE WebDAV 分享一個可讀寫的 Mac 資料夾。登入 Windows，安裝 UTM 客體工具與需要的辦公軟體。回到 Parallex 的 Windows 設定輔助程式，為目前登入的 Windows 使用者安裝或更新文件輔助程式。

若要在 Windows 啟動時自動登入，請先登入一次，再到 Parallex 首頁開啟 **Windows → Windows 自動登入**。在虛擬機器內的 Microsoft Autologon 輸入 Windows 帳戶密碼，並選擇 **Enable**。若要關閉此功能，請再次開啟工具並選擇 **Disable**。啟用後，能啟動虛擬機器的人都可以使用該帳戶。

## 開啟、編輯與儲存

- 在 Finder 中按右鍵，從「打開檔案的應用程式」選取 Parallex。也可以在 Parallex 主畫面按 ⌘O 開啟文件，或選取應用程式來新增文件。
- 按 ⌘S 儲存。對於共享資料夾以外的文件、從 Finder 開啟的 Word 文件，以及超過 50 MB 的檔案，Parallex 會使用 Windows 工作複本編輯，再把儲存的變更同步回 Mac 原始檔案。可在標題列查看儲存狀態與位置。
- 若要替同步中的文件另存新檔，請按 ⌘⇧S，在 Windows 工作複本所在的資料夾中以新名稱儲存。新檔案會出現在 Mac 原始文件旁邊。
- 使用 ⌘C 和 ⌘V 複製、貼上文字與圖片。啟用自動暫停後，關閉最後一個文件視窗一分鐘後，Parallex 會確認儲存與傳輸已完成，再暫停虛擬機器。下次開啟文件時會自動繼續執行。

使用 Retina 顯示器及相容的直接連線時，檢視器會自動要求較高的解析度。如果先前在 **顯示** 選單中選過畫質，會沿用已儲存的設定。實際解析度受 Windows 工作區大小限制。你可以在 Windows 的 **設定 → 系統 → 顯示器** 調整虛擬機器的顯示解析度。

## 選擇介面語言

首次啟動時，Parallex 會依 macOS 的偏好語言順序選用支援的語言。如果沒有符合的項目，便會顯示英文。中文會優先採用指定的繁體或簡體，未指定時依地區選擇。你可以在「入門指南 → 語言」或主畫面的「設定與工具 → 語言」選擇「繁體中文」或「简体中文」。選擇「系統預設」即可恢復使用 macOS 的設定。已開啟的 Parallex 視窗會立即更新，下次啟動時也會保留選擇。Windows 與辦公軟體的顯示語言請在各自的設定中變更。

## 使用者責任

請自行準備 Windows 及所用辦公軟體的有效授權，完成必要的啟用程序，並遵守各產品的授權條款與所屬組織的規定。Windows 與輔助程式可以讀寫共享資料夾，請只選取有權分享的資料夾。請另外備份重要文件，並在刪除 Windows 工作複本或還原虛擬機器快照前，確認 Mac 上的儲存結果。還原快照可能會撤銷之後在 Windows 中所做的變更。

## 從原始碼建置

安裝 Xcode Command Line Tools 後，在儲存庫根目錄執行 `./build.sh` 即可建置 App。執行 `./scripts/package.sh` 可在 `dist/` 產生 DMG 與 SHA-256 校驗檔。
