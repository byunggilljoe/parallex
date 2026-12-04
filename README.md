# Parallex

[한국어](README.ko.md) · [Download for Mac](https://github.com/byunggilljoe/parallex/releases/latest)

Open a document in Finder and edit it in its Windows application, in a window on your Mac. Parallex uses UTM to run Windows on Apple Silicon. It brings the editing window to macOS, forwards keyboard and mouse input, and writes saved changes back to your Mac file.

| Documents | Windows application |
| --- | --- |
| HWP, HWPX | Hancom Hangul |
| DOC, DOCX | Microsoft Word |
| XLS, XLSX | Microsoft Excel |
| PPT, PPTX | Microsoft PowerPoint |

## Install and connect Windows

1. On an **Apple Silicon Mac running macOS 27.2 or later**, download the arm64 DMG from Releases. Open it, drag **Parallex** into **Applications**, eject the image, and launch the installed app. The current preview uses an ad-hoc signature and has not been notarized by Apple. [Release downloads and checksums](https://github.com/byunggilljoe/parallex/releases/latest) · [Apple’s guidance on opening downloaded apps](https://support.apple.com/en-us/102445)
2. Open **Getting Started**. Install UTM in your system or user Applications folder. Connect an existing Windows 11 Arm VM, or use the guide to create one from an Arm64 ISO. [UTM](https://getutm.app/) · [Windows 11 Arm64 download](https://www.microsoft.com/software-download/windows11arm64)
3. Give the VM **read/write** access to a Mac folder through UTM’s **SPICE WebDAV** sharing. In Windows, install the UTM guest tools, sign in, and install the office applications you plan to use.
4. In the Windows setup assistant in Parallex, install or update the document helpers for the signed-in Windows user. Open a copy of a test document, edit it, press **⌘S**, and check the Mac original.

## Open, edit, and save

- **Open a file.** In Finder, choose **Open With → Parallex**, or press **⌘O** in Parallex Home. Pick an application in Home to start a new document. The open-window list brings a document forward even if you minimized it.
- **Save back to the Mac.** Press **⌘S**. Files outside the shared folder, Word documents opened through Finder, and files larger than 50 MB use a Windows working copy. Parallex syncs saved changes back to the original Mac location. The save-status button in the title bar shows where a synced file was written.
- **Save under a new name.** For a synced working copy, press **⌘⇧S** and save under the new name alongside the working file in Windows. The new copy appears next to the Mac original. If both systems edit the original independently, Parallex preserves the Windows version in a separate file.
- **Copy and paste.** Use **⌘C / ⌘V** for text and images. When copying a picture from Hangul’s context menu, wait for the copy confirmation before pasting into a Mac app that accepts images.
- **Manage power.** With automatic pausing enabled, Parallex waits one minute after the last document window closes, then checks for pending saves and transfers before pausing the VM. Opening another document resumes Windows. The switch is in Home under **Windows**.

## Choose a language

On first launch, Parallex follows the order of your Mac’s preferred languages and uses the first supported language, Korean or English. It uses English when neither appears. Choose **Language** in **Getting Started** or **Home → Settings & Tools** to select **한국어**, **English**, or the system default. The choice applies across Parallex and is remembered the next time you open it. Windows and each office application keep their own display-language settings.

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

To check a downloaded DMG, place it and the matching checksum file in the same folder and run `shasum -a 256 -c Parallex-0.2.0-arm64.dmg.sha256`. The minimum macOS version of a source-built package depends on the AppleScript runtime on the build Mac.

For a Developer ID distribution, set `PARALLEX_SIGN_IDENTITY` to the certificate name. To also submit the DMG for notarization and staple the ticket, set `PARALLEX_NOTARY_PROFILE` to the name of a configured `notarytool` Keychain profile before running the packaging script. [Bundled template notices](resources/Template-Notices.txt)
