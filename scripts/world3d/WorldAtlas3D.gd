class_name WorldAtlas3D
extends RefCounted

## Canonical Full-3D Kingdom World Atlas for Medieval Flanders, Brabant & Meuse Borderlands.
## Metric coordinate system: 1 unit = 1 meter. Total world span: 2400m x 1600m.
## `heverlee_valley` (Heverlee Mill-Crossroads) is placed at its canonical Brabant/Heverlee
## slot so future seamless 3D regions plug directly into this atlas without rebuilding coordinates.

const WORLD_SIZE_M := Vector2(2400.0, 1600.0)
const ACTIVE_REGION_ID := "port_of_bruges"

const SEAMLESS_DISTRICTS: Dictionary = {
	"port_of_bruges": {
		"origin": Vector3(-560.0, 0.0, 0.0),
		"bounds_min": Vector2(-24.0, -38.0),
		"bounds_max": Vector2(46.0, 38.0),
		"half_extents": Vector2(46.0, 38.0),
		"default_spawn": Vector3(-16.2, 0.85, 4.6),
		"spawns": {
			"default": Vector3(-16.2, 0.85, 4.6),
			"ship": Vector3(-16.2, 0.85, 4.6),
			"wharf": Vector3(-8.4, 0.15, 4.0),
			"cottage": Vector3(19.4, 0.18, 16.0),
			"barge_landing": Vector3(-9.5, 0.15, 16.5),
			"east_gate": Vector3(32.0, 0.15, 4.0),
			"harbor_square": Vector3(8.0, 0.15, 3.0),
		},
		"banner_title": "PORT OF BRUGES",
		"banner_sub": "Zwin Estuary & Hanseatic Quays",
	},
	"ghent_city": {
		"origin": Vector3(-200.0, 0.0, 0.0),
		"bounds_min": Vector2(-140.0, -140.0),
		"bounds_max": Vector2(140.0, 140.0),
		"half_extents": Vector2(140.0, 140.0),
		"default_spawn": Vector3(-18.0, 0.4, 14.0),
		"spawns": {
			"default": Vector3(-18.0, 0.4, 14.0),
			"west_gate": Vector3(-120.0, 0.4, 4.0),
			"brabant_gate": Vector3(98.0, 0.4, 4.0),
			"east_gate": Vector3(98.0, 0.4, 4.0),
			"barge_landing": Vector3(-14.0, 0.4, 42.0),
			"gravensteen": Vector3(-26.0, 0.4, -48.0),
		},
		"banner_title": "GRAND CITY OF GHENT",
		"banner_sub": "Korenlei, Graslei & Gravensteen",
	},
	"brabant_fens": {
		"origin": Vector3(320.0, 0.0, 0.0),
		"bounds_min": Vector2(-192.0, -192.0),
		"bounds_max": Vector2(192.0, 192.0),
		"half_extents": Vector2(192.0, 192.0),
		"default_spawn": Vector3(16.0, 0.4, 14.0),
		"spawns": {
			"default": Vector3(16.0, 0.4, 14.0),
			"west_gate": Vector3(-92.0, 0.4, 14.0),
			"east_gate": Vector3(110.0, 0.4, 10.0),
			"barge_landing": Vector3(-78.0, 0.4, 80.0),
			"homestead": Vector3(-56.0, 0.4, 18.0),
		},
		"banner_title": "BRABANT MILL-WEIR & REED-FENS",
		"banner_sub": "Water-Mill Homestead & Fen Borderlands",
	},
	"heverlee_valley": {
		"origin": Vector3(820.0, 0.0, 0.0),
		"bounds_min": Vector2(-152.0, -152.0),
		"bounds_max": Vector2(152.0, 152.0),
		"half_extents": Vector2(152.0, 152.0),
		"default_spawn": Vector3(0.0, 0.4, 12.0),
		"spawns": {
			"default": Vector3(0.0, 0.4, 12.0),
			"west_gate": Vector3(-116.0, 0.4, 10.0),
		},
		"banner_title": "HEVERLEE MILL-CROSSROADS",
		"banner_sub": "Brabant Valley & Church Hill",
	},
}

const SEAMLESS_DISTRICT_ORDER: Array[String] = [
	"port_of_bruges",
	"ghent_city",
	"brabant_fens",
	"heverlee_valley",
]

