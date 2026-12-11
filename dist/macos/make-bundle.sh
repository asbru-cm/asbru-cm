#!/bin/sh
# Build a self-contained "Ásbrú Connection Manager.app" and a .dmg for macOS.
#
# The bundle contains Perl, the CPAN modules, GTK3, VTE, gtk-vnc and every
# library they need, copied from Homebrew: it runs without Homebrew.
# Libraries keep their Homebrew install names; the launcher points
# DYLD_LIBRARY_PATH at the bundled copies (dyld then looks there first, also for
# the libraries GObject Introspection opens through the typelibs), and
# ASBRU_ENV_FOR_EXTERNAL gives external programs (ssh, freerdp...) back the
# original environment, as the Linux AppImage does.
#
# Requirements: dist/macos/install.sh already run (Homebrew deps + ./local).
# The result runs on the macOS version and architecture it was built on, or
# newer (Homebrew bottles are built for one macOS version).
#
# Usage: dist/macos/make-bundle.sh [output folder]   (default: ./build/macos)
set -e

SRC="$(cd "$(dirname "$0")/../.." && pwd)"
BREW="$(brew --prefix)"
OUT="${1:-$SRC/build/macos}"
NAME="Ásbrú Connection Manager"
VERSION="$(sed -n "s/^our \$APPVERSION = '\(.*\)';/\1/p" "$SRC/lib/PACUtils.pm")"
ARCH="$(uname -m)"
# The file name stays ASCII: Ásbrú cannot run from a path with non-ASCII characters
# (the path ends up double-encoded when given to GTK). Dock and menus show $NAME.
APP="$OUT/Asbru Connection Manager.app"
RES="$APP/Contents/Resources"

if [ ! -d "$SRC/local/lib/perl5" ]; then
    echo "Run dist/macos/install.sh first (it builds the Perl modules in ./local)" >&2
    exit 1
fi

echo "==> Building $NAME $VERSION ($ARCH) in $OUT"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$RES/lib/girepository-1.0" "$RES/share"

echo "==> Application files"
mkdir -p "$RES/app"
for f in asbru-cm lib res utils LICENSE README.md; do
    cp -R "$SRC/$f" "$RES/app/"
done
[ -d "$SRC/vendor" ] && cp -R "$SRC/vendor" "$RES/app/"

echo "==> Perl and CPAN modules"
PERL_CELLAR="$(cd "$BREW/opt/perl" && pwd -P)"
mkdir -p "$RES/perl"
cp -R "$PERL_CELLAR/bin" "$PERL_CELLAR/lib" "$RES/perl/"
# The menu bar shows the name of the running program file: the launcher starts Perl
# through this link, so the menu reads "Quit Ásbrú Connection Manager", not "Quit perl"
ln -s perl "$RES/perl/bin/Ásbrú Connection Manager"
mkdir -p "$RES/local/lib"
cp -R "$SRC/local/lib/perl5" "$RES/local/lib/"

echo "==> GObject Introspection typelibs"
cp "$BREW"/lib/girepository-1.0/*.typelib "$RES/lib/girepository-1.0/"

echo "==> Shared data (schemas, icons)"
mkdir -p "$RES/share/glib-2.0/schemas" "$RES/share/icons"
cp "$BREW"/share/glib-2.0/schemas/*.xml "$RES/share/glib-2.0/schemas/" 2>/dev/null || true
"$BREW/bin/glib-compile-schemas" "$RES/share/glib-2.0/schemas"
for theme in Adwaita hicolor; do
    [ -d "$BREW/share/icons/$theme" ] && cp -RL "$BREW/share/icons/$theme" "$RES/share/icons/"
done

echo "==> Image loaders"
LOADERS="$RES/lib/gdk-pixbuf-2.0/loaders"
mkdir -p "$LOADERS"
cp -L "$BREW"/lib/gdk-pixbuf-2.0/2.10.0/loaders/*.so "$LOADERS/"

echo "==> Libraries"
# Copy, under the leaf name they are referenced by, every Homebrew library needed by
# the binaries, the XS modules, the image loaders and the typelibs (closure).
"$BREW/bin/perl" - "$BREW" "$RES" <<'PERL'
use strict; use warnings; use File::Find; use File::Basename; use File::Copy; use File::Glob qw(bsd_glob);
my ($brew, $res) = @ARGV;
my (%copied, @queue);
my @brewlibdirs = ("$brew/lib", bsd_glob("$brew/opt/*/lib"));

