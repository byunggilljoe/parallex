# Parallex

**English** · [한국어](README.ko.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [日本語](README.ja.md) · [Español](README.es.md) · [Deutsch](README.de.md) · [Download for Mac](https://github.com/byunggilljoe/parallex/releases/latest)

Open a document in Finder and edit it in its Windows application, in a window on your Mac. Parallex uses UTM to run Windows on Apple Silicon. It brings the editing window to macOS, forwards keyboard and mouse input, and writes saved changes back to your Mac file.

## Editing and saving a Hangul document

![Finder opens an HWPX file in its own Mac window. Behind that window, Hancom Hangul runs in a Windows VM in UTM. ⌘S updates the original file.](docs/images/document-workflow.png)

In Finder, choose **Open With → Parallex** for an HWPX file. You edit the document in its own Mac window while a Windows VM in UTM runs Hancom Hangul in the background on the same Mac. Press ⌘S to save to the original file without sharing its folder.

<details>
<summary>Show the actual Hangul and Finder windows</summary>

Edit in Hangul without moving the file to a shared folder

[![Weekly Plan.hwpx open in Hancom Hangul on the Mac, with the save-status menu showing the path to the Mac original](docs/screenshots/hangul-editor.png)](docs/screenshots/hangul-editor.png)

After ⌘S, use the save-status menu to reveal the updated original in Finder.

[![Finder showing the saved Weekly Plan.hwpx in its original folder](docs/screenshots/finder-original.png)](docs/screenshots/finder-original.png)

</details>

| Documents | Windows application |
| --- | --- |
| HWP, HWPX | Hancom Hangul |
| DOC, DOCX | Microsoft Word |
| XLS, XLSX | Microsoft Excel |
| PPT, PPTX | Microsoft PowerPoint |

## Compare ways to use Windows apps on a Mac

| What you want to do | Parallex | WinDinghy | Parallels Desktop (Standard) |
|---|:---:|:---:|:---:|
| **Use the app for free with no time limit** | **O** | **O** | **X** · 14-day trial |
| **Edit a single document and save back to the Mac original without sharing its folder** | **O** | — | — |
| Open a document from Finder directly in its Windows app | **O** | **X** · default launchers open the app only | **O** |
| Show just the app window on your Mac, with the Windows desktop hidden | **O** · Hancom Hangul, Word, Excel, PowerPoint | **O** | **O** |
| Keep using Windows in your existing UTM VM | **O** | **O** · advanced settings | **X** · uses its own VM |

**O** means supported, **X** means unsupported, and **—** means we could not verify this behavior. Pricing covers the Mac app itself. Windows, Hancom Hangul, and Microsoft Office require separate licenses. [WinDinghy guide](https://github.com/chrisskurda/windinghy/blob/7b65b3a050fefcba629f38b4d6a25f4148e3ea61/README.md) · [Parallels Desktop trial](https://www.parallels.com/products/desktop/trial/)

## Install and connect Windows

1. On an **Apple Silicon Mac running macOS 27.2 or later**, download the arm64 DMG from Releases. Open it, drag **Parallex** into **Applications**, eject the image, and launch the installed app. The current preview uses an ad-hoc signature and has not been notarized by Apple. [Release downloads and checksums](https://github.com/byunggilljoe/parallex/releases/latest) · [Apple’s guidance on opening downloaded apps](https://support.apple.com/en-us/102445)
2. Open **Getting Started**. Install UTM in your system or user Applications folder. Connect an existing Windows 11 Arm VM, or use the guide to create one from an Arm64 ISO. [UTM](https://getutm.app/) · [Windows 11 Arm64 download](https://www.microsoft.com/software-download/windows11arm64)
3. Give the VM **read/write** access to a Mac folder through UTM’s **SPICE WebDAV** sharing. In Windows, install the UTM guest tools, sign in, and install the office applications you plan to use.
4. In the Windows setup assistant in Parallex, install or update the document helpers for the signed-in Windows user. Open a copy of a test document, edit it, press **⌘S**, and check the Mac original.

To sign in automatically when Windows starts, sign in once and open **Windows → Automatic Windows sign-in** in Parallex Home. Enter your Windows account password in Microsoft Autologon inside the VM and choose **Enable**. To turn it off, reopen Autologon and choose **Disable**. Anyone who can start that VM can use the account. [Microsoft Autologon](https://learn.microsoft.com/en-us/sysinternals/downloads/autologon)

## Open, edit, and save

- **Open a file.** In Finder, choose **Open With → Parallex**, or press **⌘O** in Parallex Home. Pick an application in Home to start a new document. The open-window list brings a document forward even if you minimized it.
- **Save back to the Mac.** Press **⌘S**. Files outside the shared folder, Word documents opened through Finder, and files larger than 50 MB use a Windows working copy. Parallex syncs saved changes back to the original Mac location. The save-status button in the title bar shows where a synced file was written.
- **Save under a new name.** For a synced working copy, press **⌘⇧S** and save under the new name alongside the working file in Windows. The new copy appears next to the Mac original. If both systems edit the original independently, Parallex preserves the Windows version in a separate file.
- **Copy and paste.** Use **⌘C / ⌘V** between document viewers connected to the same Windows VM to keep Excel formulas, formatted text, and pictures. You can also copy text and images between a viewer and a Mac app. When copying a picture from Hangul’s context menu, wait for the copy confirmation before pasting into a Mac app that accepts images.
- **Sharper text on Retina displays.** The viewer requests Retina pixels automatically on a compatible direct connection. A choice you already saved in **Display** takes precedence. Check **Display → Display and Input Latency…** for the requested and received sizes. If the Windows work area is too small, increase the VM’s resolution in **Windows Settings → System → Display**. UTM guest tools and **Auto resolution** let the Windows display follow the size of the UTM window. [UTM display guide](https://docs.getutm.app/guest-support/dynamic-resolution/)
- **Manage power.** With automatic pausing enabled, Parallex waits one minute after the last document window closes, then checks for pending saves and transfers before pausing the VM. Opening another document resumes Windows. The switch is in Home under **Windows**.

## Choose a language

The interface is available in **한국어**, **English**, **简体中文**, **繁體中文**, **日本語**, **Español**, and **Deutsch**. On first launch, Parallex uses the first supported language in your Mac’s preferred-language list, falling back to English. For Chinese, it honors the preferred script or, when none is specified, the region.

To switch, open **Getting Started → Language** or **Home → Settings & Tools → Language**. Choose a language to update the open Parallex windows, or select **System default** to follow macOS again. Your choice is remembered next time. Windows and each office application have their own display-language settings.

## Responsible use

- **Software licenses.** Prepare your own Windows installation and appropriately licensed copies of the office applications you use. You are responsible for their activation and for following the license terms and your organization’s rules.
- **Document access.** The Windows guest and its helpers can access the Mac folder you share. Choose a folder you are authorized to share, particularly on a work computer or when handling someone else’s documents.
- **Backups and recovery.** Keep an independent backup of important files. Check the save status and verify the Mac copy before deleting a Windows working file or restoring a VM snapshot. Restoring a snapshot can roll back Windows changes made after that snapshot.

## Build from source

On an Apple Silicon Mac with Xcode Command Line Tools installed, run the following from the repository root.

```sh
./build.sh           # Build Parallex.app
./scripts/package.sh # Build a fresh DMG and its .sha256 file in dist/
```

To check a downloaded DMG, place it and the matching checksum file in the same folder and run `shasum -a 256 -c Parallex-0.4.0-arm64.dmg.sha256`. The minimum macOS version of a source-built package depends on the AppleScript runtime on the build Mac.

For a Developer ID distribution, set `PARALLEX_SIGN_IDENTITY` to the certificate name. To also submit the DMG for notarization and staple the ticket, set `PARALLEX_NOTARY_PROFILE` to the name of a configured `notarytool` Keychain profile before running the packaging script. [Bundled template notices](resources/Template-Notices.txt)