const REGIONS: Dictionary = {
	"heverlee_valley": {
		"id": "heverlee_valley",
		"name": "Heverlee Mill-Crossroads",
		"subtitle": "Brabant Valley • Playable 3D Slice",
		"world_origin": Vector3(1340.0, 0.0, 820.0),
		"bounds_m": Vector2(304.0, 304.0),
		"playable": true,
		"biome": "brabant_valley",
		"map_color": Color(0.76, 0.58, 0.24, 1.0),
		"landmarks": [
			{"id": "village_square", "name": "Market Square", "local": Vector2(0.0, 0.0), "icon": "square"},
			{"id": "player_house", "name": "Boy's Cottage", "local": Vector2(27.0, -18.5), "icon": "house"},
			{"id": "tavern", "name": "The Golden Goose", "local": Vector2(-15.5, -2.5), "icon": "tavern"},
			{"id": "west_farmstead", "name": "West Farmstead", "local": Vector2(-98.0, 16.0), "icon": "farm"},
			{"id": "windmill_ridge", "name": "Windmill Ridge", "local": Vector2(82.0, -18.0), "icon": "mill"},
			{"id": "church_hill", "name": "Church Hill", "local": Vector2(-16.0, -110.0), "icon": "church"},
			{"id": "canal_lock", "name": "South Canal Lock", "local": Vector2(16.0, 88.0), "icon": "lock"},
			{"id": "tithe_camp", "name": "Tithe-Cart Camp", "local": Vector2(28.5, 62.0), "icon": "caper"},
		],
	},
	"port_of_bruges": {
		"id": "port_of_bruges",
		"name": "Port of Bruges",
		"subtitle": "Chapter I • Playable 3D Harbor",
		"world_origin": Vector3(260.0, 0.0, 380.0),
		"bounds_m": Vector2(120.0, 120.0),
		"playable": true,
		"biome": "coastal_harbor",
		"map_color": Color(0.38, 0.56, 0.72, 1.0),
		"landmarks": [
			{"id": "de_zwaan", "name": "De Zwaan Berth", "local": Vector2(-16.8, 4.0), "icon": "ship"},
			{"id": "vos_warehouse", "name": "Vos's Warehouse", "local": Vector2(-2.0, -15.5), "icon": "warehouse"},
			{"id": "ropewalk", "name": "Bruges Ropewalk", "local": Vector2(17.5, -18.5), "icon": "ropewalk"},
			{"id": "harbor_square", "name": "Harbor Square", "local": Vector2(8.0, 3.0), "icon": "square"},
			{"id": "willem_cottage", "name": "Uncle Willem's Cottage", "local": Vector2(24.0, 16.0), "icon": "house"},
		],
	},
	"bruges_city": {
		"id": "bruges_city",
		"name": "Walled City of Bruges",
		"subtitle": "Belfry & Canal Rings",
		"world_origin": Vector3(460.0, 0.0, 560.0),
		"bounds_m": Vector2(440.0, 380.0),
		"playable": false,
		"biome": "walled_city",
		"map_color": Color(0.55, 0.44, 0.36, 0.72),
		"landmarks": [],
	},
	"ghent_city": {
		"id": "ghent_city",
		"name": "Grand City of Ghent",
		"subtitle": "Playable 3D City • Korenlei, Graslei & Gravensteen",
		"world_origin": Vector3(920.0, 0.0, 610.0),
		"bounds_m": Vector2(280.0, 280.0),
		"playable": true,
		"biome": "metropolis",
		"map_color": Color(0.68, 0.54, 0.32, 1.0),
		"landmarks": [
			{"id": "korenlei_bridge", "name": "Sint-Michielsbrug & Korenlei", "local": Vector2(-18.0, 6.0), "icon": "square"},
			{"id": "gravensteen", "name": "Gravensteen Castle Keep", "local": Vector2(-56.0, -54.0), "icon": "caper"},
			{"id": "vrijdagmarkt", "name": "Vrijdagmarkt Guild Bazaar", "local": Vector2(54.0, -8.0), "icon": "guild"},
			{"id": "crooked_loom", "name": "The Crooked Loom Tavern", "local": Vector2(-44.0, 16.0), "icon": "tavern"},
			{"id": "korenlei_barge", "name": "Korenlei River Barge Quay", "local": Vector2(-15.5, 46.0), "icon": "ship"},
			{"id": "brabantpoort", "name": "Brabantpoort East Gate", "local": Vector2(108.0, 4.0), "icon": "gate"},
		],
	},
	"brabant_fens": {
		"id": "brabant_fens",
		"name": "Brabant Mill-Weir & Reed-Fens",
		"subtitle": "Flagship 3D Sandbox • Water-Mill, Bastion & Valley",
		"world_origin": Vector3(1140.0, 0.0, 910.0),
		"bounds_m": Vector2(384.0, 384.0),
		"playable": true,
		"biome": "fens",
		"map_color": Color(0.42, 0.64, 0.36, 1.0),
		"landmarks": [
			{"id": "watermill_homestead", "name": "Brabant Water-Mill", "local": Vector2(-62.0, 14.0), "icon": "farm"},
			{"id": "mill_crossroads", "name": "Mill-Weir Crossroads", "local": Vector2(18.0, 12.0), "icon": "square"},
			{"id": "reed_tavern", "name": "The Reed & Flagon", "local": Vector2(8.0, -14.0), "icon": "tavern"},
			{"id": "bailiff_guildhouse", "name": "Bailiff's Guildhouse", "local": Vector2(42.0, 4.0), "icon": "guild"},
			{"id": "weir_bastion", "name": "Inquisitor Weir-Bastion", "local": Vector2(74.0, -84.0), "icon": "caper"},
			{"id": "smuggler_quay", "name": "Smuggler's Reed Quay", "local": Vector2(-84.0, 88.0), "icon": "ship"},
			{"id": "noble_pasture", "name": "Van Dalen's Pasture", "local": Vector2(-94.0, -86.0), "icon": "caper"},
			{"id": "dymphna_ridge", "name": "St. Dymphna's Ridge & Shrine", "local": Vector2(102.0, 86.0), "icon": "church"},
		],
	},
	"louvain_city": {
		"id": "louvain_city",
		"name": "Louvain",
		"subtitle": "City of Bells & Abbey Catacombs",
		"world_origin": Vector3(1480.0, 0.0, 640.0),
		"bounds_m": Vector2(360.0, 340.0),
		"playable": false,
		"biome": "walled_city",
		"map_color": Color(0.55, 0.44, 0.36, 0.72),
		"landmarks": [],
	},
	"old_heverlee_woods": {
		"id": "old_heverlee_woods",
		"name": "Old Heverlee Woods",
		"subtitle": "Zoet Water Creek & Golden Shrine",
		"world_origin": Vector3(1540.0, 0.0, 960.0),
		"bounds_m": Vector2(380.0, 320.0),
		"playable": false,
		"biome": "ancient_forest",
		"map_color": Color(0.28, 0.42, 0.30, 0.72),
		"landmarks": [],
	},
	"meuse_crossroads": {
		"id": "meuse_crossroads",
		"name": "Meuse Toll-Bridge",
		"subtitle": "Noble Pastures & River Crossing",
		"world_origin": Vector3(1860.0, 0.0, 1080.0),
		"bounds_m": Vector2(360.0, 300.0),
		"playable": false,
		"biome": "river_gorge",
		"map_color": Color(0.46, 0.48, 0.42, 0.72),
		"landmarks": [],
	},
	"namur_citadel": {
		"id": "namur_citadel",
		"name": "Namur Cliff-Citadel",
		"subtitle": "Inquisitor Fortress on the Meuse",
		"world_origin": Vector3(2080.0, 0.0, 1260.0),
		"bounds_m": Vector2(300.0, 260.0),
		"playable": false,
		"biome": "cliff_fortress",
		"map_color": Color(0.48, 0.38, 0.34, 0.72),
		"landmarks": [],
	},
	"sanctuary_cliffs": {
		"id": "sanctuary_cliffs",
		"name": "Brotherhood Sanctuary",
		"subtitle": "Hidden Sea-Cliff Eyrie",
		"world_origin": Vector3(320.0, 0.0, 1180.0),
		"bounds_m": Vector2(280.0, 240.0),
		"playable": false,
		"biome": "sea_cliffs",
		"map_color": Color(0.40, 0.44, 0.50, 0.72),
		"landmarks": [],
	},
}

