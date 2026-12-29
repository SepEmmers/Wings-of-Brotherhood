class_name PlaytestPresets
extends RefCounted

## Single source of truth for the [F1] Playtest Jump Menu (Full-3D Main Game).

const CHAPTERS: Array = [
	{
		"id": "ch1_bruges",
		"row": 0,
		"tab_label": "Ch. 1: Port of Bruges",
		"title": "Chapter I — Port of Bruges & The Missing Night",
		"subtitle": "Canonical Start • Arrive aboard De Zwaan, work the Zwin quays, sup with Uncle Willem & Clara, and face the dawn ambush.",
	},
	{
		"id": "brabant_3d",
		"row": 0,
		"tab_label": "Brabant 3D (Flagship)",
		"title": "Brabant Mill-Weir & Reed-Fens — Flagship Full-3D Sandbox",
		"subtitle": "384m sinuous river valley with Water-Mill Farmstead, Rube Goldberg traps, 3 Open-World Capers, 4-Stage Dragon, NavMesh AI & Minigames.",
	},
	{
		"id": "ghent_3d",
		"row": 0,
		"tab_label": "Ghent Korenlei (3D)",
		"title": "Grand City of Ghent — Korenlei, Graslei & Gravensteen",
		"subtitle": "280m Flemish guild canal city with Sint-Michielsbrug, Gravensteen Keep & Moat, Vrijdagmarkt Bazaar, Canal Toll-Chain Caper & Overworld Portals.",
	},
	{
		"id": "heverlee",
		"row": 0,
		"tab_label": "Heverlee Valley",
		"title": "Heverlee Mill-Crossroads — Full-3D Sandbox",
		"subtitle": "Seamless walk-in interiors, living day/night routines, West Farmstead & The Tithe-Cart Heist.",
	},
	{
		"id": "sandbox",
		"row": 0,
		"tab_label": "Dragon & Tools",
		"title": "Golden Dragon Stages, Weather & Drone Inspector",
		"subtitle": "Jump directly to Stage 4 Apex Flight, sunset rain, lantern night, or free-fly inspection.",
	},
]

