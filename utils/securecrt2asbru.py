#!/usr/bin/env python3
# -*- coding: utf-8 -*-
#  securecrt2asbru — Convert SecureCRT sessions (.ini) into Ásbrú
#  Connection Manager 6.4.x import format.
#
#  This program is free software: you can redistribute it and/or modify
#  it under the terms of the GNU General Public License as published by
#  the Free Software Foundation, either version 3 of the License, or
#  (at your option) any later version.
#
#  This program is distributed in the hope that it will be useful,
#  but WITHOUT ANY WARRANTY; without even the implied warranty of
#  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
#  GNU General Public License for more details.
#
#  You should have received a copy of the GNU General Public License
#  along with this program.  If not, see <https://www.gnu.org/licenses/>.

"""
securecrt2asbru.py — convert SecureCRT sessions (.ini) into
Asbru Connection Manager 6.4.x.

Design decisions (validated on real configurations):

  1. Passwords are NEVER migrated: VanDyke encrypts them its own way.
     Asbru will ask for each password on the first connection.
  2. Deterministic UUIDs (SHA-256 of the relative session path), so
     re-running the converter UPDATES existing nodes instead of
     duplicating them.
  3. The port is taken from the session's OWN protocol section
     ([SSH2] Port, [Telnet] Port, ...), not from the "inherited"
     D:"Port" that SecureCRT may not sync when copying a session.
  4. .ini files are read tolerantly: UTF-16 (with or without BOM),
     UTF-8 BOM, hex-encoded ports.
  5. method is written capitalized: SSH, Telnet, SFTP (as in native
     Asbru configs).

Modes:
  export (default) — write a partial-export YAML that Asbru imports
      natively via Connections -> Import connection(s). Your live
      config is never touched. No third-party dependencies.
  merge — text-insert groups/connections into a COPY of your live
      asbru.yml (requires pyyaml; point -c/--config at the file).

The Sessions folder is auto-detected; override it with an explicit
path argument (or the SECURECRT_SESSIONS environment variable).

Usage examples:
  securecrt2asbru.py                          # auto-detect, export mode
  securecrt2asbru.py --dry-run                # preview, writes nothing
  securecrt2asbru.py /path/to/Sessions -o out.yml
  securecrt2asbru.py --mode merge -c ~/.config/asbru/asbru.yml --parent Work
"""

import argparse
import configparser
import copy
import hashlib
import os
import re
import sys
import uuid

ROOT = "__PAC__ROOT__"
EXPORT_KEY = "__PAC__EXPORTED__"
DEFAULT_CFG = os.path.expanduser("~/.config/asbru/asbru.yml")
DEFAULT_OUTPUT = os.path.join(os.getcwd(), "asbru_securecrt_import.yml")

METHOD_MAP = {
    "SSH2": "SSH", "SSH1": "SSH", "SSH": "SSH",
    "TELNET": "Telnet",
    "TELNET/SSL": "Telnet",   # Asbru has no separate Telnet/SSL method
    "SFTP": "SFTP", "SCP": "SFTP",
    "SERIAL": "Serial (remote-tty)",
}
DEFAULT_PORTS = {"SSH": 22, "Telnet": 23, "SFTP": 22, "Serial (remote-tty)": ""}
METHOD_OPTIONS = {"SSH": " -x", "Telnet": ' -e "^]"', "SFTP": "", "Serial (remote-tty)": ""}
PROTO_PORT_KEY = {
    "SSH1": "[SSH1] Port", "SSH2": "[SSH2] Port", "SSH": "[SSH2] Port",
    "Telnet": "[Telnet] Port", "Telnet/SSL": "[Telnet] Port",
    "Serial": "[Serial] Port", "SFTP": "[SSH2] Port",
}
LOG_PATTERN = "<UUID>_<NAME>_<DATE_Y><DATE_M><DATE_D>_<TIME_H><TIME_M><TIME_S>.txt"

SESSIONS_CANDIDATES = [
    "~/.config/VanDyke/Config/Sessions",
    "~/.vandyke/Config/Sessions",
    "~/VanDyke/SecureCRT/Config/Sessions",
    "~/Documents/SecureCRT/Config/Sessions",
]


