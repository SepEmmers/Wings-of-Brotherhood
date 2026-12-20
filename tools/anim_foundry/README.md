# AnimFoundry — Local RTX 3070 Ti Video-to-3D & Studio Mocap Pipeline

**AnimFoundry** replaces procedural sine-wave animations in *Wings of the Brotherhood* with real 3D skeletal motion extracted from **real-life videos / YouTube clips** (on your **RTX 3070 Ti**) or **studio optical BVH mocap**, automatically cleaned, loop-closed, retargeted onto WotB's 20-bone Blender 4.5 characters, and synced straight into Godot 4.3 `.glb` files.

---

## One-Time Setup (Already Done)

```powershell
powershell -ExecutionPolicy Bypass -File tools\anim_foundry\setup_foundry.ps1
```

Installs PyTorch CUDA 12.4, `onnxruntime-gpu`, `rtmlib` (Wholebody 133-keypoint tracker), `yt-dlp`, and **MotionBERT (`DSTformer` — `FT_MB_lite_MB_ft_h36m_global_lite`)** into `tools/anim_foundry/.venv/`.

---

## Common Commands

### 1. Extract 3D Animation From Any Local Video (Phone Clip / Reference MP4)
```powershell
tools\anim_foundry\.venv\Scripts\python.exe tools\anim_foundry\anim_foundry.py from-video `
  --video "C:\path\to\my_climb_or_run.mp4" `
  --clip-name VaultCustom `
  --in-place --loop --install --rebuild-glb
```

### 2. Extract 3D Animation Directly From a YouTube / Web URL (with Trim)
```powershell
tools\anim_foundry\.venv\Scripts\python.exe tools\anim_foundry\anim_foundry.py from-video `
  --url "https://www.youtube.com/watch?v=VIDEO_ID" `
  --start 12.0 --end 15.5 `
  --clip-name ParkourVault `
  --in-place --install --rebuild-glb
```
- Add `--override-core` (with a core clip name like `Walk`, `Run`, `Greet`, `Shove`, `Flee`) to replace one of the built-in core clips instead of adding an extra clip under `data/mocap_clips/extra/`.
- Outputs both `.motion.json` (used by Blender 4.5) and `.bvh` (in `tools/anim_foundry/outputs/`).

### 3. Convert Any External Studio `.bvh` File (Mixamo, CMU, Bandai Namco, Rokoko)
```powershell
tools\anim_foundry\.venv\Scripts\python.exe tools\anim_foundry\anim_foundry.py from-bvh `
  --bvh "C:\path\to\motion.bvh" `
  --clip-name Run `
  --in-place --loop --auto-cycle --install --override-core --rebuild-glb
```

### 4. Re-Sync Curated Studio Optical Mocap Pack & Rebuild Godot `.glb`s
```powershell
tools\anim_foundry\.venv\Scripts\python.exe tools\anim_foundry\anim_foundry.py sync-library --rebuild-glb
```

### 5. List Installed Clips
```powershell
tools\anim_foundry\.venv\Scripts\python.exe tools\anim_foundry\anim_foundry.py list-clips
```

---

## Tips for Best Video-to-3D Results
- **Clean camera angle:** Side-3/4 or front-3/4 view with the whole body visible (head to feet) gives the cleanest 3D joint recovery.
- **Short focused trims:** Use `--start` and `--end` to isolate just the 2–5 second action you want.
- **Character masks:** `char_watchman_3d` automatically preserves his halberd (Right Hand) and lantern (Left Hand) while inheriting real mocap hips/torso/legs; `char_villager_3d` automatically scales stride (`0.78x`) for skirt clearance.
