# Playthrough Bug Log — Fixed Archive

Resolved playtest bugs moved out of `docs/PLAYTHROUGH_BUG_LOG.md` via `tools/bug_log.py archive`.

---
## [MAJOR] Bug #1 — Story (`2026-12-28 16:43:53`)

- **Note:** The game should start on the ship but i was directly placed on the shore
- **Fixed (2026-12-29 11:18):** Spawned player on De Zwaan deck and wired full Chapter 1 Port of Bruges [E] interactions in SeamlessOverworld3D | **Commit:** `46143d3`
- **Screenshot:** [bug_001_story.png](../tools/debug_playthrough/session_20261228_164308/bug_001_story.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_164308/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-571.15, 0.10, 4.15)` | Cam=`(-568.45, 2.85, 1.60)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`District_port_of_bruges/DeZwaanGangplank/GangplankRailS [SeamlessOverworld3D.gd] (5.9m, layer=1)` | Floor=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (dy=0.12m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`11` `{"0":11}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `23.2 FPS` (`43.1ms`, 1% low `22.8`, peak5s `45.2ms`) | proc=`38.3ms` phys=`4.5ms` gpu/wait=`0.3ms` | draw=`1421` nodes=`3459` orphans=`0` spikes=`8`
- **Last Spike:** `43.4ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Prop_Rope_Crate(5.1m,) | Dockhand Piet[0](5.3m,Village3DNpcAI.gd) | Prop_Salt-Herring_Crate(5.5m,) | Shipmaster Hendrik[0](5.9m,Village3DNpcAI.gd) | Prop_Dock_Crate(6.6m,) | Prop_Tar_Barrel(7.0m,)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ERROR: 46 RID allocations of type 'P12GodotShape3D' were leaked at exit.
  USER ERROR: 14 shaders of type SceneForwardClusteredShaderRD were never freed  (at: ~ShaderRD (servers/rendering/renderer_rd/shader_rd.cpp:845))
  ERROR: 125 RID allocations of type 'N10RendererRD11MeshStorage4MeshE' were leaked at exit.
  ERROR: 442 RID allocations of type 'N10RendererRD15MaterialStorage8MaterialE' were leaked at exit.
  ERROR: 14 RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit.
  ERROR: 690 RID allocations of type 'N10RendererRD14TextureStorage7TextureE' were leaked at exit.
  USER ERROR: 1378 resources still in use at exit (run with --verbose for details).  (at: clear (core/io/resource.cpp:604))
  ```

---
## [BLOCKER] Bug #15 — Story (`2026-12-28 20:37:47`)

- **Note:** I can simply just jump from the ship instead of doing the quest fix this by making you able to get off still ( i want no invisible walls in the game) but to have them call you back with the first line being something along the line s of "you might be young and able to get of without the plank but not this old body!" and "Dont forget to unload the box!" and Boy get back here!". Then if you dont lisyten and you go to far or stay a way for to long give a failed message like in gta when you skip your mission saying you went to far
- **Fixed (2026-12-29 11:18):** Zero-invisible-wall ship abandonment: Hendrik shouts 3 escalating call-backs and straying >25m or >14s triggers GTA-style Mission Failed with Retry From Deck | **Commit:** `a27c876`
- **Screenshot:** [bug_010_story.png](../tools/debug_playthrough/session_20261228_203408/bug_010_story.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-571.90, 0.10, 3.85)` | Cam=`(-569.75, 3.00, 6.75)`
- **World & State:** State=`GROUND` | Dragon=`S2/assist` | NPCs=`15` | Heat=`0.00`
- **Nearby (<8m):** `Prop_Salt-Herring_Crate(4.9m,) | Shipmaster Hendrik[0](5.1m,Village3DNpcAI.gd) | Prop_Rope_Crate(5.9m,) | Dockhand Piet[0](6.1m,Village3DNpcAI.gd) | Prop_Dock_Crate(6.6m,) | Prop_Tar_Barrel(7.7m,)`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [BLOCKER] Bug #18 — Stuck/Fall (`2026-12-28 20:46:44`)

- **Note:** After the "cutscene" the charchter is just stuck there with nothing to help even blinking out
- **Fixed (2026-12-29 11:18):** Fixed apply_beat() killing _sleep_active before stage 3 could clear ui.set_cinematic_mode(false), unfreezing player after sleep cutscene | **Commit:** `a27c876`
- **Screenshot:** [bug_013_stuck_fall.png](../tools/debug_playthrough/session_20261228_203408/bug_013_stuck_fall.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-536.80, 0.65, 16.00)` | Cam=`(-533.50, 2.80, 15.50)`
- **Raycasts:** Look=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (12.8m, layer=1)` | Floor=`District_port_of_bruges/Hero_WillemCottage/player_house_hero_proxy [SeamlessOverworld3D.gd] (dy=0.09m)`
- **World & State:** State=`GROUND` | Dragon=`S2/assist` | NPCs=`15` | Heat=`0.00`
- **Nearby (<8m):** `Uncle Willem[0](3.0m,Village3DNpcAI.gd) | Clara[0](3.1m,Village3DNpcAI.gd)`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [BLOCKER] Bug #20 — Story (`2026-12-28 20:58:05`)

- **Note:** After the cutscene of the abduction by anna didnt work just like the other one i went to B1 trough the menu and suddenly i have a dragon and it completly didnt follow the story? This is part of a bigger problem that needs to be fixed asap also when warping trough the game with F1 game states dont follow cleanly, for example when i go back to the intro from here i still have the dragon with me etc
- **Fixed (2026-12-29 11:18):** Fixed Brotherhood Ambush dialogue/checkpoint trigger, added set_dragon_awakened() to hide/silence dragon in Ch1, and reset GameState/cinematic/heat cleanly on F1 warps | **Commit:** `a27c876`
- **Screenshot:** [bug_015_story.png](../tools/debug_playthrough/session_20261228_203408/bug_015_story.png)
- **Location:** region=`brabant_fens` district=`brabant_fens` | Player=`(342.60, 1.55, 6.45)` | Cam=`(345.70, 3.65, 8.70)`
- **World & State:** State=`GROUND` | Dragon=`S2/assist` | NPCs=`14` | Heat=`0.00`
- **Nearby (<8m):** `@RigidBody3D@3927(3.5m,) | Baker Pieter[0](3.6m,Village3DNpcAI.gd) | Bailiff Vermeer[0](4.2m,Village3DNpcAI.gd) | @RigidBody3D@3929(4.3m,) | @RigidBody3D@3923(4.8m,) | @RigidBody3D@3925(4.8m,)`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [MINOR] Bug #7 — Dragon/Partner (`2026-12-28 16:51:46`)

- **Note:** Dragon showwing up in the hud ui, also it think the weird sound might be a dragon flapping wings (invisible?)
- **Fixed (2026-12-29 11:57):** Fixed GameState boot & reset_prologue dragon defaults (stage=0, active_companion_stage=0) and disabled dragon _process/_physics_process in Ch1 | **Commit:** `bf66933`
- **Screenshot:** [bug_007_dragon_partner.png](../tools/debug_playthrough/session_20261228_164308/bug_007_dragon_partner.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_164308/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-556.40, 0.00, -0.75)` | Cam=`(-552.50, 1.80, -0.25)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (18.0m, layer=1)` | Floor=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`11` `{"0":11}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `14.7 FPS` (`68.1ms`, 1% low `10.2`, peak5s `105.3ms`) | proc=`58.9ms` phys=`8.6ms` gpu/wait=`0.5ms` | draw=`2091` nodes=`3465` orphans=`0` spikes=`879`
- **Last Spike:** `75.8ms` (SEVERE) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Church Inquisitor[0](5.8m,Village3DNpcAI.gd) | Prop_Herring_Cask(8.0m,)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ERROR: 46 RID allocations of type 'P12GodotShape3D' were leaked at exit.
  USER ERROR: 14 shaders of type SceneForwardClusteredShaderRD were never freed  (at: ~ShaderRD (servers/rendering/renderer_rd/shader_rd.cpp:845))
  ERROR: 125 RID allocations of type 'N10RendererRD11MeshStorage4MeshE' were leaked at exit.
  ERROR: 442 RID allocations of type 'N10RendererRD15MaterialStorage8MaterialE' were leaked at exit.
  ERROR: 14 RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit.
  ERROR: 690 RID allocations of type 'N10RendererRD14TextureStorage7TextureE' were leaked at exit.
  USER ERROR: 1378 resources still in use at exit (run with --verbose for details).  (at: clear (core/io/resource.cpp:604))
  ```

---
## [MINOR] Bug #10 — Story (`2026-12-28 17:09:48`)

- **Note:** After "giving" the crate to master vos i still hold the crate
- **Fixed (2026-12-29 11:57):** Fixed Village3DPlayer carried_prop release helper and called it inside deliver_herring_crate() | **Commit:** `bf66933`
- **Screenshot:** [bug_001_story.png](../tools/debug_playthrough/session_20261228_170918/bug_001_story.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_170918/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-561.10, 0.00, -8.20)` | Cam=`(-560.80, 3.45, -4.85)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`none` | Floor=`AIRBORNE/NONE` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`15` `{"0":15}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `364.2 FPS` (`2.7ms`, 1% low `364.2`, peak5s `16.7ms`) | proc=`32.7ms` phys=`3.0ms` gpu/wait=`0.0ms` | draw=`1338` nodes=`3584` orphans=`0` spikes=`0`
- **Nearby (<8m):** `Prop_Salt-Herring_Crate(1.4m,) | Quartermaster Vos[0](2.9m,Village3DNpcAI.gd) | Church Watchman[0](6.2m,Village3DNpcAI.gd)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ERROR: 46 RID allocations of type 'P12GodotShape3D' were leaked at exit.
  USER ERROR: 14 shaders of type SceneForwardClusteredShaderRD were never freed  (at: ~ShaderRD (servers/rendering/renderer_rd/shader_rd.cpp:845))
  ERROR: 125 RID allocations of type 'N10RendererRD11MeshStorage4MeshE' were leaked at exit.
  ERROR: 442 RID allocations of type 'N10RendererRD15MaterialStorage8MaterialE' were leaked at exit.
  ERROR: 14 RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit.
  ERROR: 690 RID allocations of type 'N10RendererRD14TextureStorage7TextureE' were leaked at exit.
  USER ERROR: 1378 resources still in use at exit (run with --verbose for details).  (at: clear (core/io/resource.cpp:604))
  ```

---
## [MINOR] Bug #12 — Controls/Cam (`2026-12-28 17:11:59`)

- **Note:** When pressing space to go trough dialogue on the last press i also jump
- **Fixed (2026-12-29 11:57):** Added jump-suppress cooldown + _space_was_down sync on control re-enable so closing dialogue/modals with Space never triggers a jump | **Commit:** `bf66933`
- **Screenshot:** [bug_003_controls_cam.png](../tools/debug_playthrough/session_20261228_170918/bug_003_controls_cam.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_170918/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-551.80, 0.00, 0.20)` | Cam=`(-549.20, 3.35, -1.95)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (6.7m, layer=1)` | Floor=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`15` `{"0":13,"1":1,"2":1}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `26.7 FPS` (`37.4ms`, 1% low `21.4`, peak5s `49.1ms`) | proc=`35.1ms` phys=`3.0ms` gpu/wait=`0.0ms` | draw=`1724` nodes=`3584` orphans=`0` spikes=`103`
- **Last Spike:** `40.3ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Brotherhood Rider[0](1.2m,Village3DNpcAI.gd) | Captain Anna[2](2.4m,Village3DNpcAI.gd) | Church Inquisitor[0](2.9m,Village3DNpcAI.gd) | Brotherhood Rider[0](4.0m,Village3DNpcAI.gd) | Church Watchman[0](7.9m,Village3DNpcAI.gd)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ERROR: 46 RID allocations of type 'P12GodotShape3D' were leaked at exit.
  USER ERROR: 14 shaders of type SceneForwardClusteredShaderRD were never freed  (at: ~ShaderRD (servers/rendering/renderer_rd/shader_rd.cpp:845))
  ERROR: 125 RID allocations of type 'N10RendererRD11MeshStorage4MeshE' were leaked at exit.
  ERROR: 442 RID allocations of type 'N10RendererRD15MaterialStorage8MaterialE' were leaked at exit.
  ERROR: 14 RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit.
  ERROR: 690 RID allocations of type 'N10RendererRD14TextureStorage7TextureE' were leaked at exit.
  USER ERROR: 1378 resources still in use at exit (run with --verbose for details).  (at: clear (core/io/resource.cpp:604))
  ```

---
## [MAJOR] Bug #19 — UI (`2026-12-28 20:50:12`)

- **Note:** the F1 menu says im in chapter 2 B1 but im clearly not
- **Fixed (2026-12-29 11:57):** Replaced hardcoded brabant_3d/brabant_crossroads in PlaytestPresets.get_active_chapter_id/preset_id with dynamic region & quest step lookup | **Commit:** `bf66933`
- **Screenshot:** [bug_014_ui.png](../tools/debug_playthrough/session_20261228_203408/bug_014_ui.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-536.80, 0.65, 16.00)` | Cam=`(-533.50, 2.80, 15.50)`
- **Perf:** `23.6 FPS` (`42.3ms`, 1% low `22.3`, peak5s `46.9ms`) | proc=`33.3ms` phys=`5.4ms` | draw=`4915` nodes=`3591` spikes=`390` (`tools/debug_playthrough/session_20261228_203408/session_summary.md`)
- **Last Spike:** `40.2ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [MINOR] Bug #21 — UI (`2026-12-29 11:35:52`)

- **Note:** When the mision fails it should play a sound just like when you fail in gta5a different sound though) also the boy just keeps running here, also the ui is not centered at all
- **Fixed (2026-12-29 11:57):** Routed Mission Failed to centered FailureScreenPanel with defeat/horn stinger sound and Idle pose reset | **Commit:** `bf66933`
- **Screenshot:** [bug_021_ui.png](../tools/debug_playthrough/session_20261229_113448/bug_021_ui.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-552.80, 0.00, -7.20)` | Cam=`(-556.35, 2.05, -5.60)`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [MINOR] Bug #22 — Quest/Softlock (`2026-12-29 11:36:54`)

- **Note:** Pressing try agian on the fail screen spawns me here instead of on the ship.
- **Fixed (2026-12-29 11:57):** Fixed WorldAtlas3D default Bruges spawn to De Zwaan deck (-16.2, 0.85, 4.6) and wired FailureScreenPanel retry callback to deck | **Commit:** `bf66933`
- **Screenshot:** [bug_022_quest_softlock.png](../tools/debug_playthrough/session_20261229_113448/bug_022_quest_softlock.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-567.00, 0.00, 2.50)` | Cam=`(-565.95, 2.60, 6.10)`
- **World & State:** State=`GROUND` | Dragon=`S2/assist` | NPCs=`15` | Heat=`0.00`
- **Nearby (<8m):** `Dockhand Piet[0](2.1m,Village3DNpcAI.gd) | Prop_Tar_Barrel(3.1m,) | Prop_Dock_Crate(4.5m,) | Prop_Rope_Crate(5.1m,) | Church Watchman[0](6.1m,Village3DNpcAI.gd)`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [MAJOR] Bug #23 — Quest/Softlock (`2026-12-29 11:40:22`)

