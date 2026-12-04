#!/bin/sh
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$1"
cp -R "$root/resources/locales" "$1/"
