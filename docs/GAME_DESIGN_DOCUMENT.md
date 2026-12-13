# Wings of the Brotherhood — Game Design Document

> **Canonical Vision & Roadmap:** See [`docs/SANDBOX_PIVOT_MASTER_PLAN.md`](SANDBOX_PIVOT_MASTER_PLAN.md) for the deep systemic blueprint, Wave 1–3 shipped status, and Phase 6B campaign roadmap.
>
> **Core Manifesto:** **GTA 6–level polish and especially DEPTH over AAA scale, twisted through HD-2D pixel art, dark-medieval fantasy, Zelda-like systemic puzzles, and GTA 6 / RDR2-grade living-world systems.**  
> **North-Star Pitch:** **Medieval GTA + Zelda-Puzzle Open-World Playthrough** — a seamless dark-medieval action-adventure blending Main Story Capers, Optional Side Missions, and Organic Random Encounters with Zelda-like heist/dungeon puzzle craft, TOTK systemic physics, GTA/RDR2 living-world AI, and post-Louvain burnout farmstead automation.  
> **Engine:** Godot 4.3 (`GL Compatibility`, GDScript + native C++20 `wotb_rage` GDExtension)  
> **Setting:** Original Dark-Medieval Dragon Fantasy across 15th-century Flanders, Brabant & the Meuse Borderlands (`Port of Bruges`, `Bruges City`, `Ghent`, `Brabant Fens`, `Louvain`, `Old Heverlee`, `Meuse Crossroads`, `Namur`)  
> **Perspective:** HD-2D-First with **Dual-Mode Modern HD-2D Camera** (smooth Octopath/Zelda tilted diorama by default ↔ seamless RMB/Q-E orbit & zoom into RDR2/GTA over-the-shoulder 3D anytime) + legacy top-down 2D toggle (`[H]`)

---

## 1. Core North-Star Vision (Three Blended Pillars)

Wings of the Brotherhood is **not** tunnel-visioned on any single reference. Every hour of play weaves three distinct strengths into one cohesive open-world playthrough:

1. **GTA / RDR2-Style Seamless Open-World Campaign & Living Simulation:**
   - One connected medieval realm streamed seamlessly across cities, borderlands, rivers, and fens—driven by **Main Story Capers**, **Optional Side Hustles**, and **Organic Random Encounters** (`WorldCaperDirector.gd` + native C++20 `wotb_rage` WorldBrain).
   - Townsfolk and patrols live out **6-stage daily routines** under a continuous day/night and weather cycle, share **2-NPC street gossip**, respond to **Greet / Antagonize / Defuse**, and enforce crime organically through real sight/earshot witnesses, personal grudges, and faction infighting—with zero arcade star meters or fade-to-black stealth resets.
2. **Zelda-Like Systemic Puzzle Craft Inside Every Caper & Dungeon:**
   - Every heist, ruin, and stronghold is built around tactile physical affordances: sluice gates, counterweighted rope-winches, pressure switches, fire/water/oil/powder chemistry, brittle walls, and multi-approach solutions (e.g., shrinking your Golden Dragon to Stage 1 for a drainage-culvert vent-sneak vs. storming the pier at Stage 3–4 in an aerial raid).
3. **Post-Louvain Burnout Comedy & Brabant Farmstead Automation Syndicate:**
   - After Book I's earnest conspiracy thriller and Louvain's dark revelations, the overworked 17-year-old protagonist snaps (*"Fuck it g, I'm just going to live on a farm with my dragon"*), squatting a ruined Brabant water-mill and building an absurd **medieval-dragon automation syndicate** (Great Waterwheel, Dragon-Fired Copper Boiler Still, Overhead Rope-Pulley Conveyors, Slacker Workforce, Dragon Shiny Hoard, and smuggling routes)—while **Captain Anna's furious Kestrel letters** and petty hustles keep dragging him accidentally straight back into the Devildragon main plot.

---

## 2. Story Premise & Campaign Arc

