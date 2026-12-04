#!/bin/sh
set -eu
src=$(cd "$(dirname "$0")" && pwd)
guide="$1/ParallexGuide.app/Contents"
home="$1/ParallexHome.app/Contents"
mkdir -p "$guide/MacOS" "$guide/Resources" "$home/MacOS" "$home/Resources"
cp "$src/Info.plist" "$guide/Info.plist"
cp "$src/Info.plist" "$home/Info.plist"
/usr/bin/plutil -replace CFBundleIdentifier -string local.parallex.office.home "$home/Info.plist"
/usr/bin/plutil -replace CFBundleExecutable -string ParallexHome "$home/Info.plist"
/usr/bin/plutil -replace CFBundleName -string 'Parallex 홈' "$home/Info.plist"
/usr/bin/plutil -replace NSAppleEventsUsageDescription -string '선택한 문서를 열고 UTM의 Windows 가상 머신을 관리합니다.' "$home/Info.plist"
/usr/bin/plutil -insert ParallexPage -string Home "$home/Info.plist"
cp "$src/../../resources/Welcome.html" "$src/../../resources/PanelLanguage.js" "$guide/Resources/"
cp "$src/../../resources/Home.html" "$src/../../resources/PanelLanguage.js" "$home/Resources/"
cp "$src/../../resources/icons/Home.icns" "$guide/Resources/"
cp "$src/../../resources/icons/Home.icns" "$home/Resources/"
for panel in Home Guide; do
    "$src/../../scripts/copy-locales.sh" "$1/Parallex$panel.app/Contents/Resources"
    for lang in en ko zh-Hans zh-Hant ja es de; do
        destination="$1/Parallex$panel.app/Contents/Resources/$lang.lproj"
        mkdir -p "$destination"
        cp "$src/$lang.lproj/$panel.strings" "$destination/InfoPlist.strings"
    done
done
/usr/bin/xcrun clang -arch arm64 -fobjc-arc -Wall -Wextra -mmacosx-version-min=12.0 -framework Cocoa -framework WebKit -framework UniformTypeIdentifiers \
    "$src/main.m" -o "$guide/MacOS/ParallexGuide"
cp "$guide/MacOS/ParallexGuide" "$home/MacOS/ParallexHome"
"$src/../../scripts/finish-bundle.sh" "$guide/.."
"$src/../../scripts/finish-bundle.sh" "$home/.."
