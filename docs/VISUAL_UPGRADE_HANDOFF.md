# Visual, Lighting, PBR & Engine Upgrade Handoff — *Wings of the Brotherhood*

**Prepared:** 2026-12-29  
**Purpose:** Self-contained handoff for a dedicated **Visual & Lighting Upgrade** session bundling remaining visual/lighting/camera/audio playtest bugs (`#3`, `#8`, `#4`, `#2`), a research-backed Godot Forward+ PBR/AO/Parallax/Lighting upgrade plan (synthesized from `r/godot` & official Godot 4.x documentation), and a complete **Godot 4.3 → 4.8** migration difficulty & ROI assessment.

> **Out of Scope (Tracked Elsewhere):**
> - **Bug `#16` (`MAJOR`, Story — female 3D character models):** Duplicate-Clara placement is already fixed (`d027f84`); rebuilding `char_clara_3d.glb` / `char_anna_3d.glb` is handled in a separate dedicated character-modeling chat.
> - **Bugs `#5` (window UV alignment) & `#9` (boat deck foot clipping):** Already fixed at root cause (`ef3f10f`) and archived in `docs/archive/PLAYTHROUGH_BUG_LOG_ARCHIVE.md`.

---

## 1. Bundled Open Bugs & Code-Level Root Causes

Inspect live status anytime via `python tools/bug_log.py list --ids 2,3,4,8 --full`.

### Bug `#3` (`POLISH` — Visuals): Flat textures with no AO / height / roughness depth
- **Player Report:** *"textures still are just flat with no normal mapping and height map"*
- **Screenshot:** `tools/debug_playthrough/session_20261228_164308/bug_003_visuals.png`
- **Location:** `port_of_bruges`, Player `(-549.00, 0.00, 9.90)` looking at `BakerPieterBakery` / `HarborCottageSouth` & quay cobblestones.
- **Confirmed Root Causes in Codebase:**
  1. **No AO or Height maps generated:** `tools/blender/pbr_textures.py` computes rich procedural heightfields (`h`) to derive normal maps (`_height_to_normal(h)`), but **never exports an Ambient Occlusion (AO) map, ORM-packed map, or grayscale Heightmap PNG**.
  2. **Roughness maps stripped from buildings:** `tools/optimize_architecture_glbs.py` deduplicates and extracts `albedo` + `normal` into `data/shared_glb_materials.json`, **stripping roughness textures** out of GLBs and not recording `orm` / `roughness` / `ao` / `height` paths in the manifest.
  3. **Runtime material loader discards roughness & never wires AO/Height:** `scripts/village3d/Village3DAssetLoader.gd` (`_configure_mesh_materials`, lines ~650–770) clears `roughness_texture = null` on many material classes and never sets `ao_enabled`, `ao_texture`, `ao_light_affect`, `heightmap_enabled`, or `detail_enabled`.
  4. **Visual symptoms visible in screenshot:** Brick mortar joints lack dark cavity AO and relief; cobblestones at glancing angles look like a flat plane with overly uniform white specular glare in the distance; brick courses look overly uniform/clean without macro grime or detail noise.

### Bug `#8` (`POLISH` — Visuals): Lights fail to illuminate nearby ground/objects or overpower shadows (day & night)
- **Player Report:** *"Lights dont light up ground and objects near them and there are still shadows near them even when the light should overpower and overwrite the shadow from the sun, the same happens at night even when there is no sun"*
- **Screenshot:** `tools/debug_playthrough/session_20261228_164308/bug_008_visuals.png`
- **Location:** `port_of_bruges`, Player `(-552.95, 0.00, -7.50)` standing directly beside the glowing Church Pulpit Brazier and Bruges street lanterns.
- **Confirmed Root Causes in Codebase:**
  1. **Lantern self-shadowing occlusion (`PortOfBrugesBuilder3D.gd:689-702`):** Each street lantern places an `OmniLight3D` (`shadow_enabled = true`) at `lp + Vector3(0.0, 2.75, 0.0)` **inside** the opaque iron cap/base of `lantern_post.glb` (whose meshes all have `SHADOW_CASTING_SETTING_ON`). The lantern's own bottom iron frame casts a solid shadow cone directly onto the cobblestones below it!
  2. **Underpowered inverse-square energy vs Directional Sun & Tonemapping:** `brazier_light` (`PortOfBrugesBuilder3D.gd:614-620`) uses `light_energy = 2.1`, `omni_range = 8.0`, default `omni_attenuation = 1.0`. At ground distance `1.85m–3.5m`, its irradiance drops to `~0.15–0.6`, which is completely drowned out by the golden-hour sun (`2.4+`) + sky ambient, so directional sun shadows cut straight across the glowing brazier pool!
  3. **Brazier/Oven lights decoupled from `WorldClock3D` night boost:** `PortOfBrugesBuilder3D.gd:215-216` hardcodes `brazier_light.light_energy = 2.1 + sin(...) * 0.42` every frame without scaling up at night, while `WorldClock3D.gd:555-557` only boosts `lantern_lights` (and even those stay at modest energy with self-occluding cages).
  4. **Split tonemapper configuration:** `PortOfBrugesBuilder3D.gd:259` sets `Environment.TONE_MAPPER_FILMIC` while `scripts/3d/golden_hour_environment.gd:40` sets `Environment.TONE_MAPPER_ACES` — unify tonemapping and exposure curves across all regions.

