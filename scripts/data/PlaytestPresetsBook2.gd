extends RefCounted

## Book II+ ("The Golden Heir") presets and state setup delegated by PlaytestPresets.

const PRESETS: Array = [
	# --- CHAPTER 5: BRABANT HATCHING, LOUVAIN & THE BURNOUT SNAP ---
	{
		"id": "book2_brabant_arrival",
		"chapter": "book2",
		"kind": "cutscene",
		"tag": "5.1",
		"title": "Brabant Reed-Fens — Kestrel Landing",
		"label": "Ch 5.1: Brabant Arrival & Old Mill Shelter",
		"region": "brabant_fens",
		"location": "Brabant Reed-Fens (West Marsh)",
		"summary": "Land beside Kestrel in misty Brabant fens before dawn, warm the black-and-gold egg at the ruined mill fire, and name your hatchling.",
		"kit": "Black-and-Gold Egg • Mill Campfire",
	},
	{
		"id": "book2_egg_hatching",
		"chapter": "book2",
		"kind": "cutscene",
		"tag": "CS 9",
		"title": "Egg Hatching at Old Mill Campfire",
		"label": "Cutscene 9: Dramatic Egg Hatching & Imprinting",
		"region": "brabant_fens",
		"location": "Brabant Mill Campfire",
		"summary": "Watch the hand-animated close-up sequence as the obsidian-and-gold egg cracks open beside the fire and imprints on your palm.",
		"kit": "Black-and-Gold Egg • Dramatic Close-Up Cutscene",
	},
	{
		"id": "book2_brabant_hatchling",
		"chapter": "book2",
		"kind": "scene",
		"tag": "5.2",
		"title": "Mill Sluice Vent & Hatchling Trail",
		"label": "Ch 5.2: Brabant Hatchling Trail",
		"region": "brabant_fens",
		"location": "Brabant Old Mill Ruins",
		"summary": "Feed your obsidian-and-gold Hatchling at camp, send him through the iron sluice grate [R], and char fen briars blocking the road to Louvain.",
		"kit": "Stage 1 Hatchling • Vent Crawl & Ember Puff",
	},
	{
		"id": "book2_louvain_city",
		"chapter": "book2",
		"kind": "scene",
		"tag": "5.3",
		"title": "Louvain — Dijle Quarter & Cloak-Sling",
		"label": "Ch 5.3: Louvain Streets & Side Stories",
		"region": "louvain",
		"location": "Louvain West Gate (Brusselsepoort)",
		"summary": "Tuck your hatchling in the Cloak-Sling [X], aid the Bell-Founder & Herbalist, tear Bounty Posters, and probe your parents' hunters' guild.",
		"kit": "Cloak-Sling Stealth • Chimes & Smoke",
	},
	{
		"id": "book2_louvain_abbey",
		"chapter": "book2",
		"kind": "scene",
		"tag": "5.4",
		"title": "Abbey Cloister & Drain Gate",
		"label": "Ch 5.4: Enclosed Cloister & Cathedral Approach",
		"region": "louvain",
		"location": "Louvain Abbey Cloister",
		"summary": "Send your hatchling through the Cloister drain [R] to unbar the iron gate and slip inside the enclosed Abbey Cathedral.",
		"kit": "Drain Vent Crawl • Cloister Gate",
	},
	{
		"id": "book2_louvain_catacombs",
		"chapter": "book2",
		"kind": "scene",
		"tag": "5.5",
		"title": "Cathedral, Catacombs & Hidden Library",
		"label": "Ch 5.5: 3-Floor Abbey Catacombs Dungeon",
		"region": "louvain_catacombs",
		"location": "Abbey Cathedral Nave",
		"summary": "Light the Nave altar candles [R], decode Tapestry clues to push the right Catacombs tomb, and sort 1422/1426 decrees in the Hidden Library.",
		"kit": "Altar Candles • Pushable Graves • Date Archive",
	},
	{
		"id": "book2_post_leuven_snap",
		"chapter": "book2",
		"kind": "cutscene",
		"tag": "CS 10",
		"title": "The Post-Leuven Burnout Snap",
		"label": "Cutscene 10: 'I'm Living on a Farm' Snap",
		"region": "louvain",
		"location": "Louvain Abbey Forecourt",
		"summary": "After breaking out of Louvain Abbey, the Boy snaps under the weight of prophecies and errands—unlocking the Open Realm and claiming the Brabant Mill Farmstead.",
		"kit": "Stage 1 Hatchling • Burnout Snap • Open Realm Unlock",
	},
	# --- CHAPTER 6: THE FREE REALM (OPEN-WORLD CAMPAIGN) ---
	{
		"id": "book2_brabant_farmstead",
		"chapter": "ch6",
		"kind": "scene",
		"tag": "6.1",
		"title": "Brabant Mill Farmstead & Anna's Mail",
		"label": "Ch 6.1: Claimed Brabant Water-Mill Farmstead",
		"region": "brabant_fens",
		"location": "Brabant Water-Mill Farmstead",
		"summary": "Start post-snap at your rent-free Brabant Mill Farmstead with Captain Anna's furious Kestrel dispatches, crop plots, Travel Post, and [M] Realm Fast Travel.",
		"kit": "Stage 1 Hatchling • Open Realm [M] Travel • 40 Groschen",
	},
	{
		"id": "book2_farm_f2_livestock_hoard",
		"chapter": "ch6",
		"kind": "scene",
		"tag": "6.2",
		"title": "Homestead Expansion — Livestock, Hoard & Stage 2",
		"label": "Ch 6.2: Stock Yard, Shiny Hoard & Size-Shift",
		"region": "brabant_fens",
		"location": "Brabant Farmstead — Pens & Hoard Alcove",
		"summary": "Manage fenced livestock pens (hens, hog, ewe, stolen dairy cow), grow the Tier 2 Shiny Hoard Mound, and command your Stage 2 Golden Fledgling with [Z] Size-Shifting.",
		"kit": "Stage 2 Dragon ([Z] Shift) • 5 Livestock • 80 Groschen",
	},
	{
		"id": "book2_ghent_sandbox",
		"chapter": "ch6",
		"kind": "scene",
		"tag": "6.3",
		"title": "Grand Metropolis of Ghent — Korenlei & 10 Districts",
		"label": "Ch 6.3: Ghent Metropolis & Grand Bazaar",
		"region": "ghent_city",
		"location": "Korenlei & Graslei Quays — Ghent (5760×4320)",
		"summary": "Explore Flanders' 10-district metropolis: Korenlei guildhouses, Three Towers, Gravensteen Fortress, Vrijdagmarkt bazaar, 48 scheduled citizens, Leie barges, and 8 cutaway interiors.",
		"kit": "Stage 1 Hatchling • Live Day/Night • 48 Routine NPCs • 60 Groschen",
	},
	{
		"id": "book2_ghent_vault_heist",
		"chapter": "ch6",
		"kind": "scene",
		"tag": "6.4",
		"title": "Ghent Vault & Scheldt Docks Heist",
		"label": "Ch 6.4: Ghent Vault 3-Path Heist",
		"region": "ghent_city",
		"location": "Scheldt Smuggler Docks & Ghent Vault (SE)",
		"summary": "Infiltrate the Inquisitor-seized Ghent Vault via 3 approaches: blast the cracked west masonry wall with a powder keg [R], crawl the south drainage culvert, or storm the north iron gatehouse to claim Vane's Blood-Ledger & Clara's tag.",
		"kit": "Stage 1 Hatchling • 3-Path Vault Heist • Scheldt Cog",
	},
	{
		"id": "book2_ghent_tavern_interior",
		"chapter": "ch6",
		"kind": "scene",
		"tag": "6.5",
		"title": "The Crooked Loom Tavern & 8 Ghent Interiors",
		"label": "Ch 6.5: Ghent Cutaway Interiors",
		"region": "ghent_interiors",
		"location": "The Crooked Loom Tavern — Patershol Quarter",
		"summary": "Step inside Ghent's 8 cutaway landmark interiors starting at The Crooked Loom Tavern (Fence Joris, smugglers' booth, tavern brawl), with seamless doorways back to Ghent.",
		"kit": "Stage 1 Hatchling • 8 Cutaway Interiors • Fence Joris",
	},
	{
		"id": "book2_old_heverlee",
		"chapter": "ch6",
		"kind": "scene",
		"tag": "6.6",
		"title": "Old Heverlee Woods — Ambush Glade & Creek",
		"label": "Ch 6.6: Old Heverlee Woods & Zoet Water",
		"region": "old_heverlee",
		"location": "Old Heverlee Trail",
		"summary": "Investigate your parents' 9-year-old ambush glade, cross Zoet Water creek, clear Inquisitor scouts, and burn dry shrine brambles.",
		"kit": "Ember Puff • Creek Rope Grapple • Forensics",
	},
	{
		"id": "book2_old_heverlee_shrine",
		"chapter": "ch6",
		"kind": "scene",
		"tag": "6.7",
		"title": "First Golden Dragon Shrine — Relic Key",
		"label": "Ch 6.7: Subterranean Golden Shrine",
		"region": "old_heverlee_shrine",
		"location": "Old Heverlee Shrine Vault",
		"summary": "Read the Devildragon ritual relief, push the keystone boulder onto the bronze plate + Serpent Vent [R], bridge the chasm [F], and claim the Shrine Relic Key.",
		"kit": "Weight Plate • Serpent Vent • Twin Ember Braziers",
	},
	{
		"id": "book2_phase5_living_world",
		"chapter": "ch6",
		"kind": "scene",
		"tag": "6.8",
		"title": "Meuse Crossroads — Gilded Boar Inn & Toll-Bridge",
		"label": "Ch 6.8: Meuse Crossroads & Noble Pastures",
		"region": "meuse_crossroads",
		"location": "Meuse Toll-Bridge & Noble Crossroads",
		"summary": "Explore the Meuse borderland: Gilded Boar Inn, Stone Toll-Bridge, Lord Van Dalen's Manor & prize cattle pastures, 12 scheduled routine NPCs, passing convoys, and live clock/weather ([N] +3h, [B] Weather).",
		"kit": "Stage 4 Aurelius • Live Day/Night & Weather • 12 Routine NPCs • 180 Gr",
	},
	{
		"id": "book2_caper_copper_boiler",
		"chapter": "ch6",
		"kind": "scene",
		"tag": "6.9",
		"title": "Caper I: Copper Boiler & Blood-Barge Heist",
		"label": "Caper 6.9: Copper Boiler & Blood-Barge Heist",
		"region": "brabant_fens",
		"location": "Brabant Reed-Fens — East Weir Barge Dock",
		"summary": "Flagship Main Story Caper: seize the copper boiler from an Inquisitor Blood-Barge by pulling the weir sluice rope-winch, sneaking your compressed hatchling under the culvert grate, or igniting oil barrels in pure chaos — uncovering the Sacred Blood Reliquary!",
		"kit": "Main Caper • Weir Winch / Culvert / Chaos • Unlocks Boiler Still",
	},
	{
		"id": "book2_caper_prize_bull",
		"chapter": "ch6",
		"kind": "scene",
		"tag": "6.10",
		"title": "Side Caper: Lord Van Dalen's Prize Bull",
		"label": "Caper 6.10: Lord Van Dalen's Prize Bull Heist",
		"region": "meuse_crossroads",
		"location": "Meuse Crossroads — Van Dalen Dairy Pasture",
		"summary": "Optional Side Caper: crack Lord Van Dalen's north paddock latch by rope, flame, or hands, and tow or dragon-airlift his champion Flemish Bull west across the Meuse Toll-Bridge.",
		"kit": "Side Caper • Stage 2 Dragon Airlift / Rope Tow • Unlocks Brewery Hand",
	},
	{
		"id": "book2_caper_bruges_moonshine",
		"chapter": "ch6",
		"kind": "scene",
		"tag": "6.11",
		"title": "Side Caper: Bruges Canal Moonshine Run",
		"label": "Caper 6.11: Bruges Canal Moonshine Run",
		"region": "bruges_city",
		"location": "Walled City of Bruges — South Gate to Kraanrei Quay",
		"summary": "Optional Side Caper: smuggle an untaxed cask of Brabant Fen-Moonshine from Bruges's South Port Gate past toll-watch patrols via night alleys, canal barges, or watergate winches to Fence Pieter.",
		"kit": "Side Caper • Canal Barge / Night Stealth • Unlocks Smuggling Route",
	},
	# --- SANDBOX SHOWCASES, PHYSICS ARENAS & BONUS ARCHIVE ---
	{
		"id": "open_world_free_roam",
		"chapter": "labs",
		"kind": "sandbox",
		"tag": "OPEN",
		"title": "Seamless Kingdom Free Roam (Bruges → Meuse)",
		"label": "Open World: Seamless Kingdom Free Roam",
		"region": "ghent_city",
		"location": "Ghent East Gate / Brabant Causeway (Connected Kingdom)",
		"summary": "Roam, gallop, or fly nonstop across all 10 connected overworld regions from Port of Bruges & Bruges City through Ghent, Brabant Fens, Louvain, Old Heverlee, and Meuse Crossroads with zero loading screens.",
		"kit": "Stage 3 Rideable Golden Dragon • All Roads Open • Live Clock",
	},
	{
		"id": "book2_phase3_dragon_flight",
		"chapter": "labs",
		"kind": "sandbox",
		"tag": "WYRM",
		"title": "Stage 4 Sovereign Wyrm — Flight, Gust & Airlift",
		"label": "Sandbox: Stage 4 Dragon Flight & Airlift (Louvain)",
		"region": "louvain",
		"location": "Louvain Grote Markt (Sovereign Wyrm Sandbox)",
		"summary": "Awakened Stage 4 Obsidian-and-Gold Wyrm: ride over city walls [E]/[U], soar & boost [C]/[Shift], scatter patrols with Wing-Gust [K]/[V], airlift cows/guards/carts [F], and size-shift [Z].",
		"kit": "Stage 4 Wyrm • In-Map Flight • Airlift • [Z] Size-Shift",
	},
	{
		"id": "book2_ghent_dragon_flight",
		"chapter": "labs",
		"kind": "sandbox",
		"tag": "SKY",
		"title": "Ghent Skyline — Stage 3 Dragon Rooftop Flight",
		"label": "Sandbox: Ghent Three Towers Rooftop Flight",
		"region": "ghent_city",
		"location": "Three Towers Civic Plaza — Ghent Belfry & St. Bavo's",
		"summary": "Soar above Ghent's Three Towers skyline aboard a Stage 3 Obsidian-and-Gold Dragon [E]/[U], dive over the Leie canals, scatter watch patrols with Wing-Gust [K]/[V], and airlift carts & livestock [F].",
		"kit": "Stage 3 Dragon Flight • Three Towers Skyline • [Z] Size-Shift",
	},
	{
		"id": "book2_sandbox_playground",
		"chapter": "labs",
		"kind": "sandbox",
		"tag": "PHYS",
		"title": "Louvain Physics, Rope Tethers & Witness AI",
		"label": "Sandbox: Louvain Physics, Ropes, Fire & Witness AI",
		"region": "louvain",
		"location": "Louvain Grote Markt (Physics Playground)",
		"summary": "Test Universal 2-Point Rope Tethering [F], Grab/Throw Props [E], Spreading Fire & Keg Explosions [R], and Organic Witness/Grudge/Faction Brawl AI.",
		"kit": "Stage 1 Hatchling • All 4 Knots • 25 Groschen • Interactive Market",
	},
	{
		"id": "rage_proving_grounds",
		"chapter": "labs",
		"kind": "sandbox",
		"tag": "RAGE",
		"title": "RAGE Engine — Active Ragdolls, Carts & Destruction",
		"label": "Arena: C++20 RAGE Proving Grounds",
		"region": "rage_proving_grounds",
		"location": "Bruges Proving Grounds (Canal & Plaza)",
		"summary": "Playtest the C++20 GDExtension RAGE engine: 5-part Euphoria active ragdolls, bridge ledge-hangs, drifting horse-carts [E]/[C], canal barges, splintering stalls, powder keg blasts [R], and pursuit into Bruges.",
		"kit": "C++20 RAGE Core • Stage 2 Golden Dragon • All 4 Knots • 50 Groschen",
	},
	{
		"id": "village_3d_poc",
		"chapter": "labs",
		"kind": "sandbox",
		"tag": "3D POC",
		"title": "Full-3D Medieval Village Proof of Concept",
		"label": "3D PoC: Heverlee Mill-Crossroads",
		"region": "village_3d_poc",
		"standalone_scene": "res://scenes/Village3DPoC.tscn",
		"location": "Heverlee Mill-Crossroads (Full 3D Blender PBR)",
		"summary": "Standalone Full-3D GTA-style proof of concept built from Blender 4.5 GLB assets: 3rd-person orbit camera, throwable crates/barrels/powder kegs, obsidian-and-gold dragon fire [R] & size-shift [X], and witness/watchman AI.",
		"kit": "3rd-Person Orbit • Blender PBR • Stage 1-3 Golden Dragon • Witness AI",
	},
	{
		"id": "book2_custom_dungeon",
		"chapter": "labs",
		"kind": "sandbox",
		"tag": "MAKER",
		"title": "Custom Studio Dungeon — JSON Puzzle Maker",
		"label": "Studio: Custom Dungeon & Puzzles",
		"region": "custom_dungeon",
		"location": "In-Browser Studio Dungeon (data/custom_dungeon.json)",
		"summary": "Playtest the custom multi-room dungeon, logic wires, and dragon puzzles built in creator_studio.html.",
		"kit": "Stage 1 Hatchling • Custom Puzzles & Reliquary",
	},
	{
		"id": "book2_anna_sanctuary",
		"chapter": "labs",
		"kind": "bonus",
		"tag": "BONUS",
		"title": "Bonus Archive: Captain Anna's Council Bluff",
		"label": "Bonus: Anna's Sanctuary Council Deception",
		"region": "anna_ch1_sanctuary",
		"location": "Brotherhood Sanctuary Hall (Archived Perspective)",
		"summary": "Bonus archived playable Anna beat: read Kestrel's Old Heverlee dispatch, misdirect Saddler Hendrick toward the coast, pack Hesbaye rations, and mount Virelai.",
		"kit": "Archived Perspective: Captain Anna • Council Choice",
	},
	{
		"id": "book2_anna_barge_raid",
		"chapter": "labs",
		"kind": "bonus",
		"tag": "BONUS",
		"title": "Bonus Archive: Virelai Blood-Barge Convoy Raid",
		"label": "Bonus: Twilight River Convoy Raid",
		"region": "anna_ch1_raid",
		"location": "Brabant / Meuse River Gorge (Archived Perspective)",
		"summary": "Bonus archived aerial sortie: fly Virelai over the twilight gorge, shatter iron chain-booms & 3 Acoustic Ward-Bell Blood Barges, and liberate captive dragons.",
		"kit": "Archived Perspective: Captain Anna • Virelai Aerial Raid",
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
		"village_3d_poc":
			return {"standalone_scene": "res://scenes/Village3DPoC.tscn"}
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
			GameState.carrying_egg = false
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
		"book2_caper_copper_boiler":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.active_companion_stage = 1
			GameState.player_coins = 50
			GameState.hd2d_mode_enabled = true
			GameState.world_clock.reset(10.5, 0, true)
			return {"region": "brabant_fens", "params": {"spawn": Vector2(1620.0, 640.0), "facing": Vector2.RIGHT, "hatched_state": true, "start_copper_caper": true, "force_hd2d": true}}
		"book2_caper_prize_bull":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.add_hoard_value(260, "Noble Silver Flagon")
			GameState.player_coins = 80
			GameState.hd2d_mode_enabled = true
			GameState.world_clock.reset(11.5, 0, true)
			return {"region": "meuse_crossroads", "params": {"spawn": Vector2(470.0, 660.0), "facing": Vector2.UP, "hatched_state": true, "start_bull_caper": true, "force_hd2d": true}}
		"book2_caper_bruges_moonshine":
			unlock_post_sanctuary.call(true, true)
			GameState.reset_book2_state(true)
			GameState.gold_dragon_name = "Aurelius"
			GameState.trigger_post_leuven_flip()
			GameState.active_companion_stage = 1
			GameState.player_coins = 65
			GameState.hd2d_mode_enabled = true
			GameState.world_clock.reset(20.5, 0, true)
			return {"region": "bruges_city", "params": {"spawn": Vector2(1410.0, 1920.0), "facing": Vector2.UP, "skip_intro": true, "hatched_state": true, "start_moonshine_caper": true, "force_hd2d": true}}
	return {}
