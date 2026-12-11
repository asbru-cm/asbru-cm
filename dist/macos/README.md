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

Tested on macOS 27 (Apple Silicon) against OpenSSH servers in Docker:

- Main window, connection tree, native rendering with light theme
- Integrated VTE terminal, local shell
- SSH with saved password (host key prompt and password answered automatically)
- SSH with key authentication
- Jump host (target reachable only through the jump server)
- SFTP
- Expect scripts (command sent after login)
- KeePassXC integration (`<username|entry>` / `<password|entry>` resolved through keepassxc-cli)
- Passwords stored in and read back from the Keychain
- Single instance: `--start-uuid` / `--start-shell` from a second launch go to the running app,
  without starting GTK (no extra Dock icon)
- Connections do not add a "perl" icon to the Dock
- Clusters (typing in one terminal goes to all terminals of the cluster)
- Telnet
- RDP: live session through sdl-freerdp against an xrdp server; VNC and Windows App:
  generated commands checked only

- Keyboard (real key presses): Cmd+C/V, Cmd+T, Cmd+W, Cmd+Option+←/→, unbound Cmd keys ignored,
  Ctrl+C sent to the shell, Option+ò/à/è typing @ # [ on the Italian layout

Not tested yet: Mosh (could not be tested: mosh itself failed against the Docker test server,
outside Ásbrú too), VNC live session, Intel Macs.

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
Shortcuts can still be changed in Preferences › Keybindings.
Existing configurations keep the shortcuts they already have.

## RDP and VNC

Embedding RDP/VNC windows inside Ásbrú (GtkSocket/XEmbed) is X11-only, so on macOS
they open in their own window:

- **RDP (xfreerdp)** uses, in this order:
  1. the native FreeRDP client `sdl-freerdp` (`brew install freerdp`), with user and password
     filled in and the usual xfreerdp options;
  2. Microsoft **Windows App** (App Store), through a temporary `.rdp` file readable only by you.
     Windows App does not accept passwords from `.rdp` files: it asks once and can remember it.
- **VNC** uses RealVNC Viewer or TigerVNC when installed (also as app bundles in /Applications),
  otherwise the built-in **Screen Sharing** app (`vnc://` URL with user and password).

The tab stays "connected" until the external application is closed.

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
- **"Start at login"** writes a Linux `.desktop` file. Use System Settings › General › Login Items instead.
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
- `PACUtils.pm` / `PACConfig.pm`: Keychain storage of secrets (`_cipherCFG($cfg, $local)`), never for exports.
- `PACTerminal.pm`: per-connection temporary config file created with mode 0600.

### Build note

If a full Xcode is installed but older than the Command Line Tools SDK, XS modules fail to link
with `tapi error: malformed file ... unknown architecture`. `install.sh` builds with
`DEVELOPER_DIR=/Library/Developer/CommandLineTools` to avoid this.
