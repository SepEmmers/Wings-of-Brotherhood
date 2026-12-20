# Wings of the Brotherhood — Full-3D Rework vs. Clean-Slate 3D Reboot Plan

> **STATUS: SHIPPED ON `main`!** The Full-3D Main Game Pivot is now live in `scenes/Main.tscn` (68 active GDScript files, down from 215). The complete HD-2D edition is safely archived on local branch `legacy-hd2d` + tag `v1.0-hd2d-archive`. `assets/sprites/` is preserved intact on disk as reference & lazy-loaded UI icon art.

> **Purpose:** Strategic engineering & production blueprint evaluating whether to convert the existing HD-2D codebase in-place to Full 3D or start a clean native-3D architecture keeping our proven lore, gameplay design, audio, C++20 `wotb_rage` core, and Blender 4.5 PBR/rigging pipeline.
> **Verdict:** **Option C — Clean-Slate Native-3D Reboot (Archive HD-2D Cleanly; Port Only the 15% Pure-Gold Core).**

---

## 1. Executive Decision: Why NOT Rework In-Place (and Why NOT Throw Everything Away)

Before choosing an approach, look honestly at what exists in this repository today (verified via `docs/CODE_MAP.md`):

| Codebase Layer | Current Size | Native-3D Reusable? | Reality Check |
| :--- | :--- | :--- | :--- |
| **Lore, Story Canon, Sandbox Blueprint & Continuity** (`docs/*`) | 6 canonical docs | **100% Keep** | Original 15th-c. Flanders/Brabant/Meuse setting, Post-Louvain burnout flip, 4-stage Obsidian-Gold dragon, capers, and farm syndicate are engine-agnostic gold. |
| **Data Catalogs & Narrative Tables** (`scripts/data/*`) | 10 files (~3.2k lines) | **90% Keep** | Items, knots, burnout choices, farm catalog, journal lore, settings — only strip 2D pixel sprite paths. |
| **Audio Engine & 60+ `.wav` Tracks/SFX** (`SoundManager.gd`, `assets/audio/`) | 1 script + 60+ WAVs | **100% Keep** | Works directly in 3D (just add `AudioStreamPlayer3D` spatial emitters for world SFX). |
| **C++20 `wotb_rage` GDExtension** (`src/rage/`) | 12 C++ files | **80% Upgrade** | WorldBrain encounters, Euphoria Verlet ragdolls, fire zones, and vehicle/horse sim are pure math — upgrading `Vec2+z` to true `Vec3` is far cleaner than rewriting from scratch. |
| **Blender 4.5 Procedural PBR + Rig/NLA Pipeline** (`tools/blender/*`) | 6 Python scripts + skill | **100% Keep & Scale** | Built & battle-tested today: 1024px PBR maps, alpha hair/leaf cards, 20–22 bone rigs, NLA `AnimationPlayer` exports, automated studio QA renders. |
| **Village3D PoC Prototype** (`scripts/village3d/*`) | 6 scripts (~2.9k lines) | **Seed of New 3D Core** | Already proves 3rd-person camera/player, skeletal `AnimationPlayer`, grounded/flying dragon AI, organic witness AI, and GLB loading. |
| **UI & Interactive Minigames** (`scripts/ui/*`, `KnotMinigame.gd`) | 22 scripts | **65% Keep** | `DialogueBox`, `KnotMinigame`, `ButcherMinigamePanel`, `MasonCraneMinigamePanel`, `FarmBuildPanel`, `ParchmentNotePanel`, `SettingsPanel` decouple cleanly from `PixelAssets`. |
| **2D Regions & `*Draw.gd` Renderers** (`scripts/regions/*`) | **62 scripts (~30k+ lines)** | **0% — Archive** | Hardwired to `Node2D`, `CharacterBody2D`, flat 2D pixel maps (`19,670 × 7,812 px`), and 2D sprite sorting. |
| **HD-2D Diorama Wrappers** (`scripts/hd2d/*`) | **66 scripts (~42k+ lines)** | **0% — Archive** | `SubViewport` mirroring a 2D physics simulation, Y-billboard `Sprite3D` puppets, procedural box-extruded buildings, and 2D-to-3D coordinate adapters. |
| **Pixel-Art Pipeline & Creator Studio** (832 PNGs, `PixelAssets.gd`, HTML builders) | ~850 files | **0% — Archive** | Nearest-neighbor 2D sprite pipeline conflicts directly with PBR 3D materials, anisotropic filtering, and real 3D lighting. |

