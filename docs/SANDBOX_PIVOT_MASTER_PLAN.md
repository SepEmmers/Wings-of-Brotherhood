# Wings of the Brotherhood — Canonical Vision, Sandbox Blueprint & Roadmap

> **Status:** Canonical Design & Roadmap Blueprint (Locked via `/grill-me` Alignment — Waves 1–3 Shipped, Phase 6B Next)  
> **Core Manifesto:** **GTA 6–level polish and especially DEPTH over AAA scale, twisted through HD-2D pixel art, dark-medieval fantasy, Zelda-like systemic puzzles, and GTA 6 / RDR2-grade living-world systems.**  
> **North-Star Vision:** **"Medieval GTA + Zelda-Puzzle Open-World Playthrough"** — a seamless, original dark-medieval HD-2D open-world action-adventure across 15th-century Flanders, Brabant, and the Meuse Borderlands featuring a **Main Story of Capers & Conspiracies + Optional Side Missions + Organic Random Encounters**.  
> **Core Pitch:** Begins as an earnest dragon-rider conspiracy tale retrofitted from minute one with **Zelda-like systemic puzzles**, **TOTK physics**, and **GTA/RDR2-style living world & witness AI**, until right after Louvain the burned-out 17-year-old protagonist canonically snaps—*"Fuck it g, fuck all this finding my parents bullshit, I'm too lazy for that shiz. I'm just going to live on a farm with my dragon g."*—opening the seamless borderland open world into a comedic **medieval caper, Zelda-heist & dragon-farm automation playthrough** where petty hustles collide head-on with the grand Devildragon conspiracy.

---

## 1. The Four-Pillar Fusion (No Tunnel Vision)

Every system serves the seamless interplay of **four equal pillars** — never tunnel-visioned on a single genre reference:

```text
               ┌──────────────────────────────────────────────────────────┐
               │                 WINGS OF THE BROTHERHOOD                 │
               │   Medieval GTA + Zelda-Puzzle Open-World Playthrough     │
               │   Main Story Capers • Side Missions • Random Encounters  │
               │   15th-C. Flanders/Brabant/Meuse • Boy + Golden Dragon   │
               └────────────────────────────┬─────────────────────────────┘
                                            │
        ┌───────────────────────────────────┼───────────────────────────────────┐
        ▼                                   ▼                                   ▼
┌───────────────────────────┐ ┌───────────────────────────┐ ┌───────────────────────────┐
│  ZELDA-LIKE PUZZLE CRAFT  │ │  GTA/RDR2 LIVING WORLD    │ │  BRABANT FARMSTEAD &      │
│  & TOTK SYSTEMIC PHYSICS  │◄┼►  & ORGANIC CRIME AI      │◄┼►  DRAGON AUTOMATION       │
├───────────────────────────┤ ├───────────────────────────┤ ├───────────────────────────┤
│ • Sluice/Winch/Switch     │ │ • C++20 wotb_rage         │ │ • Squat Brabant Water-Mill│
│   Heist & Dungeon Puzzles │ │   WorldBrain & 7 Dynamic  │ │ • Great Waterwheel &      │
│ • Universal Rope [F]      │ │   Random Encounters       │ │   Rope-Pulley Conveyors   │
│ • Carry & Throw [E]       │ │ • 6-Stage NPC Routines,   │ │ • Dragon-Fired Copper     │
│ • Fire/Water/Powder [R]   │ │   Gossip & Greet/Antag.   │ │   Boiler Moonshine Still  │
│ • Dragon Size-Shift (1-4) │ │ • Zero Star UI / Resets   │ │ • Slacker Workforce,      │
│   Vent-Sneak vs Air Raid  │ │ • Witnesses, Grudges &    │ │   Shiny Hoard & Smuggling │
└───────────────────────────┘ │   Faction Infighting      │ │ • Rube Goldberg Defenses  │
                              └───────────────────────────┘ └───────────────────────────┘
```

---

## 2. Narrative Structure, Open-World Campaign & The "Post-Louvain Snap"

