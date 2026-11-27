class_name BurnoutDialogueData
extends RefCounted

## Satirical "Burnout / Intrusive Thought" dialogue choices (Book I -> Leuven),
## the canonical Post-Leuven Snap monologue, Anna's angry Kestrel mail, and
## Brabant Farmstead open-world fast travel options.


static func get_port_vos_choices() -> Array:
	return [
		{
			"label": "Obliged, Master Vos.",
			"burnout": 0,
			"reply": [
				{"speaker": GameState.player_name, "portrait": "portrait_boy_neutral.png", "text": "Obliged, Master Vos."}
			],
		},
		{
			"label": "[Burnout] Three coppers for breaking my spine? Living the dream.",
			"burnout": 15,
			"reply": [
				{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "Three whole coppers for hauling a wet salt-herring crate half a mile? Living the Flemish dream, Master Vos."},
				{"speaker": "Quartermaster Vos", "portrait": "portrait_quartermaster.png", "text": "Mouthy little wharf-rat, aren't you? Go whine to your sister at the Ropewalk."}
			],
		},
	]


static func get_port_clara_choices() -> Array:
	return [
		{
			"label": "On my way—I'll grab Pieter's loaf.",
			"burnout": 0,
			"reply": [],
		},
		{
			"label": "[Burnout] I just unloaded a whole cog and now I'm on bakery duty too?",
			"burnout": 15,
			"reply": [
				{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "I just unloaded half a merchant ship and now I'm fetching bread too? Nobody ever carries their own groceries in this port."},
				{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "Cry me a canal, little brother. Fetch the loaf before Pieter locks his oven."}
			],
		},
	]


static func get_sanctuary_hendrick_choices() -> Array:
	return [
		{
			"label": "Fine. Point me at the hide rack.",
			"burnout": 0,
			"reply": [],
		},
		{
			"label": "[Burnout] You literally kidnapped me off a wharf and now you're assigning chores?",
			"burnout": 20,
			"reply": [
				{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "Wait—you lot blindfolded me off a street in Bruges and now I owe you unpaid leather-curing labor?"},
				{"speaker": "Saddler Hendrick", "portrait": "portrait_hendrick.png", "text": "Aye, and you'll muck the sheepfold if you keep flapping your gums, boy. South store-crates. Move."}
			],
		},
	]


static func get_sanctuary_anna_choices() -> Array:
	return [
		{
			"label": "Alright. Teach me to ride out with the scouts.",
			"burnout": 0,
			"reply": [],
		},
		{
			"label": "[Burnout] Unpaid dragon-babysitting for five years and still zero word on Clara?",
			"burnout": 20,
			"reply": [
				{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "So let me get this straight—I mend your harnesses, scrape sea-salt off your dragons, and nobody actually knows where Clara is?"},
				{"speaker": "Captain Anna", "portrait": "portrait_anna.png", "text": "Mind your tone, %s. The Church moves fast, and we survive by discipline." % GameState.player_name}
			],
		},
	]


static func get_louvain_mason_choices() -> Array:
	return [
		{
			"label": "I'll haul the quarry stone up from Vismarkt Quay.",
			"burnout": 0,
			"reply": [],
		},
		{
			"label": "[Burnout] Why am I hauling three tons of limestone because you have beef with Brussels?",
			"burnout": 20,
			"reply": [
				{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "Wait—I'm dodging Church Catchpoles and risking my neck hauling limestone because you're in a petty height contest with Brussels?"},
				{"speaker": "Master Mason Matthijs", "portrait": "portrait_uncle.png", "text": "It is not petty, lad—it is civic pride! Now haul that ashlar before Brussels finishes their scaffolding!"}
			],
		},
	]


