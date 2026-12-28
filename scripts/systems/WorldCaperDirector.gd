class_name WorldCaperDirector
extends RefCounted

## Canonical Open-World Main Story & Optional Side-Caper Director.
## Drives seamless medieval GTA6 + Zelda-puzzle multi-approach capers across
## Brabant Fens, Meuse Crossroads, and Walled City of Bruges without artificial
## mission-failed resets or keybind spoilers inside dialogue.

const FarmLivestockHoardHelperScript := preload("res://scripts/systems/FarmLivestockHoardHelper.gd")

const CAPER_COPPER_BOILER := "copper_boiler_heist"
const CAPER_PRIZE_BULL := "prize_bull_heist"
const CAPER_BRUGES_MOONSHINE := "bruges_moonshine_smuggle"
const CAPER_TITHE_STILL := "ch1_tithe_still"
const CAPER_WINDMILL_RIG := "ch1_windmill_rig"
const CAPER_DYMPHNA_STONES := "ch1_dymphna_stones"
const CAPER_LEIE_TOLL := "ch2_leie_toll"
const CAPER_BRUGES_CHARTER := "ch2_bruges_charter"
const CAPER_GRAVENSTEEN_FINALE := "ch2_finale_gravensteen"

const STAGE_AVAILABLE := 0
const STAGE_STARTED := 1
const STAGE_UNBOLTED := 2
const STAGE_HAULING := 3
const STAGE_COMPLETE := 100

