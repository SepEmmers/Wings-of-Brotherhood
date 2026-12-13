# Open-World Optimization, HD-2D Craft & Fast Workflow Playbook

> Practical engineering & iteration guide for **Wings of the Brotherhood** (Godot 4.3 `gl_compatibility`, unified 10-region HD-2D open world, solo developer + multi-agent workflow).

---

## 1. Fast Solo + AI-Agent Inner Loops

### 1.1 The 60-Second Visual & Perf A/B Loop
Batch code/shader/asset changes, then verify quantitatively before committing:

```powershell
# 1. Snapshot "before" baselines (once before starting a visual/perf pass)
powershell -ExecutionPolicy Bypass -File tools\capture_audit.ps1 -Group openworld
python tools\ab_visual_diff.py snapshot
powershell -ExecutionPolicy Bypass -File tools\audit_perf.ps1 -SaveBaseline tools\audit_shots\perf_audit\baseline.json

# 2. Make targeted edits (shaders, lighting, batching, textures, connectors)

# 3. Fast compile + headless regression check (52 presets, 20 regions, 115+ portals)
powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1

# 4. Re-capture identical shots + open interactive before/after curtain viewer
powershell -ExecutionPolicy Bypass -File tools\capture_audit.ps1 -Group openworld
python tools\ab_visual_diff.py compare --open

# 5. Re-run perf benchmark with delta table & regression gates
powershell -ExecutionPolicy Bypass -File tools\audit_perf.ps1 `
  -CompareBaseline tools\audit_shots\perf_audit\baseline.json `
  -MaxDrawCalls 900 -MinFps 55
```

**Why this loop works:**
- `tools/capture_audit.ps1 -Group openworld|ghent|core|rage` replaces typing long comma-separated shot IDs, logs/surfaces `SCRIPT ERROR` & `VISUAL_AUDIT_FAIL`, and reports elapsed wall time.
- `tools/ab_visual_diff.py` computes objective metrics (`MAD`, `% changed`, `ΔLuma`, `ΔContrast`, `ΔSat`), generates 4× diff heatmaps, and builds an interactive split-curtain HTML viewer (`Space` flip, `D` heatmap, drag wipe) so neither you nor an agent has to squint at two separate tabs.
- `tools/audit_perf.ps1` catches draw-call bloat, shadow-caster explosions, material duplication, and borderland streaming hitches (`p95`/`max` frame ms) in one command.

### 1.2 Multi-Worktree & Parallel-Agent Ergonomics
- **Zero-Friction Worktree Bootstrapping (`tools/resolve_godot.ps1`):** All PowerShell tools (`smoke_test.ps1`, `capture_audit.ps1`, `audit_perf.ps1`, `audit_world.ps1`, `audit_canals.ps1`) automatically locate `tools\godot\Godot_v4.3-stable_win64.exe` from `$env:WOTB_GODOT_EXE`, the local repo, or the parent git worktree (`git rev-parse --git-common-dir`), and auto-initialize `.godot\global_script_class_cache.cfg` via `--headless --import` on first run.
- **File-Lane Separation:** Keep `Main.gd` untouched for new audits/tools (route CLI runners through `scripts/tools/*`), keep `scripts/hd2d/*` split by concern (lighting/shaders vs. batching/host vs. models/props vs. convoys/wildlife), and run `python tools/gen_code_map.py` whenever adding or moving scripts so agents never waste context scanning the tree.
- **Avoid Bulk PNG Token Burn:** Use `tools/audit_world.ps1` and `tools/audit_canals.ps1` programmatic `.txt`/`.json` reports for AI triage and `index.html` Rapid Review galleries (`→` Good, `←` Bad, `Copy Bad Report`) for human visual sweeps.

### 1.3 Fast Asset & Normal-Map Pipeline
- **Incremental Normal Forge:** Use `tools/hd2d_normal_forge.py` with incremental/filtered flags instead of rebaking all 31 surfaces + 300+ sprite normals every time:
  ```powershell
  # Only rebake sprites newer than their normal map
  python tools\hd2d_normal_forge.py --incremental --normals-only

  # Rebake a single newly edited surface texture + normal map
  python tools\hd2d_normal_forge.py --textures-only --filter cliff_rock_strata
  ```
- **Modular Kits First:** Prefer `kit_buildings.py`, `kit_npcs.py`, `kit_boy_carry.py` (`PlayerBoy.CARRY_PROPS`), and the live browser Creator Studio (`run_creator_studio.bat` → `tools/creator_server.py` on `127.0.0.1:8765`) for rapid sprite/dialogue/map edits without restarting Godot.

---

## 2. GL Compatibility Performance Budgets (`tools/audit_perf.ps1`)