### The Three Options Compared

| Dimension | Option A: In-Place 3D Migration | Option B: Pure From-Scratch Rewrite | **Option C: Clean-Slate 3D Reboot (Recommended)** |
| :--- | :--- | :--- | :--- |
| **Legacy 2D/HD-2D Drag** | **Severe.** 128 dead/hybrid scripts (`62 regions + 66 hd2d`), `Node2D` root, `GL Compatibility` + `Nearest` texture filter, dual physics (2D+3D) fighting every feature. | Zero drag. | **Zero drag.** Legacy HD-2D preserved intact on git tag `v1.0-hd2d-archive` / branch `legacy-hd2d`. |
| **True 3D Gameplay Quality** | Compromised: fake height `z`, flat maps, awkward stairs/interiors, cannot cleanly use Jolt 3D physics or `NavigationServer3D`. | Excellent, but slow to reach playable fun. | **Uncompromised Native 3D:** real Jolt 3D physics, seamless walk-in interiors, multi-story climbing, true 3D dragon flight & airlift. |
| **Time to First Playable Vertical Slice** | Slow & bug-prone (constantly breaking 55 legacy smoke tests). | Slow (re-inventing audio, lore data, Blender tools, minigames). | **Fastest path to real quality** — starts from Day 1 with our working Blender pipeline, Village3D core, audio library, and locked design! |
| **AI & Human Maintainability** | Poor (206 files, huge context noise, accidental 2D regressions). | Good, after months of boilerplate. | **Excellent** (~25–40 clean, focused 3D scripts instead of 206). |

### Final Architectural Verdict
**Start a clean native-3D Godot project** (either a fresh sibling repo `wings-of-the-brotherhood-3d/` or a clean `main` branch after archiving the complete HD-2D game onto a preserved `legacy-hd2d` branch + release tag). **Carry forward ONLY the soul (lore, story, sandbox design), data catalogs, audio library, minigame UI, C++ `wotb_rage` math core, and our Blender 4.5 PBR + Armature pipeline.** Leave 100% of the 2D `RegionBase`, `HD2D*` builders, `PixelAssets`, and pixel-coordinate maps behind in the archive.

---

## 2. Target Native-3D Technical Stack (Upgrades Unlocked Immediately)

Dropping 2D pixel-art constraints unlocks massive visual and gameplay upgrades out of the box in Godot:

1. **Engine & Renderer:** **Godot 4.4+ (Forward+ Vulkan/D3D12)** with automatic Compatibility fallback option in Settings.
   - Enables **Jolt Physics** (built-in Godot 4.4 — dramatically more stable & faster than GodotPhysics3D for TOTK rope joints, stacked crates, wagons, and dragon grabbing!).
   - Enables **SDFGI / LightmapGI**, **Volumetric Fog**, **Screen-Space Reflections (SSR)** on Bruges/Ghent canals, **Cascaded Shadow Maps**, **TAA / FSR 2.2**, and **Anisotropic Filtering** (removing `default_texture_filter=0` Nearest so PBR bricks, wool, dragon scales, and alpha hair cards look crisp without shimmer!).
   - Enables proper **`ALPHA_HASH` / `ALPHA_SCISSOR`** hair and foliage cards with soft TAA anti-aliasing!
2. **True 1-Unit = 1-Meter Metric 3D Coordinate System:**
   - Zero `36 px/m` conversion math, zero `SubViewport` projection hacks, zero dual 2D+3D physics sync.
   - Everything lives natively in one 3D `World3D` with `CharacterBody3D`, `RigidBody3D`, `NavigationRegion3D`, and `Area3D`.