- **Note:** After i jumped from the ship without mooring the ship and quiqly spoke to master vos, the failstate didnt truigger
- **Fixed (2026-12-29 11:57):** Guarded deliver_herring_crate() to require ship_moored so speaking to Vos before mooring never skips ON_THE_SHIP or cancels failstate | **Commit:** `bf66933`
- **Screenshot:** [bug_023_quest_softlock.png](../tools/debug_playthrough/session_20261229_113939/bug_023_quest_softlock.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-556.40, 0.00, -6.80)` | Cam=`(-553.75, 2.00, -4.00)`
- **World & State:** State=`GROUND` | Dragon=`S2/assist` | NPCs=`15` | Heat=`0.00`
- **Nearby (<8m):** `Captain Anna[0](6.0m,Village3DNpcAI.gd) | Church Inquisitor[0](7.0m,Village3DNpcAI.gd) | Brotherhood Rider[0](7.0m,Village3DNpcAI.gd) | Quartermaster Vos[0](7.2m,Village3DNpcAI.gd)`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [MAJOR] Bug #26 — Story (`2026-12-29 11:44:19`)

- **Note:** THe npcs that come to abduct me just walk past, also the boy running animation gets stuck
- **Fixed (2026-12-29 11:57):** Positioned Brotherhood ambush cast in close semicircle facing player with wandering AI halted, and reset player to Idle pose on control lock | **Commit:** `bf66933`
- **Screenshot:** [bug_026_story.png](../tools/debug_playthrough/session_20261229_113939/bug_026_story.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-546.50, 0.00, 2.55)` | Cam=`(-543.00, 1.90, 4.25)`
- **World & State:** State=`GROUND` | Dragon=`S2/assist` | NPCs=`15` | Heat=`0.00`
- **Nearby (<8m):** `Brotherhood Rider[0](2.5m,Village3DNpcAI.gd) | Brotherhood Rider[0](3.3m,Village3DNpcAI.gd) | Prop_Ale_Barrel(5.0m,) | Church Inquisitor[0](6.8m,Village3DNpcAI.gd) | Captain Anna[0](7.1m,Village3DNpcAI.gd) | Prop_Grain_Crate(7.2m,)`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [BLOCKER] Bug #27 — Quest/Softlock (`2026-12-29 11:45:35`)

