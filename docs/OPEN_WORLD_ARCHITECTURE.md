# Wings of the Brotherhood — Seamless Open-World Architecture

> **Status:** Active Core Architecture (Godot 4.3 GL Compatibility + HD-2D 3D SubViewport + C++20 `RageEngineCore` GDExtension)  
> **Primary Modules:** `scripts/world/WorldAtlasData.gd`, `scripts/world/BorderlandConnectorLayer.gd`, `scripts/hd2d/HD2DWorldHost.gd`, `scripts/regions/RegionBase.gd`, `src/rage/rage_world_brain.*`

---

## 1. Unified Global Coordinate Space

All 10 overworld regions across **Flanders → Ghent → Brabant → Louvain → Old Heverlee → Meuse Crossroads** occupy one continuous, zero-overlap global 2D coordinate space (`WorldAtlasData.gd`), mapped 1:1 into a single persistent HD-2D 3D world (`HD2DWorldHost.gd`):

- **Canonical HD-2D Scale:** `CANONICAL_PX_PER_M = 36.0` (already native to 7/10 overworld builders; `bruges`, `outskirts`, and `brabant_fens` mount with uniform scale factor `px_per_m / 36.0` until standardized).
- **Centered 3D Origin:** `GLOBAL_3D_ORIGIN_2D = Vector2(9835.0, 3906.0)` keeps all 3D world coordinates within `±310 m` (active) and `±365 m` (future Book II expansion).
- **Float32 Precision Proof:** At `~722 m` max span in Godot 4.3 GL Compatibility (GLES3), IEEE-754 float32 ULP is `≤ 0.061 mm` (`0.0022 px`) — **single global coordinate space, zero floating-origin rebasing required**.
- **Active Playable Extent:** `19,670 × 7,812 px` (`546.4 m × 217.0 m`).  
- **With Non-Void Flight Skirts:** `22,550 × 10,692 px` (`626.4 m × 297.0 m`).

### Overworld Region Atlas Table (Tier 1 — Streamed Cells)

| Region ID | Display Name | Size (px) | Global Origin `(x, y)` | Scale Factor (`px/m ÷ 36`) |
| :--- | :--- | :---: | :---: | :---: |
| `bruges_city` | Walled City of Bruges | `2880 × 2160` | `(0, 0)` | `1.000` |
| `bruges` | Port of Bruges | `1600 × 1040` | `(720, 2520)` | `1.333` (`48→36`) |
| `outskirts` | Bruges Coastal Outskirts | `2400 × 1140` | `(2880, 744)` | `1.333` (`48→36`) |
| `sanctuary` | Brotherhood Sanctuary | `1800 × 1140` | `(5280, 744)` | `1.000` |
| `wilds` | Whispering Pines | `2880 × 2160` | `(7920, 0)` | `1.000` |
| `ghent_city` | Grand Metropolis of Ghent | `5760 × 4320` | `(5040, 2880)` | `1.000` |
| `brabant_fens` | Brabant Reed-Fens & Farm | `2160 × 1440` | `(11520, 3750)` | `0.889` (`32→36`) |
| `louvain` | Louvain (Dijle City) | `2100 × 2100` | `(14400, 3420)` | `1.000` |
| `old_heverlee` | Old Heverlee Woods | `2200 × 1500` | `(14350, 5880)` | `1.000` |
| `meuse_crossroads` | Meuse Crossroads | `2400 × 1600` | `(17270, 6212)` | `1.000` |

---

## 2. Borderland Connectors (`C1..C9`), Horizon Skirts & HLOD

Owned by `BorderlandConnectorLayer.gd`:
- **Flush Edge-to-Edge Seams:** `bruges_city ↔ outskirts` (`ΔY = 0 px`) and `outskirts ↔ sanctuary` (`ΔY = 2 px`).
- **Straight 0-Offset Highway Strips:** `C1` Bruges South Moat Causeway (`360 px`), `C6` Scheldt–Dijle Marsh Causeway (`720 px`), `C7` Dijle Approach Dike Bridge (`720 px`), `C8` Naamsepoort Oak Trailhead (`360 px`), `C9` Hesbaye Woodland Highroad (`720 px`).
- **Curved / Gap-Filling Corridors:** `C2` Bruges SE Moat Towpath (routes Port NE Gate around Bruges's SE bastion to Outskirts SW), `C3` Bruges–Ghent Canal Causeway (links Flanders coast to Ghent's `Brugsepoort`, gated by a diegetic Book I toll-chain until Book II/free travel opens), `C4` Sanctuary–Pines Gorge Trail (`840 px`), and `C5` North Ghent Forest & Pines Spur.
- **Outer Horizon Skirts:** 4 procedural outer bands (North Sea/Zwin West & NW, Kempische Pines NE, Flemish Farmlands South, Hesbaye Hills East) ensure Stage 4 Dragon flight never exposes void edges.
- **Kingdom Horizon HLOD (`68 m .. 280 m`):** `<600`-tri distant silhouettes for **Bruges Belfry**, **Ghent Three Towers**, **Louvain Stadhuis**, and **Namur Cliff-Citadel**, plus `MultiMeshInstance3D` roadside trees (2 draw calls total for trunks + canopies).

