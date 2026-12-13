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
			1: "Slip the Fen-Moonshine Cask past Bruges's watchmen and canal bridges — creep by night, ride a canal barge, zip the watergate winch, or spark a market distraction.",
			100: "Complete — Fence Pieter poured out forty groschen and stamped a Bruges wax pass for regular moonshine barges.",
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
	if GameState.post_leuven_flipped:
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
			"title": "Kestrel Dispatch — YOU STOLE WHAT?!",
			"body": "\"%s,\n\nI sent you three urgent dispatches about the High Inquisitor's Blood-Barge moored on the Brabant weir, and you ignored every single one until you heard it carried a COPPER STILL?!\n\nWorse—our riverside scouts report you cracked open the crate and accidentally walked off with the Inquisitor's Sacred Blood Reliquary! Do NOT use a priceless Church blood-vessel as a mash funnel. Keep it hidden at your mill until Virelai reaches Brabant—half the Inquisitors between Louvain and Namur will notice it missing by sundown!\"" % GameState.player_name,
			"seal": "Captain Anna — Beyond Furious (Brotherhood Sanctuary)",
		}
	return {
		"title": "Kestrel Dispatch — BLOOD-BARGE AT THE FEN WEIR!",
		"body": "\"%s,\n\nStop tinkering with turnip rows and read this twice. An Inquisitor Blood-Barge just dropped anchor beside your own east fen weir—loaded with iron cages, lamp-oil casks, and a confiscated Flemish copper boiler.\n\nWhy on earth did Kestrel fly back with a note from you asking what gauge copper pipe they use?! Clear those catchpoles off the Brabant weir before they spot your dragon—whether you drain the weir sluice, slip under their dock timbers, or scatter them into the reeds.\"" % GameState.player_name,
		"seal": "Captain Anna — Brotherhood Sanctuary (Exasperated)",
	}


static func get_copper_boiler_start_dialogue() -> Array:
	return [
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(false),
			"text": "Wait—an Inquisitor Blood-Barge parked right on our east fen weir with a genuine guild-grade copper boiler? That saves me two hundred groschen.",
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Anna's letter is practically on fire, and all you heard was free distillery plumbing. I like how you think—let's check the east weir.",
		},
	]


static func get_copper_boiler_approach_dialogue(approach: String) -> Array:
	match approach:
		"sluice":
			return [
				{
					"speaker": GameState.player_name,
					"portrait": GameState.get_boy_portrait(false),
					"text": "Weir sluice is wide open—their flat-bottom barge just kissed the mudbank. Watch those catchpoles scramble west across the bridge.",
				},
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "The boiler clamp popped loose in the jolt! Grab that copper crate and let's haul it home to the mill before they plug the weir.",
				},
			]
		"culvert":
			return [
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "Tiny scales win again—I slipped right under the dock planks and snapped the brass lock-pin without a single guard turning around.",
				},
				{
					"speaker": GameState.player_name,
					"portrait": GameState.get_boy_portrait(false),
					"text": "Cleanest job in Brabant. Now let's drag that copper boiler back to the mill yard while they're still staring at the reeds.",
				},
			]
		_:
			return [
				{
					"speaker": GameState.player_name,
					"portrait": GameState.get_boy_portrait(false),
					"text": "So much for quiet fen retirement—those oil barrels blew the boiler clamp clean off its timbers!",
				},
				{
					"speaker": GameState.gold_dragon_name,
					"portrait": GameState.get_hatchling_portrait(),
					"telepathic": true,
					"text": "Catchpoles are swimming with the eels! Grab the gilded copper crate and haul it back to our mill yard!",
				},
			]


static func get_copper_boiler_twist_dialogue(approach: String) -> Array:
	var brag := "Not even a scratch on the copper coil—draining their own weir never gets old."
	if approach == "culvert":
		brag = "Silent as marsh fog—they won't notice the still is gone till dusk."
	elif approach == "chaos":
		brag = "Smells like roasted fen-oil and victory. Best still in Brabant."
	return [
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(false),
			"text": "%s Hold on—why is there a velvet-wrapped gold casket wedged inside the copper condenser?" % brag,
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Whoa—that's an Inquisitor's Sacred Blood Reliquary! Smells like old dragon ash and bishop's gold. We just accidentally robbed the Church's grand conspiracy.",
		},
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(true),
			"text": "Unbelievable. I steal one copper still for honest turnip moonshine and the plot still crawls out of the crate. Toss the shiny junk on your hoard—I'm keeping the boiler.",
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Wait till Anna reads Kestrel's next report. Go check the mail perch whenever you want to hear her scream through parchment.",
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
