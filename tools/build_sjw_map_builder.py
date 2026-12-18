"""Inline data/sint_joris_weert_3d.json into the map-builder template.

Usage: python tools/build_sjw_map_builder.py
Output: tools/sjw_map_builder.html (self-contained; double-click to open).
Export from the page -> save as data/sint_joris_weert_edits.json (the game prefers it when present).
"""
import json
import pathlib

root = pathlib.Path(__file__).resolve().parent.parent
tpl = (root / "tools" / "sjw_map_builder_template.html").read_text(encoding="utf-8")
data = json.loads((root / "data" / "sint_joris_weert_3d.json").read_text(encoding="utf-8"))
blob = json.dumps(data, separators=(",", ":")).replace("</", "<\\/")
assert "/*__DATA__*/null" in tpl
out = root / "tools" / "sjw_map_builder.html"
out.write_text(tpl.replace("/*__DATA__*/null", blob), encoding="utf-8")
print("wrote", out, f"{out.stat().st_size / 1e6:.2f} MB")
