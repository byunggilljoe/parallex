#!/bin/sh
set -eu
cd "$(dirname "$0")"
app="${1:-$PWD/Parallex.app}"
case "$app" in /*) ;; *) app="$PWD/$app" ;; esac
osacompile -o "$app" src/App.applescript
res="$app/Contents/Resources"
panel="$res/ParallexControl.app"
osacompile -o "$panel" src/ControlPanel.applescript
plutil -replace CFBundleIdentifier -string local.parallex.control "$panel/Contents/Info.plist"
plutil -replace LSUIElement -bool true "$panel/Contents/Info.plist"
cp resources/icons/Background.icns "$panel/Contents/Resources/"
plutil -remove CFBundleIconName "$panel/Contents/Info.plist" >/dev/null 2>&1 || :
plutil -replace CFBundleIconFile -string Background.icns "$panel/Contents/Info.plist"
./scripts/finish-bundle.sh "$panel"
./viewer/build.sh "$res"
./src/guide/build.sh "$res"
cp src/language.rb src/bridge.rb src/sync.rb src/power.rb src/management.rb src/create-vm.applescript src/boot-installer.applescript src/utm-action.applescript src/guide-action.applescript src/home-action.applescript README*.md "$res/"
mkdir -p "$res/docs/images" "$res/docs/screenshots"
cp docs/images/document-workflow.png "$res/docs/images/"
cp docs/screenshots/*.png "$res/docs/screenshots/"
./scripts/copy-locales.sh "$res"
mkdir -p "$res/resources"
cp resources/blank.docx resources/blank.xlsx resources/blank.pptx resources/Template-Notices.txt "$res/resources/"
./src/build-launchers.sh "$res/Launchers"
mkdir -p "$res/windows"
cp windows/* "$res/windows/"
plist="$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string local.parallex.office "$plist"
plutil -replace CFBundleDevelopmentRegion -string en "$plist"
for lang in en ko zh-Hans zh-Hant ja es de; do
    mkdir -p "$res/$lang.lproj"
    cp "resources/$lang.lproj/InfoPlist.strings" "$res/$lang.lproj/"
done
cp resources/icons/Background.icns "$res/"
for icon in HWP Word Excel PowerPoint; do
    cp "resources/icons/$icon.icns" "$res/"
done
plutil -remove CFBundleIconName "$plist" >/dev/null 2>&1 || :
plutil -replace CFBundleIconFile -string Background.icns "$plist"
plutil -replace CFBundleDocumentTypes -json '[
    {"CFBundleTypeName":"Hancom Hangul Document","CFBundleTypeRole":"Editor","LSHandlerRank":"Alternate","CFBundleTypeExtensions":["hwp","hwpx"],"CFBundleTypeIconFile":"HWP.icns"},
    {"CFBundleTypeName":"Word Document","CFBundleTypeRole":"Editor","LSHandlerRank":"Alternate","CFBundleTypeExtensions":["doc","docx"],"CFBundleTypeIconFile":"Word.icns"},
    {"CFBundleTypeName":"Excel Workbook","CFBundleTypeRole":"Editor","LSHandlerRank":"Alternate","CFBundleTypeExtensions":["xls","xlsx"],"CFBundleTypeIconFile":"Excel.icns"},
    {"CFBundleTypeName":"PowerPoint Presentation","CFBundleTypeRole":"Editor","LSHandlerRank":"Alternate","CFBundleTypeExtensions":["ppt","pptx"],"CFBundleTypeIconFile":"PowerPoint.icns"}
]' "$plist"
plutil -replace CFBundleURLTypes -json '[{"CFBundleURLName":"local.parallex.launch","CFBundleURLSchemes":["parallex"]}]' "$plist"
./scripts/finish-bundle.sh "$app"
