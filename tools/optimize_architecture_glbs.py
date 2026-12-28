#!/usr/bin/env python3
"""Deduplicate and externalize embedded PBR PNG textures across assets/models/village_poc/*.glb.

Why:
  Blender glTF exports pack ~10-42 duplicate 1024px PNG PBR maps inside every .glb (584 MB across 64 GLBs)
  and Godot's default scene importer extracts 1,395 duplicate PNGs + .ctex caches per GLB (~1.15 GB total),
  causing a ~17.8s synchronous stall when loading Brabant Fens and 690+ duplicate VRAM textures on Intel UHD.

What this tool does (idempotently):
  1. Extracts every unique albedo/normal PNG (plus needed ground rough maps) once into
     assets/models/village_poc/textures/<image_name>.png.
  2. Records the exact material -> external texture mapping (albedo, normal, normal_scale,
     alpha_mode, alpha_cutoff, double_sided) into data/shared_glb_materials.json.
  3. Strips duplicate embedded image bufferViews/images/textures/samplers from each .glb while
     preserving 100% of geometry, normals, tangents, UVs, vertex colors (COLOR_0), skeletons,
     animations, -colonly colliders, and material names/factors.
  4. Optionally deletes orphaned root-level extracted PNGs (assets/models/village_poc/<stem>_*.png
     and their .png.import files) so Godot only imports each shared texture once.

Hooked into tools/blender_build_and_sync.ps1 so future Blender rebuilds stay lean automatically.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import struct
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
GLB_DIR = os.path.join(REPO_ROOT, "assets", "models", "village_poc")
TEX_DIR = os.path.join(GLB_DIR, "textures")
MANIFEST_PATH = os.path.join(REPO_ROOT, "data", "shared_glb_materials.json")

# Roughness maps directly referenced by ground/quay builders (e.g., PortOfBrugesBuilder3D.gd)
KEEP_ROUGH_NAMES = {
    "cobble_stone_rough",
    "limestone_dressed_rough",
    "brick_flemish_rough",
    "wood_planks_rough",
    "dirt_path_rough",
    "grass_meadow_rough",
    "oak_timber_rough",
    "stone_masonry_rough",
}

GLB_MAGIC = b"glTF"
CHUNK_JSON = b"JSON"
CHUNK_BIN = b"BIN\x00"


def _read_glb(path: str) -> tuple[dict, bytes]:
    with open(path, "rb") as f:
        header = f.read(12)
        magic, version, _total_len = struct.unpack("<4sII", header)
        if magic != GLB_MAGIC or version != 2:
            raise ValueError(f"Not a valid glTF 2.0 GLB: {path}")
        jlen, jtype = struct.unpack("<I4s", f.read(8))
        if jtype != CHUNK_JSON:
            raise ValueError(f"Expected JSON chunk first in {path}")
        gltf = json.loads(f.read(jlen).decode("utf-8"))
        bin_data = b""
        rem = f.read(8)
        if len(rem) == 8:
            blen, btype = struct.unpack("<I4s", rem)
            if btype == CHUNK_BIN:
                bin_data = f.read(blen)
        return gltf, bin_data


def _write_glb(path: str, gltf: dict, bin_data: bytes) -> None:
    json_bytes = json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    j_pad = (4 - (len(json_bytes) % 4)) % 4
    json_bytes += b" " * j_pad

    b_pad = (4 - (len(bin_data) % 4)) % 4
    bin_padded = bin_data + (b"\x00" * b_pad)

    total_len = 12 + 8 + len(json_bytes)
    if len(bin_padded) > 0:
        total_len += 8 + len(bin_padded)

    tmp_path = path + ".opt_tmp"
    with open(tmp_path, "wb") as f:
        f.write(struct.pack("<4sII", GLB_MAGIC, 2, total_len))
        f.write(struct.pack("<I4s", len(json_bytes), CHUNK_JSON))
        f.write(json_bytes)
        if len(bin_padded) > 0:
            f.write(struct.pack("<I4s", len(bin_padded), CHUNK_BIN))
            f.write(bin_padded)
    os.replace(tmp_path, path)


def _load_manifest() -> dict:
    if os.path.exists(MANIFEST_PATH):
        with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
            if isinstance(data, dict) and isinstance(data.get("materials"), dict):
                return data
    return {"version": 1, "textures_dir": "res://assets/models/village_poc/textures/", "materials": {}}


def _save_manifest(manifest: dict) -> None:
    os.makedirs(os.path.dirname(MANIFEST_PATH), exist_ok=True)
    ordered = {
        "version": manifest.get("version", 1),
        "textures_dir": "res://assets/models/village_poc/textures/",
        "materials": dict(sorted(manifest["materials"].items())),
    }
    with open(MANIFEST_PATH, "w", encoding="utf-8") as f:
        json.dump(ordered, f, indent=2)
        f.write("\n")


def _image_filename(img_name: str, mime: str) -> str:
    ext = ".png" if "png" in mime.lower() or not mime else ".jpg"
    return img_name if img_name.lower().endswith((".png", ".jpg", ".jpeg")) else f"{img_name}{ext}"


def _extract_image_if_needed(img_name: str, raw_bytes: bytes, mime: str, dry_run: bool) -> str:
    fname = _image_filename(img_name, mime)
    out_path = os.path.join(TEX_DIR, fname)
    if not os.path.exists(out_path) and not dry_run:
        os.makedirs(TEX_DIR, exist_ok=True)
        with open(out_path, "wb") as f:
            f.write(raw_bytes)
    return fname


def optimize_glb(path: str, manifest: dict, dry_run: bool = False) -> tuple[int, int, int]:
    """Return (before_bytes, after_bytes, extracted_textures_count)."""
    before_sz = os.path.getsize(path)
    gltf, bin_data = _read_glb(path)
    imgs = gltf.get("images", [])
    texs = gltf.get("textures", [])
    bvs = gltf.get("bufferViews", [])
    mats = gltf.get("materials", [])

    if not imgs:
        return before_sz, before_sz, 0

    # Collect which bufferViews are referenced by non-image glTF objects (accessors / sparse)
    non_image_bvs: set[int] = set()
    for acc in gltf.get("accessors", []):
        if "bufferView" in acc:
            non_image_bvs.add(acc["bufferView"])
        sp = acc.get("sparse")
        if isinstance(sp, dict):
            if isinstance(sp.get("indices"), dict) and "bufferView" in sp["indices"]:
                non_image_bvs.add(sp["indices"]["bufferView"])
            if isinstance(sp.get("values"), dict) and "bufferView" in sp["values"]:
                non_image_bvs.add(sp["values"]["bufferView"])

    # Determine which images are albedo / normal / kept roughness
    needed_img_indices: set[int] = set()
    extracted = 0

    # Safety check: never strip GLBs that have unnamed textured materials (cannot be re-bound by name)
    for m in mats:
        mname = m.get("name", "")
        pbr = m.get("pbrMetallicRoughness", {})
        has_tex = bool(pbr.get("baseColorTexture") or m.get("normalTexture") or m.get("emissiveTexture"))
        if not mname and has_tex:
            print(f"[WARN] Skipping {os.path.basename(path)}: unnamed material carries embedded textures.", file=sys.stderr)
            return before_sz, before_sz, 0

    for m in mats:
        mname = m.get("name", "")
        if not mname:
            continue
        pbr = m.get("pbrMetallicRoughness", {})
        bc_info = pbr.get("baseColorTexture")
        nm_info = m.get("normalTexture")
        em_info = m.get("emissiveTexture")

        prev_entry = manifest["materials"].get(mname, {})
        entry = dict(prev_entry)
        if isinstance(bc_info, dict) and "index" in bc_info:
            src_idx = texs[bc_info["index"]]["source"]
            needed_img_indices.add(src_idx)
            im = imgs[src_idx]
            iname = im.get("name", "")
            if iname:
                fname = _image_filename(iname, im.get("mimeType", "image/png"))
                if prev_entry.get("albedo") and prev_entry["albedo"] != fname:
                    print(f"[WARN] Material '{mname}' albedo conflict in {os.path.basename(path)}: {prev_entry['albedo']} vs {fname}", file=sys.stderr)
                entry["albedo"] = fname
        if isinstance(nm_info, dict) and "index" in nm_info:
            src_idx = texs[nm_info["index"]]["source"]
            needed_img_indices.add(src_idx)
            im = imgs[src_idx]
            iname = im.get("name", "")
            if iname:
                fname = _image_filename(iname, im.get("mimeType", "image/png"))
                if prev_entry.get("normal") and prev_entry["normal"] != fname:
                    print(f"[WARN] Material '{mname}' normal conflict in {os.path.basename(path)}: {prev_entry['normal']} vs {fname}", file=sys.stderr)
                entry["normal"] = fname
            if "scale" in nm_info:
                entry["normal_scale"] = round(float(nm_info["scale"]), 3)
        if isinstance(em_info, dict) and "index" in em_info:
            src_idx = texs[em_info["index"]]["source"]
            needed_img_indices.add(src_idx)
            im = imgs[src_idx]
            iname = im.get("name", "")
            if iname:
                entry["emissive"] = _image_filename(iname, im.get("mimeType", "image/png"))

        alpha_mode = m.get("alphaMode", "OPAQUE")
        if alpha_mode != "OPAQUE":
            entry["alpha_mode"] = alpha_mode
            if alpha_mode == "MASK" and "alphaCutoff" in m:
                entry["alpha_cutoff"] = round(float(m["alphaCutoff"]), 3)
        if m.get("doubleSided", False):
            entry["double_sided"] = True

        if entry.get("albedo") or entry.get("normal") or entry.get("emissive"):
            manifest["materials"][mname] = entry

    # Also extract explicitly kept roughness maps if embedded
    for idx, im in enumerate(imgs):
        iname = im.get("name", "")
        if iname in KEEP_ROUGH_NAMES:
            needed_img_indices.add(idx)

    # Write needed unique textures once into textures/
    for idx in sorted(needed_img_indices):
        im = imgs[idx]
        iname = im.get("name", "")
        bv_idx = im.get("bufferView")
        if not iname or bv_idx is None:
            continue
        bv = bvs[bv_idx]
        off = bv.get("byteOffset", 0)
        ln = bv["byteLength"]
        raw = bin_data[off : off + ln]
        mime = im.get("mimeType", "image/png")
        out_path = os.path.join(TEX_DIR, _image_filename(iname, mime))
        was_missing = not os.path.exists(out_path)
        _extract_image_if_needed(iname, raw, mime, dry_run)
        if was_missing:
            extracted += 1

    # Strip all image-only bufferViews & rebuild 4-byte-aligned BIN chunk
    image_bvs = {im["bufferView"] for im in imgs if "bufferView" in im}
    drop_bvs = image_bvs - non_image_bvs

    old_to_new_bv: dict[int, int] = {}
    new_bvs: list[dict] = []
    new_bin_parts: list[bytes] = []
    cur_off = 0

    for old_idx, bv in enumerate(bvs):
        if old_idx in drop_bvs:
            continue
        off = bv.get("byteOffset", 0)
        ln = bv["byteLength"]
        chunk = bin_data[off : off + ln]
        pad = (4 - (len(chunk) % 4)) % 4

        new_bv = dict(bv)
        new_bv["byteOffset"] = cur_off
        new_bv["byteLength"] = ln
        old_to_new_bv[old_idx] = len(new_bvs)
        new_bvs.append(new_bv)
        new_bin_parts.append(chunk)
        if pad:
            new_bin_parts.append(b"\x00" * pad)
        cur_off += ln + pad

    new_bin = b"".join(new_bin_parts)

    # Remap accessor bufferView references
    for acc in gltf.get("accessors", []):
        if "bufferView" in acc:
            acc["bufferView"] = old_to_new_bv[acc["bufferView"]]
        sp = acc.get("sparse")
        if isinstance(sp, dict):
            if isinstance(sp.get("indices"), dict) and "bufferView" in sp["indices"]:
                sp["indices"]["bufferView"] = old_to_new_bv[sp["indices"]["bufferView"]]
            if isinstance(sp.get("values"), dict) and "bufferView" in sp["values"]:
                sp["values"]["bufferView"] = old_to_new_bv[sp["values"]["bufferView"]]

    gltf["bufferViews"] = new_bvs
    if gltf.get("buffers"):
        gltf["buffers"][0]["byteLength"] = len(new_bin)

    # Strip images / textures / samplers and material texture refs (keeping all factors & metadata)
    gltf.pop("images", None)
    gltf.pop("textures", None)
    gltf.pop("samplers", None)

    for m in mats:
        pbr = m.get("pbrMetallicRoughness")
        if isinstance(pbr, dict):
            pbr.pop("baseColorTexture", None)
            pbr.pop("metallicRoughnessTexture", None)
        m.pop("normalTexture", None)
        m.pop("occlusionTexture", None)
        m.pop("emissiveTexture", None)

    if not dry_run:
        _write_glb(path, gltf, new_bin)
        after_sz = os.path.getsize(path)
    else:
        after_sz = len(new_bin) + len(json.dumps(gltf, separators=(",", ":"))) + 32

    return before_sz, after_sz, extracted


def clean_orphaned_extracted_pngs(stems: list[str], dry_run: bool = False) -> tuple[int, int]:
    """Delete Godot-extracted duplicate root PNGs matching <glb_stem>_*.png in assets/models/village_poc/."""
    removed_files = 0
    removed_bytes = 0
    prefixes = tuple(f"{s}_" for s in stems)
    for name in os.listdir(GLB_DIR):
        full = os.path.join(GLB_DIR, name)
        if not os.path.isfile(full):
            continue
        if not (name.endswith(".png") or name.endswith(".png.import")):
            continue
        if name.startswith(prefixes):
            removed_bytes += os.path.getsize(full)
            removed_files += 1
            if not dry_run:
                os.remove(full)
    return removed_files, removed_bytes


def main() -> int:
    parser = argparse.ArgumentParser(description="Deduplicate and externalize embedded GLB PBR textures.")
    parser.add_argument("--only", type=str, default="", help="Comma-separated GLB stems to optimize (default: all)")
    parser.add_argument("--clean-extracted", action="store_true", help="Remove orphaned root extracted <stem>_*.png files")
    parser.add_argument("--dry-run", action="store_true", help="Report savings without modifying files")
    args = parser.parse_args()

    all_glbs = sorted(glob.glob(os.path.join(GLB_DIR, "*.glb")))
    if args.only.strip():
        wanted = {s.strip().removesuffix(".glb") for s in args.only.split(",") if s.strip()}
        target_glbs = [p for p in all_glbs if os.path.splitext(os.path.basename(p))[0] in wanted]
    else:
        target_glbs = all_glbs

    if not target_glbs:
        print("No matching GLBs found.")
        return 0

    manifest = _load_manifest()
    total_before = 0
    total_after = 0
    total_extracted = 0
    optimized_count = 0

    for p in target_glbs:
        b_sz, a_sz, ext_cnt = optimize_glb(p, manifest, dry_run=args.dry_run)
        total_before += b_sz
        total_after += a_sz
        total_extracted += ext_cnt
        if a_sz < b_sz:
            optimized_count += 1

    if not args.dry_run:
        _save_manifest(manifest)

    stems = [os.path.splitext(os.path.basename(p))[0] for p in target_glbs]
    rm_cnt, rm_bytes = (0, 0)
    if args.clean_extracted:
        rm_cnt, rm_bytes = clean_orphaned_extracted_pngs(stems, dry_run=args.dry_run)

    mode = "[DRY-RUN] " if args.dry_run else ""
    print(
        f"{mode}GLB_OPTIMIZE_SUMMARY: files={len(target_glbs)} stripped={optimized_count} "
        f"glb_before={total_before / 1e6:.2f}MB glb_after={total_after / 1e6:.2f}MB "
        f"saved={(total_before - total_after) / 1e6:.2f}MB "
        f"new_shared_tex={total_extracted} manifest_mats={len(manifest['materials'])} "
        f"cleaned_extracted_files={rm_cnt} ({rm_bytes / 1e6:.2f}MB)"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