const PRESETS: Array = [
	{
		"id": "brabant_crossroads",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B1",
		"title": "Mill-Weir Crossroads & Stone Bridge",
		"label": "B1: Mill-Weir Crossroads",
		"region": "brabant_fens",
		"location": "Crossroads Market & Warhorse",
		"summary": "Golden-hour hub overlooking the sinuous river, Stone Arch Bridge, walk-in Reed & Flagon Tavern, Warhorse, and living NPC schedules.",
		"kit": "Knife • Rope • Warhorse • Dragon",
	},
	{
		"id": "brabant_farmstead",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B2",
		"title": "Brabant Water-Mill & Automation Empire",
		"label": "B2: Water-Mill Farmstead",
		"region": "brabant_fens",
		"location": "Water-Mill Homestead Island",
		"summary": "8 real 3D crop plots, 3 animated livestock pens, spinning Waterwheel, Rope-Pulley Chute, Lazy Hendrik, Ledger [O] & walk-in Hoard Hall.",
		"kit": "Crops • Livestock • Hoard • Ledger",
	},
	{
		"id": "brabant_copper_heist",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B3",
		"title": "Caper 1: Copper Boiler & Blood-Barge",
		"label": "B3: Copper Boiler Heist",
		"region": "brabant_fens",
		"location": "Inquisitor Weir-Bastion Cliff",
		"summary": "Multi-approach Zelda heist: crank the Weir Sluice Winch [F], Stage 1 Culvert Crawl [V], or aerial flame raid the Blood-Barge!",
		"kit": "Winch • Culvert • Barge • Reliquary",
	},
	{
		"id": "brabant_prize_bull",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B4",
		"title": "Side Caper: Lord Van Dalen's Prize Bull",
		"label": "B4: Prize Bull Raid",
		"region": "brabant_fens",
		"location": "NW Noble Pasture Knoll",
		"summary": "Steal the articulated 3D Prize Flemish Bull via rope-tow [F], coax [E], or Stage 3-4 Dragon Claw-Airlift straight into your Cattle Pen!",
		"kit": "Stage 3 Airlift • Rope-Tow • Pasture",
	},
	{
		"id": "brabant_tax_raid",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B5",
		"title": "Rube Goldberg Tax-Collector Raid!",
		"label": "B5: Rube Goldberg Traps",
		"region": "brabant_fens",
		"location": "Mill Causeway Defenses",
		"summary": "All 4 causeway contraptions armed (Tripwire, Swinging Log, Oil Sluice, Spring-Catapult) vs an incoming Inquisitor Tax-Collector squad!",
		"kit": "4 Traps • Raid Wave • Flame",
	},
	{
		"id": "brabant_stage4_ridge",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B6",
		"title": "St. Dymphna's Ridge & Stage 4 Flight",
		"label": "B6: Ridge & Dragon Shrine",
		"region": "brabant_fens",
		"location": "St. Dymphna's Ridge (+9.6m)",
		"summary": "Panoramic hilltop church, post-windmill, and Ancient Golden Dragon Shrine with Stage 4 Apex Wyrm ready to soar across the entire valley.",
		"kit": "Stage 4 Flight • Shrine • Panorama",
	},
	{
		"id": "brabant_crime_tavern",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B7",
		"title": "Organic Crime, Wanted Posters & Vault",
		"label": "B7: Crime & Bailiff Vault",
		"region": "brabant_fens",
		"location": "Bailiff's Guildhouse Square",
		"summary": "Test 3D LOS vision cones, tear Wanted Posters, drop Chimes/Smoke [T], bribe Bailiff, dye cloak, or raid the walk-in Evidence Chest!",
		"kit": "Posters • Chime/Smoke • Evidence",
	},
	{
		"id": "brabant_campfire_minigames",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B8",
		"title": "Campfire, Butcher, Knots & Crane",
		"label": "B8: Campfire & Minigames",
		"region": "brabant_fens",
		"location": "Riverside Campfire & Quay",
		"summary": "Walk up [E] to the Campfire/Butcher Roost, Ropewalk Knot Post (4 knots), and Timber Hoist Crane Yard — all minigames live in 3D!",
		"kit": "Campfire • Butcher • Knots • Crane",
	},
	{
		"id": "brabant_random_encounter",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B9",
		"title": "Living World Random Encounter & Smugglers",
		"label": "B9: Random Encounter",
		"region": "brabant_fens",
		"location": "Crossroads Highroad",
		"summary": "Triggers a live 3D Tax-Collector Shakedown roadside encounter alongside 2-NPC street gossip and faction brawls.",
		"kit": "Encounters • Gossip • Brawls",
	},
	{
		"id": "brabant_smuggler_quay",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B10",
		"title": "Smuggler's Reed Quay & River Barge",
		"label": "B10: Smuggler's Quay",
		"region": "brabant_fens",
		"location": "SW Reed-Fens Estuary",
		"summary": "Deliver Fen-Moonshine crates onto the Smuggler's River Barge or ring the brass bell-post to sail directly to Ghent, Bruges, or Heverlee.",
		"kit": "Smuggling • River Barge Travel",
	},
	{
		"id": "brabant_story_kestrel",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B11",
		"title": "Ch. 1 Story: Kestrel Porch & Ash-Clues",
		"label": "B11: Kestrel Mail & Shrine",
		"region": "brabant_fens",
		"location": "Water-Mill Porch & St. Dymphna's Ridge",
		"summary": "Meet silent Kestrel on the mill porch for Anna's dispatch, pin open-order leads, pulse Gold-Sense for Bartel's blue ash-clues, or hunt the Sunken Bell.",
		"kit": "Kestrel Mail • Umwelt • Secrets",
	},
	{
		"id": "brabant_ch1_finale_disguise",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B12",
		"title": "Ch. 1 Finale: Disguise & Weir-Bastion",
		"label": "B12: Ch. 1 Finale & Disguise",
		"region": "brabant_fens",
		"location": "Weir-Bastion Hedge & Siege Brazier",
		"summary": "Pull an Inquisitor Tabard off the bastion laundry rack, bluff past Catchpoles with Aurelius split up, and ignite the Chapter 1 Finale with reactive townsfolk gossip.",
		"kit": "Disguise Stealth • Ch. 1 Finale • Gossip",
	},
	{
		"id": "ghent_gravensteen_finale",
		"chapter": "ghent_3d",
		"kind": "scene",
		"tag": "G6",
		"title": "Ch. 2 Finale: Gravensteen Grate & Fracture",
		"label": "G6: Ch. 2 Gravensteen Finale",
		"region": "ghent_city",
		"location": "Gravensteen Subterranean Holding Grate",
		"summary": "Pulse Gold-Sense for Master Bartel's cold-ash blue shimmer at the holding grate, witness the chained Ochre Gale-Wing, and trigger the Stage 3 Dragon Fracture.",
		"kit": "Ch. 2 Finale • Fracture AI • Bartel",
	},
	{
		"id": "ghent_ward_bell_infiltration",
		"chapter": "ghent_3d",
		"kind": "scene",
		"tag": "G8",
		"title": "Gravensteen Ward-Bell & Disguise Bluff",
		"label": "G8: Acoustic Ward-Bell & Tabard",
		"region": "ghent_city",
		"location": "Gravensteen Barbican & Tabard Rack",
		"summary": "Test Gravensteen's copper Acoustic Ward-Bell forcing flying dragons down until its rope is cut or blasted, plus steal the Inquisitor Tabard and hear live broadsheet gossip.",
		"kit": "Ward-Bell • Disguise • Reactive Gossip",
	},
	{
		"id": "ghent_wet_cellar_midnight",
		"chapter": "ghent_3d",
		"kind": "scene",
		"tag": "G7",
		"title": "Secret: The Wet Cellar (Midnight Brawl)",
		"label": "G7: Midnight Wet Cellar",
		"region": "ghent_city",
		"location": "Under Sint-Michielsbrug (00:30 AM)",
		"summary": "Explore Ghent after midnight to unlock the unmarked canal-lock fight club under Sint-Michielsbrug and claim the Ghent Dock-Champion Belt for your hoard.",
		"kit": "Midnight Clock • Unmarked Secret",
	},
	{
		"id": "ghent_korenlei",
		"chapter": "ghent_3d",
		"kind": "scene",
		"tag": "G1",
		"title": "Korenlei & Sint-Michielsbrug Overlook",
		"label": "G1: Korenlei Bridge",
		"region": "ghent_city",
		"location": "River Leie Twin Quays",
		"summary": "Golden-hour Flemish guildhouses lining Korenlei & Graslei across the arched Sint-Michielsbrug, with 5 living factions and NavMesh street routing.",
		"kit": "Guild Quays • Bridge • Dragon",
	},
	{
		"id": "ghent_gravensteen",
		"chapter": "ghent_3d",
		"kind": "scene",
		"tag": "G2",
		"title": "Gravensteen Castle Keep & Moat Culvert",
		"label": "G2: Gravensteen Keep",
		"region": "ghent_city",
		"location": "NW Limestone Citadel",
		"summary": "Slip your Stage 1 dragon through the iron-barred Moat Drainage Culvert [V] or storm the bailey to loot the Toll-Master's Gilded Silk Coffer.",
		"kit": "Stage 1 Culvert • Castle • Vault",
	},
	{
		"id": "ghent_vrijdagmarkt",
		"chapter": "ghent_3d",
		"kind": "scene",
		"tag": "G3",
		"title": "Vrijdagmarkt Bazaar & Bailiff's Hall",
		"label": "G3: Vrijdagmarkt Bazaar",
		"region": "ghent_city",
		"location": "East Guild Market Square",
		"summary": "Bustling market stalls, walk-in Gravensteen Bailiff's Hall (with Evidence Chest & GTA push-door), Alarm Bell, and Watch patrols.",
		"kit": "Market • Evidence Chest • Watch",
	},
	{
		"id": "ghent_tavern",
		"chapter": "ghent_3d",
		"kind": "scene",
		"tag": "G4",
		"title": "Patershol & The Crooked Loom Tavern",
		"label": "G4: Crooked Loom Tavern",
		"region": "ghent_city",
		"location": "Patershol Artisan Quarter",
		"summary": "Walk straight through the oak push-door into Ghent's smuggler tavern or scrub your heat at the Patershol Cloak Dye Tub.",
		"kit": "Walk-In Tavern • Dye Tub • Smugglers",
	},
	{
		"id": "ghent_toll_caper",
		"chapter": "ghent_3d",
		"kind": "scene",
		"tag": "G5",
		"title": "Caper: The Leie Toll-Chain & Smuggler Barge",
		"label": "G5: Canal Toll-Chain Caper",
		"region": "ghent_city",
		"location": "Graslei Toll Winch",
		"summary": "Break the Inquisitor iron Canal Toll-Chain via Winch [E], Rope Yank [F], or Dragon Flame [R] to free the trapped Brotherhood barge!",
		"kit": "Winch • Rope • Flame • Barge",
	},
	{
		"id": "ghent_brabant_gate",
		"chapter": "ghent_3d",
		"kind": "scene",
		"tag": "G6",
		"title": "Brabantpoort East Gate (Overworld Border)",
		"label": "G6: Brabantpoort Border",
		"region": "ghent_city",
		"location": "East Steenweg Archway",
		"summary": "Walk directly through the carved limestone Brabantpoort archway to cross seamlessly into Brabant Mill-Weir & Reed-Fens!",
		"kit": "Seamless Border Portal • Road",
	},
	{
		"id": "ch1_ship_arrival",
		"chapter": "ch1_bruges",
		"kind": "scene",
		"tag": "1.1",
		"title": "Arrival Aboard De Zwaan",
		"label": "1.1: De Zwaan Arrival",
		"region": "port_of_bruges",
		"location": "Zwin Estuary Berth",
		"summary": "Sail alongside the Bruges brick quay, tie the Clove Hitch bow line, and haul the salt-herring crate ashore.",
		"kit": "Ship • Mooring • Cargo",
	},
	{
		"id": "ch1_harbor_errands",
		"chapter": "ch1_bruges",
		"kind": "scene",
		"tag": "1.2",
		"title": "Harbor Errands & Ropewalk",
		"label": "1.2: Harbor Errands",
		"region": "port_of_bruges",
		"location": "Bruges Wharf & Square",
		"summary": "Explore the docks, read the Inquisition noticeboard, salvage Clara's brass shuttle, and hear the Inquisitor's sermon.",
		"kit": "Errands • Noticeboard • Swim",
	},
	{
		"id": "ch1_willem_cottage",
		"chapter": "ch1_bruges",
		"kind": "scene",
		"tag": "1.3",
		"title": "Uncle Willem & Clara's Cottage",
		"label": "1.3: Willem's Cottage",
		"region": "port_of_bruges",
		"location": "Harbor Cottage Hearth",
		"summary": "Push through the oak door into the hearth-lit cottage for evening supper before resting on your straw pallet.",
		"kit": "Walk-In • Supper • Sleep",
	},
	{
		"id": "ch1_dawn_missing_clara",
		"chapter": "ch1_bruges",
		"kind": "scene",
		"tag": "1.4",
		"title": "Misty Dawn — Missing Clara",
		"label": "1.4: Missing Clara",
		"region": "port_of_bruges",
		"location": "Cottage Threshold (Dawn)",
		"summary": "Clara is gone at dawn. Inspect the snapped dragon-leather strap and slip past lantern Watchmen toward the square.",
		"kit": "Dawn • Clue • Stealth",
	},
	{
		"id": "ch1_brotherhood_ambush",
		"chapter": "ch1_bruges",
		"kind": "scene",
		"tag": "1.5",
		"title": "Brotherhood Ambush & Virelai",
		"label": "1.5: Virelai Ambush",
		"region": "port_of_bruges",
		"location": "Harbor Square Pulpit",
		"summary": "Intercepted by hooded riders and Captain Anna as emerald Virelai swoops over the misty Bruges harbor.",
		"kit": "Cutscene • Virelai • Finale",
	},
	{
		"id": "heverlee_square",
		"chapter": "heverlee",
		"kind": "scene",
		"tag": "1.1",
		"title": "Market Square & Village Core",
		"label": "1.1: Market Square",
		"region": "heverlee_valley",
		"location": "Heverlee Market Square",
		"summary": "Golden afternoon in the village heart with living NPCs, canal quays, and your companion dragon.",
		"kit": "Rope • Carry • Dragon",
	},
	{
		"id": "heverlee_cottage_interior",
		"chapter": "heverlee",
		"kind": "scene",
		"tag": "1.2",
		"title": "Boy's Cottage (Walk-In)",
		"label": "1.2: Boy's Cottage",
		"region": "heverlee_valley",
		"location": "Boy's Cottage Threshold",
		"summary": "Right outside the GTA-style push-open door to the furnished cottage interior and Dragon Hoard alcove.",
		"kit": "Push Door • Hearth • Hoard",
	},
	{
		"id": "heverlee_tavern_interior",
		"chapter": "heverlee",
		"kind": "scene",
		"tag": "1.3",
		"title": "The Golden Goose Tavern",
		"label": "1.3: Golden Goose Tavern",
		"region": "heverlee_valley",
		"location": "Golden Goose Entrance",
		"summary": "Walk straight through the push-open oak door into the warm hearth-lit Flemish tavern.",
		"kit": "Push Door • Innkeeper • Rumors",
	},
	{
		"id": "heverlee_farm_hoard",
		"chapter": "heverlee",
		"kind": "scene",
		"tag": "1.4",
		"title": "West Farmstead & Shiny Hoard",
		"label": "1.4: West Farmstead",
		"region": "heverlee_valley",
		"location": "West Farmstead Yard",
		"summary": "Raised tilled crop beds, char-fertilizer farming, and the copper still delivery circle.",
		"kit": "Crops • Hoard • Still Pad",
	},
	{
		"id": "heverlee_tithe_caper",
		"chapter": "heverlee",
		"kind": "scene",
		"tag": "1.5",
		"title": "Tithe-Cart & Copper Still Heist",
		"label": "1.5: Tithe-Cart Heist",
		"region": "heverlee_valley",
		"location": "South Canal Lock Camp",
		"summary": "Multi-approach caper: sneak, rope-tether, powder-keg blast, or dragon-airlift the Copper Still home.",
		"kit": "Caper • Powder Kegs • Guards",
	},
	{
		"id": "heverlee_stage4_flight",
		"chapter": "sandbox",
		"kind": "scene",
		"tag": "2.1",
		"title": "Stage 4 Golden Dragon Flight",
		"label": "2.1: Stage 4 Flight",
		"region": "heverlee_valley",
		"location": "Windmill Ridge Overlook",
		"summary": "Unlocks Stage 4 Apex Wyrm (obsidian-black & royal-gold) ready for mounting, flame, and claw-airlift.",
		"kit": "Stage 4 • Mount • Airlift",
	},
	{
		"id": "heverlee_sunset_rain",
		"chapter": "sandbox",
		"kind": "scene",
		"tag": "2.2",
		"title": "Amber Sunset & Flemish Rain",
		"label": "2.2: Sunset & Rain",
		"region": "heverlee_valley",
		"location": "Kerkstraat Sightline",
		"summary": "Warm dusk lighting with live rain, glowing lanterns, and villagers sheltering inside the Tavern.",
		"kit": "Weather • Shelter AI",
	},
	{
		"id": "heverlee_lantern_night",
		"chapter": "sandbox",
		"kind": "scene",
		"tag": "2.3",
		"title": "Lantern Night Patrols",
		"label": "2.3: Lantern Night",
		"region": "heverlee_valley",
		"location": "Market Square (Night)",
		"summary": "Moonlit Flemish valley with flickering iron street lanterns and watchman night patrols.",
		"kit": "Night • Stealth • Patrols",
	},
	{
		"id": "brabant_freedom_playground",
		"chapter": "brabant_3d",
		"kind": "scene",
		"tag": "B7",
		"title": "GTA6/RDR2/TOTK Freedom Playground",
		"label": "B7: Systemic Freedom",
		"region": "brabant_fens",
		"location": "Crossroads Oil/Boats/Horses/Lockup",
		"summary": "Stage 3 Drake + Stage-Swap Mastery unlocked, 60 coins & satchel loot ready to test oil-fire boilovers, boats, horse-stealing Split-Up, Lockup Cell escape, and Partner Haul/Distract!",
		"kit": "Stage-Swap • Boats • Oil/Fire • Partner AI",
	},
	{
		"id": "dragon_stage1_stealth",
		"chapter": "sandbox",
		"kind": "scene",
		"tag": "2.5",
		"title": "Stage 1 Hatchling Stealth & Vents",
		"label": "2.5: Stage 1 Stealth",
		"region": "brabant_fens",
		"location": "Brabant Guildhouse & Lockup",
		"summary": "Natural Stage 1 Hatchling (Stage-Swap locked): cloak-sling concealment, barred vent/cell-key infiltration, precision ember stream & pickpocketing.",
		"kit": "Stage 1 • Cloak-Sling • Vents",
	},
	{
		"id": "dragon_stage4_swap",
		"chapter": "sandbox",
		"kind": "scene",
		"tag": "2.6",
		"title": "Stage 4 Sovereign + Stage-Swap Mastery",
		"label": "2.6: Stage 4 + Swap",
		"region": "brabant_fens",
		"location": "Dijle River & Smuggler Barge",
		"summary": "Awakened Stage 4 Dragon with [X] Stage-Swap Mastery unlocked: lift entire river barges, blow hurricane firestorms, or compress to Stage 1 on demand.",
		"kit": "Stage 4 • Barge Lift • [X] Swap",
	},
	{
		"id": "drone_inspector",
		"chapter": "sandbox",
		"kind": "scene",
		"tag": "2.4",
		"title": "6-DOF Drone Camera Inspector",
		"label": "2.4: Drone Camera",
		"region": "heverlee_valley",
		"location": "Aerial Valley Overview",
		"summary": "Free-fly 6-DOF inspection camera across the entire 304m x 304m valley.",
		"kit": "WASD • Q/E • Teleport",
	},
]