def die(msg):
    print("ERROR: " + msg)
    sys.exit(1)


def auto_detect_sessions():
    env = os.environ.get("SECURECRT_SESSIONS", "").strip()
    if env and os.path.exists(env):
        return env
    for cand in SESSIONS_CANDIDATES:
        path = os.path.expanduser(cand)
        if os.path.exists(path):
            return path
    return None


# ----------------------------- reading .ini -----------------------------------

def det_uuid(seed):
    return str(uuid.UUID(bytes=hashlib.sha256(seed.encode("utf-8")).digest()[:16]))


def read_text(path):
    with open(path, "rb") as f:
        raw = f.read()
    if raw.startswith(b"\xff\xfe") or raw.startswith(b"\xfe\xff"):
        return raw.decode("utf-16")
    if raw.startswith(b"\xef\xbb\xbf"):
        return raw.decode("utf-8-sig")
    if raw and raw.count(b"\x00") > len(raw) // 4:
        best, best_score = None, -1
        for enc in ("utf-16-le", "utf-16-be"):
            try:
                t = raw.decode(enc)
            except UnicodeDecodeError:
                continue
            score = sum(1 for ch in t if 32 <= ord(ch) < 127)
            if score > best_score:
                best, best_score = t, score
        return best if best is not None else raw.decode("utf-8", errors="replace")
    return raw.decode("utf-8", errors="replace").replace("\ufeff", "")


def read_ini(path):
    text = read_text(path)
    cp = configparser.ConfigParser(strict=False, interpolation=None, delimiters=("=",))
    out, seen_section = [], False
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("["):
            seen_section = True
            out.append(line)
        elif s and "=" in s and not seen_section:
            out.append("[__GLOBAL__]")
            out.append(line)
            seen_section = True
        else:
            out.append(line)
    cp.read_string("\n".join(out))
    return cp


def ini_get(cp, key):
    variants = [key, 'S:"%s"' % key, 'D:"%s"' % key]
    for sec in cp.sections():
        for v in variants:
            if v in cp[sec]:
                val = cp[sec][v].strip()
                if val:
                    return val
    return ""


def ini_description(text):
    m = re.search(r'Z:"Description"=\w+\s*\n((?:[ \t].*\n?)+)', text)
    if not m:
        return ""
    return " ".join(ln.strip() for ln in m.group(1).splitlines() if ln.strip())


def parse_session(path, rel):
    cp = read_ini(path)
    text = read_text(path)
    hostname = ini_get(cp, "Hostname")
    if not hostname:
        base = os.path.basename(path)
        if base == "__FolderData__.ini":
            return None, "folder metadata (__FolderData__) — normal, skipped"
        return None, 'no S:"Hostname" (template / Local Shell / Serial) — normal, skipped'
    proto = ini_get(cp, "Protocol Name").strip()
    method = METHOD_MAP.get(proto.upper())
    if method is None:
        return None, 'unknown protocol "%s" — please report to the maintainers' % proto
    port = ""
    for k in (PROTO_PORT_KEY.get(proto), "Port"):
        v = ini_get(cp, k) if k else ""
        if v:
            try:
                port = int(v, 16)
                break
            except ValueError:
                try:
                    port = int(v)
                    break
                except ValueError:
                    pass
    if port == "" or port is None:
        port = DEFAULT_PORTS.get(method, "")
    return ({
        "uuid": det_uuid("asbru-sess:" + rel),
        "name": os.path.splitext(os.path.basename(path))[0],
        "ip": hostname, "port": port, "user": ini_get(cp, "Username"),
        "method": method, "proto": proto, "description": ini_description(text),
        "rel": rel,
    }), None