const ROADS: Array = [
	["port_of_bruges", "bruges_city"],
	["bruges_city", "ghent_city"],
	["ghent_city", "brabant_fens"],
	["ghent_city", "louvain_city"],
	["brabant_fens", "heverlee_valley"],
	["heverlee_valley", "louvain_city"],
	["heverlee_valley", "old_heverlee_woods"],
	["old_heverlee_woods", "meuse_crossroads"],
	["meuse_crossroads", "namur_citadel"],
]


static func get_region(region_id: String) -> Dictionary:
	return REGIONS.get(region_id, REGIONS[ACTIVE_REGION_ID])


static func get_all_regions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in REGIONS.keys():
		out.append(REGIONS[k])
	return out


static func get_region_name(region_id: String) -> String:
	var r: Dictionary = get_region(region_id)
	return str(r.get("name", region_id))


static func local_to_kingdom_xz(region_id: String, local_xz: Vector2) -> Vector2:
	var r: Dictionary = get_region(region_id)
	var origin: Vector3 = r.get("world_origin", Vector3.ZERO)
	return Vector2(origin.x + local_xz.x, origin.z + local_xz.y)


static func kingdom_to_local_xz(region_id: String, kingdom_xz: Vector2) -> Vector2:
	var r: Dictionary = get_region(region_id)
	var origin: Vector3 = r.get("world_origin", Vector3.ZERO)
	return Vector2(kingdom_xz.x - origin.x, kingdom_xz.y - origin.z)


