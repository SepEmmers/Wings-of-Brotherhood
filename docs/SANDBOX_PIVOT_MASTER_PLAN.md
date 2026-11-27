# Wings of the Brotherhood — GTA + TOTK + Automation Sandbox Pivot Master Plan

> **Status:** Canonical Design Blueprint (Approved via `/grill-me` Design Interview — Ready for Implementation)  
> **Core Pitch:** A dark-medieval 2D / HD-2D action-adventure RPG that starts as an earnest dragon-rider conspiracy tale, retrofitted from minute one with **Tears of the Kingdom systemic physics** and **GTA-style organic reactive NPCs**, until right after Leuven the burned-out 17-year-old protagonist canonically snaps—*"Fuck it g, fuck all this finding my parents bullshit, I'm too lazy for that shiz. I'm just going to live on a farm with my dragon g."*—flipping the game wide open into a satirical **medieval dragon crime, physics & mega-farm automation sandbox**.

---

## 1. The Four-Pillar Fusion (No Tunnel Vision)

Every feature we build serves the interplay of these **four equal pillars**:

```text
               ┌──────────────────────────────────────────────────┐
               │           WINGS OF THE BROTHERHOOD               │
               │   Flanders/Brabant Setting, Boy + Golden Dragon, │
               │   Burnout Comedy Twist & Accidental Plot Clashes │
               └────────────────────────┬─────────────────────────┘
                                        │
        ┌───────────────────────────────┼───────────────────────────────┐
        ▼                               ▼                               ▼
┌───────────────────────┐   ┌───────────────────────┐   ┌───────────────────────┐
│   TOTK-STYLE PHYSICS  │   │  GTA ORGANIC WORLD AI │   │  FARM, HUSTLE & BIG   │
│    & IMPROVISATION    │◄─►│   & CRIME SIMULATION  │◄─►│  MEDIEVAL AUTOMATION  │
├───────────────────────┤   ├───────────────────────┤   ├───────────────────────┤
│ • Universal Rope [F]  │   │ • Zero Star/Bell UI   │   │ • Squat Brabant Mill  │
│ • Spreading Fire [R]  │   │ • Sight/Earshot &     │   │ • Stolen Livestock &  │
│ • Pick Up & Throw [E] │   │   Personal Grudges    │   │   Shiny Junk Hoard    │
│ • Dragon Slapstick &  │   │ • Word-of-Mouth Heat  │   │ • Rope/Pulley/Boiler  │
│   Size-Shifting (1-4) │   │ • Faction Infighting  │   │   Factory Contraptions│
└───────────────────────┘   └───────────────────────┘   │ • Slacker & Dragon    │
                                                        │   Smuggling Syndicate │
                                                        └───────────────────────┘
```

---

## 2. Narrative Structure, Tone & The "Post-Leuven Snap"

### 2.1 Pre-Flip Campaign (Book I → Leuven): Rising Burnout + Sandbox Rules
We **do not scrap** the existing Book I (`Port of Bruges` → `Willem's House` → `Sanctuary` → `Frontier Wilds` → `Bruges City`) and Book II Act I (`Brabant Fens Hatching` → `Louvain / Leuven`). Instead, we upgrade them in two ways:
1. **Gameplay — Full Sandbox Rules From Minute One:**
   - **No more "Spotted = Fade-to-Black Reset":** Getting seen by watchmen in Port of Bruges, Bruges City, Outskirts, or Leuven never resets the scene. It triggers organic witness/chase/brawl reactions.
   - **Universal Physics Active Early:** Rope tethering (`[F]`), picking up and throwing props (`[E]`), spreading fire/explosions, and creative objective bypasses work across every Book I and Book II map.
2. **Story — The "Burnout / Intrusive Thoughts" Build-Up:**
   - Throughout Book I and Leuven, Everyone treats the Boy like an unpaid errand mule (*"Bram, haul those crates! Bram, muck the dragon stalls! Bram, carry this 40-pound egg through a blizzard! Bram, haul 3 tons of limestone up St. Peter's crane and decode 1422 Latin tax decrees in a sewer!"*).
   - Dialogue includes deadpan, sarcastic **"Burnout / Lazy Intrusive Thought"** choices showing him getting progressively more tired of everyone's melodrama.

