# Local AI 3D Asset & Blender Optimization Pipeline

This guide documents the hybrid 3D production workflow for **Wings of the Brotherhood** (`village_3d_poc` and 3D Flemish scenes in Godot 4.3):

- **Procedural in Code (Keep):** Flemish buildings, stepped gables, market stalls, terrain, and cobblestones stay code-generated and use `scripts/3d/procedural_materials.gd` + `scripts/3d/golden_hour_environment.gd` under **Forward+**.
- **External `.glb` Assets (AI + Blender):** Hero props (barrels, crates, lanterns, ship cargo) and rigged characters/dragons are generated locally with **ComfyUI (TRELLIS.2)**, decimated via **headless Blender CLI**, and dropped into `assets/3d/`.

---

## 1. Hardware Split (RTX 3070 Ti Desktop + 32 GB Laptop)

| Machine | Role | Notes |
| --- | --- | --- |
| **Desktop** (RTX 3070 Ti 8 GB VRAM, 16 GB DDR4 RAM) | Heavy ComfyUI 3D generation (`--lowvram --force-fp16 --listen 0.0.0.0`) + full-framerate Godot 4.3 Forward+ playtesting | Set **>= 32 GB Windows Pagefile** on SSD/NVMe; avoid opening a browser on the desktop while ComfyUI is generating 3D meshes. |
| **Laptop** (32 GB DDR5 RAM, Intel UHD Graphics) | Runs **Godot 4.3 Forward+ (Vulkan)** directly for live scene iteration, controls ComfyUI Web UI over LAN (`http://<DESKTOP_IP>:8188`), and runs headless Blender decimation/baking | Verified working with Godot 4.3 Vulkan Forward+ via `run_village_3d_poc.bat`. Plenty of RAM for 100k+ tri AI meshes and Cycles baking. |

### Initial Desktop Setup

```powershell
powershell -ExecutionPolicy Bypass -File tools\ai_3d_pipeline\setup_comfyui_3d.ps1
```

To customize your ComfyUI Portable folder, copy `tools/ai_3d_pipeline/.env.example` to `tools/ai_3d_pipeline/.env` and edit `COMFYUI_DIR`. Pass `-DownloadModels` to fetch missing 8 GB-friendly TRELLIS.2 models automatically:

```powershell
powershell -ExecutionPolicy Bypass -File tools\ai_3d_pipeline\setup_comfyui_3d.ps1 -DownloadModels
```

Required ComfyUI models (all public on `Comfy-Org/TRELLIS.2` and checked by `setup_comfyui_3d.ps1`):
- `models/diffusion_models/trellis_2_int8_convrot.safetensors`
- `models/vae/trellis_2_shape_vae_bf16.safetensors`
- `models/vae/trellis_2_texture_vae_bf16.safetensors`
- `models/clip_vision/dino_v3_vit_l.safetensors`

### Automated Remote Generation via `gpu-desktop` SSH Tunnel (`docs/GPU_DESKTOP.md`)

Keep ComfyUI bound to `127.0.0.1:8188` on `gpu-desktop` and forward port `8188` over SSH:
```powershell
ssh -N -L 8188:127.0.0.1:8188 gpu-desktop
python tools/ai_3d_pipeline/run_desktop_trellis2.py --image boy_apose_ref.jpg --output tools/ai_3d_pipeline/raw/boy_protagonist_raw.glb
```

Then auto-decimate, fit our canonical 20-bone `Skeleton3D`, bind weights, and bake all 25 NLA animations directly in headless Blender:
```powershell
& "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" --background --python tools\ai_3d_pipeline\blender_rig_ai_character.py -- --input tools\ai_3d_pipeline\raw\boy_protagonist_raw.glb --output assets\3d\characters\boy_protagonist.glb --role boy --height 1.78 --target-tris 12000
```

---

## 2. Prompt Guidelines for TRELLIS.2 Input Images