def find_sessions(base):
    sessions, dirs, skips = [], [], []
    if os.path.isfile(base):
        s, warn = parse_session(base, os.path.splitext(os.path.basename(base))[0])
        if s:
            sessions.append((s["name"], s, None))
        elif warn:
            skips.append((os.path.basename(base), warn))
        return sessions, dirs, skips
    for root, dnames, fnames in os.walk(base):
        dnames.sort()
        fnames.sort()
        rel_root = os.path.relpath(root, base)
        if rel_root != ".":
            dirs.append(rel_root.replace(os.sep, "/"))
        for fn in fnames:
            if fn.lower().endswith(".ini"):
                full = os.path.join(root, fn)
                rel = os.path.relpath(full, base).replace(os.sep, "/")[:-4]
                s, warn = parse_session(full, rel)
                if s:
                    sessions.append((rel, s, None))
                else:
                    skips.append((rel, warn))
    dirs.sort()
    return sessions, dirs, skips


# ------------------------- Perl-compatible emitter -----------------------------

PLAIN_KEY_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_ .\-]*$")


def q(s):
    return "'" + str(s).replace("'", "''") + "'"


def key_repr(k):
    k = str(k)
    return k if PLAIN_KEY_RE.match(k) and not k.endswith(" ") else q(k)


def scalar_repr(v):
    if v is None:
        return "''"
    if isinstance(v, bool):
        return "1" if v else "0"
    if isinstance(v, (int, float)):
        return str(v)
    return q(str(v))


def emit_map(d, indent):
    lines = []
    for k in sorted(d, key=lambda s: str(s)):
        kr = key_repr(k)
        v = d[k]
        if isinstance(v, dict):
            if not v:
                lines.append(" " * indent + kr + ": {}")
            else:
                lines.append(" " * indent + kr + ":")
                lines += emit_map(v, indent + 2)
        elif isinstance(v, list):
            if not v:
                lines.append(" " * indent + kr + ": []")
            else:
                lines.append(" " * indent + kr + ":")
                for item in v:
                    if isinstance(item, (dict, list)):
                        die("nested structures inside lists are not supported — please report")
                    lines.append(" " * (indent + 2) + "- " + scalar_repr(item))
        else:
            lines.append(" " * indent + kr + ": " + scalar_repr(v))
    return lines


def node_text(uuid_key, node):
    return ["  " + key_repr(uuid_key) + ":"] + emit_map(node, 4)


# --------------------------- text operations (merge mode) ----------------------

def find_block(lines, uuid_key):
    header = "  " + uuid_key + ":"
    start = None
    for i, ln in enumerate(lines):
        if ln.rstrip() == header:
            start = i
            break
    if start is None:
        return None
    end = len(lines)
    for j in range(start + 1, len(lines)):
        ln = lines[j]
        if re.match(r"^\S", ln) or re.match(r"^  \S", ln):
            end = j
            break
    return start, end


def replace_block(lines, uuid_key, new_text):
    span = find_block(lines, uuid_key)
    if span is None:
        return False
    start, end = span
    lines[start:end] = new_text
    return True


def insert_block(lines, new_text):
    for i, ln in enumerate(lines):
        if re.match(r"^tmp:", ln):
            lines[i:i] = new_text
            return True
    lines.extend(new_text)
    return True


def add_children(lines, uuid_key, new_uuids):
    """Adds '      uuid: 1' lines to the children map of node uuid_key."""
    span = find_block(lines, uuid_key)
    if span is None or not new_uuids:
        return 0
    start, end = span
    for i in range(start, end):
        if lines[i].strip() == "children:":
            j = i + 1
            while j < end and re.match(r"^      \S", lines[j]):
                j += 1
            added = 0
            for u in new_uuids:
                if not any(l.strip() == u + ": 1" for l in lines[i + 1:j]):
                    lines.insert(j, "      " + u + ": 1")
                    j += 1
                    added += 1
            return added
        if lines[i].strip().startswith("children: {"):
            lines[i:i + 1] = ["    children:"] + ["      " + u + ": 1" for u in new_uuids]
            return len(new_uuids)
    return 0


# ------------------------------ node building ----------------------------------

def build_group(name, parent, children):
    return {
        "_is_group": 1, "_protected": 0,
        "children": {u: 1 for u in children},
        "description": "Connection group '%s'" % name,
        "name": name, "parent": parent, "screenshots": [],
    }