### 2.1 Pre-Flip Campaign (Book I → Louvain): Rising Burnout + Sandbox Rules From Minute One
We preserve the Book I foundation (`Port of Bruges` → `Willem's Cottage` → `Sanctuary` → `Frontier Wilds` → `Bruges Outskirts` → `Bruges City`) and Book II Act I (`Brabant Fens Hatching` → `Louvain` → `Louvain Catacombs` → `Old Heverlee`), upgraded in two ways:
1. **Full Sandbox Rules From Minute One:** Zero *"Spotted = Fade-to-Black Reset"* stealth failures. Getting caught triggers organic witness reactions, shopkeeper brawls, watchman pursuit, or escape via rope/fire/canal. Universal rope (`[F]`), carry/throw (`[E]`), and fire chemistry (`[R]`) work across every region.
2. **Rising Burnout Comedy (`BurnoutDialogueData.gd`):** Everyone treats the Boy (`GameState.player_name`, default Bram) like an unpaid errand mule (*haul crates, muck stalls, carry a 40-pound egg through a blizzard, crank limestone blocks up St. Peter's tower*). Sarcastic deadpan **"Burnout / Intrusive Thought"** choices escalate his exasperation all the way to Louvain.

### 2.2 The Flip Moment (Right After Louvain / Old Heverlee Edge)
- After cracking the Louvain Abbey Catacombs and Old Heverlee Shrine—uncovering the heavy dark-fantasy conspiracy (murdered parents, Inquisitor blood-rituals, sister **Clara** dragged to **Namur**, Ancient Golden Dragon Prophecy)—something finally snaps:
  > **Boy:** *"Fuck it g, fuck all this finding my parents bullshit, I'm too lazy for that shiz. I'm just going to live on a farm with my dragon g."*  
  > **Golden Dragon (Mind-Voice):** *"Honestly? Based. Let's go steal a cow and take a nap."*
- **The Seamless Open World Opens:** The ruined water-mill in **Brabant Fens** becomes your squat-farm headquarters and automation syndicate hub; all connected borderland regions (`Port of Bruges`, `Bruges Outskirts`, `Bruges City`, `Ghent`, `Brabant Fens`, `Louvain`, `Old Heverlee`, `Meuse Crossroads`, and `Sanctuary`) open for seamless exploration, capers, and smuggling.

### 2.3 Seamless Open-World Campaign Loop (`WorldCaperDirector.gd`)
Like a medieval GTA/RDR2 campaign fused with Zelda puzzle-heists, the world runs three interlocking layers simultaneously:
1. **Main Story Capers (Gold Wax-Seal Pins on `[M]` Map):** High-craft, multi-approach heists where the Boy's greedy farm schemes accidentally crash straight into the Church's Devildragon conspiracy—prompted and roasted by **Captain Anna's furious Kestrel dispatches**.
   - *Playable Captain Anna is retired:* 100% of gameplay focuses on the Boy and his Golden Dragon. Anna remains the exasperated straight-man trying to wage a serious covert dragon war while receiving receipts for untaxed turnip mash.
   - *Accidental Plot Collisions:* Raid an Inquisitor river barge to steal a copper moonshine boiler—accidentally heist the High Inquisitor's **Sacred Blood Reliquary**. Break into the **Namur Cliff-Citadel** to rescue a confiscated prize bull (or cheese-smuggler)—accidentally stumble into sister **Clara**, furious you came for livestock instead of her.
2. **Optional Side Missions & Hustles (Amber/Slate Wax-Seal Pins):** Cattle raids at noble pastures, Bruges canal moonshine runs, Ghent guild turf sabotage, and slacker recruitment quests that directly feed upgrades into your Brabant automation empire.
3. **Organic Random Encounters (C++20 `wotb_rage` WorldBrain):** Unscripted dynamic events along borderland roads, river landings, and city squares—tax-collector shakedowns, roadside ambushes, runaway carts, smuggling drops, and street brawls you can ignore, hijack, or turn to your profit.

---

## 3. Pillar 2: Zelda-Like Systemic Puzzles, TOTK Physics & Dragon Chemistry

Every caper, dungeon, and open-world encounter shares a unified physical interaction layer (`SandboxPhysicsHelper.gd`) designed for **multi-approach Zelda problem-solving**:

### 3.1 Multi-Approach Caper & Dungeon Craft
Every heist and ruin supports both clever puzzle-stealth and full sandbox improvisation:
- **Zelda-Style Environmental Mechanics:** Sluice gates & weir water-levels, counterweighted rope-winches, pressure pads, brittle masonry walls, hanging bells, drainage culverts, and fire/oil/water chain reactions.
- **Stage 1 Vent-Sneak vs. Stage 3–4 Aerial Raid:** Compress your dragon to Stage 1 to crawl through a barred culvert grate and unbolt a clamp silently—or roar in at Stage 3–4 to blow guards off a pier, ignite powder kegs, and claw-airlift the objective straight across the river.

### 3.2 Core Physical Tools
- **Universal Rope Tethering (`[F]`):** Tether any two entities (`Entity A ↔ Entity B`)—yank a watchman onto a moving Bruges praam barge, tie two chasing guards together, rig alley tripwire clotheslines, crank sluice winches, tow stolen cattle, or collapse scaffolds. Mastered knots fire fluidly in real time; `KnotMinigame.gd` anchors knot unlocks and complex siege/rigging winches.
- **Universal Pick-Up, Stack & Parabolic Throw (`[E]`):** Lift crates, powder kegs, chairs, loot chests, livestock, or unconscious NPCs; stack props to reach roofs; hurl guards into canals or toss contraband straight onto moving barge decks.
- **Systemic Fire, Water & Powder Chemistry (`[R]`):** Spreading fire across dry grass, awnings, carts, oil slicks, and NPC cloaks (burning NPCs drop weapons and sprint for water, triggering bucket-brigade distractions); explosive powder kegs and flour dust cracking weak walls; sluice gates and water barrels dousing flames and washing loose loot downstream.

### 3.3 Golden Dragon Growth (Stages 1–4), Size-Shifting & Canonical Look
- **Canonical Visual Rule:** Across all 4 stages, the Golden Dragon (`HatchlingCompanion.gd`, `DragonFlightAirliftHelper.gd`, `HD2DDragonRig.gd`) **retains its obsidian-black scale coat accented with luminous royal-gold filigree, wing spars, and ember seams** (never broadly yellow-gold).
- **On-Demand Size-Shifting (`[X]`):** Growth unlocks higher **Max Potential** (Stages 1–4) via Diet, Farm Hoard Value, and Shrines, without permanently locking out small spaces—compress down to Stage 1/2 to hide in the cloak-sling or crawl through vents, then burst back to Stage 3/4 inside the vault.

| Stage | Form & Size | Core Sandbox & Puzzle Abilities |
| :--- | :--- | :--- |
| **Stage 1** | **Hatchling** *(Cat/Ferret)* | Cloak-sling concealment (`[X]`); crawls through drainage culverts & window grates; precision **Ember Stream** (`[R]`) for sconces, fuses, and oil; Gold-Sense shimmer near hidden relics. |
| **Stage 2** | **Fledgling** *(Wolf)* | Guard tackle/pin & knot-combo strike; **Wing-Gust** blasting props and armored guards off bridges into canals; resonance chime cracks brittle masonry; assists towing carts/livestock. |
| **Stage 3** | **Young Drake** *(Horse)* | **Rideable Ground & Low-Flight Mount** inside open-world regions; vaults city walls & canals; sustained **Golden Flame** (melts iron latches, fires copper boilers); airlifts cattle & heavy crates. |
| **Stage 4** | **Awakened Golden Dragon** *(Apex Wyrm)* | **Full Aerial Mount & Heavy Airlifter:** seamless flight across Flanders/Brabant/Meuse; airlifts loaded wagons/barges; sweeping flame strafes; aerial clashes with Church war-dragons. |

---

## 4. Pillar 3: GTA/RDR2 Organic Living World & Crime Simulation

We explicitly reject artificial "1-to-5 star" arcade heat meters and teleporting police. Crime, social life, and world reaction run organically through **`OrganicCrimeHelper.gd`**, **`LivingWorldRoutineHelper.gd`**, **`WorldClockWeather.gd`**, and the native **C++20 `wotb_rage` WorldBrain (`RageRuntimeBridge.gd`)**:

- **Real Sight, Earshot & Physical Witness Propagation:** If nobody sees or hears a theft or canal shove, nobody knows. Witnesses react proportionally to their `Courage`, `Greed`, and `Faction`—bakers chase with rolling pins, underpaid watchmen hesitate against a Stage 3 dragon, and alarms only spread if a fleeing witness physically reaches a patrol or alarm rope (interceptable via tackle, rope, bribe, or dragon intimidation).
- **Living Medieval Schedules & Social Life:** Continuous day/night clock and dynamic weather drive **6-stage NPC daily routines** (dawn stall opening, daytime trade/chores, rain-awning sheltering, dusk tavern gatherings, night lantern patrols), **2-NPC street gossip**, **Greet / Antagonize / Defuse** interactions, and **7 dynamic medieval random encounters** across roads, canals, and squares.
- **Faction Infighting, Personal Grudges & Organic Heat:** Collateral hits between *Townfolk*, *Merchants/Butchers*, *City Watch*, *Smugglers*, and *Church Inquisitors* spark live street brawls. Robbed NPCs hold personal grudges; repeated witnessed crimes spread neighborhood word-of-mouth and chalk wanted sketches over in-game days. Cool off by laying low at the farm, swapping cloak dye, tearing down sketches, or bribing the bailiff—and if knocked out, wake outside lockup with your confiscated contraband sitting physically inside the bailiff's evidence chest ready to steal back.

---

## 5. Pillar 4: Brabant Farmstead & Medieval-Dragon Automation Syndicate

Too lazy to farm by hand after snapping at Louvain, the Boy engineers an expanding **medieval agro-industrial & smuggling syndicate** (`FarmCatalog.gd`, `FarmHomesteadManager.gd`, `FarmLivestockHoardHelper.gd`, `BrabantFarmHD2DLayer.gd`, `FarmBuildPanel.gd`):

- **Brabant Water-Mill Megabase & Territory Expansion:** Drain fen quadrants, clear ruins, plant dragon char-fertilized crops (turnips, barley, hops, flax, fen-herbs), and stock livestock pens with bought or airlifted chickens, pigs, sheep, and prize Flemish cattle.
- **Tactile Medieval-Dragon Contraptions:**
  - **Great Mill Waterwheel:** Restores millrace torque (`+100%` processing/crop throughput).
  - **Dragon-Fired Copper Boiler Still:** Unlocked via *The Copper Boiler & Blood-Barge Heist*; brews high-value *Brabant Fen-Moonshine* automatically when powered and dragon-fired.
  - **Overhead Rope-Pulley Chutes & Conveyors:** Bruges Ropewalk engineering linking crop plots and pens directly into mills and stills with suspended wicker baskets.
  - **Auto-Millstones, Cheese Presses & Kilns:** Waterwheel- and fire-drake-driven processing chains.
- **Slacker Workforce & Automated Smuggling:** Recruit colorful dropouts (e.g., **"Lazy Hendrik"** the brewery apprentice, disgraced Louvain alchemists, quit watchmen) and rescued lesser dragons to tend boilers, harvest goods, run canal/airlift smuggling routes into Bruges, Louvain, and Ghent front-shops, and deposit passive coin + shiny trinkets directly into your roost.
- **Physical Dragon Shiny Hoard & Rube Goldberg Base Defense:** Every stolen candlestick, chalice, helmet, and coin visibly grows the **Hoard Mound** in your barn (raising dragon Max Potential). Wire tripwires, swinging pulley logs, spring-catapults, oil-slick sluices, and dragon-flame jets at the farm gates to yeet raiding Inquisitor tax collectors into the river automatically.

---

## 6. UX, Camera & Staging Standards (Locked In)

### 6.1 Dual-Mode Modern HD-2D Camera (`HD2DCameraRig.gd`, `HD2DRegionHost.gd`, `HD2DWorldHost.gd`)
1. **Default — Smooth Octopath/Zelda Tilted Diorama:** Crisp `34°–42°` pitch with critically-damped focus, velocity look-ahead ahead of movement, smooth elevation damping, and **soft foreground building cutaway/fade** when walking behind tall Flemish townhomes—eliminating violent 1-frame wall-bump zoom-ins and micro-jitter.
2. **On-Demand — Seamless RDR2/GTA Over-the-Shoulder 3D:** Smooth **RMB / Q-E orbit** and scroll-zoom (or camera toggle) glide organically below ~`9.5m` into a grounded over-the-shoulder 3D perspective (lower `14°–22°` pitch, subtle shoulder framing, wider `48°–54°` FOV, clean ground clearance), gliding seamlessly back out to Diorama anytime.
3. **Dynamic Contextual Framing:** Automatic smooth pullback and wider FOV when galloping on horses/carts or soaring in Stage 3–4 Dragon Flight, while preserving 100% compatibility with `[V]` vista toggles and automated visual audit camera overrides.

### 6.2 Strict Interior Isolation (All 6 Interior Suites)
Every interior space isolates **ONLY the active room or wing** so the player never glimpses adjacent buildings, neighboring wings, or exterior void:
- **Covered Suites:** 8-Wing Ghent Interior Suite (`GhentInteriorsHD2D*` — per-wing `WingRoot_<wing_id>` visibility toggling), Louvain Abbey Catacombs (`LouvainCatacombsHD2D*` — active floor/chamber isolation), Old Heverlee Golden Shrine (`OldHeverleeShrineHD2D*`), Uncle Willem's Cottage (`WillemHouseHD2D*`), Watchtower Hearth (`WatchtowerHearthHD2D*`), and Sanctuary Hall (`AnnaSanctuaryCh1HD2D*`).
- **Enclosed Atmosphere & Locked Room Camera Bounds:** Opaque dark surround skirts (`Color(0.02, 0.02, 0.03)`), warm interior mood lighting (zero exterior sky bleed), clean active-room front/side wall cutaway, and `set_interior_room_bounds(room_xz: Rect2)` clamping the camera pivot intimately inside the current room envelope.

### 6.3 Diegetic Craft & Zero Hand-Holding
- **Words Only Where Real-Life Words Exist:** Spoken speech, Dragon Mind-Voice telepathy, and physical in-world writing (Kestrel letters via `ParchmentNotePanel`, tavern boards, chalk sketches, `[M]` parchment map woodcut stamps & wax-seal pins).
- **Zero Keybind Spoilers in Dialogue:** Dialogue and Mind-Voice clues describe physical affordances (*"that rusted weir winch looks loose"*), never raw keycaps (`[E]`/`[F]`/`[R]`).

---

## 7. Codebase Architecture Mapping (Keep vs. Evolve)

| System / Asset | Status | Role in the Seamless Open-World Playthrough |
| :--- | :--- | :--- |
| **Unified HD-2D Open World (`HD2DWorldHost`, `WorldStreamManager`, `BorderlandConnectorLayer`, `WorldAtlasData`)** | **SHIPPED** | 3-ring seamless streaming across Bruges, Ghent, Brabant Fens, Louvain, Old Heverlee, Meuse Crossroads & Frontier Wilds with continuous stepped terraces, rivers, and 18 borderland landmarks. |
| **`PlayerBoy.gd` + `SandboxPhysicsHelper.gd`** | **SHIPPED** | Top-down/HD-2D protagonist with 3-hit knife/roll combat, universal 2-point rope tethering (`[F]`), carry/stack/throw (`[E]`), and spreading fire/water/powder chemistry (`[R]`). |
| **`HatchlingCompanion.gd` + `DragonFlightAirliftHelper.gd` + `HD2DDragonRig.gd`** | **SHIPPED** | Full Stages 1–4 Golden Dragon (canonical obsidian-and-gold coat), on-demand size-shifting (`[X]`), Wing-Gust, rideable in-map flight, and claw-airlifting. |
| **C++20 `wotb_rage` WorldBrain + `OrganicCrimeHelper.gd` + `LivingWorldRoutineHelper.gd` + `WorldClockWeather.gd`** | **SHIPPED** | Native world simulation, MultiMesh renderer (`RageHD2DRenderer`), 6-stage NPC routines, 2-NPC gossip, Greet/Antagonize/Defuse, 7 dynamic random encounters, zero stealth resets, organic witness/grudge/faction AI. |
| **`WorldCaperDirector.gd` + `ForestMapPanel.gd`** | **SHIPPED (Wave 3)** | Seamless Main Story & Optional Side-Caper orchestrator with diegetic `[M]` woodcut landmark stamps & medieval wax-seal caper pins. |
| **`FarmCatalog.gd` + `FarmHomesteadManager.gd` + `BrabantFarmHD2DLayer.gd` + `FarmBuildPanel.gd`** | **SHIPPED (Wave 3)** | Brabant Water-Mill homestead, crops, livestock pens, Dragon Shiny Hoard, plus Wave 1 Automation (Waterwheel, Copper Boiler Still, Rope-Pulley Chute, Lazy Hendrik). |
| **`HD2DCameraRig.gd` + 6 Isolated Interior Suites** | **SHIPPED (Wave 3)** | Dual-Mode Diorama ↔ Over-Shoulder 3D camera, foreground cutaway, dynamic mount/flight framing, and strict single-room interior isolation with locked room bounds. |
| **Playable Captain Anna (`AnnaSanctuaryCh1Region`, `VirelaiConvoyRaidRegion`)** | **RETIRED FROM MAIN LOOP** | 100% playable Boy + Golden Dragon campaign; Anna acts as exasperated NPC foil via Kestrel letters, and river barge raids are repurposed as Boy + Dragon heists. |

---

## 8. Implementation Status & Roadmap

### SHIPPED & VERIFIED (Phases 1–6A / Waves 1–3)

- [x] **Phase 1 — TOTK Physics & Organic GTA Crime Core:** Universal 2-point rope tethering (`[F]`), pick-up/parabolic throw (`[E]`), spreading fire/water/powder explosions (`[R]`), zero fade-to-black stealth resets, sight/earshot witnesses, personal grudges, and faction infighting (`SandboxPhysicsHelper.gd`, `OrganicCrimeHelper.gd`).
- [x] **Phase 2 — Rising Burnout Dialogue & The Post-Louvain Snap:** Sarcastic burnout choices across Book I → Louvain (`BurnoutDialogueData.gd`), canonical Post-Louvain farm flip, open-world unlock, and Anna's exasperated Kestrel dispatch loop.
- [x] **Phase 3 — Golden Dragon Stages 1–4, Size-Shifting & Shiny Hoard:** Wing-Gust, Guard Tackle, rideable in-map flight, cattle/crate airlifting, on-demand Stage 1–4 size compression (`DragonFlightAirliftHelper.gd`, `HD2DDragonRig.gd`), and the growing physical Hoard Mound (`FarmLivestockHoardHelper.gd`).
- [x] **Wave 1–2 — Seamless Connected HD-2D Open World, Visual Craft & C++20 `wotb_rage` Engine:**
  - Seamless 3-ring streamed HD-2D open world (`HD2DWorldHost`, `WorldStreamManager`, `BorderlandConnectorLayer`, `WorldTerraceField`) including `MeuseCrossroadsRegion` and the Grand Metropolis of `Ghent`.
  - 128×128 seamless PBR textures, normal-forge sync, pitched medieval architecture, leaded glass, sculpted 3D props, Bruges praam barges, textured cart cargo, Fresnel water, backlit foliage, and Ghent MultiMesh + baked vertex AO performance optimizations.
  - 18 diegetic borderland landmarks + `[M]` parchment woodcut ink-stamps + wayside stops.
  - Native C++20 `wotb_rage` WorldBrain + `RageHD2DRenderer` MultiMesh + `WorldClockWeather` + `LivingWorldRoutineHelper`: 6-stage NPC routines, 2-NPC gossip, Greet/Antagonize/Defuse, and 7 dynamic medieval random encounters.
  - Automated 25-Stop Full-Playthrough & 3D Geometry Audit (`PlaythroughVisualAudit.gd`), Perf Profiler (`PerfBenchmarkAudit.gd`), Visual A/B Diff, and Rapid-Review HTML gallery.
- [x] **Wave 3 — Dual-Mode Camera, Isolated Interiors, Flagship Open-World Capers & Farm Automation Wave 1:**
  - **Dual-Mode Modern HD-2D Camera:** Smooth Octopath/Zelda tilted diorama with velocity look-ahead & soft building cutaway ↔ seamless RMB/Q-E orbit & zoom into RDR2/GTA over-the-shoulder 3D + dynamic horse/dragon-flight pullback.
  - **Strict Interior Isolation:** Single-room/single-wing visibility isolation, opaque dark surroundings, and locked intimate room camera bounds across all 6 interior suites (8-Wing Ghent Suite, Louvain Catacombs, Old Heverlee Shrine, Willem's Cottage, Watchtower Hearth, Sanctuary Hall).
  - **Open-World Caper Director (`WorldCaperDirector.gd`) & First 3 Playable Capers:** Diegetic `[M]` wax-seal pins + `[F1]` jump presets for Flagship Main Story Caper #1 (*The Copper Boiler & Blood-Barge Heist* — weir sluice rope-winch / Stage 1 culvert sneak / Stage 3 dragon raid accidentally uncovering the Sacred Blood Reliquary), Optional Side Caper #1 (*Lord Van Dalen's Prize Bull* in Meuse Crossroads), and Optional Side Caper #2 (*Bruges Canal Moonshine Run* in Bruges City).
  - **Brabant Farm Automation Wave 1:** Rotating 3D Great Waterwheel, Dragon-Fired Copper Boiler Still, Overhead Rope-Pulley Conveyor, Recruitable Slacker Apprentice ("Lazy Hendrik"), live automation production loop, and Syndicate & Automation Homestead Ledger UI.

---

### NEXT PLAYABLE CAMPAIGN MILESTONES (Phase 6B → Endgame)

1. **Milestone 6B.1 — *Namur Cliff-Citadel: The Clara & Prize-Cow Rescue* (Main Story Caper #2):**
   - Build the limestone cliff fortress overlooking the Meuse (`namur_citadel`) with multi-approach Zelda-puzzle architecture: cable-hoist counterweights, foundry furnace sluice valves, Stage 1 drainage-grate infiltration, and Stage 3–4 cliffside aerial raid.
   - Comedic accidental plot collision: infiltrating the fortress to spring a confiscated prize bull / cheese-smuggler drops the Boy straight into the Church captive-harness yard where sister **Clara** is being held—and she is livid he came for a cow first.
2. **Milestone 6B.2 — *Rube Goldberg Tax-Collector Raid Defense* (Farm Syndicate Wave 2):**
   - Repurpose `CustomDungeonLogic` / `CustomDungeonHazards` into placeable farm-gate defense contraptions (tripwires, swinging pulley logs, spring-loaded catapults, oil-slick sluices, dragon-flame jets).
   - Wire escalating Inquisitor tithe squads & corrupt bailiff raids on the Brabant Water-Mill that players can either fight hands-on or watch get automatically launched into the river from their porch chair.
3. **Milestone 6B.3 — *Ghent Guild Turf & Rival Smugglers* (Urban Open-World Capers):**
   - Populate the Grand Metropolis of Ghent (`ghent_city` + its newly isolated 8-Wing Interior Suite) with Main/Side Capers: rival smuggler canal-toll blockades, secret warehouse fronts, Gravensteen evidence-vault heists, and automated Bruges–Ghent–Louvain smuggling routes feeding the Brabant ledger.
4. **Milestone 6B.4 — *Full Campaign End-to-End Flow (`Port of Bruges` → `Final Devildragon Climax`):***
   - Stitch the complete seamless playthrough arc from Port of Bruges harbor arrival through the Post-Louvain Snap, escalating Kestrel-dispatch capers, Clara's Namur sabotage, and the Stage 4 Awakened Golden Dragon climax against the Church's Devildragon ritual at the Blood-Citadel—uniting Anna, Clara, _Virelai_, _Kestrel_, and your entire absurd Brabant slacker-and-dragon syndicate for the finale.
