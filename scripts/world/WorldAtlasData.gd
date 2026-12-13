class_name WorldAtlasData
extends RefCounted

## Canonical Unified Open-World Spatial Atlas for Wings of the Brotherhood.
## Single source of truth for global 2D coordinates, canonical HD-2D 3D scale,
## 10 Tier-1 Overworld Streamed Cells, 5 Tier-2 Cutaway Interiors,
## 5 Tier-3 Scripted/Special Instances, and 9 Borderland Connectors (C1..C9).

const CANONICAL_PX_PER_M: float = 36.0
const GLOBAL_3D_ORIGIN_2D: Vector2 = Vector2(9835.0, 3906.0)
const OVERWORLD_BOUNDS: Rect2 = Rect2(0.0, 0.0, 19670.0, 7812.0)
const OVERWORLD_FLIGHT_BOUNDS: Rect2 = Rect2(-720.0, -720.0, 21110.0, 9252.0)

const TIER_OVERWORLD: int = 1
const TIER_INTERIOR: int = 2
const TIER_SPECIAL: int = 3

const OVERWORLD_REGION_ORDER: Array[String] = [
	"bruges_city",
	"bruges",
	"outskirts",
	"sanctuary",
	"wilds",
	"ghent_city",
	"brabant_fens",
	"louvain",
	"old_heverlee",
	"meuse_crossroads",
]

const OVERWORLD_REGIONS: Dictionary = {
	"bruges_city": {
		"id": "bruges_city",
		"display_name": "Walled City of Bruges",
		"tier": TIER_OVERWORLD,
		"size": Vector2(2880.0, 2160.0),
		"origin": Vector2(0.0, 0.0),
		"px_per_m": 36.0,
		"base_elevation_m": 0.4,
		"local_origin_2d": Vector2(1440.0, 1080.0),
		"default_local_spawn": Vector2(1440.0, 1960.0),
		"banner_sub": "Grote Markt & Reien Canals",
		"ambience_key": "city",
	},
	"bruges": {
		"id": "bruges",
		"display_name": "Port of Bruges",
		"tier": TIER_OVERWORLD,
		"size": Vector2(1600.0, 1040.0),
		"origin": Vector2(720.0, 2520.0),
		"px_per_m": 36.0,
		"base_elevation_m": 0.0,
		"local_origin_2d": Vector2(800.0, 520.0),
		"default_local_spawn": Vector2(720.0, 120.0),
		"banner_sub": "Zwin Quays & Ropewalk Guild",
		"ambience_key": "harbor",
	},
	"outskirts": {
		"id": "outskirts",
		"display_name": "Bruges Coastal Outskirts",
		"tier": TIER_OVERWORLD,
		"size": Vector2(2400.0, 1140.0),
		"origin": Vector2(2880.0, 744.0),
		"px_per_m": 36.0,
		"base_elevation_m": 0.4,
		"local_origin_2d": Vector2(1200.0, 570.0),
		"default_local_spawn": Vector2(108.0, 560.0),
		"banner_sub": "Zwin Causeway & Tollhouse",
		"ambience_key": "coast",
	},
	"sanctuary": {
		"id": "sanctuary",
		"display_name": "Brotherhood Sanctuary",
		"tier": TIER_OVERWORLD,
		"size": Vector2(1800.0, 1140.0),
		"origin": Vector2(5280.0, 744.0),
		"px_per_m": 36.0,
		"base_elevation_m": 2.8,
		"local_origin_2d": Vector2(900.0, 570.0),
		"default_local_spawn": Vector2(235.0, 515.0),
		"banner_sub": "Limestone Cliff Aviary",
		"ambience_key": "sanctuary",
	},
	"wilds": {
		"id": "wilds",
		"display_name": "Whispering Pines",
		"tier": TIER_OVERWORLD,
		"size": Vector2(2880.0, 2160.0),
		"origin": Vector2(7920.0, 0.0),
		"px_per_m": 36.0,
		"base_elevation_m": 4.2,
		"local_origin_2d": Vector2(1440.0, 1080.0),
		"default_local_spawn": Vector2(270.0, 1890.0),
		"banner_sub": "Frost Gorge & Obsidian Hollow",
		"ambience_key": "forest",
	},
	"ghent_city": {
		"id": "ghent_city",
		"display_name": "Grand Metropolis of Ghent",
		"tier": TIER_OVERWORLD,
		"size": Vector2(5760.0, 4320.0),
		"origin": Vector2(5040.0, 2880.0),
		"px_per_m": 36.0,
		"base_elevation_m": 0.8,
		"local_origin_2d": Vector2(2880.0, 2160.0),
		"default_local_spawn": Vector2(2860.0, 1568.0),
		"banner_sub": "Korenlei, Three Towers & Gravensteen",
		"ambience_key": "city",
	},
	"brabant_fens": {
		"id": "brabant_fens",
		"display_name": "Brabant Reed-Fens",
		"tier": TIER_OVERWORLD,
		"size": Vector2(2160.0, 1440.0),
		"origin": Vector2(11520.0, 3750.0),
		"px_per_m": 36.0,
		"base_elevation_m": 0.0,
		"local_origin_2d": Vector2.ZERO,
		"default_local_spawn": Vector2(924.0, 706.0),
		"banner_sub": "Water-Mill Farmstead & Dijle Dikes",
		"ambience_key": "fens",
	},
	"louvain": {
		"id": "louvain",
		"display_name": "Louvain",
		"tier": TIER_OVERWORLD,
		"size": Vector2(2100.0, 2100.0),
		"origin": Vector2(14400.0, 3420.0),
		"px_per_m": 36.0,
		"base_elevation_m": 1.4,
		"local_origin_2d": Vector2(1050.0, 1050.0),
		"default_local_spawn": Vector2(226.0, 1040.0),
		"banner_sub": "Dijle Cloth-Quarter & Grote Markt",
		"ambience_key": "city",
	},
	"old_heverlee": {
		"id": "old_heverlee",
		"display_name": "Old Heverlee Woods",
		"tier": TIER_OVERWORLD,
		"size": Vector2(2200.0, 1500.0),
		"origin": Vector2(14350.0, 5880.0),
		"px_per_m": 36.0,
		"base_elevation_m": 2.8,
		"local_origin_2d": Vector2(1100.0, 750.0),
		"default_local_spawn": Vector2(1100.0, 128.0),
		"banner_sub": "Zoet Water Creek & Hunters' Hollow",
		"ambience_key": "forest",
	},
	"meuse_crossroads": {
		"id": "meuse_crossroads",
		"display_name": "Meuse Crossroads",
		"tier": TIER_OVERWORLD,
		"size": Vector2(2400.0, 1600.0),
		"origin": Vector2(17270.0, 6212.0),
		"px_per_m": 36.0,
		"base_elevation_m": 4.2,
		"local_origin_2d": Vector2(1200.0, 800.0),
		"default_local_spawn": Vector2(470.0, 740.0),
		"banner_sub": "Gilded Boar Inn & Stone Toll-Bridge",
		"ambience_key": "highroad",
	},
}