def build_conn(shell, s, parent_uuid, parent_name):
    node = copy.deepcopy(shell)
    node["_is_group"] = 0
    node["_protected"] = 0
    node["auth type"] = "userpass"
    node["name"] = s["name"]
    node["ip"] = s["ip"]
    node["port"] = s["port"]
    node["user"] = s["user"]
    node["method"] = s["method"]
    node["parent"] = parent_uuid
    title = ("%s - %s" % (s["name"], parent_name)) if parent_name else s["name"]
    node["title"] = title
    node["KPX title regexp"] = ".*%s.*" % title
    desc = "Connection with '%s'" % s["name"]
    if s["description"]:
        desc += " - %s" % s["description"]   # single line, no wrapping!
    node["description"] = desc
    node["options"] = METHOD_OPTIONS.get(s["method"], "")
    node["connection options"] = {"randomSocksTunnel": ""} if s["method"] == "SSH" else {}
    node["autoreconnect"] = ""
    node["autossh"] = ""
    node["save session logs"] = ""
    node["startup launch"] = ""
    node["startup script"] = ""
    node["remove control chars"] = ""
    node["quote command"] = ""
    node["quotepost command"] = ""
    node["send string active"] = ""
    node["send string only when idle"] = ""
    node["use personal settings"] = ""
    node["use tab back color"] = ""
    node["use sudo"] = ""
    node["use postpend command"] = ""
    node["use prepend command"] = ""
    for k, dflt in (("jump ip", ""), ("jump key", ""), ("jump pass", ""),
                    ("jump port", 22), ("jump user", ""),
                    ("pseudo jump", ""), ("log timestamp", "")):
        node.setdefault(k, dflt)
    node["pass"] = ""        # passwords are not migrated: Asbru asks on first connect
    node["passphrase"] = ""
    if str(node.get("session log pattern", "")).startswith("PACShell_"):
        node["session log pattern"] = LOG_PATTERN
    return node


# --------------------------- convert: shared core ------------------------------

def collect_tree(source):
    """Walks the Sessions tree, returns (sessions, dirs, skips, group_uuid)."""
    if not os.path.exists(source):
        die("source not found: %s" % source)
    sessions, dirs, skips = find_sessions(source)
    group_uuid = {d: det_uuid("asbru-grp:" + d) for d in dirs}
    return sessions, dirs, skips, group_uuid


def print_report(dirs, sessions, skips, added, updated, mode, output, dry_run, config_path=None):
    print()
    print("Summary")
    print("-------")
    print("SecureCRT folders:   %d" % len(dirs))
    print("Sessions found:      %d" % len(sessions))
    print("Skipped:             %d" % len(skips))
    if mode == "merge":
        print("Added:               %d" % added)
        print("Rebuilt (updated):   %d" % len(updated))
    for rel, warn in skips:
        print("  skip: %s -- %s" % (rel, warn))
    for rel, s, _w in sessions:
        prefix = s["user"] + "@" if s["user"] else ""
        note = " [%s]" % s["proto"] if s["proto"] not in ("SSH1", "SSH2", "Telnet") else ""
        mark = "(update)" if updated and s["uuid"] in updated else "        "
        print("  %s %s -> %s %s%s %s" % (mark, rel, s["method"], prefix, s["ip"], s["port"]))
    if dry_run:
        print()
        print("DRY RUN: nothing was written to disk.")
        return
    if mode == "export":
        print()
        print("Export file written: %s" % output)
        print()
        print("Next steps:")
        print("  1. Open Asbru Connection Manager.")
        print("  2. Connections menu -> Import connection(s)... and choose the file above.")
        print("     (select a target group in the tree first, or import to the root)")
        print("  3. Enter passwords on first connection of each session.")
    else:
        print()
        print("Result saved to: %s" % output)
        print()
        print("Validate the file with the same parser Asbru uses:")
        print('  perl -MYAML -e \'YAML::LoadFile("%s"); print "OK\\n"\'' % output)
        print()
        print("If OK, then:")
        print("  cp %s %s" % (output, config_path))
        print("  rm -f ~/.config/asbru/asbru.nfreeze")
        print("  asbru-cm   # run from a terminal to see any errors")


