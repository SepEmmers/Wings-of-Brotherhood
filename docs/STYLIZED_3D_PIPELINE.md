# Optimal Stylized Painterly 3D Pipeline (Blender 4.5 -> Godot 4.3 Vulkan Forward+)

Distilled from 7 live visual-QA iterations building the **Port of Bruges Visual Slice** (`scenes/ToonVisualSlice.tscn`) to match the target *Sea of Thieves* / *Fable* stylized painterly benchmark in real-time Godot 4.3 (running at **67–80 FPS on Intel UHD Graphics**).

---

## 1. Rendering & Lighting Architecture (Godot 4.3 Vulkan Forward+)
- **Renderer:** Run Godot 4.3 with `--rendering-method forward_plus` (Vulkan).
- **Avoid SSIL on integrated GPUs:** Enable **SSAO** (`radius=0.78`, `intensity=1.55`, `power=1.45`) + **Filmic Tonemapping** (`exposure=1.12`, `white=5.4`) + subtle **Softlight HDR Glow** (`hdr_threshold=1.25`, `bloom=0.14`, so only frosted lantern glass glows), and keep `ssil_enabled = false`.
- **Golden-Hour Sun & Shadow Contrast:**
  - Low directional key sun (`rotation_degrees = (-25, -58, 0)`, warm gold `Color(1.0, 0.89, 0.70)`, `energy = 1.88`, `shadow_blur = 2.2`, `SHADOW_PARALLEL_4_SPLITS`).
  - Keep ambient/fill disciplined (`ambient_light_energy = 0.44`, cool lavender `Color(0.46, 0.48, 0.68)`, opposite fill `0.16`) so long cool-violet cast shadows read boldly across sunlit cobbles.
  - **Exponential Golden Coastal Mist:** `fog_density = 0.0048`, `fog_sun_scatter = 0.60`, `fog_aerial_perspective = 0.62`, `fog_light_color = Color(0.98, 0.86, 0.70)` — foreground & midground stay crisp while distant harbor landmarks soften into atmospheric haze.

## 2. Soft Stylized-PBR Shader Rules (`scripts/shaders/stylized_painterly_pbr.gdshader`)
- **Soft Wrapped Diffuse (NOT harsh 2-step anime cel):** `wrap_diffuse = 0.14–0.24` with smooth S-curve contrast and warm-to-cool lavender shadow tinting (`shadow_tint = vec3(0.38, 0.40, 0.58)`).
- **CRITICAL Godot 4 `light()` Trap:** Do **NOT** divide `DIFFUSE_LIGHT` by `PI` in custom `light()` functions unless scaling light energy up `3.14x` — Godot integrates sky ambient separately, so dividing by `PI` washes out sunlight-vs-shadow contrast! Use `* 0.76` diffuse gain.
- **Physically Disciplined Specular (Zero Plastic Cloth):** Scale specular amplitude by `pow(1.0 - ROUGHNESS, 2.3)`. Matte wool/linen (`roughness = 0.88–0.90`) stays velvety with zero plastic shine, leather (`0.56`) catches soft sheen, and brass (`0.28`, `metallic = 0.86`) & eyes (`0.08`) gleam crisply.
- **Dedicated Ground Shader (`scripts/shaders/stylized_cobble_ground.gdshader`):** Chunky beveled 1024×1024 hand-painted cobbles + macro warm/cool plaza noise wash + satin stone-top sheen vs matte warm sandy mortar.

## 3. Optimal Stylized Character Pipeline (`tools/blender/build_toon_slice_chars.py`)
1. **Hybrid Base Anatomy + Stylized Proportions:**
   - Generate MPFB2 `game_engine` human base for clean anatomical face/eyelid/lip/ear/5-finger hand quad loops and deformation-ready rig (`bake shape keys BEFORE reading helper-l-eye / helper-r-eye landmarks!`).
   - Apply smooth 3D Gaussian-field stylization (Boy head `1.16x`, Willem head `1.09x`, slightly opened eye sockets, charismatic stylized nose/brow).
