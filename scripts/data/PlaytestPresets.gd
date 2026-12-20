class_name PlaytestPresets
extends RefCounted

## Single source of truth for the [F1] Playtest Jump Menu (Full-3D Main Game).

const CHAPTERS: Array = [
	{
		"id": "heverlee",
		"row": 0,
		"tab_label": "Heverlee Valley",
		"title": "Heverlee Mill-Crossroads — Full-3D Main Slice",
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
	return "heverlee"


static func get_active_preset_id() -> String:
	return "heverlee_square"
