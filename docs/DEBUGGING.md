# Debugging, Gameplay Audits & Visual Capture Tools

This guide documents all automated testing, **gameplay-level world-integrity audits**, and **visual capture tools** available in **Wings of the Brotherhood** so agents and developers can quickly catch both code errors and world/gameplay bugs (clipping, non-connecting roads, river/canal issues, blocked spawns, elevation cliffs, etc.).

---

## Quick Reference

| Tool / Command | Purpose | Runs In | Output |
| :--- | :--- | :--- | :--- |
| `tools\smoke_test.ps1` | Compile + 52-preset / 20-region headless smoke suite | Headless | `ERRORS=0`, `SMOKE_PASS` |
| `tools\smoke_test.ps1 -Aerial` | Headless smoke test + fog-free aerial region photos | Headless → GL | `tools/audit_shots/aerial/*.png` |
| `tools\capture_audit.ps1 -Filter <id>` | Real GL screenshot capture (`-Group openworld\|ghent\|core\|rage` supported) | Windowed GL | `tools/audit_shots/*.png` |
| `tools\capture_audit.ps1 -Aerial` | Fog-free bird's-eye aerial photos (10 overworld regions or filtered shots) | Windowed GL | `tools/audit_shots/aerial/*.png` |
| `tools\audit_perf.ps1` | HD-2D performance, draw-call, shadow-mesh & streaming spike profiler + baseline diff | Windowed GL | `tools/audit_shots/perf_audit/` |
| `python tools\ab_visual_diff.py` | Visual A/B snapshot, quantitative pixel diff & interactive split-curtain HTML viewer | Python (PIL) | `tools/audit_shots/ab_diff/index.html` |
| `tools\audit_canals.ps1` | Full 5-leg boat canal 3D clipping/water/voyage audit + Rapid Review gallery | Windowed GL | `tools/audit_shots/canal_audit/` |
| `tools\audit_playthrough.ps1` | Automated full-playthrough 3D geometry audit (clipping, floating, walls/UV, Z-fighting, blocked paths) + Rapid Review gallery | Windowed GL / Headless | `tools/audit_shots/playthrough_audit/` |
| `tools\audit_world.ps1` | Gameplay world-integrity audit (roads, seams, portals, spawns, bridges, rivers) | Headless or GL | `tools/audit_shots/world_audit/` |

> **Worktree & CI Support:** All PowerShell scripts share `tools/resolve_godot.ps1`, which resolves Godot from `$env:WOTB_GODOT_EXE`, local `tools/godot/`, or the parent git worktree (`git rev-parse --git-common-dir`), and auto-initializes `.godot/global_script_class_cache.cfg` on fresh clones/worktrees.

---

## 1. Headless Smoke Suite (`tools/smoke_test.ps1`)
Runner: `scripts/tools/HeadlessSmokeRunner.gd` (`--smoke-regions`)

Verifies zero GDScript parse/runtime errors across all 52 `[F1]` presets, 20 regions, 115+ portals, open-world streaming, dragon flight, interior round-trips, and Book II systems.

```powershell
# Standard verification after any .gd / .tscn edit
powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1

# Keep tools\godot_smoke.log for deeper inspection
powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1 -KeepLog

# Run smoke test AND follow up with fog-free aerial photos
powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1 -Aerial -Filter "bruges_city,ghent_city,louvain"
```

---

## 2. Visual Audit & Fog-Free Aerial Photo Mode (`tools/capture_audit.ps1`)
Runners: `scripts/tools/VisualAuditRunner.gd` + `scripts/tools/VisualAuditAerialShots.gd` (`--visual-audit`, `--audit-aerial`, `--audit-no-fog`)

Captures real OpenGL Compatibility frames (`1280x720`) with SubViewports, shadows, lights, and UI.

```powershell
# Targeted normal visual audit (1–3 shots)
powershell -ExecutionPolicy Bypass -File tools\capture_audit.ps1 -Filter "ow_02_bruges_cobble_square,hd2d_bruges_city_markt"

# Fog-free aerial overview of ALL 10 overworld regions -> tools/audit_shots/aerial/
powershell -ExecutionPolicy Bypass -File tools\capture_audit.ps1 -Aerial

# Fog-free aerial photo of specific regions or existing shot IDs with custom camera
powershell -ExecutionPolicy Bypass -File tools\capture_audit.ps1 -Aerial -Filter "ghent_city,louvain" -AerialPitch 72 -AerialDist 140 -AerialYaw 0 -AerialFov 42

# Normal camera angle with atmospheric fog disabled
powershell -ExecutionPolicy Bypass -File tools\capture_audit.ps1 -NoFog -Filter "ow_04_terrain_relief_hills"
```