static func get_post_leuven_snap_lines(on_go_farm: Callable, on_stay_here: Callable) -> Array:
	return [
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "The road south is jarred wide open! Old Heverlee awaits, then Namur's iron foundries, then a whole blood-ritual Devildragon war—",
		},
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(true),
			"text": "Wait... hold on. Stop everything. Why the fuck should I care?",
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "...Excuse me?",
		},
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(true),
			"text": "For five years it's been 'unload that cog, haul that leather, fetch that limestone, read 1422 Latin tax decrees in a skeleton basement.' Fuck it g, fuck all this finding my parents bullshit, I'm too lazy for that shiz.",
		},
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(false),
			"text": "I'm just going to live on a farm with my dragon g.",
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Honestly? Best idea you've had all week. That ruined water-mill back in Brabant Fens is rent-free, nobody asks us to save Flanders, and we can steal cows whenever we want.",
			"choices": [
				{
					"label": "Head to Brabant Fens and claim our Water-Mill Farmstead!",
					"burnout": 0,
					"callback": on_go_farm,
					"reply": [],
				},
				{
					"label": "Stay in Louvain & cause chaos first (Open-World Travel unlocked!)",
					"burnout": 0,
					"callback": on_stay_here,
					"reply": [],
				},
			],
		},
	]


static func get_anna_kestrel_dispatch(idx: int) -> Dictionary:
	var dispatches := [
		{
			"title": "Kestrel Dispatch #1 — URGENT (READ THIS!!)",
			"body": "\"%s,\n\nKestrel just flew back from Brabant smelling like roasted turnips and cheap ale. Why does your reply only say 'moved to a mill, quit the war, don't wait up'?!\n\nThe High Inquisitor is shipping dragon blood up the Meuse and my top forward harness-man is squabbling with Brussels aldermen over cabbages. Get back on duty IMMEDIATELY.\"" % GameState.player_name,
			"seal": "Captain Anna — Brotherhood Sanctuary (Furious)",
		},
		{
			"title": "Kestrel Dispatch #2 — ABOUT THOSE COWS",
			"body": "\"%s,\n\nExplain to me why the Bailiff of Louvain sent an arrest warrant describing an obsidian-and-gold wyrmling airlifting a bishop's prize dairy cow over the city wall at midnight.\n\nYou are supposed to be HIDING the Golden Heir of Prophecy, not starting an illegal Brabant cheese cartel!\"" % GameState.player_name,
			"seal": "Captain Anna — Disappointed Beyond Words",
		},
		{
			"title": "Kestrel Dispatch #3 — STOP SENDING RECEIPTS",
			"body": "\"%s,\n\nWhen I sent Kestrel to check if Inquisitors ambushed your fen farm, she flew home carrying an invoice for forty barrels of untaxed fen-moonshine.\n\nIf the Church marches onto your turnip patch looking for that relic, don't expect Virelai to bail out your porch chairs.\"" % GameState.player_name,
			"seal": "Captain Anna — Still Waiting on the Prophecy",
		},
	]
	return dispatches[posmod(idx, dispatches.size())]


static func get_farm_travel_choices(director: Node) -> Array:
	return [
		{
			"label": "Louvain (Markets, Catacombs & Chaos)",
			"callback": func():
				if director != null:
					director.load_region("louvain", {"spawn": Vector2(226, 1040), "facing": Vector2.RIGHT, "hatched_state": true}),
			"reply": [],
		},
		{
			"label": "Old Heverlee Woods (Shrine & Inquisitor Scouts)",
			"callback": func():
				if director != null:
					director.load_region("old_heverlee", {"spawn": Vector2(1100, 128), "facing": Vector2.DOWN, "hatched_state": true}),
			"reply": [],
		},
		{
			"label": "Walled City of Bruges (Canals, Barges & Markets)",
			"callback": func():
				if director != null:
					director.load_region("bruges_city", {"spawn": Vector2(1440, 1960), "facing": Vector2.UP, "skip_intro": true, "hatched_state": true}),
			"reply": [],
		},
		{
			"label": "Stay at the Brabant Mill Farmstead",
			"reply": [],
		},
	]
