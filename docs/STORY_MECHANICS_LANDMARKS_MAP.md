# Story, Gameplay Mechanics, and 3D Landmarks Integration Map

> **Purpose:** Connects every existing 3D gameplay system and 3D landmark in the engine to `docs/STORY_BIBLE.md`, and identifies targeted mechanic and landmark additions that turn the narrative into felt gameplay instead of text pasted over a sandbox.

---

## 1. How Existing Gameplay Mechanics Tie Into the Story

Every core system already built in `scripts/world3d/` and `scripts/village3d/` maps cleanly onto a narrative pillar, character arc, or chapter climax:

| Existing System (Codebase) | Story Meaning and Campaign Payoff |
| :--- | :--- |
| **`SandboxPhysics3D.gd` + `KnotMinigame.gd`** *(2-point rope tethers, 4 knot modes, winch cranking, livestock lead ropes)* | **Clara's Ropewalk Heritage:** Hemp craft is not a generic grappling hook; it is Bram's bond with his abducted sister. Learning the Clove Hitch on *De Zwaan* (Book I), cranking the Brabant Weir winch and Ghent Leie toll-chain (Ch. 1-2), rigging Namur cliff hoists (Ch. 3), and watching Clara turn the same knots into sabotage anchors against the Devildragon (Ch. 4) form one continuous mechanical arc. |
| **`MaterialChemistry3D.gd` + `WorldToys3D.gd`** *(Fire/oil/water/flour explosions, wall torches, haystacks, barrels, praam barges, spookable horses, coin toss)* | **Systemic Medieval Heist Craft:** Supports GTA/Zelda multi-approach capers with zero script railroading. Players ignite flour clouds to wreck Ghent guild wagons, steal horses (which naturally spook near an unhidden Stage 2-4 dragon, rewarding partner stealth), and propel loaded moonshine praam barges with Wing-Gust. |
| **`Village3DDragon.gd`** *(Stage 1-4 size-shifting `[X]`, cloak-sling posture, culvert crawl, Gold-Sense, Wing-Gust, Golden Flame, rideable flight, claw airlift)* | **Visible Character Growth & Non-Human *Umwelt*:** Stage 1 culvert-sneaking reflects early survival and concealment; Stage 2 Wing-Gust and cattle-raiding match the carefree farm-syndicate rise; Stage 3 flight and airlifts mark the dragon outgrowing cloak-slings right as the Ghent fracture hits; Stage 4 sovereign flight and heavy airlift fulfill the Golden Prophecy at the Blood-Citadel. |
| **`DragonPartnerController3D.gd`** *(GTA 6 partner orders: `FOLLOW`, `SPLIT_UP`, `DISTRACT_WATCH`, `HAUL_TO_FARM`, `FENCE_LOOT`, `GUARD_ASSET`)* | **Dynamic Duo Teamwork Without Forced Character Switching:** Delivers Jason-and-Lucia partner feel strictly as Boy + Dragon. Send the dragon to `SPLIT_UP` so horses do not spook in Heverlee, trigger `DISTRACT_WATCH` while slipping into Gravensteen, or order `HAUL_TO_FARM` on Lord Van Dalen's prize bull while you cover the bridge. |
| **`OrganicCrime3D.gd`** *(Wanted posters, alarm bells + rope cutting, cloak dye tubs, evidence chests, bailiff bribes, interactive lockup cell escapes, smoke/chimes)* | **Legate Boudewijn's Corrupt Bureaucracy Made Playable:** Heat is never an arcade star meter. Tearing down Boudewijn's chalk sketches, cutting alarm bell ropes, bribing sweaty Bailiff Vermeer, or letting yourself get locked in Gravensteen jail only to send Stage 1 Aurelius through `lockup_vent_pos` for the jailer's key turns medieval law-enforcement satire into real gameplay. |
| **`BrabantFarm3D.gd`** *(8 crop plots, 3 livestock pens, waterwheel, copper boiler still, pulley chute, Lazy Hendrik, physical 3D Dragon Hoard Mound, 4 Rube Goldberg traps, raid bell)* | **The Post-Louvain Snap Made Tangible:** Your farm is not an abstract menu. Growing barley and distilling Fen-Moonshine funds your syndicate; stealing silver candlesticks and belts visibly grows the 3D Dragon Hoard Mound (feeding Aurelius's pride and unlocking max stages); Rube Goldberg gate traps physically catapult Boudewijn's tax-raids into the river during Chapter 1 Finale. |
| **`ButcherMinigamePanel.gd` + Campfire Roost** *(Physical meat-slicing to feed the dragon)* | **Character Voice Through Routine:** Directly reinforces Aurelius's *Temeraire*-style insistence on proper roasted beef over turnips and gives quiet campfire bonding beats between capers. |
| **`LivingWorld3D.gd` + `WorldClock3D.gd`** *(2-NPC earthy Flemish gossip, faction brawls, 7 simulated random encounters, `register_unique_encounter` API, 24h clock & weather)* | **Living World Ripple Effect:** After you steal Van Dalen's bull, break Ghent's toll-chain, or print Willemijn's broadsheets, street gossip shifts to mock the Legate and whisper about black-and-gold wings. The 24h clock enables midnight-only discoveries like Ghent's *Wet Cellar* fight club. |
| **`WorldCleanupCrew3D.gd` + `SystemicWorldBus3D.gd`** *(Reactive world cleanup & event bus)* | **Consequence & Comedy:** Watchmen and laborers clean up charred crates and busted fences after your capers, while `SystemicWorldBus3D` lets story triggers react organically to real physics events (explosion near a vault, boat untied, bell rope cut) rather than rigid script checkboxes. |
| **`OverworldCorridors3D.gd` + `SeamlessOverworld3D.gd`** *(1.6km unbroken 3D world bridging Bruges, Ghent, Brabant, and Heverlee)* | **Seamless Road-Trip & Aerial Smuggling:** Turns travel between chapters into real open-world gameplay: sail praam barges from Brabant into Ghent Korenlei, ride stolen horses along country roads, or soar from Bruges to Heverlee on Stage 3-4 wings with zero loading breaks. |

---

## 2. How Existing 3D Landmarks Tie Into the Story (All 4 Playable Districts + 3 Corridors)

### District 1: Port of Bruges (`PortOfBrugesBuilder3D.gd`, origin `-560, 0, 0`)
- **`_build_de_zwaan_cog` & Harbor Crane / Vos's Warehouse:** Book I Ch. 1 opening mooring and herring-haul (age 12); revisited in Ch. 2 (`ch2_bruges_charter`) to intercept Boudewijn's Bruges Staple-Charter shipping crates.
- **Bruges Ropewalk:** Clara's workshop where Bram receives Louvain Beeswax and Mother's Brass Thimble; in the Ch. 2 return, its locked shutters and Boudewijn confiscation seals silently tell the story of five years of Guild strangulation.
- **Harbor Square Pulpit & Noticeboard:** Book I anti-dragon sermon and live-wyrm bounty; later displays Boudewijn's fresh tariff decrees and chalk wanted posters for a "black-and-gold smuggling drake."
- **Uncle Willem's Walk-In Cottage (`InteriorManager3D`):** Book I supper, dawn missing-Clara whipping-knot clue, and the Ch. 2 emotional reunion where older Uncle Willem hides Bram's dragon behind the rain-barrel.
- **North Pier Pilings & Barge Portal:** Book I brass shuttle recovery; post-snap entrance to the unmarked *Low-Tide Smuggler's Tide-Cave*.

### District 2: Brabant Mill-Weir & Reed-Fens (`BrabantFensBuilder3D.gd`, origin `+320, 0, 0`)
- **Brabant Water-Mill Homestead Island (`BrabantFarm3D`):** Post-Louvain Snap headquarters, Hoard Hall, distillery automation hub, and battleground for **Chapter 1 Finale (*The Weir-Bastion Reckoning*)** where Rube Goldberg traps launch Sergeant Voss's tax raiders into the millrace and Anna drops in aboard *Virelai*.
- **Stone Arch Bridge & Mill-Weir Crossroads:** Living market hub where 2-NPC gossip updates dynamically as your farm syndicate grows; natural choke-point for fleeing witnesses and stolen carts.
- ***The Reed & Flagon* Walk-In Tavern:** Primary Chapter 1 rumor hub where Bram picks up leads on Van Dalen's pasture, Bailiff Vermeer's greed, and Ghent barge blockades.
- **Bailiff's Guildhouse:** Target for `chain_lazy_hendrik` Part 2 (swapping abbey hop-yeast with turnip water) plus Bailiff Vermeer bribes and confiscated-loot recovery.
- **Inquisitor Weir-Bastion, Blood-Barge, Sluice Winch & Culvert (`WorldCapers3D`):** Multi-approach Zelda heist for `ch1_copper_boiler`, where stealing the copper boiler accidentally uncovers **Master Bartel's Sacred Blood Reliquary**.
- **Smuggler's Reed Quay & Smuggler Barge:** Fence Pieter "Leaky-Keel"'s Brabant mooring; starting dock for `ch1_moonshine_run` and `chain_leaky_keel`, plus launch point for physical river runs west into Ghent.
- **Van Dalen's NW Pasture Knoll:** Setting for `ch1_prize_bull` (rope-tow, coax, or Stage 3 airlift) whose brass ear-tag first links livestock contracts to chained creatures aboard Boudewijn's barges.
- **`_build_ancient_golden_shrine` (St. Dymphna's Ridge, SE):** Already built in 3D and currently underused! Directly powers `ch1_dymphna_stones` (Anna's scout cache + pre-Church stone lintel warning of the Ash-Herald) AND hides the unmarked *St. Dymphna's Echo Pocket* Stage-1 culvert behind the chapel.
- **Campfire & Butcher Roost + Ropewalk Mooring Post + Flemish Warhorse:** Bonding/feeding campfire beats with Aurelius, knot practice tied to Clara's memory, and overland travel east into Heverlee Valley.

### District 3: Grand City of Ghent (`GhentKorenleiBuilder3D.gd`, origin `-200, 0, 0`)
- **Sint-Michielsbrug & Korenlei / Graslei Embankments:** Urban centerpiece of Chapter 2; hosts Boudewijn's Guild Toll Writ noticeboard, rival brewer ale wagons (`ch2_crooked_loom`), and beneath its bridge arch hides the unmarked midnight *Wet Cellar* fight club.
- **Canal Toll-Chain & Winch + River Barges:** Core Zelda winch puzzle for `ch2_leie_toll`, freeing Leaky-Keel's barges and exposing "salted eel" manifests for sedated coastal wyrms.
- **Gravensteen Castle Keep, Moat & Drainage Culvert:** Stage 1 culvert infiltration route (`ch2_leie_toll`) and site of **Chapter 2 Finale (*The Gravensteen Ledger Job*)** where Bram and Stage 3 Aurelius discover Master Bartel draining a chained Ochre Gale-Wing, triggering their **Mid-Game Fracture**.
- **Vrijdagmarkt Guild Bazaar:** Target of `chain_ghent_printer` (Willemijn's broadsheet drop from above) and setting for the standalone *Strangers & Freaks* square brawl (`sf_herring_gauge`).
- ***The Crooked Loom* Walk-In Tavern & Bailiff's Guildhall Interior:** Chapter 2 rumor hub, rival brewer turf target, and indoor stealth target for stealing Leaky-Keel's stern-lantern and wiping smuggling warrants.
- **Brabantpoort East Gate & Korenlei Barge Portal:** Physical land and river links back to Brabant Fens and Port of Bruges.

### District 4: Heverlee Mill-Crossroads (`Village3DSettlementLayout.gd`, origin `+820, 0, 0`)
- **Market Square & *The Golden Goose* Tavern:** Chapter 1 rural rumor hub, Bailiff Vermeer's tax decree board, and backdrop for `sf_cheese_bailiff` (*The Gouda Indulgence*).
- **South Canal Lock & Tithe-Cart Camp (`TitheCaper3D`):** Multi-approach heist for `ch1_tithe_still`, uncovering Boudewijn's signed requisition and Bartel's first cold-ash salt phial.
- **`_build_windmill_landmark` (Windmill Ridge):** Powers `ch1_windmill_rig` (climbing for the spare iron crown gear) AND hosts the unmarked *Windmill Daredevil Launch* into a valley haystack.
- **`_build_kerkplein_landmarks` (Church Hill):** Second half of `ch1_windmill_rig` (pinching the transit wax-stamp while eavesdropping on Boudewijn's "spark-breathing hound" parish warning) AND conceals the unmarked *"Fasting" Root Cellar* behind the graveyard wall.
- **West Farmstead & Gate Landmarks:** Starting point for `chain_lazy_hendrik` Part 1 (springing Hendrik from abbey debt-collectors) and the west road approach into Brabant Fens.
- **Boy's Cottage & North Green Cross:** Early rural safehouse stop and staging ground pointing south-east toward Old Heverlee Woods and Louvain.

### The 3 Seamless Overworld Corridors (`OverworldCorridors3D.gd`)
Right now `CorridorA_BrugesGhent`, `CorridorB_GhentBrabant`, and `CorridorC_BrabantHeverlee` are pure scenic countryside connectors. Tying them into the story turns dead travel space into active open-world storytelling:
- **`CorridorA` (Bruges <-> Ghent):** Inquisitor coastal tariff checkpoint + crashed smuggler wine-cart hinting at Ghent's toll blockade.
- **`CorridorB` (Ghent <-> Brabant):** Direct navigable **Canal-Sluice Shortcut** so players can physically row/Wing-Gust a Brabant moonshine praam barge straight into Ghent Korenlei, plus a wayside ash-burnt dragon-cage wreck left behind by Master Bartel's convoy.
- **`CorridorC` (Brabant <-> Heverlee):** Crossroads noticeboard post + Van Dalen's furious estate heralds patrolling for a missing red bull!

---

## 3. Recommended Mechanic and 3D Landmark Additions (High-Leverage Roadmap)

To elevate the complete GTA 6 + Zelda vision without scope bloat, split additions into **Wave A (High-Impact Additions Inside Our Existing 4 Districts & Corridors)** and **Wave B (Chapter 3-4 World Expansions)**.

### A. Targeted Gameplay Mechanic Additions (Wave A)

1. **Data-Driven `StoryDirector3D` + Diegetic Lead Discovery (`data/story/*.json`):**
   - **Why:** Unifies `WorldCapers3D`, `TitheCaper3D`, Ghent's toll caper, `BurnoutDialogueData`, and `LivingWorld3D.register_unique_encounter` under one GTA 6 chapter state machine.
   - **How it feels:** Reading a physical poster (`ParchmentNotePanel`), listening at a tavern table, or grabbing a *Kestrel* letter off the Brabant mill porch dynamically pins an open-order mission wax-seal onto `[M]` (`ForestMapPanel`). Completing a chapter's threshold automatically triggers the Chapter Finale collision.
2. **Dual-Signature Dragon *Umwelt* (Upgrading `gold_sense_pulsed` in `Village3DDragon.gd`):**
   - **Why:** Makes Aurelius's non-human senses a real investigative tool rather than exposition.
   - **How it feels:** Gold-Sense emits **warm amber-gold shimmer** around treasure, shrines, and shiny hoard items, but emits a **cold, sharp slate-blue shimmer** around Master Bartel's crates, blood-reliquaries, and ash-marks, paired with brief private Mind-Voice sensory remarks (*"Burnt horn and cold iron. No human apothecary mixes salt like that."*).
3. **Fracture-State Partner AI Hook (Upgrading `DragonPartnerController3D.gd`):**
   - **Why:** Turns the Chapter 2 Ghent Mid-Game Fracture into felt gameplay.
   - **How it feels:** When `GameState.dragon_fracture_active == true` (between Ghent Finale and Namur Finale), Aurelius still saves your life in combat, but declines lighthearted `FENCE_LOOT` errands, perches farther away facing east when idle, and answers commands with clipped formality until the Namur reconciliation restores full warmth.
4. **Physical Multi-District Barge Smuggling (`WorldToys3D` + `OverworldCorridors3D`):**
   - **Why:** Connects farm automation, physics toys, and seamless corridors into one signature gameplay loop.
   - **How it feels:** Load physical moonshine crates onto a moored praam barge at Brabant's Smuggler Quay, untie the rope, blast the sail with Stage 2-3 **Wing-Gust**, and pilot it seamlessly through `CorridorB` into Ghent Korenlei past Boudewijn's watchmen.
5. **Social Stealth Disguises & Forged Stamps (Activating `GameState.active_disguise`):**
   - **Why:** `GameState.active_disguise` (`"" | "watch" | "villager" | "inquisitor"`) is already declared in `GameState.gd` but unused!
   - **How it feels:** Steal an Inquisitor tabard or bailiff cloak from a laundry line or knocked-out guard to walk straight onto the Weir-Bastion pier, bluff past Gravensteen gates, or run fake guild inspections in Ghent (as long as your Stage 2-4 dragon stays `SPLIT_UP` out of sight).
6. **Acoustic Ward-Bells (Extending `OrganicCrime3D` Alarm Bells):**
   - **Why:** Gives the Church a grounded medieval countermeasure against a flying Stage 3-4 dragon so late-game heists keep real Zelda puzzle tension.
   - **How it feels:** Heavy copper Ward-Bells mounted on Gravensteen, Namur, and Blood-Citadel ring a disorienting harmonic dome that forces a flying dragon to land until you cut the bell-rope (`alarm_rope_cut`), blast it with a powder keg, or shatter it using Louvain's **Bronze Resonance Clapper**.

### B. Targeted 3D Landmark & Secret Discovery Additions

#### Wave A: Inside Our 4 Existing Playable Districts & 3 Corridors (Immediate Impact)
- **Brabant Fens (`BrabantFensBuilder3D`):**
  1. ***Kestrel* Porch Perch-Post & Swoop Trigger** at the Brabant Water-Mill (mute crest-flare + beak-snap animation dropping Anna's physical parchment letters onto the porch).
  2. **Tavern Rumor Noticeboard** outside *The Reed & Flagon* (pins open-order Chapter 1 leads).
  3. **Upgraded St. Dymphna's Ridge Shrine:** Add the pre-Church carved **Ash-Herald Stone Lintel**, Anna's hidden scout cache chest, and behind the masonry add the **Stage-1 Echo Pocket Culvert** (unmarked discovery with 1384 goose graffiti + valley-wide sheep-scattering roar echo!).
  4. **The Sunken Bell of Reed-Hollow (Unmarked):** Half-submerged bronze bell in a NW reed pond + grumpy reed-cutter hut + flappable goose flock + lootable Gilded Abbey Weathercock.
  5. **Willow Rope-Swing & Driftwood Raft (Unmarked):** Interactive rope-swing over the deep river bend south of the mill.
- **Heverlee Valley (`Village3DSettlementLayout`):**
  1. **Market Tax Decree Board** outside *The Golden Goose* (starts `ch1_tithe_still` and `sf_cheese_bailiff`).
  2. **Church Hill Vestry Wax-Stamp Desk** + **Unmarked "Fasting" Root Cellar** behind the graveyard wall (pushable flagstone hiding stolen Gouda wheels, capons, and monk's diary).
  3. **Windmill Ridge Spare Crown-Gear Pickup** + **Unmarked Daredevil Landing Haystack** + grumpy shepherd below the sails.
  4. **West Farmstead Abbey Debt-Collector Camp** (`chain_lazy_hendrik` Part 1).
- **Ghent Korenlei (`GhentKorenleiBuilder3D`):**
  1. **Gravensteen Subterranean Holding Grate:** Visible barred floor/wall pit inside Gravensteen hosting the Chapter 2 Finale chained **Ochre Gale-Wing**, brass blood-siphon jugs, and **Master Bartel's** cold ledger scene.
  2. **Willemijn's Alley Woodcut Press Workshop** near Vrijdagmarkt (`chain_ghent_printer`).
  3. **The Wet Cellar (Unmarked):** Midnight-only (`WorldClock3D` 00:00-04:00) dockhand brawl ring under Sint-Michielsbrug awarding the gilded Champion Belt for the Dragon Hoard.
  4. **Rooftop Pigeon-King Dovecote (Unmarked):** Perched atop Graslei's highest gable (reachable via `Village3DLedgeSystem` parkour or flight) + **Bad Poet's Gargoyle** on Gravensteen's north turret.
- **Port of Bruges (`PortOfBrugesBuilder3D`):**
  1. **Age-17 Return Layer:** Toggles when revisiting Bruges post-snap (older Uncle Willem at his cottage, Boudewijn's confiscation seals on the Ropewalk, St. Donatian courier chest at the square).
  2. **Low-Tide Smuggler's Tide-Cave (Unmarked):** Tucked under the north pier pilings with a rum-keg and airliftable oak **Mermaid Figurehead** that mounts physically onto your Brabant Water-Mill gable!
- **Seamless Overworld Corridors (`OverworldCorridors3D`):**
  1. **Corridor B Crashed Ash-Cage Wreck:** Smashed Inquisitor transport cage with Bartel's cold-ash blue shimmer clue and a freed coastal wyrm's shed scale.
  2. **Corridor C Wayside Toll-Barrier & Noticepost:** Interactive toll-gate between Brabant and Heverlee (bribe, rope-yank counterweight, burn, or fly over).

#### Wave B: Future 3D Regions Required for Full Book I + Chapters 3-4 Playthrough
- **Pre-Louvain Book I Regions (Completing the Opening Arc in Full 3D):**
  - `sanctuary_cliffs` (Sea-Cliff Eyrie, Wind-Winch Loft, Aviary: reused in Ch. 3 *The Broken Eyrie*!)
  - `whispering_pines` (Obsidian Hollow & Watchtower Hearth: reused in Ch. 3 *Ashes of the Hollow*!)
  - `louvain_city` & `old_heverlee_woods` (Abbey Catacombs, Bell-Foundry, Zoet Water Creek & Golden Shrine: leads straight into the Post-Louvain Snap!)
- **Post-Snap Chapters 3-4 Eastern Regions:**
  - `meuse_crossroads` (*The Gilded Boar*, Broken Roman Road, Meuse Toll-Bridge, unmarked Roman Barrow puzzle)
  - `namur_citadel` (Sambre-Meuse cliff fortress, cable hoists, smelting foundries, Clara's Harness Yard)
  - `ardennes_ridge` & `blood_citadel` (Sunken Cairn, unmarked Hot-Spring Dragon Bath, Devildragon Ritual Chasm)