**What `-Aerial` automatically does:**
- Locks `Environment.fog_enabled = false`, `fog_density = 0.0`, `volumetric_fog_enabled = false` on `HD2DWorldHost` and `HD2DRegionHost` (even across `world_clock` mood updates).
- Disables tilt-shift edge blur (`blur_strength = 0.0`), extends camera `far` to `700m`, and extends directional shadow distance to `240m`.

---

## 3. Boat Canal Network Audit (`tools/audit_canals.ps1`)
Runner: `scripts/tools/CanalNetworkAudit.gd` (`--canal-audit` / `--canal-audit-visual`)

Programmatically audits the entire 5-leg `RiverTravelSystem` canal network (`Port of Bruges → Bruges City → Ghent → Brabant Fens → Louvain → Meuse Crossroads`) using **3D swept-volume triangle-vs-box geometry scanning** (spatial-hashed along the canal corridor) plus a live end-to-end voyage simulation.

### Programmatic Checks
| Issue Code | Severity | What It Detects |
| :--- | :--- | :--- |
| `HULL_CLIP` | CRITICAL | Solid 3D mesh (wall, ship, bridge pier, building, quay) intersecting the barge hull (`±0.66m × ±1.40m`, `y ∈ [0.16, 0.72]m`). |
| `TERRAIN_CLIP` | CRITICAL | Flat terrain/ground slab poking above water inside the barge footprint. |
| `OVERHEAD_CLIP` | CRITICAL | Low bridge, arch, or raised deck intersecting mast/passenger clearance (`y ∈ [0.72, 1.92]m`). |
| `NO_WATER` | CRITICAL | Vertical raycast finds no 3D water plane directly underneath the barge. |
| `WATER_Y_MISMATCH` | CRITICAL | Barge `water_y` differs from the actual rendered 3D water surface by `> 0.35m` (floating or sunk barge). |
| `WATER_Y_JUMP` | WARN | Abrupt `water_y` snap (`> 0.25m`) between consecutive samples along a leg. |
| `BANK_SCRAPE` | WARN | Solid geometry within tight lateral margin (`±1.08m`) of the hull. |
| `PIER_DOCK_MISMATCH` / `LEG_DISCONTINUITY` | WARN / CRITICAL | Pier `dock_local` misaligned from `RIVER_LEGS` endpoints or gap between consecutive legs. |
| `VOYAGE_SIM_FAIL` | CRITICAL | Live `RiverTravel.start_voyage` failed to complete `BOARD_HOP → SAILING → DISEMBARK_HOP` cleanly. |

### Usage
```powershell
# Full 3D geometry check + fog-free chase & aerial photo gallery (recommended)
powershell -ExecutionPolicy Bypass -File tools\audit_canals.ps1 -Clean -OpenGallery

# Audit a single leg (0..4) with denser spacing
powershell -ExecutionPolicy Bypass -File tools\audit_canals.ps1 -Leg 1 -StepPx 64 -PhotoSpacingPx 450

# Fast headless topology + voyage check only (note: headless skips 3D world_3d meshes)
powershell -ExecutionPolicy Bypass -File tools\audit_canals.ps1 -Headless
```

### Outputs & Rapid Review Gallery
- **Programmatic reports (AI-readable without viewing images)**:
  - `tools/audit_shots/canal_audit/canal_audit_report.txt`
  - `tools/audit_shots/canal_audit/canal_audit_report.json`
- **Human Rapid Review Gallery**: `tools/audit_shots/canal_audit/index.html`
  - **`→` Right Arrow**: Mark **Good** and advance.
  - **`←` Left Arrow**: Mark **Bad** and advance.
  - **`Backspace` / `Z` / `↑`**: Undo / previous photo.
  - **`↓`**: Skip, **`G`**: Toggle Grid View.
  - **Copy Bad (N)**: Copies all bad shot IDs to clipboard so the user can paste them straight back to an agent.
  - **Agent Rule**: When running bulk visual galleries (50–100+ shots), read `canal_audit_report.txt` / `.json` for programmatic findings and let the user triage the PNGs via `index.html` instead of burning tokens reading dozens of PNGs.

---

## 3b. Automated Full-Playthrough & 3D Geometry Audit (`tools/audit_playthrough.ps1`)
Runner: `scripts/tools/PlaythroughVisualAudit.gd` (dispatched via `VisualAuditRunner.gd` on `--playthrough-audit` / `--playthrough-audit-visual`)

