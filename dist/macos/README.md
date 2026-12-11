# Ásbrú Connection Manager on macOS

Ásbrú runs natively on macOS (Apple Silicon and Intel) using the GTK3 Quartz
backend from Homebrew. No XQuartz is needed.

## Install

There are three ways to install it:

| Way | For | Command / file |
|-----|-----|----------------|
| Disk image | Apple Silicon, macOS 27+ | `Asbru-Connection-Manager-<version>-macOS-arm64.dmg` from the releases |
| Homebrew   | Apple Silicon and Intel  | `brew install giuliolibrando/asbru/asbru-cm` |
| Source     | development              | `dist/macos/install.sh` (below) |

**Disk image.** Self-contained: Perl, GTK, VTE and gtk-vnc are inside the app, Homebrew is
not needed. Drag *Asbru Connection Manager* onto *Applications*. The app is only signed
ad hoc, so the first launch is blocked: go to *System Settings › Privacy & Security* and click
*Open Anyway* (or run `xattr -dr com.apple.quarantine "/Applications/Asbru Connection Manager.app"`).
It runs on the macOS version it was built on or newer, because Homebrew's libraries are built
for one macOS version.

**Homebrew.** Builds the Perl modules on your Mac, so it works on any macOS that Homebrew
supports. Then `cp -R "$(brew --prefix asbru-cm)/Asbru Connection Manager.app" ~/Applications/`
for Launchpad and Spotlight, or just run `asbru-cm`.

