#!/bin/sh
# Build "Ásbrú Connection Manager.app" that runs Asbru from a source checkout.
# Usage: dist/macos/make-app.sh [destination dir] (default: ~/Applications)
set -e
SRC="$(cd "$(dirname "$0")/../.." && pwd)"
BREW_PREFIX="$(brew --prefix 2>/dev/null || echo /opt/homebrew)"
VERSION="$(sed -n "s/^our \$APPVERSION = '\(.*\)';/\1/p" "$SRC/lib/PACUtils.pm")"
DEST="${1:-$HOME/Applications}"
APP="$DEST/Ásbrú Connection Manager.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Ásbrú Connection Manager</string>
  <key>CFBundleDisplayName</key><string>Ásbrú Connection Manager</string>
  <key>CFBundleIdentifier</key><string>org.asbru-cm.asbru</string>
  <key>CFBundleExecutable</key><string>asbru</string>
  <key>CFBundleIconFile</key><string>asbru</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

cat > "$APP/Contents/MacOS/asbru" <<LAUNCH
#!/bin/sh
# Finder-launched apps get a minimal PATH and no LANG
export PATH="$BREW_PREFIX/bin:\$PATH"
export LANG="\${LANG:-en_US.UTF-8}"
export PERL5LIB="$SRC/local/lib/perl5\${PERL5LIB:+:\$PERL5LIB}"
mkdir -p "\$HOME/Library/Logs"
exec "$APP/Contents/MacOS/Ásbrú Connection Manager" "$SRC/asbru-cm" "\$@" >> "\$HOME/Library/Logs/asbru-cm.log" 2>&1
LAUNCH
chmod +x "$APP/Contents/MacOS/asbru"
# The menu bar shows the name of the running program file: start Perl through a
# link named after the app, so it reads "Quit Ásbrú Connection Manager", not "Quit perl"
ln -s "$BREW_PREFIX/bin/perl" "$APP/Contents/MacOS/Ásbrú Connection Manager"

# Icon from the PNG logo
ICONSET="$(mktemp -d)/asbru.iconset"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$SRC/res/asbru-logo-400.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s*2)); sips -z $d $d "$SRC/res/asbru-logo-400.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/asbru.icns" || true
echo "Created: $APP"