3. **Zero-Loading-Screen Seamless Interiors:**
   - Because buildings are real 3D meshes with modeled doorways, stairs, and interiors (using occlusion culling + `VisibilityRange` / portal rooms), you **walk straight into the Ghent Tavern, Willem's Cottage, or a Bruges warehouse** without loading screens or cutaway hacks!

---

## 3. Clean 3D Project Structure

Instead of 206 mixed 2D/HD-2D scripts, organize the reboot into **6 tight, clean domains**:

```text
wings-of-the-brotherhood-3d/
├── project.godot                  # Godot 4.4+ Forward+, Jolt Physics, Linear+Aniso textures
├── docs/                          # Ported canonical lore, story, sandbox blueprint & 3D art bible
├── assets/
│   ├── audio/                     # Ported 60+ WAV music loops & SFX
│   ├── textures/pbr/              # Shared 1024px Flemish PBR library (brick, plaster, oak, slate, wool...)
│   ├── models/
│   │   ├── kits/                  # Modular snap-grid architecture, canal, farm & nature GLBs
│   │   ├── characters/            # Shared HumanoidRig + swappable outfits, heads, hair cards & gear
│   │   ├── creatures/             # 4-Stage Obsidian-Gold DragonRig + horses, cattle, sheep, ravens
│   │   └── props/                 # Physics crates, barrels, powder kegs, carts, barges, contraptions
│   └── animations/                # Shared Godot AnimationLibrary (.res) retargeted across ALL humanoids!
├── src/rage/                      # Upgraded C++20 wotb_rage (native Vec3 WorldBrain, Euphoria, Destruction)
├── tools/
│   ├── blender/                   # Evolved modular Blender 4.5 kit/rig/hair/PBR/LOD generator pipeline
│   └── verify/                    # Automated headless smoke + 3D visual QA camera suite
└── scripts/
    ├── autoload/                  # GameState.gd, SoundManager.gd, WorldClock.gd, SaveManager.gd
    ├── player/                    # ThirdPersonPlayer.gd, CameraRig3D.gd, Combat3D.gd, RopePhysics3D.gd
    ├── dragon/                    # GoldenDragon3D.gd (Stages 1-4, ground/flight/mount/airlift/flame)
    ├── ai/                        # NpcActor3D.gd, ScheduleAI.gd, WitnessCrimeSystem.gd, FactionBrain.gd
    ├── sandbox/                   # PhysicsProp3D.gd, FireWaterChemistry3D.gd, FarmAutomation3D.gd, CaperDirector.gd
    ├── world/                     # WorldStreamer3D.gd, TerrainChunk.gd, CanalSpline.gd, WeatherAtmosphere3D.gd
    └── ui/                        # Ported DialogueBox, Knot/Butcher/Crane Minigames, Journal, Parchment Map
```

---

## 4. World Scale & Asset Production Strategy (GTA-6 Depth, Indie-Achievable Scope)

The #1 trap in full-3D open-world games is building an empty 16 km² map you can never fill with detail. Follow the **Gothic II / BotW / Mini-RDR2 Rule**: **Dense, vertical, handcrafted `2.4 km × 1.6 km` miniature Flanders–Brabant–Meuse Kingdom** where every 45 seconds of riding or 15 seconds of dragon flight hits a memorable landmark!

### 4.1 Open-World Streaming Grid (`128m × 128m` Chunks)
- Total world ≈ `18 × 12` chunks (`2,304m × 1,536m`) streamed via **3-Ring HLOD Streaming**:
  - **Ring 0 (Active, radius `192m`):** Full meshes, Jolt physics props, `NavigationRegion3D`, walk-in interiors, living NPCs, grass `MultiMesh`.
  - **Ring 1 (Mid LOD, `192m–512m`):** Simplified LOD1 buildings, static trees, simplified canal boats, background convoys.
  - **Ring 2 (Kingdom Horizon HLOD, `512m–2,500m`):** Low-poly landmark silhouettes (Bruges Belfry, Ghent Gravensteen, Louvain Abbey Spire, Namur Cliff-Citadel, Brabant Windmills) so you can **stand on a Brabant hill and spot Ghent's spires across the mist**!
