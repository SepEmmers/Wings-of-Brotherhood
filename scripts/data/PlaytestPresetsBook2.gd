extends RefCounted

## Book II+ ("The Golden Heir") presets and state setup delegated by PlaytestPresets.

const PRESETS: Array = [
	{
		"id": "open_world_free_roam",
		"chapter": "book2",
		"kind": "scene",
		"tag": "OPEN",
		"title": "Seamless Open World — Kingdom Free Roam",
		"label": "Open World: Seamless Kingdom Free Roam (Bruges -> Meuse)",
		"region": "ghent_city",
		"location": "Ghent East Gate / Brabant Causeway (Connected Kingdom)",
		"summary": "Roam, gallop, or fly nonstop across all 10 connected overworld regions from Port of Bruges & Bruges City through Ghent, Brabant Fens, Louvain, Old Heverlee, and Meuse Crossroads with zero loading screens.",
		"kit": "Stage 3 Rideable Golden Dragon • All Roads Open • Live Clock",
	},
	{
		"id": "book2_brabant_hd2d",
		"chapter": "book2",
		"kind": "scene",
		"tag": "HD-2D",
		"title": "HD-2D Prototype — Brabant Reed-Fens (Octopath Style)",
		"label": "Showcase: Brabant Reed-Fens (Octopath HD-2D)",
		"region": "brabant_fens",
		"location": "Brabant Mill Courtyard (HD-2D Diorama)",
		"summary": "Full 3D Octopath-style diorama of Brabant Reed-Fens with normal-mapped pixel sprites, dynamic firelight, tilt-shift DoF, and quantized canal water. Press [H] to compare 2D vs HD-2D and [O] for Scenic Vista.",
		"kit": "Stage 1 Hatchling • [H] 2D/HD-2D • [O] Camera Vista",
	},
	{
		"id": "book2_brabant_arrival",
		"chapter": "book2",
		"kind": "cutscene",
		"tag": "II-1A",
		"title": "Brabant Fens — Kestrel Landing & Egg Hatching",
		"label": "Act I: Brabant Arrival & Egg Hatching",
		"region": "brabant_fens",
		"location": "Brabant Reed-Fens (West Marsh)",
		"summary": "Land beside Kestrel in misty Brabant fens, warm the black-and-gold egg at the old mill fire, and name your hatchling.",
		"kit": "Black-and-Gold Egg • Mill Campfire",
	},
	{
		"id": "book2_egg_hatching",
		"chapter": "book2",
		"kind": "cutscene",
		"tag": "II-1H",
		"title": "Egg Hatching at Old Mill Campfire",
		"label": "Cutscene: Dramatic Egg Hatching & Imprinting",
		"region": "brabant_fens",
		"location": "Brabant Mill Campfire",
		"summary": "Watch the hand-animated close-up sequence as the obsidian-and-gold egg cracks open beside the fire and imprints on your palm.",
		"kit": "Black-and-Gold Egg • Dramatic Close-Up Cutscene",
	},
	{
		"id": "book2_brabant_hatchling",
		"chapter": "book2",
		"kind": "scene",
		"tag": "II-1B",
		"title": "Mill Sluice Vent & Ember Puzzle",
		"label": "Act I: Brabant Hatchling Trail",
		"region": "brabant_fens",
		"location": "Brabant Old Mill Ruins",
		"summary": "Feed your soot-black Hatchling at camp, send him through the iron sluice grate [R], and char fen briars.",
		"kit": "Hatchling Stage 1 • Venture Vent & Ember",
	},
	{
		"id": "book2_louvain_city",
		"chapter": "book2",
		"kind": "scene",
		"tag": "II-2A",
		"title": "Louvain — Dijle Quarter & Cloak-Sling",
		"label": "Act I: Louvain Streets & Side Stories",
		"region": "louvain",
		"location": "Louvain West Gate",
		"summary": "Hide your hatchling in the Cloak-Sling [X], aid the Bell-Founder & Herbalist, tear Bounty Posters, and probe your parents' guild.",
		"kit": "Cloak-Sling Stealth • Chimes & Smoke",
	},
	{
		"id": "book2_louvain_abbey",
		"chapter": "book2",
		"kind": "scene",
		"tag": "II-2B",
		"title": "Abbey Cloister & Drain Gate",
		"label": "Act I: Enclosed Cloister & Cathedral Approach",
		"region": "louvain",
		"location": "Louvain Abbey Cloister",
		"summary": "Send your hatchling through the Cloister drain [R] to unbar the iron gate and step inside the Cathedral.",
		"kit": "Drain Vent Crawl • Cloister Gate",
	},
	{
		"id": "book2_louvain_catacombs",
		"chapter": "book2",
		"kind": "scene",
		"tag": "II-2C",
		"title": "Cathedral, Catacombs & Hidden Library",
		"label": "Act I: 3-Floor Cathedral Dungeon",
		"region": "louvain_catacombs",
		"location": "Abbey Cathedral Nave",
		"summary": "Light the Nave altar candles [R], decode Tapestry clues to push the right Catacombs tomb, and sort 1422/1426 ledgers in the Hidden Library.",
		"kit": "Altar Candles • Pushable Graves & Traps • Date Archive",
	},
	{
		"id": "book2_old_heverlee",
		"chapter": "book2",
		"kind": "scene",
		"tag": "II-3A",
		"title": "Old Heverlee — Ambush Glade & Woods",
		"label": "Act I: Old Heverlee Woods & Zoet Water",
		"region": "old_heverlee",
		"location": "Old Heverlee Trail",
		"summary": "Investigate your parents' 9-year-old ambush glade, cross Zoet Water creek, clear Inquisitor scouts, and burn shrine brambles.",
		"kit": "Ember Puff • Creek Rope Grapple • Forensics",
	},
	{
		"id": "book2_old_heverlee_shrine",
		"chapter": "book2",
		"kind": "scene",
		"tag": "II-3B",
		"title": "First Golden Dragon Shrine — Relic Key",
		"label": "Act I: Subterranean Golden Shrine",
		"region": "old_heverlee_shrine",
		"location": "Old Heverlee Shrine Vault",
		"summary": "Read the Devildragon ritual relief, push keystone boulder onto the bronze plate + Serpent Vent [R], bridge the chasm [F], and claim the Relic Key.",
		"kit": "Weight Plate • Serpent Vent • Twin Ember Braziers",
	},
	{
		"id": "book2_anna_sanctuary",
		"chapter": "book2",
		"kind": "scene",
		"tag": "II-4A",
		"title": "Anna Ch. 1 — Sanctuary Council Deception",
		"label": "Act I: Anna's Council Bluff",
		"region": "anna_ch1_sanctuary",
		"location": "Brotherhood Sanctuary Hall",
		"summary": "Play Captain Anna: read Kestrel's Old Heverlee dispatch, misdirect Saddler Hendrick toward the coast, pack Hesbaye rations, and mount Virelai.",
		"kit": "Perspective Swap: Anna • Council Choice • Kestrel",
	},
	{
		"id": "book2_anna_barge_raid",
		"chapter": "book2",
		"kind": "scene",
		"tag": "II-4B",
		"title": "Anna Ch. 1 — Virelai Blood-Barge Raid",
		"label": "Act I: Twilight River Convoy Raid",
		"region": "anna_ch1_raid",
		"location": "Brabant / Meuse River Gorge",
		"summary": "Fly Virelai over the twilight gorge, shatter iron chain-booms & 3 Acoustic Ward-Bell Blood Barges, and liberate captive dragons.",
		"kit": "Virelai Flight Combat • Ward-Bell Dodge • Convoy Rescue",
	},
	{
		"id": "book2_custom_dungeon",
		"chapter": "book2",
		"kind": "scene",
		"tag": "STUDIO",
		"title": "Custom Studio Dungeon — Puzzle Maker",
		"label": "Studio: Custom Dungeon & Puzzles",
		"region": "custom_dungeon",
		"location": "In-Browser Studio Dungeon (data/custom_dungeon.json)",
		"summary": "Playtest the custom multi-room dungeon, logic wires, and dragon puzzles built in the In-Browser Creator Studio.",
		"kit": "Stage 1 Hatchling • Custom Puzzles & Reliquary",
	},
	{
		"id": "book2_sandbox_playground",
		"chapter": "book2",
		"kind": "scene",
		"tag": "SANDBOX",
		"title": "Phase 1: TOTK Physics & GTA Crime Sandbox (Louvain)",
		"label": "Sandbox: Louvain Physics, Ropes, Fire & Witness AI",
		"region": "louvain",
		"location": "Louvain Grote Markt (Sandbox Playground)",
		"summary": "Test Universal 2-Point Rope Tethering [F], Grab/Throw Props [E], Spreading Fire & Keg Explosions [R], and Organic Witness/Grudge/Faction Brawl AI.",
		"kit": "Stage 1 Hatchling • All 4 Knots • 25 Groschen • Interactive Market",
	},
	{
		"id": "book2_post_leuven_snap",
		"chapter": "book2",
		"kind": "cutscene",
		"tag": "SNAP",
		"title": "Phase 2: The Post-Leuven Burnout Snap",
		"label": "Phase 2: 'Fuck It, I'm Living on a Farm' Snap",
		"region": "louvain",
		"location": "Louvain Abbey Forecourt",
		"summary": "Experience the Boy's canonical post-Leuven burnout flip, unlocking open-world travel and claiming the Brabant Water-Mill Farmstead.",
		"kit": "Stage 1 Hatchling • Burnout Snap • Open-World Unlock",
	},
	{
		"id": "book2_brabant_farmstead",
		"chapter": "book2",
		"kind": "scene",
		"tag": "FARM",
		"title": "Phase 2: Claimed Brabant Farmstead & Angry Mail",
		"label": "Phase 2: Brabant Mill Farmstead & Open World",
		"region": "brabant_fens",
		"location": "Brabant Water-Mill Farmstead",
		"summary": "Start post-flip at the rent-free Brabant Mill Farmstead with Captain Anna's furious Kestrel dispatches, the Travel Post, and [M] Realm Fast Travel.",
		"kit": "Stage 1 Hatchling • Open World [M] Travel • 40 Groschen",
	},
	{
		"id": "book2_farm_f2_livestock_hoard",
		"chapter": "book2",
		"kind": "scene",
		"tag": "F2",
		"title": "Farm F2: Livestock Pens, Hoard Mound & Stage 2 Dragon",
		"label": "Farm F2: Livestock Pens, Hoard & Size-Shift",
		"region": "brabant_fens",
		"location": "Brabant Farmstead — Pens & Hoard Alcove",
		"summary": "Playtest F2: fenced Stock Yard & Pasture (hens, hog, ewe, stolen dairy cow), Tier 2 Shiny Hoard Mound, Stage 2 Golden Fledgling, and [Z] Size-Shifting.",
		"kit": "Stage 2 Dragon ([Z] Shift) • 5 Livestock • 80 Groschen",
	},
	{
		"id": "book2_phase3_dragon_flight",
		"chapter": "book2",
		"kind": "scene",
		"tag": "P3-DRG",
		"title": "Phase 3: Stage 4 Dragon Flight, Wing-Gust & Airlift",
		"label": "Phase 3: Stage 4 Dragon Flight, Wing-Gust & Airlift",
		"region": "louvain",
		"location": "Louvain Grote Markt (Sovereign Wyrm Sandbox)",
		"summary": "Awakened Stage 4 Obsidian-and-Gold Wyrm: ride over city walls [E]/[U], soar & boost [C]/[Shift], scatter patrols with Wing-Gust [K]/[V], airlift cows/guards/carts [F], and size-shift [Z].",
		"kit": "Stage 4 Wyrm • In-Map Flight • Airlift • [Z] Size-Shift",
	},
	{
		"id": "book2_phase5_living_world",
		"chapter": "book2",
		"kind": "scene",
		"tag": "P5-LIVE",
		"title": "Phase 5: Living World — Meuse Crossroads, Routines & Weather",
		"label": "Phase 5: Living World — Meuse Crossroads & Routines",
		"region": "meuse_crossroads",
		"location": "Meuse Toll-Bridge & Noble Crossroads (HD-2D Borderlands)",
		"summary": "Explore the new Meuse borderland: Gilded Boar Inn, Stone Toll-Bridge, Lord Van Dalen's Manor & prize cattle pastures, 12 scheduled routine NPCs (Dawn/Day/Dusk/Night + rain shelter + night lanterns), passing RAGE convoys, and live clock/weather ([N] +3h, [B] Weather).",
		"kit": "Stage 4 Aurelius • Live Day/Night & Weather • 12 Routine NPCs • 180 Gr",
	},
	{
		"id": "rage_proving_grounds",
		"chapter": "book2",
		"kind": "scene",
		"tag": "RAGE",
		"title": "RAGE Engine: C++ Euphoria, Carts & Destruction Arena",
		"label": "RAGE Engine: HD-2D Euphoria, Carts & Destruction",
		"region": "rage_proving_grounds",
		"location": "Bruges Proving Grounds (HD-2D Canal & Plaza)",
		"summary": "Playtest our C++20 GDExtension RAGE engine: 5-part Euphoria pixel active ragdolls, bridge parapet ledge-hangs, drifting horse-carts [E]/[C], canal barges, splintering stalls, powder keg blasts [R], rain/night bell, and cross-border pursuit into Bruges.",
		"kit": "C++20 RAGE Core • Stage 2 Golden Dragon • All 4 Knots • 50 Groschen",
	},
	{
		"id": "book2_ghent_sandbox",
		"chapter": "book2",
		"kind": "scene",
		"tag": "GHENT",
		"title": "Ghent Metropolis — Korenlei & Grand City Sandbox (HD-2D)",
		"label": "Ghent: Korenlei & Grand City Sandbox (HD-2D)",
		"region": "ghent_city",
		"location": "Korenlei & Graslei Quays — Grand Metropolis of Ghent (5760×4320)",
		"summary": "Explore Flanders' 10-district metropolis in HD-2D: Korenlei & Graslei guildhouses, Three Towers, Gravensteen Fortress, Vrijdagmarkt bazaar, 48 scheduled citizens, RAGE horses & tax-wagon escort, Leie barges, water-taxi, ziplines, and 8 cutaway interiors.",
		"kit": "Stage 1 Hatchling • Live Day/Night • 48 Routine NPCs • 60 Groschen",
	},
	{
		"id": "book2_ghent_dragon_flight",
		"chapter": "book2",
		"kind": "scene",
		"tag": "GH-FLY",
		"title": "Ghent Metropolis — Stage 3 Dragon Rooftop Flight (HD-2D)",
		"label": "Ghent: Stage 3 Dragon Rooftop Flight (HD-2D)",
		"region": "ghent_city",
		"location": "Three Towers Civic Plaza — Ghent Belfry & St. Bavo's",
		"summary": "Soar above Ghent's Three Towers skyline aboard a Stage 3 Obsidian-and-Gold Dragon [E]/[U], dive over the Leie canals, scatter watch patrols with Wing-Gust [K]/[V], and airlift carts & livestock [F].",
		"kit": "Stage 3 Dragon Flight • Three Towers Skyline • [Z] Size-Shift",
	},
	{
		"id": "book2_ghent_vault_heist",
		"chapter": "book2",
		"kind": "scene",
		"tag": "GH-VLT",
		"title": "Ghent Metropolis — Ghent Vault & Scheldt Docks Heist (HD-2D)",
		"label": "Ghent: Vault & Scheldt Docks Heist (HD-2D)",
		"region": "ghent_city",
		"location": "Scheldt Smuggler Docks & Ghent Vault Compound (SE)",
		"summary": "Infiltrate the Inquisitor-seized Ghent Vault via 3 approaches: blast the cracked west masonry wall with a powder keg [R], crawl the south drainage culvert, or storm the north iron gatehouse to claim Vane's Blood-Ledger & Clara's tag.",
		"kit": "Stage 1 Hatchling • 3-Path Vault Heist • Scheldt Cog",
	},
	{
		"id": "book2_ghent_tavern_interior",
		"chapter": "book2",
		"kind": "scene",
		"tag": "GH-INT",
		"title": "Ghent Interiors — The Crooked Loom & Notable Buildings (HD-2D)",
		"label": "Ghent Interiors: The Crooked Loom & 8 Landmarks (HD-2D)",
		"region": "ghent_interiors",
		"location": "The Crooked Loom Tavern — Patershol Quarter (HD-2D Cutaway)",
		"summary": "Step inside Ghent's 8 cutaway HD-2D landmark interiors starting at The Crooked Loom Tavern (Fence Joris, smugglers' booth, tavern brawl), with seamless doorways back to Ghent City.",
		"kit": "Stage 1 Hatchling • 8 Cutaway Interiors • Fence Joris",
	},
]


