# Brabant Water-Mill Farmstead & Automation — Development Plan

> **Canonical Reference:** Pillar 4 of [`docs/SANDBOX_PIVOT_MASTER_PLAN.md`](SANDBOX_PIVOT_MASTER_PLAN.md)  
> **Core Fantasy:** Right after cracking the Louvain Abbey archives, the burned-out 17-year-old protagonist says *"Fuck it, I'm going to live on a farm with my dragon"* — claiming the rent-free ruined water-mill in **Brabant Fens** (`brabant_fens`). Because he is too lazy to farm by hand, his homestead snowballs into a **TOTK/Create-style medieval pulley, waterwheel, dragon-boiler, cattle-rustling, and smuggling empire** that keeps accidentally colliding with Captain Anna's serious war and the Church's Devildragon conspiracy.

---

## 1. Architecture & File-Ownership Strategy (Preventing `BrabantFensRegion.gd` Bloat)

`scripts/regions/BrabantFensRegion.gd` is already ~850 lines (`>800` warning/split threshold in `docs/ARCHITECTURE.md`). To keep the codebase modular, readable, and easy to verify across parallel tasks, **all new farmstead systems MUST live in dedicated modules** with `BrabantFensRegion.gd` acting only as a thin coordinator:

| Module Path | Responsibility |
| :--- | :--- |
| `scripts/data/FarmCatalog.gd` | Static definitions for crops (turnips, barley, hops, flax, fen-herbs), livestock (chickens, sheep, pigs, Flemish dairy cows), buildable structures, automation stations, slacker recruits, and processing/smuggling recipes. |
| `scripts/systems/FarmHomesteadManager.gd` | Persistent farm state (`GameState` or sub-resource), tillable crop plots, growth ticks & dragon char-fertilization (`2x` speed), livestock pen capacity, stolen-livestock intake (`[F]` rope / cart / airlift), and **Dragon Shiny Hoard Mound** value & tier calculation. |
| `scripts/systems/FarmAutomationHelper.gd` | Rotational torque network (Great Waterwheel + Flemish Windmills), overhead rope-pulley conveyors & wooden sluice chutes, automated processing stations (Auto-Millstone, Mash Vat, Cheese Press, Auto-Butcher Rig, Dragon-Fired Copper Boiler/Still), and Rube Goldberg defense trap wiring (reusing `CustomDungeonLogic.gd` `ALL`/`ANY` wire patterns). |
| `scripts/ui/FarmBuildPanel.gd` | Lightweight homestead build/placement menu, fen territory deed expansion, slacker assignment, and smuggling route dispatch UI. |
| `scripts/hd2d/BrabantFarmHD2DLayer.gd` | Syncs 3D/HD-2D meshes and `Sprite3D` actors (tilled soil, crop stages, fences, livestock, hoard mound tiers, pulleys, windmills, boilers, defense traps) onto `BrabantFensHD2DStage.gd`. |

---

## 2. Phased Implementation Milestones

### Milestone F0 — Post-Leuven Continuity & Lived-In Homestead Foundation *(Implemented)*
- **Story Continuity Fix:** Ensure `GameState.trigger_post_leuven_flip()`, `[F1]` presets (`book2_brabant_farmstead`, `book2_post_leuven_snap`, `rage_proving_grounds`), and `BrabantFensRegion` treat the claimed farmstead as **post-Louvain** (`QuestStep.BOOK2_OLD_HEVERLEE`, `brabant_hatched = true`, `brabant_feed_intro_done = true`, `brabant_sling_practiced = true`, `brabant_vent_unlocked = true`, `brabant_briar_burned = true`, `louvain_archive_read = true`, `louvain_breakout_won = true`, `free_travel_unlocked = true`).
- **No Tutorial Regression / No Cross-Region Rewinds:** Eliminate pre-Louvain tutorial whispers, hungry mutton bubbles, `dry_cough`, and Cloak-Sling gate warnings once `post_leuven_flipped` is active; prevent `BrugesCityRegion`, `FrontierWildsRegion`, and `SanctuaryRegion` from rewinding `GameState.current_step` when fast-traveling post-flip.
- **Daytime Homestead Atmosphere:** Shift `BrabantFensRegion` (2D tint) and `BrabantFensHD2DStage` (sky/sunlight mood) to warm sunlit Brabant afternoon daylight after the flip, with courtyard braziers lit and the sluice portcullis raised.

