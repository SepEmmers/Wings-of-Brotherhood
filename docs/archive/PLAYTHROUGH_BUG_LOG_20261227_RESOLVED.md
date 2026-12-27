# Playthrough Bug & Frametime Log

Generated automatically by **Debug Playthrough Mode** (`[F10]` Report Bug / `[F2]` Quick Pin).
Each entry includes exact teleport coordinates, collider under crosshair, active systems, performance snapshot, and screenshot.

---
## [MINOR] Bug #1 — Other (`2026-12-27 22:56:34`)

- **Note:** When i went here trough the F1 menu it froze for 17 seconds
- **Screenshot:** [bug_001_other.png](../tools/debug_playthrough/session_20261227_225457/bug_001_other.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_225457/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(336.00, 1.55, 14.00)` | Cam=`(332.80, 3.00, 16.30)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`SeamlessWorldRoot/District_brabant_fens/@RigidBody3D@2927 [SeamlessOverworld3D.gd] (10.6m, layer=1)` | Floor=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`14` `{"0":12,"5":2}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `34.7 FPS` (`28.8ms`, 1% low `20.0`, peak5s `51.6ms`) | proc=`108.7ms` phys=`7.2ms` gpu/wait=`0.0ms` | draw=`2525` nodes=`6588` orphans=`0` spikes=`152`
- **Last Spike:** `28.8ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `@RigidBody3D@2931(6.0m,) | @RigidBody3D@2925(7.1m,) | @RigidBody3D@2927(7.1m,) | @RigidBody3D@2929(7.2m,) | @RigidBody3D@2959(7.8m,)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  ```

---
## [MINOR] Bug #2 — Controls/Cam (`2026-12-27 22:57:26`)

- **Note:** Clicking Z to move forward also cycles knots, i would recomend a radial menu for knots
- **Screenshot:** [bug_002_controls_cam.png](../tools/debug_playthrough/session_20261227_225457/bug_002_controls_cam.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_225457/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(339.45, 1.55, 9.35)` | Cam=`(337.70, 4.55, 12.50)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (7.3m, layer=1)` | Floor=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`14` `{"0":14}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `21.6 FPS` (`46.3ms`, 1% low `16.4`, peak5s `61.6ms`) | proc=`206.7ms` phys=`5.6ms` gpu/wait=`0.0ms` | draw=`2527` nodes=`6588` orphans=`0` spikes=`235`
- **Last Spike:** `46.3ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `@RigidBody3D@2931(1.5m,) | @RigidBody3D@2929(2.4m,) | @RigidBody3D@2925(3.6m,) | @RigidBody3D@2927(3.7m,) | Quartermaster Vos[0](6.2m,Village3DNpcAI.gd) | Watchman Dirck[0](6.8m,Village3DNpcAI.gd)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  ```

---
## [MINOR] Bug #3 — Collision/Clip (`2026-12-27 22:59:08`)

- **Note:** CAnt go up this small height increase to the bridge without jumping
- **Screenshot:** [bug_003_collision_clip.png](../tools/debug_playthrough/session_20261227_225457/bug_003_collision_clip.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_225457/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(333.45, 1.20, 5.00)` | Cam=`(336.85, 4.10, 3.65)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`HeroSetpieces/Hero_StoneArchBridge/BridgeDeckWalkCol (5.6m, layer=1)` | Floor=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (dy=0.00m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`16` `{"0":14,"5":2}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `19.2 FPS` (`52.0ms`, 1% low `9.3`, peak5s `69.3ms`) | proc=`464.2ms` phys=`4.0ms` gpu/wait=`0.0ms` | draw=`3103` nodes=`6625` orphans=`0` spikes=`425`
- **Last Spike:** `52.0ms` (SEVERE) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Watchman Dirck[0](1.0m,Village3DNpcAI.gd) | Quartermaster Vos[0](3.0m,Village3DNpcAI.gd)`
- **Recent Godot Errors (from live log):**
  ```text
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  ```

---
## [MINOR] Bug #4 — Collision/Clip (`2026-12-27 23:00:48`)

- **Note:** Thecollision of the brdige doesnt follow the bridge at all
- **Screenshot:** [bug_004_collision_clip.png](../tools/debug_playthrough/session_20261227_225457/bug_004_collision_clip.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_225457/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(326.90, 1.95, 6.10)` | Cam=`(327.25, 3.65, 0.80)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`true`
- **Raycasts:** Look=`HeroSetpieces/Hero_StoneArchBridge/BridgeDeckWalkCol (4.7m, layer=1)` | Floor=`HeroSetpieces/Hero_StoneArchBridge/BridgeDeckWalkCol (dy=0.00m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`16` `{"0":14,"3":1,"4":1}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `24.6 FPS` (`40.6ms`, 1% low `13.6`, peak5s `73.5ms`) | proc=`415.8ms` phys=`2.6ms` gpu/wait=`0.0ms` | draw=`2010` nodes=`6625` orphans=`0` spikes=`577`
- **Last Spike:** `40.6ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Watchman Dirck[3](6.6m,Village3DNpcAI.gd) | Quartermaster Vos[4](6.8m,Village3DNpcAI.gd)`
- **Recent Godot Errors (from live log):**
  ```text
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  USER ERROR: JSON structure is too deep. Bailing.  (at: _stringify (core/io/json.cpp:54))
  ```

---
## [MAJOR] Bug #1 — Collision/Clip (`2026-12-27 23:10:20`)

- **Note:** It seems hitboxes dont show collisoin, the bug here is the boy floating above the bridge
- **Screenshot:** [bug_001_collision_clip.png](../tools/debug_playthrough/session_20261227_230805/bug_001_collision_clip.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(326.65, 1.95, 6.35)` | Cam=`(327.20, 2.60, 2.55)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`none` | Floor=`HeroSetpieces/Hero_StoneArchBridge/BridgeDeckWalkCol (dy=0.00m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`15` `{"0":15}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `20.0 FPS` (`50.0ms`, 1% low `17.7`, peak5s `62.3ms`) | proc=`42.7ms` phys=`9.0ms` gpu/wait=`0.0ms` | draw=`1562` nodes=`6603` orphans=`0` spikes=`60`
- **Last Spike:** `51.4ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Watchman Dirck[0](6.8m,Village3DNpcAI.gd) | Quartermaster Vos[0](7.0m,Village3DNpcAI.gd)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  ```

---
## [MAJOR] Bug #2 — Quick Flag (`2026-12-27 23:10:59`)

- **Note:** Quick-pinned issue during playthrough
- **Screenshot:** [bug_002_quick_flag.png](../tools/debug_playthrough/session_20261227_230805/bug_002_quick_flag.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(310.65, 1.95, 3.90)` | Cam=`(308.65, 4.00, 0.60)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (35.1m, layer=1)` | Floor=`HeroSetpieces/Hero_StoneArchBridge/BridgeDeckWalkCol (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`15` `{"0":13,"5":2}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `30.9 FPS` (`32.4ms`, 1% low `15.2`, peak5s `87.6ms`) | proc=`25.7ms` phys=`9.7ms` gpu/wait=`0.0ms` | draw=`1896` nodes=`6603` orphans=`0` spikes=`135`
- **Last Spike:** `45.4ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  ```

---
## [POLISH] Bug #3 — Frametime Spike (`2026-12-27 23:12:24`)

- **Note:** NO smooth transition from road to bridg, also lamp in the middle of the road, add a check to an automated test to check if lamp positions are realistic
- **Screenshot:** [bug_003_frametime_spike.png](../tools/debug_playthrough/session_20261227_230805/bug_003_frametime_spike.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(308.65, 0.60, 4.25)` | Cam=`(307.25, 2.80, 0.65)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`HeroSetpieces/Hero_StoneArchBridge/@StaticBody3D@1695 (8.3m, layer=1)` | Floor=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`14` `{"0":12,"5":2}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `30.7 FPS` (`32.5ms`, 1% low `24.8`, peak5s `40.6ms`) | proc=`25.9ms` phys=`8.7ms` gpu/wait=`0.0ms` | draw=`1770` nodes=`6588` orphans=`0` spikes=`179`
- **Last Spike:** `40.6ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  ```

---
## [MAJOR] Bug #4 — Collision/Clip (`2026-12-27 23:13:05`)

- **Note:** Floating bridge
- **Screenshot:** [bug_004_collision_clip.png](../tools/debug_playthrough/session_20261227_230805/bug_004_collision_clip.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(284.90, 0.95, 13.05)` | Cam=`(288.15, 3.60, 14.85)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (15.5m, layer=1)` | Floor=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (dy=0.00m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`14` `{"0":12,"5":2}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `25.9 FPS` (`38.6ms`, 1% low `14.9`, peak5s `85.2ms`) | proc=`40.9ms` phys=`8.7ms` gpu/wait=`0.0ms` | draw=`2834` nodes=`6588` orphans=`0` spikes=`223`
- **Last Spike:** `42.1ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  ```

---
## [MINOR] Bug #5 — Visual/Z-Fight (`2026-12-27 23:13:53`)

- **Note:** It might be difficult to see but all trees seem to be inside out
- **Screenshot:** [bug_005_visual_z_fight.png](../tools/debug_playthrough/session_20261227_230805/bug_005_visual_z_fight.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(269.10, 0.95, 3.35)` | Cam=`(265.35, 3.15, 2.30)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (17.7m, layer=1)` | Floor=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (dy=0.00m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`14` `{"0":12,"5":2}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `24.3 FPS` (`41.2ms`, 1% low `14.3`, peak5s `77.8ms`) | proc=`43.7ms` phys=`8.8ms` gpu/wait=`0.0ms` | draw=`2576` nodes=`6588` orphans=`0` spikes=`257`
- **Last Spike:** `47.5ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  ```

---
## [MINOR] Bug #6 — Collision/Clip (`2026-12-27 23:14:55`)

- **Note:** I have to jump to climb stairs
- **Screenshot:** [bug_006_collision_clip.png](../tools/debug_playthrough/session_20261227_230805/bug_006_collision_clip.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(251.15, 0.95, -19.95)` | Cam=`(253.55, 3.90, -17.20)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`LayoutRoot/Home_TimberBarn/farm_timber_barn_proxy (5.1m, layer=1)` | Floor=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (dy=0.00m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`16` `{"0":15,"10":1}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `30.0 FPS` (`33.3ms`, 1% low `18.1`, peak5s `65.5ms`) | proc=`37.6ms` phys=`9.0ms` gpu/wait=`0.0ms` | draw=`2272` nodes=`6618` orphans=`0` spikes=`351`
- **Last Spike:** `45.6ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  ```

---
## [BLOCKER] Bug #7 — Collision/Clip (`2026-12-27 23:15:41`)

- **Note:** I clipped trough a wall/house just by walking innto it and got stuck
- **Screenshot:** [bug_007_collision_clip.png](../tools/debug_playthrough/session_20261227_230805/bug_007_collision_clip.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(250.75, 1.40, -21.35)` | Cam=`(254.05, 4.40, -22.85)`
- **Player State:** `GROUND` | on_floor=`false` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`LayoutRoot/Home_TimberBarn/farm_timber_barn_proxy (7.5m, layer=1)` | Floor=`LayoutRoot/Home_TimberBarn/farm_timber_barn_proxy (dy=0.03m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`16` `{"0":16}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `33.7 FPS` (`29.7ms`, 1% low `20.3`, peak5s `73.2ms`) | proc=`40.5ms` phys=`8.6ms` gpu/wait=`0.0ms` | draw=`2256` nodes=`6618` orphans=`0` spikes=`374`
- **Last Spike:** `44.5ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  ```

---
## [MINOR] Bug #8 — Visual/Z-Fight (`2026-12-27 23:17:17`)

- **Note:** The house has holes and mipslaced parts
- **Screenshot:** [bug_008_visual_z_fight.png](../tools/debug_playthrough/session_20261227_230805/bug_008_visual_z_fight.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(232.50, 0.95, 17.90)` | Cam=`(230.00, 3.95, 18.45)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`true`
- **Raycasts:** Look=`LayoutRoot/Home_Longhouse/farm_longhouse_proxy (8.5m, layer=1)` | Floor=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (dy=0.00m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`14` `{"0":14}` | Heat=`0.00` | Props=`67` | Sys=`{}`
- **Perf:** `26.4 FPS` (`37.9ms`, 1% low `11.0`, peak5s `104.6ms`) | proc=`63.5ms` phys=`13.4ms` gpu/wait=`0.0ms` | draw=`2592` nodes=`9868` orphans=`0` spikes=`529`
- **Last Spike:** `65.9ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  ```

---
## [MINOR] Bug #9 — Collision/Clip (`2026-12-27 23:18:24`)

- **Note:** Clip trough stairs, no collision
- **Screenshot:** [bug_009_collision_clip.png](../tools/debug_playthrough/session_20261227_230805/bug_009_collision_clip.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(236.65, 1.40, 36.85)` | Cam=`(239.65, 4.40, 38.80)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`LayoutRoot/Home_Granary/farm_granary_proxy (4.5m, layer=1)` | Floor=`LayoutRoot/Home_Granary/SupplementalColliders (dy=0.00m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`16` `{"0":16}` | Heat=`0.00` | Props=`67` | Sys=`{}`
- **Perf:** `23.7 FPS` (`42.3ms`, 1% low `11.4`, peak5s `123.8ms`) | proc=`39.4ms` phys=`13.4ms` gpu/wait=`0.0ms` | draw=`3378` nodes=`9905` orphans=`0` spikes=`617`
- **Last Spike:** `48.2ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  ```

---
## [BLOCKER] Bug #10 — Other (`2026-12-27 23:19:20`)

- **Note:** I have no idea what happend, i suddenly tellported here
- **Screenshot:** [bug_010_other.png](../tools/debug_playthrough/session_20261227_230805/bug_010_other.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`ghent_city` district=`ghent_city` script=`SeamlessOverworld3D.gd` | Player=`(-214.35, 0.85, 42.65)` | Cam=`(-217.65, 4.15, 43.55)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`GhentHeroSetpieces/KorenleiFerryBarge/DeckFloor (7.7m, layer=1)` | Floor=`GhentHeroSetpieces/QuayEmbankmentWalls/BargeLandingDeck (dy=0.00m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`12` `{"0":12}` | Heat=`0.25` | Props=`24` | Sys=`{}`
- **Perf:** `27.5 FPS` (`36.4ms`, 1% low `18.0`, peak5s `60.6ms`) | proc=`43.2ms` phys=`7.5ms` gpu/wait=`0.0ms` | draw=`2094` nodes=`5797` orphans=`0` spikes=`680`
- **Last Spike:** `43.9ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Boatman Klaas[0](3.9m,Village3DNpcAI.gd)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [MINOR] Bug #11 — Other (`2026-12-27 23:21:15`)

- **Note:** I sit way to high on the horse and the horse cant jump
- **Screenshot:** [bug_011_other.png](../tools/debug_playthrough/session_20261227_230805/bug_011_other.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(333.55, 2.95, 6.30)` | Cam=`(331.75, 4.80, 9.00)`
- **Player State:** `RIDING` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`true`
- **Raycasts:** Look=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (9.1m, layer=1)` | Floor=`Main/SeamlessOverworld3D/FlemishWarhorseMount (dy=-0.21m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`14` `{"0":12,"5":2}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `23.7 FPS` (`42.3ms`, 1% low `17.6`, peak5s `55.5ms`) | proc=`46.7ms` phys=`7.0ms` gpu/wait=`0.0ms` | draw=`2454` nodes=`6629` orphans=`0` spikes=`835`
- **Last Spike:** `40.8ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Baker Pieter[0](2.0m,Village3DNpcAI.gd)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [MINOR] Bug #12 — Stuck/Fall (`2026-12-27 23:25:33`)

- **Note:** Stuck in this random wooden planking
- **Screenshot:** [bug_012_stuck_fall.png](../tools/debug_playthrough/session_20261227_230805/bug_012_stuck_fall.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(418.35, 9.60, 96.85)` | Cam=`(417.55, 12.35, 93.25)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`LayoutRoot/Ridge_ParishChurch/SupplementalColliders (2.5m, layer=1)` | Floor=`Terrain/BrabantTerrainVisual/BrabantTerrainVisual_col (dy=0.00m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`14` `{"0":12,"5":2}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `25.7 FPS` (`38.9ms`, 1% low `13.8`, peak5s `255.4ms`) | proc=`38.7ms` phys=`10.3ms` gpu/wait=`0.0ms` | draw=`1294` nodes=`6628` orphans=`0` spikes=`1184`
- **Last Spike:** `44.9ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [MINOR] Bug #13 — Collision/Clip (`2026-12-27 23:27:05`)

- **Note:** Invisible wall here for drone camera
- **Screenshot:** [bug_013_collision_clip.png](../tools/debug_playthrough/session_20261227_230805/bug_013_collision_clip.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(427.25, 10.30, 100.45)` | Cam=`(371.05, 14.45, 81.90)`
- **Player State:** `GROUND` | on_floor=`false` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`true`
- **Raycasts:** Look=`none` | Floor=`LayoutRoot/Ridge_ParishChurch/parish_church_proxy (dy=0.06m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`16` `{"0":16}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `14.4 FPS` (`69.3ms`, 1% low `14.0`, peak5s `82.9ms`) | proc=`44.3ms` phys=`9.8ms` gpu/wait=`15.2ms` | draw=`1540` nodes=`6657` orphans=`0` spikes=`1371`
- **Last Spike:** `57.1ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [MINOR] Bug #14 — Collision/Clip (`2026-12-27 23:27:35`)

- **Note:** Clipped into the church
- **Screenshot:** [bug_014_collision_clip.png](../tools/debug_playthrough/session_20261227_230805/bug_014_collision_clip.png)
- **Session Logs:** `tools/debug_playthrough/session_20261227_230805/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`brabant_fens` district=`brabant_fens` script=`SeamlessOverworld3D.gd` | Player=`(427.25, 10.30, 100.45)` | Cam=`(425.90, 14.00, 103.35)`
- **Player State:** `GROUND` | on_floor=`false` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`LayoutRoot/Ridge_ParishChurch/SupplementalColliders (0.3m, layer=1)` | Floor=`LayoutRoot/Ridge_ParishChurch/parish_church_proxy (dy=0.06m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S-1/?` | NPCs=`16` `{"0":14,"5":2}` | Heat=`0.00` | Props=`43` | Sys=`{}`
- **Perf:** `24.3 FPS` (`41.1ms`, 1% low `15.5`, peak5s `71.1ms`) | proc=`40.4ms` phys=`10.4ms` gpu/wait=`0.0ms` | draw=`1455` nodes=`6657` orphans=`0` spikes=`1398`
- **Last Spike:** `46.3ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