TRELLIS.2 produces dramatically cleaner geometry and UVs when fed a **clean, evenly lit, shadow-free input image on a solid pure white background**. Generate the concept image first (Flux / SDXL / Gemini / etc.), then pass it to BiRefNet -> TRELLIS.2 (`512³` for quick props, `1024³` low-VRAM for hero characters).

### A. Isolated Hero Props (Start Here First!)

Always test one simple prop (e.g. a Flemish harbor barrel or wooden fish crate) end-to-end before moving on to characters.

**Prompt Template (Props):**
> `Stylized painterly medieval Flemish <PROP_NAME>, weathered oak wood and forged dark iron bands, hand-painted PBR texture, subtle worn edges, three-quarter isometric view, centered full object, soft even studio lighting, no ground shadow, isolated on a solid pure white background (#FFFFFF), clean silhouette, game asset concept render, no text, no watermark`

**Recommended TRELLIS.2 Settings (8 GB VRAM):**
- Resolution: `512³` (fast, ~2–4k clean decimated tris)
- Texture size: `1024x1024`
- Background removal: `BiRefNet` node before `DINOv3`

### B. A-Pose Character Sheets (Boy Protagonist & Villager Mentor)

**Rules for clean Mixamo / Rigify auto-rigging:**
1. **Strict A-Pose:** Arms angled ~45° down from shoulders, fingers relaxed and slightly separated, feet shoulder-width apart pointing straight forward.
2. **No held objects:** Never generate knives, ropes, lanterns, or tools in the character's hands — those attach modularly via `BoneAttachment3D` (`RightHand` / `Head`) in Godot!
3. **Avoid long billowing capes or tangled straps** that fuse to the legs in voxel space.
4. **Full body head-to-boots** centered with generous white margin around head and feet.

**Prompt Template (Boy Protagonist — Target Height `1.45m`):**
> `Full-body front view in strict A-pose, 13-year-old medieval Flemish boy protagonist, tousled chestnut brown hair, expressive stylized painterly face, fitted dark forest-green wool coat over cream linen shirt and brown leather cross-body strap, leather belt with brass buckle, dark charcoal trousers tucked into worn brown leather boots, arms out at 45 degrees with hands empty, feet shoulder-width apart, soft even neutral studio lighting, no cast shadow, isolated on pure solid white background (#FFFFFF), stylized 3D game character render, clean silhouette`

**Prompt Template (Bearded Villager Mentor — Target Height `1.82m`):**
> `Full-body front view in strict A-pose, sturdy middle-aged medieval Flemish harbor craftsman with full trimmed brown-grey beard and flat dark wool cap, rolled-sleeve off-white linen shirt under a weathered grey wool vest, wide leather utility belt with small belt pouch, dark brown trousers and sturdy leather work boots, arms out at 45 degrees with hands empty, feet shoulder-width apart, soft even neutral studio lighting, no cast shadow, isolated on pure solid white background (#FFFFFF), stylized 3D game character render, clean silhouette`

---

## 3. One-Line Headless Blender Optimization Commands

Run `tools/ai_3d_pipeline/blender_optimize_glb.py` on either the **Desktop** or **Laptop** (no Blender GUI required).

### Optimize a Raw AI Prop (`--mode prop`, default `2000` tris, bottom-center at `Z=0`)

```powershell
& "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" --background --python tools\ai_3d_pipeline\blender_optimize_glb.py -- --input raw_barrel.glb --output assets\3d\props\harbor_barrel.glb --mode prop --target-tris 2000
```

### Prepare a Raw AI Character for Mixamo / Rigify (`--mode character`, `8000` tris)

**Boy Protagonist (`1.45m` tall, `.fbx` for Mixamo):**
```powershell
& "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" --background --python tools\ai_3d_pipeline\blender_optimize_glb.py -- --input raw_boy_apose.glb --output assets\3d\characters\boy_protagonist_unrigged.fbx --mode character --height 1.45 --target-tris 8000
```

