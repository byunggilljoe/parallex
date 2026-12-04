#!/bin/sh
set -eu
dest="$1"
icons="$(dirname "$0")/../resources/icons"
mkdir -p "$dest"
for family in hwp word excel powerpoint; do
    case "$family" in
        hwp) name="한글"; icon=HWP ;;
        word) name="Word"; icon=Word ;;
        excel) name="Excel"; icon=Excel ;;
        powerpoint) name="PowerPoint"; icon=PowerPoint ;;
    esac
    app="$dest/$name (Windows).app"
    osacompile -o "$app" -e "do shell script \"/usr/bin/open -b local.parallex.office parallex://app/$family\""
    plutil -replace CFBundleIdentifier -string "local.parallex.launch.$family" "$app/Contents/Info.plist"
    if [ "$family" = hwp ]; then
        plutil -replace CFBundleDisplayName -string "$name (Windows)" "$app/Contents/Info.plist"
        for lang in en ko zh-Hans zh-Hant ja es de; do
            folder="$app/Contents/Resources/$lang.lproj"
            mkdir -p "$folder"
            label="Hancom Hangul (Windows)"
            if [ "$lang" = ko ]; then label="$name (Windows)"; fi
            printf '"CFBundleDisplayName" = "%s";\n' "$label" > "$folder/InfoPlist.strings"
        done
    fi
    cp "$icons/$icon.icns" "$app/Contents/Resources/"
    plutil -remove CFBundleIconName "$app/Contents/Info.plist" >/dev/null 2>&1 || :
    plutil -replace CFBundleIconFile -string "$icon.icns" "$app/Contents/Info.plist"
    "$(dirname "$0")/../scripts/finish-bundle.sh" "$app"
done
