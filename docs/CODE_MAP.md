# Compact Code Map (`scripts/`)

> Auto-generated fast lookup index (`python tools/gen_code_map.py`).
> **Token-saving rule:** Search this map or `Select-String` first to find the exact file, then read only the needed line range (`StartLine`/`EndLine`). Deep subsystem specs remain in `docs/ARCHITECTURE.md`.

## `scripts/` (6)
- `GameState.gd` (1556L) — Global story, non-linear quest flags, knot progression, and bestiary sta
- `GameUI.gd` (903L) — Centralized medieval parchment UI coordinator owning HUD, Title Prompt
- `KnotMinigame.gd` (482L) — `KnotMinigame` — Interactive 2-stage Mouse-Only Medieval Knotting Minigame
- `Main.gd` (750L) — Native Full-3D Main Game Director for Wings of the Brotherhood
- `PixelAssets.gd` (814L) — Shared palette-locked pixel-art texture cache, 9-slice medieval UI style
- `SoundManager.gd` (1397L) — Autoload audio manager supporting Godot AudioStreamRandomizer banks (.tr

## `scripts/3d/` (3)
- `character_rig_wrapper.gd` (255L) — `CharacterRigWrapper3D` — Modular 3D Character & Prop Loader with graceful procedural fallback and
- `golden_hour_environment.gd` (214L) — `GoldenHourEnvironment` — Reusable Forward+ Golden-Hour WorldEnvironment & DirectionalLight3D rig
- `procedural_materials.gd` (348L) — `ProceduralMaterials3D` — Reusable PBR Material Library for procedural code-generated Flemish arch

## `scripts/data/` (10)
- `BurnoutDialogueData.gd` (273L) — `BurnoutDialogueData` — Satirical "Burnout / Intrusive Thought" dialogue choices (Book I -> Leuv
- `DialogueOverrides.gd` (90L) — `DialogueOverrides` — Runtime dialogue override loader for edits made in the In-Browser Dialog
- `FarmCatalog.gd` (349L) — `FarmCatalog` — Canonical Milestone F1 definitions for Brabant Farmstead hub stations
- `ItemCatalog.gd` (197L) — `ItemCatalog` — Canonical metadata catalog (16x16 pixel icon, category badge, lore & eff
- `JournalLoreData.gd` (255L) — `JournalLoreData` — Narrative formatting helpers for the Boy's Diary, Field Bestiary, and Kn
- `KnotCatalog.gd` (70L) — `KnotCatalog` — Canonical knot progression order, gameplay parameters, and pegboard geom
- `PlaytestPresets.gd` (435L) — `PlaytestPresets` — Single source of truth for the [F1] Playtest Jump Menu (Full-3D Main Gam
- `PlaytestPresetsBook2.gd` (689L) — Book II+ ("The Golden Heir") presets and state setup delegated by Playte
- `SettingsConfig.gd` (351L) — fns: `ensure_default_input_actions, reset_controls_to_defaults, get_action_primary_keycode`
- `WorldRealmChartData.gd` (292L) — `WorldRealmChartData` — Canonical Macro Geography & Campaign Charter for Medieval Flanders

## `scripts/foliage/` (6)
- `ChunkedGrassSpawner3D.gd` (371L) — `ChunkedGrassSpawner3D` — Spatially-chunked MultiMeshInstance3D Grass & Wildflower Spawner (@tool
- `ChunkedTreeSpawner3D.gd` (422L) — `ChunkedTreeSpawner3D` — Flight-Ready Hierarchical Tree LOD (HLOD) & 6-Triangle Shadow Proxy Spaw
- `FlightGrassRing3D.gd` (527L) — `FlightGrassRing3D` — Multi-Tier Frustum-Culled Concentric Clipmap GPU Grass, Clover & Wildflo
- `FoliageMeshLibrary.gd` (986L) — `FoliageMeshLibrary` — Procedural ArrayMesh & Silhouette Texture Library for the Seamless Folia
- `FoliagePipelineTest.gd` (451L) — Self-contained Flight-Ready Foliage Pipeline Showcase (Godot 4.3 Forward
- `FoliageTerrainSampler.gd` (292L) — `FoliageTerrainSampler` — Unified Terrain Height, Normal, Albedo & Biome Sampler + LUT Texture Bak

## `scripts/systems/` (6)
- `CityHeatHelper.gd` (137L) — `CityHeatHelper` — City Bounty Heat & Concealment Manager (Book II walled towns)
- `FarmHomesteadManager.gd` (782L) — `FarmHomesteadManager` — Milestone F1 Brabant Farmstead manager: handles persistent crop plot lif
- `FarmLivestockHoardHelper.gd` (300L) — `FarmLivestockHoardHelper` — Milestone F2 Brabant Farmstead manager: handles fenced livestock pens
- `SaveManager3D.gd` (91L) — `SaveManager3D` — Full-3D JSON persistence manager for Wings of the Brotherhood
- `WorldCaperDirector.gd` (385L) — `WorldCaperDirector` — Canonical Open-World Main Story & Optional Side-Caper Director
- `WorldClockWeather.gd` (426L) — `WorldClockWeather` — Phase 5 Living World continuous day-night clock & organic weather contro

## `scripts/tools/` (2)
- `Main3DSmokeRunner.gd` (580L) — `Main3DSmokeRunner` — Automated headless smoke verifier (`--smoke-3d-main`) and visual capture
- `ToonVisualSlice.gd` (645L) — Real-Time Godot 4.3 Stylized Painterly 3D Visual Slice ("Port of Bruges

## `scripts/ui/` (21)
- `BootLoadingOverlay.gd` (194L) — `BootLoadingOverlay` — Animated obsidian-and-gold medieval boot loading screen shown immediatel
- `BorderBannerPanel.gd` (100L) — Non-blocking carved oak & brass archway signboard shown briefly after cr
- `ButcherMinigamePanel.gd` (473L) — `ButcherMinigamePanel` — Physical Mouse Meat-Slicing Butcher Minigame (Phase 2/3 Sanctuary feedin
- `CampfirePanel.gd` (174L) — `CampfirePanel` — Overland Campfire Rest, Hatchling Feed (via ButcherMinigamePanel) & Kest
- `CharacterInventoryPanel.gd` (541L) — Character sheet & 12-slot oilskin satchel grid tab inside JournalModal
- `DialogueBox.gd` (578L) — Compact stylized medieval portrait dialogue box with ethereal Mind-Voice
- `DragonNamePanel.gd` (116L) — `DragonNamePanel` — Compact parchment modal for naming the Golden Hatchling upon emergence
- `FailureScreenPanel.gd` (191L) — Dedicated modal screen for Combat/Fatal Defeat ("YOU DIED") and Stealth/
- `FarmBuildPanel.gd` (1182L) — `FarmBuildPanel` — Brabant Mill Farmstead Homestead Ledger UI (Milestones F1 & F2 — Polishe
- `ForestMapPanel.gd` (915L) — Zelda-Style Unified Open-World Topographic Map, Local/Dungeon Floor Char
- `HudOverlay.gd` (553L) — Minimal Zelda-like HUD overlay: top-left crimson pixel hearts (+ context
- `ItemAcquireBanner.gd` (170L) — `ItemAcquireBanner` — Zelda Ocarina of Time-style item acquisition fanfare banner with rotatin
- `JournalModal.gd` (108L) — 4-Tab Character Sheet, Satchel Inventory, Boy's Diary, Field Bestiary, &
- `MasonCraneMinigamePanel.gd` (378L) — `MasonCraneMinigamePanel` — Interactive Sint-Pieterskerk Timber Crane Block-Stacking Minigame
- `ParchmentNotePanel.gd` (139L) — `ParchmentNotePanel` — Aged-vellum diegetic document modal for physical notes, harbor boards, w
- `PauseMenuPanel.gd` (149L) — fns: `setup_panel, apply_post_theme_fixes, open_pause`
- `PlaytestMenuPanel.gd` (647L) — [F1] Chapter-Split Playtest & Debug Menu driven by PlaytestPresets
- `SettingsPanel.gd` (929L) — fns: `setup_panel, open_settings, close_settings`
- `TimeSkipPanel.gd` (126L) — Non-blocking floating era stamp overlay for animated time-skip montage s
- `TitleScreenPanel.gd` (561L) — fns: `setup_panel, apply_post_theme_fixes, show_main_menu`
- `WorldRealmChartDraw.gd` (565L) — `WorldRealmChartDraw` — Zelda-style Unified Open-World Topographic Map, Fast-Travel Charter &

## `scripts/village3d/` (16)
- `Village3DAnimAudit.gd` (215L) — `Village3DAnimAudit` — Smart automated biomechanical & gameplay animation audit for the Full-3D
- `Village3DAssetLoader.gd` (498L) — `Village3DAssetLoader` — Loads Blender-exported .glb assets and PBR textures for the Full-3D Vill
- `Village3DCollisionAudit.gd` (148L) — `Village3DCollisionAudit` — Automated solid-object collision coverage auditor for the Full-3D Villag
- `Village3DDragon.gd` (1330L) — `Village3DDragon` — Articulated 3D Golden Dragon companion (canonical obsidian-black scale c
- `Village3DDroneCamera.gd` (186L) — `Village3DDroneCamera` — Free-fly 6-DOF Drone Inspection Camera for the Full-3D Village PoC
- `Village3DFoliageSystem.gd` (892L) — `Village3DFoliageSystem` — Spatially-chunked (16x16m grass/flower cells + 32x32m crop/reed/fern cel
- `Village3DFootIK.gd` (138L) — `Village3DFootIK` — RDR2-style runtime Grounded Foot / Terrain Adaptation IK for Full-3D Vil
- `Village3DLedgeSystem.gd` (244L) — `Village3DLedgeSystem` — Registers fixed GTA 6-style graspable ledge lines across the 3D Medieval
- `Village3DNpcAI.gd` (1063L) — `Village3DNpcAI` — Living 3D Villager, Merchant, Watchman, Smuggler & Inquisitor AI
- `Village3DPlayer.gd` (1596L) — `Village3DPlayer` — GTA 6 / RDR2-inspired 3rd-person protagonist controller for the Full-3D
- `Village3DPoCMain.gd` (1257L) — Root director for the Full-3D Medieval Flemish Village Proof of Concept
- `Village3DProceduralTrees.gd` (971L) — `Village3DProceduralTrees` — Procedural multi-species Medieval Flanders tree & bush generator for God
- `Village3DRageBridge.gd` (292L) — `Village3DRageBridge` — GDScript bridge to the native C++20 `RageEngine3D` GDExtension class
- `Village3DSettlementLayout.gd` (932L) — `Village3DSettlementLayout` — Builds the expanded 304m x 304m Medieval Flanders countryside valley
- `Village3DWorldBuilder.gd` (1201L) — `Village3DWorldBuilder` — Builds the expanded 304m x 304m Medieval Flanders countryside valley ("H
- `Village3DZFightAudit.gd` (383L) — `Village3DZFightAudit` — Automated geometric Z-fighting detector for the Full-3D Village PoC

## `scripts/world3d/` (25)
- `BorderPortal3D.gd` (398L) — `BorderPortal3D` — Reusable Flemish stone-and-oak overworld travel landmark
- `BrabantFarm3D.gd` (2076L) — `BrabantFarm3D` — Wave 3B — Brabant Farmstead, Livestock, Automation & Rube Goldberg Defen
- `BrabantFensBuilder3D.gd` (2150L) — `BrabantFensBuilder3D` — Builds the flagship 384m x 384m "Brabant Mill-Weir & Reed-Fens" 3D map
- `BrabantFensRegion3D.gd` (1157L) — `BrabantFensRegion3D` — Flagship Playable Full-3D Sandbox Region: "Brabant Mill-Weir & Reed-Fens
- `BrabantTerrainMath3D.gd` (316L) — `BrabantTerrainMath3D` — Single source of truth for ALL terrain height, river, millrace, road, an
- `DiegeticPrompt3D.gd` (976L) — `DiegeticPrompt3D` — Zero-clutter, 100% word-free medieval world-space affordance system
- `FarmAndHoard3D.gd` (295L) — `FarmAndHoard3D` — West Farmstead 3D Crop Beds & Growing Physical 3D Dragon Shiny Hoard Mou
- `GhentKorenleiBuilder3D.gd` (1685L) — `GhentKorenleiBuilder3D` — Builds the flagship 280m x 280m "Ghent Korenlei & Gravensteen" Full-3D m
- `GhentKorenleiRegion3D.gd` (799L) — `GhentKorenleiRegion3D` — Flagship Playable Full-3D Urban Canal Region: "Ghent Korenlei & Gravenst
- `GhentTerrainMath3D.gd` (292L) — `GhentTerrainMath3D` — Single source of truth for ALL heights, River Leie canal geometry, Grave
- `HeverleeValleyRegion3D.gd` (439L) — `HeverleeValleyRegion3D` — Playable Full-3D Main Game Region: "Heverlee Mill-Crossroads"
- `InteriorManager3D.gd` (477L) — `InteriorManager3D` — Manages seamless walk-in 3D interiors & GTA-style walk-through PushDoor3
- `LivingWorld3D.gd` (557L) — `LivingWorld3D` — Region-agnostic Full-3D Living World director
- `NavMeshBuilder3D.gd` (101L) — `NavMeshBuilder3D` — Runtime 3D NavigationMesh baker for diorama regions (Godot 4.3 Forward+)
- `OrganicCrime3D.gd` (706L) — `OrganicCrime3D` — Region-agnostic Full-3D organic crime, heat, and stealth-tool system
- `PlayerCombat3D.gd` (500L) — `PlayerCombat3D` — Full-3D Player Melee Combat, Stamina, I-Frames, and Procedural Dock Knif
- `PortOfBrugesBuilder3D.gd` (695L) — `PortOfBrugesBuilder3D` — Full-3D Chapter 1 Environment Builder: Port of Bruges (Zwin Estuary & Ha
- `PortOfBrugesRegion3D.gd` (1042L) — `PortOfBrugesRegion3D` — Playable Full-3D Chapter 1: Port of Bruges & The Missing Night (Book I —
- `PushDoor3D.gd` (219L) — `PushDoor3D` — GTA-style walk-through hinged oak physics door
- `SandboxPhysics3D.gd` (674L) — `SandboxPhysics3D` — TOTK-style Full-3D systemic physics layer for Wings of the Brotherhood
- `TitheCaper3D.gd` (231L) — `TitheCaper3D` — First Multi-Approach Full-3D Open-World Caper
- `WorldAtlas3D.gd` (268L) — `WorldAtlas3D` — Canonical Full-3D Kingdom World Atlas for Medieval Flanders, Brabant & M
- `WorldCapers3D.gd` (878L) — `WorldCapers3D` — Canonical Full-3D Open-World Capers Director for Brabant Mill-Weir & Ree
- `WorldClock3D.gd` (542L) — `WorldClock3D` — Living 24-hour 3D Day/Night Clock & Flemish Weather Atmosphere synced to
- `WorldRegion3D.gd` (63L) — `WorldRegion3D` — Base class for modular native Full-3D Kingdom regions (`heverlee_valley`