# ---------------------------------- main ---------------------------------------

def main():
    ap = argparse.ArgumentParser(
        description="SecureCRT -> Asbru Connection Manager 6.4.x converter")
    ap.add_argument("source", nargs="?", default=None,
                    help="SecureCRT 'Sessions' folder (or a single .ini). "
                         "If omitted, auto-detected (~/.config/VanDyke/Config/Sessions "
                         "and common variants, or $SECURECRT_SESSIONS)")
    ap.add_argument("-o", "--output", default=DEFAULT_OUTPUT,
                    help="output YAML (default: %s)" % DEFAULT_OUTPUT)
    ap.add_argument("-c", "--config", default=DEFAULT_CFG,
                    help="your current asbru.yml — REQUIRED for --mode merge, "
                         "optional shell template for export mode")
    ap.add_argument("--mode", choices=("export", "merge"), default="export",
                    help="export: write a partial-export YAML for Asbru's built-in "
                         "'Import connection(s)' (default, safest). "
                         "merge: text-insert into a copy of your live asbru.yml "
                         "(requires pyyaml)")
    ap.add_argument("--dry-run", action="store_true",
                    help="show what would be imported, write nothing")
    ap.add_argument("--parent", default=None,
                    help="merge mode only: name of an existing group to place "
                         "the imported tree under (default: root)")
    args = ap.parse_args()

    if args.parent and args.mode != "merge":
        die("--parent applies to --mode merge only")

    # -- resolve source ---------------------------------------------------------
    source = args.source
    if source is None:
        source = auto_detect_sessions()
        if source is None:
            die("could not auto-detect the SecureCRT Sessions folder.\n"
                "Tried:\n  " + "\n  ".join([os.environ.get("SECURECRT_SESSIONS", "$SECURECRT_SESSIONS")]
                                           + [os.path.expanduser(c) for c in SESSIONS_CANDIDATES]) +
                "\nPass the path explicitly, e.g.:  securecrt2asbru.py /path/to/Sessions")
        print("Detected Sessions folder: %s" % source)

    sessions, dirs, skips, group_uuid = collect_tree(source)
    if not sessions and not dirs:
        die("no sessions and no folders found in: %s" % source)

    # build parent/children topology
    children_of = {d: set() for d in dirs}
    root_children = set()
    for rel, s, _w in sessions:
        p = os.path.dirname(rel)
        if p:
            children_of[p].add(s["uuid"])
        else:
            root_children.add(s["uuid"])
    for d in dirs:
        if "/" in d:
            children_of[d.rsplit("/", 1)[0]].add(group_uuid[d])
        else:
            root_children.add(group_uuid[d])

    # -- export mode -------------------------------------------------------------
    if args.mode == "export":
        # prefer a real shell template from the user's config, if available
        shell = {}
        if os.path.exists(args.config):
            try:
                import yaml  # only needed when a config exists
                with open(args.config, encoding="utf-8") as f:
                    cfg = yaml.safe_load(f) or {}
                shell = (cfg.get("environments") or {}).get("__PAC_SHELL__") or {}
                if shell:
                    print("Using shell template from: %s" % args.config)
            except Exception as e:
                print("WARNING: could not read %s (%s); using built-in minimal template" % (args.config, e))
                shell = {}
        else:
            print("NOTE: no Asbru config found at %s — using a built-in minimal "
                  "node template. For richer per-node defaults run Asbru once "
                  "(so it creates asbru.yml) or pass -c explicitly." % args.config)

        data = {EXPORT_KEY: {"children": {}}}
        for d in dirs:
            guid = group_uuid[d]
            real_parent = ROOT if "/" not in d else group_uuid[d.rsplit("/", 1)[0]]
            node = build_group(d.rsplit("/", 1)[-1], real_parent, sorted(children_of[d]))
            node["cluster"] = []
            node["parent"] = EXPORT_KEY          # overwritten on paste; original_parent rules
            node["original_parent"] = real_parent
            data[guid] = node
        for rel, s, _w in sessions:
            p = os.path.dirname(rel)
            real_parent = group_uuid[p] if p else ROOT
            parent_name = p.rsplit("/", 1)[-1] if p else ""
            node = build_conn(shell, s, real_parent, parent_name)
            node["cluster"] = []
            node["parent"] = EXPORT_KEY
            node["original_parent"] = real_parent
            data[s["uuid"]] = node
        for u in sorted(root_children):
            data[EXPORT_KEY]["children"][u] = 1

        out = "\n".join(emit_map(data, 0)) + "\n"

        print_report(dirs, sessions, skips, added=len(dirs) + len(sessions),
                     updated=set(), mode="export", output=args.output, dry_run=args.dry_run)
        if not args.dry_run:
            with open(args.output, "w", encoding="utf-8") as f:
                f.write(out)
        return

    # -- merge mode ---------------------------------------------------------------
    try:
        import yaml
    except ImportError:
        die("pyyaml is required for --mode merge. On Ubuntu/Debian: sudo apt install python3-yaml\n"
            "(or use --mode export, which needs no third-party packages)")

    if not os.path.exists(args.config):
        die("Asbru config not found: %s\nRun Asbru once so it creates asbru.yml, "
            "or point -c/--config at the file." % args.config)

    with open(args.config, encoding="utf-8") as f:
        text = f.read()
    cfg = yaml.safe_load(text)
    env = cfg.get("environments", {})
    shell = env.get("__PAC_SHELL__")
    if shell is None:
        die("no __PAC_SHELL__ node in the config — nothing to use as a field template.")

    # resolve target parent for merge mode
    merge_parent = ROOT
    if args.parent:
        matches = [(u, n) for u, n in env.items()
                   if isinstance(n, dict) and n.get("_is_group") == 1
                   and str(n.get("name", "")) == args.parent]
        if not matches:
            print('WARNING: group "%s" not found — importing to the root' % args.parent)
        else:
            merge_parent = matches[0][0]
            if len(matches) > 1:
                print('NOTE: several groups named "%s" — using the first one (%s)'
                      % (args.parent, merge_parent))

    lines = text.splitlines()
    added, updated = 0, set()

    # --- groups ---
    for d in sorted(dirs):
        guid = group_uuid[d]
        parent = merge_parent if "/" not in d else group_uuid[d.rsplit("/", 1)[0]]
        name = d.rsplit("/", 1)[-1]
        node = build_group(name, parent, sorted(children_of[d]))
        if guid in env:
            old = env[guid]
            if isinstance(old, dict) and old.get("_is_group") == 1:
                for u in (old.get("children") or {}):
                    node["children"][u] = 1
                if replace_block(lines, guid, node_text(guid, node)):
                    updated.add(guid)
                    env[guid] = node
                    continue
        if insert_block(lines, node_text(guid, node)):
            added += 1
            env[guid] = node

    # --- top-level children (only added, never rewritten) ---
    if add_children(lines, merge_parent, sorted(root_children)):
        env.setdefault(merge_parent, {}).setdefault("children", {})
        for u in root_children:
            env[merge_parent]["children"][u] = 1

    # --- connections ---
    for rel, s, _w in sessions:
        p = os.path.dirname(rel)
        parent_uuid = group_uuid[p] if p else merge_parent
        parent_name = p.rsplit("/", 1)[-1] if p else ""
        node = build_conn(shell, s, parent_uuid, parent_name)
        if s["uuid"] in env:
            if replace_block(lines, s["uuid"], node_text(s["uuid"], node)):
                updated.add(s["uuid"])
                env[s["uuid"]] = node
                continue
        if insert_block(lines, node_text(s["uuid"], node)):
            added += 1
            env[s["uuid"]] = node

    out = "\n".join(lines) + "\n"
    yaml.safe_load(out)  # sanity check: result must remain valid YAML

    print_report(dirs, sessions, skips, added=added, updated=updated,
                 mode="merge", output=args.output, dry_run=args.dry_run, config_path=args.config)
    if not args.dry_run:
        with open(args.output, "w", encoding="utf-8") as f:
            f.write(out)


if __name__ == "__main__":
    main()