**Bearded Villager Mentor (`1.82m` tall, `.fbx` for Mixamo):**
```powershell
& "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" --background --python tools\ai_3d_pipeline\blender_optimize_glb.py -- --input raw_mentor_apose.glb --output assets\3d\characters\villager_mentor_unrigged.fbx --mode character --height 1.82 --target-tris 8000
```

> **Tip:** If an AI mesh has broken/messy non-manifold geometry, add `--voxel-remesh --voxel-size 0.015 --bake-textures` to rebuild a watertight mesh and auto-bake Base Color + Normal maps via Cycles onto a fresh Smart UV unwrap.

---

## 4. Rigging (Mixamo / Rigify) & Dropping Into Godot 4.3

1. **Auto-Rig in Mixamo** (or Blender Rigify):
   - Upload `boy_protagonist_unrigged.fbx` to Mixamo, place Chin / Wrists / Elbows / Knees / Groin markers, and download **T-Pose / A-Pose with Skin** (`FBX Binary`).
   - Download animations (`Idle`, `Walk`, `Run`, `Jump`, `Greet`, `CarryIdle`, `CarryWalk`) as **Without Skin** (`.fbx`), or combine them in Blender's NLA Editor so all clips live inside one `.glb`.
2. **Export Combined `.glb` from Blender** (with `Export -> glTF 2.0 (.glb)`, `+Y Up`, `Apply Modifiers`, `Animation -> NLA Tracks` enabled):
   - Save boy protagonist as: `assets/3d/characters/boy_protagonist.glb`
   - Save villager mentor as: `assets/3d/characters/villager_mentor.glb`
3. **Automatic Detection & Graceful Fallback in Godot:**
   - `scripts/3d/character_rig_wrapper.gd` (`CharacterRigWrapper3D`) automatically checks `res://assets/3d/characters/<slug>.glb` first!
   - If the `.glb` is present, `Village3DPlayer.gd` (`boy_protagonist`) and `Village3DNpcAI.gd` (`villager_mentor`) load it automatically.
   - If not present yet, they fall back seamlessly to the existing `char_boy_3d` / `char_villager_3d` rig with upgraded Forward+ PBR skin/cloth materials.
4. **Animation Clip Naming in Godot 4.3:**
   - Ensure the `AnimationPlayer` inside the `.glb` exposes standard clip names: `Idle`, `Walk`, `Run`, `Jump`, `Greet`, `CarryIdle`, `CarryWalk`, `Flee`, `Roll`.
   - In Godot's **Import Dock** (`Double-click .glb -> Actions -> Animation`), set `Loop Mode = Linear` on `Idle`, `Walk`, `Run`, `CarryIdle`, `CarryWalk`, `Flee`. (`Village3DPlayer.gd` and `Village3DNpcAI.gd` also enforce loop modes at runtime.)
5. **Modular Equipment Sockets (`BoneAttachment3D`):**
   - `CharacterRigWrapper3D` automatically binds `RightHandSocket` (matching `mixamorig:RightHand`, `RightHand`, `HandR`, `hand.R`) and `HeadSocket` (matching `mixamorig:Head`, `Head`, `head`).
   - Attach equipment `.glb` files from `assets/3d/equipment/` in GDScript:
     ```gdscript
     player.rig_wrapper.attach_equipment_glb("RightHand", "belt_knife")
     player.rig_wrapper.attach_equipment_glb("Head", "wool_cap")
     ```

---

## 5. Renderer Note (`project.godot` vs `run_village_3d_poc.bat`)

- `project.godot` keeps `renderer/rendering_method="gl_compatibility"` as the workspace default so the 2D game modes (`Main.tscn`) and `tools\smoke_test.ps1` remain 100% compatible.
- `project.godot` enables `anti_aliasing/quality/msaa_3d=2` (4x MSAA for 3D viewports only; zero impact on 2D `CanvasItem` pixel art).
- `run_village_3d_poc.bat` and `tools\verify_village_3d_poc.ps1` launch `Village3DPoC.tscn` with `--rendering-method forward_plus`, activating `GoldenHourEnvironment`'s **SDFGI**, **Volumetric Fog**, **SSAO**, **SSIL**, **ACES Tonemapping**, and **Forward+ PBR** shaders.