Measured on `1280×720` GL Compatibility with VSync OFF (baseline dev GPU: Intel UHD integrated graphics; Bruges City started at `1350 draws / 62.4 FPS`, Louvain at `999 draws / 59.3 FPS`, Brabant Fens at `793 draws / 58.7 FPS`):

| Metric | Target Budget (Ground) | Target Budget (Flight / Ghent) | Why It Matters on GL Compatibility |
| :--- | :---: | :---: | :--- |
| **Draw Calls** | `< 550` | `< 850` | OpenGL 3.3 driver CPU overhead scales linearly with draw calls; >1000 draws caps integrated GPUs below 60 FPS. |
| **Shadow-Casting Meshes** | `< 140` | `< 220` | Every shadow-casting mesh is submitted **twice** (directional shadow pass + main pass). |
| **Unique Materials** | `< 35` | `< 45` | Duplicate `StandardMaterial3D.new()` calls break batching and force shader/uniform rebinds. |
| **Avg Frame Time** | `< 11.5 ms` (`>= 85 FPS`) | `< 14.5 ms` (`>= 68 FPS`) | Leaves headroom above 16.6 ms for VSync-locked 60 FPS on lower-end laptops. |
| **P95 / Max Spike (`stream_traverse`)** | `p95 < 15 ms` | `max < 24 ms` | Crossing borderland seams (Ghent → C6 → Brabant) must not cause visible frame stutters. |
| **Active `OmniLight3D`s** | `<= 6` | `<= 6` | Matches `HD2DWorldHost.MAX_POOLED_LIGHTS`; GL Compatibility forward lighting degrades rapidly with overlapping lights. |

---

## 3. High-Leverage Optimization Ideas (Godot 4.3 GL Compatibility)

Ordered by **impact-to-effort ratio**:

1. **Aggressive Shadow-Caster Pruning (`HD2DMeshBatcher`, `HD2DRegionHost`, `HD2DFoliageScatter`)**
   - Set `cast_shadow = SHADOW_CASTING_SETTING_OFF` on ground/terrain slabs, cobble decals, water planes, shore skirts, grass tufts, reed cards, fences, small crates, and any Ring 1/2 distant region chunks.
   - Keep directional shadow casting strictly on major buildings, walls, tall trees, cliffs, bridges, the Boy, the Golden Dragon, carts, and ships. Expect an immediate **25–45% draw-call drop**.
2. **Material Pooling + Static Chunk Merging (`HD2DMeshBatcher`, `HD2DStageBuilder`)**
   - Never call `StandardMaterial3D.new()` inside prop or building loops. Pool materials by canonical key `(surface_id, tint_bucket, alpha_mode, roughness)` in `HD2DStageBuilder`.
   - Run spatial chunk batching (`HD2DMeshBatcher`) over static buildings, curbs, walls, stairs, and terrace walls per `~24m × 24m` cell so each city district renders in ~15–25 merged `ArrayMesh` draw calls instead of 400+ boxes.
3. **`MultiMeshInstance3D` for Repeated Diorama Elements**
   - Convert trees, grass/reed clusters, lamp posts, market stalls, bollards, barrels, and cliff boulders to `MultiMeshInstance3D` (1 draw call per mesh type per region chunk instead of 1 per node).
   - Use `instance_custom_data` or `instance_color` in a lean vertex/fragment shader for per-instance wind phase, hue shift, and sway amplitude.
4. **Time-Sliced Ring 1/2 Mounts & Dormant 2D Canvas (`WorldStreamManager`, `HD2DWorldHost`)**
   - In `WorldStreamManager`, split region mounting into stages across frames (`instantiate 2D` → `build static 3D chunk` → `attach foliage/props` → `activate`) with a `<= 4 ms/frame` build budget to flatten `stream_traverse` `max_ms` spikes.
   - Ensure 2D `RegionBase` `_draw()` and 2D light updates stay skipped/throttled when `GameState.hd2d_mode_enabled == true`.
5. **Visibility Ranges & Tiered Update Frequencies**
   - Set `visibility_range_end` (`45–75m`) on small props, market clutter, and ground tufts; `90–140m` on medium trees/fences; `0` (always visible within camera `far`) on landmark towers and terrain.
   - Throttle non-hero per-frame updates (`HD2DWaterWildlife`, `HD2DRoadConvoys`, distant `HD2DLivingAtmosphere`, `HD2DWeatherArchitecture`) to `10–15 Hz` or distance-gate them beyond `45m` from the camera.
