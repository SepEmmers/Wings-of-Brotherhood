class_name BurnoutDialogueData
extends RefCounted

## Grounded 15th-century Flemish burnout dialogue choices (Book I -> Louvain),
## the canonical Post-Louvain Snap (street-smart Boy + earnest, principled Golden Dragon),
## Captain Anna's Kestrel dispatches, and Ghent vault story beats.
## Voice DNA locked in docs/STORY_BIBLE.md (anti-slop, zero internet slang, zero em dashes).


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
			"label": "[Burnout] Three copper groats for breaking my back? Generous.",
			"burnout": 15,
			"reply": [
				{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "Three whole groats for hauling salt herring half the quay? Careful you don't bankrupt the guild, Master Vos."},
				{"speaker": "Quartermaster Vos", "portrait": "portrait_quartermaster.png", "text": "Sharp mouth for a twelve-year-old wharf-rat. Go whine to your sister at the Ropewalk."}
			],
		},
	]


static func get_port_clara_choices() -> Array:
	return [
		{
			"label": "On my way. I'll grab Pieter's loaf.",
			"burnout": 0,
			"reply": [],
		},
		{
			"label": "[Burnout] I just unloaded a merchant cog and now I'm fetching bread too?",
			"burnout": 15,
			"reply": [
				{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "I just hauled herring off a whole cog and now I'm running bakery errands? Does nobody in Bruges carry their own supper?"},
				{"speaker": "Clara", "portrait": "portrait_clara.png", "text": "Stop groaning, little brother. Fetch the loaf before Pieter banks his oven."}
			],
		},
	]


static func get_sanctuary_hendrick_choices() -> Array:
	return [
		{
			"label": "Fine. Show me the hide rack.",
			"burnout": 0,
			"reply": [],
		},
		{
			"label": "[Burnout] You dragged me off a Bruges wharf and now I owe you chores?",
			"burnout": 20,
			"reply": [
				{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "Wait. You lot blindfolded me off a street in Bruges and now I owe you unpaid leather-curing labor?"},
				{"speaker": "Saddler Hendrick", "portrait": "portrait_hendrick.png", "text": "Aye, and you'll muck the sheepfold if you keep flapping your jaw, boy. South store-crates. Move."}
			],
		},
	]


static func get_sanctuary_anna_choices() -> Array:
	return [
		{
			"label": "Alright. Teach me to ride with the scouts.",
			"burnout": 0,
			"reply": [],
		},
		{
			"label": "[Burnout] Five years scraping scales and still no word on Clara?",
			"burnout": 20,
			"reply": [
				{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "Five years I mend your harnesses and scrape sea-salt off your wyrms, and nobody here can tell me where Clara is?"},
				{"speaker": "Captain Anna", "portrait": "portrait_anna.png", "text": "Mind your tone, %s. The Church moves fast, and we stay alive by discipline." % GameState.player_name}
			],
		},
	]


static func get_louvain_mason_choices() -> Array:
	return [
		{
			"label": "I'll haul the quarry stone from Vismarkt Quay.",
			"burnout": 0,
			"reply": [],
		},
		{
			"label": "[Burnout] I'm hauling three tons of limestone over a spire feud with Brussels?",
			"burnout": 20,
			"reply": [
				{"speaker": GameState.player_name, "portrait": "portrait_boy_angry.png", "text": "I'm dodging Church catchpoles to crank limestone because you're in a pissing contest with Brussels over bell-tower height?"},
				{"speaker": "Master Mason Joost", "portrait": "portrait_uncle.png", "text": "Civic honor, lad! Now haul that ashlar before Brussels finishes their scaffolding!"}
			],
		},
	]