const CAPERS: Array[Dictionary] = [
	{
		"id": CAPER_COPPER_BOILER,
		"kind": "main",
		"seal_code": "I",
		"title": "The Copper Boiler & Blood-Barge Heist",
		"short_title": "Copper Boiler Heist",
		"region_id": "brabant_fens",
		"realm_node_id": "brabant_fens",
		"realm_pin_offset": Vector2(0.025, -0.028),
		"world_mode0_pos": Vector2(-1000.0, -1000.0),
		"location_label": "Brabant Reed-Fens — East Weir Barge Dock",
		"reward_gold": 35,
		"reward_hoard": 25,
		"reward_item": "Inquisitor's Sacred Blood Reliquary",
		"unlock_label": "Unlocks Dragon-Fired Copper Boiler Still",
		"stage_notes": {
			0: "Anna's furious Kestrel courier landed at the Brabant Mill porch: an Inquisitor Blood-Barge moored at the east fen weir carries a gleaming copper boiler.",
			1: "Inquisitor catchpoles guard the east fen weir dock. Ground their barge at the sluice winch, slip small scales under the culvert grate, or ignite the pitch barrels for pure mayhem.",
			2: "The brass boiler clamp is sprung! Haul, rope-tow, or airlift the gilded Copper Boiler Crate back west to the Brabant Mill yard.",
			3: "The Copper Boiler Crate rests in the mill yard — crack the crate open to claim your distillery centerpiece.",
			100: "Complete — the stolen boiler crate hid the Inquisitor's Sacred Blood Reliquary! Anna's next Kestrel letter is smoking at the edges.",
		},
	},
	{
		"id": CAPER_PRIZE_BULL,
		"kind": "side",
		"seal_code": "B",
		"title": "Lord Van Dalen's Prize Bull",
		"short_title": "Prize Bull Heist",
		"region_id": "meuse_crossroads",
		"realm_node_id": "hesbaye_uplands",
		"realm_pin_offset": Vector2(0.025, -0.028),
		"world_mode0_pos": Vector2(-1000.0, -1000.0),
		"location_label": "Meuse Crossroads — Van Dalen Dairy Pasture",
		"reward_gold": 25,
		"reward_hoard": 10,
		"reward_item": "Van Dalen's Brass Cowbell",
		"unlock_label": "Adds Prize Bull & Unlocks Slacker Brewery Hand",
		"stage_notes": {
			0: "Tavern gossip at The Gilded Boar claims Lord Van Dalen's champion Flemish Bull grazes behind an iron paddock latch east of the Meuse Stone Toll-Bridge.",
			1: "Release the east pasture paddock latch — yank the bolt with hemp rope, distract the watchmen with fire or a tavern brawl, or swoop straight from above.",
			2: "The paddock latch is open! Rope-tow, carry, or airlift Lord Van Dalen's Prize Bull west across the Meuse Stone Toll-Bridge to claim him for Brabant.",
			100: "Complete — Lord Van Dalen's champion bull now grazes rent-free in the Brabant pasture, and toll-men still argue over who left the gate open.",
		},
	},
	{
		"id": CAPER_BRUGES_MOONSHINE,
		"kind": "side",
		"seal_code": "M",
		"title": "Bruges Canal Moonshine Run",
		"short_title": "Bruges Moonshine Run",
		"region_id": "bruges_city",
		"realm_node_id": "bruges_city",
		"realm_pin_offset": Vector2(-0.024, -0.028),
		"world_mode0_pos": Vector2(214.0, 174.0),
		"location_label": "Walled City of Bruges — South Gate to Kraanrei Quay",
		"reward_gold": 40,
		"reward_hoard": 15,
		"reward_item": "Bruges Smuggler's Wax Pass",
		"unlock_label": "Unlocks Automated Bruges Smuggling Route",
		"stage_notes": {
			0: "An untaxed cask of Brabant Fen-Moonshine waits inside Bruges's South Port Gate. Fence Pieter 'Leaky-Keel' pays heavy silver at the West Kraanrei Tavern Quay.",
			1: "Slip the Fen-Moonshine Cask past Bruges's watchmen and canal bridges: creep by night, ride a canal barge, zip the watergate winch, or spark a market distraction.",
			100: "Complete: Fence Pieter poured out forty groats and stamped a Bruges wax pass for regular moonshine barges.",
		},
	},
	{
		"id": CAPER_TITHE_STILL,
		"kind": "main",
		"seal_code": "T",
		"title": "The Heverlee Tithe-Cart",
		"short_title": "Heverlee Tithe-Cart",
		"region_id": "heverlee_valley",
		"realm_node_id": "old_heverlee",
		"realm_pin_offset": Vector2(-0.018, -0.032),
		"world_mode0_pos": Vector2(-1000.0, -1000.0),
		"location_label": "Heverlee Valley — South Canal Lock Tithe-Camp",
		"reward_gold": 30,
		"reward_hoard": 40,
		"reward_item": "Bartel's Cold-Salt Phial",
		"unlock_label": "Feeds Chapter 1 Finale & Distillery Parts",
		"stage_notes": {
			0: "Bailiff Vermeer's decree outside The Golden Goose brags about a confiscated copper still parked at the South Canal Lock.",
			1: "Liberate the copper still from the Tithe-Wagon by rope, keg blast, or dragon airlift.",
			100: "Complete: the still crate held Legate Boudewijn's requisition and a cold iron-salt phial that set your dragon's crest on edge.",
		},
	},
	{
		"id": CAPER_DYMPHNA_STONES,
		"kind": "main",
		"seal_code": "D",
		"title": "Saints & Ash-Marks",
		"short_title": "St. Dymphna's Shrine",
		"region_id": "brabant_fens",
		"realm_node_id": "brabant_fens",
		"realm_pin_offset": Vector2(0.032, 0.022),
		"world_mode0_pos": Vector2(-1000.0, -1000.0),
		"location_label": "Brabant Fens — SE St. Dymphna's Ridge",
		"reward_gold": 20,
		"reward_hoard": 45,
		"reward_item": "Ash-Herald Charcoal Sketch",
		"unlock_label": "Reveals Master Bartel's First Clue",
		"stage_notes": {
			0: "Parish notices warn shepherds off St. Dymphna's Ridge, and Anna's Kestrel letter mentions dry beeswax cached by the shrine.",
			100: "Complete: the pre-Church lintel depicts an inhuman Ash-Herald feeding dragon hearts into a pit.",
		},
	},
	{
		"id": CAPER_LEIE_TOLL,
		"kind": "main",
		"seal_code": "G",
		"title": "The Leie Toll-Chain & Silk Vault",
		"short_title": "Leie Toll-Chain",
		"region_id": "ghent_city",
		"realm_node_id": "ghent_city",
		"realm_pin_offset": Vector2(0.018, -0.022),
		"world_mode0_pos": Vector2(-1000.0, -1000.0),
		"location_label": "Grand City of Ghent — Sint-Michielsbrug & Gravensteen",
		"reward_gold": 50,
		"reward_hoard": 180,
		"reward_item": "Ghent Dragon-Eel Manifest",
		"unlock_label": "Reopens Ghent Smuggling & Unlocks Ch. 2 Finale",
		"stage_notes": {
			0: "Legate Boudewijn's iron toll-chain strangles your moonshine barges on the River Leie. Break the winch or crawl the Gravensteen culvert.",
			100: "Complete: the silk vault hid double-entry manifests billing sedated coastal wyrms as salted eel barrels bound for Namur.",
		},
	},
	{
		"id": CAPER_BRUGES_CHARTER,
		"kind": "main",
		"seal_code": "C",
		"title": "Homecoming at Kraanrei",
		"short_title": "Bruges Staple-Charter",
		"region_id": "port_of_bruges",
		"realm_node_id": "bruges_port",
		"realm_pin_offset": Vector2(0.016, 0.020),
		"world_mode0_pos": Vector2(-1000.0, -1000.0),
		"location_label": "Port of Bruges — Vos's Warehouse & Uncle Willem's Cottage",
		"reward_gold": 40,
		"reward_hoard": 60,
		"reward_item": "Bartel's Ropewalk Transfer Roll",
		"unlock_label": "Confirms Clara's Name on Bartel's Namur Ledger",
		"stage_notes": {
			0: "Return to Port of Bruges to nick Legate Boudewijn's Staple-Charter and check on Uncle Willem.",
			100: "Complete: pinned to the charter sits Master Bartel's transfer roll with Clara's name underlined twice in red wax.",
		},
	},
	{
		"id": CAPER_GRAVENSTEEN_FINALE,
		"kind": "main",
		"seal_code": "II",
		"title": "Chapter 2 Finale: The Gravensteen Ledger Job",
		"short_title": "Gravensteen Finale",
		"region_id": "ghent_city",
		"realm_node_id": "ghent_city",
		"realm_pin_offset": Vector2(-0.022, -0.024),
		"world_mode0_pos": Vector2(-1000.0, -1000.0),
		"location_label": "Grand City of Ghent — Gravensteen Subterranean Holding Grate",
		"reward_gold": 75,
		"reward_hoard": 140,
		"reward_item": "Bartel's Ghent Blood-Ledger",
		"unlock_label": "Unlocks Chapter 3 & Mid-Game Dragon Fracture",
		"stage_notes": {
			0: "Slip into Gravensteen Keep's lower grate to wipe your smuggling warrants and inspect Master Bartel's blood-ledger.",
			100: "Complete: witnessing a chained Ochre Gale-Wing drained beneath Gravensteen cracked the bond between you and your dragon.",
		},
	},
]