### 2.2 The Flip Moment (Right After Leuven / Old Heverlee Edge)
- After cracking the Leuven Abbey Catacombs/Library and seeing the heavy dark-fantasy revelations pile up (murdered parents at Old Heverlee, Inquisitor blood-rituals, Clara dragged to Namur, Ancient Golden Dragon Prophecy), **something switches in the Boy's head**.
- **The Canonical Snap:**
  > **Boy:** *"Fuck it g, fuck all this finding my parents bullshit, I'm too lazy for that shiz. I'm just going to live on a farm with my dragon g."*
  > **Dragon (Mind-Voice):** *"Honestly? Based. Let's go steal a cow and take a nap."*
- **What Opens Up:**
  - The game flips into the **Open Flemish/Brabant Sandbox**.
  - The ruined water-mill in **Brabant Fens** becomes your squat-farm homestead and future automation megabase.
  - All regions (`Brabant Fens`, `Louvain`, `Old Heverlee`, `Bruges City`, `Bruges Outskirts`, `Port of Bruges`, `Sanctuary`) unlock for free travel, hustles, heists, and smuggling.

### 2.3 How the Main Story Advances Post-Flip (Annoyance + Accidental Hustles)
- **Playable Captain Anna is SCRAPPED:** 100% of gameplay focuses on the Boy and his Golden Dragon. (`AnnaSanctuaryCh1Region` and `VirelaiConvoyRaidRegion` are retired from the required campaign flow or repurposed as Boy+Dragon raids).
- **Anna as the Exasperated "Straight Man" via Kestrel:**
  - Captain Anna is still desperately trying to run a serious covert dragon war against the Church.
  - She sends increasingly furious Kestrel dispatches to your farm (*"Bram! The High Inquisitor is moving blood-wagons through Hesbaye! Why did Kestrel fly back with a receipt for 40 barrels of untaxed turnip mash?!"*).
- **The Plot Collides With You in Two Ways:**
  1. **The Plot Annoys Your Farm:** Inquisitor tax collectors, zealot patrols, or blood-harvest convoys trespass through your fen routes, demand tithes, or trample your prize crops—forcing you to deal with them purely because they messed with your property.
  2. **Accidental Story Progression Through Petty Hustles:** You advance the grand Devildragon/Clara storyline *by accident* while doing greedy side-hustles:
     - *Example A:* You raid a heavily guarded Church river convoy just to steal copper boilers for your automated moonshine distillery—and accidentally steal the High Inquisitor's **Sacred Blood Reliquary**.
     - *Example B:* You infiltrate the **Namur Cliff-Citadel** to break out your best cheese-smuggler (or recover a confiscated prize bull) and accidentally stumble into your sister **Clara**, who is furious that you came for a cow instead of her.

---

## 3. Pillar 2: TOTK-Style Universal Physics & Dragon Chemistry

Every region (`RegionBase`) shares a unified physical interaction layer (`scripts/systems/SandboxPhysicsHelper.gd`) where props, NPCs, carts, boats, livestock, and your dragon obey consistent systemic rules.

### 3.1 Universal Rope Tethering (`[F]`)
Instead of only snapping to pre-scripted green grapple pegs, `[F]` fires a physical rope that can **tether any two entities (`Entity A ↔ Entity B`)**:
- **NPC-to-Vehicle / Boat / Cart:** Tie a guard's belt to a moving Bruges canal barge or runaway horse cart to yank him down the street or straight into the canal.
- **NPC-to-NPC / Dual-Anchor Clothesline:** Tie two chasing guards together so they trip each other, or string a taut rope between two trees/lampposts across an alley to clothesline pursuing patrols.
- **Towing & Airlifting:** Tie a crate, treasure chest, powder keg, cart, or stolen cow to yourself or your Stage 2–4 Dragon to tow or airlift it across the map and back to your farm.
- **Structural Yanking:** Tie weak supports, market awnings, scaffolds, or bell-ropes to heavy weights or waterwheels to collapse them onto enemies.