---

### Milestone F1 — Visible Homestead Hub, Crop Plots & Dragon Char-Fertilization *(Implemented)*
**Playable Goal:** Make the farmstead immediately tangible on arrival with real homestead props, interactive crop plots, and dragon-assisted agriculture.
- **Physical Homestead Props (2D + HD-2D + `bruges_map_builder.html`):**
  - Replace bare coordinate points with distinct props for **Kestrel's Angry Mail Perch** (`bf_kestrel_mail`), **Farmstead Travel Post** (`bf_farm_sign`), a **Seed & Tool Shed**, and the **Hoard Roost Alcove** by the water-mill.
- **Tillable Crop Plots & Soil Chemistry:**
  - Add 6–12 buildable/tillable farm plots west & south of the mill courtyard.
  - Plant **Turnips**, **Barley**, **Hops**, **Flax**, and **Alchemical Fen-Herbs** (`FarmCatalog.gd`).
  - **Dragon Char-Fertilization (`[R]`):** Sweeping your dragon's ember stream across tilled soil chars the peat into warm potash ash (`2x` growth speed) and roasts raiding crows/pests for free meat scraps.
  - Harvest crops manually (or sell surplus crates at the Homestead Ledger / Louvain & Bruges market stalls for Groschen).

---

### Milestone F2 — Livestock Pens, Cattle Rustling (`[F]` Rope / Cart / Airlift) & Shiny Junk Hoard *(Implemented)*
**Playable Goal:** Populate the farm with bought or stolen livestock and build a visibly growing dragon treasure pile.
- **Buildable Livestock Pens:**
  - Chicken Coops, Hog Sties, Sheepfolds, and Flemish Dairy Cow Pastures producing Eggs, Pork/Mutton Cuts, Wool, and Milk (feeding directly into `ButcherMinigamePanel` rations and processing recipes).
- **GTA/TOTK Cattle Rustling:**
  - Buy animals legitimately from market drovers — **or** sneak into pastures/markets in **Louvain**, **Bruges Outskirts**, or **Sanctuary** at night, tether a sheep, pig, or prize dairy cow with `[F]` rope, load it onto a wagon (`RageRuntimeBridge`), or airlift it with your Stage 2–4 Dragon straight back to Brabant Fens (triggering organic `OrganicCrimeHelper` witness/grudge reactions if spotted!).
- **Physical Dragon Shiny Hoard Mound:**
  - Inside the mill barn/roost, render a physical **Hoard Mound** that scales across 5 visual tiers as you toss stolen coins, silver church chalices, gilded candlesticks, and guard helmets (`shiny_value` props from `SandboxPhysicsHelper`) onto it.
  - Raising Hoard Value + Bond unlocks **Dragon Max Potential Stages 2–4** (Wing-Gust, Rideable Flight, Airlift) alongside **On-Demand Size-Shifting (`[X]`)** to compress back to Stage 1 for vents/cloak-slinging anytime.

---

### Milestone F3 — "Too Lazy to Farm": Waterwheel Power, Pulley Conveyors & Dragon-Fired Boilers
**Playable Goal:** Turn manual chores into an automated medieval factory using the Boy's Ropewalk engineering skills.
- **Rotational Torque Network (`FarmAutomationHelper.gd`):**
  - Repair the ruined **Mill Great Waterwheel** and construct **Flemish Windmills** to generate mechanical torque.
- **Overhead Rope-Pulley Conveyors & Wooden Sluice Flumes:**
  - String physical rope-and-pulley carrier lines and water-washed sluice chutes between crop plots, pens, and processing sheds.
- **Automated Processing Stations:**
  - **Auto-Millstone & Mash Vat:** Waterwheel-powered grain milling and barley/hops mashing.
  - **Weighted Rope Cheese Press:** Ages milk jugs into high-value wheels of *Brabant Gold Cheese*.
  - **Mechanical Auto-Butcher Rig:** Automates carcass prep into dragon rations and smoked cuts.
  - **Dragon-Fired Copper Boiler & Moonshine Still:** Stoke the firebox manually with `[R]` golden flame (or assign a rescued fire-drake) to distill *Untaxed Fen-Moonshine* and smelt salvaged iron/brass.

---