const INTERIOR_REGIONS: Dictionary = {
	"house": {
		"id": "house",
		"display_name": "Uncle Willem's Cottage",
		"tier": TIER_INTERIOR,
		"size": Vector2(990.0, 605.0),
		"anchor_region": "bruges",
		"anchor_local_pos": Vector2(1310.0, 902.0),
		"banner_sub": "Portside Hearth",
	},
	"hearth": {
		"id": "hearth",
		"display_name": "Frontier Watchtower Hearth",
		"tier": TIER_INTERIOR,
		"size": Vector2(1280.0, 720.0),
		"anchor_region": "wilds",
		"anchor_local_pos": Vector2(2620.0, 255.0),
		"banner_sub": "Brotherhood Border Outpost",
	},
	"louvain_catacombs": {
		"id": "louvain_catacombs",
		"display_name": "Louvain Cathedral & Catacombs",
		"tier": TIER_INTERIOR,
		"size": Vector2(2880.0, 900.0),
		"anchor_region": "louvain",
		"anchor_local_pos": Vector2(1410.0, 516.0),
		"banner_sub": "Nave, Crypt & Hidden Scriptorium",
	},
	"old_heverlee_shrine": {
		"id": "old_heverlee_shrine",
		"display_name": "First Golden Dragon Shrine",
		"tier": TIER_INTERIOR,
		"size": Vector2(1600.0, 960.0),
		"anchor_region": "old_heverlee",
		"anchor_local_pos": Vector2(1140.0, 1166.0),
		"alt_anchor_local_pos": Vector2(1690.0, 1110.0),
		"banner_sub": "Subterranean Relic Vault",
	},
	"ghent_interiors": {
		"id": "ghent_interiors",
		"display_name": "Ghent — Notable Interior",
		"tier": TIER_INTERIOR,
		"size": Vector2(3840.0, 1440.0),
		"anchor_region": "ghent_city",
		"anchor_local_pos": Vector2(2952.0, 662.0),
		"banner_sub": "Cutaway Landmark Wing",
	},
}

