#!/usr/bin/env python3
"""
Filtered reader, renumberer, and archiver for docs/PLAYTHROUGH_BUG_LOG.md.

Examples:
  python tools/bug_log.py stats
  python tools/bug_log.py list --severity BLOCKER
  python tools/bug_log.py list --severity BLOCKER --full
  python tools/bug_log.py list --category Story --search dragon
  python tools/bug_log.py renumber
  python tools/bug_log.py archive --ids 1 --commit 46143d3 --fix "Fixed Bruges ship spawn & Ch1 interactions"
"""

from __future__ import annotations

import argparse
import datetime as dt
import re
import sys
from dataclasses import dataclass
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_LOG = REPO_ROOT / "docs" / "PLAYTHROUGH_BUG_LOG.md"
DEFAULT_ARCHIVE = REPO_ROOT / "docs" / "archive" / "PLAYTHROUGH_BUG_LOG_ARCHIVE.md"
DEFAULT_VISUALS_LOG = REPO_ROOT / "docs" / "PLAYTHROUGH_VISUALS_LOG.md"
DEFAULT_VISUALS_ARCHIVE = REPO_ROOT / "docs" / "archive" / "PLAYTHROUGH_VISUALS_LOG_ARCHIVE.md"

HEADER_RE = re.compile(
    r"^##\s*\[(?P<sev>[^\]]+)\]\s*(?P<kind>Bug|Visual)\s*#(?P<id>\d+)\s*(?:—|--|-)\s*(?P<cat>.+?)\s*\(`(?P<ts>[^`]+)`\)\s*$"
)
NOTE_RE = re.compile(r"^-\s*\*\*Note:\*\*\s*(.*)$")


@dataclass
class BugEntry:
    severity: str
    bug_id: int
    category: str
    timestamp: str
    note: str
    body_lines: list[str]
    kind: str = "Bug"

    def render(self) -> str:
        hdr = f"## [{self.severity}] {self.kind} #{self.bug_id} — {self.category} (`{self.timestamp}`)"
        body = "\n".join(self.body_lines).rstrip()
        return f"---\n{hdr}\n{body}\n"


def parse_log(path: Path) -> tuple[str, list[BugEntry]]:
    if not path.exists():
        return "", []
    text = path.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()

    preamble_lines: list[str] = []
    entries: list[BugEntry] = []
    cur_header: re.Match[str] | None = None
    cur_body: list[str] = []

    def flush() -> None:
        nonlocal cur_header, cur_body
        if cur_header is None:
            return
        # Trim trailing separator '---' belonging to next block
        while cur_body and cur_body[-1].strip() in ("", "---"):
            cur_body.pop()
        note = ""
        for ln in cur_body:
            m = NOTE_RE.match(ln.strip())
            if m:
                note = m.group(1).strip()
                break
        entries.append(
            BugEntry(
                severity=cur_header.group("sev").strip().upper(),
                bug_id=int(cur_header.group("id")),
                category=cur_header.group("cat").strip(),
                timestamp=cur_header.group("ts").strip(),
                note=note,
                body_lines=cur_body,
                kind=cur_header.group("kind").strip(),
            )
        )
        cur_header = None
        cur_body = []

    for ln in lines:
        m = HEADER_RE.match(ln.strip())
        if m:
            if cur_header is None:
                while preamble_lines and preamble_lines[-1].strip() in ("", "---"):
                    preamble_lines.pop()
            else:
                flush()
            cur_header = m
            cur_body = []
        else:
            if cur_header is None:
                preamble_lines.append(ln)
            else:
                cur_body.append(ln)
    flush()

    preamble = "\n".join(preamble_lines).rstrip()
    return preamble, entries


