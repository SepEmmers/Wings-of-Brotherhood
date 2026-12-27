# Wings of the Brotherhood — Agent Guide

Original dark-medieval HD-2D Action-Adventure Sandbox RPG set across **Medieval Flanders, Brabant, and the Meuse Borderlands** (Godot 4.3).

## 1. Canonical Docs (Read Only What Your Task Needs)
- **Fast Code Index:** `docs/CODE_MAP.md` (refresh via `python tools/gen_code_map.py`) — start here before reading `docs/ARCHITECTURE.md`.
- **Sandbox Blueprint (Primary Design):** `docs/SANDBOX_PIVOT_MASTER_PLAN.md` (post-Leuven farm/dragon sandbox, TOTK physics, GTA witness/notoriety AI, automation empire; supersedes playable Anna segments).
- **Narrative & Lore (read for story/dialogue tasks):** `docs/game story.txt`, `docs/LORE_COMPENDIUM.md`, `docs/GAME_DESIGN_DOCUMENT.md`, `.agents/rules/story-and-lore-continuity.md`.
- **World & Active Queues:** `docs/WORLD_TOPOLOGY.md` (portals/spawns), `docs/SPRITE_TRACKER.md` (`- [ ]` placeholders; archive in `docs/archive/`), `docs/ENVIRONMENTAL_STORYTELLING.md` (`- [ ]` temp non-diegetic text; archive in `docs/archive/`).
- **Remote GPU Desktop Offload:** `docs/GPU_DESKTOP.md` (`ssh gpu-desktop` → `192.168.68.63`; SSH tunneling for Mirli AI Audio on `127.0.0.1:17494`, ComfyUI/AI 3D, and heavy Blender GPU bakes).

## 2. Core Story & Diegetic Rules
- **Setting & Canon:** Englishized place names (`Port of Bruges`, `Louvain`, `Old Heverlee`), zero *Temeraire* references. Boy's name always comes from `GameState.player_name`.
- **Golden Dragon Look:** Retains its **obsidian-black scale coat with luminous royal-gold filigree/wing spars/ember seams** across all 4 growth stages (never broadly yellow-gold).
- **Words Only Where Real-Life Words Exist:** Spoken/telepathic dialogue and real-world writing (signs, decrees, diaries, maps) only. Log any temporary solo self-talk, toast box, mute-dragon caption, or non-sign label as `- [ ]` in `docs/ENVIRONMENTAL_STORYTELLING.md`.
- **No Hand-Holding:** Never put keybind spoilers (`[F]`, `[V]`, `[C]`, `[M]`, `[E]`) or explicit puzzle recipes inside dialogue or telepathy.

## 3. Visual & Asset Standards
- **HD-2D-First (New Features):** Build new visuals for HD-2D (`scripts/hd2d/*`: 3D diorama meshes + Y-billboarded `Sprite3D`s). 2D `*Draw.gd` views only need lightweight placeholder shapes for new features.
- **Pixel Art & Modular Kits:** Enforce `CanvasItem.TEXTURE_FILTER_NEAREST` and the 32-color palette (`.agents/rules/pixel-art-and-visuals.md`). Prefer modular kits (`kit_buildings.py`, `kit_npcs.py`, `kit_boy_carry.py` + `PlayerBoy.CARRY_PROPS`). For unique non-kit assets, add a simple-box placeholder in `.agents/skills/pixel-art-generator/scripts/sprite_placeholders.py`, log `- [ ]` in `docs/SPRITE_TRACKER.md`, and run `generate_pixel_assets.py`.
- **Legacy 2D Region Performance:** Follow `.agents/skills/performance-audit/SKILL.md` (`RegionBase` static ground chunks, batched water, camera/light culling, `PixelAssets.get_tex_flipped`).

## 4. Context & Token Efficiency Rules
- **Search First, Read Slices:** Locate symbols with `docs/CODE_MAP.md` or `Select-String`, then read targeted `StartLine`/`EndLine` windows (`80–150` lines) instead of reading large files whole.
- **Exclude Heavy Folders:** Skip `tools/w64devkit`, `tools/godot`, `tools/audit_shots`, `.godot`, and `__pycache__` in all recursive searches.
- **Targeted Visual Audits Last:** Batch code edits before taking screenshots. Run `tools\capture_audit.ps1 -Filter <1–3 relevant HD-2D shot_ids>` at the end and inspect **only** the newly written `CAPTURED:` PNGs with `read_file` for quick checks. For big visual milestones (full scenes, major regions, landmark/asset overhauls), pass the `CAPTURED:` PNGs to a fresh, unbiased subagent instead. Reserve unfiltered full audits for milestone checkpoints.
- **Right-Sized Bookkeeping:** Update `docs/WORLD_TOPOLOGY.md` + `ForestMapPanel.gd` when portals/regions change, and run `python tools/gen_code_map.py` when adding/moving scripts. Sync `bruges_map_builder.html` only when explicitly working on the map builder.

