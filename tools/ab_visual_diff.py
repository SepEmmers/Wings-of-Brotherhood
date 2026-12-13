"""
Fast HD-2D Visual A/B Snapshot & Interactive Curtain Diff Tool
==============================================================
Accelerates shader, lighting, texture, and diorama iteration loops by:
  1. Snapshotting a 'before' baseline from tools/audit_shots/ (`snapshot`)
  2. Comparing 'before' vs 'after' screenshots (`compare`) to compute:
     - Mean Absolute Diff (0..255), % pixels changed (> threshold),
       luminance shift, contrast shift, and saturation shift
     - Amplified 4x diff heatmaps (`diff_<name>.png`)
     - Self-contained interactive HTML curtain-slider viewer (`index.html`)
       with drag wipe, Spacebar flip, D heatmap toggle, and Left/Right navigation.

Usage:
    python tools/ab_visual_diff.py snapshot
    python tools/ab_visual_diff.py compare --open
    python tools/ab_visual_diff.py compare --before path/a.png --after path/b.png
"""

from __future__ import annotations

import argparse
import html
import json
import shutil
import webbrowser
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SHOTS_DIR = ROOT / "tools" / "audit_shots"
DEFAULT_BEFORE = SHOTS_DIR / "_ab_before"
DEFAULT_OUT = SHOTS_DIR / "ab_diff"


def _match_filter(name: str, filters: list[str]) -> bool:
    if not filters:
        return True
    low = name.lower()
    return any(f in low for f in filters)


def _rgb_metrics(arr: np.ndarray) -> tuple[float, float, float]:
    """Returns (mean_luma, std_luma, mean_saturation) in [0..255] / [0..1]."""
    f = arr.astype(np.float32)
    luma = 0.2126 * f[:, :, 0] + 0.7152 * f[:, :, 1] + 0.0722 * f[:, :, 2]
    cmax = np.max(f, axis=2)
    cmin = np.min(f, axis=2)
    sat = np.where(cmax > 1.0, (cmax - cmin) / np.maximum(cmax, 1.0), 0.0)
    return float(np.mean(luma)), float(np.std(luma)), float(np.mean(sat))


def _compare_pair(before_p: Path, after_p: Path, out_dir: Path, threshold: float) -> dict:
    im_b = Image.open(before_p).convert("RGB")
    im_a = Image.open(after_p).convert("RGB")
    if im_b.size != im_a.size:
        im_b = im_b.resize(im_a.size, Image.Resampling.NEAREST)

    arr_b = np.asarray(im_b, dtype=np.int16)
    arr_a = np.asarray(im_a, dtype=np.int16)
    abs_diff = np.abs(arr_a - arr_b)
    per_px = np.max(abs_diff, axis=2)

    mad = float(np.mean(abs_diff))
    changed_pct = float(np.mean(per_px > threshold) * 100.0)
    max_diff = int(np.max(per_px))

    luma_b, std_b, sat_b = _rgb_metrics(arr_b)
    luma_a, std_a, sat_a = _rgb_metrics(arr_a)

    # Save copies into out_dir so index.html is completely self-contained & portable
    stem = after_p.stem
    b_copy = f"before_{stem}.png"
    a_copy = f"after_{stem}.png"
    d_copy = f"diff_{stem}.png"
    im_b.save(out_dir / b_copy)
    im_a.save(out_dir / a_copy)

    # Amplified heat map (4x gain, tinted warm gold/crimson over dimmed 'after' image)
    amp = np.clip(per_px.astype(np.float32) * 4.0, 0.0, 255.0)
    base = (arr_a.astype(np.float32) * 0.30).astype(np.float32)
    heat = np.zeros_like(base)
    heat[:, :, 0] = np.clip(base[:, :, 0] + amp, 0.0, 255.0)
    heat[:, :, 1] = np.clip(base[:, :, 1] + np.maximum(0.0, amp - 96.0) * 0.9, 0.0, 255.0)
    heat[:, :, 2] = np.clip(base[:, :, 2] + np.maximum(0.0, amp - 190.0) * 0.6, 0.0, 255.0)
    Image.fromarray(heat.astype(np.uint8)).save(out_dir / d_copy)

    return {
        "id": stem,
        "width": im_a.size[0],
        "height": im_a.size[1],
        "before_img": b_copy,
        "after_img": a_copy,
        "diff_img": d_copy,
        "mean_abs_diff": round(mad, 2),
        "changed_pct": round(changed_pct, 2),
        "max_diff": max_diff,
        "delta_luma": round(luma_a - luma_b, 2),
        "delta_contrast": round(std_a - std_b, 2),
        "delta_sat": round((sat_a - sat_b) * 100.0, 2),
    }