### Milestone F4 — "Go BIGGG" Fen Territory Expansion & City Warehouse Fronts
**Playable Goal:** Expand out of the starting courtyard across all of Brabant Fens and into the cities.
- **Drainable Fen Quadrants:**
  - Repair secondary sluice weirs and drainage dikes to reclaim the northern & southern flooded peat quadrants of `BrabantFensRegion`, clearing reed-thickets and timber to triple buildable farm area.
- **City Front-Shops & Cellars:**
  - Purchase (or forge deeds for) secret cellar warehouses inside **Louvain** and **Walled Bruges** to serve as smuggling drop-offs, contraband stashes, and heat-cooling safehouses.

---

### Milestone F5 — Slacker Workforce, Rescued Lesser Dragons & Smuggling Routes
**Playable Goal:** Recruit dropouts and freed dragons to run the empire while you goof off or cause trouble elsewhere.
- **Recruitable Slackers (`kit_npcs.py` variants):**
  - Hire disgraced Leuven alchemists, lazy ex-watchmen who quit after seeing your dragon, runaway brewery apprentices, and dock smugglers from taverns/jails to operate stations and tend fields.
- **Rescued Lesser Dragons:**
  - Wild Greylings, Fen-Drakes, and River-Wyrms freed from Church blood-barges move into roosts on your farm—keeping copper boilers roaring 24/7, guarding livestock pens, or hauling heavy cargo.
- **Automated Smuggling Routes:**
  - Assign canal barges, wagons, or cargo-drakes to run *Fen-Moonshine* and *Brabant Gold Cheese* into Louvain and Bruges front-shops for steady Groschen.
  - **Dynamic Route Interceptions:** If Inquisitor river-tolls or rival bandits block a shipment, you get a dispatch alert and can ride out on your dragon/horse to physically smash the blockade.

---

### Milestone F6 — Tax-Collector Raids, Rube Goldberg Defenses & Accidental Story Heists
**Playable Goal:** Defend the mega-farm with slapstick contraptions and collide straight back into the main plot by accident.
- **Rube Goldberg Base Defense Traps:**
  - As farm wealth rises, corrupt bailiffs, thieves, and Church tithe squads march down the east/west dikes to seize contraband.
  - Wire up **tripwires, swinging pulley logs, oil-slick sluices, spring catapults, and dragon-flame jets** (reusing `CustomDungeonLogic.gd` `ALL`/`ANY` logic wires) at your gates to automatically yeet tax collectors into the canal without getting up from your porch chair.
- **Accidental Story Collisions (Pillar 4 ↔ Main Plot):**
  - *Boiler Heist -> Blood Reliquary:* Raiding a fortified Church river barge purely to steal copper stills accidentally lands the High Inquisitor's **Sacred Blood Reliquary** on your farm.
  - *Cow Rescue -> Clara in Namur:* Breaking into **Namur Cliff-Citadel** to rescue your confiscated prize bull/smuggler accidentally drops you into **Clara**'s cell block—advancing the Devildragon climax out of pure greed and laziness.

---

## 3. Asset, Map Sync & Verification Checklist

For every milestone (`F1`–`F6`):
1. **Modular Kits & Placeholders:** Use `kit_buildings.py` / `kit_npcs.py` / `kit_interiors.py` where applicable; add any new non-kit sprites (crops, pens, boilers, windmills, hoard mound tiers, traps) via `.agents/skills/pixel-art-generator/scripts/sprite_placeholders.py` and log `- [ ]` in `docs/SPRITE_TRACKER.md`, then regenerate via `generate_pixel_assets.py`.
2. **Map & Topology Sync:** Whenever `BrabantFensRegion` layout, buildings, props, or portals change, update the `brabant_fens` preset in `bruges_map_builder.html` and `docs/WORLD_TOPOLOGY.md`.
3. **Environmental Storytelling:** Keep spoken/telepathic text grounded; log any temporary toast/sign labels in `docs/ENVIRONMENTAL_STORYTELLING.md` (`- [ ]`).
4. **Playtest Registration & Automated Checks:**
   - Register a dedicated `[F1]` jump preset in `scripts/data/PlaytestPresetsBook2.gd` for each milestone.
   - Add headless verification assertions in `scripts/tools/HeadlessSmokeRunner.gd` (`tools\smoke_test.ps1`).
   - Run real GL visual verification (`tools\capture_audit.ps1`) and inspect captured screenshots with `read_file`.