## 5. Automation-First ("Lazy Engineer") Leverage
- **Quality Always Wins Over Automation:** Only use automation when it matches or improves visual, architectural, and gameplay quality — never let procedural scripts, batch generators, or shortcuts compromise craft, flatten silhouettes, or make hero landmarks feel generic or cramped. Hand-craft hero landmarks and bespoke compositions whenever automation would fall short.
- **Think Long-Term Leverage First:** Before doing any manual or repetitive task (tweaking coordinates, hand-fixing Z-fighting, writing one-off building scripts, manually flushing Godot caches), ask whether an automated pipeline hook, parametric generator, or data-driven JSON config will eliminate the whole class of work permanently.
- **Fix Classes, Not Instances:** Put geometry hygiene (Z-fighting auto-resolution, bevels, AO, `-colonly` proxies, Godot re-import) inside shared pipeline hooks (`tools/blender/blender_kit_utils.py`, `tools/blender_build_and_sync.ps1`) instead of ad-hoc manual edits.
- **Data-Driven Over Hardcoded:** Author new 3D buildings via JSON recipes (`data/buildings/flemish_recipes.json` → `tools/blender/build_house_from_recipe.py`) and 3D settlement placements via `data/village_poc_layout.json` (1-line `"glb"` placeholder swaps + `[F6]` live reload in Drone Mode).
- **One-Command Sync:** Always rebuild/sync 3D GLBs with `powershell -ExecutionPolicy Bypass -File tools\blender_build_and_sync.ps1` instead of manually chaining Blender export, `.godot/imported` cleanup, and Godot import.
- **Audio & GPU Offload:** Author SFX/ambience prompts in `data/audio/sound_manifest.json` and render neural 44.1 kHz stereo foley + Godot `AudioStreamRandomizer` `.tres` banks via the GPU desktop Mirli tunnel (`tools/audio/connect_gpu_mirli.ps1` → `python tools/audio/overhaul_audio.py`). See `docs/GPU_DESKTOP.md` whenever any task benefits from GPU compute.

## 6. Engineering, Verification, Git & Playtesting
- **Look It Up First When Stuck (Real-Programmer Rule):** Before iterating blindly on an engine quirk, shader bug, driver artifact, or art/tech recipe (e.g., Godot 4.3 Forward+ shaders, Reverse-Z depth, Vulkan/iGPU issues, stylized water/lighting, shadow bias), immediately look it up via `search_web`, `context7-docs`, or `search_marketplace` for proven solutions, official docs, and existing skills/plugins. One 5-second lookup beats five blind trial-and-error passes.
- **Single Source of Truth:** Wire state/flags in `scripts/GameState.gd`, load textures via `PixelAssets`, audio via `SoundManager`, and register every new scene/act/major beat in `[F1]` Playtest Menu (`scripts/data/PlaytestPresets.gd`). See `.agents/rules/architecture-and-maintainability.md` for file lanes and size guardrails.
- **Unbiased Subagent Review for Major Work:** Quick sanity checks (small tweaks, 1–3 targeted screenshots, minor edits) can be checked directly to save tokens. Never self-grade **big deliverables** — for full scenes, major region/environment builds, hero 3D assets, milestone visual audits, or large feature overhauls, always delegate inspection to a fresh, unbiased subagent (`invoke_subagent`) using `Model: "Gemini Neon (Medium)"` or `"Gemini Neon (High)"` (or `"Gemini Carbon (High)"` for the densest multi-shot visual/spatial milestone audits), given only the target artifacts (e.g., `CAPTURED:` PNG paths or changed files) and objective acceptance criteria, without leading commentary or your own justification.
- **Verification (`game-verifier` skill & `docs/DEBUGGING.md`):** After `.gd`/`.tscn` edits, run `powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1` (`ERRORS=0`), plus filtered `tools\capture_audit.ps1` (supports `-Aerial` / `-NoFog`) for visual/region/UI changes (self-check quick tweaks; use an unbiased subagent for full scenes and major visual work). See `docs/DEBUGGING.md` for gameplay/world audits (`tools\audit_world.ps1`, `tools\audit_canals.ps1`).
- **Git Hygiene:** After verification passes, inspect `git status -s` / `git diff --stat`, stage only your feature's files (`git add <paths>`), create one descriptive atomic local commit, and report the commit hash. Never push or rewrite history unless asked.
- **Final Reply Polish:** Include a concise **"What's New to Playtest"** section (`run_game.bat`, `[F1]` presets, controls, plus headless-only notes) and proactively pitch concrete high-craft indie polish ideas when relevant.
