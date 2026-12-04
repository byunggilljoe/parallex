# Parallex

[English](README.md) · [한국어](README.ko.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · **日本語** · [Español](README.es.md) · [Deutsch](README.de.md)

Mac の Finder で開いた書類を、Windows 版のオフィスアプリで編集できます。Parallex は Apple シリコン搭載 Mac 上の UTM で Windows を動かし、編集画面を Mac のウインドウとして表示します。HWP・HWPX は Hancom Hangul、DOC・DOCX は Word、XLS・XLSX は Excel、PPT・PPTX は PowerPoint で開きます。

## Hangul 書類を開いて保存する

![Finder から開いた HWPX 書類が Mac の独立したウインドウに表示され、UTM の Windows 仮想マシンで Hancom Hangul がバックグラウンドで動作する様子。⌘S で元のファイルに保存。](docs/images/document-workflow.png)

Finder で HWPX ファイルの **「このアプリケーションで開く」→「Parallex」** を選ぶと、書類が Mac の独立したウインドウで開きます。同じ Mac のバックグラウンドでは、UTM の Windows 仮想マシン上で Hancom Hangul が動作します。フォルダ全体を共有せずに、⌘S で元のファイルに保存できます。

<details>
<summary>実際の Hancom Hangul と Finder の画面を見る</summary>

共有フォルダに移さずに Hangul で編集

[![Mac の Hancom Hangul で開いた Weekly Plan.hwpx と、Mac 上の元のファイルのパスを表示した保存状況メニュー](docs/screenshots/hangul-editor.png)](docs/screenshots/hangul-editor.png)

⌘S で保存した後、保存状況メニューから更新済みの元のファイルを Finder に表示できます。

[![Finder で元のフォルダに表示された保存済みの Weekly Plan.hwpx](docs/screenshots/finder-original.png)](docs/screenshots/finder-original.png)

</details>

## 機能の比較

| 選ぶときの基準 | Parallex | WinDinghy | Parallels Desktop（公式サイト版） |
| --- | :---: | :---: | :---: |
| **期限なしで無料で使える** | **O** | **O** | **X** · 14 日間の体験版あり |
| **フォルダ全体を共有せず、選んだ書類だけを編集して Mac 上の元のファイルに保存できる** | **O** | — | — |
| Finder で選んだ書類を Windows アプリで直接開ける | **O** | **X** · 標準のランチャーはアプリの起動のみ | **O** |
| Windows のデスクトップを隠し、必要なアプリのウインドウだけを Mac に表示できる | **O** · Hancom Hangul、Word、Excel、PowerPoint | **O** | **O** |
| UTM にインストール済みの Windows をそのまま使える | **O** | **O** · 詳細設定が必要 | **X** · 独自の仮想マシンを使用 |

**O** は対応、**X** は非対応、**—** は未確認を示します。無料かどうかはアプリ本体についての比較です。Windows、Hancom Hangul、Microsoft Office のライセンスは別途必要です。[WinDinghy の利用ガイド](https://github.com/chrisskurda/windinghy/blob/7b65b3a050fefcba629f38b4d6a25f4148e3ea61/README.md) · [Parallels Desktop の体験版](https://www.parallels.com/products/desktop/trial/)

## インストールと初期設定

1. Apple シリコン搭載 Mac（macOS 27.2 以降）で arm64 版の DMG を開き、Parallex を「アプリケーション」にドラッグします。ディスクイメージを取り出し、コピーしたアプリを開いてください。現在のプレビュー版はアドホック署名を使用しており、Apple の公証を受けていません。[ダウンロードとチェックサム](https://github.com/byunggilljoe/parallex/releases/latest)
2. 初回のガイドに従って UTM をインストールし、既存の Windows 11 Arm 仮想マシンを接続するか、Arm64 ISO から新規作成します。[UTM](https://getutm.app/) · [Windows 11 Arm64](https://www.microsoft.com/software-download/windows11arm64)
3. UTM の SPICE WebDAV で Mac のフォルダを読み書き可能な状態で共有します。Windows にログインし、UTM ゲストツールと利用するオフィスアプリをインストールします。Parallex の Windows セットアップ画面から書類用ヘルパーをインストールまたは更新してください。

Windows 起動時に自動でサインインするには、一度 Windows にサインインしてから、Parallex ホームの **Windows → Windows の自動サインイン** を開きます。仮想マシン内の Microsoft Autologon に Windows アカウントのパスワードを入力し、**Enable** を選びます。解除するには同じ画面で **Disable** を選びます。有効にすると、仮想マシンを起動できる人がそのアカウントを使えます。

## 書類の編集と保存

- Finder で書類を右クリックし、「このアプリケーションで開く」から Parallex を選びます。ホームでは ⌘O で既存の書類を開いたり、アプリを選んで新規作成したりできます。
- ⌘S で保存します。共有フォルダ外の書類、Finder から開いた Word 書類、50 MB を超えるファイルは Windows の作業用コピーで編集し、保存した内容を Mac に反映します。タイトルバーで保存先と状態を確認できます。
- 同期対象の書類を別名で保存するには、⌘⇧S を押して、Windows の作業用コピーと同じフォルダに新しい名前で保存します。新しいファイルが Mac の元の書類の隣に作成されます。
- テキストや画像は ⌘C・⌘V でコピー・ペーストできます。自動一時停止を有効にすると、最後の書類ウインドウを閉じてから 1 分後、保存と転送の完了を確認して仮想マシンを一時停止します。次の書類を開くと再開します。

Retina ディスプレイでは、対応する直接接続を使うとビューアが自動で高解像度の画像を要求します。**表示** メニューで保存した設定があれば、そちらが優先されます。表示できる画素数は Windows の作業領域に制限されます。仮想マシンの解像度は Windows の **設定 → システム → ディスプレイ** で変更できます。

## 表示言語

初回は macOS の優先する言語のうち、最初に対応する言語で表示します。対応する言語がない場合は英語で表示します。「はじめに → 言語」またはホームの「設定とツール → 言語」で「日本語」を選べます。「システムのデフォルト」を選ぶと macOS の設定に戻ります。変更は開いている Parallex のウインドウにも反映され、次回起動時も有効です。Windows やオフィスアプリの表示言語は、それぞれの設定で変更してください。

## 利用者の責任

Windows と利用するオフィスアプリのライセンスを用意し、各製品の利用条件、ライセンス認証の要件、所属組織の規則に従ってください。Windows とヘルパーは共有フォルダを読み書きできるため、共有する権限のあるフォルダを選んでください。大切な書類は別途バックアップし、作業用コピーを削除する前や仮想マシンのスナップショットを復元する前に、Mac 側の保存内容を確認してください。

## ソースからのビルド

Xcode Command Line Tools をインストールし、リポジトリのルートで `./build.sh` を実行するとアプリを作成できます。`./scripts/package.sh` で DMG と SHA-256 チェックサムを `dist/` に生成できます。