const SPECIAL_REGIONS: Dictionary = {
	"flight": {
		"id": "flight",
		"display_name": "Virelai Aerial Sortie",
		"tier": TIER_SPECIAL,
		"size": Vector2(2400.0, 1600.0),
		"banner_sub": "Flemish Coast Skies",
	},
	"anna_ch1_sanctuary": {
		"id": "anna_ch1_sanctuary",
		"display_name": "Sanctuary — Anna's Council",
		"tier": TIER_SPECIAL,
		"size": Vector2(1280.0, 820.0),
		"banner_sub": "Brotherhood War Table",
	},
	"anna_ch1_raid": {
		"id": "anna_ch1_raid",
		"display_name": "Blood-Barge Convoy Raid",
		"tier": TIER_SPECIAL,
		"size": Vector2(2400.0, 1600.0),
		"banner_sub": "Twilight River Gorge",
	},
	"custom_dungeon": {
		"id": "custom_dungeon",
		"display_name": "Custom Studio Dungeon",
		"tier": TIER_SPECIAL,
		"size": Vector2(1600.0, 960.0),
		"banner_sub": "Creator Studio Sandbox",
	},
	"rage_proving_grounds": {
		"id": "rage_proving_grounds",
		"display_name": "RAGE Proving Grounds",
		"tier": TIER_SPECIAL,
		"size": Vector2(1920.0, 1280.0),
		"banner_sub": "C++20 Physics & Destruction Arena",
	},
}