6. **C++20 `wotb_rage` Spatial Offload (Next Wave)**
   - The native `libwotb_rage` GDExtension is already compiled and active in open-world mode. Offloading dense open-world spatial queries (e.g., 6-slot nearest-lantern light selection, convoy/NPC proximity buckets, foliage/prop frustum distance sets) to C++ eliminates GDScript per-frame iteration overhead as world density scales up.

---

## 4. High-Leverage HD-2D Visual Leap Ideas (GL Compatibility Safe)

Targeted specifically at the visual gaps seen in baseline audits (`ow_02`, `ow_05`, `ow_07`) while staying cheap on OpenGL 3.3:

1. **Eliminate Terrain Moiré & Add Macro Variation (`HD2DTerrainSplat.gd`)**
   - Enable mipmaps + anisotropic filtering (or world-space low-frequency noise modulation + distance detail fade) on grass/cobble splats so high-frequency pixel patterns never alias into concentric moiré rings at oblique camera angles.
   - Blend subtle macro moisture/meadow tint noise (`scale ~18–35m`) over terrain splats so large fields and town plazas break up organically instead of reading as flat wallpaper.
2. **Vertex-Baked Ambient Occlusion in `HD2DMeshBatcher` & `HD2DTerraceMeshBuilder`**
   - Darken lower vertex colors (`0.68–0.78×` warm-umber shadow tint) at building foundations, cliff-foot bases, stair risers, and under roof eaves during mesh build.
   - **Cost:** `0` extra draw calls, `0` extra shader texture taps, massive Octopath-style grounding and silhouette pop!
3. **Octopath Warm-Key / Cool-Shadow Color Script (`HD2DStageBuilder`, `HD2DLivingAtmosphere`)**
   - Pair warm directional sunlight (`#FFE4B8` midday → `#FFAE68` golden hour) with cool slate-blue ambient sky fill (`#6E86A8`) so shadow sides never look muddy grey.
   - Add gentle height-aware aerial perspective fog tinted to the horizon sky color, plus warm amber `OmniLight3D` pools around tavern doors, canal bridges, smithies, and campfires at dusk/night.
   - Snap directional shadow frustum / camera movement cleanly and keep directional shadow distance tight (`95–130m` on ground) so shadow texels stay crisp instead of shimmering.
4. **World-Meter Texel Density & Bespoke Material Grammar**
   - Enforce consistent real-world UV scaling (`uv = pos_m * density`, never stretching 1×1 UVs across a 12m wall or cliff) across buildings, bridges, cliffs, and quays.
   - Replace generic brown/grey slabs with distinct palette-locked materials: stratified limestone cliff rock, mossy quay masonry, Flemish red brick, timber-framed lime plaster, clay pantiles, slate shingles, and weathered oak planks.
5. **Shoreline Foam & Waterfall Framing**
   - Render a thin animated foam/wet-bank rim where terrain elevation crosses `water_y` (`abs(y - water_y) < 0.14m`), and frame every waterfall drop (`C6`, Old Heverlee, Meuse Gorge) with flanking rock clusters, recessed dark grotto backing, and billowing splash mist sprites.

---

## 5. Open-World Scale & Handcrafted Exploration Ideas

1. **Turn Borderland Connectors (`C1..C9`) Into Memorable Micro-Biomes**
   - Treat every connector road as a deliberate transition zone with regional cues: carved timber/stone wayboards (`Port of Bruges ← | → Ghent`), roadside shrines, toll bars, broken wagon wheels, sheep/cattle pastures, birch/willow copses, and stepped boulder retaining walls hiding terrace seams.
2. **Silhouette-First HLOD Landmarks (`BorderlandConnectorLayer` / `hlod_root`)**
   - Instead of blocky monoliths, give each unmounted Ring 2 region a low-poly/billboarded iconic skyline silhouette (Bruges Belfry, Ghent Three Towers, Sanctuary cliff keep, Louvain St. Peter's spire, Meuse manor ridge) so players navigate organically by horizon landmarks—zero mini-map dependency.
3. **Living Regional Rhythm (`WorldClockWeather` + Convoys + Barges)**
   - Synchronize `HD2DRoadConvoys`, `HD2DRiverBarge`, `HD2DWaterWildlife`, and `HD2DWeatherArchitecture` to time of day and rain: morning fish barges on the Bruges–Ghent canal, market awnings & shutter bangs when rain hits, chimney smoke & hearth glow at dusk, and lantern-bearing travelers on the highroads at night.
4. **Emergent Sandbox Hotspots Along Travel Corridors**
   - Place physical TOTK/GTA sandbox toys directly along borderland roads and river piers (explosive pitch casks near toll gates, tethered cargo pulleys on canal bridges, stray livestock near farm dikes, Inquisitor tax carts rolling along C6/C7) so crossing between regions constantly sparks spontaneous dragon/rope/fire chaos.