static func get_all_capers() -> Array[Dictionary]:
	return CAPERS


static func get_caper(caper_id: String) -> Dictionary:
	for c: Dictionary in CAPERS:
		if str(c["id"]) == caper_id:
			return c
	return {}


static func get_capers_for_region(region_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in CAPERS:
		if str(c["region_id"]) == region_id:
			out.append(c)
	return out


static func is_caper_visible_on_map(caper: Dictionary) -> bool:
	var cid := str(caper.get("id", ""))
	if cid.is_empty():
		return false
	if GameState.has_lead(cid):
		return true
	if GameState.post_leuven_flipped and cid in [CAPER_COPPER_BOILER, CAPER_PRIZE_BULL, CAPER_BRUGES_MOONSHINE]:
		return true
	return GameState.get_caper_stage(cid) > 0 or GameState.is_caper_complete(cid)


static func get_caper_status_tag(caper_id: String) -> String:
	if GameState.is_caper_complete(caper_id):
		return "COMPLETE"
	var st := GameState.get_caper_stage(caper_id)
	if st > 0:
		return "ACTIVE"
	return "AVAILABLE"


static func format_map_parchment_note(caper_id: String) -> String:
	var c := get_caper(caper_id)
	if c.is_empty():
		return ""
	var kind_lbl := "MAIN STORY CAPER" if str(c["kind"]) == "main" else "OPTIONAL SIDE CAPER"
	var status_lbl := get_caper_status_tag(caper_id)
	var st := GameState.get_caper_stage(caper_id)
	var notes: Dictionary = c.get("stage_notes", {})
	var body := str(notes.get(st, notes.get(0, "")))
	return "[%s • %s] %s (%s) — %s  [%s]" % [
		kind_lbl,
		status_lbl,
		str(c["title"]),
		str(c["location_label"]),
		body,
		str(c["unlock_label"]),
	]


static func get_anna_copper_boiler_dispatch(completed: bool) -> Dictionary:
	if completed:
		return {
			"title": "Kestrel Dispatch: What Did You Steal",
			"body": "%s,\n\nMy river scouts report Legate Boudewijn's weir barge ran aground last night, its catchpoles half-drowned and its copper boiler gone. Ten leagues downriver, a bailiff's clerk swears he saw a black-and-gold wyrm hauling brewery iron toward a ruined mill.\n\nIf you cracked the crimson reliquary wedged beneath that boiler, leave the wax stopper shut. Boudewijn is already pulling crossbows off the Ghent road, and stop tying Brotherhood harness knots onto stolen distillery pipe. Every saddler in Brabant knows my stitching." % GameState.player_name,
			"seal": "Captain Anna, Beyond Patience",
		}
	return {
		"title": "Kestrel Dispatch: Weir Barge",
		"body": "%s,\n\nQuit tinkering with turnip beds and read this twice. Legate Boudewijn moored an Inquisition blood-barge at your east fen weir last night, loaded with iron wing-cuffs, oil casks, and one confiscated Bruges copper still.\n\nKeep %s out of sight in daylight. Clear those catchpoles off the weir before they spot your mill smoke, whether you drain their sluice, slip under the dock planks, or scatter them into the reeds." % [GameState.player_name, GameState.gold_dragon_name],
		"seal": "Captain Anna, Sanctuary Cliffs",
	}


static func get_copper_boiler_start_dialogue() -> Array:
	return [
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(false),
			"text": "An Inquisition barge moored right at our east weir with a guild-grade Bruges copper boiler? That saves me two hundred groats.",
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Anna's parchment is practically smoking at the margins, and you fixed exclusively upon the copper plumbing. Very well. Let us inspect this weir.",
		},
	]


