# Parallex

[English](README.md) · [한국어](README.ko.md) · **简体中文** · [繁體中文](README.zh-Hant.md) · [日本語](README.ja.md) · [Español](README.es.md) · [Deutsch](README.de.md)

在 Mac 的 Finder 中打开文档，用 Windows 版办公软件编辑。Parallex 通过 UTM 在 Apple 芯片 Mac 上运行 Windows，把编辑窗口显示为 Mac 窗口。HWP、HWPX 使用 Hancom Hangul；DOC、DOCX 使用 Word；XLS、XLSX 使用 Excel；PPT、PPTX 使用 PowerPoint。

## 编辑和保存 Hangul 文档

![从访达打开的 HWPX 文档显示在独立的 Mac 窗口中，Hancom Hangul 在后台的 UTM Windows 虚拟机中运行。按 ⌘S 可保存到原文件。](docs/images/document-workflow.png)

在访达中对 HWPX 文件选择“打开方式”→“Parallex”，即可在独立的 Mac 窗口中编辑文档。在同一台 Mac 的后台，UTM 中的 Windows 虚拟机负责运行 Hancom Hangul。按 ⌘S 即可保存到原文件，无需共享整个文件夹。

<details>
<summary>查看 Hancom Hangul 和 Finder 的实际界面</summary>

直接在 Hangul 中编辑，无需将文件移到共享文件夹

[![Mac 上的 Hancom Hangul 编辑窗口中打开了 Weekly Plan.hwpx，保存状态菜单显示 Mac 上原文件的路径](docs/screenshots/hangul-editor.png)](docs/screenshots/hangul-editor.png)

按 ⌘S 保存后，可通过保存状态菜单在 Finder 中查看更新后的原文件。

[![Finder 中原文件夹里已保存的 Weekly Plan.hwpx 文档](docs/screenshots/finder-original.png)](docs/screenshots/finder-original.png)

</details>

## 功能对比

| 选择标准 | Parallex | WinDinghy | Parallels Desktop（官网版） |
| --- | :---: | :---: | :---: |
| **可长期免费使用** | **O** | **O** | **X** · 可试用 14 天 |
| **无需共享整个文件夹，即可编辑选定的单个文档并将更改保存到 Mac 上的原文件** | **O** | — | — |
| 从 Finder 直接用 Windows 应用打开文档 | **O** | **X** · 默认启动器只能启动应用 | **O** |
| 在 Mac 上只显示所需的应用窗口，隐藏 Windows 桌面 | **O** · Hancom Hangul、Word、Excel、PowerPoint | **O** | **O** |
| 继续使用已在 UTM 中安装的 Windows | **O** | **O** · 需使用高级设置 | **X** · 使用自己的虚拟机 |

**O** 表示支持，**X** 表示不支持，**—** 表示尚未确认。免费仅指应用本身，Windows、Hancom Hangul 和 Microsoft Office 需要另行授权。[WinDinghy 使用说明](https://github.com/chrisskurda/windinghy/blob/7b65b3a050fefcba629f38b4d6a25f4148e3ea61/README.md) · [Parallels Desktop 试用说明](https://www.parallels.com/products/desktop/trial/)

## 安装并连接 Windows

1. 在配备 Apple 芯片且运行 macOS 27.2 或更高版本的 Mac 上，打开 arm64 版 DMG，将 Parallex 拖入“应用程序”文件夹。推出磁盘映像，再打开已安装的应用。当前预览版使用临时签名，尚未经过 Apple 公证。[下载安装包和校验文件](https://github.com/byunggilljoe/parallex/releases/latest)
2. 按照初次使用指南安装 UTM。你可以连接现有的 Windows 11 Arm 虚拟机，也可以使用 Arm64 ISO 创建虚拟机。[UTM](https://getutm.app/) · [Windows 11 Arm64](https://www.microsoft.com/software-download/windows11arm64)
3. 在 UTM 中通过 SPICE WebDAV 以读写模式共享一个 Mac 文件夹。登录 Windows，安装 UTM 客户机工具和需要的办公软件。返回 Parallex 的 Windows 设置助手，为当前登录的 Windows 用户安装或更新文档助手。

要在 Windows 启动时自动登录，请先登录一次，然后在 Parallex 主页打开 **Windows → Windows 自动登录**。在虚拟机内的 Microsoft Autologon 中输入 Windows 账户密码并选择 **Enable**。要关闭此功能，请再次打开该工具并选择 **Disable**。启用后，能启动虚拟机的人都可以使用该账户。

## 打开、编辑与保存

- 在 Finder 中右键点击文件，选择“打开方式”中的 Parallex。也可以在 Parallex 主界面按 ⌘O 打开文档，或选择应用来新建文档。
- 按 ⌘S 保存。对于共享文件夹之外的文档、从 Finder 打开的 Word 文档，以及超过 50 MB 的文件，Parallex 使用 Windows 工作副本进行编辑，再将已保存的更改同步回 Mac 原文件。可在标题栏查看保存状态和位置。
- 对于正在同步的文档，按 ⌘⇧S，在 Windows 工作副本所在文件夹中用新名称保存。新文件会出现在 Mac 原文件旁边。
- 使用 ⌘C 和 ⌘V 复制、粘贴文字和图片。开启自动暂停后，关闭最后一个文档窗口一分钟后，Parallex 会确认保存和传输已完成，再暂停虚拟机。下次打开文档时会自动恢复。

在 Retina 显示器上，使用兼容的直接连接时，查看器会自动请求更高的分辨率。如果已在 **显示** 菜单中选择过画质，则沿用原来的设置。实际分辨率受 Windows 工作区大小限制，可在 Windows 的 **设置 → 系统 → 屏幕** 中调整虚拟机的显示分辨率。

## 选择界面语言

首次启动时，Parallex 会按 macOS 的首选语言顺序选择支持的语言。如果没有匹配项，将显示英语。中文优先采用指定的简体或繁体；未指定时根据地区选择。在「入门指南 → 语言」或主界面的「设置与工具 → 语言」中选择「简体中文」或「繁體中文」。选择「系统默认」可恢复跟随 macOS。已打开的 Parallex 窗口会立即更新，下次启动时也会保留选择。Windows 和办公软件的显示语言可在各自的设置中修改。

## 使用者责任

请自行准备 Windows 和所用办公软件的有效许可证，完成所需的激活，并遵守相应的许可条款和所在组织的规定。Windows 及其助手可以读写共享文件夹，请仅选择有权共享的目录。请单独备份重要文件，并在删除 Windows 工作副本或恢复虚拟机快照之前，检查 Mac 上的保存结果。恢复快照可能会撤销之后在 Windows 中所做的更改。

## 从源码构建

安装 Xcode Command Line Tools 后，在仓库根目录运行 `./build.sh` 构建应用。运行 `./scripts/package.sh` 可在 `dist/` 目录生成 DMG 和 SHA-256 校验文件。
