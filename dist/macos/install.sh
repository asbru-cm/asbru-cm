#!/bin/sh
# Install Ásbrú Connection Manager on macOS (Apple Silicon and Intel).
#
# - GTK3 + VTE come from Homebrew and use the native Quartz backend (no XQuartz)
# - Perl modules are installed inside this checkout (./local), nothing global
# - The app bundle is created in ~/Applications (or the folder given as $1)
#
# Usage: dist/macos/install.sh [destination folder for the .app]
set -e

SRC="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$SRC"

if ! command -v brew >/dev/null 2>&1; then
    echo "Homebrew is required: https://brew.sh" >&2
    exit 1
fi
BREW_PREFIX="$(brew --prefix)"

echo "==> Installing Homebrew dependencies"
brew install perl gtk+3 vte3 gobject-introspection cpanminus pkgconf adwaita-icon-theme gtk-vnc gettext

# macOS no longer ships an FTP client: tnftp is the NetBSD ftp that macOS used to include.
# Skipped when an ftp command already exists (e.g. from inetutils, which conflicts with it).
if ! command -v ftp >/dev/null 2>&1; then
    brew install tnftp || echo "WARNING: could not install tnftp, the FTP method will not be available" >&2
fi

# A full Xcode that is older than the Command Line Tools SDK makes the linker
# fail with "tapi error: malformed file / unknown architecture". The Command
# Line Tools always match their own SDK, so prefer them for building XS modules.
if [ -d /Library/Developer/CommandLineTools/usr/bin ]; then
    export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi
export PATH="$BREW_PREFIX/bin:$PATH"
export PKG_CONFIG_PATH="$BREW_PREFIX/lib/pkgconfig:$BREW_PREFIX/share/pkgconfig"

echo "==> Installing Perl modules into $SRC/local"
"$BREW_PREFIX/bin/cpanm" --notest -L local \
    Glib Cairo Cairo::GObject Glib::Object::Introspection Gtk3 Gtk3::SimpleList \
    Crypt::CBC Crypt::Blowfish Crypt::Rijndael \
    Expect IO::Tty IO::Stty YAML File::KeePass Socket6 Net::ARP \
    Data::UUID
# Translations (optional). Homebrew's gettext is not in the default compiler search path
CPATH="$BREW_PREFIX/include" LIBRARY_PATH="$BREW_PREFIX/lib" "$BREW_PREFIX/bin/cpanm" --notest -L local Locale::gettext \
    || echo "WARNING: could not install Locale::gettext, the interface will be in English" >&2

echo "==> Creating the application bundle"
"$SRC/dist/macos/make-app.sh" "${1:-$HOME/Applications}"

cat <<EOF

Done. Start "Ásbrú Connection Manager" from ~/Applications, Launchpad or Spotlight.
Configuration: ~/.config/asbru   Log: ~/Library/Logs/asbru-cm.log
EOF