static func get_copper_boiler_approach_dialogue(approach: String) -> Array:
	match approach:
		"sluice":
			return [
				{
					"speaker": GameState.player_name,
					"portrait": GameState.get_boy_portrait(false),
					"text": "Weir sluice is wide open. Their flat-bottom barge just kissed the mudbank.",
				},
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "The boiler clamp snapped loose in the jolt. Haul that copper crate back to the mill before they plug the gate.",
				},
			]
		"culvert":
			return [
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "A dignified crawl beneath the timbers, and the brass lock-pin is sprung without a single guard looking down.",
				},
				{
					"speaker": GameState.player_name,
					"portrait": GameState.get_boy_portrait(false),
					"text": "Cleanest job in Brabant. Grab the boiler before they notice the deck is lighter.",
				},
			]
		_:
			return [
				{
					"speaker": GameState.player_name,
					"portrait": GameState.get_boy_portrait(false),
					"text": "So much for staying quiet. Those oil barrels blew the boiler clamp clean off its timbers.",
				},
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "Rather louder than I would have advised, yet effective. Seize the copper crate and retreat west to the mill.",
				},
			]


static func get_copper_boiler_twist_dialogue(approach: String) -> Array:
	var brag := "Not a dent on the copper coil. Draining their own weir never gets old."
	if approach == "culvert":
		brag = "Quiet as marsh fog. They won't miss the vat till dusk."
	elif approach == "chaos":
		brag = "Smells like scorched fen-oil and honest work."
	return [
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(false),
			"text": "%s Hold on. Why is a crimson-and-gold casket wedged inside the condenser?" % brag,
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Shut the lid at once, %s. That wax seals dragon blood mixed with kiln-ash and spoiled marrow. No human apothecary brews a stink like that." % GameState.player_name,
		},
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(true),
			"text": "Christ. I steal one copper still for Brabant spirits and Legate Boudewijn's whole blood racket crawls out of the crate. Keep the box away from the stove.",
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Anna will be furious once Kestrel smells that casket. Check the mill porch perch when you are braced for a lecture.",
		},
	]