Automatically tours the full playable campaign and connected open world (25 stops covering Port of Bruges, Willem's Cottage, Walled Bruges, Outskirts, Brotherhood Sanctuary, Frontier Wilds, Watchtower Hearth, Borderland Connectors C1–C9, Ghent Metropolis & Cutaway Interiors, Brabant Fens & Farmstead, Circular Louvain & Catacombs, Old Heverlee Woods & Golden Dragon Shrine, and Meuse Crossroads — or 6 key stops in `-Quick` mode) and inspects live HD-2D 3D SceneTree geometry for structural defects.

### Programmatic 3D Defect Detectors
| Issue Code | Severity | What It Detects |
| :--- | :--- | :--- |
| `CLIPPING` | CRITICAL / WARN | MultiMesh trees/rocks/fences, living actor `Sprite3D`s, or distinct unbatched props/carts embedded inside building footprints or severely interpenetrating. |
| `FLOATING_PROP` / `SUNKEN_PROP` | WARN | Grounded props, trees, fences, or actors hovering `> 0.50m` above terrain/floor with no supporting slab/roof beneath, or buried underground. |
| `UNFINISHED_WALL` / `UNTEXTURED_MESH` / `UV_STRETCH` | CRITICAL / WARN | Null/default white placeholder materials, broken `<=2px` textures, null shaders, paper-thin single-sided vertical walls, uncapped hollow building shells, and unscaled stretched `BoxMesh` UVs (`uv1_triplanar=false`, `uv1_scale=(1,1,1)`). |
| `Z_FIGHTING` | CRITICAL / WARN | Distinct coplanar horizontal slabs/quads separated by `<= 0.015m` vertically with `>= 0.25m^2` overlapping XZ footprint. |
| `BLOCKED_PATH` | CRITICAL / WARN | Spawns, portals, or connector road centerlines blocked by 2D colliders or solid 3D structures, or bridges with excessive approach elevation steps. |

### Usage
```powershell
# Fast 6-stop smoke tour with fog-free POV, Diorama & [DEFECT] closeup gallery
powershell -ExecutionPolicy Bypass -File tools\audit_playthrough.ps1 -Quick -Visual -Open

# Full 25-stop campaign + open-world tour with Rapid Review gallery
powershell -ExecutionPolicy Bypass -File tools\audit_playthrough.ps1 -Visual -Clean -Open

# Filter specific regions/stops (programmatic 3D scan only, no PNGs)
powershell -ExecutionPolicy Bypass -File tools\audit_playthrough.ps1 -Filter "bruges,ghent,louvain"

# Fast headless 2D navigation/portal/playthrough smoke pass (skips 3D world_3d meshes)
powershell -ExecutionPolicy Bypass -File tools\audit_playthrough.ps1 -Headless -Quick
```

### Outputs & Interactive Rapid Review Gallery
- **Programmatic reports (AI-readable)**:
  - `tools/audit_shots/playthrough_audit/playthrough_audit_report.txt`
  - `tools/audit_shots/playthrough_audit/playthrough_audit_report.json`
- **Human Rapid Review Gallery**: `tools/audit_shots/playthrough_audit/gallery.html`
  - Captures **POV**, **Diorama Sweep**, and auto-focused **`[DEFECT]`** closeup shots per stop.
  - Keyboard triage: **`→`** Good, **`←`** Bad, **`1–7`** issue category tags (`Clipping`, `Floating / Sunken`, `Unfinished Wall`, `Bad Texture / UV`, `Z-Fighting`, `Lighting`, `Blocked Path`), **`Shift+1–7`** Tag Bad & Next, **`C`** Comment, **`G`** Grid View, and **Copy Bad Report** grouped by category.

---

## 4. Gameplay & World-Integrity Audit (`tools/audit_world.ps1`)
Runner: `scripts/tools/GameplayWorldAudit.gd` (`--world-audit` / `--world-audit-visual`)

Checks **gameplay-level world bugs** across all 10 overworld regions, 9 borderland connectors (`C1..C9`), road convoy routes, bridges, portals, spawns, and interactables.

### Programmatic Checks
| Category | Issue Codes | What It Detects |
| :--- | :--- | :--- |
| `roads` | `ROAD_DEAD_END`, `ROAD_UNBRIDGED_WATER`, `CONVOY_IN_VOID`, `CONVOY_OFF_ROAD`, `CONVOY_IN_WATER` | Connector roads that don't meet any region/other road; roads crossing water without a `bridge_rect`; convoy carts driving off-road, into void, or through unbridged water. |
| `seams` | `REGION_OVERLAP`, `SEAM_ELEVATION_CLIFF` | Overlapping overworld region bounds; abrupt terrain height drops (`> 0.85m` over `64px`) along road routes & seams. |
| `portals` | `SPAWN_OUT_OF_BOUNDS`, `SPAWN_IN_COLLIDER`, `PIER_IN_COLLIDER`, `PORTAL_DEAD_TARGET`, `PORTAL_TARGET_OOB`, `INTERACTABLE_OOB`, `INTERACTABLE_UNREACHABLE` | Spawns/piers trapped inside 2D static colliders (tested with live `PhysicsPointQueryParameters2D`); portals pointing to missing/OOB destinations; interactables with no walkable point within their interaction radius. |
| `rivers` | `BRIDGE_NO_WATER`, `RIVER_OUTSIDE_CONNECTOR_WATER` | Bridges that don't span any `water_rect`; river legs passing through a connector outside its defined water rectangles. |

### Usage
```powershell
# Fast headless gameplay & world-integrity audit (all categories)
powershell -ExecutionPolicy Bypass -File tools\audit_world.ps1

# Check a single category: roads | seams | portals | rivers
powershell -ExecutionPolicy Bypass -File tools\audit_world.ps1 -Category roads

# Run with fog-free hotspot screenshots + Rapid Review gallery -> tools/audit_shots/world_audit/index.html
powershell -ExecutionPolicy Bypass -File tools\audit_world.ps1 -Visual -Clean -OpenGallery
```

Outputs:
- `tools/audit_shots/world_audit/world_audit_report.txt`
- `tools/audit_shots/world_audit/world_audit_report.json`
- `tools/audit_shots/world_audit/index.html` (when `-Visual` is passed)

---

## 5. HD-2D Performance & Draw-Call Benchmark (`tools/audit_perf.ps1`)
Runner: `scripts/tools/PerfBenchmarkAudit.gd` (delegated from `VisualAuditRunner.gd` on `--perf-bench` / `--perf-audit`)

Benchmarks 8 canonical HD-2D open-world scenarios (`bruges_port`, `bruges_city`, `ghent_korenlei`, `ghent_flight`, `brabant_fens`, `louvain_markt`, `borderland_seam`, and `stream_traverse` live Ghent→C6→Brabant seam crossing) with VSync disabled at `1280x720` GL Compatibility. Collects avg FPS, `avg`/`p50`/`p95`/`p99`/`max` frame ms, load ms, draw calls, primitives, objects, VRAM/RAM, visible 3D node/mesh/shadow-mesh/MultiMesh/Sprite3D/light/material counts, and top-5 heaviest subtrees.

```powershell
# Full 8-scenario benchmark + save baseline JSON
powershell -ExecutionPolicy Bypass -File tools\audit_perf.ps1 -SaveBaseline tools\audit_shots\perf_audit\baseline.json

# Targeted fast benchmark on specific scenarios with baseline diff & regression gates
powershell -ExecutionPolicy Bypass -File tools\audit_perf.ps1 -Filter "bruges_city,ghent,stream_traverse" `
  -CompareBaseline tools\audit_shots\perf_audit\baseline.json -MaxDrawCalls 900 -MinFps 55

# Camera-orbit sweep mode (stresses frustum culling & shadow stability)
powershell -ExecutionPolicy Bypass -File tools\audit_perf.ps1 -Orbit -Frames 60
```

Outputs:
- `tools/audit_shots/perf_audit/perf_report.txt` (human/AI-readable table + hotspot subtrees + baseline delta)
- `tools/audit_shots/perf_audit/perf_report.json` (machine-readable full metrics)

---

## 6. Visual A/B Snapshot & Curtain Diff (`tools/ab_visual_diff.py`)
Speeds up shader, lighting, texture, and diorama iteration by comparing before/after PNGs quantitatively and visually:

```powershell
# 1. Capture & snapshot 'before' shots
powershell -ExecutionPolicy Bypass -File tools\capture_audit.ps1 -Group openworld
python tools\ab_visual_diff.py snapshot

# 2. Edit visuals, re-capture, and generate diff heatmaps + interactive curtain slider
powershell -ExecutionPolicy Bypass -File tools\capture_audit.ps1 -Group openworld
python tools\ab_visual_diff.py compare --open
```

Outputs `tools/audit_shots/ab_diff/index.html` (draggable curtain wipe, `Space` flip, `D` 4× diff heatmap, `←`/`→` shot cycling) and `ab_diff_report.json`.

See also `docs/OPEN_WORLD_OPTIMIZATION_AND_WORKFLOWS.md` for performance budgets, GL Compatibility optimization priorities, and solo/agent workflow recipes.

---

## 7. Adding New Gameplay Debug Checks
- For **new world/gameplay checks** (e.g., NPC pathing, quest soft-locks, shop/inventory economy invariants, dragon landing zones): add a new category method to `scripts/tools/GameplayWorldAudit.gd` and emit findings via `_add_issue(severity, code, category, location_id, global_2d, detail)`.
- For **new visual audit shots**: add them to the appropriate `scripts/tools/VisualAudit*Shots.gd` helper and verify with `tools\capture_audit.ps1 -Filter <shot_id>`.
- Always run `powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1` after editing any `.gd` or `.tscn` file.