### 3.2 Pick Up, Carry, Stack & Throw Anything (`[E]`)
Building on `PlayerBoy.CARRY_PROPS`:
- **Universal Grab:** Almost any loose world object—crates, barrels, powder kegs, chairs, cabbages, bread loaves, chickens, anvils, shiny church candlesticks, or **unconscious/tied-up NPCs**—can be picked up overhead.
- **Directional Throw & Slapstick Impact:** Press `[E]` / `[V]` while carrying to hurl the object along a parabolic arc:
  - Knock guards off bridges into canals (instant splash takeout for heavy-armored guards!).
  - Toss stolen loot or unconscious VIPs directly onto the deck of a canal barge or farm cart.
  - Stack crates/barrels to climb onto rooftops or block narrow alley gates.
  - Throw meat/food to distract guard dogs—or toss it straight into your dragon's open jaws.

### 3.3 Systemic Fire, Water & Explosion Chemistry (`[R]`)
- **Spreading Fire Simulation:**
  - World surfaces and props carry flammability tags (`dry_grass`, `crop_field`, `market_awning`, `wooden_cart`, `crate`, `oil_slick`, `npc_cloak`).
  - Igniting one tile/prop with your dragon's ember stream (`[R]`) or a dropped lantern physically spreads fire to adjacent flammable objects.
- **Emergent Fire Reactions:**
  - **NPCs on Fire:** Any NPC whose cloak catches fire drops their weapon, screams, and pathfinds at double speed toward the nearest canal, river, fountain, or water trough to jump in.
  - **Crowd Distraction:** Setting a market stall or distant hay wagon ablaze draws nearby citizens (forming bucket brigades) and guards away from guarded shops/vaults, leaving them wide open for robbery.
- **Oil, Flour & Powder Keg Explosions:**
  - Igniting a powder keg, alchemist flask, or flour-mill dust cloud triggers a concussive blast with radial physics knockback, launching nearby props/NPCs and cracking Weak Masonry walls.
- **Water & Sluice Dousing:**
  - Opening water-mill sluice gates, knocking over water barrels, or luring burning things into canals extinguishes fire and washes loose props downstream.

### 3.4 Dragon Growth (Stages 1–4), Size-Shifting & Slapstick Commands
The Golden Dragon (`HatchlingCompanion.gd`) evolves across **4 stages of Max Potential** driven by Diet + Farm Hoard Value + Relics, while retaining the ability to **shift size down/up on demand**:

| Stage | Form & Size | Core Sandbox & Slapstick Abilities |
| :--- | :--- | :--- |
| **Stage 1** | **Hatchling** *(Cat/Ferret-sized)* | Hides undetected inside your **Cloak-Sling (`[X]`)**; crawls through tiny drainage culverts & window grates; shoots short **Ember Streams**; sneaks onto shop counters/tables to snatch keys, purses, or sausages. |
| **Stage 2** | **Fledgling** *(Wolf-sized)* | Too big for the sling unless shifted down; lunges to **tackle/pin guards**; flaps a **Wing-Gust** that blows market stalls, loose props, and NPCs off bridges into canals; helps tow handcarts and sheep. |
| **Stage 3** | **Young Drake** *(Horse-sized)* | **Rideable Ground & Low-Flight Mount** right inside region maps! Vaults over city palisades/canals, breathes sustained **Golden Flame** (melts iron locks/shields, fires big boilers), and airlifts cows/heavy crates in its claws. |
| **Stage 4** | **Awakened Golden Dragon** *(Apex Obsidian-and-Gold Wyrm)* | **Full Aerial Mount & Heavy Airlifter:** Take off and land anywhere in Bruges, Leuven, or Brabant; airlift entire loaded wagons or canal boats; unleash sweeping napalm strafes; dogfight Church war-dragons over city rooftops. |

- **On-Demand Size-Shifting (Max Potential vs. Current Form):**
  - Growing to Stage 3 or 4 dictates your dragon's **maximum unlocked form**, NOT a permanent lock out of small spaces.
  - Using alchemical snacks/abilities (e.g., *Fen-Mint Compress* / *Core Venting*, or a quick posture wheel `[X]`), your dragon can **compress his ember-core to shrink back down to Stage 1 or 2** whenever you want to tuck him into your cloak, sneak into a tavern, or send him through a tiny sewer grate—and then **pop back up to Stage 3/4** inside the vault room to cause absolute mayhem!

---

## 4. Pillar 3: GTA-Style Organic Living World & Crime Simulation