## 9 Borderland Connector Corridors (C1..C9) filling all overland seams and non-rectangular gaps.
const BORDERLAND_CONNECTORS: Array[Dictionary] = [
	{
		"id": "C1",
		"name": "Bruges South Moat Causeway",
		"rect": Rect2(720.0, 2160.0, 1600.0, 360.0),
		"biome": "moat_canal",
		"roads": [
			Rect2(1392.0, 2160.0, 96.0, 360.0),
			Rect2(2186.0, 2340.0, 134.0, 180.0),
		],
		"water_rects": [
			Rect2(720.0, 2236.0, 672.0, 160.0),
			Rect2(1488.0, 2236.0, 698.0, 160.0),
			Rect2(720.0, 2396.0, 204.0, 124.0),
			Rect2(920.0, 2160.0, 96.0, 76.0),
		],
		"bridge_rects": [
			Rect2(1386.0, 2220.0, 108.0, 192.0),
			Rect2(2180.0, 2220.0, 146.0, 192.0),
		],
		"story_gate": "",
	},
	{
		"id": "C2",
		"name": "Bruges SE Moat Towpath",
		"rect": Rect2(2320.0, 1884.0, 1440.0, 1676.0),
		"biome": "coastal_meadow",
		"roads": [
			Rect2(2320.0, 2396.0, 990.0, 112.0),
			Rect2(3200.0, 1884.0, 120.0, 568.0),
			Rect2(3200.0, 2452.0, 120.0, 1108.0),
		],
		"water_rects": [
			Rect2(2320.0, 2236.0, 780.0, 160.0),
			Rect2(2920.0, 2516.0, 180.0, 1044.0),
		],
		"bridge_rects": [
			Rect2(2900.0, 2384.0, 220.0, 136.0),
		],
		"story_gate": "",
	},
	{
		"id": "C3",
		"name": "Bruges–Ghent Canal Causeway",
		"rect": Rect2(2320.0, 3560.0, 2720.0, 1440.0),
		"biome": "canal_dike",
		"roads": [
			Rect2(3200.0, 3560.0, 120.0, 896.0),
			Rect2(3200.0, 4340.0, 1840.0, 120.0),
		],
		"water_rects": [
			Rect2(2920.0, 3560.0, 180.0, 732.0),
			Rect2(2920.0, 4132.0, 2120.0, 160.0),
		],
		"bridge_rects": [
			Rect2(3196.0, 4120.0, 128.0, 184.0),
		],
		"story_gate": "book1_ghent_toll_chain",
	},
	{
		"id": "C4",
		"name": "Sanctuary–Pines Gorge Trail",
		"rect": Rect2(7080.0, 744.0, 840.0, 1140.0),
		"biome": "pine_gorge",
		"roads": [
			Rect2(7080.0, 1204.0, 840.0, 120.0),
		],
		"water_rects": [],
		"bridge_rects": [],
		"story_gate": "",
	},
	{
		"id": "C5",
		"name": "North Ghent Forest & Pines Spur",
		"rect": Rect2(5040.0, 1884.0, 5760.0, 996.0),
		"biome": "pine_woods",
		"roads": [
			Rect2(9200.0, 2160.0, 120.0, 720.0),
			Rect2(9200.0, 2400.0, 1600.0, 112.0),
		],
		"water_rects": [],
		"bridge_rects": [],
		"story_gate": "",
	},
	{
		"id": "C6",
		"name": "Scheldt–Dijle Marsh Causeway",
		"rect": Rect2(10800.0, 3750.0, 720.0, 1440.0),
		"biome": "reed_fens",
		"roads": [
			Rect2(10800.0, 4400.0, 720.0, 120.0),
		],
		"water_rects": [
			Rect2(10800.0, 3750.0, 720.0, 320.0),
			Rect2(10800.0, 4760.0, 720.0, 430.0),
		],
		"bridge_rects": [
			Rect2(11060.0, 4388.0, 200.0, 144.0),
		],
		"story_gate": "",
	},
	{
		"id": "C7",
		"name": "Dijle Approach Dike Bridge",
		"rect": Rect2(13680.0, 3420.0, 720.0, 2100.0),
		"biome": "river_dike",
		"roads": [
			Rect2(13680.0, 4406.0, 720.0, 108.0),
		],
		"water_rects": [
			Rect2(13960.0, 3420.0, 160.0, 976.0),
			Rect2(13960.0, 4524.0, 160.0, 996.0),
		],
		"bridge_rects": [
			Rect2(13940.0, 4392.0, 200.0, 136.0),
		],
		"story_gate": "",
	},
	{
		"id": "C8",
		"name": "Naamsepoort Oak Trailhead",
		"rect": Rect2(14350.0, 5520.0, 2200.0, 360.0),
		"biome": "oak_woods",
		"roads": [
			Rect2(15400.0, 5520.0, 100.0, 360.0),
		],
		"water_rects": [],
		"bridge_rects": [],
		"story_gate": "",
	},
	{
		"id": "C9",
		"name": "Hesbaye Woodland Highroad",
		"rect": Rect2(16550.0, 5880.0, 720.0, 1932.0),
		"biome": "hesbaye_woods",
		"roads": [
			Rect2(16550.0, 6916.0, 720.0, 96.0),
		],
		"water_rects": [],
		"bridge_rects": [],
		"story_gate": "",
	},
]