def write_log(path: Path, preamble: str, entries: list[BugEntry]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if not preamble:
        preamble = (
            "# Playthrough Bug & Frametime Log\n\n"
            "Generated automatically by **Debug Playthrough Mode** (`[F10]` Report Bug / `[F2]` Quick Pin)."
        )
    parts = [preamble, ""]
    for e in entries:
        parts.append(e.render())
    path.write_text("\n".join(parts).rstrip() + "\n", encoding="utf-8")


def max_bug_id(path: Path) -> int:
    _, entries = parse_log(path)
    return max((e.bug_id for e in entries), default=0)


def filter_entries(
    entries: list[BugEntry],
    severities: list[str] | None = None,
    categories: list[str] | None = None,
    ids: list[int] | None = None,
    search: str | None = None,
) -> list[BugEntry]:
    out = entries
    if severities:
        sev_set = {s.strip().upper() for s in severities if s.strip()}
        out = [e for e in out if e.severity.upper() in sev_set]
    if categories:
        cat_terms = [c.strip().lower() for c in categories if c.strip()]
        out = [e for e in out if any(t in e.category.lower() for t in cat_terms)]
    if ids:
        id_set = set(ids)
        out = [e for e in out if e.bug_id in id_set]
    if search:
        needle = search.lower()
        out = [
            e
            for e in out
            if needle in e.note.lower()
            or needle in e.category.lower()
            or any(needle in ln.lower() for ln in e.body_lines)
        ]
    return out


def cmd_stats(args: argparse.Namespace) -> int:
    _, open_entries = parse_log(Path(args.log))
    _, arch_entries = parse_log(Path(args.archive))
    sev_counts: dict[str, int] = {}
    cat_counts: dict[str, int] = {}
    for e in open_entries:
        sev_counts[e.severity] = sev_counts.get(e.severity, 0) + 1
        cat_counts[e.category] = cat_counts.get(e.category, 0) + 1
    print(f"Open bugs: {len(open_entries)} | Archived bugs: {len(arch_entries)}")
    if sev_counts:
        sev_str = ", ".join(f"{k}={sev_counts[k]}" for k in ("BLOCKER", "MAJOR", "MINOR", "POLISH") if k in sev_counts)
        extra = ", ".join(f"{k}={v}" for k, v in sorted(sev_counts.items()) if k not in ("BLOCKER", "MAJOR", "MINOR", "POLISH"))
        print("By severity:", ", ".join(x for x in (sev_str, extra) if x))
    if cat_counts:
        print("By category:", ", ".join(f"{k}={v}" for k, v in sorted(cat_counts.items())))
    ids = [e.bug_id for e in open_entries]
    if len(ids) != len(set(ids)):
        print("WARNING: Duplicate bug IDs detected! Run `python tools/bug_log.py renumber`.")
    return 0


def cmd_list(args: argparse.Namespace) -> int:
    src = Path(args.archive if args.archived else args.log)
    _, entries = parse_log(src)
    sevs = args.severity.split(",") if args.severity else None
    cats = args.category.split(",") if args.category else None
    ids = [int(x.strip()) for x in args.ids.split(",") if x.strip()] if args.ids else None
    matched = filter_entries(entries, sevs, cats, ids, args.search)

    if not matched:
        print("No matching bugs found.")
        return 0

    if args.full:
        for e in matched:
            print(e.render())
    else:
        for e in matched:
            snippet = e.note if len(e.note) <= 110 else e.note[:107] + "..."
            print(f"#{e.bug_id:<3} | {e.severity:<7} | {e.category:<16} | {e.timestamp} | {snippet}")
    print(f"\nMatched {len(matched)} / {len(entries)} bugs.")
    return 0


def cmd_renumber(args: argparse.Namespace) -> int:
    log_path = Path(args.log)
    arch_path = Path(args.archive)
    preamble, entries = parse_log(log_path)
    if not entries:
        print("No open bugs to renumber.")
        return 0

    start_id = args.start if args.start is not None else (max_bug_id(arch_path) + 1)
    changes: list[str] = []
    next_id = start_id
    for e in entries:
        old_id = e.bug_id
        if old_id != next_id:
            changes.append(f"#{old_id} -> #{next_id} ({e.severity} {e.category}: {e.note[:48]})")
            e.bug_id = next_id
        next_id += 1

    if not changes:
        print(f"All {len(entries)} open bugs are already cleanly numbered starting at #{start_id}.")
        return 0

    for c in changes:
        print(" ", c)
    if args.dry_run:
        print(f"[dry-run] Would renumber {len(changes)} entries.")
        return 0

    write_log(log_path, preamble, entries)
    print(f"Renumbered {len(entries)} open bugs cleanly (#{start_id}..#{next_id - 1}) in {log_path}.")
    return 0


def cmd_archive(args: argparse.Namespace) -> int:
    log_path = Path(args.log)
    arch_path = Path(args.archive)
    preamble, open_entries = parse_log(log_path)
    arch_preamble, arch_entries = parse_log(arch_path)
    if not arch_preamble:
        arch_preamble = (
            "# Playthrough Bug Log — Fixed Archive\n\n"
            "Resolved playtest bugs moved out of `docs/PLAYTHROUGH_BUG_LOG.md` via `tools/bug_log.py archive`."
        )

    fix_map: dict[int, str] = {}
    if args.ids:
        for raw in args.ids.split(","):
            raw = raw.strip()
            if raw:
                fix_map[int(raw)] = args.fix or "Fixed"
    if args.entry:
        for item in args.entry:
            if "=" not in item:
                print(f"ERROR: --entry must be 'ID=short fix summary', got: {item}", file=sys.stderr)
                return 2
            k, v = item.split("=", 1)
            fix_map[int(k.strip())] = v.strip()

    if not fix_map:
        print("ERROR: Specify --ids or --entry to archive.", file=sys.stderr)
        return 2

    today = dt.datetime.now().strftime("%Y-%m-%d %H:%M")
    commit_str = f" | **Commit:** `{args.commit}`" if args.commit else ""

    remaining: list[BugEntry] = []
    archived_now: list[BugEntry] = []
    found_ids: set[int] = set()

    for e in open_entries:
        if e.bug_id in fix_map and e.bug_id not in found_ids:
            found_ids.add(e.bug_id)
            fix_line = f"- **Fixed ({today}):** {fix_map[e.bug_id]}{commit_str}"
            # Insert right after Note line (or at top of body) for fast scanning
            inserted = False
            new_body: list[str] = []
            for ln in e.body_lines:
                new_body.append(ln)
                if not inserted and NOTE_RE.match(ln.strip()):
                    new_body.append(fix_line)
                    inserted = True
            if not inserted:
                new_body.insert(0, fix_line)
            e.body_lines = new_body
            archived_now.append(e)
        else:
            remaining.append(e)

    missing = sorted(set(fix_map.keys()) - found_ids)
    if missing:
        print(f"WARNING: Bug IDs not found in open log: {missing}", file=sys.stderr)

    if not archived_now:
        print("Nothing archived.")
        return 1

    arch_entries.extend(archived_now)
    write_log(arch_path, arch_preamble, arch_entries)
    write_log(log_path, preamble, remaining)
    print(f"Archived {len(archived_now)} bug(s) -> {arch_path} ({len(remaining)} open remaining).")
    for e in archived_now:
        print(f"  Archived Bug #{e.bug_id} [{e.severity}] {e.category}")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Filter, renumber, and archive PLAYTHROUGH_BUG_LOG.md / PLAYTHROUGH_VISUALS_LOG.md")
    ap.add_argument("--visuals", action="store_true", help="Operate on docs/PLAYTHROUGH_VISUALS_LOG.md and its archive")
    ap.add_argument("--log", default=None, help="Path to open log")
    ap.add_argument("--archive", default=None, help="Path to archived log")
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_stats = sub.add_parser("stats", help="Show bug counts and duplicate ID warnings")
    p_stats.set_defaults(func=cmd_stats)

    p_list = sub.add_parser("list", help="List or inspect bugs with filters")
    p_list.add_argument("--severity", help="Comma-separated severities (e.g. BLOCKER,MAJOR)")
    p_list.add_argument("--category", help="Comma-separated category substrings (e.g. Story,Visual)")
    p_list.add_argument("--ids", help="Comma-separated bug IDs (e.g. 10,13,15)")
    p_list.add_argument("--search", help="Case-insensitive text search across note & body")
    p_list.add_argument("--full", action="store_true", help="Print full Markdown entries for matched bugs")
    p_list.add_argument("--archived", action="store_true", help="Query archived bugs instead of open log")
    p_list.set_defaults(func=cmd_list)

    p_ren = sub.add_parser("renumber", help="Fix duplicate/out-of-order bug IDs cleanly")
    p_ren.add_argument("--start", type=int, default=None, help="Starting ID (default: max archived ID + 1)")
    p_ren.add_argument("--dry-run", action="store_true", help="Preview changes without writing")
    p_ren.set_defaults(func=cmd_renumber)

    p_arch = sub.add_parser("archive", help="Move fixed bugs to archive with short fix summary")
    p_arch.add_argument("--ids", help="Comma-separated bug IDs to archive with --fix")
    p_arch.add_argument("--fix", help="Short fix summary applied to --ids")
    p_arch.add_argument("--entry", action="append", help="Per-bug fix in 'ID=short fix summary' format (repeatable)")
    p_arch.add_argument("--commit", default="", help="Git commit hash for the fix")
    p_arch.set_defaults(func=cmd_archive)

    args = ap.parse_args()
    if args.log is None:
        args.log = str(DEFAULT_VISUALS_LOG if args.visuals else DEFAULT_LOG)
    if args.archive is None:
        args.archive = str(DEFAULT_VISUALS_ARCHIVE if args.visuals else DEFAULT_ARCHIVE)
    return int(args.func(args))


if __name__ == "__main__":
    raise SystemExit(main())