---

## 3. Persistent `HD2DWorldHost` & 3-Ring Cell Streaming

- **Single Persistent 3D World:** `HD2DWorldHost` owns the **one** `CanvasLayer`, `SubViewport(own_world_3d=true)`, `Camera3D`, `WorldEnvironment`, `DirectionalLight3D` (dynamic shadow range `40 m` ground → `85 m` dragon flight), 6-slot `OmniLight3D` pool, and shared actor/FX rigs (`PlayerBoy`, `HD2DDragonRig`, `HD2DCombatRopeFX`, `RageHD2DRenderer`).
- **Chunk Mode (`HD2DRegionHost`):** Every existing `*HD2DStage.gd` mounts as a lightweight `chunk_root_3d` under `HD2DWorldHost.chunks_root` at `WorldAtlasData.get_chunk_root_3d_pos(rid)` with scale `get_chunk_scale_factor(rid)`, skipping duplicate viewports, cameras, lights, and actor rigs.
- **3-Ring Streaming with Hysteresis:**
  - **Ring 0 (Active Play):** Full simulation, `StaticBody2D` colliders enabled, `RageEngineCore` chunk mounted, 60 Hz nearby actor updates.
  - **Ring 1 (Preload / Visual Neighbor):** Mounted 3D chunk visible in horizon, physics colliders sleeping, 2–15 Hz throttled ambient ticks.
  - **Ring 2 (Hibernated / Unloaded):** `chunk_root_3d` & `RegionBase` unloaded cleanly (explicit `SubViewport` `UPDATE_DISABLED` + `2×2` resize before `queue_free()` to prevent GLES3 RID leaks); distant skyline stays visible via Kingdom HLOD silhouettes.

---

## 4. Godot 4.3 GL Compatibility & C++20 RAGE Optimizations

1. **Lazy 2D Ground Baking (`RegionBase.gd`):** Skip allocating massive 2D `SubViewport` FBOs (e.g., Ghent's `5760 × 4320` = `99.5 MB` VRAM) while HD-2D mode is active; bake on demand only when toggling `[H]` to 2D.
2. **GLES3 Draw-Call & Cache Hygiene (`HD2DStageBuilder.gd`, `HD2DMeshBatcher.gd`):**
   - Cap static mesh/material caches (quantized keys, max 512 entries); cache `make_glow_bulb()` and `make_god_ray_beam()`.
   - Convert horizon treelines, connector trees, and repeated props to `MultiMeshInstance3D`.
   - Skip `SurfaceTool.index()` on flat box-merged chunks and apply `visibility_range_end` on micro-detail geometry.
   - Maintain a hard 6-slot `OmniLight3D` pool (`positional_shadow_atlas_size = 0`) respecting GLES3's 8-lights-per-object limit.
3. **C++20 `RageEngineCore` Multi-Chunk & Bulk Sync (`src/rage/*`, `RageRuntimeBridge.gd`):**
   - Replace destructive single-region `begin_region()` wipes with idempotent `mount_region_chunk(rid, ox, oy, cols, water, bridges)` and `unmount_region_chunk(rid)` so player mounts, carts, and pursuing guards persist seamlessly across province borders.
   - Replace per-NPC GDExtension calls with single-call `sync_grounded_actors_bulk(PackedFloat32Array)` (stride-5 `[id, x, y, vx, vy]`) distance-culled within `1400 px`.
   - Cap active 2D `RegionBase` NPC physics shapes to NPCs within `240 px` of the player.

---

## 5. Region Tiers, Story Gates & Tooling Compatibility

- **Tier 1 (10 Overworld Cells):** Streamed in `WorldAtlasData` global space.
- **Tier 2 (5 Cutaway Interiors):** `house`, `hearth`, `louvain_catacombs`, `old_heverlee_shrine`, `ghent_interiors` — quick `0.18s` doorway fade; `HD2DWorldHost.set_overworld_visible(false)` pauses overworld rendering (`UPDATE_DISABLED`) without unloading chunks for instant return.
- **Tier 3 (5 Scripted / Special Instances):** `flight`, `anna_ch1_sanctuary`, `anna_ch1_raid`, `custom_dungeon`, `rage_proving_grounds` — modal standalone scenes returning cleanly to global overworld coordinates.
- **Diegetic Story Gates:** Physical `StaticBody2D` barriers (Ch. 1 Port customs bars, Book I `C3` Ghent toll-chain, Brabant Mill Sluice, Louvain Naamsepoort barricade, Old Heverlee shrine briars) gate progression naturally without loading walls.
- **`[M]` Map & `[F1]` Presets:** `[M]` tracks continuous global player position (interiors report `WorldAtlasData.get_interior_anchor_global`); all 40+ `[F1]` presets remain unchanged by translating local `spawn` through `WorldAtlasData.local_to_global(rid, spawn)`.