static func get_chapter_info(chapter_id: String) -> Dictionary:
	for ch in CHAPTERS:
		if str(ch.get("id", "")) == chapter_id:
			return ch
	return CHAPTERS[0]


static func get_presets_for_tab(tab_id: String) -> Array:
	var out: Array = []
	for p in PRESETS:
		if str(p.get("chapter", "")) == tab_id:
			out.append(p)
	return out


static func get_preset(preset_id: String) -> Dictionary:
	for p in PRESETS:
		if str(p.get("id", "")) == preset_id:
			return p
	return PRESETS[0]


static func get_active_chapter_id() -> String:
	var reg := str(GameState.current_region_id if not GameState.current_region_id.is_empty() else GameState.active_region_id)
	match reg:
		"port_of_bruges":
			return "ch1_bruges"
		"ghent_city":
			return "ghent_3d"
		"heverlee_valley":
			return "heverlee"
		"brabant_fens":
			return "brabant_3d"
		_:
			return "ch1_bruges"


static func get_active_preset_id() -> String:
	var reg := str(GameState.current_region_id if not GameState.current_region_id.is_empty() else GameState.active_region_id)
	match reg:
		"port_of_bruges":
			match GameState.current_step:
				GameState.QuestStep.ON_THE_SHIP:
					return "ch1_ship_arrival"
				GameState.QuestStep.EXPLORE_BRUGES:
					return "ch1_harbor_errands"
				GameState.QuestStep.EVENING_HOME:
					return "ch1_willem_cottage"
				GameState.QuestStep.DAWN_MISSING_CLARA, GameState.QuestStep.SNITCH_TO_CHURCH:
					return "ch1_dawn_missing_clara"
				GameState.QuestStep.BROTHERHOOD_AMBUSH:
					return "ch1_brotherhood_ambush"
				_:
					return "ch1_ship_arrival"
		"ghent_city":
			return "ghent_korenlei"
		"heverlee_valley":
			return "heverlee_square"
		_:
			return "brabant_crossroads"
