#!/usr/bin/env python3
"""
Fetch and cache real-world current-day Sint-Joris-Weert (Oud-Heverlee, Belgium)
OpenStreetMap vector geometry and official Flanders 1m LiDAR DTM elevation
(DHMVII_DTM_1m) into data/sint_joris_weert_3d.json for offline Godot loading.

Origin (0, 0) = Sint-Joriskerk (50.8034129 N, 4.6529611 E, OSM way 48163339).
Axes match Godot: +X = East, -Z = North, +Z = South, +Y = Up (meters).
"""

from __future__ import annotations

import io
import json
import math
import os
import random
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from PIL import Image

# Verified Sint-Joriskerk center (OSM way 48163339)
LAT0 = 50.8034129
LON0 = 4.6529611
HALF_M = 450.0  # 900m x 900m
GRID_W = 180
GRID_H = 180
M_PER_DEG_LAT = 111320.0
M_PER_DEG_LON = 111320.0 * math.cos(math.radians(LAT0))

UNPAVED_SURFACES = {
    "dirt", "gravel", "fine_gravel", "compacted", "ground",
    "unpaved", "sand", "mud", "grass", "woodchips", "earth",
}
STONE_HIGHWAYS = {
    "motorway", "trunk", "primary", "secondary", "tertiary",
    "unclassified", "residential", "living_street", "pedestrian",
}
DIRT_HIGHWAYS = {
    "service", "track", "path", "footway", "cycleway",
    "bridleway", "steps",
}
ROAD_WIDTHS = {
    "motorway": 9.0,
    "trunk": 8.0,
    "primary": 7.2,
    "secondary": 7.2,
    "tertiary": 6.4,
    "unclassified": 5.2,
    "residential": 4.6,
    "living_street": 4.0,
    "pedestrian": 4.0,
    "service": 3.2,
    "track": 2.8,
    "cycleway": 2.4,
    "bridleway": 2.4,
    "footway": 1.8,
    "path": 1.8,
    "steps": 1.8,
}

Pt = Tuple[float, float]


def to_xz(lat: float, lon: float) -> Pt:
    return (
        (lon - LON0) * M_PER_DEG_LON,
        -(lat - LAT0) * M_PER_DEG_LAT,
    )


def signed_area(pts: Sequence[Pt]) -> float:
    s = 0.0
    n = len(pts)
    for i in range(n):
        x1, z1 = pts[i]
        x2, z2 = pts[(i + 1) % n]
        s += x1 * z2 - x2 * z1
    return 0.5 * s


def clean_ring(raw_pts: Sequence[Pt], min_dist: float = 0.08, ccw: bool = True) -> List[Pt]:
    pts: List[Pt] = []
    for p in raw_pts:
        if not pts or math.hypot(p[0] - pts[-1][0], p[1] - pts[-1][1]) >= min_dist:
            pts.append(p)
    if len(pts) >= 2 and math.hypot(pts[0][0] - pts[-1][0], pts[0][1] - pts[-1][1]) < min_dist:
        pts.pop()
    if len(pts) < 3:
        return []
    area = signed_area(pts)
    if abs(area) < 0.5:
        return []
    if ccw and area < 0.0:
        pts.reverse()
    elif (not ccw) and area > 0.0:
        pts.reverse()
    return pts


def point_in_poly(px: float, pz: float, poly: Sequence[Pt]) -> bool:
    inside = False
    n = len(poly)
    j = n - 1
    for i in range(n):
        xi, zi = poly[i]
        xj, zj = poly[j]
        if ((zi > pz) != (zj > pz)) and (px < (xj - xi) * (pz - zi) / ((zj - zi) or 1e-12) + xi):
            inside = not inside
        j = i
    return inside


def poly_bbox(poly: Sequence[Pt]) -> Tuple[float, float, float, float]:
    xs = [p[0] for p in poly]
    zs = [p[1] for p in poly]
    return (min(xs), max(xs), min(zs), max(zs))


def point_to_seg_dist_sq(px: float, pz: float, ax: float, az: float, bx: float, bz: float) -> float:
    dx = bx - ax
    dz = bz - az
    len_sq = dx * dx + dz * dz
    if len_sq < 1e-9:
        return (px - ax) ** 2 + (pz - az) ** 2
    t = max(0.0, min(1.0, ((px - ax) * dx + (pz - az) * dz) / len_sq))
    cx = ax + t * dx
    cz = az + t * dz
    return (px - cx) ** 2 + (pz - cz) ** 2