### Bug `#4` (`MINOR` — Camera Clip): Camera clips straight through building brick walls into hollow interiors
- **Player Report:** *"Camera clipped into building"*
- **Screenshot:** `tools/debug_playthrough/session_20261228_164308/bug_004_frametime_spike.png`
- **Location:** `port_of_bruges`, Player `(-549.45, 0.00, 10.15)` next to `BakerPieterBakery`.
- **Confirmed Root Causes in `scripts/village3d/Village3DPlayer.gd:194-200`:**
  1. **`spring_arm.shape` is `null` (hairline raycast):** A zero-radius ray can graze 1 cm outside a brick corner while the 58° camera frustum near-plane (`0.08m`) slices cleanly through the wall.
  2. **Unswept horizontal shoulder offset (`spring_arm.position = Vector3(0.52, 0.0, 0.0)`):** When the player stands `0.30m` from a wall on their right, the SpringArm's **origin starts `0.22m` inside the brick wall**, so the raycast originates inside the collider and ignores its backfaces, placing the camera inside the hollow bakery!
- **Exact Fix:** Assign a `SphereShape3D` (`radius = 0.28`) to `spring_arm.shape`, AND each physics tick run a short sphere/ray sweep from spine `(0, 1.56, 0)` to right shoulder `(0.52, 1.56, 0)` to smoothly retract `spring_arm.position.x` inward before a wall ever swallows the arm origin.

### Bug `#2` (`MINOR` — Audio): Weird looping sound near the Church Pulpit
- **Player Report:** *"Weird sound playing when standing around here (might be meant to be fire?)"*
- **Screenshot:** `tools/debug_playthrough/session_20261228_164308/bug_002_audio.png`
- **Location:** `port_of_bruges`, Player `(-551.70, 1.95, -3.75)` standing on `ChurchPulpit` right next to the brazier.
- **Confirmed Root Cause (`PortOfBrugesBuilder3D.gd:182-184`):** `sm.spawn_spatial_loop_3d("amb_loop_hearth_3d", brazier_light, Vector3.ZERO, -10.0, 12.0, 2.2, "Ambience")` attaches `amb_loop_hearth_3d` right onto the pulpit brazier at `-10 dB` with a `12m` radius. Audit/regenerate `amb_loop_hearth_3d` via `data/audio/sound_manifest.json` + Mirli AI Audio (`tools/audio/overhaul_audio.py`) so it reads unmistakably as warm crackling wood embers, and tighten `max_distance` to `~7.0m` at `-14 dB`.

---

## 2. Research-Backed Godot 4.x Visual, AO, Texture & Lighting Playbook

Synthesized from community threads on **`r/godot`** and official **Godot 4.x Forward+ documentation** (verified Dec 2026).

### 2.1 Ambient Occlusion Mapping + Packed ORM Textures
- **Why ORM Channel Packing (`R=AO, G=Roughness, B=Metallic`) is the #1 Upgrade for This Project:**
  - Godot 4's `StandardMaterial3D` natively samples a single shared ORM texture (`ao_texture_channel = TEXTURE_CHANNEL_RED`, `roughness_texture_channel = TEXTURE_CHANNEL_GREEN`, `metallic_texture_channel = TEXTURE_CHANNEL_BLUE`).
  - Packs **3 PBR maps into 1 texture fetch & 1 VRAM allocation** — critical for Intel UHD integrated graphics while immediately restoring real per-pixel roughness variation and cavity AO across all 60+ GLBs via `data/shared_glb_materials.json`.
  - In `tools/blender/pbr_textures.py`, derive cavity AO directly from each material's existing heightfield `h` (box-blurred local concavity / mortar mask, e.g., mortar crevices `0.38–0.50`, exposed brick/cobble faces `0.95–1.00`, timber plank grooves `0.45`, roof tile overlaps `0.42`).