**Source.** Requirements: [Homebrew](https://brew.sh) and the Xcode Command Line Tools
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

To build the disk image: `dist/macos/make-bundle.sh` (after `install.sh`), output in `./build/macos`.

## Status

Tested on macOS 27 (Apple Silicon) against OpenSSH servers in Docker:

- Main window, connection tree, native rendering with light theme
- Integrated VTE terminal, local shell
- SSH with saved password (host key prompt and password answered automatically)
- SSH with key authentication
- Jump host (target reachable only through the jump server)
- SFTP
- FTP (tnftp, installed by `install.sh` when no `ftp` command exists): login with the saved password, listing, download
- "Start at login" (Preferences): LaunchAgent created and removed
- Expect scripts (command sent after login)
- KeePassXC integration (`<username|entry>` / `<password|entry>` resolved through keepassxc-cli)
- Passwords stored in and read back from the Keychain
- Single instance: `--start-uuid` / `--start-shell` from a second launch go to the running app,
  without starting GTK (no extra Dock icon)
- Connections do not add a "perl" icon to the Dock
- Clusters (typing in one terminal goes to all terminals of the cluster)
- Telnet
- RDP: live session through sdl-freerdp against an xrdp server; Windows App: generated command checked
- VNC embedded in the tab (gtk-vnc) against an x11vnc server: password authentication, remote screen,
  keyboard and mouse, disconnection

- Keyboard (real key presses): Cmd+C/V, Cmd+T, Cmd+W, Cmd+Option+←/→, unbound Cmd keys ignored,
  Ctrl+C sent to the shell, Option+ò/à/è typing @ # [ on the Italian layout

Not tested yet: Mosh (could not be tested: mosh itself failed against the Docker test server,
outside Ásbrú too), Intel Macs.

## Keyboard shortcuts

On macOS the default shortcuts use **Cmd** instead of Ctrl, and **Ctrl goes to the remote
shell untouched** (Ctrl+C, Ctrl+D, Ctrl+R, Ctrl+W work as in any terminal).

| Action                         | Shortcut              |
|--------------------------------|-----------------------|
| Copy / paste in the terminal   | Cmd+C / Cmd+V         |
| New local shell                | Cmd+T                 |
| Close terminal tab             | Cmd+W                 |
| Previous / next tab            | Cmd+Option+← / →      |
| Find in connection tree        | Cmd+F                 |
| Zoom in / out / reset          | Cmd+= / Cmd+- / Cmd+0 |
| Edit current connection        | Cmd+E                 |
| Quit                           | Cmd+Q                 |

Option is never used alone in the terminal, so characters typed with Option
(for example `@ # [ ] { }` on Italian keyboards) reach the shell.
Unbound Cmd shortcuts are ignored instead of typing their letter.
The application menu works as in other Mac apps: *Settings…* opens the
Preferences, *About* and *Quit* the usual windows.
In text fields (connection editor, Preferences...) Cmd+X, Cmd+C and Cmd+V cut, copy and paste.
Right-click menus close when you switch to another application.
Shortcuts can still be changed in Preferences › Keybindings.
Existing configurations keep the shortcuts they already have.

## RDP and VNC

- **VNC opens inside the tab**, drawn by the gtk-vnc widget (`brew install gtk-vnc`, done by
  `install.sh`). The remote screen is scaled to the tab and keeps its aspect ratio; the saved
  password (Keychain or KeePassXC) is used. "Show messages" switches to the connection log.
  To use an external viewer instead, set `macos vnc embed: 0` in the `defaults` section of
  `asbru.yml` (or uninstall gtk-vnc): RealVNC Viewer or TigerVNC are then used when installed
  (also as app bundles in /Applications), otherwise the built-in **Screen Sharing** app.
- **RDP (xfreerdp)** opens in its own window, because windows of other applications cannot be
  embedded on macOS (GtkSocket/XEmbed is X11-only). It uses, in this order:
  1. the native FreeRDP client `sdl-freerdp` (`brew install freerdp`), with user and password
     filled in and the usual xfreerdp options;
  2. Microsoft **Windows App** (App Store), through a temporary `.rdp` file readable only by you.
     Windows App does not accept passwords from `.rdp` files: it asks once and can remember it.
  The "Embed in TAB" option is ignored on macOS.

With an external application, the tab stays "connected" until that application is closed.

## Passwords in the macOS Keychain

On macOS the secrets are not stored in the configuration files: connection passwords and
passphrases, jump host and proxy passwords, the sudo password and the KeePassXC master password
are kept in a single item of the login Keychain (service "Ásbrú Connection Manager",
account "secrets"). `asbru.yml`, `asbru.nfreeze` and `asbru.dumper` only contain a
`<<KEYCHAIN>>` marker.

- Existing configurations are migrated at the next save.
- **Exports** (Preferences › Export) still contain the passwords (obfuscated as on Linux),
  so that they can be imported on another machine.
- To keep the old behaviour, set `macos keychain: 0` in the `defaults` section of `asbru.yml`.

The temporary files used to start a connection contain the deciphered passwords:
they are now created readable by the owner only (this also applies to Linux).

## Known limitations

- **Tray icon**: there is no AppIndicator on macOS.
- **PCC syntax highlighting** needs GtkSourceView 2, which is not packaged for macOS. Everything else in PCC works.

## Changes made for macOS

- `lib/ex/Wnck.pm`, `lib/ex/Gtk3/Gdk.pm`: skip the X11-only libraries (libwnck, GdkX11) on macOS.
- `lib/ex/OSSP/uuid.pm`: pure-Perl replacement for libossp-uuid (v4 UUIDs).
- `PACUtils.pm`: Net::ARP is optional (falls back to `arp -n`), no X window list, `uname` from `PATH`.
- `PACMain.pm`: GApplication single-instance support needs D-Bus, which macOS does not have.
  On macOS a UNIX socket in the config `tmp/` folder is used instead, so `--start-uuid`,
  `--start-shell`, `--quick-conn`, etc. reach the running instance and a second copy never starts.
- `asbru-cm`: on macOS, set Homebrew paths, `GDK_BACKEND=quartz` and an `xdg-open` → `open` shim.
- Hard-coded `/usr/bin/xdg-open` and `/bin/grep` replaced with `PATH` lookups.
- `lib/PACMacOS.pm`: macOS helpers (RDP/VNC clients, Keychain, single instance socket).
- `PACKeyBindings.pm`: Cmd modifier and macOS default shortcuts; `PACTerminal.pm` swallows unbound Cmd keys.
- `asbru_conn`: deferred GTK initialization on macOS (no Dock icon per connection), external RDP/VNC clients.
- `PACConfig.pm`: "Start at login" creates `~/Library/LaunchAgents/org.asbru-cm.asbru.plist` (opens the app by bundle id).
- `PACTerminal.pm`: embedded VNC viewer with gtk-vnc (`_macVncConnect`); `asbru_conn` keeps the session alive.
- `PACUtils.pm` / `PACConfig.pm`: Keychain storage of secrets (`_cipherCFG($cfg, $local)`), never for exports.
- `PACTerminal.pm`: per-connection temporary config file created with mode 0600.
- `PACMacOS.pm`: Cmd+X/C/V bindings for text fields (GDK reports Command as MOD2, GTK's text bindings only match META);
  popup menus are closed when the application loses focus (GTK leaves them on screen).
- `PACMain.pm`: application actions `app.preferences`, `app.about` and `app.quit`, which GTK puts in the macOS application menu.
  The launchers start Perl through a link named after the app, because macOS names those menu items after the running program file.

### Build note

If a full Xcode is installed but older than the Command Line Tools SDK, XS modules fail to link
with `tapi error: malformed file ... unknown architecture`. `install.sh` builds with
`DEVELOPER_DIR=/Library/Developer/CommandLineTools` to avoid this.
