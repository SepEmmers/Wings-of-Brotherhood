"""Generate a compact docs/CODE_MAP.md index of all GDScript files.

Run from repo root:
    python tools/gen_code_map.py
"""
import os
import re
from collections import defaultdict

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SCRIPTS_DIR = os.path.join(ROOT, "scripts")
OUT_PATH = os.path.join(ROOT, "docs", "CODE_MAP.md")

FUNC_RE = re.compile(r"^(?:static\s+)?func\s+([A-Za-z][A-Za-z0-9_]*)\s*\(")
CLASS_RE = re.compile(r"^class_name\s+([A-Za-z0-9_]+)")


def summarize_gd(path: str):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        lines = fh.read().splitlines()
    n_lines = len(lines)
    doc = ""
    cname = ""
    funcs = []
    for i, raw in enumerate(lines):
        s = raw.strip()
        if i < 12 and not doc and (s.startswith("##") or s.startswith("# ")):
            candidate = s.lstrip("#").strip()
            if len(candidate) >= 8 and not candidate.startswith("==="):
                doc = candidate[:72].rstrip(" .,;:")
        m_cls = CLASS_RE.match(s)
        if m_cls and not cname:
            cname = m_cls.group(1)
        m_fn = FUNC_RE.match(raw)
        if m_fn:
            fn = m_fn.group(1)
            if not fn.startswith("_") and fn not in funcs:
                funcs.append(fn)
    if doc:
        desc = f"`{cname}` — {doc}" if cname else doc
    elif funcs:
        top_fns = ", ".join(funcs[:3])
        desc = f"`{cname}` ({top_fns})" if cname else f"fns: `{top_fns}`"
    elif cname:
        desc = f"`{cname}`"
    else:
        desc = "helper"
    return n_lines, desc


def main():
    by_dir = defaultdict(list)
    for dirpath, _, filenames in os.walk(SCRIPTS_DIR):
        for fn in sorted(filenames):
            if not fn.endswith(".gd"):
                continue
            full = os.path.join(dirpath, fn)
            rel = os.path.relpath(full, ROOT).replace("\\", "/")
            folder = os.path.dirname(rel)
            n_lines, desc = summarize_gd(full)
            by_dir[folder].append((rel, n_lines, desc))

    out = [
        "# Compact Code Map (`scripts/`)",
        "",
        "> Auto-generated fast lookup index (`python tools/gen_code_map.py`).",
        "> **Token-saving rule:** Search this map or `Select-String` first to find the exact file, then read only the needed line range (`StartLine`/`EndLine`). Deep subsystem specs remain in `docs/ARCHITECTURE.md`.",
        "",
    ]
    total_files = 0
    for folder in sorted(by_dir.keys()):
        entries = sorted(by_dir[folder], key=lambda x: x[0])
        total_files += len(entries)
        out.append(f"## `{folder}/` ({len(entries)})")
        for rel, n_lines, desc in entries:
            fname = os.path.basename(rel)
            out.append(f"- `{fname}` ({n_lines}L) — {desc}")
        out.append("")

    with open(OUT_PATH, "w", encoding="utf-8") as fh:
        fh.write("\n".join(out))
    print(f"Wrote {OUT_PATH} ({total_files} files, {os.path.getsize(OUT_PATH)} bytes)")


if __name__ == "__main__":
    main()