- **Regions Mapped Naturally Onto One Continuous 3D Terrain:**
  1. **West Coast:** Port of Bruges + Walled Bruges Canals + Coastal Outskirts
  2. **Central Riverlands:** Ghent Metropolis (Leie/Scheldt confluence) + Brabant Reed-Fens & Your Squat Water-Mill Farmstead
  3. **East Highlands & Woods:** Circular Louvain + Haunted Old Heverlee Woods + Ancient Golden Shrine
  4. **South Gorge & Cliffs:** Meuse Toll-Bridge Crossroads + Namur Cliff-Citadel + Hidden Brotherhood Cliffside Sanctuary

### 4.2 Modular Blender Kitbashing (How to Build a Kingdom Without 500 Bespoke Models)
Every asset uses our proven `tools/blender/` pipeline upgraded with **shared trim sheets, automatic LOD0/LOD1/LOD2 generation, and proper Godot `-colonly` convex collision proxies**:

1. **Modular Flemish Architecture Kit (`kit_flemish_arch` — 18 reusable pieces → 200+ buildings):**
   - `4m × 4m` snap-grid modules: brick/stone ground floors (doorway, shop shutter, arched gate, tavern bay), timber-frame overhang upper stories, Flemish stepped gables, pitched terracotta/slate roofs, dormers, chimneys, balconies, stone stairs.
   - **Per-instance vertex color / shader tinting** varies brick warmth, plaster grime, and moss height so no two houses look copy-pasted!
2. **Modular Shared Character Architecture (`HumanoidRig` — 1 Skeleton, Infinite NPCs):**
   - Upgrade our 20-bone `BoyRig` to a clean **28-bone Godot Humanoid-compatible Skeleton** (adding clavicle, upper/lower spine, jaw, and prop sockets).
   - Export **animations ONCE** into a shared Godot `AnimationLibrary` (`humanoid_anims.res`: 30+ clips — idle variants, walk, jog, sprint, climb, mantle, sit, drink, forge, farm, carry, throw, knife combo, halberd thrust, ride horse, ride dragon, stagger, flee, cower!).
   - Build modular swap parts (male/female/elder torsos, tunics, aprons, cuirasses, cloaks, hats/coifs/helms, alpha-card hairstyles & beards) so adding a new NPC archetype (Monk, Butcher, Inquisitor, Noble, Smuggler, Lazy Hendrik) takes **hours instead of weeks**!
3. **4-Stage Obsidian-Gold Dragon (`DragonRig` — Continuous Scale + Morph/Stage Swap):**
   - Shared 28-bone skeleton (articulated 3-joint spine, 3-joint neck, jaw, 2-joint legs with connected paws, 3-joint articulated wing arms + wing-finger spars, 4-joint tail + spade).
   - **IK Foot Placement (`SkeletonIK3D`)** on uneven village cobbles & hills + true physics takeoff/gliding/banking/diving + Stage 1–4 mesh variants (Hatchling → Fledgling → Young Drake → Awakened Apex Wyrm) preserving the canonical **obsidian-black scales + antique royal-gold trim & subtle chest ember seams**!
4. **Biome Nature & Canal Kit:**
   - Oaks, willows, pines, reeds, bushes, boulders, moss cliffs, wildflowers (all with radial-normal alpha leaf cards + wind vertex shader + billboard LOD2 impostors for 60 FPS dense forests!).
   - Spline-based **Navigable Canals & Rivers** with Buoyancy physics (`Area3D` water volume) so Bruges praam barges, barrels, and knocked-in watchmen actually float and drift downstream!

---

## 5. Core 3D Gameplay Systems Architecture