- **The `r/godot` "Invisible AO in Sunlight" Trap (`ao_light_affect`):**
  - Community threads repeatedly flag that both baked Material AO and SSAO seem to vanish under a `DirectionalLight3D` because physically-strict AO only attenuates *ambient/indirect* light.
  - **Fix:** Set **`ao_light_affect = 0.30–0.45`** on architectural `StandardMaterial3D`s (brick, stone, cobbles, timber, thatch) and tune **`ssao_light_affect = 0.25–0.38`** in `WorldEnvironment`. Keep it below `0.5` so sunlit mortar cracks gain crisp sculptural depth without turning artificially pitch-black.
- **Layering AO Correctly:**
  - Combine **Blender Vertex Color AO** (already baked into our GLBs for macro wall/eave corners) + **Material ORM AO map** (micro mortar/plank/cobble cavities) + **SSAO** (contact occlusion where props/characters meet floors) + **Godot 4.8 Contact Shadows** (if upgraded!).

### 2.2 Normal Maps, Height / Deep Parallax Occlusion Mapping (POM), & Killing the "Flat" Look
- **Verify Normal Map Handedness (`OpenGL +Y` vs `DirectX -Y`):**
  - A top `r/godot` cause of flat, inverted, or weirdly glossy bricks/cobbles is an inverted green (`Y`) channel. Audit `_height_to_normal()` in `tools/blender/pbr_textures.py` on a sunlit brick wall and cobblestone patch to verify top brick edges catch sky/sun highlights and bottom edges catch shadow (flip `dy` sign if inverted!).
- **Deep Parallax Occlusion Mapping (`heightmap_deep_parallax`) — Use Strategically:**
  - Export full-contrast `[0..255]` grayscale heightmaps from `pbr_textures.py` (white = protruding brick/cobble crown, black = deep mortar joint; low-contrast heightmaps look flat per `r/godot`).
  - Enable `heightmap_enabled = true` + `heightmap_deep_parallax = true` **selectively on hero architectural surfaces** (`cobble_stone`, `brick_flemish`, `stone_masonry`, `limestone_dressed`, `wood_planks`, `roof_terracotta`) — **never** on distant props, foliage, or characters!
  - **Proven Parameters:** `heightmap_scale = 0.025–0.055` (higher values break at glancing silhouettes), `heightmap_min_layers = 8`, `heightmap_max_layers = 24` (32 max on Dedicated GPU preset; avoid 64+ which tanks Intel UHD).
  - For custom ground/cobble shaders (or if `StandardMaterial3D` POM feels soft), `r/godot` recommends **Iterative Parallax Mapping** with distance fade (`smoothstep(18.0, 6.0, dist)`) so POM costs **zero fragment samples** beyond 18 meters!
- **Roughness Contrast & Macro Detail Maps (`r/godot` Consensus):**
  - Uniform roughness makes cobblestone turn into a flat wet mirror in sunset glare (directly visible in `bug_002` & `bug_008`!). With ORM Roughness wired back in: mortar = `0.94–0.98`, worn cobble tops = `0.58–0.74`, rough brick = `0.84–0.92`, damp canal stones = `0.38–0.50`, bare timber = `0.78–0.88`.
  - Add a subtle shared **micro-grit Detail Map** (`detail_enabled = true`, `detail_blend_mode = MIX/OVERLAY`, high-frequency tileable noise `uv2` or triplanar detail shader) + **weathering `Decal`s** (damp moss skirts at plinth bases, soot over bakery oven/chimneys, dirt/straw near stalls & wagon tracks) to break up repetitive tiling!

### 2.3 Fixing Lights vs Shadows & Night Readability (Solving Bug `#8`)
- **Stop Lantern & Brazier Self-Occlusion:**
  - Either set `cast_shadow = SHADOW_CASTING_SETTING_OFF` on `lantern_post` iron cage/glass meshes (keep post shadow via a simple pole or disable shadows on the lantern head), OR mount the light cleanly `0.18m` outside/below the lantern cap, and keep `brazier_light` `0.35m` above the brazier bowl rim!