- **Note:** After i get ambushed i dont get taken to the next part of the story, i just get stuck here with unreadeble ui
- **Fixed (2026-12-29 11:57):** Fixed GameUI checkpoint_panel & fade_overlay using set_anchors_and_offsets_preset(PRESET_FULL_RECT) + CenterContainer so checkpoint & Continue button center cleanly on screen | **Commit:** `bf66933`
- **Screenshot:** [bug_027_quest_softlock.png](../tools/debug_playthrough/session_20261229_113939/bug_027_quest_softlock.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-546.70, 0.00, 2.45)` | Cam=`(-546.50, 1.70, 6.35)`
- **World & State:** State=`GROUND` | Dragon=`S2/assist` | NPCs=`15` | Heat=`0.00`
- **Nearby (<8m):** `Prop_Ale_Barrel(5.2m,) | Church Inquisitor[0](6.6m,Village3DNpcAI.gd) | Captain Anna[0](6.9m,Village3DNpcAI.gd) | Church Watchman[0](7.3m,Village3DNpcAI.gd) | Prop_Grain_Crate(7.4m,)`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [MINOR] Bug #6 — Frametime Spike (`2026-12-28 16:49:49`)

- **Note:** Lamp in house, also the lmps light goes trough walls
- **Fixed (2026-12-29 12:02):** Moved misplaced street lantern out of BakerPieterBakery onto cobblestone corner (10.8, 0, 8.6) and enabled shadow_enabled + distance_fade on Bruges lanterns & oven light | **Commit:** `d027f84`
- **Screenshot:** [bug_006_frametime_spike.png](../tools/debug_playthrough/session_20261228_164308/bug_006_frametime_spike.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_164308/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-554.55, 0.45, 9.15)` | Cam=`(-558.20, 2.80, 10.40)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`District_port_of_bruges/BakerPieterBakery/village_bakery_proxy [SeamlessOverworld3D.gd] (4.6m, layer=1)` | Floor=`District_port_of_bruges/BakerPieterBakery/SupplementalColliders [SeamlessOverworld3D.gd] (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`11` `{"0":11}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `16.7 FPS` (`60.0ms`, 1% low `12.7`, peak5s `77.1ms`) | proc=`59.3ms` phys=`5.2ms` gpu/wait=`0.0ms` | draw=`2292` nodes=`3465` orphans=`0` spikes=`573`
- **Last Spike:** `72.5ms` (SEVERE) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Baker Pieter[0](1.0m,Village3DNpcAI.gd) | Prop_Herring_Cask(2.7m,)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ERROR: 46 RID allocations of type 'P12GodotShape3D' were leaked at exit.
  USER ERROR: 14 shaders of type SceneForwardClusteredShaderRD were never freed  (at: ~ShaderRD (servers/rendering/renderer_rd/shader_rd.cpp:845))
  ERROR: 125 RID allocations of type 'N10RendererRD11MeshStorage4MeshE' were leaked at exit.
  ERROR: 442 RID allocations of type 'N10RendererRD15MaterialStorage8MaterialE' were leaked at exit.
  ERROR: 14 RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit.
  ERROR: 690 RID allocations of type 'N10RendererRD14TextureStorage7TextureE' were leaked at exit.
  USER ERROR: 1378 resources still in use at exit (run with --verbose for details).  (at: clear (core/io/resource.cpp:604))
  ```

---
## [MINOR] Bug #11 — Controls/Cam (`2026-12-28 17:10:56`)

- **Note:** The range for interacting with people and props like notice boards is way to big, it should only be when i look at them and am close enough
- **Fixed (2026-12-29 12:02):** Tightened Bruges interaction radii (2.35-2.75m) and added camera forward look-cone check (dot >= 0.35) | **Commit:** `d027f84`
- **Screenshot:** [bug_002_controls_cam.png](../tools/debug_playthrough/session_20261228_170918/bug_002_controls_cam.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_170918/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-543.25, 0.00, -8.30)` | Cam=`(-546.20, 1.95, -5.80)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (13.5m, layer=1)` | Floor=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`15` `{"0":13,"1":1,"2":1}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `26.0 FPS` (`38.5ms`, 1% low `22.6`, peak5s `47.6ms`) | proc=`37.3ms` phys=`2.8ms` gpu/wait=`0.0ms` | draw=`1831` nodes=`3584` orphans=`0` spikes=`31`
- **Last Spike:** `40.8ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Clara[0](3.2m,Village3DNpcAI.gd) | Church Watchman[0](3.3m,Village3DNpcAI.gd) | Prop_Salt-Herring_Crate(7.5m,)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ERROR: 46 RID allocations of type 'P12GodotShape3D' were leaked at exit.
  USER ERROR: 14 shaders of type SceneForwardClusteredShaderRD were never freed  (at: ~ShaderRD (servers/rendering/renderer_rd/shader_rd.cpp:845))
  ERROR: 125 RID allocations of type 'N10RendererRD11MeshStorage4MeshE' were leaked at exit.
  ERROR: 442 RID allocations of type 'N10RendererRD15MaterialStorage8MaterialE' were leaked at exit.
  ERROR: 14 RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit.
  ERROR: 690 RID allocations of type 'N10RendererRD14TextureStorage7TextureE' were leaked at exit.
  USER ERROR: 1378 resources still in use at exit (run with --verbose for details).  (at: clear (core/io/resource.cpp:604))
  ```

---
## [POLISH] Bug #13 — Visuals (`2026-12-28 17:14:05`)

- **Note:** Stairs are still kinda buggy going up is almost fine( still abit of clipping or not being able to go up without jumping) but when going down is just float the enire length of the stairs
- **Fixed (2026-12-29 12:02):** Increased CharacterBody3D floor_snap_length to 0.44 and added explicit apply_floor_snap() on descent so walking down stairs stays glued instead of floating | **Commit:** `d027f84`
- **Screenshot:** [bug_004_visuals.png](../tools/debug_playthrough/session_20261228_170918/bug_004_visuals.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_170918/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-540.15, 0.45, 15.80)` | Cam=`(-539.10, 1.35, 19.60)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`none` | Floor=`District_port_of_bruges/Hero_WillemCottage/SupplementalColliders [SeamlessOverworld3D.gd] (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`15` `{"0":13,"1":1,"2":1}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `22.3 FPS` (`44.8ms`, 1% low `23.9`, peak5s `44.8ms`) | proc=`36.4ms` phys=`3.2ms` gpu/wait=`5.1ms` | draw=`2164` nodes=`3584` orphans=`0` spikes=`165`
- **Last Spike:** `40.7ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Clara[0](4.5m,Village3DNpcAI.gd) | Uncle Willem[0](4.8m,Village3DNpcAI.gd)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ERROR: 46 RID allocations of type 'P12GodotShape3D' were leaked at exit.
  USER ERROR: 14 shaders of type SceneForwardClusteredShaderRD were never freed  (at: ~ShaderRD (servers/rendering/renderer_rd/shader_rd.cpp:845))
  ERROR: 125 RID allocations of type 'N10RendererRD11MeshStorage4MeshE' were leaked at exit.
  ERROR: 442 RID allocations of type 'N10RendererRD15MaterialStorage8MaterialE' were leaked at exit.
  ERROR: 14 RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit.
  ERROR: 690 RID allocations of type 'N10RendererRD14TextureStorage7TextureE' were leaked at exit.
  USER ERROR: 1378 resources still in use at exit (run with --verbose for details).  (at: clear (core/io/resource.cpp:604))
  ```

---
## [MINOR] Bug #14 — Collision/Clip (`2026-12-28 17:14:48`)

- **Note:** I can stand on people
- **Fixed (2026-12-29 12:02):** Added system-wide NPC head slide-off in Village3DPlayer after move_and_slide() so player slides off NPC shoulders instead of standing on heads | **Commit:** `d027f84`
- **Screenshot:** [bug_005_collision_clip.png](../tools/debug_playthrough/session_20261228_170918/bug_005_collision_clip.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_170918/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-535.35, 2.30, 15.15)` | Cam=`(-538.45, 3.45, 13.80)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`District_port_of_bruges/Hero_WillemCottage/player_house_hero_proxy [SeamlessOverworld3D.gd] (5.9m, layer=1)` | Floor=`SeamlessWorldRoot/District_port_of_bruges/NPC_Uncle_Willem [Village3DNpcAI.gd] (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`15` `{"0":13,"1":1,"2":1}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `27.7 FPS` (`36.0ms`, 1% low `27.5`, peak5s `38.0ms`) | proc=`30.1ms` phys=`3.3ms` gpu/wait=`2.7ms` | draw=`1499` nodes=`3615` orphans=`0` spikes=`172`
- **Last Spike:** `44.0ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Uncle Willem[0](1.7m,Village3DNpcAI.gd) | Clara[0](2.7m,Village3DNpcAI.gd)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ERROR: 46 RID allocations of type 'P12GodotShape3D' were leaked at exit.
  USER ERROR: 14 shaders of type SceneForwardClusteredShaderRD were never freed  (at: ~ShaderRD (servers/rendering/renderer_rd/shader_rd.cpp:845))
  ERROR: 125 RID allocations of type 'N10RendererRD11MeshStorage4MeshE' were leaked at exit.
  ERROR: 442 RID allocations of type 'N10RendererRD15MaterialStorage8MaterialE' were leaked at exit.
  ERROR: 14 RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit.
  ERROR: 690 RID allocations of type 'N10RendererRD14TextureStorage7TextureE' were leaked at exit.
  USER ERROR: 1378 resources still in use at exit (run with --verbose for details).  (at: clear (core/io/resource.cpp:604))
  ```

---
## [MAJOR] Bug #17 — Visuals (`2026-12-28 20:42:13`)

- **Note:** The cutscene is not realy enough to be called a cutscene it just brings the cinematic black bars but nothing else, this is worse then just cutting to black after getting in the bed, the boy is just standing there
- **Fixed (2026-12-29 12:02):** Fixed full-screen fade_overlay (in bf66933) and polished sleep cutscene to position boy at bed, fade cleanly to pitch black for midnight struggle audio, and wake into moonless night | **Commit:** `d027f84`
- **Screenshot:** [bug_012_visuals.png](../tools/debug_playthrough/session_20261228_203408/bug_012_visuals.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-536.80, 0.65, 16.00)` | Cam=`(-533.50, 2.80, 15.50)`
- **World & State:** State=`GROUND` | Dragon=`S2/assist` | NPCs=`15` | Heat=`0.00`
- **Nearby (<8m):** `Uncle Willem[0](3.0m,Village3DNpcAI.gd) | Clara[0](3.1m,Village3DNpcAI.gd)`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [POLISH] Bug #24 — Visuals (`2026-12-29 11:41:44`)

- **Note:** The beds clip into eachother
- **Fixed (2026-12-29 12:02):** Stripped duplicate timber pallet bed meshes & supplemental colliders from willem_cottage_props so player_house_hero built-in quilt beds never clip | **Commit:** `d027f84`
- **Screenshot:** [bug_024_visuals.png](../tools/debug_playthrough/session_20261229_113939/bug_024_visuals.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-536.80, 0.90, 13.55)` | Cam=`(-538.45, 3.45, 14.55)`
- **Raycasts:** Look=`Hero_WillemCottage/WillemCottageProps_prop/SupplementalColliders (4.5m, layer=1)` | Floor=`District_port_of_bruges/Hero_WillemCottage/player_house_hero_proxy [SeamlessOverworld3D.gd] (dy=0.33m)`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [MAJOR] Bug #25 — Visuals (`2026-12-29 11:43:31`)

- **Note:** It should be night and actualy be dark except for slight moonlight on some nights(not this night) and the light of the lamps
- **Fixed (2026-12-29 12:02):** Overhauled WorldClock3D nights to true dark ambient with day-varying subtle moonlight, added moonless_night mode (sun=0, amb=0.032) for Missing Clara/Ambush, and boosted night lantern range & energy | **Commit:** `d027f84`
- **Screenshot:** [bug_025_visuals.png](../tools/debug_playthrough/session_20261229_113939/bug_025_visuals.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-543.05, 0.00, 14.10)` | Cam=`(-543.35, 1.40, 18.00)`
- **Raycasts:** Look=`District_port_of_bruges/BrugesGuildhall/guildhall_bailiff_proxy [SeamlessOverworld3D.gd] (43.8m, layer=1)` | Floor=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (dy=0.00m)`
- **Recent Godot Errors:**
  ```text
  USER SCRIPT ERROR: Invalid type in function '_spawn_slot_npc' in base 'Node3D (SeamlessOverworld3D)'. The array of argument 4 (Array) does not have the same element type as the expected typed array argument.  (at: SeamlessOverworld3D._populate_bruges_slot (res://scripts/world3d/SeamlessOverworld3D.gd:674))
  USER SCRIPT ERROR: Invalid call. Nonexistent function 'reload_from_json' in base 'RefCounted (BrabantFensBuilder3D)'.  (at: SeamlessOverworld3D.reload_layout_json (res://scripts/world3d/SeamlessOverworld3D.gd:1308))
  USER ERROR: Can't change this state while flushing queries. Use call_deferred() or set_deferred() to change monitoring state instead.  (at: body_set_shape_disabled (servers/physics_3d/godot_physics_server_3d.cpp:540))
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ```

---
## [POLISH] Bug #5 — Visuals (`2026-12-28 16:48:56`)

- **Note:** Window texture doesnt line up
- **Fixed (2026-12-29 12:32):** Added per-pane [0..1] planar UV fitting (fit_framed_panel_uvs) inside uv_box_project() in tools/blender/blender_kit_utils.py, centered the horizontal 3D mullion in kit_architecture_parts.py, and rebuilt/deduplicated all 29 building and ship GLBs so leaded window panes and Gothic stained glass align cleanly across every structure. | **Commit:** `ef3f10f`
- **Screenshot:** [bug_005_visuals.png](../tools/debug_playthrough/session_20261228_164308/bug_005_visuals.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_164308/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-550.65, 0.00, 8.45)` | Cam=`(-551.60, 1.95, 8.00)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`true`
- **Raycasts:** Look=`District_port_of_bruges/BakerPieterBakery/village_bakery_proxy [SeamlessOverworld3D.gd] (1.6m, layer=1)` | Floor=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`11` `{"0":11}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `26.2 FPS` (`38.1ms`, 1% low `21.0`, peak5s `49.5ms`) | proc=`34.3ms` phys=`4.2ms` gpu/wait=`0.0ms` | draw=`1333` nodes=`3465` orphans=`0` spikes=`409`
- **Last Spike:** `40.5ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Baker Pieter[0](3.2m,Village3DNpcAI.gd) | Prop_Grain_Crate(4.4m,) | Prop_Herring_Cask(5.9m,)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ERROR: 46 RID allocations of type 'P12GodotShape3D' were leaked at exit.
  USER ERROR: 14 shaders of type SceneForwardClusteredShaderRD were never freed  (at: ~ShaderRD (servers/rendering/renderer_rd/shader_rd.cpp:845))
  ERROR: 125 RID allocations of type 'N10RendererRD11MeshStorage4MeshE' were leaked at exit.
  ERROR: 442 RID allocations of type 'N10RendererRD15MaterialStorage8MaterialE' were leaked at exit.
  ERROR: 14 RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit.
  ERROR: 690 RID allocations of type 'N10RendererRD14TextureStorage7TextureE' were leaked at exit.
  USER ERROR: 1378 resources still in use at exit (run with --verbose for details).  (at: clear (core/io/resource.cpp:604))
  ```

---
## [POLISH] Bug #9 — Collision/Clip (`2026-12-28 16:55:06`)

- **Note:** Feet clip int the boat
- **Fixed (2026-12-29 12:32):** Opened _make_hull_loft() interior trough in tools/blender/build_bruges_ch1_assets.py so the dark-oak hull no longer seals across the ship 16-26cm above the z=0.65m planked deck, lowered the midship gunwale flush with the gangplank/bulwarks, added a matched flush-proud cargo hatch + cog_hatch collider, and aligned forecastle (1.89m) and sterncastle (2.41m) deck colliders. | **Commit:** `ef3f10f`
- **Screenshot:** [bug_009_collision_clip.png](../tools/debug_playthrough/session_20261228_164308/bug_009_collision_clip.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_164308/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-575.95, 0.65, 4.50)` | Cam=`(-572.15, 2.85, 5.20)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`DeZwaanCog/CogDeZwaanGLB/cog_rail_port (7.5m, layer=1)` | Floor=`DeZwaanCog/CogDeZwaanGLB/cog_deck (dy=0.00m)` | HitboxVis=`COLLIDERS`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`11` `{"0":11}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `31.3 FPS` (`31.9ms`, 1% low `26.2`, peak5s `39.7ms`) | proc=`31.8ms` phys=`4.0ms` gpu/wait=`0.0ms` | draw=`1742` nodes=`3465` orphans=`0` spikes=`1215`
- **Last Spike:** `40.8ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Prop_Salt-Herring_Crate(1.7m,) | Shipmaster Hendrik[0](3.3m,Village3DNpcAI.gd)`
- **Recent Godot Errors (from live log):**
  ```text
  USER SCRIPT ERROR: Invalid operands 'String' and 'bool' in operator '=='.  (at: SeamlessOverworld3D.try_interact (res://scripts/world3d/SeamlessOverworld3D.gd:1412))
  ERROR: 46 RID allocations of type 'P12GodotShape3D' were leaked at exit.
  USER ERROR: 14 shaders of type SceneForwardClusteredShaderRD were never freed  (at: ~ShaderRD (servers/rendering/renderer_rd/shader_rd.cpp:845))
  ERROR: 125 RID allocations of type 'N10RendererRD11MeshStorage4MeshE' were leaked at exit.
  ERROR: 442 RID allocations of type 'N10RendererRD15MaterialStorage8MaterialE' were leaked at exit.
  ERROR: 14 RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit.
  ERROR: 690 RID allocations of type 'N10RendererRD14TextureStorage7TextureE' were leaked at exit.
  USER ERROR: 1378 resources still in use at exit (run with --verbose for details).  (at: clear (core/io/resource.cpp:604))
  ```
