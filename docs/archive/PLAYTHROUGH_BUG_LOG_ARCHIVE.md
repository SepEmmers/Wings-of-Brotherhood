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