We explicitly **reject** an artificial arcade "1-to-5 Bell/Star UI meter" where police magically spawn out of thin air. Instead, crime, reactions, and reputation work **organically like real life** (`scripts/systems/OrganicCrimeHelper.gd`).

### 4.1 Real Sight, Earshot & Personality Simulation
Every NPC in the world runs a lightweight state machine driven by **Sight/Sound Perception** + **Personality Traits (`Courage`, `Greed`, `Faction`, `GrudgeMemory`)**:
1. **If Nobody Sees or Hears It, Nobody Knows:**
   - Steal a wheel of cheese behind a shopkeeper's back, or yank a lone watchman into a canal at night when no one is looking? Zero magical heat.
2. **Proportional, Human Reactions (Blurred Lines, Not Rigid Tiers):**
   - **Petty Slight / Shoving / Minor Theft:** If only a baker sees you swipe a loaf or bump his stall, he doesn't summon the army—he yells *"Hey! You little shit!"* and chases you himself with a rolling pin or calls out to the single watchman at the end of the lane.
   - **Self-Preservation vs. Bravery:** A lone, underpaid municipal watchman who sees your Stage 3 dragon roast a cart won't suicidal-charge you—he'll freeze, say *"Nope, they pay me two groschen a week"*, and either look the other way or sprint toward the guardhouse for backup.
   - **Physical Witness Propagation:** For a localized crime to become a neighborhood manhunt, a witness or fleeing guard must **physically run within earshot of a patrol or reach a parish alarm rope**. If you tackle them, tether them to a signpost with `[F]`, bribe them with a few coins, or intimidate them with your dragon, the alarm never spreads.
   - **Opportunistic Citizens:** Greedy beggars, rival merchants, or dock thieves will actually **loot knocked-out guards or burning market stalls** during the chaos you create (and sometimes get blamed by arriving guards!).

### 4.2 Emergent Faction Infighting
NPCs belong to distinct factions with pre-existing tensions:
- **Factions:** *Townfolk/Peasants*, *Merchants & Butchers' Guild*, *Municipal City Watch*, *Smugglers/Underworld*, and *Church Inquisitors/Catchpoles*.
- **Collateral Damage Brawls:** If a City Watchman swings at you and accidentally hits a Butcher, or if your dragon tricks an Inquisitor crossbowman into shooting a Guild guard, **the two factions immediately start brawling with each other in the street**, letting you slip away (or loot the winners).

### 4.3 Personal Grudges & Word-of-Mouth Neighborhood Notoriety
- **Face Memory & Personal Grudges:**
  - Individual NPCs you rob, beat up, or tie to barges remember you. Next time you walk down their street, that specific baker will curse you out, refuse to trade, hike prices, or immediately shout for nearby guards.
- **Slow Word-of-Mouth Notoriety (Over Days):**
  - If you repeatedly cause high-profile chaos in a district and leave lots of witnesses talking, word gradually spreads through local taverns and guardhouses over in-game days.
  - Patrols in *that specific town/district* start recognizing your description ("kid in a green jerkin with an obsidian-and-gold dragon") on sight, and rough chalk wanted sketches appear on walls.
- **Organic Ways to Cool Off or Manipulate Reputation:**
  - Lay low at your Brabant Farmstead for a few days while your automated empire runs.
  - Change your outfit/cloak dye or tuck your shrunk Stage 1 dragon out of sight.
  - Tear down chalk sketches before patrols read them.
  - **Bribe or Intimidate the Local Bailiff / Tavern Fence** to "lose" the witness reports.
- **Getting "Busted / Knocked Out" (No Game-Over Screen):**
  - If guards manage to knock you out, you wake up outside the local bailiff's lockup (or dumped in a canal/back at your farm) minus a pocket fine and your confiscated contraband—which is physically sitting in the bailiff's evidence chest waiting for you to break back in and steal it back!

---

## 5. Pillar 4: The Brabant Farmstead, Hustles & "Go BIGGG" Medieval-Dragon Automation

When the Boy snaps after Leuven (*"I'm too lazy for quests, I'm living on a farm"*), his laziness drives the ultimate comedic progression: **because he's too lazy to farm by hand, he engineers a massive automated medieval agro-industrial & smuggling syndicate**.