- **Prefer Downward `SpotLight3D` + Soft Fill `OmniLight3D` for Street Lamps (`r/godot` Best Practice):**
  - `OmniLight3D` shadows render **6 cubemap faces** (or 2 dual-paraboloid passes) per lamp — expensive on Intel UHD and low-resolution/blocky in the Shadow Atlas!
  - Pairing a **shadow-casting downward `SpotLight3D`** (single shadow map = sharp, fast pool right onto the cobblestones & passersby under each street lamp!) with a cheap non-shadow warm glow `OmniLight3D` (or `shadow_enabled = true` only on the 2–3 closest lamps with `distance_fade_shadow = 18.0`) looks vastly sharper AND runs faster on Intel UHD!
- **Physically Meaningful Energy & Attenuation Under Filmic/ACES/AgX:**
  - Set `omni_attenuation = 1.15–1.35` (gentler than 2.0) and boost dusk/night energy to **`4.5–8.5`** (under AgX/ACES tonemapping, highlights compress into rich warm gold instead of clipping harsh white!) so local fire/lantern pools genuinely overpower ambient shadows and punch through directional sun shadow edges at dusk!
  - Register `brazier_light`, `oven_light`, and all region torches/hearths in `WorldClock3D` alongside `lantern_lights` so every fire source ramps smoothly at dusk/night.
- **Legible Medieval Night Atmosphere (`r/godot` Night Lighting Formula):**
  - Never use pitch-black `0,0,0` ambient or crank directional moonlight to daylight levels. Use cool deep twilight/navy ambient sky tint (`#131b2c` at energy `0.22–0.32`), subtle angled moonlight (`DirectionalLight3D` at oblique angle, never `-90°` straight down), and high-contrast warm amber (`#ff9c3b`) local lantern/hearth pools.
  - Increase `rendering/lights_and_shadows/positional_shadow/atlas_size` (`2048` on Intel UHD, `4096` on High) and tune `shadow_normal_bias = 1.5–2.0`, `shadow_bias = 0.04` to eliminate peter-panning & shadow acne.

### 2.4 Intel UHD Integrated Graphics Performance Guardrails (`r/godot` Hardware Lessons)
Keep the game genuinely playable on Intel UHD while letting dedicated GPUs shine by adding **3 Graphics Presets** (`Low / Intel UHD`, `Balanced`, `High`) controlling expensive Forward+ passes:

| Technique | Visual Impact | Intel UHD Cost | Recommended Preset Policy |
|---|---|---|---|
| **ORM Texture (AO + Roughness + Metallic)** | Very High | **Near-Zero** (1 shared tex) | **Always ON** |
| **Material `ao_light_affect` (0.35)** | High | **Free** | **Always ON** |
| **Blender Vertex Color AO** | High | **Free** (already baked) | **Always ON** |
| **Weathering/Moss/Grime Decals** | High | **Low** | **Always ON** |
| **Heightmap / Deep Parallax (8–24 layers, <18m fade)** | Very High | **Low–Medium** (distance-culled) | **ON** (8–16 layers on UHD, 24–32 on High) |
| **Downward `SpotLight3D` Lamp Pools** | Very High | **Low** (1 shadow map vs 6) | **ON** (`distance_fade_shadow = 18m`) |
| **SSAO (`ssao_enabled`)** | High | **Medium–High** | **Half-res on UHD**, Full on High |
| **SSIL (`ssil_enabled`)** | Medium | **Very High** (`r/godot` warning!) | **OFF on UHD**, ON on High |
| **SDFGI / Volumetric Fog** | High | **Very High** | **OFF on UHD**, Low/ON on Balanced/High |
| **Godot 4.8 Contact Shadows** *(after upgrade)* | High | **Low–Medium** | **Toggleable** (ON on Balanced/High) |

---

## 3. Engine Upgrade Assessment: Godot 4.3 (EOL) → Godot 4.8 (Latest Stable, Dec 2026)

### 3.1 What We Gain Across 4.4 → 4.8 (Current Latest Stable = **Godot 4.8**, Dec 10, 2026)
> **Note on 4.9:** `Godot 4.9-dev1` only just started in late December 2026. **Target `Godot 4.8-stable`** — never a `-dev1` snapshot for a playable game.