---

## 5. Proven Hero-Human 6-Stage Pipeline (`build_hero_human.py`)

Raw 1-view TRELLIS.2 character meshes rebaked in Cycles produce blurry faces, dark ray-miss smudges, and noisy geometry. The **Boy Protagonist** (`88/100` live in-Godot) succeeded because it used the full **6-stage pipeline**, now automated via `data/ai_3d_humans.json` + `tools/ai_3d_pipeline/build_hero_human.py`:

1. **4-View Neutral A-Pose Turnaround Refs** (`front`, `left`, `right`, `back` on `#FFFFFF`, even studio lighting).
2. **TRELLIS.2 Coarse Base** (`run_desktop_trellis2.py` using native `birefnet_v2_dis5k_bf16` + `ImageCropToMask`).
3. **Direct3D-V3 3-Stage Voxel Sculpt** (`run_desktop_direct3d_v3.py`, `512 -> 1024 -> 1536`) for clean Pixar eyelids, lips, hair locks, and 5-finger hands.
4. **Detail-Preserving `2.2mm` Watertight UV Prep** (`blender_prep_d3d_for_ultratex.py --fine-voxel 0.0022 --target-tris 32000` — **never** `--swap-hands` or coarse 6mm remesh!).
5. **4-View Multi-View UltraTex 2K Re-Texturing** (`run_desktop_ultratex.py` with Front/Left/Right/Back views -> crisp 2K Albedo + Roughness/Metallic directly on clean UVs, zero Cycles ray-miss spots).
6. **World-Harmonized Cycles-AO PBR + UV-Welded 100% Bone-Heat Rig** (`polish_character_pbr.py --profile <role> --bake-ao` + `blender_rig_ai_character.py --skip-retopo`): bakes real Cycles Ambient Occlusion into the ORM Red channel, grounds studio brightness into our Flemish golden-hour gamut, activates ORM AO + warm rim in `scripts/3d/character_rig_wrapper.gd`, and binds 100% Bone-Heat weights with relaxed asymmetric `Idle` arms.

```powershell
# Inspect stage readiness for all humans:
python tools/ai_3d_pipeline/build_hero_human.py --status

# Upgrade all supporting NPCs to Boy quality once gpu-desktop tunnel (127.0.0.1:8188) is live:
python tools/ai_3d_pipeline/build_hero_human.py --slug villager_mentor town_woman town_guard

# Re-run local Cycles-AO lookdev + rig only (no GPU required):
python tools/ai_3d_pipeline/build_hero_human.py --slug boy_protagonist --local-only --force-local
```

---

## 6. Hybrid / Procedural 4-Stage Golden Dragons (`build_village_dragon_4stages.py`)

Pure AI 3D meshes struggle with thin bat-wing membranes, quadruped articulation, and style consistency across 4 growth stages. Instead, `tools/blender/build_village_dragon_4stages.py` builds all 4 canonical growth stages (`dragon_stage1_hatchling.glb` .. `dragon_stage4_sovereign.glb`) with clean, hole-free, subdivision-smoothed obsidian-black + royal-gold anatomy, 37-bone `DragonRig`, articulated `Jaw`, and 7 smooth NLA clips — plus an optional `--ai-head <sculpted_head.glb>` hybrid grafting hook:

```powershell
# Rebuild all 4 stylized growth stages locally (zero GPU needed):
& "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" --background --python tools\blender\build_village_dragon_4stages.py -- --stage 0 --out-dir assets/3d/dragons --qa-dir tools/ai_3d_pipeline/qa/hybrid_dragons

# Optional hybrid mode: graft a Direct3D-V3 + UltraTex sculpted dragon head onto Stage 4's clean procedural body:
& "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" --background --python tools\blender\build_village_dragon_4stages.py -- --stage 4 --ai-head tools/ai_3d_pipeline/textured/dragon_s4_head_utx.glb --out-dir assets/3d/dragons
```