## Canonical Borderland Landmarks, Crossroads Fingerposts, Wayside Shrines & Sightlines (C2..C9).
## Single source of truth for BorderlandConnectorLayer 3D vignettes, diegetic wayfinding arms,
## and future cartographic discovery / compass pins. All coordinates verified clear of roads,
## bridges, water_rects, waterfall gorges, and RiverTravelSystem navigable channels.
const BORDERLAND_LANDMARKS: Array[Dictionary] = [
	{
		"id": "c2_zwin_postmill",
		"name": "Zwin Meadow Post-Mill",
		"connector": "C2",
		"kind": "windmill",
		"pos": Vector2(3540.0, 2240.0),
		"yaw_deg": -28.0,
		"biome": "coastal_meadow",
	},
	{
		"id": "c2_sluice_lockhouse",
		"name": "Damme Sluice Lock-Cottage",
		"connector": "C2",
		"kind": "lockhouse",
		"pos": Vector2(2760.0, 2940.0),
		"yaw_deg": 90.0,
		"biome": "coastal_meadow",
	},
	{
		"id": "c2_crossroads_sign",
		"name": "Zwin Towpath Crossroads",
		"connector": "C2",
		"kind": "fingerpost",
		"pos": Vector2(3356.0, 2368.0),
		"biome": "coastal_meadow",
		"arms": [
			{"dir": Vector2.LEFT, "heraldry": "bruges"},
			{"dir": Vector2.UP, "heraldry": "outskirts"},
			{"dir": Vector2.DOWN, "heraldry": "ghent"},
		],
	},
	{
		"id": "c3_canal_tollhouse",
		"name": "Grand Canal Tollhouse",
		"connector": "C3",
		"kind": "tollhouse",
		"pos": Vector2(4066.0, 4564.0),
		"yaw_deg": 0.0,
		"biome": "canal_dike",
	},
	{
		"id": "c3_bend_sign",
		"name": "Bruges-Ghent Canal Fork",
		"connector": "C3",
		"kind": "fingerpost",
		"pos": Vector2(3356.0, 4496.0),
		"biome": "canal_dike",
		"arms": [
			{"dir": Vector2.UP, "heraldry": "bruges"},
			{"dir": Vector2.RIGHT, "heraldry": "ghent"},
		],
	},
	{
		"id": "c4_brotherhood_cairn",
		"name": "Brotherhood Cliff Signal-Cairn",
		"connector": "C4",
		"kind": "signal_cairn",
		"pos": Vector2(7320.0, 1096.0),
		"yaw_deg": 12.0,
		"biome": "pine_gorge",
	},
	{
		"id": "c4_gorge_sign",
		"name": "Sanctuary-Pines Gorge Post",
		"connector": "C4",
		"kind": "fingerpost",
		"pos": Vector2(7290.0, 1360.0),
		"biome": "pine_gorge",
		"arms": [
			{"dir": Vector2.LEFT, "heraldry": "sanctuary"},
			{"dir": Vector2.RIGHT, "heraldry": "wilds"},
		],
	},
	{
		"id": "c5_ruined_watchtower",
		"name": "North Ghent Ruined Watchtower",
		"connector": "C5",
		"kind": "ruined_tower",
		"pos": Vector2(7360.0, 2240.0),
		"yaw_deg": -15.0,
		"biome": "pine_woods",
	},
	{
		"id": "c5_woodcutter_camp",
		"name": "Pines Spur Woodcutter's Camp",
		"connector": "C5",
		"kind": "woodcutter_camp",
		"pos": Vector2(9520.0, 2248.0),
		"yaw_deg": 18.0,
		"biome": "pine_woods",
	},
	{
		"id": "c5_pines_sign",
		"name": "Whispering Pines Spur Fork",
		"connector": "C5",
		"kind": "fingerpost",
		"pos": Vector2(9156.0, 2556.0),
		"biome": "pine_woods",
		"arms": [
			{"dir": Vector2.UP, "heraldry": "wilds"},
			{"dir": Vector2.DOWN, "heraldry": "ghent"},
			{"dir": Vector2.RIGHT, "heraldry": "brabant"},
		],
	},
	{
		"id": "c6_fen_fisherman_jetty",
		"name": "Scheldt-Dijle Eel Weir & Stilt-Jetty",
		"connector": "C6",
		"kind": "fisherman_jetty",
		"pos": Vector2(11044.0, 4240.0),
		"yaw_deg": 0.0,
		"biome": "reed_fens",
	},
	{
		"id": "c6_marsh_sign",
		"name": "Brabantpoort Marsh Causeway Post",
		"connector": "C6",
		"kind": "fingerpost",
		"pos": Vector2(10960.0, 4564.0),
		"biome": "reed_fens",
		"arms": [
			{"dir": Vector2.LEFT, "heraldry": "ghent"},
			{"dir": Vector2.RIGHT, "heraldry": "brabant"},
		],
	},
	{
		"id": "c7_dijle_shrine",
		"name": "Dijle Dike Wayside Chapel",
		"connector": "C7",
		"kind": "wayside_shrine",
		"pos": Vector2(14200.0, 4296.0),
		"yaw_deg": 0.0,
		"biome": "river_dike",
	},
	{
		"id": "c7_dike_sign",
		"name": "Brusselsepoort Approach Post",
		"connector": "C7",
		"kind": "fingerpost",
		"pos": Vector2(13820.0, 4552.0),
		"biome": "river_dike",
		"arms": [
			{"dir": Vector2.LEFT, "heraldry": "brabant"},
			{"dir": Vector2.RIGHT, "heraldry": "louvain"},
		],
	},
	{
		"id": "c8_abbey_cross",
		"name": "Naamsepoort Abbey Boundary Cross",
		"connector": "C8",
		"kind": "abbey_cross",
		"pos": Vector2(15280.0, 5690.0),
		"yaw_deg": 0.0,
		"biome": "oak_woods",
	},
	{
		"id": "c8_trail_sign",
		"name": "Old Heverlee Trailhead Post",
		"connector": "C8",
		"kind": "fingerpost",
		"pos": Vector2(15556.0, 5696.0),
		"biome": "oak_woods",
		"arms": [
			{"dir": Vector2.UP, "heraldry": "louvain"},
			{"dir": Vector2.DOWN, "heraldry": "heverlee"},
		],
	},
	{
		"id": "c9_meuse_beacon",
		"name": "Hesbaye Frontier Watch-Beacon",
		"connector": "C9",
		"kind": "watch_beacon",
		"pos": Vector2(16720.0, 6784.0),
		"yaw_deg": 0.0,
		"biome": "hesbaye_woods",
	},
	{
		"id": "c9_highroad_sign",
		"name": "Meuse Highroad Crossroads Post",
		"connector": "C9",
		"kind": "fingerpost",
		"pos": Vector2(17120.0, 7058.0),
		"biome": "hesbaye_woods",
		"arms": [
			{"dir": Vector2.LEFT, "heraldry": "heverlee"},
			{"dir": Vector2.RIGHT, "heraldry": "meuse"},
		],
	},
]