2. **Landmark-Projected Hand-Painted Faces & Centered Glossy Eyes:**
   - Project MPFB2 3D landmarks (`eye_l/r`, `nose`, `mouth`, `cheeks`, `chin`) directly into UV space to paint 1024×1024 warm skin (`Boy: (242,210,184)`, `Willem: (224,184,156)` — slightly cooler than target because golden sunlight warms skin!) with soft rosy cheeks, painted upper lash-line, lip tint, and warm chin AO.
   - Paint 512×512 stylized iris (`iris_r=0.50`, upper-lid shadow crescent, warm lower-iris amber bounce, crisp dual catchlights). **CRITICAL:** Pass `preserve_uv=True` when binding eyeballs to `head` so box-UV projection NEVER overwrites the front-projected iris UVs!
3. **Continuous Tailored Garments with 1D Boundary-Curve Fairing (Zero Robot Seams & Zero Sawtooth Cuts!):**
   - Extract continuous MPFB2 shoulder/arm/torso/leg topology (preserving seamless shoulder/armpit/elbow/knee deformation), inflate generously (`+15–28mm`) with sculpted cloth-fold displacement, and smooth **ONLY interior vertices** while applying **1D boundary-curve fairing** (`0.50*v + 0.25*nb1 + 0.25*nb2`) along cut V-necks, armholes, and coat fronts.
   - Layer bespoke sculpted collars, lapels, knotted cravats, rolled linen cuffs, cuffed leather boots (extend trousers down to ankle so zero boot gap!), and smooth parametric belts/baldrics/pouches with rigid bone-bound brass buckles & buttons.
4. **Organic Sculpted Hair & Clay Beard:**
   - Build Boy's hair as a fitted crown dome + asymmetrical side-parted feathered sweeping bangs + 30 tousled tapered locks (`Subsurf 1`).
   - Build Willem's beard as one unified smooth organic contoured jaw/chin volume + sweeping sculpted mustache (`Subsurf 2`, NEVER thin spiky fins!) + full skull-hugging side/nape hair tucked inside a creased wool flat cap.
5. **Zero-Cost Baked Stylization:**
   - Bake 24-ray BVH Ambient Occlusion + vertex mean-curvature edge highlights + top-to-bottom height gradient into `BYTE_COLOR` `"Col"`, wired through `ShaderNodeVertexColor -> Mix(MULTIPLY)` so glTF exports it cleanly.
6. **Verified Right-Hand-Rule Poses & Curled Hands:**
   - With Blender `-Y` forward / `+X` left / `+Z` up: **`-X` rotates head UP and swings hanging limbs FORWARD**; **`+X` rotates head DOWN**.
   - Always curl MPFB2 finger bones (`index/middle/ring/pinky_01..03` + `thumb_02`) to turn stiff rest mannequin hands into natural expressive poses!

## 4. Hero Environment Asset Pipeline (`tools/blender/build_toon_slice_env.py`)
- Generate cohesive painterly 1024×1024 Albedo/Normal/Roughness sets in pure NumPy (warm harmonious Flemish cobbles, burnt-terracotta brick, warm limewash plaster, dark oak timber, striped market canvas, diamond-leaded glass, weathered limestone quoins).
- Always attach `BEVEL` + `TRIANGULATE (BEAUTY)` + BVH Vertex AO wired into Principled BSDF Base Color + `auto_resolve_zfighting` before GLB export.
- Upgrade existing `assets/models/village_poc/*.glb` landmarks cleanly at runtime via `_apply_stylized_shader_recursive` so legacy & new hero assets share one unified painterly lighting language.

## 5. Quick Rebuild & Playtest Commands
- **Rebuild Hero Characters:** `"C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" --background --python tools\blender\build_toon_slice_chars.py`
- **Rebuild Hero Environment & Textures:** `"C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" --background --python tools\blender\build_toon_slice_env.py`
- **Launch Interactive Slice (Vulkan Forward+):** Double-click `run_toon_slice.bat` (`[1]` Reference Cam, `[2]` Close-Up, `[3]` 3/4 Side, `[H]` Toggle HUD, Drag/Scroll Orbit).
- **Automated Screenshot Capture:** `tools\godot\Godot_v4.3-stable_win64.exe --path . --rendering-method forward_plus --windowed --resolution 1280x720 res://scenes/ToonVisualSlice.tscn -- --capture-toon-slice`