static func get_region_landmarks(region_id: String) -> Array:
	var r: Dictionary = get_region(region_id)
	return r.get("landmarks", [])


static func is_playable(region_id: String) -> bool:
	var r: Dictionary = get_region(region_id)
	return bool(r.get("playable", false))


static func get_seamless_origin(region_id: String) -> Vector3:
	var d: Dictionary = SEAMLESS_DISTRICTS.get(region_id, {})
	return d.get("origin", Vector3.ZERO)


static func get_seamless_spawn_world(region_id: String, spawn_id: String = "default") -> Vector3:
	var d: Dictionary = SEAMLESS_DISTRICTS.get(region_id, {})
	if d.is_empty():
		return Vector3.ZERO
	var origin: Vector3 = d.get("origin", Vector3.ZERO)
	var spawns: Dictionary = d.get("spawns", {})
	var local_spawn: Vector3 = spawns.get(spawn_id, d.get("default_spawn", Vector3.ZERO))
	return origin + local_spawn


static func local_to_seamless_world(region_id: String, local_pos: Vector3) -> Vector3:
	return get_seamless_origin(region_id) + local_pos


static func seamless_world_to_local(region_id: String, world_pos: Vector3) -> Vector3:
	return world_pos - get_seamless_origin(region_id)


static func get_seamless_district_at(world_pos: Vector3) -> String:
	for region_id in SEAMLESS_DISTRICT_ORDER:
		var d: Dictionary = SEAMLESS_DISTRICTS.get(region_id, {})
		if d.is_empty():
			continue
		var origin: Vector3 = d.get("origin", Vector3.ZERO)
		var bmin: Vector2 = d.get("bounds_min", Vector2.ZERO)
		var bmax: Vector2 = d.get("bounds_max", Vector2.ZERO)
		var lx := world_pos.x - origin.x
		var lz := world_pos.z - origin.z
		if lx >= bmin.x and lx <= bmax.x and lz >= bmin.y and lz <= bmax.y:
			return region_id
	return ""


static func distance_to_district_edge(region_id: String, world_pos: Vector3) -> float:
	var d: Dictionary = SEAMLESS_DISTRICTS.get(region_id, {})
	if d.is_empty():
		return INF
	var origin: Vector3 = d.get("origin", Vector3.ZERO)
	var bmin: Vector2 = d.get("bounds_min", Vector2.ZERO)
	var bmax: Vector2 = d.get("bounds_max", Vector2.ZERO)
	var lx := world_pos.x - origin.x
	var lz := world_pos.z - origin.z
	var dx := maxf(maxf(bmin.x - lx, 0.0), lx - bmax.x)
	var dz := maxf(maxf(bmin.y - lz, 0.0), lz - bmax.y)
	return sqrt(dx * dx + dz * dz)