static func get_prize_bull_dialogue(beat: String) -> Array:
	match beat:
		"hook":
			return [
				{
					"speaker": "Innkeeper Hendrick",
					"portrait": "portrait_hendrick.png",
					"text": "Lord Van Dalen's champion Flemish Bull is locked in the east dairy pasture—fattest prize beast between Louvain and Namur, guarded by toll-men who couldn't catch a cold.",
				},
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "Did he just say unguarded noble livestock? Crack that pasture latch and get that bull west over the stone toll-bridge—our Brabant pen needs a mascot.",
				},
			]
		"latch_open":
			return [
				{
					"speaker": GameState.player_name,
					"portrait": GameState.get_boy_portrait(false),
					"text": "Iron paddock latch is sprung! Come on, big guy—west across the Meuse stone bridge before Van Dalen's bailiff counts heads.",
				},
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "Tug him with rope, haul him on foot, or let me airlift him straight over the toll-captain's helmet!",
				},
			]
		"complete_airlift":
			return [
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "Special aerial delivery to Brabant! Did you see the toll-captain drop his halberd when a prize bull flew over his bridge?!",
				},
				{
					"speaker": GameState.player_name,
					"portrait": GameState.get_boy_portrait(false),
					"text": "Zero bridge toll paid, one champion bull in our pasture, and Van Dalen's brass cowbell for the hoard. Easiest payday all week.",
				},
			]
		_:
			return [
				{
					"speaker": GameState.player_name,
					"portrait": GameState.get_boy_portrait(false),
					"text": "Past the Meuse toll-bridge and onto the Old Heverlee highroad! Our Brabant herd just doubled in prestige.",
				},
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "Lord Van Dalen's bailiff is still shouting at an empty pasture. Lazy brewery hands across Brabant are going to beg to work for us now.",
				},
			]


static func get_moonshine_dialogue(beat: String) -> Array:
	match beat:
		"start":
			return [
				{
					"speaker": GameState.player_name,
					"portrait": GameState.get_boy_portrait(false),
					"text": "Untaxed Brabant Fen-Moonshine cask right inside Bruges's South Gate. Fence Pieter's waiting across the Kraanrei canal by the West Quay tavern.",
				},
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "City watch patrols the main bridge—so slip through at night, hop a canal barge, zip the watergate rope, or light a distract-fire. Just get that cask to Pieter!",
				},
			]
		"fence_waiting":
			return [
				{
					"speaker": "Fence Pieter 'Leaky-Keel'",
					"portrait": "portrait_shipmaster.png",
					"text": "Keep your voice down, lad—bring that untaxed Brabant Fen-Moonshine cask from the South Gate right here to my quay, and I'll count out forty silver groschen.",
				},
			]
		_:
			return [
				{
					"speaker": "Fence Pieter 'Leaky-Keel'",
					"portrait": "portrait_shipmaster.png",
					"text": "By St. Donatian's bells, you actually got Brabant moonshine past the toll-watch! Forty groschen, and take my stamped Bruges wax pass—my barges will run your brew every week.",
				},
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "Forty coins, a shiny wax pass for my hoard, and an automated Bruges smuggling line! Told you quitting prophecies pays better.",
				},
			]


static func award_caper_completion(caper_id: String, approach: String = "", add_livestock_kind: String = "") -> Dictionary:
	var c := get_caper(caper_id)
	if c.is_empty():
		return {}
	if not approach.is_empty():
		GameState.set_caper_flag(caper_id, "approach", approach)
	var newly_done := GameState.complete_caper(caper_id)
	if not newly_done:
		return {"already_complete": true}
	var gold := int(c.get("reward_gold", 0))
	var hoard := int(c.get("reward_hoard", 0))
	var item_name := str(c.get("reward_item", ""))
	if gold > 0:
		GameState.player_coins += gold
		GameState.farm_total_earned += gold
	if hoard > 0:
		GameState.add_hoard_value(hoard, item_name if not item_name.is_empty() else str(c["short_title"]))
	if not item_name.is_empty():
		GameState.add_item(item_name)
	if not add_livestock_kind.is_empty():
		FarmLivestockHoardHelperScript.add_livestock(add_livestock_kind, true)
	GameState.save_caper_state()
	GameState.emit_signal("state_updated")
	return {
		"already_complete": false,
		"gold": gold,
		"hoard": hoard,
		"item": item_name,
		"title": str(c.get("title", caper_id)),
		"unlock_label": str(c.get("unlock_label", "")),
	}