| Pillar | Native-3D Implementation (Clean Upgrade Over HD-2D) |
| :--- | :--- |
| **Third-Person Character & Camera** | RDR2/GTA-style over-the-shoulder `SpringArm3D` camera with smooth aim/combat lock, climbing/mantling ledges, ledge drop, swimming/wading, horse mounting, and dragon-back flight camera pullback. |
| **TOTK Systemic Physics (`Jolt 3D`)** | Real `RigidBody3D` crates, barrels, carts, and powder kegs; **Universal 2-Point Rope Tether `[F]`** using Jolt distance/spring constraints + visual sagging 3D catenary rope mesh (tie guard to moving barge, anchor winch, haul stolen cattle, tripwire alleys!); true 3D fire spread across flammable surfaces + water dousing + powder keg blast waves. |
| **Golden Dragon Stages 1–4** | Grounded-first companion AI (`NavigationAgent3D`) that walks beside you, perches on roofs/wells, takes off dynamically over obstacles/canals, shifts size on demand (`[X]`), breathes physical fire/ember cones (`[R]`), blasts guards with Wing-Gust impulses, and becomes a rideable full-3D aerial mount & heavy airlifter at Stages 3–4. |
| **GTA/RDR2 Living World (`wotb_rage` 3D)** | 6-stage scheduled NPC daily life (market, forge, tavern, rain-shelter, night patrols), real 3D line-of-sight & acoustic hearing, witness interception before alarm bells ring, faction infighting (*Townfolk vs. Watch vs. Smugglers vs. Inquisitors*), personal grudges, chalk wanted posters, and 7+ dynamic roadside encounters. |
| **Brabant Farm & Dragon Automation** | Physical 3D Brabant Water-Mill megabase: buildable crop terraces, livestock pens, spinning waterwheel transmitting torque to auto-millstones, dragon-fired copper moonshine stills, overhead rope-pulley conveyors carrying real 3D baskets, growing physical **3D Dragon Hoard Mound**, slacker crew (Lazy Hendrik), and Rube Goldberg tax-collector traps! |
| **Story & Capers Integration** | Keep the exact acclaimed structure: Book I Prologue (streamlined, tighter pacing with sandbox physics active from minute one) → Louvain Conspiracy & **Post-Louvain Burnout Flip** → Open-World Main Capers (*Copper Boiler & Blood-Barge Heist*, *Namur Cliff-Citadel Clara & Prize-Cow Rescue*, *Ghent Guild Turf*, *Devildragon Climax*). |

---

## 6. Phased Execution Roadmap (Playable Vertical Slice at Every Milestone)

Never go dark for months building engine plumbing. Every phase ends in a **fun, playable, automated-QA-verified 3D build**:

### Phase 0 — Clean Repo Split & Foundation (1 Week)
- Tag current repo `v1.0-hd2d-edition` & preserve `legacy-hd2d` branch.
- Initialize clean `wings-of-the-brotherhood-3d` Godot 4.4+ Forward+ (Jolt Physics) project.
- Port `docs/`, `assets/audio/`, `SoundManager.gd`, cleaned `scripts/data/`, `tools/blender/`, and `.agents/skills/godot-3d-master/`.
- Establish automated headless smoke + 3D visual QA harness on Day 1.

### Phase 1 — "Golden Village Vertical Slice" (2–3 Weeks)
- Evolve today's `Village3D` PoC into a **true playable vertical slice** of a coastal Flanders town + surrounding countryside (`256m × 256m`):
  - Upgraded 28-bone `HumanoidRig` + shared `AnimationLibrary` + realistic alpha-card hair/beards + swappable outfits.
  - Upgraded 4-stage `DragonRig` with `SkeletonIK3D` foot grounding, smooth takeoff/flight/landing, rideable Stage 3 flight test, and flame/wing-gust physics.
  - True Jolt 3D **TOTK Rope `[F]`**, **Carry/Stack/Throw `[E]`**, **Fire/Powder Chemistry `[R]`**, and **1 walk-in interior (Ghent/Village Tavern)** with zero loading screen.
  - Living 6-stage NPC routines + organic witness/brawl/watchman pursuit (zero fade-to-black stealth resets!).