def clip_segment_to_box(a: Pt, b: Pt, bound: float) -> Optional[Tuple[Pt, Pt]]:
    """Liang-Barsky segment clip to [-bound, bound] x [-bound, bound]."""
    x0, z0 = a
    dx = b[0] - x0
    dz = b[1] - z0
    t0, t1 = 0.0, 1.0
    for p, q in (
        (-dx, x0 + bound),
        (dx, bound - x0),
        (-dz, z0 + bound),
        (dz, bound - z0),
    ):
        if abs(p) < 1e-12:
            if q < 0.0:
                return None
        else:
            r = q / p
            if p < 0.0:
                if r > t1:
                    return None
                if r > t0:
                    t0 = r
            else:
                if r < t0:
                    return None
                if r < t1:
                    t1 = r
    if t0 > t1:
        return None
    return (
        (x0 + t0 * dx, z0 + t0 * dz),
        (x0 + t1 * dx, z0 + t1 * dz),
    )


def clip_polyline(pts: Sequence[Pt], bound: float) -> List[List[Pt]]:
    if len(pts) < 2:
        return []
    out: List[List[Pt]] = []
    cur: List[Pt] = []
    for i in range(len(pts) - 1):
        seg = clip_segment_to_box(pts[i], pts[i + 1], bound)
        if seg is None:
            if len(cur) >= 2:
                out.append(cur)
            cur = []
            continue
        p0, p1 = seg
        if not cur:
            cur = [p0, p1]
        elif math.hypot(p0[0] - cur[-1][0], p0[1] - cur[-1][1]) < 0.05:
            if math.hypot(p1[0] - cur[-1][0], p1[1] - cur[-1][1]) >= 0.05:
                cur.append(p1)
        else:
            if len(cur) >= 2:
                out.append(cur)
            cur = [p0, p1]
    if len(cur) >= 2:
        out.append(cur)
    return out


def resample_polyline(pts: Sequence[Pt], max_step: float) -> List[Pt]:
    if len(pts) < 2:
        return list(pts)
    res: List[Pt] = [pts[0]]
    for i in range(len(pts) - 1):
        ax, az = pts[i]
        bx, bz = pts[i + 1]
        d = math.hypot(bx - ax, bz - az)
        if d > max_step:
            steps = int(math.ceil(d / max_step))
            for k in range(1, steps):
                t = k / steps
                res.append((ax + (bx - ax) * t, az + (bz - az) * t))
        if d >= 0.08:
            res.append((bx, bz))
    return res


def stitch_ways_into_rings(way_node_lists: List[List[int]]) -> List[List[int]]:
    """Stitch OSM multipolygon outer/inner way node-ID chains into closed rings."""
    rings: List[List[int]] = []
    open_chains: List[List[int]] = []
    for chain in way_node_lists:
        if len(chain) < 2:
            continue
        if chain[0] == chain[-1] and len(chain) >= 4:
            rings.append(chain)
        else:
            open_chains.append(list(chain))

    while open_chains:
        cur = open_chains.pop(0)
        progressed = True
        while progressed and cur[0] != cur[-1]:
            progressed = False
            for idx, nxt in enumerate(open_chains):
                if nxt[0] == cur[-1]:
                    cur.extend(nxt[1:])
                    open_chains.pop(idx)
                    progressed = True
                    break
                if nxt[-1] == cur[-1]:
                    cur.extend(reversed(nxt[:-1]))
                    open_chains.pop(idx)
                    progressed = True
                    break
                if nxt[-1] == cur[0]:
                    cur = nxt[:-1] + cur
                    open_chains.pop(idx)
                    progressed = True
                    break
                if nxt[0] == cur[0]:
                    cur = list(reversed(nxt[1:])) + cur
                    open_chains.pop(idx)
                    progressed = True
                    break
        if len(cur) >= 4 and cur[0] == cur[-1]:
            rings.append(cur)
        elif len(cur) >= 3:
            # Close gently if nearly complete
            cur.append(cur[0])
            rings.append(cur)
    return rings


