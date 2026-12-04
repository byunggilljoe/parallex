#!/bin/sh
set -eu
cd "$(dirname "$0")"
dest="$1/ParallexViewer.app/Contents"
mkdir -p "$dest/MacOS" "$dest/Resources"
cp Info.plist "$dest/Info.plist"
cp -R ./*.lproj "$dest/Resources/"
../scripts/copy-locales.sh "$dest/Resources"
for icon in HWP Word Excel PowerPoint; do
    cp "../resources/icons/$icon.icns" "$dest/Resources/"
done
cp ../resources/icons/Home.icns "$dest/Resources/Viewer.icns"
/usr/bin/xcrun clang -arch arm64 -fobjc-arc -Wall -Wextra -mmacosx-version-min=12.0 -framework Cocoa -framework ImageIO -framework CoreGraphics Viewer.m DirectLink.m -o "$dest/MacOS/ParallexViewer"
../scripts/finish-bundle.sh "$1/ParallexViewer.app"