### 2.1 Book I — Prologue: "Smoke Over Flanders" *(Shipped — Sandbox Rules & Burnout Dialogue Active)*

- **Protagonist:** A boy named by the player (`GameState.player_name`, default **Bram**), born in **Louvain**. At age 8, his veteran Dragon Hunter parents were killed near **Old Heverlee**; told a dragon slew them, he grew up hating dragons.
- **Port of Bruges & Sanctuary (Age 12 → 17):** Living with **Uncle Willem** and sister **Clara** (a **Bruges Ropewalk** cordage-maker), Clara is abducted during a night raid—leaving a snapped dragon-harness strap tied with her signature whipping-knot. Intercepted by the outlawed **Brotherhood of Dragon Riders**, the boy is spared by **Captain Anna** (secretly his mother's sister). Over five years aboard Anna's emerald dragon **_Virelai_**, he heals a captive silver-slate courier dragon (**Kestrel**, `she/her`) and outgrows his hatred.
- **Obsidian Hollow & Midnight Heist (Age 17):** A storm ambush separates him from _Virelai_ in the **Whispering Pines**, where he rescues a black-with-gold egg entrusted by a dying **Black-Scaled Dragon**. Returning to Bruges, he discovers **Father Anselm** and the **Inquisitor** have placed a dawn bounty on any black-and-gold egg. Lying to the Brotherhood Council to stop them locking it in an iron Ghent vault, he steals the egg back at midnight and flees aboard **Kestrel**—with rising deadpan **"Burnout"** dialogue choices foreshadowing how sick he is of everyone's errands.

### 2.2 Book II+ — "The Golden Heir" & The Post-Louvain Open-World Flip

- **The Church's Devildragon Conspiracy:** Publicly preaching dragon extermination, the Church's Inquisitor cabal is secretly harvesting **live dragon blood and dragon hearts** to summon a catastrophic **Devildragon** and seize continental rule.
- **The Golden Dragon Prophecy & Canonical Look:** Ancient lore foretells **only a true Golden Dragon** can unite dragonkind and defeat the Devildragon. The dying Black-Scaled Dragon guarded the last **Golden Heir**. Across all 4 growth stages, the Golden Dragon **retains its signature obsidian-black scale coat illuminated by royal-gold filigree, wing spars, and ember seams** (never broadly yellow-gold).
- **The Parents' Betrayal & Clara at Namur:** At **Old Heverlee**, the parents uncovered the Devildragon ritual inside an excavated dragon-shrine and hid its **Ritual Key**; the Church murdered them to bury the secret. Five years later, raiders abducted **Clara** to weave iron-hemp captive harnesses at the **Namur Cliff-Citadel**, only later discovering her parentage.
- **100% Boy + Golden Dragon Focus (The Flip):** Playable Captain Anna chapters are retired from the core campaign. Right after cracking the **Louvain Catacombs** and **Old Heverlee Shrine**, the Boy snaps, claims the **Brabant Fens Water-Mill**, and launches into the seamless open world. **Captain Anna** wages her covert war off-screen and stays anchored as the exasperated straight-man foil via **Kestrel dispatches**—so the Boy advances the Devildragon plot and Clara's rescue through chaotic, greedy capers (stealing a copper moonshine boiler that happens to hold the Sacred Blood Reliquary; raiding Namur for a prize bull and stumbling straight into Clara).

---

## 3. Core Gameplay Systems

### 3.1 Growing Golden Dragon Companion (`HatchlingCompanion`, `DragonFlightAirliftHelper`, `HD2DDragonRig`)

The Golden Dragon progresses across **4 stages of Max Potential** via Diet, Farm Hoard Value, and Shrines—while **On-Demand Size-Shifting (`[X]`)** lets him compress down to Stage 1/2 for cloak-sling stealth or vent-crawling anytime and burst back up to Stage 3/4 on command:

1. **Stage 1 — Hatchling** *(Cat/Ferret-sized)*: Hides in the **Cloak-Sling (`[X]`)**; crawls through drainage culverts & window grates; fires short **Ember Streams (`[R]`)** to light sconces, oil slicks, and fuses; shimmers with **Gold-Sense** near relics and hidden latches.
2. **Stage 2 — Fledgling** *(Wolf-sized)*: Lunges to tackle/pin guards & execute knot-combos; flaps a **Wing-Gust** knocking props and armored guards into canals; **Resonance Chirp** cracks brittle masonry and jams alarm bells; helps tow handcarts.
3. **Stage 3 — Young Drake** *(Horse-sized)*: **Rideable Ground & Low-Flight Mount** inside open-world regions; vaults city palisades and canals; sustained **Golden Flame** melts iron clamps and fires copper boilers; claw-airlifts stolen cattle and heavy crates.
4. **Stage 4 — Awakened Golden Dragon** *(Apex Obsidian-and-Gold Wyrm)*: **Full Aerial Mount & Heavy Airlifter** across Flanders, Brabant, and the Meuse; airlifts loaded wagons/barges; sweeping flame strafes; unites _Virelai_, _Kestrel_, and rescued wild dragons for the Devildragon climax.

- **Stuck-Time Telepathic Hints (Zero Key Spoilers):** No hint button; if the player stalls on a puzzle or heist, the Dragon offers a contextual Mind-Voice observation about physical affordances (*"that sluice rope looks frayed"*), never citing keycaps.

### 3.2 Zelda-Like Systemic Puzzles, Combat & TOTK Physics (`SandboxPhysicsHelper`, `PlayerBoy`)

- **Universal Rope & Knot Craft (`[F]`):** Beyond classic puzzle hooks, `[F]` tethers **any two world entities (`Entity A ↔ Entity B`)**—lashing guards to moving Bruges canal barges, clotheslining pursuing patrols, cranking weir sluices, towing stolen livestock, or yanking shields with the *Bruges Whipping-Knot*. The mouse-driven pegboard (`KnotMinigame.gd`) unlocks new knots and drives high-stakes rigging/siege winches, while mastered knots fire fluidly in real time.
- **Universal Pick-Up, Stack & Throw (`[E]`):** Lift crates, powder kegs, loot, chickens, or knocked-out NPCs; stack props to climb roofs; hurl enemies into canals or toss contraband directly onto barge decks.
- **Spreading Fire, Water & Powder Chemistry (`[R]`):** Fire spreads across dry grass, market awnings, wagons, oil slicks, and NPC cloaks (burning guards sprint for canals; market fires create bucket-brigade distractions); powder kegs blast weak walls; opening sluices or smashing water barrels extinguishes flames and washes props downstream.
- **Snappy Melee Combat (`[V]` / LMB & `[C]` Roll):** 3-hit directional dock-knife combo, crisp dodge-counter strikes, and seamless knot-to-dragon combo finishers.

### 3.3 GTA/RDR2 Living World & Organic Crime AI (`wotb_rage`, `OrganicCrimeHelper`, `LivingWorldRoutineHelper`)

- **Native C++20 `wotb_rage` WorldBrain & MultiMesh Renderer (`RageRuntimeBridge.gd`, `RageHD2DRenderer.gd`):** Simulates traffic, road convoys, canal barges, mounts, and **7 dynamic medieval random encounters** across the open world at high frame rates.
- **Continuous Clock, Weather & 6-Stage Routines (`WorldClockWeather.gd`):** Dawn/Morning/Noon/Afternoon/Dusk/Night lighting and Clear/Overcast/Drizzle/Rain weather drive NPC daily schedules (market stalls, chores, rain-awning shelter, dusk tavern crowds, night lantern shifts), **2-NPC street gossip**, and **Greet / Antagonize / Defuse** interactions.
- **Zero Star Meters, Zero Stealth Resets:** Crime propagates only through real sight/earshot witnesses fleeing to patrols or alarm ropes. Individual NPCs hold personal grudges; collateral hits spark live **faction infighting** (*Townfolk*, *Guilds*, *City Watch*, *Smugglers*, *Inquisitors*); knocked-out players wake outside lockup with confiscated loot physically stored in the bailiff's evidence chest waiting to be stolen back.

### 3.4 Brabant Farmstead & Medieval-Dragon Automation Syndicate (`FarmHomesteadManager`, `FarmCatalog`)

- **Caper-Driven Homestead Progression:** Completing open-world capers unlocks and stocks your expanding Brabant Water-Mill syndicate—connecting roaming Zelda-heists directly to home-base growth.
- **Tactile Contraptions & Workforce:** Build the rotating **Great Mill Waterwheel**, **Dragon-Fired Copper Boiler Still** (unlocked by *The Copper Boiler & Blood-Barge Heist*), **Overhead Rope-Pulley Chutes**, crop plots, livestock pens, and recruitable slacker hands (e.g., **"Lazy Hendrik"**) who automate harvests, brew *Brabant Fen-Moonshine*, run smuggling routes, and drop passive coin + shiny baubles straight onto your **Physical Dragon Hoard Mound**.

---

## 4. UX, Camera, Staging & Diegetic Standards (Locked In)

### 4.1 Dual-Mode Modern HD-2D Camera (`HD2DCameraRig.gd`, `HD2DRegionHost.gd`, `HD2DWorldHost.gd`)
- **Smooth Octopath/Zelda Tilted Diorama (Default):** Critically-damped follow with velocity look-ahead, smooth elevation damping, and **soft foreground building cutaway/fade** instead of violent wall-bump zoom-ins.
- **Seamless RDR2/GTA Over-the-Shoulder 3D (Anytime):** RMB / Q-E orbit and zoom-in smoothly transition into a low-pitch (`14°–22°`), wider-FOV over-the-shoulder 3D camera behind the Boy, gliding smoothly back out into Diorama whenever desired.
- **Dynamic Contextual Pullback:** Automatically widens FOV and pulls back cleanly during horse/cart gallops and Stage 3–4 Dragon Flight.

### 4.2 Strict Interior Isolation
- Every interior (**8-Wing Ghent Interior Suite**, **Louvain Catacombs**, **Old Heverlee Shrine**, **Willem's Cottage**, **Watchtower Hearth**, and **Sanctuary Hall**) renders **ONLY the active room or wing** surrounded by opaque dark framing—zero peeking into adjacent wings, neighboring buildings, or exterior sky/void.
- Each interior stage locks camera movement tightly to the current room's XZ envelope via `set_interior_room_bounds(room_xz: Rect2)` with clean front/side wall cutaway.

### 4.3 Diegetic Presentation & HUD Discipline
- **Words Only Where Real-Life Words Exist:** Spoken speech, Mind-Voice telepathy, and authentic in-world documents (Kestrel letters, harbor notices, wanted sketches, `[M]` woodcut landmark stamps & medieval wax-seal caper pins).
- **Zero Hand-Holding:** Never put raw keycaps (`[E]`, `[F]`, `[R]`, `[V]`, `[C]`, `[M]`) inside dialogue or telepathy.

---

## 5. World Map, Shipped Status & Next Campaign Milestones

### 5.1 Playable World Regions & Isolated Interiors

| Region / Suite | Role & Key Features | Status |
| :--- | :--- | :--- |
| **Port of Bruges & Willem's Cottage** (`bruges`, `house`) | Book I arrival, _De Zwaan_ cog, Ropewalk, harbor stealth/sandbox, isolated cottage interior. | **Shipped** |
| **Sanctuary, Frontier Wilds & Watchtower Hearth** (`sanctuary`, `wilds`, `hearth`, `flight`) | Brotherhood cliffside base, _Virelai_ sky sorties, Whispering Pines egg rescue, isolated hearth & hall. | **Shipped** |
| **Bruges Outskirts & Walled City of Bruges** (`outskirts`, `bruges_city`) | Canal praam barges, counterweighted drawbridge, market squares, *Bruges Canal Moonshine Run* caper. | **Shipped** |
| **Grand Metropolis of Ghent & 8-Wing Interior Suite** (`ghent_city`, `ghent_interiors`) | Massive Flemish metropolis (MultiMesh + baked vertex AO) + 8 strictly isolated interior wings (Tavern, Gravensteen, Vault, St. Bavo, Belfry, Vleeshuis, Foundry, Beguinage). | **Shipped** |
| **Brabant Reed-Fens & Water-Mill Syndicate** (`brabant_fens`) | Hatching site, post-Louvain farmstead & automation hub (Waterwheel, Copper Boiler Still, Rope-Pulley Chute, Lazy Hendrik, Shiny Hoard), Flagship *Copper Boiler & Blood-Barge Heist*. | **Shipped** |
| **Circular Louvain & Abbey Catacombs** (`louvain`, `louvain_catacombs`) | "De Kuip" university/bell city, Sint-Pieterskerk crane, 3-floor isolated Zelda catacombs dungeon. | **Shipped** |
| **Old Heverlee Woods & First Golden Shrine** (`old_heverlee`, `old_heverlee_shrine`) | Haunted woods, Zoet Water Creek, isolated 3-chamber subterranean Golden Dragon Shrine. | **Shipped** |
| **Meuse Toll-Bridge & Noble Crossroads** (`meuse_crossroads`) | Gilded Boar Inn, fortified Meuse toll-bridge, Lord Van Dalen's noble pastures, *Prize Bull Heist* side caper, live road convoys. | **Shipped** |
| **Borderland Open-World Connectors** (`BorderlandConnectorLayer`) | Seamless 3-ring streamed roads, rivers, 18 diegetic landmarks + `[M]` woodcut ink-stamps + wayside stops. | **Shipped** |
| **Namur Cliff-Citadel & Blood-Citadel** (`namur_citadel`, `blood_citadel`) | Limestone cliff fortress (*Clara/Cow Rescue* Zelda-puzzle heist) & final Devildragon ritual climax. | **Next (Phase 6B)** |

### 5.2 Shipped Waves (1–3) vs. Next Playable Milestones (Phase 6B)

- **Shipped (Waves 1–3):** Seamless connected HD-2D open world; 128×128 seamless PBR textures & pitched medieval architecture; 18 diegetic borderland landmarks + `[M]` woodcut stamps + wayside stops; C++20 `wotb_rage` WorldBrain + 7 dynamic encounters + 6-stage NPC routines + gossip + Greet/Antagonize/Defuse; Automated 25-Stop Playthrough & 3D Geometry Audit + Perf Profiler; Dual-Mode Modern HD-2D Camera (`Diorama ↔ Over-Shoulder 3D`); Strict Single-Room/Wing Interior Isolation across all 6 interior suites; `WorldCaperDirector` with Flagship *Copper Boiler & Blood-Barge Heist*, *Prize Bull Heist*, and *Bruges Moonshine Smuggle*; and Brabant Farmstead Automation Wave 1.
- **Next Playable Campaign Milestones (Phase 6B):**
  1. **Namur Cliff-Citadel Clara/Cow Rescue** (Zelda-puzzle cliff fortress heist + accidental sister rescue).
  2. **Rube Goldberg Tax-Collector Raid Defense** (placeable farm-gate traps vs. escalating Inquisitor raids).
  3. **Ghent Guild Turf & Rival Smugglers** (urban underworld capers & automated inter-city smuggling).
  4. **Full Campaign End-to-End Flow** (`Port of Bruges` → Post-Louvain Snap → Namur → Stage 4 Awakened Golden Dragon Devildragon Climax).

### 5.3 Technical References
- Fast symbol lookup: [`docs/CODE_MAP.md`](CODE_MAP.md)
- Subsystem architecture & line-count guardrails: [`docs/ARCHITECTURE.md`](ARCHITECTURE.md)
- World portal/spawn topology: [`docs/WORLD_TOPOLOGY.md`](WORLD_TOPOLOGY.md)
- Diegetic & lore continuity rules: [`docs/LORE_COMPENDIUM.md`](LORE_COMPENDIUM.md), `.agents/rules/story-and-lore-continuity.md`