- **Godot 4.3 status:** Officially **End of Life (EOL)** — no further bugfixes or Vulkan/Intel driver patches.
- **Godot 4.4:**
  - **AgX Tonemapper** — massive visual upgrade over 4.3's Filmic/ACES; warm torchlight, golden hour, and dragon fire roll off cinematically without muddy hue shifts.
  - **Ubershaders** — dramatically cuts runtime shader-compilation hitches on Intel UHD when entering new districts or lighting states!
  - **Built-in Jolt Physics** (optional upgrade path for Ragdoll/RigidBody sandbox physics).
- **Godot 4.5:**
  - **Forward+ BRDF Overhaul (DFG LUT + Multiscattering Energy Compensation)** — fixes artificially dark/dull rough metals & PBR surfaces automatically!
  - **Shader Baker** — up to ~20× faster initial scene/shader load times.
  - **Stencil Buffer** support (useful for stylized outlines, interiors, or dragon-vision effects).
- **Godot 4.6:**
  - **Glow moved BEFORE Tonemapping** — true HDR bloom on lanterns, braziers, dragon embers, and sunset glare!
  - **Hi-Z Screen Space Reflections (SSR) rewrite** — vastly faster and cleaner reflections on Bruges canals & Brabant river water.
  - **Octahedral Reflection Probes** + **`re-spirv` Vulkan shader optimization** (free FPS uplift on Intel UHD!).
  - **Jolt Physics** promoted to default for new 3D projects.
