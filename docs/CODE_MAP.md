# Compact Code Map (`scripts/`)

> Auto-generated fast lookup index (`python tools/gen_code_map.py`).
> **Token-saving rule:** Search this map or `Select-String` first to find the exact file, then read only the needed line range (`StartLine`/`EndLine`). Deep subsystem specs remain in `docs/ARCHITECTURE.md`.

## `scripts/` (7)
- `GameState.gd` (1089L) — Global story, non-linear quest flags, knot progression, and bestiary sta
- `GameUI.gd` (903L) — Centralized medieval parchment UI coordinator owning HUD, Title Prompt
- `KnotMinigame.gd` (482L) — `KnotMinigame` — Interactive 2-stage Mouse-Only Medieval Knotting Minigame
- `Main.gd` (910L) — Modular Scene Director for Wings of the Brotherhood (Book I — Opening Ch
- `PixelAssets.gd` (789L) — Shared palette-locked pixel-art texture cache, 9-slice medieval UI style
- `PlayerBoy.gd` (773L) — `PlayerBoy` — 2D Top-Down Zelda-like protagonist controller with 4-directional sprites
- `SoundManager.gd` (662L) — Autoload audio manager that loads 44.1 kHz 16-bit PCM .wav files directl

## `scripts/companions/` (1)
- `HatchlingCompanion.gd` (908L) — `HatchlingCompanion` — Growing Golden Dragon companion controller across Stages 1-4 (Book II+)

## `scripts/data/` (10)
- `BurnoutDialogueData.gd` (273L) — `BurnoutDialogueData` — Satirical "Burnout / Intrusive Thought" dialogue choices (Book I -> Leuv
- `DialogueOverrides.gd` (90L) — `DialogueOverrides` — Runtime dialogue override loader for edits made in the In-Browser Dialog
- `FarmCatalog.gd` (349L) — `FarmCatalog` — Canonical Milestone F1 definitions for Brabant Farmstead hub stations
- `ItemCatalog.gd` (197L) — `ItemCatalog` — Canonical metadata catalog (16x16 pixel icon, category badge, lore & eff
- `JournalLoreData.gd` (269L) — `JournalLoreData` — Narrative formatting helpers for the Boy's Diary, Field Bestiary, and Kn
- `KnotCatalog.gd` (70L) — `KnotCatalog` — Canonical knot progression order, gameplay parameters, and pegboard geom
- `PlaytestPresets.gd` (817L) — `PlaytestPresets` — Single source of truth for the [F1] Playtest Chapter/Cutscene Jump Menu
- `PlaytestPresetsBook2.gd` (689L) — Book II+ ("The Golden Heir") presets and state setup delegated by Playte
- `SettingsConfig.gd` (333L) — fns: `ensure_default_input_actions, reset_controls_to_defaults, get_action_primary_keycode`
- `WorldRealmChartData.gd` (292L) — `WorldRealmChartData` — Canonical Macro Geography & Campaign Charter for Medieval Flanders

## `scripts/hd2d/` (66)
- `AnnaSanctuaryCh1HD2DBuilder.gd` (197L) — Procedural 3D diorama builder for Captain Anna's Sanctuary Council Hall
- `AnnaSanctuaryCh1HD2DStage.gd` (141L) — Runtime HD-2D controller for Captain Anna's Sanctuary Council Hall (`ann
- `BrabantFarmHD2DLayer.gd` (1065L) — HD-2D 3D diorama builder & runtime sync for Brabant Mill Farmstead (Mile
- `BrabantFensHD2DBuilder.gd` (617L) — Builds the 67.5m x 45.0m Octopath-style 3D diorama for Brabant Reed-Fens
- `BrabantFensHD2DStage.gd` (249L) — Runtime HD-2D controller for Brabant Reed-Fens (`brabant_fens`)
- `BrugesCityHD2DBuilder.gd` (845L) — Procedural 3D diorama builder for the Walled City of Bruges (`bruges_cit
- `BrugesCityHD2DStage.gd` (478L) — Runtime HD-2D controller for the Walled City of Bruges (`bruges_city`)
- `BrugesOutskirtsHD2DBuilder.gd` (618L) — Procedural 3D diorama builder for Bruges Coastal Outskirts (`outskirts`)
- `BrugesOutskirtsHD2DStage.gd` (196L) — Runtime HD-2D controller for Bruges Coastal Outskirts (`outskirts`)
- `CustomDungeonHD2DBuilder.gd` (227L) — Procedural 3D diorama builder for dynamic JSON dungeons (`custom_dungeon
- `CustomDungeonHD2DStage.gd` (278L) — Runtime HD-2D controller for dynamic JSON dungeons (`custom_dungeon`)
- `FrontierWildsHD2DBuilder.gd` (1009L) — Procedural 3D diorama builder for Frontier Wilds (`wilds`, 2880x2160)
- `FrontierWildsHD2DStage.gd` (259L) — Runtime HD-2D controller for Frontier Wilds (`wilds`, 2880x2160)
- `GhentCityHD2DBuilder.gd` (851L) — Procedural 3D diorama builder for The Grand Metropolis of Ghent (`ghent_
- `GhentCityHD2DStage.gd` (659L) — Runtime HD-2D stage controller for The Grand Metropolis of Ghent (`ghent
- `GhentHD2DArchitecture.gd` (1265L) — Bespoke 3D Architectural Composer & Landmark Builder for The Grand Metro
- `GhentInteriorsHD2DBuilder.gd` (547L) — Procedural 3D cutaway diorama builder for the 8-Wing Ghent Interior Suit
- `GhentInteriorsHD2DStage.gd` (340L) — Runtime HD-2D controller for the 8-Wing Ghent Cutaway Interior Suite (`g
- `HD2DBrugesCanalBasin.gd` (217L) — `HD2DBrugesCanalBasin` — Handcrafted, Watertight 3D HD-2D Architecture for the Bruges–Port Canal
- `HD2DBuildingComposer.gd` (1189L) — Faithful 3D Architectural Composer for Medieval Flemish Houses & Landmar
- `HD2DCameraRig.gd` (909L) — Modern Dual-Mode HD-2D & Over-Shoulder 3D Camera Rig for Wings of the Br
- `HD2DCombatRopeFX.gd` (869L) — 3D Combat, Rope Throw, Grapple-Winch, Enemy Telegraph & Sandbox Physics
- `HD2DDragonRig.gd` (1117L) — `HD2DDragonRig` — Dedicated HD-2D visual rig for the Golden Dragon companion across Stages
- `HD2DFlemishDrawbridge.gd` (137L) — `HD2DFlemishDrawbridge` — Medieval Flemish Counterweighted Drawbridge ("Ophaalbrug") for outside-c
- `HD2DFoliageScatter.gd` (1180L) — `HD2DFoliageScatter` — Octopath-Style HD-2D Foliage, Layered Pixel-Art Trees & Rustic Diorama S
- `HD2DLivingAtmosphere.gd` (1174L) — `HD2DLivingAtmosphere` — Universal HD-2D Living World Atmosphere, Wildlife & Weather Rig
- `HD2DMeshBatcher.gd` (1227L) — Static HD-2D mesh optimization toolkit
- `HD2DPropCatalog.gd` (402L) — Extended Faithful 3D Prop Catalog for HD-2D Dioramas
- `HD2DPropFactory.gd` (801L) — 3D Prop Factory for Octopath-Style HD-2D Dioramas
- `HD2DRegionHost.gd` (1753L) — Shared runtime host for Dual-Mode HD-2D dioramas & Over-Shoulder 3D came
- `HD2DRiverBarge.gd` (499L) — `HD2DRiverBarge` — 3D HD-2D River Barge Piers, Continuous Borderland River Channels & Real-
- `HD2DRoadConvoys.gd` (752L) — `HD2DRoadConvoys` — Ambient Wandering Road Travelers & Horse-Drawn Merchant Cart Convoys
- `HD2DShipBuilder.gd` (665L) — Sculpted 3D Medieval Hanseatic Merchant Cog (*De Zwaan*) builder for Por
- `HD2DStageBuilder.gd` (1597L) — Reusable Octopath-style HD-2D 3D diorama toolkit for Godot 4.3 (GL Compa
- `HD2DTerraceMeshBuilder.gd` (1055L) — `HD2DTerraceMeshBuilder` — Reusable Octopath-style HD-2D 3D Stepped Terrace & Diorama Geometry Buil
- `HD2DTerrainSplat.gd` (800L) — World-space RGBA terrain splatmap rasterizer & ShaderMaterial factory fo
- `HD2DWaterWildlife.gd` (707L) — `HD2DWaterWildlife` — Interactive Canal & River Wildlife for HD-2D Open World
- `HD2DWeatherArchitecture.gd` (260L) — `HD2DWeatherArchitecture` — Diegetic Weather-Aware Shop Awnings, Market Shutters, Hearth Embers & Ch
- `HD2DWorldHost.gd` (1682L) — `HD2DWorldHost` — Persistent single Open-World HD-2D 3D Host owned by Main.gd
- `LouvainCatacombsHD2DBuilder.gd` (476L) — Procedural 3D diorama builder for Louvain Abbey Cathedral & Catacombs (`
- `LouvainCatacombsHD2DStage.gd` (280L) — Runtime HD-2D controller for Louvain Abbey Cathedral & Catacombs (`louva
- `LouvainCityHD2DBuilder.gd` (789L) — Procedural 3D diorama builder for Circular Louvain ("De Kuip", `louvain`
- `LouvainCityHD2DStage.gd` (553L) — Runtime HD-2D controller for Circular Louvain (`louvain`, 2100x2100)
- `MeuseCrossroadsHD2DBuilder.gd` (686L) — Procedural HD-2D 3D diorama builder for Meuse Toll-Bridge & Noble Crossr
- `MeuseCrossroadsHD2DStage.gd` (153L) — Runtime HD-2D stage controller for Meuse Toll-Bridge & Noble Crossroads
- `OldHeverleeHD2DBuilder.gd` (487L) — Procedural 3D diorama builder for Haunted Old Heverlee Woods (`old_hever
- `OldHeverleeHD2DStage.gd` (232L) — Runtime HD-2D controller for Haunted Old Heverlee Woods (`old_heverlee`)
- `OldHeverleeShrineHD2DBuilder.gd` (609L) — Procedural 3D diorama builder for First Golden Dragon Shrine (`old_hever
- `OldHeverleeShrineHD2DStage.gd` (441L) — Runtime HD-2D controller for First Golden Dragon Shrine (`old_heverlee_s
- `PortOfBrugesHD2DBuilder.gd` (455L) — Procedural 3D diorama builder for Port of Bruges (`bruges`)
- `PortOfBrugesHD2DStage.gd` (542L) — Runtime HD-2D controller for Port of Bruges (`bruges`)
- `RageCartBuilder3D.gd` (457L) — Sculpted 3D multi-part compact Flemish Horse-Cart (textured oak/timber)
- `RageHD2DRenderer.gd` (775L) — Pure HD-2D 3D renderer for `RageRuntimeBridge` snapshots
- `RageHorseMount3D.gd` (254L) — Pixel-Art 8-Way Riding & Draft Horse Renderer + 3D Catenary Reins
- `RageProvingGroundsHD2DBuilder.gd` (220L) — Octopath-style 3D diorama builder for the RAGE Proving Grounds (`rage_pr
- `RageProvingGroundsHD2DStage.gd` (153L) — Runtime HD-2D stage controller for RAGE Proving Grounds (`rage_proving_g
- `SanctuaryHD2DBuilder.gd` (925L) — Procedural 3D diorama builder for the Brotherhood Cliffside Sanctuary (`
- `SanctuaryHD2DStage.gd` (482L) — Runtime HD-2D controller for the Brotherhood Cliffside Sanctuary (`sanct
- `VirelaiConvoyRaidHD2DBuilder.gd` (172L) — Procedural 3D diorama builder for Virelai Convoy Raid (`anna_ch1_raid`)
- `VirelaiConvoyRaidHD2DStage.gd` (597L) — Runtime HD-2D controller for Virelai Convoy Raid (`anna_ch1_raid`)
- `VirelaiFlightHD2DBuilder.gd` (164L) — Procedural 3D diorama builder for Virelai Flight (`flight`)
- `VirelaiFlightHD2DStage.gd` (683L) — Runtime HD-2D controller for Virelai Flight (`flight`)
- `WatchtowerHearthHD2DBuilder.gd` (206L) — Procedural 3D diorama builder for Watchtower Hearth (`hearth`, 1280x720
- `WatchtowerHearthHD2DStage.gd` (187L) — Runtime HD-2D controller for Watchtower Hearth (`hearth`, 1280x720 inter
- `WillemHouseHD2DBuilder.gd` (320L) — Procedural 3D diorama builder for Uncle Willem & Clara's Cottage (`house
- `WillemHouseHD2DStage.gd` (267L) — Runtime HD-2D controller for Uncle Willem & Clara's Cottage (`house`)

## `scripts/regions/` (62)
- `AnnaSanctuaryCh1Region.gd` (359L) — Book II Anna Chapter 1 Part 1 — Sanctuary Council Deception (1280x820)
- `BrabantFensDraw.gd` (471L) — Static ground baking, animated reed-fen water batching, fog wisps, and Y
- `BrabantFensRegion.gd` (1430L) — Book II Act I Leg 1 — Brabant Reed-Fens (2160x1440)
- `BrabantHatchingCutscene.gd` (481L) — `BrabantHatchingCutscene` — Hand-drawn & multi-frame animated dramatic Egg Hatching Cutscene layer
- `BrugesCityBoats.gd` (354L) — Moving Canal Barges ("Praams") & River-Hopping Mechanic for Bruges City
- `BrugesCityDraw.gd` (667L) — Rendering layer for Bruges City: paved medieval cobblestone & enclosed
- `BrugesCityMapData.gd` (467L) — `BrugesCityMapData` — Static layout, canals, outer moat ring, stone bridges, castle fortificat
- `BrugesCityRegion.gd` (1062L) — Chapter 4 Walled City of Bruges (2880x2160)
- `BrugesOutskirtsRegion.gd` (533L) — Bruges Coastal Outskirts: interconnecting countryside linking
- `CustomDungeonDraw.gd` (281L) — Static ground & live puzzle entity renderer for CustomDungeonRegion.gd
- `CustomDungeonHazards.gd` (283L) — Per-frame hazards, floor mechanics, pickups and interactions for CustomD
- `CustomDungeonLogic.gd` (193L) — Wire/logic evaluation, derived node states, live pads/plates and timed s
- `CustomDungeonRegion.gd` (651L) — Data-driven Dungeon & Puzzle runtime loaded from data/custom_dungeon.jso
- `FrontierWildsDraw.gd` (458L) — `FrontierWildsDraw` — Organic woodland canvas renderer for FrontierWildsRegion.gd
- `FrontierWildsEnvDraw.gd` (656L) — Stylized Pixel-Art Environment Renderer for FrontierWildsRegion
- `FrontierWildsMapData.gd` (516L) — `FrontierWildsMapData` — Organic woodland clearings, curved trails, winding rivers, circular pine
- `FrontierWildsRegion.gd` (840L) — Organic Frontier Woodland, Dragon Tracking, Clickable Gorge/Creek Winch
- `GhentCityActivities.gd` (1409L) — All interactive district activities, minigame bridges, canonical story t
- `GhentCityBoats.gd` (368L) — Moving Leie River Cargo Barges & River-Hopping Mechanic for The Grand Me
- `GhentCityDraw.gd` (1062L) — High-craft, 60-FPS 2D rendering layer for The Grand Metropolis of Ghent
- `GhentCityMapData.gd` (1465L) — Spatial blueprint and data tables for The Grand Metropolis of Ghent (`gh
- `GhentCityRegion.gd` (968L) — The Grand Metropolis of Ghent (`ghent_city`, 5760 x 4320)
- `GhentInteriorsDraw.gd` (140L) — Lightweight 2D fallback renderer for the 8-Wing Ghent Cutaway Interior S
- `GhentInteriorsMapData.gd` (527L) — Spatial blueprint & data tables for the 8-Wing Ghent Cutaway Interior Su
- `GhentInteriorsRegion.gd` (819L) — 8-Wing Cutaway Interior Suite for The Grand Metropolis of Ghent (`ghent_
- `LouvainCatacombsDraw.gd` (304L) — Static chamber ground baker, gothic lighting effects, sliding High Altar
- `LouvainCatacombsMapData.gd` (170L) — Interior 3-Floor Dungeon beneath Louvain's Enclosed Abbey Cathedral
- `LouvainCatacombsRegion.gd` (725L) — Interior 3-Floor Zelda Dungeon beneath Louvain's Enclosed Abbey Cathedra
- `LouvainCityDraw.gd` (571L) — Static ground chunk baker, animated Dijle River water & cargo barges
- `LouvainCityMapData.gd` (348L) — `LouvainCityMapData` — Historical 15th-Century Circular Louvain Layout ("De Kuip", 2100x2100)
- `LouvainCityQuests.gd` (164L) — City side stories for LouvainCityRegion (Bell-Founder Pieter, Herbalist
- `LouvainCityRegion.gd` (856L) — Book II Act I Hub 1 — Circular Louvain (City of Bells & Cathedral Cataco
- `MeuseCrossroadsMapData.gd` (304L) — Phase 5 Expanded Borderland Region: Meuse Toll-Bridge & Noble Crossroads
- `MeuseCrossroadsRegion.gd` (568L) — Phase 5 Expanded Borderland Region: Meuse Toll-Bridge & Noble Crossroads
- `OldHeverleeDraw.gd` (167L) — Static forest chunk baker + Zoet Water Creek repeating layer + Y-sorted
- `OldHeverleeMapData.gd` (116L) — Haunted Old Heverlee Woods & Zoet Water Creek Overland Map (2200x1500)
- `OldHeverleeRegion.gd` (516L) — Book II Act I Part 2 — Haunted Old Heverlee Woods (2200x1500)
- `OldHeverleeShrineDraw.gd` (218L) — Lightweight 2D fallback renderer for OldHeverleeShrineRegion
- `OldHeverleeShrineMapData.gd` (161L) — Isolated 3-Chamber Subterranean First Golden Dragon Shrine (1600x960)
- `OldHeverleeShrineRegion.gd` (520L) — Isolated Subterranean First Golden Dragon Shrine (1600x960)
- `PortOfBrugesAmbush.gd` (261L) — `PortOfBrugesAmbush` — Dawn watchman patrol AI and the Brotherhood ambush/abduction cutscene fo
- `PortOfBrugesDraw.gd` (363L) — `PortOfBrugesDraw` — Custom 2D canvas drawing helper for PortOfBrugesRegion.gd
- `PortOfBrugesRegion.gd` (845L) — Port of Bruges & Merchant Cog 'De Zwaan' (Book I — Chapter 1)
- `RageProvingGroundsRegion.gd` (228L) — Dedicated HD-2D Showcase Sandbox for the `wotb_rage` C++20 GDExtension E
- `RegionBase.gd` (874L) — Shared base class for all modular world regions and flight sorties
- `RegionNavHelper.gd` (259L) — `RegionNavHelper` — Obstacle-aware AStarGrid2D pathfinding, circular collider sliding, and
- `RegionPortalHintDraw.gd` (81L) — Static helper extracted from RegionBase.gd to draw 2D portal wayboard si
- `SanctuaryAct4.gd` (631L) — `SanctuaryAct4` — Chapter 4 Sanctuary sub-controller owning Phase 4 (Return Egg Debate & L
- `SanctuaryArrivalCutscene.gd` (153L) — `SanctuaryArrivalCutscene` — Arrival cutscene in Sanctuary after the Bruges night rescue
- `SanctuaryDraw.gd` (649L) — `SanctuaryDraw` — Top-down visual renderer for the 5-year evolving Brotherhood Cliffside S
- `SanctuaryHeistCutscene.gd` (412L) — `SanctuaryHeistCutscene` — Hand-Drawn 320x180 (4x = 1280x720) Dialogue-Free Sanctuary Midnight Heis
- `SanctuaryMontageCutscene.gd` (411L) — `SanctuaryMontageCutscene` — Multi-shot seasonal cutscene montages for Sanctuary time skips (Year 1 -
- `SanctuaryNarrative.gd` (439L) — `SanctuaryNarrative` — Scripted multi-year character interactions, Brotherhood dragon-trust dia
- `SanctuaryRegion.gd` (860L) — Secret Brotherhood Cliffside Sanctuary (Book I — Chapter 2, 5-Year Arc
- `SanctuaryVillageData.gd` (161L) — `SanctuaryVillageData` — Static layout, pathing, fence segments, livestock placements, and collid
- `VirelaiConvoyRaidDraw.gd` (118L) — Dusk Meuse/Brabant Gorge Canvas Renderer for Anna Chapter 1 Blood-Barge
- `VirelaiConvoyRaidRegion.gd` (496L) — Book II Anna Chapter 1 Part 2 — Twilight River Blood-Barge Convoy Raid (
- `VirelaiFlightCutscene.gd` (151L) — `VirelaiFlightCutscene` — Sortie entity population and the Storm Black-Dragon Ambush cutscene for
- `VirelaiFlightDraw.gd` (263L) — `VirelaiFlightDraw` — Custom 2D canvas drawing helper for VirelaiFlightRegion.gd
- `VirelaiFlightRegion.gd` (749L) — Full Brotherhood Dragonback Crew Flight Loop aboard Captain Anna's drago
- `WatchtowerHearthRegion.gd` (375L) — Watchtower Hearth Interior — Nearest Brotherhood Outpost in the Frontier
- `WillemHouseRegion.gd` (469L) — Uncle Willem & Clara's Cottage Interior (Book I — Chapter 1)

## `scripts/systems/` (12)
- `CityHeatHelper.gd` (137L) — `CityHeatHelper` — City Bounty Heat & Concealment Manager (Book II walled towns)
- `DragonFlightAirliftHelper.gd` (1549L) — `DragonFlightAirliftHelper` — Phase 3+ Golden Dragon controller helper (Stages 2-4)
- `FarmHomesteadManager.gd` (782L) — `FarmHomesteadManager` — Milestone F1 Brabant Farmstead manager: handles persistent crop plot lif
- `FarmLivestockHoardHelper.gd` (300L) — `FarmLivestockHoardHelper` — Milestone F2 Brabant Farmstead manager: handles fenced livestock pens
- `LivingWorldRoutineHelper.gd` (685L) — `LivingWorldRoutineHelper` — Universal Phase 5 scheduled NPC routine, gossip, rain-shelter, lantern-c
- `OrganicCrimeHelper.gd` (810L) — `OrganicCrimeHelper` — GTA-style organic sight/earshot witness, personal grudge, faction infigh
- `PlayerCombatHelper.gd` (175L) — `PlayerCombatHelper` — Modular combat state & tactical knot effect resolver for PlayerBoy (Book
- `RageRuntimeBridge.gd` (1596L) — GDScript bridge between Godot 4.3 regions/systems and the native C++20
- `RiverTravelSystem.gd` (588L) — `RiverTravelSystem` — Real-Time Physical & Visual River Barge Travel Across the Unified Open W
- `SandboxPhysicsHelper.gd` (721L) — `SandboxPhysicsHelper` — TOTK-style universal physics, 2-point rope tethering [F], carry/paraboli
- `WorldCaperDirector.gd` (385L) — `WorldCaperDirector` — Canonical Open-World Main Story & Optional Side-Caper Director
- `WorldClockWeather.gd` (426L) — `WorldClockWeather` — Phase 5 Living World continuous day-night clock & organic weather contro

## `scripts/tools/` (16)
- `AuditGalleryHtml.gd` (543L) — `AuditGalleryHtml` — Shared Rapid-Review + Grid-View HTML gallery generator for CanalNetworkA
- `CanalNetworkAudit.gd` (1093L) — `CanalNetworkAudit` — Comprehensive Boat Canal Network Audit (--canal-audit / --canal-audit-vi
- `GameplayWorldAudit.gd` (653L) — `GameplayWorldAudit` — Gameplay & World-Integrity Audit Suite (--world-audit / --world-audit-vi
- `HeadlessSmokeRunner.gd` (989L) — `HeadlessSmokeRunner` — Automated multi-preset & multi-region headless smoke verifier (--smoke-r
- `PerfBenchmarkAudit.gd` (846L) — `PerfBenchmarkAudit` — Dedicated HD-2D Open-World Performance, Draw-Call & Scene-Budget Benchma
- `PlaythroughVisualAudit.gd` (2244L) — `PlaythroughVisualAudit` — Automated Full-Playthrough & 3D Scene-Integrity Audit (--playthrough-aud
- `SmokeGhentChecks.gd` (98L) — `SmokeGhentChecks` — Headless verification for The Grand Metropolis of Ghent (`ghent_city`, 5
- `SmokeOpenWorldChecks.gd` (421L) — `SmokeOpenWorldChecks` — Headless verification for the Seamless Connected Open World
- `SmokePhase3Checks.gd` (228L) — `SmokePhase3Checks` — Headless verification for Phase 3 Golden Dragon Stages 2-4, Wing-Gust
- `SmokePhase5Checks.gd` (117L) — `SmokePhase5Checks` — Headless verification for Phase 5 (The Living World, NPC Daily Routines
- `SmokeRageChecks.gd` (397L) — Headless verification checks for the C++20 `RageEngineCore` GDExtension
- `VisualAuditAerialShots.gd` (136L) — Fog-free aerial overview photo capture helper for VisualAuditRunner (--a
- `VisualAuditGhentShots.gd` (93L) — Helper for HD-2D Ghent Metropolis (`ghent_city`) and Cutaway Interiors (
- `VisualAuditOpenWorldShots.gd` (152L) — Helper for HD-2D Seamless Open-World visual audit screenshots in VisualA
- `VisualAuditRageShots.gd` (304L) — Helper for HD-2D RAGE engine visual audit screenshots & quantitative inv
- `VisualAuditRunner.gd` (1129L) — Offscreen / quick-windowed PNG viewport capture runner (--visual-audit)

## `scripts/ui/` (21)
- `BootLoadingOverlay.gd` (194L) — `BootLoadingOverlay` — Animated obsidian-and-gold medieval boot loading screen shown immediatel
- `BorderBannerPanel.gd` (100L) — Non-blocking carved oak & brass archway signboard shown briefly after cr
- `ButcherMinigamePanel.gd` (473L) — `ButcherMinigamePanel` — Physical Mouse Meat-Slicing Butcher Minigame (Phase 2/3 Sanctuary feedin
- `CampfirePanel.gd` (174L) — `CampfirePanel` — Overland Campfire Rest, Hatchling Feed (via ButcherMinigamePanel) & Kest
- `CharacterInventoryPanel.gd` (479L) — Character sheet & 12-slot oilskin satchel grid tab inside JournalModal
- `DialogueBox.gd` (560L) — Compact stylized medieval portrait dialogue box with ethereal Mind-Voice
- `DragonNamePanel.gd` (116L) — `DragonNamePanel` — Compact parchment modal for naming the Golden Hatchling upon emergence
- `FailureScreenPanel.gd` (189L) — Dedicated modal screen for Combat/Fatal Defeat ("YOU DIED") and Stealth/
- `FarmBuildPanel.gd` (1182L) — `FarmBuildPanel` — Brabant Mill Farmstead Homestead Ledger UI (Milestones F1 & F2 — Polishe
- `ForestMapPanel.gd` (897L) — Zelda-Style Unified Open-World Topographic Map, Local/Dungeon Floor Char
- `HudOverlay.gd` (553L) — Minimal Zelda-like HUD overlay: top-left crimson pixel hearts (+ context
- `ItemAcquireBanner.gd` (170L) — `ItemAcquireBanner` — Zelda Ocarina of Time-style item acquisition fanfare banner with rotatin
- `JournalModal.gd` (108L) — 4-Tab Character Sheet, Satchel Inventory, Boy's Diary, Field Bestiary, &
- `MasonCraneMinigamePanel.gd` (378L) — `MasonCraneMinigamePanel` — Interactive Sint-Pieterskerk Timber Crane Block-Stacking Minigame
- `ParchmentNotePanel.gd` (139L) — `ParchmentNotePanel` — Aged-vellum diegetic document modal for physical notes, harbor boards, w
- `PauseMenuPanel.gd` (149L) — fns: `setup_panel, apply_post_theme_fixes, open_pause`
- `PlaytestMenuPanel.gd` (647L) — [F1] Chapter-Split Playtest & Debug Menu driven by PlaytestPresets
- `SettingsPanel.gd` (895L) — fns: `setup_panel, open_settings, close_settings`
- `TimeSkipPanel.gd` (126L) — Non-blocking floating era stamp overlay for animated time-skip montage s
- `TitleScreenPanel.gd` (505L) — fns: `setup_panel, apply_post_theme_fixes, show_main_menu`
- `WorldRealmChartDraw.gd` (609L) — `WorldRealmChartDraw` — Zelda-style Unified Open-World Topographic Map, Fast-Travel Charter &

## `scripts/village3d/` (16)
- `Village3DAnimAudit.gd` (213L) — `Village3DAnimAudit` — Smart automated biomechanical & gameplay animation audit for the Full-3D
- `Village3DAssetLoader.gd` (160L) — `Village3DAssetLoader` — Loads Blender-exported .glb assets and PBR textures for the Full-3D Vill
- `Village3DCollisionAudit.gd` (147L) — `Village3DCollisionAudit` — Automated solid-object collision coverage auditor for the Full-3D Villag
- `Village3DDragon.gd` (646L) — `Village3DDragon` — Articulated 3D Golden Dragon companion (canonical obsidian-black scale c
- `Village3DDroneCamera.gd` (186L) — `Village3DDroneCamera` — Free-fly 6-DOF Drone Inspection Camera for the Full-3D Village PoC
- `Village3DFoliageSystem.gd` (746L) — `Village3DFoliageSystem` — Spatially-chunked (12x12 grid, ~24.7m cells) dense 3D groundcover & crop
- `Village3DFootIK.gd` (138L) — `Village3DFootIK` — RDR2-style runtime Grounded Foot / Terrain Adaptation IK for Full-3D Vil
- `Village3DLedgeSystem.gd` (171L) — `Village3DLedgeSystem` — Registers fixed GTA 6-style graspable ledge lines across the 3D Medieval
- `Village3DNpcAI.gd` (360L) — `Village3DNpcAI` — Living 3D Villager & Watchman AI with patrol routes, organic sight/earsh
- `Village3DPlayer.gd` (1162L) — `Village3DPlayer` — GTA 6 / RDR2-inspired 3rd-person protagonist controller for the Full-3D
- `Village3DPoCMain.gd` (1086L) — Root director for the Full-3D Medieval Flemish Village Proof of Concept
- `Village3DProceduralTrees.gd` (936L) — `Village3DProceduralTrees` — Procedural multi-species Medieval Flanders tree & bush generator for God
- `Village3DRageBridge.gd` (292L) — `Village3DRageBridge` — GDScript bridge to the native C++20 `RageEngine3D` GDExtension class
- `Village3DSettlementLayout.gd` (784L) — `Village3DSettlementLayout` — Builds the expanded 304m x 304m Medieval Flanders countryside valley
- `Village3DWorldBuilder.gd` (861L) — `Village3DWorldBuilder` — Builds the expanded 304m x 304m Medieval Flanders countryside valley ("H
- `Village3DZFightAudit.gd` (383L) — `Village3DZFightAudit` — Automated geometric Z-fighting detector for the Full-3D Village PoC

## `scripts/world/` (5)
- `BorderlandConnectorLayer.gd` (1852L) — `BorderlandConnectorLayer` — Octopath-Style Stepped 3D Open-World Terrace Mesh, Carved Stone Staircas
- `WorldAtlasData.gd` (762L) — `WorldAtlasData` — Canonical Unified Open-World Spatial Atlas for Wings of the Brotherhood
- `WorldStreamManager.gd` (699L) — `WorldStreamManager` — Seamless 3-Ring Open-World Streaming Manager for Wings of the Brotherhoo
- `WorldTerraceField.gd` (499L) — `WorldTerraceField` — Octopath-Style Stepped Geological Terrace Relief Field for Medieval Flan
- `WorldTerrainHeight.gd` (49L) — `WorldTerrainHeight` — 3D Open-World Elevation & Relief Facade for Medieval Flanders, Brabant &