- **Gate:** Playtesting this 1 village feels genuinely fun to mess around in for 30+ minutes just from sandbox physics, dragon antics, and NPC reactions!

### Phase 2 — Modular Kit Factory & Brabant Farmstead Hub (3–4 Weeks)
- Build the **4 Core Modular Blender Kits** (`Flemish Townhouse`, `Canal/Bridge/Fortification`, `Rural Farm/Mill`, `Biome Nature` with LOD0–2).
- Build the **Brabant Water-Mill Farmstead** (`384m × 384m` chunk) with full 3D crop plots, livestock pens, spinning waterwheel, dragon-fired copper boiler still, overhead rope-pulley conveyor, Lazy Hendrik AI, growing 3D Shiny Hoard, and Rube Goldberg gate traps.

### Phase 3 — Continuous Open-World Terrain, Streaming & First 3 Regions (4–6 Weeks)
- Implement `WorldStreamer3D` (3-ring `128m` chunk streaming + Horizon HLOD silhouettes) + navigable spline canals with floating barges.
- Assemble the **Core Triangle Open World**: **Port/City of Bruges ↔ Brabant Farmstead ↔ Ghent Outskirts/Korenlei**, connected by continuous riding roads and dragon airspace.
- Upgrade `wotb_rage` C++20 GDExtension to native 3D (`Vec3`) for horse riding, destructible carts, Euphoria ragdolls, and 7 roadside random encounters.

### Phase 4 — Book I Prologue + Louvain + Post-Louvain Burnout Flip (4–6 Weeks)
- Build streamlined, high-craft 3D **Book I Opening** (Port of Bruges → Willem's Cottage → Brotherhood Cliffside Sanctuary → Bruges Heist → Brabant Hatching → Circular Louvain & Abbey Catacombs → Old Heverlee Shrine).
- Port `DialogueBox`, `BurnoutDialogueData`, `KnotMinigame`, `ButcherMinigame`, and `MasonCraneMinigame` with crisp medieval parchment styling.
- Wire the iconic **Post-Louvain Burnout Snap** seamlessly opening the entire 3D borderland sandbox!

### Phase 5 — Flagship Capers, Namur Citadel & Endgame Climax (4–6 Weeks)
- Ship the 3 Flagship Open-World Capers in full 3D verticality:
  1. *The Copper Boiler & Blood-Barge Heist* (real 3D weir sluice water levels + moving river barge!)
  2. *Namur Cliff-Citadel: The Clara & Prize-Cow Rescue* (vertical cliff fortress, counterweighted cable hoists, Stage 1 drainage grate sneak vs. Stage 3–4 aerial cliff raid!)
  3. *Ghent Guild Turf & Final Devildragon Aerial Climax* (true 3D sky battle over Flanders!).

### Phase 6 — Optimization, Audio Spatialization & Ship Polish (2–3 Weeks)
- Full LOD/HLOD profiling (locked 60 FPS on mid-range GPUs), 3D spatial audio & dynamic weather/rain reflections, gamepad support, full playthrough QA sweep, and release packaging.

---

## 7. Immediate Next Session Action Plan (When Ready to Start)

When you're ready to pull the trigger on the Full-3D Reboot:
1. **Confirm repo strategy:** Tag this repo `v1.0-hd2d-edition` and spin up a clean sibling project folder (e.g. `WingsOfTheBrotherhood3D/`) OR branch cleanly inside this repo. *(Sibling folder or fresh repo is cleanest so Godot's `.godot/` cache and Blender GLB Git history stay tiny and snappy!)*
2. **Confirm Godot version:** Stay on **Godot 4.3 (Forward+)** or upgrade to **Godot 4.4+ (Forward+ + native Jolt Physics)** — **Godot 4.4+** is strongly recommended specifically for built-in Jolt Physics and improved 3D lighting/rendering.
3. **Kick off Phase 0 + Phase 1 immediately** using our already-proven Blender 4.5 PBR/rig/hair pipeline and `Village3D` systems as the launchpad!