static func get_post_leuven_snap_lines(on_go_farm: Callable, on_stay_here: Callable) -> Array:
	return [
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "South of the abbey wall lies Old Heverlee, and beyond that the iron quarries of Namur. If we skip supper and walk through the night, we reach the treeline before dawn.",
		},
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(true),
			"text": "Stop. Shut up for one second.",
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "I was only calculating our marching pace.",
		},
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(true),
			"text": "For five years it's been haul that herring crate, scrape that hide, drag a forty-pound egg up a frozen ridge, crank limestone for a mason's feud with Brussels. Now dead priests want me marching to Namur on blistered feet?",
		},
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(false),
			"text": "To hell with all of it. I'm taking that ruined water-mill in the Brabant fens, patching the roof, and sitting on my arse for a year.",
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "A water-mill. With meadows, and cattle nearby? That sounds considerably more sensible than marching into a quarry on empty stomachs. One condition before we settle: I will not eat turnips.",
			"choices": [
				{
					"label": "Head back to Brabant Fens and claim the Water-Mill.",
					"burnout": 0,
					"callback": on_go_farm,
					"reply": [],
				},
				{
					"label": "Stay in Louvain a while longer first.",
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
			"title": "Kestrel Dispatch: Quit Playing Miller",
			"body": "%s,\n\nKestrel flew home smelling of turnip mash and damp straw. Your reply note reads: 'found a mill, quit the war, do not wait up.'\n\nLegate Boudewijn is shipping live dragon blood up the Meuse while my harness-man argues with Brussels masons and patches a leaking barn roof. Get back to work before his catchpoles find your chimney smoke." % GameState.player_name,
			"seal": "Captain Anna, Sanctuary Cliffs",
		},
		{
			"title": "Kestrel Dispatch: About Lord Van Dalen's Bull",
			"body": "%s,\n\nExplain why the Bailiff of Heverlee posted a warrant describing a black-and-gold wyrm towing a noble's prize Flemish bull across the bridge at dusk.\n\nYou are meant to conceal the Golden Heir of Prophecy, not run an unlicensed Brabant cattle ring. Keep %s off the open roads." % [GameState.player_name, GameState.gold_dragon_name],
			"seal": "Captain Anna, Losing Patience",
		},
		{
			"title": "Kestrel Dispatch: Stop Sending Brewery Tallies",
			"body": "%s,\n\nI sent Kestrel to make sure Boudewijn's crossbows had not burned your mill. She flew back carrying a chalk invoice for twelve casks of untaxed fen-spirit.\n\nWhen the Legate marches onto your mudbank looking for his stolen reliquary, do not expect Virelai to save your porch chair." % GameState.player_name,
			"seal": "Captain Anna, Sanctuary Cliffs",
		},
	]
	return dispatches[posmod(idx, dispatches.size())]


static func get_farm_travel_choices(director: Node) -> Array:
	return [
		{
			"label": "Grand Metropolis of Ghent (Korenlei & Gravensteen)",
			"callback": func():
				if director != null:
					director.load_region("ghent_city", {"spawn_id": "brabant_gate"}),
			"reply": [],
		},
		{
			"label": "Heverlee Mill-Crossroads (Market, Windmill & Church Hill)",
			"callback": func():
				if director != null:
					director.load_region("heverlee_valley", {"spawn_id": "west_gate"}),
			"reply": [],
		},
		{
			"label": "Port of Bruges (Zwin Quays & Uncle Willem's Cottage)",
			"callback": func():
				if director != null:
					director.load_region("port_of_bruges", {"spawn_id": "barge_landing"}),
			"reply": [],
		},
		{
			"label": "Stay at the Brabant Water-Mill",
			"reply": [],
		},
	]


static func get_ghent_kestrel_dispatch_lines() -> Array:
	return [
		{
			"speaker": "Captain Anna (Kestrel Letter)",
			"portrait": "portrait_anna.png",
			"text": "\"%s, stop peddling untaxed spirits and listen. Legate Boudewijn's men just seized the Gravensteen vault where the Council meant to lock that egg.\"" % GameState.player_name,
		},
		{
			"speaker": "Captain Anna (Kestrel Letter)",
			"portrait": "portrait_anna.png",
			"text": "\"Our scouts saw his gray-robed apothecary, Master Bartel, carry a blood-ledger inside. It lists every prisoner shipped east to Namur, Clara included. Do not walk past it.\"",
		},
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(true),
			"text": "I come into Ghent to break one river toll-chain so our moonshine barges move, and Boudewijn's whole circus is sitting right on top of the bridge.",
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "The very vault Saddler Hendrick wished to seal my egg inside? How remarkably impolite. Let us inspect this Gravensteen strongroom, read what they wrote about your sister, and see what gold lies unguarded.",
		},
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(false),
			"text": "One look at the ledger, wipe our smuggling warrants, and straight back to the mill before the barley sours.",
		},
	]


static func get_ghent_vault_discovery_lines() -> Array:
	return [
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(false),
			"text": "Found it. Master Bartel's Ghent blood-ledger. And tied into the red wax ribbon... Clara's Bruges Ropewalk brass tag.",
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "That wax smells of tarred hemp and cold kiln-ash. Read the entry aloud, %s." % GameState.player_name,
		},
		{
			"speaker": GameState.player_name,
			"portrait": GameState.get_boy_portrait(true),
			"text": "'Rig-master Clara, transferred under armed barge east along the Meuse to Namur Cliff-Citadel.'",
		},
		{
			"speaker": GameState.gold_dragon_name,
			"portrait": GameState.get_hatchling_portrait(),
			"telepathic": true,
			"text": "Then she is alive, and they hold her in an iron quarry. Pocket the ledger and her tag. We cannot leave her there.",
		},
	]
