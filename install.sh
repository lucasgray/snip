#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

bundle="$HOME/Applications/Snip.app"
staged="dist/Snip.app"
identity="${SNIP_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/ && !/REVOKED/ { print $2; exit }')}"

if [[ -z "$identity" ]]; then
  echo "No valid Apple Development certificate found. Set SNIP_SIGN_IDENTITY." >&2
  exit 1
fi

swift build -c release --product Snip

rm -rf "$staged"
mkdir -p "$staged/Contents/MacOS"
cp .build/release/Snip "$staged/Contents/MacOS/Snip"
cp Info.plist "$staged/Contents/Info.plist"
codesign --force --options runtime --sign "$identity" "$staged"

pkill -x Snip || true
mkdir -p "$HOME/Applications"
rm -rf "$bundle"
cp -R "$staged" "$bundle"
open "$bundle"

echo "Installed $bundle"
