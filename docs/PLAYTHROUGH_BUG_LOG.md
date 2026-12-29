# Playthrough Bug & Frametime Log

Generated automatically by **Debug Playthrough Mode** (`[F10]` Report Bug / `[F2]` Quick Pin).
Each entry includes exact teleport coordinates, collider under crosshair, active systems, performance snapshot, and screenshot.

---
## [MINOR] Bug #2 — Audio (`2026-12-28 16:45:50`)

- **Note:** Weird sound playing when standing around here(might be meant to be fire?)
- **Screenshot:** [bug_002_audio.png](../tools/debug_playthrough/session_20261228_164308/bug_002_audio.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_164308/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-551.70, 1.95, -3.75)` | Cam=`(-554.80, 4.95, -5.60)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (12.3m, layer=1)` | Floor=`District_port_of_bruges/ChurchPulpit/SupplementalColliders [SeamlessOverworld3D.gd] (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`11` `{"0":11}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `16.9 FPS` (`59.2ms`, 1% low `18.5`, peak5s `59.2ms`) | proc=`48.7ms` phys=`4.5ms` gpu/wait=`6.0ms` | draw=`2250` nodes=`3483` orphans=`0` spikes=`183`
- **Last Spike:** `54.7ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Church Inquisitor[0](1.9m,Village3DNpcAI.gd)`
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
## [POLISH] Bug #3 — Visuals (`2026-12-28 16:48:02`)

- **Note:** textures still are just flat with no normal mapping and height map
- **Screenshot:** [bug_003_visuals.png](../tools/debug_playthrough/session_20261228_164308/bug_003_visuals.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_164308/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-549.00, 0.00, 9.90)` | Cam=`(-549.45, 1.65, 6.00)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`District_port_of_bruges/HarborCottageSouth/cottage_plaster_terra_proxy [SeamlessOverworld3D.gd] (17.1m, layer=1)` | Floor=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`11` `{"0":11}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `20.0 FPS` (`50.1ms`, 1% low `20.6`, peak5s `50.1ms`) | proc=`38.8ms` phys=`4.1ms` gpu/wait=`7.2ms` | draw=`1406` nodes=`3465` orphans=`0` spikes=`365`
- **Last Spike:** `44.2ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Prop_Grain_Crate(2.5m,) | Baker Pieter[0](5.0m,Village3DNpcAI.gd) | Prop_Herring_Cask(7.9m,)`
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
## [MINOR] Bug #4 — Frametime Spike (`2026-12-28 16:48:32`)

- **Note:** Camera clipped into building
- **Screenshot:** [bug_004_frametime_spike.png](../tools/debug_playthrough/session_20261228_164308/bug_004_frametime_spike.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_164308/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-549.45, 0.00, 10.15)` | Cam=`(-549.90, 1.50, 9.55)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`District_port_of_bruges/BakerPieterBakery/village_bakery_proxy [SeamlessOverworld3D.gd] (6.0m, layer=1)` | Floor=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`11` `{"0":11}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `28.5 FPS` (`35.1ms`, 1% low `21.9`, peak5s `47.2ms`) | proc=`36.8ms` phys=`3.5ms` gpu/wait=`0.0ms` | draw=`1345` nodes=`3465` orphans=`0` spikes=`387`
- **Last Spike:** `41.5ms` (WARN) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Prop_Grain_Crate(3.0m,) | Baker Pieter[0](4.7m,Village3DNpcAI.gd) | Prop_Herring_Cask(7.6m,)`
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
## [POLISH] Bug #8 — Visuals (`2026-12-28 16:52:59`)

- **Note:** Lights dont light up ground and objest near them and there are still shadows near them even when the light should overpower and overwrite the shadow from the sun, the same happens at night even whent there is no sun
- **Screenshot:** [bug_008_visuals.png](../tools/debug_playthrough/session_20261228_164308/bug_008_visuals.png)
- **Session Logs:** `tools/debug_playthrough/session_20261228_164308/frametime_spikes.jsonl` | `session_summary.md`
- **Location:** region=`port_of_bruges` district=`port_of_bruges` script=`SeamlessOverworld3D.gd` | Player=`(-552.95, 0.00, -7.50)` | Cam=`(-555.35, 3.10, -10.10)`
- **Player State:** `GROUND` | on_floor=`true` | hidden=`false` | boat=`false` | imprisoned=`false` | drone=`false`
- **Raycasts:** Look=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (7.1m, layer=1)` | Floor=`SeamlessWorldRoot/District_port_of_bruges/Terrain_BrugesQuay [SeamlessOverworld3D.gd] (dy=0.00m)` | HitboxVis=`OFF`
- **World & Dragon:** Dragon=`S2/assist` | NPCs=`11` `{"0":11}` | Heat=`0.00` | Props=`7` | Sys=`{}`
- **Perf:** `13.0 FPS` (`77.0ms`, 1% low `10.5`, peak5s `99.0ms`) | proc=`75.1ms` phys=`5.8ms` gpu/wait=`0.0ms` | draw=`2092` nodes=`3465` orphans=`0` spikes=`1012`
- **Last Spike:** `77.0ms` (SEVERE) causes=`GDSCRIPT_PROCESS_SPIKE, HIGH_DRAW_CALLS_OR_TRIS`
- **Nearby (<8m):** `Church Inquisitor[0](5.4m,Village3DNpcAI.gd)`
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
## [MAJOR] Bug #16 — Story (`2026-12-28 20:40:24`)

- **Note:** The girls still use the mentor model, and here clara is in 2 places at once( at the rope place to the left of the picture and in the hose to the right)
- **Screenshot:** [bug_011_story.png](../tools/debug_playthrough/session_20261228_203408/bug_011_story.png)
- **Location:** region=`port_of_bruges` district=`port_of_bruges` | Player=`(-544.30, 0.00, 16.50)` | Cam=`(-547.00, 1.65, 19.30)`
- **World & State:** State=`GROUND` | Dragon=`S2/assist` | NPCs=`15` | Heat=`0.00`
- **Nearby (<8m):** `Prop_Grain_Crate(7.1m,)`