static func is_overworld_region(rid: String) -> bool:
	return OVERWORLD_REGIONS.has(rid)


static func is_interior_region(rid: String) -> bool:
	return INTERIOR_REGIONS.has(rid)


static func get_region_meta(rid: String) -> Dictionary:
	if OVERWORLD_REGIONS.has(rid):
		return OVERWORLD_REGIONS[rid]
	if INTERIOR_REGIONS.has(rid):
		return INTERIOR_REGIONS[rid]
	if SPECIAL_REGIONS.has(rid):
		return SPECIAL_REGIONS[rid]
	return {}


static func get_overworld_region_ids() -> Array[String]:
	var out: Array[String] = []
	out.assign(OVERWORLD_REGION_ORDER)
	return out


static func get_region_offset(rid: String) -> Vector2:
	if OVERWORLD_REGIONS.has(rid):
		return Vector2(OVERWORLD_REGIONS[rid]["origin"])
	return Vector2.ZERO


static func get_region_rect(rid: String) -> Rect2:
	if OVERWORLD_REGIONS.has(rid):
		var meta: Dictionary = OVERWORLD_REGIONS[rid]
		return Rect2(Vector2(meta["origin"]), Vector2(meta["size"]))
	return Rect2()


static func get_default_local_spawn(rid: String) -> Vector2:
	if OVERWORLD_REGIONS.has(rid):
		return Vector2(OVERWORLD_REGIONS[rid]["default_local_spawn"])
	return Vector2(640.0, 360.0)


static func get_region_center_global(rid: String) -> Vector2:
	var r: Rect2 = get_region_rect(rid)
	return r.position + r.size * 0.5


static func local_to_global(rid: String, local_pos: Vector2) -> Vector2:
	return get_region_offset(rid) + local_pos


static func global_to_local(rid: String, global_pos: Vector2) -> Vector2:
	return global_pos - get_region_offset(rid)


static func get_region_at_global_pos(global_pos: Vector2) -> String:
	for rid: String in OVERWORLD_REGION_ORDER:
		var r: Rect2 = get_region_rect(rid)
		if r.has_point(global_pos):
			return rid
	return ""