def _write_html(out_dir: Path, items: list[dict]) -> Path:
    data_json = json.dumps(items)
    page = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<title>HD-2D Visual A/B Diff Viewer</title>
<style>
  * {{ box-sizing: border-box; }}
  body {{ margin: 0; font-family: system-ui, -apple-system, sans-serif; background: #0f1217; color: #e6edf3; height: 100vh; display: flex; flex-direction: column; overflow: hidden; }}
  header {{ background: #181d24; border-bottom: 1px solid #30363d; padding: 10px 16px; display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-wrap: wrap; }}
  .title {{ font-weight: 700; font-size: 14px; color: #f0c674; }}
  .controls {{ display: flex; gap: 8px; align-items: center; flex-wrap: wrap; }}
  button, select {{ background: #262c34; color: #e6edf3; border: 1px solid #444c56; border-radius: 6px; padding: 5px 10px; font-size: 12px; cursor: pointer; }}
  button.active {{ background: #1f6feb; border-color: #58a6ff; }}
  .metrics {{ display: flex; gap: 14px; font-family: ui-monospace, monospace; font-size: 12px; color: #9da7b3; }}
  .metrics b {{ color: #e6edf3; }}
  .stage-wrap {{ flex: 1; display: flex; align-items: center; justify-content: center; padding: 14px; min-height: 0; }}
  .stage {{ position: relative; max-width: 1280px; max-height: 100%; aspect-ratio: 16 / 9; width: 100%; background: #080a0e; border: 1px solid #30363d; border-radius: 8px; overflow: hidden; user-select: none; cursor: ew-resize; }}
  .stage img {{ position: absolute; inset: 0; width: 100%; height: 100%; object-fit: contain; pointer-events: none; image-rendering: pixelated; }}
  #img-before {{ clip-path: inset(0 50% 0 0); }}
  #img-diff {{ opacity: 0; transition: opacity 0.12s ease; }}
  #img-diff.show {{ opacity: 1; }}
  .divider {{ position: absolute; top: 0; bottom: 0; left: 50%; width: 2px; background: #f0c674; box-shadow: 0 0 8px rgba(0,0,0,0.8); pointer-events: none; }}
  .tag {{ position: absolute; top: 10px; padding: 3px 8px; border-radius: 4px; font-size: 11px; font-weight: 700; background: rgba(15,18,23,0.8); border: 1px solid #444c56; pointer-events: none; }}
  .tag-l {{ left: 10px; color: #79c0ff; }}
  .tag-r {{ right: 10px; color: #56d364; }}
  footer {{ background: #161b22; border-top: 1px solid #30363d; padding: 7px 16px; font-size: 11px; color: #8b949e; text-align: center; }}
</style>
</head>
<body>
<header>
  <div class="title">HD-2D Visual A/B Diff</div>
  <div class="controls">
    <button id="btn-prev">&larr; Prev</button>
    <select id="shot-sel"></select>
    <button id="btn-next">Next &rarr;</button>
    <button id="btn-flip">Flip (Space)</button>
    <button id="btn-diff">Diff Heatmap (D)</button>
  </div>
  <div class="metrics" id="metrics"></div>
</header>
<div class="stage-wrap">
  <div class="stage" id="stage">
    <img id="img-after" alt="After" />
    <img id="img-before" alt="Before" />
    <img id="img-diff" alt="Diff Heatmap" />
    <div class="divider" id="divider"></div>
    <div class="tag tag-l" id="tag-l">BEFORE</div>
    <div class="tag tag-r" id="tag-r">AFTER</div>
  </div>
</div>
<footer>Drag across image to wipe curtain &bull; <b>Space</b> instant flip Before/After &bull; <b>D</b> 4x diff heatmap &bull; <b>&larr;/&rarr;</b> switch shots</footer>
<script>
const ITEMS = {data_json};
let idx = 0, split = 0.5, flipped = false, showDiff = false, dragging = false;
const sel = document.getElementById('shot-sel');
const imgB = document.getElementById('img-before');
const imgA = document.getElementById('img-after');
const imgD = document.getElementById('img-diff');
const div = document.getElementById('divider');
const stage = document.getElementById('stage');
const metrics = document.getElementById('metrics');
const btnDiff = document.getElementById('btn-diff');
const btnFlip = document.getElementById('btn-flip');

ITEMS.forEach((it, i) => {{
  const opt = document.createElement('option');
  opt.value = i;
  opt.textContent = `${{it.id}} (${{it.changed_pct}}% chg, MAD ${{it.mean_abs_diff}})`;
  sel.appendChild(opt);
}});

function applySplit() {{
  const pct = flipped ? 100 : (split * 100);
  imgB.style.clipPath = `inset(0 ${{100 - pct}}% 0 0)`;
  div.style.left = `${{pct}}%`;
  div.style.display = (showDiff || flipped) ? 'none' : 'block';
  btnFlip.classList.toggle('active', flipped);
  btnDiff.classList.toggle('active', showDiff);
  imgD.classList.toggle('show', showDiff);
}}

function load(i) {{
  if (!ITEMS.length) return;
  idx = (i + ITEMS.length) % ITEMS.length;
  sel.value = idx;
  const it = ITEMS[idx];
  imgB.src = it.before_img;
  imgA.src = it.after_img;
  imgD.src = it.diff_img;
  metrics.innerHTML = `<span>MAD <b>${{it.mean_abs_diff}}</b></span>` +
    `<span>Changed <b>${{it.changed_pct}}%</b></span>` +
    `<span>&Delta;Luma <b>${{it.delta_luma >= 0 ? '+' : ''}}${{it.delta_luma}}</b></span>` +
    `<span>&Delta;Contrast <b>${{it.delta_contrast >= 0 ? '+' : ''}}${{it.delta_contrast}}</b></span>` +
    `<span>&Delta;Sat <b>${{it.delta_sat >= 0 ? '+' : ''}}${{it.delta_sat}}%</b></span>`;
  applySplit();
}}

function setFromClientX(cx) {{
  const r = stage.getBoundingClientRect();
  split = Math.max(0, Math.min(1, (cx - r.left) / r.width));
  flipped = false;
  applySplit();
}}

stage.addEventListener('pointerdown', e => {{ dragging = true; stage.setPointerCapture(e.pointerId); setFromClientX(e.clientX); }});
stage.addEventListener('pointermove', e => {{ if (dragging) setFromClientX(e.clientX); }});
stage.addEventListener('pointerup', () => {{ dragging = false; }});
sel.addEventListener('change', () => load(parseInt(sel.value, 10)));
document.getElementById('btn-prev').onclick = () => load(idx - 1);
document.getElementById('btn-next').onclick = () => load(idx + 1);
btnFlip.onclick = () => {{ flipped = !flipped; applySplit(); }};
btnDiff.onclick = () => {{ showDiff = !showDiff; applySplit(); }};
window.addEventListener('keydown', e => {{
  if (e.code === 'Space') {{ e.preventDefault(); flipped = !flipped; applySplit(); }}
  else if (e.key === 'd' || e.key === 'D') {{ showDiff = !showDiff; applySplit(); }}
  else if (e.key === 'ArrowLeft') load(idx - 1);
  else if (e.key === 'ArrowRight') load(idx + 1);
}});
load(0);
</script>
</body>
</html>
"""
    html_path = out_dir / "index.html"
    html_path.write_text(page, encoding="utf-8")
    return html_path


def cmd_snapshot(args: argparse.Namespace) -> int:
    src = Path(args.source)
    dst = Path(args.dest)
    dst.mkdir(parents=True, exist_ok=True)
    filters = [f.strip().lower() for f in args.filter.split(",") if f.strip()]
    copied = 0
    for png in sorted(src.glob("*.png")):
        if not _match_filter(png.stem, filters):
            continue
        shutil.copy2(png, dst / png.name)
        copied += 1
    print(f"AB_SNAPSHOT_DONE count={copied} dest={dst}")
    return 0


def cmd_compare(args: argparse.Namespace) -> int:
    before_p = Path(args.before)
    after_p = Path(args.after)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    filters = [f.strip().lower() for f in args.filter.split(",") if f.strip()]

    pairs: list[tuple[Path, Path]] = []
    if before_p.is_file() and after_p.is_file():
        pairs.append((before_p, after_p))
    elif before_p.is_dir() and after_p.is_dir():
        before_map = {p.name: p for p in before_p.glob("*.png")}
        for a_png in sorted(after_p.glob("*.png")):
            if a_png.name in before_map and _match_filter(a_png.stem, filters):
                pairs.append((before_map[a_png.name], a_png))
    else:
        print(f"AB_COMPARE_ERROR invalid before/after paths: {before_p} vs {after_p}")
        return 1

    if not pairs:
        print("AB_COMPARE_EMPTY no matching PNG pairs found")
        return 1

    items: list[dict] = []
    for bp, ap in pairs:
        row = _compare_pair(bp, ap, out_dir, args.threshold)
        items.append(row)
        print(
            f"AB_DIFF shot={row['id']} mad={row['mean_abs_diff']:.2f} "
            f"changed_pct={row['changed_pct']:.2f}% dluma={row['delta_luma']:+.2f} "
            f"dcontrast={row['delta_contrast']:+.2f} dsat={row['delta_sat']:+.2f}%"
        )

    (out_dir / "ab_diff_report.json").write_text(json.dumps(items, indent=2), encoding="utf-8")
    html_path = _write_html(out_dir, items)
    print(f"AB_COMPARE_DONE count={len(items)} viewer={html_path}")
    if args.open:
        webbrowser.open(html_path.as_uri())
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="HD-2D Visual A/B Snapshot & Diff Tool")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_snap = sub.add_parser("snapshot", help="Copy current audit PNGs to before-baseline folder")
    p_snap.add_argument("--source", default=str(SHOTS_DIR))
    p_snap.add_argument("--dest", default=str(DEFAULT_BEFORE))
    p_snap.add_argument("--filter", default="")

    p_cmp = sub.add_parser("compare", help="Compare before vs after PNGs and generate curtain diff viewer")
    p_cmp.add_argument("--before", default=str(DEFAULT_BEFORE))
    p_cmp.add_argument("--after", default=str(SHOTS_DIR))
    p_cmp.add_argument("--out", default=str(DEFAULT_OUT))
    p_cmp.add_argument("--filter", default="")
    p_cmp.add_argument("--threshold", type=float, default=6.0)
    p_cmp.add_argument("--open", action="store_true")

    args = parser.parse_args()
    if args.cmd == "snapshot":
        return cmd_snapshot(args)
    return cmd_compare(args)


if __name__ == "__main__":
    raise SystemExit(main())