def fetch_bytes(url: str, timeout: int = 30) -> bytes:
    req = urllib.request.Request(
        url,
        headers={"User-Agent": "WingsOfTheBrotherhood-SJWBuilder/1.0"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def fetch_elevation_grid(s: float, w: float, n: float, e: float) -> Tuple[List[List[float]], str]:
    """Fetch 180x180 official Flanders 1m LiDAR DTM GeoTIFF; fallback to Open-Meteo."""
    wcs_url = (
        "https://geo.api.vlaanderen.be/DHMV/wcs"
        "?SERVICE=WCS&VERSION=1.0.0&REQUEST=GetCoverage"
        "&COVERAGE=DHMVII_DTM_1m&CRS=EPSG:4326"
        f"&BBOX={w:.6f},{s:.6f},{e:.6f},{n:.6f}"
        f"&WIDTH={GRID_W}&HEIGHT={GRID_H}&FORMAT=GeoTIFF"
    )
    try:
        raw = fetch_bytes(wcs_url, timeout=30)
        im = Image.open(io.BytesIO(raw))
        if im.size != (GRID_W, GRID_H):
            im = im.resize((GRID_W, GRID_H), Image.Resampling.BILINEAR)
        px = im.load()
        grid: List[List[float]] = []
        valid_vals: List[float] = []
        for row in range(GRID_H):
            rvals: List[float] = []
            for col in range(GRID_W):
                v = float(px[col, row])
                if not math.isfinite(v) or v < -5.0 or v > 500.0:
                    rvals.append(float("nan"))
                else:
                    rvals.append(v)
                    valid_vals.append(v)
            grid.append(rvals)
        if not valid_vals:
            raise RuntimeError("No valid elevation pixels in DHMV GeoTIFF")
        valid_vals.sort()
        median_v = valid_vals[len(valid_vals) // 2]
        # Simple neighbor/median fill for any nodata holes
        for row in range(GRID_H):
            for col in range(GRID_W):
                if not math.isfinite(grid[row][col]):
                    nbrs = []
                    for dr, dc in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                        rr, cc = row + dr, col + dc
                        if 0 <= rr < GRID_H and 0 <= cc < GRID_W and math.isfinite(grid[rr][cc]):
                            nbrs.append(grid[rr][cc])
                    grid[row][col] = sum(nbrs) / len(nbrs) if nbrs else median_v
        return grid, "DHMVII_DTM_1m (Flanders 1m LiDAR)"
    except Exception as exc:
        print(f"WARN: Flanders DHMV WCS failed ({exc}); falling back to Open-Meteo Copernicus DEM (coarse 45x45 upsampled).")
        cw, ch = 45, 45
        coords: List[Tuple[float, float]] = []
        for r in range(ch):
            lat = n - (n - s) * (r / (ch - 1))
            for c in range(cw):
                lon = w + (e - w) * (c / (cw - 1))
                coords.append((lat, lon))
        elevs: List[float] = []
        batch = 90
        for i in range(0, len(coords), batch):
            chunk = coords[i : i + batch]
            lats = ",".join(f"{a:.6f}" for a, _ in chunk)
            lons = ",".join(f"{b:.6f}" for _, b in chunk)
            url = f"https://api.open-meteo.com/v1/elevation?latitude={lats}&longitude={lons}"
            data = json.loads(fetch_bytes(url, timeout=25).decode("utf-8"))
            elevs.extend(float(v) for v in data["elevation"])
        coarse = [elevs[r * cw : (r + 1) * cw] for r in range(ch)]
        # Bilinearly upsample to GRID_W x GRID_H
        grid = []
        for row in range(GRID_H):
            fr = (row / (GRID_H - 1)) * (ch - 1)
            r0 = min(ch - 2, int(fr))
            tr = fr - r0
            rvals = []
            for col in range(GRID_W):
                fc = (col / (GRID_W - 1)) * (cw - 1)
                c0 = min(cw - 2, int(fc))
                tc = fc - c0
                h00, h10 = coarse[r0][c0], coarse[r0][c0 + 1]
                h01, h11 = coarse[r0 + 1][c0], coarse[r0 + 1][c0 + 1]
                h0 = h00 + (h10 - h00) * tc
                h1 = h01 + (h11 - h01) * tc
                rvals.append(h0 + (h1 - h0) * tr)
            grid.append(rvals)
        return grid, "Open-Meteo Copernicus DEM (fallback)"


def parse_height(tags: Dict[str, str], default_wall: float, default_roof: float) -> Tuple[float, float]:
    h_str = tags.get("height", "").strip().lower().replace("m", "").replace(",", ".")
    if h_str:
        try:
            total_h = float(h_str)
            if 2.0 <= total_h <= 60.0:
                roof_h = min(default_roof, total_h * 0.30)
                return (round(max(2.0, total_h - roof_h), 2), round(roof_h, 2))
        except ValueError:
            pass
    lvl_str = tags.get("building:levels", "").strip().replace(",", ".")
    if lvl_str:
        try:
            lvls = float(lvl_str)
            if 0.5 <= lvls <= 12.0:
                return (round(max(2.4, lvls * 2.95), 2), default_roof)
        except ValueError:
            pass
    return (default_wall, default_roof)


def classify_building(way_id: int, tags: Dict[str, str]) -> Tuple[str, float, float]:
    btype = tags.get("building", "").lower()
    amenity = tags.get("amenity", "").lower()
    if btype == "church" or amenity == "place_of_worship":
        return ("church", 10.5, 5.5)
    if btype == "train_station":
        wh, rh = parse_height(tags, 5.4, 2.4)
        return ("station", wh, rh)
    if btype in ("public", "school", "civic", "kindergarten", "chapel"):
        wh, rh = parse_height(tags, 7.4, 2.6)
        return ("public", wh, rh)
    if btype in ("apartments", "commercial", "retail"):
        wh, rh = parse_height(tags, 8.0, 2.5)
        return ("apartments", wh, rh)
    if btype in ("barn", "farm", "farm_auxiliary", "hangar", "warehouse", "industrial"):
        wh, rh = parse_height(tags, 5.5, 2.5)
        return ("farm", wh, rh)
    if btype in ("garage", "garages", "shed", "hut", "roof", "greenhouse", "carport"):
        wh, rh = parse_height(tags, 2.6, 0.7)
        return ("outbuilding", wh, rh)
    # Deterministic Flemish house height variation
    rng = random.Random(way_id)
    wh, rh = parse_height(tags, round(rng.uniform(4.6, 6.2), 2), round(rng.uniform(2.0, 2.8), 2))
    return ("house", wh, rh)


def main() -> None:
    dlat = HALF_M / M_PER_DEG_LAT
    dlon = HALF_M / M_PER_DEG_LON
    s, n = LAT0 - dlat, LAT0 + dlat
    w, e = LON0 - dlon, LON0 + dlon
    print(f"Fetching Sint-Joris-Weert 900x900m bbox: S={s:.6f} W={w:.6f} N={n:.6f} E={e:.6f}")

    # 1. Elevation
    elev_grid, elev_src = fetch_elevation_grid(s, w, n, e)
    all_h = [v for row in elev_grid for v in row]
    min_elev = min(all_h)
    max_elev = max(all_h)
    rel_heights: List[float] = []
    for row in elev_grid:
        for v in row:
            rel_heights.append(round(v - min_elev, 2))
    print(f"Elevation OK ({elev_src}): min={min_elev:.2f}m max={max_elev:.2f}m span={max_elev - min_elev:.2f}m")

    # 2. OSM v0.6 Map API
    osm_url = f"https://api.openstreetmap.org/api/0.6/map.json?bbox={w:.6f},{s:.6f},{e:.6f},{n:.6f}"
    osm_raw = fetch_bytes(osm_url, timeout=40)
    osm = json.loads(osm_raw.decode("utf-8"))
    nodes: Dict[int, Tuple[float, float, Dict[str, str]]] = {}
    ways: Dict[int, dict] = {}
    rels: List[dict] = []
    for el in osm.get("elements", []):
        et = el.get("type")
        if et == "node":
            nodes[el["id"]] = (el["lat"], el["lon"], el.get("tags", {}))
        elif et == "way":
            ways[el["id"]] = el
        elif et == "relation":
            rels.append(el)
    print(f"OSM OK: nodes={len(nodes)} ways={len(ways)} rels={len(rels)}")

    def way_pts(way: dict) -> List[Pt]:
        out: List[Pt] = []
        for nid in way.get("nodes", []):
            nd = nodes.get(nid)
            if nd is not None:
                out.append(to_xz(nd[0], nd[1]))
        return out

    # Track ways owned by multipolygon relations so we don't duplicate them
    rel_building_ways = set()

    # 3. Buildings (ways + multipolygon outer rings)
    buildings: List[dict] = []
    building_bboxes: List[Tuple[Tuple[float, float, float, float], List[Pt]]] = []
    church_info: Optional[dict] = None

    def register_building(bid: int, tags: Dict[str, str], raw_pts: List[Pt]) -> None:
        nonlocal church_info
        ring = clean_ring(raw_pts, min_dist=0.08, ccw=True)
        if not ring:
            return
        cx = sum(p[0] for p in ring) / len(ring)
        cz = sum(p[1] for p in ring) / len(ring)
        if abs(cx) > 440.0 or abs(cz) > 440.0:
            return
        # Clamp individual vertices slightly within 446m edge
        ring = [(max(-446.0, min(446.0, p[0])), max(-446.0, min(446.0, p[1]))) for p in ring]
        kind, wh, rh = classify_building(bid, tags)
        entry = {
            "id": bid,
            "kind": kind,
            "name": tags.get("name", ""),
            "wall_h": wh,
            "roof_h": rh,
            "pts": [[round(p[0], 2), round(p[1], 2)] for p in ring],
        }
        buildings.append(entry)
        building_bboxes.append((poly_bbox(ring), ring))
        if kind == "church":
            bb = poly_bbox(ring)
            church_info = {
                "id": bid,
                "name": tags.get("name", "Sint-Joriskerk"),
                "cx": round(cx, 2),
                "cz": round(cz, 2),
                "bbox": [round(v, 2) for v in bb],
            }

    for rel in rels:
        tags = rel.get("tags", {})
        if tags.get("type") == "multipolygon" and "building" in tags:
            outer_chains = []
            for m in rel.get("members", []):
                if m.get("type") == "way" and m.get("role", "outer") in ("outer", ""):
                    wy = ways.get(m["ref"])
                    if wy is not None:
                        rel_building_ways.add(wy["id"])
                        outer_chains.append(wy.get("nodes", []))
            for r_nids in stitch_ways_into_rings(outer_chains):
                rpts = [to_xz(nodes[nid][0], nodes[nid][1]) for nid in r_nids if nid in nodes]
                register_building(rel["id"], tags, rpts)

    for wid, wy in ways.items():
        if wid in rel_building_ways:
            continue
        tags = wy.get("tags", {})
        if "building" in tags or tags.get("amenity") == "place_of_worship":
            if len(wy.get("nodes", [])) >= 4 and wy["nodes"][0] == wy["nodes"][-1]:
                register_building(wid, tags, way_pts(wy))

    # 4. Roads (stone for main, dirt/gravel for smaller)
    roads: List[dict] = []
    stone_count = 0
    dirt_count = 0
    road_segments: List[Tuple[Pt, Pt, float]] = []
    for wid, wy in ways.items():
        tags = wy.get("tags", {})
        hw = tags.get("highway", "").lower()
        if not hw or hw in ("proposed", "construction"):
            continue
        surf_tag = tags.get("surface", "").lower()
        if hw in STONE_HIGHWAYS and surf_tag not in UNPAVED_SURFACES:
            surface = "stone"
        elif hw in DIRT_HIGHWAYS or surf_tag in UNPAVED_SURFACES:
            surface = "dirt"
        else:
            surface = "dirt"
        width_m = ROAD_WIDTHS.get(hw, 3.0)
        pts = way_pts(wy)
        for sub in clip_polyline(pts, 446.0):
            rsub = resample_polyline(sub, 4.5)
            if len(rsub) < 2:
                continue
            roads.append({
                "surface": surface,
                "highway": hw,
                "name": tags.get("name", ""),
                "width": width_m,
                "pts": [[round(p[0], 2), round(p[1], 2)] for p in rsub],
            })
            if surface == "stone":
                stone_count += 1
            else:
                dirt_count += 1
            for i in range(len(rsub) - 1):
                road_segments.append((rsub[i], rsub[i + 1], width_m))

    # 5. Railways
    railways: List[dict] = []
    rail_segments: List[Tuple[Pt, Pt, float]] = []
    for wid, wy in ways.items():
        tags = wy.get("tags", {})
        rw = tags.get("railway", "").lower()
        if rw not in ("rail", "light_rail", "narrow_gauge"):
            continue
        for sub in clip_polyline(way_pts(wy), 446.0):
            rsub = resample_polyline(sub, 6.0)
            if len(rsub) < 2:
                continue
            railways.append({
                "pts": [[round(p[0], 2), round(p[1], 2)] for p in rsub],
            })
            for i in range(len(rsub) - 1):
                rail_segments.append((rsub[i], rsub[i + 1], 4.2))

    # 6. Helper to extract multipolygon rings (outer, inners) for landuse/natural/water
    def collect_polygons(predicate) -> List[Tuple[List[Pt], List[List[Pt]], Dict[str, str]]]:
        result: List[Tuple[List[Pt], List[List[Pt]], Dict[str, str]]] = []
        used_ways = set()
        for rel in rels:
            tags = rel.get("tags", {})
            if tags.get("type") != "multipolygon" or not predicate(tags):
                continue
            outer_chains = []
            inner_chains = []
            for m in rel.get("members", []):
                if m.get("type") != "way":
                    continue
                wy = ways.get(m["ref"])
                if wy is None:
                    continue
                role = m.get("role", "outer")
                if role == "inner":
                    inner_chains.append(wy.get("nodes", []))
                else:
                    used_ways.add(wy["id"])
                    outer_chains.append(wy.get("nodes", []))
            inners: List[List[Pt]] = []
            for r_nids in stitch_ways_into_rings(inner_chains):
                ir = clean_ring([to_xz(nodes[nid][0], nodes[nid][1]) for nid in r_nids if nid in nodes])
                if ir:
                    inners.append(ir)
            for r_nids in stitch_ways_into_rings(outer_chains):
                orr = clean_ring([to_xz(nodes[nid][0], nodes[nid][1]) for nid in r_nids if nid in nodes])
                if orr:
                    result.append((orr, inners, tags))
        for wid, wy in ways.items():
            if wid in used_ways:
                continue
            tags = wy.get("tags", {})
            if not predicate(tags):
                continue
            if len(wy.get("nodes", [])) >= 4 and wy["nodes"][0] == wy["nodes"][-1]:
                orr = clean_ring(way_pts(wy))
                if orr:
                    result.append((orr, [], tags))
        return result

    # 7. Water polygons & waterways
    water_polys_raw = collect_polygons(
        lambda t: (t.get("natural") == "water" or t.get("landuse") in ("reservoir", "basin"))
        and t.get("leisure") != "swimming_pool"
    )
    water_polys: List[dict] = []
    water_checks: List[Tuple[Tuple[float, float, float, float], List[Pt], List[List[Pt]]]] = []
    for orr, inners, tags in water_polys_raw:
        bb = poly_bbox(orr)
        if bb[1] < -446.0 or bb[0] > 446.0 or bb[3] < -446.0 or bb[2] > 446.0:
            continue
        clamped = [(max(-446.0, min(446.0, p[0])), max(-446.0, min(446.0, p[1]))) for p in orr]
        water_polys.append({
            "name": tags.get("name", ""),
            "pts": [[round(p[0], 2), round(p[1], 2)] for p in clamped],
        })
        water_checks.append((bb, orr, inners))

    waterways: List[dict] = []
    for wid, wy in ways.items():
        tags = wy.get("tags", {})
        ww = tags.get("waterway", "").lower()
        if ww not in ("river", "stream", "canal", "ditch", "drain"):
            continue
        w_m = 4.2 if ww == "river" else (2.4 if ww in ("stream", "canal") else 1.4)
        for sub in clip_polyline(way_pts(wy), 446.0):
            rsub = resample_polyline(sub, 5.0)
            if len(rsub) >= 2:
                waterways.append({
                    "kind": ww,
                    "name": tags.get("name", ""),
                    "width": w_m,
                    "pts": [[round(p[0], 2), round(p[1], 2)] for p in rsub],
                })

    # 8. Landuse / Forest / Scrub / Orchard / Farmland / Park / Cemetery / Residential
    forest_polys = collect_polygons(
        lambda t: t.get("landuse") == "forest" or t.get("natural") == "wood"
    )
    scrub_polys = collect_polygons(
        lambda t: t.get("natural") == "scrub" or t.get("landuse") == "orchard"
    )
    residential_polys = collect_polygons(lambda t: t.get("landuse") == "residential")
    farmland_polys = collect_polygons(lambda t: t.get("landuse") == "farmland")
    park_polys = collect_polygons(
        lambda t: t.get("landuse") == "cemetery" or t.get("leisure") == "park"
    )

    def in_poly_with_holes(px: float, pz: float, outer: List[Pt], inners: List[List[Pt]]) -> bool:
        if not point_in_poly(px, pz, outer):
            return False
        for inn in inners:
            if point_in_poly(px, pz, inn):
                return False
        return True

    # Rasterize 180x180 biome_grid:
    # 0=meadow, 1=forest, 2=residential, 3=farmland, 4=park/cemetery
    forest_bb = [(poly_bbox(o), o, i) for o, i, _ in forest_polys]
    res_bb = [(poly_bbox(o), o, i) for o, i, _ in residential_polys]
    farm_bb = [(poly_bbox(o), o, i) for o, i, _ in farmland_polys]
    park_bb = [(poly_bbox(o), o, i) for o, i, _ in park_polys]

    biome_chars: List[str] = []
    for row in range(GRID_H):
        pz = -HALF_M + row * (2.0 * HALF_M / (GRID_H - 1))
        for col in range(GRID_W):
            px = -HALF_M + col * (2.0 * HALF_M / (GRID_W - 1))
            code = "0"
            if any(b[0] <= px <= b[1] and b[2] <= pz <= b[3] and in_poly_with_holes(px, pz, o, i) for b, o, i in forest_bb):
                code = "1"
            elif any(b[0] <= px <= b[1] and b[2] <= pz <= b[3] and in_poly_with_holes(px, pz, o, i) for b, o, i in park_bb):
                code = "4"
            elif any(b[0] <= px <= b[1] and b[2] <= pz <= b[3] and in_poly_with_holes(px, pz, o, i) for b, o, i in res_bb):
                code = "2"
            elif any(b[0] <= px <= b[1] and b[2] <= pz <= b[3] and in_poly_with_holes(px, pz, o, i) for b, o, i in farm_bb):
                code = "3"
            biome_chars.append(code)
    biome_grid = "".join(biome_chars)

    # 9. Spatial exclusion grid for clean tree placement
    all_corridors = road_segments + rail_segments
    # Coarse 45m spatial buckets for fast road distance checks
    bucket_size = 45.0
    seg_buckets: Dict[Tuple[int, int], List[Tuple[Pt, Pt, float]]] = {}
    for a, b, wm in all_corridors:
        pad = wm * 0.65 + 2.5
        bx0 = int(math.floor((min(a[0], b[0]) - pad) / bucket_size))
        bx1 = int(math.floor((max(a[0], b[0]) + pad) / bucket_size))
        bz0 = int(math.floor((min(a[1], b[1]) - pad) / bucket_size))
        bz1 = int(math.floor((max(a[1], b[1]) + pad) / bucket_size))
        for bx in range(bx0, bx1 + 1):
            for bz in range(bz0, bz1 + 1):
                seg_buckets.setdefault((bx, bz), []).append((a, b, wm))

    bldg_buckets: Dict[Tuple[int, int], List[Tuple[Tuple[float, float, float, float], List[Pt]]]] = {}
    for bb, poly in building_bboxes:
        pad = 2.6
        bx0 = int(math.floor((bb[0] - pad) / bucket_size))
        bx1 = int(math.floor((bb[1] + pad) / bucket_size))
        bz0 = int(math.floor((bb[2] - pad) / bucket_size))
        bz1 = int(math.floor((bb[3] + pad) / bucket_size))
        for bx in range(bx0, bx1 + 1):
            for bz in range(bz0, bz1 + 1):
                bldg_buckets.setdefault((bx, bz), []).append((bb, poly))

    def is_blocked_for_tree(px: float, pz: float, road_pad: float = 1.8, bldg_pad: float = 2.4) -> bool:
        if abs(px) > 442.0 or abs(pz) > 442.0:
            return True
        key = (int(math.floor(px / bucket_size)), int(math.floor(pz / bucket_size)))
        for a, b, wm in seg_buckets.get(key, ()):
            min_d = wm * 0.65 + road_pad
            if point_to_seg_dist_sq(px, pz, a[0], a[1], b[0], b[1]) < min_d * min_d:
                return True
        for bb, poly in bldg_buckets.get(key, ()):
            if bb[0] - bldg_pad <= px <= bb[1] + bldg_pad and bb[2] - bldg_pad <= pz <= bb[3] + bldg_pad:
                if point_in_poly(px, pz, poly):
                    return True
                # Also reject very close to walls
                for i in range(len(poly)):
                    p0 = poly[i]
                    p1 = poly[(i + 1) % len(poly)]
                    if point_to_seg_dist_sq(px, pz, p0[0], p0[1], p1[0], p1[1]) < bldg_pad * bldg_pad:
                        return True
        for bb, o, inners in water_checks:
            if bb[0] <= px <= bb[1] and bb[2] <= pz <= bb[3]:
                if in_poly_with_holes(px, pz, o, inners):
                    return True
        return False

    trees: List[List[float]] = []
    rng = random.Random(20260417)

    # Explicit OSM tree nodes
    for nid, (lat, lon, tags) in nodes.items():
        if tags.get("natural") == "tree":
            tx, tz = to_xz(lat, lon)
            if abs(tx) <= 442.0 and abs(tz) <= 442.0:
                trees.append([round(tx, 2), round(tz, 2), round(rng.uniform(1.0, 1.32), 2)])

    # OSM natural=tree_row
    for wid, wy in ways.items():
        if wy.get("tags", {}).get("natural") == "tree_row":
            for sub in clip_polyline(way_pts(wy), 442.0):
                for tx, tz in resample_polyline(sub, 8.0):
                    if not is_blocked_for_tree(tx, tz, road_pad=1.0, bldg_pad=1.8):
                        trees.append([round(tx, 2), round(tz, 2), round(rng.uniform(0.95, 1.25), 2)])

    def scatter_in_polys(poly_list, spacing: float, min_s: float, max_s: float, cap: int) -> None:
        placed = 0
        for orr, inners, _ in poly_list:
            bb = poly_bbox(orr)
            x0 = max(-440.0, bb[0])
            x1 = min(440.0, bb[1])
            z0 = max(-440.0, bb[2])
            z1 = min(440.0, bb[3])
            if x1 <= x0 or z1 <= z0:
                continue
            z = z0
            while z <= z1 and placed < cap:
                x = x0
                while x <= x1 and placed < cap:
                    jx = x + rng.uniform(-spacing * 0.42, spacing * 0.42)
                    jz = z + rng.uniform(-spacing * 0.42, spacing * 0.42)
                    if in_poly_with_holes(jx, jz, orr, inners) and not is_blocked_for_tree(jx, jz):
                        trees.append([round(jx, 2), round(jz, 2), round(rng.uniform(min_s, max_s), 2)])
                        placed += 1
                    x += spacing
                z += spacing

    scatter_in_polys(forest_polys, spacing=13.0, min_s=0.92, max_s=1.55, cap=2100)
    scatter_in_polys(scrub_polys, spacing=16.0, min_s=0.68, max_s=1.10, cap=260)
    scatter_in_polys(park_polys, spacing=24.0, min_s=0.90, max_s=1.35, cap=90)

    # 10. Verified wide-open player spawn on Sint-Jorisplein (strictly clear of all buildings & water)
    def min_dist_to_any_building(px: float, pz: float) -> float:
        best = 999.0
        for bb, poly in building_bboxes:
            if bb[0] - best <= px <= bb[1] + best and bb[2] - best <= pz <= bb[3] + best:
                if point_in_poly(px, pz, poly):
                    return 0.0
                for i in range(len(poly)):
                    p0 = poly[i]
                    p1 = poly[(i + 1) % len(poly)]
                    d = math.sqrt(point_to_seg_dist_sq(px, pz, p0[0], p0[1], p1[0], p1[1]))
                    if d < best:
                        best = d
        return best

    spawn_candidates = [
        (8.0, 19.5), (4.0, 18.5), (12.0, 18.0), (-26.0, 6.0), (16.0, 15.0), (24.0, -4.0),
    ]
    spawn_xz = (8.0, 19.5)
    for cx, cz in spawn_candidates:
        in_water = any(
            bb[0] <= cx <= bb[1] and bb[2] <= cz <= bb[3] and in_poly_with_holes(cx, cz, o, inners)
            for bb, o, inners in water_checks
        )
        if not in_water and min_dist_to_any_building(cx, cz) >= 5.0:
            spawn_xz = (cx, cz)
            break
    print(f"Verified player spawn {spawn_xz} clearance={min_dist_to_any_building(*spawn_xz):.2f}m")

    # 11. Real street patrol routes near Sint-Joriskerk (strictly clear of building walls)
    stone_near_church = [
        r for r in roads
        if r["surface"] == "stone"
        and any(math.hypot(p[0], p[1]) < 120.0 for p in r["pts"])
        and len(r["pts"]) >= 2
    ]
    npc_routes: List[dict] = []
    roles = [
        ("Villager", False, [0.48, 0.18, 0.20]),
        ("Baker", False, [0.28, 0.22, 0.18]),
        ("Merchant", False, [0.22, 0.30, 0.44]),
        ("Townswoman", False, [0.45, 0.18, 0.23]),
        ("Woodsman", False, [0.24, 0.36, 0.20]),
        ("Watchman Pieter", True, [1.0, 1.0, 1.0]),
        ("Watchman Hendrik", True, [1.0, 1.0, 1.0]),
    ]
    plaza_loop = [[4.0, 19.5], [14.0, 19.0], [21.0, 14.0], [18.0, 24.0], [8.0, 23.0]]
    church_side = [[-26.0, 8.0], [-25.5, -2.0], [-28.0, -14.0], [-25.5, -2.0]]
    plaza_loop_clean = [p for p in plaza_loop if min_dist_to_any_building(p[0], p[1]) >= 2.2] or [list(spawn_xz)]
    church_side_clean = [p for p in church_side if min_dist_to_any_building(p[0], p[1]) >= 2.2] or plaza_loop_clean
    npc_routes.append({"role": roles[5][0], "watch": True, "tint": roles[5][2], "pts": plaza_loop_clean})
    npc_routes.append({"role": roles[0][0], "watch": False, "tint": roles[0][2], "pts": church_side_clean})
    for idx, (rname, is_w, tint) in enumerate([roles[1], roles[2], roles[3], roles[4], roles[6]]):
        if stone_near_church:
            rd = stone_near_church[idx % len(stone_near_church)]
            pts = rd["pts"]
            best_i = min(range(len(pts)), key=lambda i: math.hypot(pts[i][0], pts[i][1]))
            lo = max(0, best_i - 4)
            hi = min(len(pts), best_i + 5)
            sl = [p for p in pts[lo:hi] if min_dist_to_any_building(p[0], p[1]) >= 2.2]
            if len(sl) >= 2:
                npc_routes.append({"role": rname, "watch": is_w, "tint": tint, "pts": sl})
                continue
        npc_routes.append({"role": rname, "watch": is_w, "tint": tint, "pts": plaza_loop_clean})

    payload = {
        "meta": {
            "place": "Sint-Joris-Weert, Oud-Heverlee, Belgium",
            "center_lat": LAT0,
            "center_lon": LON0,
            "width_m": HALF_M * 2.0,
            "height_m": HALF_M * 2.0,
            "half_m": HALF_M,
            "elevation_source": elev_src,
            "min_elev_m": round(min_elev, 2),
            "max_elev_m": round(max_elev, 2),
            "elev_span_m": round(max_elev - min_elev, 2),
            "buildings_count": len(buildings),
            "stone_roads_count": stone_count,
            "dirt_roads_count": dirt_count,
            "railways_count": len(railways),
            "water_polys_count": len(water_polys),
            "waterways_count": len(waterways),
            "trees_count": len(trees),
            "player_spawn_xz": [round(spawn_xz[0], 2), round(spawn_xz[1], 2)],
            "church": church_info,
        },
        "elevation": {
            "grid_w": GRID_W,
            "grid_h": GRID_H,
            "heights": rel_heights,
        },
        "biome_grid": biome_grid,
        "buildings": buildings,
        "roads": roads,
        "railways": railways,
        "water_polys": water_polys,
        "waterways": waterways,
        "trees": trees,
        "npc_routes": npc_routes,
    }

    out_path = Path("data/sint_joris_weert_3d.json")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with out_path.open("w", encoding="utf-8") as f:
        json.dump(payload, f, separators=(",", ":"))
    size_mb = out_path.stat().st_size / (1024.0 * 1024.0)
    print(f"SAVED {out_path} ({size_mb:.2f} MB)")
    print(json.dumps(payload["meta"], indent=2))


if __name__ == "__main__":
    main()
