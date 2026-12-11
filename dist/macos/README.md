# Ásbrú Connection Manager on macOS

Ásbrú runs natively on macOS (Apple Silicon and Intel) using the GTK3 Quartz
backend from Homebrew. No XQuartz is needed.

## Install

Requirements: [Homebrew](https://brew.sh) and the Xcode Command Line Tools
(`xcode-select --install`).

```sh
git clone <this repository> ~/asbru-cm
cd ~/asbru-cm
dist/macos/install.sh
```

The script:

1. installs `perl`, `gtk+3`, `vte3`, `gobject-introspection` and a few helpers with Homebrew;
2. installs the Perl modules into `./local` inside the checkout (nothing system-wide);
3. creates **Ásbrú Connection Manager.app** in `~/Applications`.

Start it from Launchpad, Spotlight or `~/Applications`.

| What          | Where                              |
|---------------|------------------------------------|
| Configuration | `~/.config/asbru`                  |
| Log           | `~/Library/Logs/asbru-cm.log`      |

To update: `git pull && dist/macos/install.sh`.
To uninstall: delete the app, the checkout and, if you want, `~/.config/asbru`.

## Status

Tested on macOS 27 (Apple Silicon):

- Main window, connection tree, native rendering with light theme
- Integrated VTE terminal, local shell
- SSH with saved password: host key prompt and password are answered automatically
- Single instance: `--start-uuid` / `--start-shell` from a second launch go to the running app

Not tested yet (should work, same code as Linux): key authentication, jump hosts,
Expect scripts, clusters, KeePassXC integration, SFTP/Telnet/Mosh methods.

## Known limitations

- **RDP/VNC embedding** (GtkSocket/XEmbed) is X11-only. Use external viewers.
- **Tray icon**: there is no AppIndicator on macOS.
- **"Start at login"** writes a Linux `.desktop` file. Use System Settings › General › Login Items instead.
- **PCC syntax highlighting** needs GtkSourceView 2, which is not packaged for macOS. Everything else in PCC works.
- Saved passwords are stored in `asbru.yml` the same way as on Linux: obfuscated with a fixed
  key, **not** strongly encrypted. For real protection, use the KeePassXC integration.

## Changes made for macOS

- `lib/ex/Wnck.pm`, `lib/ex/Gtk3/Gdk.pm`: skip the X11-only libraries (libwnck, GdkX11) on macOS.
- `lib/ex/OSSP/uuid.pm`: pure-Perl replacement for libossp-uuid (v4 UUIDs).
- `PACUtils.pm`: Net::ARP is optional (falls back to `arp -n`), no X window list, `uname` from `PATH`.
- `PACMain.pm`: GApplication single-instance support needs D-Bus, which macOS does not have.
  On macOS a UNIX socket in the config `tmp/` folder is used instead, so `--start-uuid`,
  `--start-shell`, `--quick-conn`, etc. reach the running instance and a second copy never starts.
- `asbru-cm`: on macOS, set Homebrew paths, `GDK_BACKEND=quartz` and an `xdg-open` → `open` shim.
- Hard-coded `/usr/bin/xdg-open` and `/bin/grep` replaced with `PATH` lookups.

### Build note

If a full Xcode is installed but older than the Command Line Tools SDK, XS modules fail to link
with `tapi error: malformed file ... unknown architecture`. `install.sh` builds with
`DEVELOPER_DIR=/Library/Developer/CommandLineTools` to avoid this.