static func seamless_world_to_kingdom_xz(world_pos: Vector3) -> Vector2:
	var count := SEAMLESS_DISTRICT_ORDER.size()
	var first_id := SEAMLESS_DISTRICT_ORDER[0]
	var first_origin: Vector3 = SEAMLESS_DISTRICTS[first_id]["origin"]
	var first_k := get_region_center_global(first_id)
	if world_pos.x <= first_origin.x:
		var p := first_k + Vector2(world_pos.x - first_origin.x, world_pos.z - first_origin.z)
		return Vector2(clampf(p.x, 0.0, WORLD_SIZE_M.x), clampf(p.y, 0.0, WORLD_SIZE_M.y))

	var last_id := SEAMLESS_DISTRICT_ORDER[count - 1]
	var last_origin: Vector3 = SEAMLESS_DISTRICTS[last_id]["origin"]
	var last_k := get_region_center_global(last_id)
	if world_pos.x >= last_origin.x:
		var p := last_k + Vector2(world_pos.x - last_origin.x, world_pos.z - last_origin.z)
		return Vector2(clampf(p.x, 0.0, WORLD_SIZE_M.x), clampf(p.y, 0.0, WORLD_SIZE_M.y))

	for i in range(count - 1):
		var id_a := SEAMLESS_DISTRICT_ORDER[i]
		var id_b := SEAMLESS_DISTRICT_ORDER[i + 1]
		var ox_a: float = (SEAMLESS_DISTRICTS[id_a]["origin"] as Vector3).x
		var ox_b: float = (SEAMLESS_DISTRICTS[id_b]["origin"] as Vector3).x
		if world_pos.x >= ox_a and world_pos.x <= ox_b:
			var t := (world_pos.x - ox_a) / maxf(ox_b - ox_a, 0.001)
			var k_a := get_region_center_global(id_a)
			var k_b := get_region_center_global(id_b)
			var base_k := k_a.lerp(k_b, t)
			var mapped := base_k + Vector2(0.0, world_pos.z)
			return Vector2(clampf(mapped.x, 0.0, WORLD_SIZE_M.x), clampf(mapped.y, 0.0, WORLD_SIZE_M.y))

	return first_k