### 5.1 Squatting & Expanding the Brabant Fens Megabase
- **Starting Plot:** The ruined water-mill and marshland in `BrabantFensRegion.gd`.
- **"Go BIGGG" Territory Expansion:**
  - You aren't stuck in a tiny 10×10 crop patch. By repairing weirs, draining fen quadrants, clearing timber/ruins, and buying (or forging deeds for) adjacent marshlands, river docks, and windmills, you can expand your buildable homestead across the **entire Brabant Fens region**—and eventually purchase secret **warehouse fronts and underground cellars inside Leuven and Bruges**.

### 5.2 Dragon-Assisted Farming & "Acquired" Livestock
- **Crops & Soil Chemistry:** Plant turnips, barley, hops, flax, and alchemical fen-herbs. Your dragon can **char-fertilize** fields with low ember sweeps (2× growth speed) and roast crows/pests.
- **Livestock (Bought or Stolen):** Build pens for chickens, pigs, sheep, and prize Flemish dairy cows. You can buy them legally at market—or **tie them to your dragon with `[F]` at night and airlift them straight out of a rich noble's pasture**.

### 5.3 Contraption, Pulley & Dragon-Boiler Automation (Factorio / Create-Mod Style)
Using the Boy's Bruges Ropewalk engineering background and modular build pieces (`scripts/systems/FarmAutomationHelper.gd`):
- **Mechanical Power & Rope/Pulley Networks:**
  - Repair the **Great Waterwheel** and build **Flemish Windmills** to generate rotational torque.
  - String **Rope-and-Pulley Overhead Conveyors**, **Wooden Sluice Flumes**, and **Hopper Chutes** that physically move harvested crops, milk jugs, wool, meat, and ore from fields/pens into processing sheds.
- **Automated Processing Stations:**
  - **Auto-Millstones & Mash Vats:** Grind barley and mash hops using waterwheel power.
  - **Auto-Butcher & Cheese Presses:** Mechanical cleaver rigs (automating the butcher block!) and weighted rope-presses aging massive wheels of Brabant Gold Cheese.
  - **Dragon-Fired Boilers, Distilleries & Smelters:** High-output copper stills and kilns powered either by your dragon breathing into the firebox or by **assigning rescued lesser fire-drakes** to keep the boilers roaring 24/7.

### 5.4 Slacker NPC & Rescued Dragon Workforce (Palworld / Schedule I Style)
Recruit colorful dropouts, misfits, and rescued dragons you meet in taverns, jails, or Church raids to run the empire while you goof off:
- **Recruitable Slackers:** Disgraced Leuven alchemists, lazy ex-watchmen who quit after seeing your dragon, runaway brewery apprentices, and dock smugglers.
- **Rescued Lesser Dragons:** Wild Greylings, Fen-Drakes, and River-Wyrms freed from Church blood-barges can live at your farm—tending fire-boilers, guarding livestock, or hauling heavy cargo.
- **Automated Smuggling & Distribution Routes:**
  - Assign workers, canal barges, or cargo-drakes to run **automated smuggling routes** carrying your untaxed Fen-Moonshine, Spiced Cheese, and Black-Market Gear into Bruges and Leuven front-shops.
  - If a route gets harassed by Inquisitor river-tolls or rival thieves, you can ride out on your dragon and physically clear the blockade yourself!

### 5.5 The Dragon's Shiny Junk Hoard & Rube Goldberg Base Defense
- **The Physical Shiny Hoard Pile:**
  - Inside your barn/mill roost, your Golden Dragon maintains a physical **Hoard Mound**.
  - Every stolen gold coin, silver church candlestick, gilded chalice, shiny guard helmet, and golden statue you toss onto the pile visibly expands the mound—boosting your dragon's passive stats, unlocking higher Max Potential stages, and making him visibly smugger.
- **Rube Goldberg Tax-Collector Defense Traps:**
  - When your farm gets huge and rich, corrupt bailiffs, thieves, and Church Inquisitor squads occasionally march in to collect taxes or seize your contraband.
  - Wire up **tripwires, swinging pulley logs, spring-loaded catapults, oil-slick sluices, and dragon-flame jets** at your farm gates to automatically launch tax collectors straight into the river without even waking up from your porch chair!

