#!/bin/sh
# Apply release metadata and sign each nested bundle before its containing app.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
bundle=$1
plist="$bundle/Contents/Info.plist"
version=$(cat "$root/VERSION")
if ! printf '%s\n' "$version" | /usr/bin/grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
    echo "VERSION must contain a numeric major.minor.patch version." >&2
    exit 1
fi
executable="$bundle/Contents/MacOS/$(plutil -extract CFBundleExecutable raw "$plist")"
lipo "$executable" -verify_arch arm64
if [ "$(lipo -archs "$executable")" != arm64 ]; then
    lipo "$executable" -thin arm64 -output "$executable"
fi

# osacompile copies its host macOS applet executable. Its deployment target
# can be newer than the one used to compile our native viewer and Home.
load_commands=$(xcrun vtool -arch arm64 -show-build "$executable")
minimum=$(printf '%s\n' "$load_commands" | awk '$1 == "minos" {print $2; exit}')
test -n "$minimum" || { echo "Missing arm64 deployment target: $executable" >&2; exit 1; }
minimum=$(
    {
        printf '%s\n' 12.0 "$minimum"
        for nested in "$bundle/Contents/Resources/"*.app "$bundle/Contents/Resources/Launchers/"*.app; do
            if [ -d "$nested" ]; then plutil -extract LSMinimumSystemVersion raw "$nested/Contents/Info.plist"; fi
        done
    } | sort -t . -k1,1n -k2,2n -k3,3n | tail -1
)
plutil -replace LSMinimumSystemVersion -string "$minimum" "$plist"
plutil -remove LSMinimumSystemVersionByArchitecture "$plist" >/dev/null 2>&1 || :
plutil -replace CFBundleShortVersionString -string "$version" "$plist"
plutil -replace CFBundleVersion -string "$version" "$plist"

if [ -n "${PARALLEX_SIGN_IDENTITY:-}" ]; then
    codesign --force --timestamp --options runtime --entitlements "$root/scripts/automation.entitlements" \
        --sign "$PARALLEX_SIGN_IDENTITY" "$bundle"
else
    codesign --force --sign - "$bundle"
fi
codesign --verify --strict "$bundle"