- **Godot 4.7 (*Director's Cut*, June 2026):**
  - **`AreaLight3D`** — native rectangular area lights with soft shadows & accurate specular (perfect for warm tavern windows, bakery ovens, church stained-glass shafts, and doorway spills!).
  - **True HDR Output** + **Disney PBR Clearcoat fixes** + **Environment Uniform Buffer perf optimization**.
- **Godot 4.8 (*Putting all the pieces together*, Dec 10, 2026):**
  - **Native Contact Shadows on `DirectionalLight3D`** — automatically grounds boots, crates, cobbles, masonry sills, and grass directly in the sun pass!
  - **Texture Streaming (`TextureStreaming` singleton + VRAM budget)** — dynamic mip/LOD streaming that directly protects Intel UHD integrated GPUs from VRAM pressure across all 4 seamless districts!
  - **`Trail3D` Node** — native high-performance ribbons for sword/knife slashes and dragon fire arcs.

### 3.2 Migration Difficulty & Repo-Specific Risk Audit
**Verdict: HIGH ROI & LOW-TO-MODERATE DIFFICULTY (~2–4 hours on an isolated git branch). Strongly worth doing BEFORE the big visual/lighting overhaul** so you tune tonemapping (`AgX`), pre-tonemap Glow, ORM PBR under the 4.5 BRDF overhaul, `AreaLight3D`, and 4.8 Contact Shadows **once** instead of tuning for EOL 4.3 and re-tuning later!

| Area in *Wings of the Brotherhood* | Risk | Exact Check / Action Required |
|---|---|---|
| **Third-party addons** | **None** | Zero third-party GDExtension plugins (no Terrain3D / ProtonScatter). |
| **Custom C++ GDExtension (`wotb_rage.gdextension`)** | **Low** | `compatibility_minimum = "4.3"` is ABI-forward-compatible across 4.x; `Village3DRageBridge.gd` also has a pure-GDScript fallback; `tools/build_rage.ps1` can dump 4.8's `gdextension_interface.h` and recompile cleanly if desired. |
| **`.godot` cache & `.uid` files** | **Low** | Create branch `upgrade/godot-4.8`, delete `.godot/`, run `Project → Tools → Upgrade Project Files`, and re-import cleanly (`r/godot` #1 fix for post-upgrade shader/normal quirks). |
| **Glow & Tonemapping shift (4.4 AgX + 4.6 Glow)** | **Medium (expected)** | Recalibrate `glow_intensity`, `glow_bloom`, and `tonemap_exposure` in `scripts/3d/golden_hour_environment.gd`, `scripts/world3d/WorldClock3D.gd`, and `PortOfBrugesBuilder3D.gd`. |
| **3D Physics compatibility** | **Low** | Keep existing `GodotPhysics3D` in `project.godot` first to guarantee zero ledge/stair/boat regressions; benchmark Jolt later on a separate check. |
| **Intel UHD renderer & drivers** | **Low–Medium** | Test Forward+ (Vulkan & D3D12) on Intel UHD; disable default Contact Shadows / SSIL on the `Low / Intel UHD` preset if frametime dips (`r/godot` note on 4.8 defaults). |
| **Repo tooling scripts** | **Low** | Update `tools/resolve_godot.ps1`, `tools/build_rage.ps1`, `setup.ps1`, and `run_*.bat` to resolve `Godot_v4.8-stable_win64.exe`. |

---

## 4. Recommended Phased Execution Plan (For the Next Chat)

1. **Phase 0 (Recommended First — Optional Branch): Upgrade Engine to Godot 4.8-stable**
   - Branch `upgrade/godot-4.8`, install `Godot_v4.8-stable_win64.exe` into `tools/godot/`, update `tools/resolve_godot.ps1`, wipe `.godot/`, upgrade project files, verify `libwotb_rage` loads (`rage3d_native=1`), and pass `tools/smoke_test.ps1` + `--verify-debug-mode`.
2. **Phase 1: Quick Structural Fixes (`#4` Camera Clip & `#2` Pulpit Fire Audio)**
   - Fix `Village3DPlayer.gd` `SpringArm3D` (`SphereShape3D` + shoulder-offset sweep) so cameras can never clip inside walls.
   - Regenerate/tune `amb_loop_hearth_3d` and tighten `PortOfBrugesBuilder3D.gd` pulpit fire emitter radius/volume.
3. **Phase 2: PBR Texture Pipeline Upgrade — ORM (AO + Roughness + Metallic) + Height/POM + Normal Audit (`#3`)**
   - Upgrade `tools/blender/pbr_textures.py` to generate packed `*_orm.png` (`R=AO, G=Roughness, B=Metallic`) + high-contrast `*_height.png`, verify OpenGL `+Y` normal orientation, and enrich brick/cobble macro color & grime variation.
   - Update `tools/optimize_architecture_glbs.py` + `data/shared_glb_materials.json` to preserve and share `orm` and `height` textures cleanly without bloating GLBs.
   - Wire `ao_enabled`, `ao_texture` (R), `ao_light_affect = 0.35`, `roughness_texture` (G), `heightmap_enabled` + distance-faded Deep Parallax (hero masonry/cobbles/planks), and subtle close-range `detail_enabled` micro-grit in `scripts/village3d/Village3DAssetLoader.gd` and terrain/quay builders.
4. **Phase 3: Lighting, Shadow Contrast, AgX Tonemapping & Graphics Presets (`#8`)**
   - Fix `lantern_post` self-shadowing (`SHADOW_CASTING_SETTING_OFF` on lantern cage/glass or offset below cap), upgrade street lamps to downward shadow-casting `SpotLight3D` pools + warm fill, wire `brazier_light` & `oven_light` into `WorldClock3D` night boost, raise dusk/night fire energy (`5.0–8.5`), and unify **AgX** (4.8) / **ACES** (4.3) + calibrated HDR Glow + Contact Shadows + Graphics Quality Presets (`Intel UHD` / `Balanced` / `High`).
5. **Phase 4: Unbiased Visual Verification & Bug Archival**
   - Run `tools/smoke_test.ps1` (`ERRORS=0 | PASS=1`), capture before/after daytime + night screenshots via `tools/capture_audit.ps1`, delegate final visual grading to a fresh unbiased `Gemini Neon` subagent (per `AGENTS.md`), commit atomically, and archive `#2, #3, #4, #8` via `python tools/bug_log.py archive`.

---

## 5. Sources Cited (Web & `r/godot` Research)
- `r/godot` — *SSAO invisible in sunlight (`light_affect`), combining SSAO + SSIL, ACES/AgX tonemapping, ORM packing & UV2* (Reddit & Godot Engine Docs).
- `r/godot` — *Normal map OpenGL vs DirectX green channel flip, grazing directional light angle, Deep Parallax heightmap contrast/layers & Iterative Parallax shaders*.
- `r/godot` — *Night lighting, OmniLight vs SpotLight Shadow Atlas quality, wall light-bleed Cull Masks, ambient navy fill*.
- `r/godot` — *Forward+ performance on Intel Integrated Graphics (SSIL/SDFGI/Volumetric Fog cost, shadow atlas tuning, scalable presets)*.
- Official Godot Release Notes (`godotengine.org`) — *Godot 4.4 (AgX, Ubershaders, Jolt), 4.5 (Forward+ DFG LUT multiscattering BRDF, Shader Baker), 4.6 (Pre-tonemap Glow, Hi-Z SSR, `re-spirv`, Octahedral probes), 4.7 (`AreaLight3D`, HDR output), 4.8 (Contact Shadows, Texture Streaming, `Trail3D`), 4.9-dev1*.
