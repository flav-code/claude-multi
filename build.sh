#!/bin/bash
# Builds an extra Claude Desktop app ("Claude 2", "Claude 3", ...) from
# /Applications/Claude.app: an APFS clone (almost free on disk) with its own bundle id,
# name, data folder and optional icon, re-signed locally. Each app runs this script again
# by itself when Claude.app has been updated.
#
# Usage: build.sh      creates the next free app (Claude 2, then 3, 4, 5...)
#        build.sh N    (re)builds Claude N
set -euo pipefail

APPS=/Applications
SRC="$APPS/Claude.app"
HERE="$(cd "$(dirname "$0")" && pwd)"
PB=/usr/libexec/PlistBuddy
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
# Entitlements tied to Anthropic's provisioning profile: macOS kills the app if they stay
# without the official signature.
RESTRICTED=(com.apple.application-identifier com.apple.developer.team-identifier keychain-access-groups com.apple.developer.associated-domains)

[ -d "$SRC" ] || { echo "Claude.app not found in $APPS: install Claude Desktop first."; exit 1; }

if [ $# -eq 0 ]; then
  N=2
  while [ -e "$APPS/Claude $N.app" ]; do N=$((N + 1)); done
else
  N="$1"
fi
[[ "$N" =~ ^([2-9]|[1-9][0-9]+)$ ]] || { echo "Usage: $0 [N]   (N = 2, 3, 4...)"; exit 1; }

NAME="Claude $N"
BUNDLE_ID="local.claude-multi.claude-$N"
DATA="Claude-$N"
EXEC="claude-$N"
ICON="$HERE/Claude$N.icns"  # optional: without it the app keeps Claude's own icon
DST="$APPS/$NAME.app"
TMP="$APPS/.$NAME.build.app"
OLD="$APPS/.$NAME.old.app"

echo "$(date '+%F %T') building $NAME from Claude $($PB -c 'Print :CFBundleShortVersionString' "$SRC/Contents/Info.plist")"

# Never delete anything but our own app.
if [ -e "$DST" ]; then
  id=$($PB -c "Print :CFBundleIdentifier" "$DST/Contents/Info.plist" 2>/dev/null || true)
  [ "$id" = "$BUNDLE_ID" ] || { echo "Refusing: $DST has bundle id '$id', not $BUNDLE_ID"; exit 1; }
fi

rm -rf "$TMP"
cp -cR "$SRC" "$TMP"
C="$TMP/Contents"
rm -f "$C/embedded.provisionprofile"

# CFBundleName stays "Claude": Electron uses it to find its "Claude Helper" apps.
# No claude:// scheme nor file types, so the official Claude keeps them.
$PB -c "Set :CFBundleIdentifier $BUNDLE_ID" \
    -c "Set :CFBundleDisplayName '$NAME'" \
    -c "Set :CFBundleExecutable $EXEC" \
    -c "Delete :CFBundleURLTypes" \
    -c "Delete :CFBundleDocumentTypes" \
    "$C/Info.plist"
if [ -f "$ICON" ]; then
  cp "$ICON" "$C/Resources/Claude$N.icns"
  $PB -c "Delete :CFBundleIconName" -c "Set :CFBundleIconFile Claude$N" "$C/Info.plist"
fi

BUILD_Q=$(printf %q "$HERE/build.sh")
cat > "$C/MacOS/$EXEC" <<EOF
#!/bin/bash
# Entry point of $NAME: refuses to start if its data folder is already in use, rebuilds
# itself when Claude.app has been updated, then starts the real Claude on its own data folder.
APP="$DST"
DATA_DIR="\$HOME/Library/Application Support/$DATA"
if pgrep -f "user-data-dir=\$DATA_DIR( |\\\$)" >/dev/null; then
  osascript -e 'display alert "$NAME is already open" message "Its data folder is used by another Claude window. Quit it (Cmd+Q), then try again."' >/dev/null
  exit 0
fi
BUILD=$BUILD_Q
ver() { /usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "\$1/Contents/Info.plist" 2>/dev/null; }
if [ "\$(ver "$SRC")" != "\$(ver "\$APP")" ] && [ -x "\$BUILD" ]; then
  "\$BUILD" $N >> "\$HOME/Library/Logs/claude-$N-build.log" 2>&1 || true
fi
exec "\$APP/Contents/MacOS/Claude" --user-data-dir="\$DATA_DIR" "\$@"
EOF
chmod +x "$C/MacOS/$EXEC"

# Local (ad hoc) re-signature, inside out, keeping each sub-program's entitlements
# (virtualization for Cowork, etc.).
for f in "$C/Frameworks/"*.framework "$C/Frameworks/"*.app "$C/Helpers/"*; do
  codesign --force --deep -s - --preserve-metadata=entitlements "$f"
done
ENTS=$(mktemp -t claude-ents)
codesign -d --entitlements - --xml "$SRC/Contents/MacOS/Claude" > "$ENTS"
for k in "${RESTRICTED[@]}"; do $PB -c "Delete :$k" "$ENTS" 2>/dev/null || true; done
codesign --force -s - --entitlements "$ENTS" "$C/MacOS/Claude"
codesign --force -s - --entitlements "$ENTS" "$TMP"
rm -f "$ENTS"
codesign --verify "$TMP"

rm -rf "$OLD"
if [ -e "$DST" ]; then mv "$DST" "$OLD"; fi
mv "$TMP" "$DST"
rm -rf "$OLD"
"$LSREGISTER" -f "$DST"
echo "$(date '+%F %T') ok: $DST (data in ~/Library/Application Support/$DATA)"