---

## 6. Keep vs. Cut Audit (Existing Codebase Mapping)

| Existing Asset / System | Action in Pivot | How It Evolves |
| :--- | :--- | :--- |
| **12 World Regions & `bruges_map_builder.html`** | **KEEP & EXPAND** | Instant sandbox playgrounds! Remove rigid progression blockers; open bidirectional portals (`docs/WORLD_TOPOLOGY.md`) after the Leuven flip; turn `BrabantFensRegion` into the expandable Farmstead + Automation hub. |
| **`PlayerBoy.gd` (Movement, Knife, Roll, `CARRY_PROPS`, Rope `[F]`)** | **KEEP & SUPERCHARGE** | Upgrade `[F]` from fixed puzzle targets to Universal 2-Point Rope Tethering (`Entity A ↔ Entity B`); upgrade `CARRY_PROPS` `[E]` to universal pick-up & parabolic throw. |
| **`HatchlingCompanion.gd` (Follow, `[R]` Ember/Vent, `[X]` Sling, Eat)** | **KEEP & SUPERCHARGE** | Add Stages 2–4 sprites/physics (Wing-Gust, Tackle, Rideable In-Map Flight, Airlift) + On-Demand Size-Shifting (`Stage 1..MaxStage`) + Farm Shiny Hoard link. |
| **`PortOfBrugesAmbush`, `BrugesOutskirts`, `BrugesCity`, `LouvainCity` Stealth Resets** | **REPLACE RESET W/ ORGANIC AI** | Keep the raycast vision cones (`RegionNavHelper.gd`), but **delete every fade-to-black stealth reset**. Route detection into `OrganicCrimeHelper.gd` (witness reactions, shopkeeper brawls, guard pursuit/hesitation, faction infighting). |
| **`BrugesCityBoats.gd` (Canal Barges)** | **KEEP & MAKE HIJACKABLE** | Let the Boy hijack canal barges, load stolen crates/cows onto decks, or tie guards to passing boats. |
| **`CustomDungeonLogic.gd` / `CustomDungeonHazards.gd`** | **REUSE FOR AUTOMATION & TRAPS** | Reuse conveyors, pressure pads, flame jets, logic wires (`ALL/ANY`), and boulders as placeable **Farm Automation & Rube Goldberg Defense Contraptions**! |
| **2D Pixel Art (832 PNGs) + Optional HD-2D Mode (`[H]`)** | **KEEP** | Continue using `kit_buildings.py`, `kit_npcs.py`, `kit_interiors.py`, and `sprite_placeholders.py` (`docs/SPRITE_TRACKER.md`) for new contraptions, livestock, and Stage 2–4 dragon forms. |
| **Playable Captain Anna (`AnnaSanctuaryCh1Region`, `VirelaiConvoyRaidRegion`)** | **SCRAP PLAYABLE ANNA** | Keep 100% playable focus on the Boy + Golden Dragon. Anna sends exasperated Kestrel dispatches and reacts as an NPC foil; repurpose river-barge raids as Boy + Dragon airlift/boiler-heist sandboxes. |

---

## 7. Phased Implementation Roadmap (Starting Tomorrow)

### Phase 1 — The TOTK Physics & Organic GTA Crime Core (`SandboxPhysicsHelper` + `OrganicCrimeHelper`)
1. **Universal Rope Tether (`[F]`):** Connect any two props/NPCs/boats/carts/livestock/trees; implement tension pull, dual-anchor tripwire clotheslining, towing, and yanking NPCs into canals.
2. **Universal Pick-Up & Parabolic Throw (`[E]`):** Lift, carry, stack, and hurl loose props, kegs, livestock, and knocked-out NPCs with impact physics and water splashes.
3. **Spreading Fire, Water & Keg Explosions (`[R]`):** Flammable tags on grass/stalls/carts/NPC cloaks, burning NPCs sprinting into canals, and explosive powder/oil barrels.
4. **Zero Stealth Resets + Organic Witness/Grudge AI:** Replace fade-to-black stealth failures across Bruges & Leuven with live shopkeeper brawls, cowardly/brave guard reactions, physical witness-to-patrol reporting, personal victim grudges, and faction infighting.

