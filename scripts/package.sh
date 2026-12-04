#!/bin/sh
# Build a fresh application and an Apple Silicon drag-install disk image.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
output=${1:-"$root/dist"}
if [ -n "${PARALLEX_NOTARY_PROFILE:-}" ] && [ -z "${PARALLEX_SIGN_IDENTITY:-}" ]; then
    echo "PARALLEX_NOTARY_PROFILE requires a Developer ID Application identity in PARALLEX_SIGN_IDENTITY." >&2
    exit 1
fi
mkdir -p "$output"
output=$(cd "$output" && pwd)
work=$(mktemp -d "$output/.package.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
stage="$work/image"
mkdir "$stage"
app="$stage/Parallex.app"
"$root/build.sh" "$app"
codesign --verify --deep --strict "$app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
minimum=$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")
name="Parallex-$version-arm64.dmg"
ln -s /Applications "$stage/Applications"
cat > "$stage/Install - 설치 안내.txt" <<EOF
Parallex $version

Apple Silicon Mac · macOS $minimum or later

1. Drag Parallex to the Applications folder beside it.
2. Eject the disk image and open Parallex from Applications.
3. Follow Getting Started to connect an existing Windows VM or set up UTM and Windows 11 Arm. Install the office apps you plan to use in Windows. You can change the Parallex interface language in Getting Started.

Apple Silicon 맥 · macOS $minimum 이상

1. Parallex 앱을 옆의 Applications(응용 프로그램) 폴더로 드래그하세요.
2. 복사가 끝나면 이 디스크 이미지를 추출하고 응용 프로그램에서 Parallex를 여세요.
3. 처음 사용자 안내에 따라 UTM과 Windows 11 ARM을 준비하고 Windows에 사용할 오피스 앱을 설치하세요. 이미 Windows VM이 있다면 안내에서 연결할 수 있습니다.
4. 처음 사용자 안내의 언어 메뉴에서 Parallex 표시 언어를 바꿀 수 있습니다.

简体中文 · 繁體中文 · 日本語 · Español · Deutsch

简体中文：将 Parallex 拖入“应用程序”文件夹，推出磁盘映像，再打开已安装的应用。请按照入门指南连接 Windows 虚拟机并选择界面语言。

繁體中文：將 Parallex 拖入「應用程式」資料夾，退出磁碟映像檔，再開啟已安裝的應用程式。請依照入門指南連接 Windows 虛擬機器，並選擇介面語言。

日本語：Parallex を「アプリケーション」にドラッグし、ディスクイメージを取り出してから、インストールしたアプリを開いてください。初回ガイドで Windows 仮想マシンの接続と表示言語の選択ができます。

Español: Arrastra Parallex a Aplicaciones, expulsa la imagen de disco y abre la aplicación instalada. Sigue la guía de primeros pasos para conectar la máquina virtual de Windows y elegir el idioma.

Deutsch: Ziehe Parallex in den Ordner „Programme“, wirf das Image aus und öffne die installierte App. In der Einführung kannst du die virtuelle Maschine mit Windows verbinden und die Sprache auswählen.
EOF
hdiutil create -quiet -fs HFS+ -format UDZO -volname "Parallex $version" -srcfolder "$stage" "$work/$name"
if [ -n "${PARALLEX_SIGN_IDENTITY:-}" ]; then
    codesign --timestamp --sign "$PARALLEX_SIGN_IDENTITY" "$work/$name"
fi
if [ -n "${PARALLEX_NOTARY_PROFILE:-}" ]; then
    xcrun notarytool submit "$work/$name" --keychain-profile "$PARALLEX_NOTARY_PROFILE" --wait
    xcrun stapler staple "$work/$name"
    xcrun stapler validate "$work/$name"
fi
hdiutil verify -quiet "$work/$name"
(
    cd "$work"
    shasum -a 256 "$name" > "$name.sha256"
)
mv -f "$work/$name" "$work/$name.sha256" "$output/"
printf 'macOS %s+ (arm64)\n%s\n%s\n' "$minimum" "$output/$name" "$output/$name.sha256"