static func get_active_preset_id() -> String:
	if GameState.post_leuven_flipped:
		return "book2_brabant_farmstead"
	match GameState.current_step:
		GameState.QuestStep.BOOK2_BRABANT_FENS:
			return "book2_brabant_hatchling" if GameState.brabant_hatched else "book2_brabant_arrival"
		GameState.QuestStep.BOOK2_LOUVAIN_HATCH:
			return "book2_louvain_abbey" if GameState.louvain_vent_opened else "book2_louvain_city"
		GameState.QuestStep.BOOK2_OLD_HEVERLEE:
			return "book2_old_heverlee"
		GameState.QuestStep.BOOK2_ANNA_SORTIE_1:
			return "book2_anna_barge_raid" if GameState.anna_ch1_council_done else "book2_anna_sanctuary"
	return ""


static func apply_preset(scene_id: String, unlock_post_sanctuary: Callable) -> Dictionary:
	match scene_id:
		"book2_brabant_hd2d":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.brabant_feed_intro_done = true
			GameState.hatchling_fed_count = 1
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 20
			GameState.add_item("Raw River Ration")
			return {"region": "brabant_fens", "params": {"hatched_state": true, "spawn": Vector2(924, 706), "facing": Vector2.RIGHT}}
		"book2_brabant_arrival":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.carrying_egg = true
			GameState.add_item("Black-and-Gold Dragon Egg")
			GameState.add_item("Raw River Ration")
			return {"region": "brabant_fens", "params": {"book2_intro": true, "spawn": Vector2(276, 708)}}
		"book2_egg_hatching":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.carrying_egg = true
			GameState.add_item("Black-and-Gold Dragon Egg")
			GameState.add_item("Raw River Ration")
			return {"region": "brabant_fens", "params": {"cutscene_hatch": true, "spawn": Vector2(942, 692)}}
		"book2_brabant_hatchling":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 15
			GameState.add_item("Raw River Ration")
			return {"region": "brabant_fens", "params": {"hatched_state": true, "spawn": Vector2(930, 700)}}
		"book2_louvain_city":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.brabant_feed_intro_done = true
			GameState.brabant_sling_practiced = true
			GameState.hatchling_fed_count = 1
			GameState.brabant_vent_unlocked = true
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 22
			GameState.current_step = GameState.QuestStep.BOOK2_LOUVAIN_HATCH
			GameState.add_item("Bronze Resonance Chime")
			GameState.add_item("Smoke-Pellet")
			return {"region": "louvain", "params": {"spawn": Vector2(226, 1040), "facing": Vector2.RIGHT}}
		"book2_louvain_abbey":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.brabant_feed_intro_done = true
			GameState.brabant_sling_practiced = true
			GameState.hatchling_fed_count = 1
			GameState.brabant_vent_unlocked = true
			GameState.louvain_bell_mould_fixed = true
			GameState.louvain_herbalist_done = true
			GameState.resonance_chimes = 2
			GameState.smoke_pellets = 2
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 30
			GameState.current_step = GameState.QuestStep.BOOK2_LOUVAIN_HATCH
			GameState.add_item("Bronze Resonance Chime")
			GameState.add_item("Smoke-Pellet")
			return {"region": "louvain", "params": {"spawn": Vector2(1458, 794), "facing": Vector2.UP}}
		"book2_louvain_catacombs":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.brabant_feed_intro_done = true
			GameState.brabant_sling_practiced = true
			GameState.hatchling_fed_count = 1
			GameState.brabant_vent_unlocked = true
			GameState.louvain_bell_mould_fixed = true
			GameState.louvain_herbalist_done = true
			GameState.louvain_vent_opened = true
			GameState.resonance_chimes = 2
			GameState.smoke_pellets = 2
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 32
			GameState.current_step = GameState.QuestStep.BOOK2_LOUVAIN_HATCH
			GameState.add_item("Bronze Resonance Chime")
			GameState.add_item("Smoke-Pellet")
			return {"region": "louvain_catacombs", "params": {"floor": 0, "spawn": Vector2(480, 732), "facing": Vector2.UP}}
		"book2_old_heverlee":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.brabant_vent_unlocked = true
			GameState.louvain_archive_read = true
			GameState.louvain_breakout_won = true
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 40
			GameState.current_step = GameState.QuestStep.BOOK2_OLD_HEVERLEE
			GameState.add_item("Abbey Scriptorium Decree")
			return {"region": "old_heverlee", "params": {"spawn": Vector2(1100, 128), "facing": Vector2.DOWN}}
		"book2_old_heverlee_shrine":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.brabant_vent_unlocked = true
			GameState.louvain_archive_read = true
			GameState.louvain_breakout_won = true
			GameState.heverlee_ambush_inspected = true
			GameState.heverlee_briar_burned = true
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 48
			GameState.current_step = GameState.QuestStep.BOOK2_OLD_HEVERLEE
			GameState.add_item("Abbey Scriptorium Decree")
			return {"region": "old_heverlee_shrine", "params": {"spawn": Vector2(328, 742), "facing": Vector2.UP}}
		"book2_anna_sanctuary":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.boy_heverlee_relic_found = true
			GameState.heverlee_kestrel_sent = true
			GameState.active_perspective = "anna"
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 65
			GameState.current_step = GameState.QuestStep.BOOK2_ANNA_SORTIE_1
			return {"region": "anna_ch1_sanctuary", "params": {}}
		"book2_anna_barge_raid":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.boy_heverlee_relic_found = true
			GameState.heverlee_kestrel_sent = true
			GameState.anna_ch1_council_done = true
			GameState.anna_ch1_deception_choice = "ostend"
			GameState.active_perspective = "anna"
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 68
			GameState.current_step = GameState.QuestStep.BOOK2_ANNA_SORTIE_1
			GameState.add_item("Anna's Hesbaye Supply Satchel")
			return {"region": "anna_ch1_raid", "params": {}}
		"book2_custom_dungeon":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 50
			GameState.current_step = GameState.QuestStep.BOOK2_OLD_HEVERLEE
			return {"region": "custom_dungeon", "params": {}}
		"book2_sandbox_playground":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.brabant_feed_intro_done = true
			GameState.hatchling_fed_count = 1
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 35
			GameState.player_coins = 25
			GameState.resonance_chimes = 3
			GameState.smoke_pellets = 3
			GameState.current_step = GameState.QuestStep.BOOK2_LOUVAIN_HATCH
			return {"region": "louvain", "params": {"spawn": Vector2(1000, 960), "facing": Vector2.UP}}
		"book2_post_leuven_snap":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.brabant_feed_intro_done = true
			GameState.brabant_sling_practiced = true
			GameState.brabant_vent_unlocked = true
			GameState.brabant_briar_burned = true
			GameState.brabant_camp_rested = true
			GameState.hatchling_fed_count = 2
			GameState.louvain_guild_visited = true
			GameState.louvain_vent_opened = true
			GameState.louvain_brazier_lit = true
			GameState.louvain_crypt_ladder_open = true
			GameState.louvain_found_1422 = true
			GameState.louvain_found_1426 = true
			GameState.louvain_archive_read = true
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 42
			GameState.resonance_chimes = 2
			GameState.smoke_pellets = 2
			GameState.raw_rations = 2
			GameState.boy_burnout = 85
			GameState.add_item("Abbey Scriptorium Decree")
			GameState.add_item("Bronze Resonance Chime")
			GameState.add_item("Smoke-Pellet")
			GameState.current_step = GameState.QuestStep.BOOK2_LOUVAIN_HATCH
			return {"region": "louvain", "params": {"spawn": Vector2(1344, 800), "facing": Vector2.DOWN, "trigger_snap": true}}
		"book2_brabant_farmstead":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.player_coins = 40
			return {"region": "brabant_fens", "params": {"spawn": Vector2(910, 680), "facing": Vector2.RIGHT, "hatched_state": true, "farm_claimed_arrival": true}}
		"book2_farm_f2_livestock_hoard":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.active_companion_stage = 1
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.player_coins = 140
			var LivestockMgr = load("res://scripts/systems/FarmLivestockHoardHelper.gd")
			LivestockMgr.add_livestock("chicken", false)
			LivestockMgr.add_livestock("pig", false)
			LivestockMgr.add_livestock("sheep", false)
			LivestockMgr.add_livestock("cow", true)
			GameState.add_hoard_value(210, "Bishop's Silver Candlestick")
			return {"region": "brabant_fens", "params": {"spawn": Vector2(1180, 660), "facing": Vector2.UP, "hatched_state": true}}
		"book2_phase3_dragon_flight":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.add_hoard_value(1850, "Crown of Flanders Hoard")
			GameState.player_coins = 250
			return {"region": "louvain", "params": {"spawn": Vector2(960, 960), "facing": Vector2.RIGHT}}
		"book2_phase5_living_world":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.add_hoard_value(1850, "Crown of Flanders Hoard")
			GameState.player_coins = 180
			GameState.hd2d_mode_enabled = true
			GameState.world_clock.reset(10.5, 0, true)
			return {"region": "meuse_crossroads", "params": {"spawn": Vector2(470, 740), "facing": Vector2.RIGHT, "hatched_state": true, "force_hd2d": true}}
		"rage_proving_grounds":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.brabant_hatched = true
			GameState.brabant_feed_intro_done = true
			GameState.hatchling_fed_count = 2
			GameState.active_companion_stage = 2
			GameState.gold_dragon_name = "Aurelius"
			GameState.dragon_bond = 60
			GameState.trigger_post_leuven_flip()
			GameState.player_coins = 50
			GameState.hd2d_mode_enabled = true
			return {"region": "rage_proving_grounds", "params": {"spawn": Vector2(520, 620), "facing": Vector2.RIGHT, "force_hd2d": true}}
		"book2_ghent_sandbox":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.active_companion_stage = 1
			GameState.player_coins = 60
			GameState.hd2d_mode_enabled = true
			GameState.world_clock.reset(10.5, 0, true)
			return {"region": "ghent_city", "params": {"spawn": Vector2(2860.0, 1568.0), "facing": Vector2.DOWN, "hatched_state": true, "force_hd2d": true}}
		"book2_ghent_dragon_flight":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.add_hoard_value(700, "Ghent Guild Bullion")
			GameState.max_companion_stage = 3
			GameState.active_companion_stage = 3
			GameState.player_coins = 120
			GameState.hd2d_mode_enabled = true
			GameState.world_clock.reset(11.0, 0, true)
			return {"region": "ghent_city", "params": {"spawn": Vector2(3040.0, 2560.0), "facing": Vector2.UP, "hatched_state": true, "force_hd2d": true}}
		"book2_ghent_vault_heist":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.active_companion_stage = 1
			GameState.player_coins = 60
			GameState.hd2d_mode_enabled = true
			GameState.world_clock.reset(16.5, 0, true)
			return {"region": "ghent_city", "params": {"spawn": Vector2(4500.0, 3480.0), "facing": Vector2.RIGHT, "hatched_state": true, "force_hd2d": true}}
		"book2_ghent_tavern_interior":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.active_companion_stage = 1
			GameState.player_coins = 60
			GameState.hd2d_mode_enabled = true
			return {"region": "ghent_interiors", "params": {"wing_id": "tavern", "entry_kind": "door", "hatched_state": true, "force_hd2d": true}}
		"open_world_free_roam":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.free_travel_unlocked = true
			GameState.add_hoard_value(750, "Kingdom Charter Bullion")
			GameState.max_companion_stage = 3
			GameState.active_companion_stage = 3
			GameState.player_coins = 150
			GameState.hd2d_mode_enabled = true
			GameState.world_clock.reset(10.5, 0, true)
			return {"region": "ghent_city", "params": {"spawn": Vector2(5460.0, 1580.0), "facing": Vector2.RIGHT, "hatched_state": true, "force_hd2d": true}}
	return {}