### Phase 2 — The "Burnout" Dialogue Pass & The Post-Leuven Snap
1. **Burnout / Intrusive Thought Dialogue Choices:** Add sarcastic deadpan options across Book I → Leuven showing the Boy getting sick of endless chores.
2. **The Post-Leuven Flip Cutscene & Open World Unlock:** Right after Leuven, trigger the Boy's canonical *"Fuck it g, fuck all this finding my parents bullshit... I'm just going to live on a farm with my dragon g"* snap, unlocking free travel across all regions, retiring playable Anna into angry Kestrel dispatches, and claiming the Brabant Water-Mill Farmstead.

### Phase 3 — Golden Dragon Stages 1–4, Size-Shifting & In-Map Flight/Airlift
1. **Stage 2–4 Dragon Mechanics:** Wing-Gust bridge knockbacks, Guard Tackle, Stage 3–4 in-map rideable flight over city walls, and claw-airlifting cows/crates/carts.
2. **On-Demand Size-Shifting:** Ability/snack toggle to compress the dragon back to Stage 1/2 for cloak-sling stealth and vent-crawling anytime, then pop back up to max unlocked stage.
3. **The Physical Shiny Junk Hoard:** Interactive hoard mound at the Brabant mill that grows visually as you dump stolen candlesticks, helmets, chalices, and gold onto it.

### Phase 4 — The Brabant Farmstead & "Go BIGGG" Automation Syndicate
1. **Buildable Farm Grid & Territory Expansion:** Drain fens and expand from the Water-Mill across Brabant; build crop fields (with dragon char-fertilizing) and livestock pens for bought/stolen animals.
2. **Pulley, Waterwheel & Dragon-Boiler Automation:** Build waterwheels, overhead rope-pulley conveyors, sluice chutes, auto-choppers, cheese presses, and dragon-fired moonshine stills/boilers.
3. **Slacker Workforce, Smuggling Routes & Rube Goldberg Defenses:** Recruit dropout NPCs and rescued lesser dragons to automate stations and run canal-boat/airlift smuggling routes into Bruges & Leuven front-shops, plus wire up automated traps to yeet Inquisitor tax collectors into the river.

### Phase 5 — The Living World, NPC Daily Routines & World Expansion
1. **In-Game Living World Clock, Day/Night & Dynamic Weather (`WorldClockWeather.gd`):** Continuous medieval day/night cycle (`Dawn`, `Morning`, `Noon`, `Afternoon`, `Dusk`, `Night`) and dynamic weather (`Clear`, `Overcast`, `Drizzle`, `Rain`) driving HD-2D sun angle/color, 2D region lighting tints, night lantern activation, and RAGE wet-road puddle physics across open-world regions, paired with a compact medieval HUD sun/moon dial and quick time-skip controls.
2. **Scheduled NPC Daily Routines & Emergent Street Life (`LivingWorldRoutineHelper.gd`):** Named townsfolk, merchants, tavernkeepers, blacksmiths, scholars, and watch shifts follow multi-phase daily schedules (opening stalls at dawn, market haggling & chores by day, gathering at inns/squares at dusk, lantern patrols & heading home at night), organically reacting to rain (taking shelter under awnings), nearby fire/crime, and dragon flyovers — fully bridged with `OrganicCrimeHelper` and `RageRuntimeBridge`.
3. **World Expansion — Meuse Toll-Bridge & Noble Crossroads (`meuse_crossroads`) + Traveling Convoys:** Expand the playable world southeast of Old Heverlee along the road toward Namur with a full HD-2D borderland region featuring **The Gilded Boar Crossroads Inn**, a fortified **Meuse Stone Toll-Bridge** with watch shift changes, **Lord Van Dalen's Noble Estate & Prize Pastures** (stealable cattle, horses, and shiny manor loot), and live passing RAGE merchant/tax convoys connected 1:1 on the parchment world map (`docs/WORLD_TOPOLOGY.md`).

### Phase 6 — Accidental Story Collisions & Endgame Sandbox Clashes
1. **Hustle-Driven Story Heists:** Wire main story beats (stealing the Blood Reliquary, discovering Clara in Namur, crashing the Devildragon ritual) so they trigger organically as the chaotic fallout of your greedy boiler heists, cattle raids, and turf defenses inside the living, scheduled world.
