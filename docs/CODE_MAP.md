# Compact Code Map (`scripts/`)

> Auto-generated fast lookup index (`python tools/gen_code_map.py`).
> **Token-saving rule:** Search this map or `Select-String` first to find the exact file, then read only the needed line range (`StartLine`/`EndLine`). Deep subsystem specs remain in `docs/ARCHITECTURE.md`.

## `scripts/` (6)
- `GameState.gd` (1699L) — Global story, non-linear quest flags, knot progression, and bestiary sta
- `GameUI.gd` (921L) — Centralized medieval parchment UI coordinator owning HUD, Title Prompt
- `KnotMinigame.gd` (482L) — `KnotMinigame` — Interactive 2-stage Mouse-Only Medieval Knotting Minigame
- `Main.gd` (1001L) — Native Full-3D Main Game Director for Wings of the Brotherhood
- `PixelAssets.gd` (814L) — Shared palette-locked pixel-art texture cache, 9-slice medieval UI style
- `SoundManager.gd` (1397L) — Autoload audio manager supporting Godot AudioStreamRandomizer banks (.tr

## `scripts/3d/` (3)
- `character_rig_wrapper.gd` (267L) — `CharacterRigWrapper3D` — Modular 3D Character & Prop Loader with graceful procedural fallback and
- `golden_hour_environment.gd` (216L) — `GoldenHourEnvironment` — Reusable Forward+ Golden-Hour WorldEnvironment & DirectionalLight3D rig
- `procedural_materials.gd` (348L) — `ProceduralMaterials3D` — Reusable PBR Material Library for procedural code-generated Flemish arch

## `scripts/data/` (11)
- `BurnoutDialogueData.gd` (260L) — `BurnoutDialogueData` — Grounded 15th-century Flemish burnout dialogue choices (Book I -> Louvai
- `DialogueOverrides.gd` (90L) — `DialogueOverrides` — Runtime dialogue override loader for edits made in the In-Browser Dialog
- `FarmCatalog.gd` (349L) — `FarmCatalog` — Canonical Milestone F1 definitions for Brabant Farmstead hub stations
- `ItemCatalog.gd` (197L) — `ItemCatalog` — Canonical metadata catalog (16x16 pixel icon, category badge, lore & eff
- `JournalLoreData.gd` (255L) — `JournalLoreData` — Narrative formatting helpers for the Boy's Diary, Field Bestiary, and Kn
- `KnotCatalog.gd` (70L) — `KnotCatalog` — Canonical knot progression order, gameplay parameters, and pegboard geom
- `PlaytestPresets.gd` (563L) — `PlaytestPresets` — Single source of truth for the [F1] Playtest Jump Menu (Full-3D Main Gam
- `PlaytestPresetsBook2.gd` (689L) — Book II+ ("The Golden Heir") presets and state setup delegated by Playte
- `SettingsConfig.gd` (351L) — fns: `ensure_default_input_actions, reset_controls_to_defaults, get_action_primary_keycode`
- `WorldMapLeadsData.gd` (473L) — `WorldMapLeadsData` — Wave A4: Single Source of Truth for Diegetic Story Leads, Wax-Seal Map P
- `WorldRealmChartData.gd` (292L) — `WorldRealmChartData` — Canonical Macro Geography & Campaign Charter for Medieval Flanders

## `scripts/foliage/` (6)
- `ChunkedGrassSpawner3D.gd` (371L) — `ChunkedGrassSpawner3D` — Spatially-chunked MultiMeshInstance3D Grass & Wildflower Spawner (@tool
- `ChunkedTreeSpawner3D.gd` (422L) — `ChunkedTreeSpawner3D` — Flight-Ready Hierarchical Tree LOD (HLOD) & 6-Triangle Shadow Proxy Spaw
- `FlightGrassRing3D.gd` (537L) — `FlightGrassRing3D` — Multi-Tier Frustum-Culled Concentric Clipmap GPU Grass, Clover & Wildflo
- `FoliageMeshLibrary.gd` (1045L) — `FoliageMeshLibrary` — Procedural ArrayMesh & Silhouette Texture Library for the Seamless Folia
- `FoliagePipelineTest.gd` (451L) — Self-contained Flight-Ready Foliage Pipeline Showcase (Godot 4.3 Forward
- `FoliageTerrainSampler.gd` (403L) — `FoliageTerrainSampler` — Unified Terrain Height, Normal, Albedo & Biome Sampler + LUT Texture Bak

## `scripts/systems/` (6)
- `CityHeatHelper.gd` (137L) — `CityHeatHelper` — City Bounty Heat & Concealment Manager (Book II walled towns)
- `FarmHomesteadManager.gd` (782L) — `FarmHomesteadManager` — Milestone F1 Brabant Farmstead manager: handles persistent crop plot lif
- `FarmLivestockHoardHelper.gd` (300L) — `FarmLivestockHoardHelper` — Milestone F2 Brabant Farmstead manager: handles fenced livestock pens
- `SaveManager3D.gd` (91L) — `SaveManager3D` — Full-3D JSON persistence manager for Wings of the Brotherhood
- `WorldCaperDirector.gd` (494L) — `WorldCaperDirector` — Canonical Open-World Main Story & Optional Side-Caper Director
- `WorldClockWeather.gd` (426L) — `WorldClockWeather` — Phase 5 Living World continuous day-night clock & organic weather contro

## `scripts/tools/` (7)
- `DebugBugReportModal.gd` (642L) — Fast 1-key in-game Bug / Problem Reporter modal for Debug Playthrough Mo
- `DebugFrametimeGraph.gd` (53L) — Lightweight real-time frametime bar graph widget for Debug Playthrough M
- `DebugFrametimeProfiler3D.gd` (487L) — High-precision frametime spike profiler & session telemetry logger for D
- `DebugHitboxVisualizer3D.gd` (560L) — Live 3D Hitbox, Collider, Trigger, Chemistry & AI Wireframe Visualizer f
- `DebugPlaythroughMode3D.gd` (1539L) — Full Debug Playthrough Mode for Wings of the Brotherhood (Full-3D)
- `Main3DSmokeRunner.gd` (638L) — `Main3DSmokeRunner` — Automated headless smoke verifier (`--smoke-3d-main`) and visual capture
- `ToonVisualSlice.gd` (645L) — Real-Time Godot 4.3 Stylized Painterly 3D Visual Slice ("Port of Bruges

## `scripts/ui/` (22)
- `BootLoadingOverlay.gd` (194L) — `BootLoadingOverlay` — Animated obsidian-and-gold medieval boot loading screen shown immediatel
- `BorderBannerPanel.gd` (100L) — Non-blocking carved oak & brass archway signboard shown briefly after cr
- `ButcherMinigamePanel.gd` (473L) — `ButcherMinigamePanel` — Physical Mouse Meat-Slicing Butcher Minigame (Phase 2/3 Sanctuary feedin
- `CampfirePanel.gd` (174L) — `CampfirePanel` — Overland Campfire Rest, Hatchling Feed (via ButcherMinigamePanel) & Kest
- `CharacterInventoryPanel.gd` (541L) — Character sheet & 12-slot oilskin satchel grid tab inside JournalModal
- `DialogueBox.gd` (578L) — Compact stylized medieval portrait dialogue box with ethereal Mind-Voice
- `DragonNamePanel.gd` (116L) — `DragonNamePanel` — Compact parchment modal for naming the Golden Hatchling upon emergence
- `FailureScreenPanel.gd` (191L) — Dedicated modal screen for Combat/Fatal Defeat ("YOU DIED") and Stealth/
- `FarmBuildPanel.gd` (1182L) — `FarmBuildPanel` — Brabant Mill Farmstead Homestead Ledger UI (Milestones F1 & F2 — Polishe
- `ForestMapPanel.gd` (1170L) — RDR2-Primary + GTA 6-Polished Interactive Full-Bleed Cartographic Atlas
- `HudOverlay.gd` (553L) — Minimal Zelda-like HUD overlay: top-left crimson pixel hearts (+ context
- `ItemAcquireBanner.gd` (170L) — `ItemAcquireBanner` — Zelda Ocarina of Time-style item acquisition fanfare banner with rotatin
- `JournalModal.gd` (108L) — 4-Tab Character Sheet, Satchel Inventory, Boy's Diary, Field Bestiary, &
- `KnotRadialWheel3D.gd` (131L) — Medieval Rope & Knot Radial Selector Wheel (GTA / RDR2 style)
- `MasonCraneMinigamePanel.gd` (378L) — `MasonCraneMinigamePanel` — Interactive Sint-Pieterskerk Timber Crane Block-Stacking Minigame
- `ParchmentNotePanel.gd` (139L) — `ParchmentNotePanel` — Aged-vellum diegetic document modal for physical notes, harbor boards, w
- `PauseMenuPanel.gd` (149L) — fns: `setup_panel, apply_post_theme_fixes, open_pause`
- `PlaytestMenuPanel.gd` (663L) — [F1] Chapter-Split Playtest & Debug Menu driven by PlaytestPresets
- `SettingsPanel.gd` (929L) — fns: `setup_panel, open_settings, close_settings`
- `TimeSkipPanel.gd` (126L) — Non-blocking floating era stamp overlay for animated time-skip montage s
- `TitleScreenPanel.gd` (561L) — fns: `setup_panel, apply_post_theme_fixes, show_main_menu`
- `WorldRealmChartDraw.gd` (1303L) — `WorldRealmChartDraw` — RDR2-Primary + GTA 6-Polished Flemish Cartographic Atlas Renderer for [M

## `scripts/village3d/` (16)
- `Village3DAnimAudit.gd` (215L) — `Village3DAnimAudit` — Smart automated biomechanical & gameplay animation audit for the Full-3D
- `Village3DAssetLoader.gd` (826L) — `Village3DAssetLoader` — Loads Blender-exported .glb assets and PBR textures for the Full-3D Vill
- `Village3DCollisionAudit.gd` (292L) — `Village3DCollisionAudit` — Strict spatial solid-object collision coverage auditor for all Full-3D r
- `Village3DDragon.gd` (1463L) — `Village3DDragon` — Articulated 3D Golden Dragon companion (canonical obsidian-black scale c
- `Village3DDroneCamera.gd` (186L) — `Village3DDroneCamera` — Free-fly 6-DOF Drone Inspection Camera for the Full-3D Village PoC
- `Village3DFoliageSystem.gd` (1025L) — `Village3DFoliageSystem` — Spatially-chunked (16x16m grass/flower cells + 32x32m crop/reed/fern cel
- `Village3DFootIK.gd` (138L) — `Village3DFootIK` — RDR2-style runtime Grounded Foot / Terrain Adaptation IK for Full-3D Vil
- `Village3DLedgeSystem.gd` (244L) — `Village3DLedgeSystem` — Registers fixed GTA 6-style graspable ledge lines across the 3D Medieval
- `Village3DNpcAI.gd` (1399L) — `Village3DNpcAI` — Living 3D Villager, Merchant, Watchman, Smuggler & Inquisitor AI
- `Village3DPlayer.gd` (1811L) — `Village3DPlayer` — GTA 6 / RDR2-inspired 3rd-person protagonist controller for the Full-3D
- `Village3DPoCMain.gd` (1326L) — Root director for the Full-3D Medieval Flemish Village Proof of Concept
- `Village3DProceduralTrees.gd` (1044L) — `Village3DProceduralTrees` — Procedural multi-species Medieval Flanders tree & bush generator for God
- `Village3DRageBridge.gd` (292L) — `Village3DRageBridge` — GDScript bridge to the native C++20 `RageEngine3D` GDExtension class
- `Village3DSettlementLayout.gd` (933L) — `Village3DSettlementLayout` — Builds the expanded 304m x 304m Medieval Flanders countryside valley
- `Village3DWorldBuilder.gd` (1435L) — `Village3DWorldBuilder` — Builds the expanded 304m x 304m Medieval Flanders countryside valley ("H
- `Village3DZFightAudit.gd` (385L) — `Village3DZFightAudit` — Automated geometric Z-fighting detector for the Full-3D Village PoC

## `scripts/world3d/` (37)
- `BorderPortal3D.gd` (416L) — `BorderPortal3D` — Reusable Flemish stone-and-oak overworld travel landmark
- `BrabantFarm3D.gd` (2097L) — `BrabantFarm3D` — Wave 3B — Brabant Farmstead, Livestock, Automation & Rube Goldberg Defen
- `BrabantFensBuilder3D.gd` (2672L) — `BrabantFensBuilder3D` — Builds the flagship 384m x 384m "Brabant Mill-Weir & Reed-Fens" 3D map
- `BrabantFensRegion3D.gd` (1213L) — `BrabantFensRegion3D` — Flagship Playable Full-3D Sandbox Region: "Brabant Mill-Weir & Reed-Fens
- `BrabantTerrainMath3D.gd` (316L) — `BrabantTerrainMath3D` — Single source of truth for ALL terrain height, river, millrace, road, an
- `BrugesChapter1Controller3D.gd` (1011L) — `BrugesChapter1Controller3D` — Full Chapter 1 (Port of Bruges — Smoke Over Flanders) story progression
- `CorridorTraffic3D.gd` (725L) — `CorridorTraffic3D` — Traveling Steenweg Caravans & Roadside Encounters along Corridors A, B
- `DiegeticPrompt3D.gd` (976L) — `DiegeticPrompt3D` — Zero-clutter, 100% word-free medieval world-space affordance system
- `DragonPartnerController3D.gd` (359L) — `DragonPartnerController3D` — GTA 6-Inspired Companion / Partner AI Controller for the Golden Dragon (
- `FarmAndHoard3D.gd` (295L) — `FarmAndHoard3D` — West Farmstead 3D Crop Beds & Growing Physical 3D Dragon Shiny Hoard Mou
- `GhentKorenleiBuilder3D.gd` (2213L) — `GhentKorenleiBuilder3D` — Builds the flagship 280m x 280m "Ghent Korenlei & Gravensteen" Full-3D m
- `GhentKorenleiRegion3D.gd` (858L) — `GhentKorenleiRegion3D` — Flagship Playable Full-3D Urban Canal Region: "Ghent Korenlei & Gravenst
- `GhentTerrainMath3D.gd` (292L) — `GhentTerrainMath3D` — Single source of truth for ALL heights, River Leie canal geometry, Grave
- `HeverleeValleyRegion3D.gd` (466L) — `HeverleeValleyRegion3D` — Playable Full-3D Main Game Region: "Heverlee Mill-Crossroads"
- `InteriorManager3D.gd` (477L) — `InteriorManager3D` — Manages seamless walk-in 3D interiors & GTA-style walk-through PushDoor3
- `LivingWorld3D.gd` (637L) — `LivingWorld3D` — Region-agnostic Full-3D Living World director
- `MaterialChemistry3D.gd` (571L) — `MaterialChemistry3D` — TOTK-inspired IRL-faithful medieval material & elemental chemistry engin
- `NavMeshBuilder3D.gd` (108L) — `NavMeshBuilder3D` — Runtime 3D NavigationMesh baker for diorama regions (Godot 4.3 Forward+)
- `OrganicCrime3D.gd` (1106L) — `OrganicCrime3D` — Region-agnostic Full-3D organic crime, heat, and stealth-tool system
- `OverworldCorridors3D.gd` (1748L) — `OverworldCorridors3D` — Continuous GTA-style open-world countryside connecting all 4 playable 3D
- `PlayerCombat3D.gd` (533L) — `PlayerCombat3D` — Full-3D Player Melee Combat, Stamina, I-Frames, and Procedural Dock Knif
- `PortOfBrugesBuilder3D.gd` (828L) — `PortOfBrugesBuilder3D` — Full-3D Chapter 1 Environment Builder: Port of Bruges (Zwin Estuary & Ha
- `PortOfBrugesRegion3D.gd` (1062L) — `PortOfBrugesRegion3D` — Playable Full-3D Chapter 1: Port of Bruges & The Missing Night (Book I —
- `PushDoor3D.gd` (339L) — `PushDoor3D` — GTA-style walk-through hinged oak physics door
- `RiverBargeVoyage3D.gd` (798L) — `RiverBargeVoyage3D` — Real-Time Physical RDR-Style River Barge Voyage across the Flemish Water
- `SandboxPhysics3D.gd` (862L) — `SandboxPhysics3D` — TOTK-style Full-3D systemic physics layer for Wings of the Brotherhood
- `SeamlessOverworld3D.gd` (2361L) — `SeamlessOverworld3D` — GTA-style One-Map Seamless Open World Host for Wings of the Brotherhood
- `StoryDirector3D.gd` (1284L) — `StoryDirector3D` — Data-driven GTA 6-style 3D Story, Lead Discovery, Kestrel Mail, Bartel U
- `SystemicRegionPack3D.gd` (211L) — `SystemicRegionPack3D` — Unified single-source-of-truth attachable GTA6/RDR2/TOTK Systemic Freedo
- `SystemicWorldBus3D.gd` (231L) — `SystemicWorldBus3D` — Unified per-region systemic event & spatial registry hub
- `TitheCaper3D.gd` (231L) — `TitheCaper3D` — First Multi-Approach Full-3D Open-World Caper
- `WorldAtlas3D.gd` (433L) — `WorldAtlas3D` — Canonical Full-3D Kingdom World Atlas for Medieval Flanders, Brabant & M
- `WorldCapers3D.gd` (878L) — `WorldCapers3D` — Canonical Full-3D Open-World Capers Director for Brabant Mill-Weir & Ree
- `WorldCleanupCrew3D.gd` (174L) — `WorldCleanupCrew3D` — In-universe medieval repair & cleanup crew manager
- `WorldClock3D.gd` (578L) — `WorldClock3D` — Living 24-hour 3D Day/Night Clock & Flemish Weather Atmosphere synced to
- `WorldRegion3D.gd` (63L) — `WorldRegion3D` — Base class for modular native Full-3D Kingdom regions (`heverlee_valley`
- `WorldToys3D.gd` (645L) — `WorldToys3D` — Region-agnostic Full-3D Medieval Sandbox Toybox