sub locate {
    my ($ref, $from) = @_;
    if ($ref =~ m{^\@(?:loader_path|executable_path)/(.+)$}) {
        my $p = dirname($from) . "/$1";
        return $p if -e $p;
        my $leaf = basename($1);
        for my $d (@brewlibdirs) { return "$d/$leaf" if -e "$d/$leaf"; }
        return undef;
    }
    if ($ref =~ m{^\@rpath/(.+)$}) {
        for my $d (dirname($from), @brewlibdirs) { return "$d/$1" if -e "$d/$1"; }
        return undef;
    }
    return -e $ref ? $ref : undef;
}
sub deps {
    my $file = shift;
    my @out = `otool -L "$file" 2>/dev/null`;
    shift @out;
    return map { /^\s+(\S.*?) \(compatibility/ ? $1 : () } @out;
}
sub want {    # a Homebrew library to bundle
    my ($ref, $from) = @_;
    return if $ref =~ m{^/(?:usr/lib|System)/};
    my $path = locate($ref, $from) or do { warn "WARN: $ref (needed by $from) not found\n"; return };
    my $real = Cwd::realpath($path);
    return if index($real, "$res/") == 0;
    my $leaf = basename($ref);
    return if $copied{$leaf}++;
    copy($real, "$res/lib/$leaf") or die "copy $real: $!";
    chmod(0755, "$res/lib/$leaf");
    push @queue, "$res/lib/$leaf";
}
use Cwd ();
# Seeds: every Mach-O file already in the bundle (perl, XS modules, loaders)
find({ no_chdir => 1, wanted => sub {
    return unless -f $_ && !-l $_ && /(?:\.bundle|\.so|\.dylib|\/perl[\d.]*)$/;
    push @queue, $_;
}}, "$res/perl", "$res/local", "$res/lib");
# Seeds: libraries opened by GObject Introspection
for my $t (bsd_glob("$res/lib/girepository-1.0/*.typelib")) {
    open my $fh, '<:raw', $t or next; local $/; my $data = <$fh>;
    # shared-library entries: absolute paths or bare names, comma separated
    while ($data =~ m{([\w/.+@-]*lib[\w.+-]+\.dylib)}g) {
        my $lib = $1;
        if ($lib !~ m{^/}) {
            my ($found) = grep { -e "$_/$lib" } @brewlibdirs;
            $lib = "$found/$lib" if $found;
        }
        want($lib, $t);
    }
}
while (my $f = shift @queue) {
    for my $d (deps($f)) { want($d, $f); }
}
printf "    %d libraries\n", scalar keys %copied;
PERL

echo "==> Image loader cache"
# (query-loaders escapes non-ASCII paths: run it on an ASCII-only copy)
LDRTMP="$(mktemp -d /tmp/asbru-loaders.XXXXXX)"
cp "$LOADERS"/*.so "$LDRTMP/"
DYLD_LIBRARY_PATH="$RES/lib" GDK_PIXBUF_MODULEDIR="$LDRTMP" \
    "$BREW/opt/gdk-pixbuf/bin/gdk-pixbuf-query-loaders" "$LDRTMP"/*.so \
    > "$OUT/loaders.cache.tmp"
"$BREW/bin/perl" -pe 'BEGIN { $d = shift } s/\Q$d\E/\@LOADERS\@/g' "$LDRTMP" "$OUT/loaders.cache.tmp" > "$RES/lib/gdk-pixbuf-2.0/loaders.cache.in"
rm -f "$OUT/loaders.cache.tmp"
rm -rf "$LDRTMP"
grep -q '@LOADERS@' "$RES/lib/gdk-pixbuf-2.0/loaders.cache.in"

echo "==> Launcher, Info.plist, icon"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>org.asbru-cm.asbru</string>
  <key>CFBundleExecutable</key><string>asbru</string>
  <key>CFBundleIconFile</key><string>asbru</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>$(sw_vers -productVersion | cut -d. -f1).0</string>
  <key>LSArchitecturePriority</key><array><string>$ARCH</string></array>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

cat > "$APP/Contents/MacOS/asbru" <<'LAUNCH'
#!/bin/sh
# Self-contained Ásbrú: everything comes from Contents/Resources
RES="$(cd "$(dirname "$0")/../Resources" && pwd)"

# Environment for external programs (ssh, sftp, freerdp, open...): the original one
export ASBRU_ENV_FOR_EXTERNAL="DYLD_LIBRARY_PATH='${DYLD_LIBRARY_PATH}' PERL5LIB='${PERL5LIB}' GI_TYPELIB_PATH='${GI_TYPELIB_PATH}' XDG_DATA_DIRS='${XDG_DATA_DIRS}' GSETTINGS_SCHEMA_DIR='${GSETTINGS_SCHEMA_DIR}' GDK_PIXBUF_MODULE_FILE='${GDK_PIXBUF_MODULE_FILE}' GDK_PIXBUF_MODULEDIR='${GDK_PIXBUF_MODULEDIR}'"

PERLV="$(ls "$RES/perl/lib/perl5" | grep -E '^[0-9]+\.[0-9]+$' | head -1)"
export DYLD_LIBRARY_PATH="$RES/lib"
export PERL5LIB="$RES/local/lib/perl5:$RES/perl/lib/perl5/site_perl/$PERLV:$RES/perl/lib/perl5/$PERLV"
export GI_TYPELIB_PATH="$RES/lib/girepository-1.0"
export XDG_DATA_DIRS="$RES/share"
export GSETTINGS_SCHEMA_DIR="$RES/share/glib-2.0/schemas"
export GDK_PIXBUF_MODULEDIR="$RES/lib/gdk-pixbuf-2.0/loaders"
CACHE="$HOME/Library/Caches/org.asbru-cm.asbru"
mkdir -p "$CACHE" "$HOME/Library/Logs"
LC_ALL=C sed "s|@LOADERS@|$RES/lib/gdk-pixbuf-2.0/loaders|g" "$RES/lib/gdk-pixbuf-2.0/loaders.cache.in" > "$CACHE/loaders.cache"
export GDK_PIXBUF_MODULE_FILE="$CACHE/loaders.cache"
export ASBRU_IS_MACOS_BUNDLE=1
export ASBRU_ENV_FOR_INTERNAL="DYLD_LIBRARY_PATH='${DYLD_LIBRARY_PATH}' PERL5LIB='${PERL5LIB}' GI_TYPELIB_PATH='${GI_TYPELIB_PATH}' XDG_DATA_DIRS='${XDG_DATA_DIRS}' GSETTINGS_SCHEMA_DIR='${GSETTINGS_SCHEMA_DIR}' GDK_PIXBUF_MODULE_FILE='${GDK_PIXBUF_MODULE_FILE}' GDK_PIXBUF_MODULEDIR='${GDK_PIXBUF_MODULEDIR}'"
# Finder-launched apps get no LANG
export LANG="${LANG:-en_US.UTF-8}"

exec "$RES/perl/bin/Ásbrú Connection Manager" "$RES/app/asbru-cm" "$@" >> "$HOME/Library/Logs/asbru-cm.log" 2>&1
LAUNCH
chmod +x "$APP/Contents/MacOS/asbru"

ICONSET="$(mktemp -d)/asbru.iconset"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
    sips -z $s $s "$SRC/res/asbru-logo-400.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    d=$((s*2)); sips -z $d $d "$SRC/res/asbru-logo-400.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$RES/asbru.icns"

echo "==> Cleaning up"
rm -rf "$RES/perl/lib/perl5/"*/pod "$RES/perl/share" 2>/dev/null || true
find "$APP" -name '.DS_Store' -delete

echo "==> Ad-hoc signature"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || codesign --force --deep --sign - "$APP"

echo "==> Disk image"
DMG="$OUT/Asbru-Connection-Manager-$VERSION-macOS-$ARCH.dmg"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG"
rm -rf "$STAGE"
du -sh "$APP" "$DMG"
echo "Created: $DMG"