# Compatibility surface for the medieval parchment [M] Realm Map UI
const OVERWORLD_REGION_ORDER: Array[String] = [
	"port_of_bruges", "bruges_city", "ghent_city", "brabant_fens",
	"heverlee_valley", "louvain_city", "old_heverlee_woods", "meuse_crossroads",
]
const BORDERLAND_LANDMARKS: Array = [
	{"id": "de_zwaan", "name": "De Zwaan Berth", "region": "port_of_bruges", "global": Vector2(243.2, 384.0), "pos": Vector2(243.2, 384.0), "kind": "harbor"},
	{"id": "vos_warehouse", "name": "Vos's Warehouse", "region": "port_of_bruges", "global": Vector2(258.0, 364.5), "pos": Vector2(258.0, 364.5), "kind": "square"},
	{"id": "ropewalk", "name": "Bruges Ropewalk", "region": "port_of_bruges", "global": Vector2(277.5, 361.5), "pos": Vector2(277.5, 361.5), "kind": "square"},
	{"id": "willem_cottage", "name": "Uncle Willem's Cottage", "region": "port_of_bruges", "global": Vector2(284.0, 396.0), "pos": Vector2(284.0, 396.0), "kind": "house"},
	{"id": "korenlei_bridge", "name": "Sint-Michielsbrug & Korenlei", "region": "ghent_city", "global": Vector2(902.0, 616.0), "pos": Vector2(902.0, 616.0), "kind": "square"},
	{"id": "gravensteen", "name": "Gravensteen Castle Keep", "region": "ghent_city", "global": Vector2(864.0, 556.0), "pos": Vector2(864.0, 556.0), "kind": "fortress"},
	{"id": "vrijdagmarkt", "name": "Vrijdagmarkt Guild Bazaar", "region": "ghent_city", "global": Vector2(974.0, 602.0), "pos": Vector2(974.0, 602.0), "kind": "square"},
	{"id": "crooked_loom", "name": "The Crooked Loom Tavern", "region": "ghent_city", "global": Vector2(876.0, 626.0), "pos": Vector2(876.0, 626.0), "kind": "tavern"},
	{"id": "korenlei_barge", "name": "Korenlei River Barge Quay", "region": "ghent_city", "global": Vector2(904.5, 656.0), "pos": Vector2(904.5, 656.0), "kind": "harbor"},
	{"id": "watermill_homestead", "name": "Brabant Water-Mill", "region": "brabant_fens", "global": Vector2(1078.0, 924.0), "pos": Vector2(1078.0, 924.0), "kind": "farm"},
	{"id": "mill_crossroads", "name": "Mill-Weir Crossroads", "region": "brabant_fens", "global": Vector2(1158.0, 922.0), "pos": Vector2(1158.0, 922.0), "kind": "square"},
	{"id": "reed_tavern", "name": "The Reed & Flagon", "region": "brabant_fens", "global": Vector2(1148.0, 896.0), "pos": Vector2(1148.0, 896.0), "kind": "tavern"},
	{"id": "bailiff_guildhouse", "name": "Bailiff's Guildhouse", "region": "brabant_fens", "global": Vector2(1182.0, 914.0), "pos": Vector2(1182.0, 914.0), "kind": "square"},
	{"id": "weir_bastion", "name": "Inquisitor Weir-Bastion", "region": "brabant_fens", "global": Vector2(1214.0, 826.0), "pos": Vector2(1214.0, 826.0), "kind": "fortress"},
	{"id": "smuggler_quay", "name": "Smuggler's Reed Quay", "region": "brabant_fens", "global": Vector2(1056.0, 998.0), "pos": Vector2(1056.0, 998.0), "kind": "harbor"},
	{"id": "noble_pasture", "name": "Van Dalen's Pasture", "region": "brabant_fens", "global": Vector2(1046.0, 824.0), "pos": Vector2(1046.0, 824.0), "kind": "farm"},
	{"id": "dymphna_ridge", "name": "St. Dymphna's Ridge & Shrine", "region": "brabant_fens", "global": Vector2(1242.0, 996.0), "pos": Vector2(1242.0, 996.0), "kind": "shrine"},
	{"id": "heverlee_square", "name": "Heverlee Square", "region": "heverlee_valley", "global": Vector2(1340.0, 820.0), "pos": Vector2(1340.0, 820.0), "kind": "square"},
	{"id": "player_house", "name": "Boy's Cottage", "region": "heverlee_valley", "global": Vector2(1367.0, 801.5), "pos": Vector2(1367.0, 801.5), "kind": "house"},
	{"id": "tavern", "name": "The Golden Goose", "region": "heverlee_valley", "global": Vector2(1324.5, 817.5), "pos": Vector2(1324.5, 817.5), "kind": "tavern"},
	{"id": "west_farmstead", "name": "West Farmstead", "region": "heverlee_valley", "global": Vector2(1242.0, 836.0), "pos": Vector2(1242.0, 836.0), "kind": "farm"},
	{"id": "windmill_ridge", "name": "Windmill Ridge", "region": "heverlee_valley", "global": Vector2(1422.0, 802.0), "pos": Vector2(1422.0, 802.0), "kind": "farm"},
	{"id": "church_hill", "name": "Church Hill", "region": "heverlee_valley", "global": Vector2(1324.0, 710.0), "pos": Vector2(1324.0, 710.0), "kind": "shrine"},
	{"id": "tithe_camp", "name": "Tithe-Cart Camp", "region": "heverlee_valley", "global": Vector2(1368.5, 882.0), "pos": Vector2(1368.5, 882.0), "kind": "fortress"},
]


static func is_interior_region(_region_id: String) -> bool:
	return false


static func is_overworld_region(region_id: String) -> bool:
	return REGIONS.has(region_id)


static func get_region_meta(region_id: String) -> Dictionary:
	return get_region(region_id)


static func get_region_rect(region_id: String) -> Rect2:
	var r: Dictionary = get_region(region_id)
	var origin: Vector3 = r.get("world_origin", Vector3.ZERO)
	var b: Vector2 = r.get("bounds_m", Vector2(304.0, 304.0))
	return Rect2(origin.x - b.x * 0.5, origin.z - b.y * 0.5, b.x, b.y)


static func get_region_center_global(region_id: String) -> Vector2:
	var r: Dictionary = get_region(region_id)
	var origin: Vector3 = r.get("world_origin", Vector3.ZERO)
	return Vector2(origin.x, origin.z)


static func local_to_global(region_id: String, local_pos: Vector2) -> Vector2:
	return local_to_kingdom_xz(region_id, local_pos)


static func global_to_local(region_id: String, global_pos: Vector2) -> Vector2:
	return kingdom_to_local_xz(region_id, global_pos)


static func get_interior_anchor_global(region_id: String, _params: Dictionary = {}) -> Vector2:
	return get_region_center_global(region_id)