static func get_nearest_overworld_region(global_pos: Vector2) -> String:
	var direct: String = get_region_at_global_pos(global_pos)
	if direct != "":
		return direct
	var best_rid: String = "bruges_city"
	var best_dist_sq: float = INF
	for rid: String in OVERWORLD_REGION_ORDER:
		var r: Rect2 = get_region_rect(rid)
		var clamped := Vector2(
			clampf(global_pos.x, r.position.x, r.end.x),
			clampf(global_pos.y, r.position.y, r.end.y)
		)
		var d_sq: float = global_pos.distance_squared_to(clamped)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_rid = rid
	return best_rid


static func global_2d_to_3d(global_p2d: Vector2, y_m: float = 0.0) -> Vector3:
	return Vector3(
		(global_p2d.x - GLOBAL_3D_ORIGIN_2D.x) / CANONICAL_PX_PER_M,
		y_m,
		(global_p2d.y - GLOBAL_3D_ORIGIN_2D.y) / CANONICAL_PX_PER_M
	)


static func global_3d_to_2d(p3d: Vector3) -> Vector2:
	return Vector2(
		p3d.x * CANONICAL_PX_PER_M + GLOBAL_3D_ORIGIN_2D.x,
		p3d.z * CANONICAL_PX_PER_M + GLOBAL_3D_ORIGIN_2D.y
	)


static func get_chunk_root_3d_pos(rid: String) -> Vector3:
	if not OVERWORLD_REGIONS.has(rid):
		return Vector3.ZERO
	var meta: Dictionary = OVERWORLD_REGIONS[rid]
	var anchor_2d: Vector2 = Vector2(meta["origin"]) + Vector2(meta["local_origin_2d"])
	var elev_y: float = float(meta.get("base_elevation_m", 0.0))
	return global_2d_to_3d(anchor_2d, elev_y)


static func get_chunk_scale_factor(rid: String) -> float:
	if not OVERWORLD_REGIONS.has(rid):
		return 1.0
	var meta: Dictionary = OVERWORLD_REGIONS[rid]
	return float(meta.get("px_per_m", CANONICAL_PX_PER_M)) / CANONICAL_PX_PER_M


static func get_interior_anchor_global(rid: String, params: Dictionary = {}) -> Vector2:
	if not INTERIOR_REGIONS.has(rid):
		return get_region_center_global(rid) if is_overworld_region(rid) else Vector2.ZERO
	var meta: Dictionary = INTERIOR_REGIONS[rid]
	var anchor_rid: String = str(meta.get("anchor_region", "bruges"))
	if params.has("return_spawn"):
		return local_to_global(anchor_rid, Vector2(params["return_spawn"]))
	if bool(params.get("use_alt_anchor", false)) and meta.has("alt_anchor_local_pos"):
		return local_to_global(anchor_rid, Vector2(meta["alt_anchor_local_pos"]))
	return local_to_global(anchor_rid, Vector2(meta.get("anchor_local_pos", Vector2.ZERO)))


static func get_regions_in_radius(global_pos: Vector2, radius_px: float) -> Array[String]:
	var out: Array[String] = []
	var rad_sq: float = radius_px * radius_px
	for rid: String in OVERWORLD_REGION_ORDER:
		var r: Rect2 = get_region_rect(rid)
		var clamped := Vector2(
			clampf(global_pos.x, r.position.x, r.end.x),
			clampf(global_pos.y, r.position.y, r.end.y)
		)
		if global_pos.distance_squared_to(clamped) <= rad_sq:
			out.append(rid)
	return out


static func get_connector_at_global_pos(global_pos: Vector2) -> Dictionary:
	for conn: Dictionary in BORDERLAND_CONNECTORS:
		if Rect2(conn["rect"]).has_point(global_pos):
			return conn
	return {}


static func get_borderland_landmarks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(BORDERLAND_LANDMARKS)
	return out


static func get_landmarks_for_connector(cid: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lm: Dictionary in BORDERLAND_LANDMARKS:
		if str(lm.get("connector", "")) == cid:
			out.append(lm)
	return out


static func get_nearest_landmark(global_pos: Vector2, max_dist_px: float = 420.0) -> Dictionary:
	var best: Dictionary = {}
	var best_d_sq: float = max_dist_px * max_dist_px
	for lm: Dictionary in BORDERLAND_LANDMARKS:
		var p: Vector2 = Vector2(lm["pos"])
		var d_sq: float = global_pos.distance_squared_to(p)
		if d_sq <= best_d_sq:
			best_d_sq = d_sq
			best = lm
	return best
