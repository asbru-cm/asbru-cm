# securecrt2asbru — Import SecureCRT sessions into Ásbrú Connection Manager

A standalone, dependency-light script that converts Van Dyke **SecureCRT** session
files (`.ini`) into a format importable by **Ásbrú Connection Manager 6.4.x**.

It was written as a companion to the discussion in
[issue #1212](https://github.com/asbru-cm/asbru-cm/issues/1212) and produces, by
default, an export file in the same format that Ásbrú's own
*Connections → Import connection(s)* menu consumes — so the script never touches
the live Ásbrú configuration.

## Why two ways to import

| | This script (`utils/securecrt2asbru.py`) | Built-in importer (in-tree) |
|---|---|---|
| Runs | CLI, no GUI, on any machine | From the connections tree context menu |
| Target | Produces an export file; user imports via the standard dialog | Writes directly into the live configuration |
| Safe against mistakes | Live config untouched; `--dry-run` previews everything | Operates on the live config |
| Output language | English | Localized via gettext |
| Dependencies | Python 3.6+; PyYAML only for merge mode (export mode needs none) | Perl modules already required by Ásbrú |
| Unique to it | `--dry-run`, batch use, scripting, CI-friendly | Tree integration: import into a selected group, live `__PAC__` update |

Both implementations share the same parsing core (protocol/port maps, deterministic
UUID seeds), so their conversion results are identical.

## Requirements

- Python 3.6 or newer (standard library only for export mode).
- `PyYAML` — required **only** for `--mode merge`.

## Where SecureCRT sessions live

The script auto-detects the SecureCRT sessions folder by checking, in order:

1. `$SECURECRT_SESSIONS` environment variable, if set;
2. `~/.config/VanDyke/SecureCRT/Config/Sessions`
3. `~/.config/VanDyke/Config/Sessions`
4. `~/.vandyke/SecureCRT/Config/Sessions`
5. `~/.SecureCRT/Config/Sessions`

If none is found, pass the path explicitly as a positional argument:

```
python3 securecrt2asbru.py /path/to/SecureCRT/Config/Sessions
```

## Usage

```
# preview: nothing is written to disk
python3 securecrt2asbru.py --dry-run

# default: write an export file for the standard Import dialog
python3 securecrt2asbru.py

# merge directly into an existing asbru.yml (requires PyYAML; back up first!)
python3 securecrt2asbru.py --mode merge -c ~/.config/asbru/asbru.yml
```

Then in Ásbrú: **Connections → Import connection(s)**, select the export file and
the target group in the tree.

### Options

| Option | Description |
|---|---|
| (positional) | Path to the SecureCRT Sessions folder (overrides auto-detection) |
| `--dry-run` | Full preview report; nothing is written in any mode |
| `--mode export` / `--mode merge` | Export file for the standard import dialog (default) or direct merge into an `asbru.yml` |
| `-o FILE` | Output file name (default: `asbru_securecrt_import.yml`) |
| `-c FILE` | Existing `asbru.yml` used as the node template (export) or merge target (merge mode) |
| `--parent NAME` | (merge only) attach imported tree under an existing group by name |

## What a run looks like

```
$ python3 securecrt2asbru.py --dry-run
Detected Sessions folder: /home/user/.config/VanDyke/Config/Sessions
Using shell template from: /home/user/.config/asbru/asbru.yml

Summary
-------
SecureCRT folders:   7
Sessions found:      130
Skipped:             15
  skip: Default -- no S:"Hostname" (template / Local Shell / Serial) — normal, skipped
  skip: __FolderData__ -- folder metadata (__FolderData__) — normal, skipped
  ...

DRY RUN: nothing was written to disk.
```

### Conventions in the report

- `skip: ... -- normal, skipped` — expected, harmless. `__FolderData__.ini` holds
  folder metadata, `Default*` entries are SecureCRT templates, Local Shell and
  Serial sessions without a hostname have nothing to convert.
- A **real** session listed as «no S:"Hostname"» means the hostname field is empty
  in SecureCRT itself — worth checking there.

## Idempotency

UUIDs are deterministic (SHA-256 over the session's path relative to the Sessions
root, seeded with `asbru-sess:` / `asbru-grp:`). Re-running the script and
re-importing the result updates existing nodes instead of creating duplicates.

## What is converted — and what is not

Converted:

- protocols: SSH / SSH1 / SSH2 → SSH, TELNET (incl. TELNET/SSL) → Telnet,
  SFTP / SCP → SFTP, SERIAL → Serial (remote-tty);
- ports, read from the session's *own* protocol section (`[SSH2] Port`,
  `[Telnet] Port`), hex values decoded;
- folder structure of SecureCRT → Ásbrú connection groups;
- multi-line session descriptions (`Z:"Description"`);
- `user@host` login strings.

Not converted:

- **passwords** — SecureCRT encrypts them with a proprietary scheme; Ásbrú will
  prompt on the first connection to each session;
- passphrases and other credential material, for the same reason.

## Troubleshooting

- **Garbled non-ASCII names** — the script handles UTF-16 (with or without BOM)
  and UTF-8 `.ini` files. If names still look wrong, check the SecureCRT locale
  settings on the source machine.
- **Missing sessions** — run with `--dry-run` and read the skip reasons; anything
  listed as a template or `__FolderData__` is skipped by design.
- **Merge mode and shell settings** — when using `-c`, options inherit from the
  referenced configuration; review the result before overwriting your live
  `asbru.yml`, and always keep a backup:
  `cp ~/.config/asbru/asbru.yml ~/.config/asbru/asbru.yml.bak-$(date +%F)`.

## Note for maintainers

The in-tree importer (`lib/PACSecureCRTImport.pm`, branch `loki` at the time of
writing) and this script intentionally keep their parsing logic in sync: the same
protocol/port mappings and the same deterministic UUID seeds. If you change one,
please mirror the change in the other so that repeated imports from either path
produce the same node identities.

---

Licensed under the GNU General Public License v3.0 (asbru-cm project license).
