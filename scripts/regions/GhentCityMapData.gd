extends RefCounted

## Spatial blueprint and data tables for The Grand Metropolis of Ghent (`ghent_city`, 5760 x 4320).
## 8x6 exact 720px static ground chunks (4x Bruges area) across 10 handcrafted districts:
##   1. Gravensteen Fortress & Castle Island (NW)
##   2. Patershol Weavers' & Smugglers' Quarter (N-Center)
##   3. Vrijdagmarkt Grand Bazaar & Livestock Yard (NE)
##   4. Korenlei & Graslei Twin River Quays (Center, Leie River + E-W Canal)
##   5. The Three Towers Civic Heart (Center-South: Belfry, St. Bavo, Groot Vleeshuis)
##   6. Foundry, Blacksmith & Powder Row (W-Mid)
##   7. St. Elisabeth Beguinage & Apothecary Cloister (E-Mid)
##   8. Guild-Pit Arena & Tournament Yard (SW)
##   9. Scheldt Smuggler Docks & The Ghent Vault (SE — Canonical Story Tie-In)
##  10. Fortified Gatehouses & Grand Boulevards (Brugsepoort W, Brabantpoort E, Kortrijkpoort S)

const WORLD_W := 5760.0
const WORLD_H := 4320.0
const WORLD_SIZE := Vector2(5760.0, 4320.0)

# Key Spawn Points (all clear of portal rects & colliders)
const SPAWN_DEFAULT := Vector2(2860.0, 1568.0)       # Graslei / Sint-Michielsbrug East Quay
const SPAWN_EAST_GATE := Vector2(5520.0, 1580.0)     # Inside Brabantpoort (clear of EAST_PORTAL_RECT)
const SPAWN_WEST_GATE := Vector2(220.0, 1520.0)      # Inside Brugsepoort (clear of WEST_PORTAL_RECT)
const SPAWN_SOUTH_GATE := Vector2(2780.0, 4088.0)    # Inside Kortrijkpoort (clear of SOUTH_PORTAL_RECT)
const SPAWN_THREE_TOWERS := Vector2(3040.0, 2560.0)  # Three Towers Civic Plaza vista (HD-2D showcase)

# Gatehouse Portal Rects (clear portal throats — zero colliders overlap these rects)
const WEST_PORTAL_RECT := Rect2(40.0, 1420.0, 100.0, 200.0)    # Brugsepoort (West)
const EAST_PORTAL_RECT := Rect2(5620.0, 1480.0, 100.0, 200.0)  # Brabantpoort (East -> brabant_fens)
const SOUTH_PORTAL_RECT := Rect2(2680.0, 4180.0, 200.0, 100.0) # Kortrijkpoort (South Market Gate)

# Landmark Focal Coordinates & Activity Zones
const FOUNTAIN_THREE_TOWERS_POS := Vector2(2960.0, 2860.0)
const FOUNTAIN_BEGUINAGE_POS := Vector2(4680.0, 2320.0)
const LIVESTOCK_PEN_RECT := Rect2(5120.0, 420.0, 380.0, 460.0)
const TARGET_WAGER_LANE_RECT := Rect2(3640.0, 1020.0, 380.0, 160.0)

# District 8: Guild-Pit Arena & Tournament Yard (SW)
const GUILD_PIT_RING_RECT := Rect2(760.0, 3380.0, 500.0, 360.0)
const GUILD_PIT_CENTER := Vector2(1010.0, 3560.0)

# District 9: Scheldt Smuggler Docks & The Ghent Vault (SE)
const GHENT_VAULT_RECT := Rect2(4580.0, 3220.0, 760.0, 520.0)
const GHENT_VAULT_BREACH_WALL_RECT := Rect2(4580.0, 3420.0, 28.0, 120.0)  # Crackable with Powder Keg!
const GHENT_VAULT_CULVERT_POS := Vector2(4960.0, 3756.0)                  # Hatchling Vent-Crawl entry!
const GHENT_VAULT_LEDGER_POS := Vector2(4960.0, 3440.0)                   # Inquisitor Vane's Blood-Ledger + Clara's Tag
const KESTREL_PERCH_POS := Vector2(2836.0, 1632.0)                        # Korenlei/Graslei Kestrel Courier Perch


static func get_districts() -> Array[Dictionary]:
	return [
		{
			"id": "gravensteen",
			"name": "Gravensteen Fortress",
			"subtitle": "Castle of the Counts & Bailiff's Garrison",
			"rect": Rect2(120.0, 120.0, 1340.0, 1140.0),
			"ground_style": "fortress_stone",
			"ambient_tint": Color(0.84, 0.87, 0.94),
		},
		{
			"id": "patershol",
			"name": "Patershol Quarter",
			"subtitle": "Weavers' Lanes & The Crooked Loom",
			"rect": Rect2(1480.0, 120.0, 2020.0, 1160.0),
			"ground_style": "alley_cobble",
			"ambient_tint": Color(0.96, 0.91, 0.85),
		},
		{
			"id": "vrijdagmarkt",
			"name": "Vrijdagmarkt Bazaar",
			"subtitle": "Grand Square, Artisan Stalls & Livestock Yard",
			"rect": Rect2(3540.0, 120.0, 2080.0, 1190.0),
			"ground_style": "market_flagstone",
			"ambient_tint": Color(1.0, 0.96, 0.88),
		},
		{
			"id": "korenlei",
			"name": "Korenlei & Graslei",
			"subtitle": "Twin Guildhouse Quays on the River Leie",
			"rect": Rect2(2260.0, 1240.0, 860.0, 1520.0),
			"ground_style": "quay_cobble",
			"ambient_tint": Color(0.92, 0.96, 1.0),
		},
		{
			"id": "three_towers",
			"name": "The Three Towers",
			"subtitle": "Ghent Belfry, St. Bavo & Groot Vleeshuis",
			"rect": Rect2(2460.0, 1740.0, 1340.0, 2120.0),
			"ground_style": "civic_sandstone",
			"ambient_tint": Color(0.99, 0.95, 0.89),
		},
		{
			"id": "foundry_row",
			"name": "Foundry & Powder Row",
			"subtitle": "Master Forges, Boilers & Saltpeter Yards",
			"rect": Rect2(140.0, 1660.0, 2100.0, 1240.0),
			"ground_style": "soot_brick",
			"ambient_tint": Color(0.95, 0.86, 0.78),
		},
		{
			"id": "beguinage",
			"name": "St. Elisabeth Beguinage",
			"subtitle": "Walled Herb Cloister & Apothecary Sanctuary",
			"rect": Rect2(3880.0, 1720.0, 1720.0, 1260.0),
			"ground_style": "cloister_grass",
			"ambient_tint": Color(0.89, 0.97, 0.90),
		},
		{
			"id": "guild_pit",
			"name": "Guild-Pit Arena",
			"subtitle": "Tournament Ring, Bleachers & Wager Yards",
			"rect": Rect2(140.0, 2920.0, 2100.0, 1260.0),
			"ground_style": "arena_sand",
			"ambient_tint": Color(0.97, 0.90, 0.80),
		},
		{
			"id": "scheldt_vault",
			"name": "Scheldt Docks & Ghent Vault",
			"subtitle": "Smuggler Quays & Seized Brotherhood Vault",
			"rect": Rect2(3820.0, 3040.0, 1780.0, 1140.0),
			"ground_style": "dock_timber",
			"ambient_tint": Color(0.85, 0.88, 0.95),
		},
		{
			"id": "gatehouses",
			"name": "City Gatehouses",
			"subtitle": "Brugsepoort, Brabantpoort & Kortrijkpoort",
			"rect": Rect2(0.0, 0.0, WORLD_W, WORLD_H),
			"ground_style": "cobble",
			"ambient_tint": Color(0.95, 0.94, 0.90),
		},
	]


static func get_district_at(pos: Vector2) -> Dictionary:
	var districts := get_districts()
	for i in range(districts.size() - 1):
		var d: Dictionary = districts[i]
		if Rect2(d["rect"]).has_point(pos):
			return d
	return districts[districts.size() - 1]


static func get_water_rects() -> Array[Rect2]:
	return [
		# River Leie winding North -> South through the metropolis
		Rect2(2400.0, 0.0, 160.0, 1380.0),      # Leie North Reach (Gravensteen/West Patershol <-> East Patershol)
		Rect2(2400.0, 1240.0, 380.0, 140.0),    # Leie Kraanlei S-Bend East
		Rect2(2620.0, 1240.0, 160.0, 1520.0),   # Leie Central Reach (Korenlei W / Graslei E)
		Rect2(2260.0, 2620.0, 520.0, 140.0),    # Leie South Bend West
		Rect2(2260.0, 2620.0, 160.0, 1700.0),   # Leie South Reach (Guild-Pit W / Three Towers E -> South Watergate)
		# East-West Canal Branches (Lieve / Brugse Vaart West -> East Canal)
		Rect2(0.0, 1280.0, 2400.0, 104.0),      # West Canal (Brugse Vaart / Lieve) entering West Watergate past Gravensteen to Leie North
		Rect2(2780.0, 1320.0, 2860.0, 96.0),    # East Canal separating Vrijdagmarkt (N) from Brabantpoort & Beguinage (S)
		# Scheldt Southern Smuggler Canal & Vault Dock Basin (SE)
		Rect2(2420.0, 3920.0, 3220.0, 120.0),   # Scheldt Canal connecting Leie South to Scheldt Smuggler Docks & Vault
		# Gravensteen Castle Moat Ring (surrounding castle island x:240..1228, y:240..1040)
		Rect2(168.0, 168.0, 1132.0, 72.0),      # Moat North
		Rect2(168.0, 1040.0, 1132.0, 72.0),     # Moat South
		Rect2(168.0, 240.0, 72.0, 800.0),       # Moat West
		Rect2(1228.0, 240.0, 72.0, 800.0),      # Moat East
		Rect2(1228.0, 1112.0, 72.0, 272.0),     # Moat SE Outflow into West Canal
	]


static func get_bridges() -> Array[Dictionary]:
	return [
		{
			"id": "bridge_gravensteen_draw", "label": "Gravensteen Drawbridge",
			"tex": "prop_stone_bridge_v.png", "rect": Rect2(680.0, 1028.0, 112.0, 96.0),
			"walk": Rect2(686.0, 1028.0, 100.0, 96.0), "drawbridge": true,
		},
		{
			"id": "bridge_patershol_north", "label": "Zuivelbrug",
			"tex": "prop_stone_bridge_h.png", "rect": Rect2(2384.0, 660.0, 192.0, 104.0),
			"walk": Rect2(2384.0, 668.0, 192.0, 88.0), "drawbridge": false,
		},
		{
			"id": "bridge_korenlei_main", "label": "Sint-Michielsbrug",
			"tex": "prop_stone_bridge_h.png", "rect": Rect2(2604.0, 1510.0, 192.0, 116.0),
			"walk": Rect2(2604.0, 1518.0, 192.0, 100.0), "drawbridge": false,
		},
		{
			"id": "bridge_graslei_south", "label": "Grasbrug",
			"tex": "prop_stone_bridge_h.png", "rect": Rect2(2604.0, 2180.0, 192.0, 104.0),
			"walk": Rect2(2604.0, 2188.0, 192.0, 88.0), "drawbridge": false,
		},
		{
			"id": "bridge_leie_south", "label": "Ketelbrug",
			"tex": "prop_stone_bridge_h.png", "rect": Rect2(2244.0, 3320.0, 192.0, 104.0),
			"walk": Rect2(2244.0, 3328.0, 192.0, 88.0), "drawbridge": false,
		},
		{
			"id": "bridge_canal_west", "label": "Kraanlei West Bridge",
			"tex": "prop_stone_bridge_v.png", "rect": Rect2(1740.0, 1264.0, 112.0, 136.0),
			"walk": Rect2(1748.0, 1264.0, 96.0, 136.0), "drawbridge": false,
		},
		{
			"id": "bridge_canal_east_vrijdag", "label": "Vrijdagmarkt Bridge",
			"tex": "prop_stone_bridge_v.png", "rect": Rect2(4160.0, 1304.0, 112.0, 128.0),
			"walk": Rect2(4168.0, 1304.0, 96.0, 128.0), "drawbridge": false,
		},
		{
			"id": "bridge_canal_east_beguinage", "label": "Beguinage East Bridge",
			"tex": "prop_stone_bridge_v.png", "rect": Rect2(5020.0, 1304.0, 112.0, 128.0),
			"walk": Rect2(5028.0, 1304.0, 96.0, 128.0), "drawbridge": false,
		},
		{
			"id": "bridge_scheldt_south_gate", "label": "Kortrijkpoort Bridge",
			"tex": "prop_stone_bridge_v.png", "rect": Rect2(2720.0, 3904.0, 128.0, 152.0),
			"walk": Rect2(2728.0, 3904.0, 112.0, 152.0), "drawbridge": false,
		},
		{
			"id": "bridge_scheldt_smuggler", "label": "Scheldt Dock Bridge",
			"tex": "prop_stone_bridge_v.png", "rect": Rect2(4680.0, 3904.0, 112.0, 152.0),
			"walk": Rect2(4688.0, 3904.0, 96.0, 152.0), "drawbridge": false,
		},
	]


static func get_ferry_piers() -> Array[Dictionary]:
	# 4-Pier Canal Water-Taxi (`Ferryman Pieter`) for effortless navigation across 5760x4320
	return [
		{
			"id": "pier_gravensteen", "name": "Gravensteen Moat Pier", "district": "gravensteen",
			"pos": Vector2(1380.0, 1244.0), "dock_pos": Vector2(1380.0, 1316.0),
			"spawn_pos": Vector2(1380.0, 1216.0), "tex": "prop_bollard.png",
		},
		{
			"id": "pier_korenlei", "name": "Korenlei Central Landing", "district": "korenlei",
			"pos": Vector2(2572.0, 1780.0), "dock_pos": Vector2(2648.0, 1780.0),
			"spawn_pos": Vector2(2540.0, 1780.0), "tex": "prop_bollard.png",
		},
		{
			"id": "pier_vrijdagmarkt", "name": "Vrijdagmarkt Canal Landing", "district": "vrijdagmarkt",
			"pos": Vector2(4040.0, 1284.0), "dock_pos": Vector2(4040.0, 1360.0),
			"spawn_pos": Vector2(4040.0, 1248.0), "tex": "prop_bollard.png",
		},
		{
			"id": "pier_scheldt_vault", "name": "Scheldt Vault Smuggler Dock", "district": "scheldt_vault",
			"pos": Vector2(4360.0, 3880.0), "dock_pos": Vector2(4360.0, 3960.0),
			"spawn_pos": Vector2(4360.0, 3844.0), "tex": "prop_bollard.png",
		},
	]


static func get_ziplines() -> Array[Dictionary]:
	# 3 Overhead Hoist Ziplines ([F]) spanning canals & plazas above chasing guards
	return [
		{
			"id": "zip_belfry_korenlei", "name": "Belfry-to-Korenlei Hoist Line",
			"from": Vector2(3280.0, 2240.0), "to": Vector2(2540.0, 1980.0),
			"altitude": 92.0, "district": "three_towers",
		},
		{
			"id": "zip_gravensteen_patershol", "name": "Gravensteen Moat Escape Cable",
			"from": Vector2(1176.0, 660.0), "to": Vector2(1820.0, 580.0),
			"altitude": 84.0, "district": "gravensteen",
		},
		{
			"id": "zip_foundry_guildpit", "name": "Foundry-to-Arena Gantry Cable",
			"from": Vector2(1120.0, 2560.0), "to": Vector2(1120.0, 3180.0),
			"altitude": 78.0, "district": "foundry_row",
		},
	]


static func get_tax_wagon_route() -> Array[Vector2]:
	# Live Roaming Inquisitor Tax-Wagon Escort loop along the Grand Boulevards & Civic Plazas
	# All segments stay on >= 108px boulevards with clean corners for RAGE fifth-wheel wagons.
	return [
		Vector2(480.0, 1520.0),   # West Brugsepoort Boulevard
		Vector2(1800.0, 1520.0),  # Foundry North Approach
		Vector2(2700.0, 1568.0),  # Cross Sint-Michielsbrug
		Vector2(3722.0, 1568.0),  # Grand East Boulevard (North of Three Towers)
		Vector2(5200.0, 1568.0),  # Brabantpoort Turnaround
		Vector2(3722.0, 1568.0),  # Return West
		Vector2(3722.0, 2540.0),  # South past Vleeshuis & Belfry East
		Vector2(2834.0, 2540.0),  # Three Towers Plaza -> Graslei South Corner
		Vector2(2834.0, 2232.0),  # North along Graslei Quay to Grasbrug Approach
		Vector2(2700.0, 2232.0),  # Cross Grasbrug West
		Vector2(1420.0, 2232.0),  # Foundry & Powder Row Avenue
		Vector2(1420.0, 1520.0),  # Loop North back to Grand Boulevard
	]


static func get_roads() -> Array[Rect2]:
	return [
		# Grand East-West Caravan Boulevard: Brugsepoort (W) -> Sint-Michielsbrug -> Brabantpoort (E)
		Rect2(40.0, 1460.0, 2580.0, 128.0),
		Rect2(2760.0, 1508.0, 2960.0, 128.0),
		# Korenlei (West Quay Promenade) & Graslei (East Quay Promenade) — widened to 108px for wagon turns
		Rect2(2512.0, 1380.0, 108.0, 1240.0),
		Rect2(2780.0, 1416.0, 108.0, 1240.0),
		# Patershol North-South & Cross Lanes
		Rect2(1748.0, 360.0, 96.0, 1140.0),    # Kraanlei West Bridge -> Patershol W
		Rect2(1748.0, 668.0, 660.0, 88.0),     # Zuivelbrug West Approach
		Rect2(2550.0, 668.0, 1080.0, 88.0),    # Zuivelbrug -> Crooked Loom -> Vrijdagmarkt West
		Rect2(3140.0, 340.0, 92.0, 960.0),     # Patershol East Weaver Lane
		# Gravensteen Approach & Drawbridge Lane
		Rect2(686.0, 1110.0, 100.0, 380.0),    # Drawbridge South -> Grand E-W Boulevard
		Rect2(686.0, 1140.0, 1100.0, 88.0),    # Moat Promenade -> Kraanlei West Bridge
		# Vrijdagmarkt Connectors
		Rect2(4168.0, 1000.0, 96.0, 520.0),    # Vrijdagmarkt Bridge -> Brabant Boulevard
		Rect2(5028.0, 880.0, 96.0, 640.0),     # Livestock Yard -> Beguinage East Bridge -> Brabant Boulevard
		# Three Towers Civic Spine & South Market Gate Avenue
		Rect2(2780.0, 2480.0, 1000.0, 120.0),  # Graslei South -> Three Towers Plaza -> East Civic Ring
		Rect2(2720.0, 2560.0, 128.0, 1660.0),  # Three Towers -> Kortrijkpoort Bridge -> South Market Gate
		Rect2(3666.0, 1508.0, 112.0, 1532.0),  # East Civic Ring Road (112px wide, clean corner at Grand Blvd)
		# Foundry & Powder Row Industrial Yards
		Rect2(520.0, 1580.0, 108.0, 1860.0),   # West Industrial Spine (Grand Blvd -> Forge -> Guild-Pit)
		Rect2(520.0, 2178.0, 2100.0, 108.0),   # Master Forge Avenue -> Grasbrug Approach (108px wide)
		Rect2(1366.0, 1520.0, 108.0, 1900.0),  # Powder Row East Industrial Lane -> Grand Blvd (108px wide)
		# Guild-Pit Arena & South Cross-Road (SW)
		Rect2(520.0, 3328.0, 2240.0, 96.0),    # Guild-Pit North/East -> Ketelbrug -> South Market Spine
		Rect2(1520.0, 3328.0, 100.0, 600.0),   # Arena South Tournament Lane
		# St. Elisabeth Beguinage Approaches (E-Mid)
		Rect2(4640.0, 1620.0, 108.0, 220.0),   # Brabant Boulevard -> Beguinage North Gate
		Rect2(3720.0, 2440.0, 220.0, 104.0),   # East Civic Ring -> Beguinage West Gate
		# Scheldt Smuggler Docks & Ghent Vault Approach (SE)
		Rect2(2800.0, 3760.0, 2440.0, 112.0),  # South Promenade -> Scheldt Smuggler Docks & Vault Culvert
		Rect2(3720.0, 3000.0, 108.0, 840.0),   # Civic South -> Scheldt Docks West Approach
	]


static func get_plazas() -> Array[Dictionary]:
	return [
		{"rect": Rect2(248.0, 248.0, 972.0, 780.0),   "style": "fortress_stone",   "district": "gravensteen"},
		{"rect": Rect2(3760.0, 350.0, 1280.0, 680.0), "style": "market_flagstone", "district": "vrijdagmarkt"},
		{"rect": Rect2(2860.0, 2440.0, 820.0, 420.0), "style": "civic_sandstone",  "district": "three_towers"},
		{"rect": Rect2(2860.0, 2840.0, 340.0, 380.0), "style": "civic_sandstone",  "district": "three_towers"},
		{"rect": Rect2(3100.0, 1940.0, 460.0, 180.0), "style": "civic_sandstone",  "district": "three_towers"},
		{"rect": Rect2(600.0, 2140.0, 520.0, 280.0),  "style": "soot_brick",       "district": "foundry_row"},
		{"rect": GUILD_PIT_RING_RECT,                 "style": "arena_sand",       "district": "guild_pit"},
		{"rect": Rect2(4580.0, 3220.0, 760.0, 520.0), "style": "fortress_stone",   "district": "scheldt_vault"},
		{"rect": Rect2(3940.0, 3760.0, 1520.0, 160.0),"style": "dock_timber",      "district": "scheldt_vault"},
		{"rect": Rect2(2680.0, 4050.0, 200.0, 120.0), "style": "cobble",           "district": "gatehouses"},
		{"rect": Rect2(5360.0, 1460.0, 240.0, 240.0), "style": "cobble",           "district": "gatehouses"},
		{"rect": Rect2(140.0, 1420.0, 220.0, 220.0),  "style": "cobble",           "district": "gatehouses"},
	]


static func get_garden_lawns() -> Array[Rect2]:
	return [
		# St. Elisabeth Beguinage Walled Cloister Lawns
		Rect2(3960.0, 1800.0, 1540.0, 1100.0),
		# Livestock Yard Pasture (NE Vrijdagmarkt)
		Rect2(5100.0, 400.0, 420.0, 500.0),
		# St. Bavo Cathedral South Cloister Garth
		Rect2(3220.0, 3200.0, 400.0, 280.0),
		# Patershol Crooked Loom Pocket Green
		Rect2(2880.0, 620.0, 200.0, 160.0),
		# Guild-Pit Tournament Meadow Edge (SW)
		Rect2(240.0, 3820.0, 480.0, 260.0),
	]


static func get_walls() -> Array[Dictionary]:
	return [
		# === OUTER CITY CURTAIN WALLS (clean open gates at Brugsepoort W, Brabantpoort E, Kortrijkpoort S & Watergates) ===
		# North Curtain Wall (gap at Leie North x:2400..2560)
		{"kind": "wall",      "rect": Rect2(80.0, 80.0, 2300.0, 32.0)},
		{"kind": "watergate", "rect": Rect2(2380.0, 68.0, 200.0, 56.0)},
		{"kind": "wall",      "rect": Rect2(2580.0, 80.0, 3100.0, 32.0)},
		# South Curtain Wall (gap at Leie South x:2260..2420 & Kortrijkpoort x:2660..2900)
		{"kind": "wall",      "rect": Rect2(80.0, 4208.0, 2160.0, 32.0)},
		{"kind": "watergate", "rect": Rect2(2240.0, 4196.0, 200.0, 56.0)},
		{"kind": "wall",      "rect": Rect2(2440.0, 4208.0, 220.0, 32.0)},
		{"kind": "gatehouse", "rect": Rect2(2660.0, 4188.0, 240.0, 68.0)},  # South Market Gate (Kortrijkpoort)
		{"kind": "wall",      "rect": Rect2(2900.0, 4208.0, 2780.0, 32.0)},
		# West Curtain Wall (gaps at Rabot West Watergate y:1268..1396 & Brugsepoort y:1400..1640)
		{"kind": "wall",      "rect": Rect2(80.0, 112.0, 32.0, 1156.0)},
		{"kind": "watergate", "rect": Rect2(68.0, 1268.0, 56.0, 128.0)},    # West Watergate (Rabot / Brugse Vaart)
		{"kind": "gatehouse", "rect": Rect2(64.0, 1400.0, 68.0, 240.0)},    # West Gate (Brugsepoort)
		{"kind": "wall",      "rect": Rect2(80.0, 1640.0, 32.0, 2568.0)},
		# East Curtain Wall (gaps at East Canal y:1320..1416, Brabantpoort y:1460..1700, Scheldt Canal y:3920..4040)
		{"kind": "wall",      "rect": Rect2(5648.0, 112.0, 32.0, 1196.0)},
		{"kind": "watergate", "rect": Rect2(5636.0, 1308.0, 56.0, 120.0)},
		{"kind": "wall",      "rect": Rect2(5648.0, 1428.0, 32.0, 32.0)},
		{"kind": "gatehouse", "rect": Rect2(5632.0, 1460.0, 68.0, 240.0)},  # East Gate (Brabantpoort)
		{"kind": "wall",      "rect": Rect2(5648.0, 1700.0, 32.0, 2208.0)},
		{"kind": "watergate", "rect": Rect2(5636.0, 3908.0, 56.0, 144.0)},
		{"kind": "wall",      "rect": Rect2(5648.0, 4052.0, 32.0, 156.0)},
		# Outer Corner & Flank Bastions
		{"kind": "tower_round",  "rect": Rect2(56.0, 56.0, 80.0, 80.0)},
		{"kind": "tower_round",  "rect": Rect2(5624.0, 56.0, 80.0, 80.0)},
		{"kind": "tower_round",  "rect": Rect2(56.0, 4184.0, 80.0, 80.0)},
		{"kind": "tower_round",  "rect": Rect2(5624.0, 4184.0, 80.0, 80.0)},
		{"kind": "tower_square", "rect": Rect2(1480.0, 64.0, 68.0, 68.0)},
		{"kind": "tower_square", "rect": Rect2(4080.0, 64.0, 68.0, 68.0)},
		{"kind": "tower_round",  "rect": Rect2(1140.0, 4190.0, 72.0, 72.0)},
		{"kind": "tower_round",  "rect": Rect2(4240.0, 4190.0, 72.0, 72.0)},

		# === GRAVENSTEEN INNER CURTAIN WALLS (inside moat island) ===
		{"kind": "wall",        "rect": Rect2(244.0, 244.0, 980.0, 28.0)},
		{"kind": "wall",        "rect": Rect2(244.0, 272.0, 28.0, 760.0)},
		{"kind": "wall",        "rect": Rect2(1196.0, 272.0, 28.0, 760.0)},
		{"kind": "wall",        "rect": Rect2(244.0, 1004.0, 416.0, 28.0)},
		{"kind": "gatehouse",   "rect": Rect2(660.0, 988.0, 152.0, 52.0)},  # Drawbridge Barbican
		{"kind": "wall",        "rect": Rect2(812.0, 1004.0, 412.0, 28.0)},
		{"kind": "tower_round", "rect": Rect2(224.0, 224.0, 68.0, 68.0)},
		{"kind": "tower_round", "rect": Rect2(1176.0, 224.0, 68.0, 68.0)},
		{"kind": "tower_round", "rect": Rect2(224.0, 984.0, 68.0, 68.0)},
		{"kind": "tower_round", "rect": Rect2(1176.0, 984.0, 68.0, 68.0)},

		# === ST. ELISABETH BEGUINAGE CLOISTER WALLS (E-Mid) ===
		{"kind": "wall",      "rect": Rect2(3920.0, 1760.0, 688.0, 26.0)},
		{"kind": "gatehouse", "rect": Rect2(4608.0, 1744.0, 176.0, 58.0)},  # North Cloister Arch
		{"kind": "wall",      "rect": Rect2(4784.0, 1760.0, 760.0, 26.0)},
		{"kind": "wall",      "rect": Rect2(3920.0, 1786.0, 26.0, 622.0)},
		{"kind": "gatehouse", "rect": Rect2(3904.0, 2408.0, 58.0, 176.0)},  # West Cloister Arch
		{"kind": "wall",      "rect": Rect2(3920.0, 2584.0, 26.0, 360.0)},
		{"kind": "wall",      "rect": Rect2(5518.0, 1786.0, 26.0, 1158.0)},
		{"kind": "wall",      "rect": Rect2(3920.0, 2918.0, 1624.0, 26.0)},

		# === THE GHENT VAULT FORTIFIED COMPOUND WALLS (SE, District 9) ===
		# Multi-path entry: West cracked breach wall (powder keg!), South culvert grate (Hatchling!), North guarded gatehouse
		{"kind": "wall",      "rect": Rect2(4580.0, 3220.0, 300.0, 28.0)},
		{"kind": "gatehouse", "rect": Rect2(4880.0, 3204.0, 160.0, 56.0)},  # Vault North Iron Gatehouse
		{"kind": "wall",      "rect": Rect2(5040.0, 3220.0, 300.0, 28.0)},
		{"kind": "wall",      "rect": Rect2(4580.0, 3248.0, 28.0, 172.0)},  # West Wall North of Breach
		{"kind": "breachable","rect": GHENT_VAULT_BREACH_WALL_RECT},        # Weakened Brick Wall (breach with Powder Keg!)
		{"kind": "wall",      "rect": Rect2(4580.0, 3540.0, 28.0, 200.0)},  # West Wall South of Breach
		{"kind": "wall",      "rect": Rect2(5312.0, 3248.0, 28.0, 492.0)},  # East Vault Wall
		{"kind": "wall",      "rect": Rect2(4580.0, 3712.0, 760.0, 28.0)},  # South Vault Wall (culvert runs underneath)
		{"kind": "tower_square", "rect": Rect2(4560.0, 3200.0, 64.0, 64.0)},
		{"kind": "tower_square", "rect": Rect2(5296.0, 3200.0, 64.0, 64.0)},
		{"kind": "tower_square", "rect": Rect2(4560.0, 3692.0, 64.0, 64.0)},
		{"kind": "tower_square", "rect": Rect2(5296.0, 3692.0, 64.0, 64.0)},
	]


static func get_buildings() -> Array[Dictionary]:
	# 68 varied buildings mixing all 8 bespoke bldg_ghent_* landmarks + diverse modular city_* / city_leuven_* / bldg_*
	# Every building carries rich 3D architectural metadata (arch_style, facing, stories, roof_style, wall_palette,
	# awning, stall, hoist, balcony, sign, ivy) so zero buildings look copy-pasted in HD-2D.
	return [
		# === 1. GRAVENSTEEN FORTRESS & CASTLE ISLAND (NW) ===
		{"id": "bldg_gravensteen",   "tex": "bldg_ghent_gravensteen.png",   "rect": Rect2(512.0, 280.0, 416.0, 304.0),  "district": "gravensteen", "label": "Gravensteen Castle", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "landmark_gravensteen", "facing": "south", "stories": 3, "roof_style": "hipped_slate", "wall_palette": "gobertange_stone", "awning": "", "stall": "", "hoist": false, "balcony": true, "ivy": true},
		{"id": "bldg_grav_barracks", "tex": "city_garrison_7c.png",         "rect": Rect2(292.0, 668.0, 232.0, 160.0),  "district": "gravensteen", "label": "Inquisitor Barracks", "sign": "shield", "spos": Vector2.ZERO,
			"arch_style": "garrison_stone", "facing": "east", "stories": 2, "roof_style": "dormer", "wall_palette": "tracery", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": false},
		{"id": "bldg_grav_bailiff",  "tex": "city_leuven_garrison_7c.png",  "rect": Rect2(932.0, 648.0, 232.0, 158.0),  "district": "gravensteen", "label": "Bailiff's Evidence House", "sign": "scroll", "spos": Vector2.ZERO,
			"arch_style": "garrison_stone", "facing": "west", "stories": 2, "roof_style": "stepped_center", "wall_palette": "speklagen", "awning": "crimson", "stall": "", "hoist": true, "balcony": true, "ivy": false},
		{"id": "bldg_grav_armory",   "tex": "city_house_4b.png",            "rect": Rect2(960.0, 320.0, 168.0, 140.0),  "district": "gravensteen", "label": "Castle Armoury", "sign": "shield", "spos": Vector2.ZERO,
			"arch_style": "garrison_stone", "facing": "south", "stories": 1, "roof_style": "hipped_slate", "wall_palette": "gobertange_stone", "awning": "", "stall": "", "hoist": true, "balcony": false, "ivy": true},

		# === 2. PATERSHOL WEAVERS' & SMUGGLERS' QUARTER (N-Center) ===
		{"id": "bldg_pat_loom_w",    "tex": "city_weavers_6b.png",          "rect": Rect2(1480.0, 176.0, 196.0, 160.0), "district": "patershol", "label": "Old Loomhouse", "sign": "cloth", "spos": Vector2.ZERO,
			"arch_style": "patershol_jettied", "facing": "east", "stories": 3, "roof_style": "stepped_center", "wall_palette": "brick", "awning": "navy", "stall": "cloth", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_pat_dyer_w",    "tex": "city_louvain_dyer_5b.png",     "rect": Rect2(1740.0, 200.0, 180.0, 148.0), "district": "patershol", "label": "Indigo Dyer's Hall", "sign": "cloth", "spos": Vector2.ZERO,
			"arch_style": "patershol_dyer_alley", "facing": "south", "stories": 2, "roof_style": "bell_gable", "wall_palette": "plaster_timber", "awning": "crimson", "stall": "cloth", "hoist": true, "balcony": true, "ivy": true},
		{"id": "bldg_pat_canal_w",   "tex": "city_house_4b.png",            "rect": Rect2(2040.0, 168.0, 168.0, 140.0), "district": "patershol", "label": "Leie Weaver Row", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "patershol_jettied", "facing": "south", "stories": 2, "roof_style": "dormer", "wall_palette": "speklagen", "awning": "", "stall": "", "hoist": false, "balcony": true, "ivy": false},
		{"id": "bldg_pat_cottage_w", "tex": "city_cottage_4c.png",          "rect": Rect2(1496.0, 464.0, 160.0, 134.0), "district": "patershol", "label": "Crooked Lane Cottage", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "timber_cottage", "facing": "east", "stories": 1, "roof_style": "pitched", "wall_palette": "plaster_timber", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": true},
		{"id": "bldg_pat_fullers",   "tex": "city_leuven_weavers_6b.png",   "rect": Rect2(1940.0, 456.0, 192.0, 156.0), "district": "patershol", "label": "Fullers' Guild", "sign": "cloth", "spos": Vector2.ZERO,
			"arch_style": "patershol_jettied", "facing": "south", "stories": 3, "roof_style": "neck_gable", "wall_palette": "brick", "awning": "ochre", "stall": "cloth", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_pat_moatside",  "tex": "city_house_4a.png",            "rect": Rect2(1468.0, 820.0, 172.0, 142.0), "district": "patershol", "label": "Moatside Tenement", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "patershol_jettied", "facing": "east", "stories": 2, "roof_style": "stepped_center", "wall_palette": "plaster_timber", "awning": "", "stall": "", "hoist": false, "balcony": true, "ivy": true},
		{"id": "bldg_pat_bridge_w",  "tex": "city_louvain_mason_4a.png",    "rect": Rect2(1960.0, 860.0, 168.0, 140.0), "district": "patershol", "label": "Bridgehead Workshop", "sign": "anchor", "spos": Vector2.ZERO,
			"arch_style": "patershol_dyer_alley", "facing": "north", "stories": 2, "roof_style": "hipped_slate", "wall_palette": "gobertange_stone", "awning": "emerald", "stall": "", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_crooked_loom",  "tex": "bldg_ghent_tavern.png",        "rect": Rect2(2840.0, 412.0, 224.0, 194.0), "district": "patershol", "label": "The Crooked Loom Tavern", "sign": "THE CROOKED LOOM", "spos": Vector2(2952.0, 404.0),
			"arch_style": "landmark_tavern", "facing": "south", "stories": 3, "roof_style": "dormer", "wall_palette": "plaster_timber", "awning": "ochre", "stall": "herb", "hoist": false, "balcony": true, "ivy": true},
		{"id": "bldg_pat_stitcher",  "tex": "city_leuven_house_4a.png",     "rect": Rect2(2620.0, 176.0, 168.0, 140.0), "district": "patershol", "label": "Riverbank Stitcher", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "patershol_jettied", "facing": "south", "stories": 2, "roof_style": "bell_gable", "wall_palette": "gobertange_stone", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": true},
		{"id": "bldg_pat_loft",      "tex": "city_weavers_6b.png",          "rect": Rect2(2860.0, 156.0, 200.0, 164.0), "district": "patershol", "label": "Grand Loom Loft", "sign": "cloth", "spos": Vector2.ZERO,
			"arch_style": "patershol_jettied", "facing": "south", "stories": 3, "roof_style": "stepped_center", "wall_palette": "brick", "awning": "navy", "stall": "", "hoist": true, "balcony": true, "ivy": false},
		{"id": "bldg_pat_smuggler",  "tex": "city_house_4b.png",            "rect": Rect2(3260.0, 192.0, 172.0, 142.0), "district": "patershol", "label": "Smuggler's Loft", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "patershol_dyer_alley", "facing": "west", "stories": 2, "roof_style": "dormer", "wall_palette": "soot_brick", "awning": "", "stall": "", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_pat_fence",     "tex": "city_cottage_4c.png",          "rect": Rect2(3272.0, 464.0, 164.0, 134.0), "district": "patershol", "label": "Fence Alley Shack", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "timber_cottage", "facing": "west", "stories": 1, "roof_style": "pitched", "wall_palette": "plaster_timber", "awning": "crimson", "stall": "", "hoist": false, "balcony": false, "ivy": true},
		{"id": "bldg_pat_crimson",   "tex": "city_louvain_dyer_5b.png",     "rect": Rect2(2628.0, 848.0, 184.0, 150.0), "district": "patershol", "label": "Crimson Vat House", "sign": "cloth", "spos": Vector2.ZERO,
			"arch_style": "patershol_dyer_alley", "facing": "north", "stories": 2, "roof_style": "neck_gable", "wall_palette": "brick", "awning": "crimson", "stall": "cloth", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_pat_oven",      "tex": "city_bakery_5a.png",           "rect": Rect2(2880.0, 896.0, 180.0, 148.0), "district": "patershol", "label": "Patershol Bakehouse", "sign": "bread", "spos": Vector2.ZERO,
			"arch_style": "market_arcaded_shop", "facing": "north", "stories": 2, "roof_style": "stepped_center", "wall_palette": "brick", "awning": "ochre", "stall": "bread", "hoist": false, "balcony": false, "ivy": true},
		{"id": "bldg_pat_tailor",    "tex": "city_leuven_cottage_4c.png",   "rect": Rect2(3264.0, 868.0, 160.0, 132.0), "district": "patershol", "label": "Tailor's Corner", "sign": "cloth", "spos": Vector2.ZERO,
			"arch_style": "timber_cottage", "facing": "west", "stories": 1, "roof_style": "pitched", "wall_palette": "plaster_timber", "awning": "emerald", "stall": "", "hoist": false, "balcony": false, "ivy": false},

		# === 3. VRIJDAGMARKT GRAND BAZAAR & LIVESTOCK YARD (NE) ===
		{"id": "bldg_vrij_cloth",    "tex": "city_guild_7b.png",            "rect": Rect2(3640.0, 156.0, 240.0, 174.0), "district": "vrijdagmarkt", "label": "Clothiers' Exchange", "sign": "cloth", "spos": Vector2.ZERO,
			"arch_style": "market_arcaded_shop", "facing": "south", "stories": 3, "roof_style": "stepped_center", "wall_palette": "tracery", "awning": "emerald", "stall": "cloth", "hoist": true, "balcony": true, "ivy": false},
		{"id": "bldg_vrij_alderman", "tex": "city_manor_7a.png",            "rect": Rect2(3960.0, 148.0, 228.0, 170.0), "district": "vrijdagmarkt", "label": "Alderman's House", "sign": "scroll", "spos": Vector2.ZERO,
			"arch_style": "manor_twin_gable", "facing": "south", "stories": 3, "roof_style": "twin_gable", "wall_palette": "speklagen", "awning": "navy", "stall": "", "hoist": false, "balcony": true, "ivy": true},
		{"id": "bldg_vrij_baker",    "tex": "city_leuven_bakery_5a.png",    "rect": Rect2(4280.0, 164.0, 188.0, 154.0), "district": "vrijdagmarkt", "label": "Master Baker's Hall", "sign": "bread", "spos": Vector2.ZERO,
			"arch_style": "market_arcaded_shop", "facing": "south", "stories": 2, "roof_style": "bell_gable", "wall_palette": "brick", "awning": "crimson", "stall": "bread", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_vrij_inn",      "tex": "city_tavern_6a.png",           "rect": Rect2(4560.0, 156.0, 208.0, 168.0), "district": "vrijdagmarkt", "label": "The Golden Fleece Inn", "sign": "tankard", "spos": Vector2.ZERO,
			"arch_style": "market_arcaded_shop", "facing": "south", "stories": 3, "roof_style": "dormer", "wall_palette": "plaster_timber", "awning": "ochre", "stall": "herb", "hoist": false, "balcony": true, "ivy": true},
		{"id": "bldg_vrij_barn",     "tex": "bldg_feed_barn.png",           "rect": Rect2(5160.0, 176.0, 236.0, 172.0), "district": "vrijdagmarkt", "label": "Livestock Auction Barn", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "warehouse_hoist", "facing": "south", "stories": 2, "roof_style": "pitched", "wall_palette": "brick", "awning": "", "stall": "", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_vrij_apoth",    "tex": "city_house_4a.png",            "rect": Rect2(3556.0, 456.0, 168.0, 138.0), "district": "vrijdagmarkt", "label": "Bazaar Apothecary", "sign": "scroll", "spos": Vector2.ZERO,
			"arch_style": "market_arcaded_shop", "facing": "east", "stories": 2, "roof_style": "neck_gable", "wall_palette": "plaster_timber", "awning": "emerald", "stall": "herb", "hoist": false, "balcony": false, "ivy": true},
		{"id": "bldg_vrij_cheese",   "tex": "city_leuven_house_4b.png",     "rect": Rect2(3564.0, 740.0, 168.0, 138.0), "district": "vrijdagmarkt", "label": "Cheese Cellar House", "sign": "bread", "spos": Vector2.ZERO,
			"arch_style": "market_arcaded_shop", "facing": "east", "stories": 2, "roof_style": "stepped_center", "wall_palette": "speklagen", "awning": "ochre", "stall": "bread", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_vrij_factor",   "tex": "city_leuven_manor_7a.png",     "rect": Rect2(5200.0, 980.0, 216.0, 166.0), "district": "vrijdagmarkt", "label": "Caravan Factor's House", "sign": "scroll", "spos": Vector2.ZERO,
			"arch_style": "manor_twin_gable", "facing": "north", "stories": 3, "roof_style": "twin_gable", "wall_palette": "gobertange_stone", "awning": "navy", "stall": "", "hoist": true, "balcony": true, "ivy": false},
		{"id": "bldg_vrij_chandler", "tex": "city_house_4b.png",            "rect": Rect2(4480.0, 1060.0, 176.0, 142.0),"district": "vrijdagmarkt", "label": "Bazaar Chandler", "sign": "anchor", "spos": Vector2.ZERO,
			"arch_style": "market_arcaded_shop", "facing": "north", "stories": 2, "roof_style": "dormer", "wall_palette": "brick", "awning": "crimson", "stall": "fish", "hoist": false, "balcony": false, "ivy": true},

		# === 4. KORENLEI & GRASLEI TWIN RIVER QUAYS (Center) ===
		{"id": "bldg_koren_a1",      "tex": "bldg_ghent_guildhouse_a.png",  "rect": Rect2(2320.0, 1660.0, 176.0, 216.0),"district": "korenlei", "label": "Grain Measurers' Guild", "sign": "bread", "spos": Vector2.ZERO,
			"arch_style": "canal_guild_stepped", "facing": "east", "stories": 3, "roof_style": "stepped_center", "wall_palette": "brick", "awning": "crimson", "stall": "bread", "hoist": true, "balcony": true, "ivy": false},
		{"id": "bldg_koren_b1",      "tex": "bldg_ghent_guildhouse_b.png",  "rect": Rect2(2320.0, 1900.0, 176.0, 216.0),"district": "korenlei", "label": "Free Boatmen's Hall", "sign": "anchor", "spos": Vector2.ZERO,
			"arch_style": "canal_guild_bell", "facing": "east", "stories": 3, "roof_style": "bell_gable", "wall_palette": "gobertange_stone", "awning": "navy", "stall": "fish", "hoist": true, "balcony": false, "ivy": true},
		{"id": "bldg_koren_a2",      "tex": "bldg_ghent_guildhouse_a.png",  "rect": Rect2(2320.0, 2310.0, 176.0, 216.0),"district": "korenlei", "label": "Korenlei Staplehouse", "sign": "cloth", "spos": Vector2.ZERO,
			"arch_style": "canal_guild_neck", "facing": "east", "stories": 2, "roof_style": "neck_gable", "wall_palette": "speklagen", "awning": "ochre", "stall": "", "hoist": true, "balcony": true, "ivy": false},
		{"id": "bldg_gras_b1",       "tex": "bldg_ghent_guildhouse_b.png",  "rect": Rect2(2892.0, 1660.0, 176.0, 216.0),"district": "korenlei", "label": "Graslei Tollhouse", "sign": "scroll", "spos": Vector2.ZERO,
			"arch_style": "canal_guild_neck", "facing": "west", "stories": 3, "roof_style": "neck_gable", "wall_palette": "tracery", "awning": "emerald", "stall": "", "hoist": true, "balcony": true, "ivy": false},
		{"id": "bldg_gras_a1",       "tex": "bldg_ghent_guildhouse_a.png",  "rect": Rect2(2892.0, 1900.0, 176.0, 216.0),"district": "korenlei", "label": "Masons' Guildhall", "sign": "shield", "spos": Vector2.ZERO,
			"arch_style": "canal_guild_stepped", "facing": "west", "stories": 3, "roof_style": "stepped_center", "wall_palette": "gobertange_stone", "awning": "crimson", "stall": "cloth", "hoist": true, "balcony": false, "ivy": true},
		{"id": "bldg_gras_b2",       "tex": "bldg_ghent_guildhouse_b.png",  "rect": Rect2(2892.0, 2310.0, 176.0, 216.0),"district": "korenlei", "label": "Graslei Corn Exchange", "sign": "bread", "spos": Vector2.ZERO,
			"arch_style": "canal_guild_bell", "facing": "west", "stories": 2, "roof_style": "bell_gable", "wall_palette": "brick", "awning": "ochre", "stall": "bread", "hoist": true, "balcony": true, "ivy": false},

		# === 5. THE THREE TOWERS CIVIC HEART (Center-South) ===
		{"id": "bldg_vleeshuis",     "tex": "bldg_ghent_vleeshuis.png",     "rect": Rect2(3180.0, 1696.0, 288.0, 208.0),"district": "three_towers", "label": "Groot Vleeshuis", "sign": "VLEESHUIS", "spos": Vector2(3324.0, 1688.0),
			"arch_style": "landmark_vleeshuis", "facing": "south", "stories": 2, "roof_style": "dormer", "wall_palette": "gobertange_stone", "awning": "crimson", "stall": "fish", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_belfry",        "tex": "bldg_ghent_belfry.png",        "rect": Rect2(3220.0, 2060.0, 192.0, 352.0),"district": "three_towers", "label": "Ghent Belfry", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "landmark_belfry", "facing": "south", "stories": 3, "roof_style": "hipped_slate", "wall_palette": "tracery", "awning": "", "stall": "", "hoist": false, "balcony": true, "ivy": false},
		{"id": "bldg_st_bavo",       "tex": "bldg_ghent_st_bavo.png",       "rect": Rect2(3240.0, 2820.0, 320.0, 320.0),"district": "three_towers", "label": "St. Bavo's Cathedral", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "landmark_st_bavo", "facing": "west", "stories": 3, "roof_style": "hipped_slate", "wall_palette": "tracery", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": true},
		{"id": "bldg_chapter_house", "tex": "city_louvain_scholar_5a.png",  "rect": Rect2(2480.0, 2840.0, 184.0, 152.0),"district": "three_towers", "label": "Chapter Scriptorium", "sign": "scroll", "spos": Vector2.ZERO,
			"arch_style": "scholar_cloister", "facing": "east", "stories": 2, "roof_style": "dormer", "wall_palette": "speklagen", "awning": "", "stall": "", "hoist": false, "balcony": true, "ivy": true},
		{"id": "bldg_alder_cloth",   "tex": "city_manor_7a.png",            "rect": Rect2(2900.0, 3320.0, 220.0, 168.0),"district": "three_towers", "label": "Aldermen's Hall", "sign": "scroll", "spos": Vector2.ZERO,
			"arch_style": "manor_twin_gable", "facing": "west", "stories": 3, "roof_style": "twin_gable", "wall_palette": "brick", "awning": "navy", "stall": "", "hoist": false, "balcony": true, "ivy": false},
		{"id": "bldg_south_row_w",   "tex": "city_leuven_house_4b.png",     "rect": Rect2(2492.0, 3540.0, 172.0, 140.0),"district": "three_towers", "label": "Kortrijk Gate Inn", "sign": "tankard", "spos": Vector2.ZERO,
			"arch_style": "market_arcaded_shop", "facing": "east", "stories": 2, "roof_style": "bell_gable", "wall_palette": "speklagen", "awning": "ochre", "stall": "bread", "hoist": false, "balcony": false, "ivy": false},
		{"id": "bldg_south_row_e",   "tex": "city_house_4a.png",            "rect": Rect2(2920.0, 3560.0, 176.0, 142.0),"district": "three_towers", "label": "Civic Watch-House", "sign": "shield", "spos": Vector2.ZERO,
			"arch_style": "garrison_stone", "facing": "west", "stories": 2, "roof_style": "stepped_center", "wall_palette": "gobertange_stone", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": true},

		# === 6. FOUNDRY, BLACKSMITH & POWDER ROW (W-Mid) ===
		{"id": "bldg_master_forge",  "tex": "bldg_ghent_foundry.png",       "rect": Rect2(660.0, 1920.0, 248.0, 198.0), "district": "foundry_row", "label": "Master Smith's Forge", "sign": "MASTER FORGE", "spos": Vector2(784.0, 1912.0),
			"arch_style": "landmark_foundry", "facing": "south", "stories": 2, "roof_style": "dormer", "wall_palette": "soot_brick", "awning": "", "stall": "", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_bell_shed",     "tex": "bldg_louvain_foundry.png",     "rect": Rect2(1040.0, 1900.0, 212.0, 172.0),"district": "foundry_row", "label": "Copper Boiler & Bell Shed", "sign": "shield", "spos": Vector2.ZERO,
			"arch_style": "foundry_shed", "facing": "south", "stories": 2, "roof_style": "stepped_center", "wall_palette": "soot_brick", "awning": "", "stall": "", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_powder_depot",  "tex": "building_warehouse.png",       "rect": Rect2(196.0, 1720.0, 252.0, 170.0), "district": "foundry_row", "label": "Powder & Saltpeter Depot", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "warehouse_hoist", "facing": "east", "stories": 2, "roof_style": "hipped_slate", "wall_palette": "soot_brick", "awning": "", "stall": "", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_ropewalk",      "tex": "building_ropewalk.png",        "rect": Rect2(196.0, 2500.0, 420.0, 144.0), "district": "foundry_row", "label": "Ghent Ropewalk", "sign": "anchor", "spos": Vector2.ZERO,
			"arch_style": "warehouse_hoist", "facing": "north", "stories": 1, "roof_style": "dormer", "wall_palette": "plaster_timber", "awning": "", "stall": "", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_powder_watch",  "tex": "city_garrison_7c.png",         "rect": Rect2(1580.0, 1740.0, 228.0, 166.0),"district": "foundry_row", "label": "Powder Row Watch-Post", "sign": "shield", "spos": Vector2.ZERO,
			"arch_style": "garrison_stone", "facing": "west", "stories": 2, "roof_style": "dormer", "wall_palette": "tracery", "awning": "", "stall": "", "hoist": false, "balcony": true, "ivy": false},
		{"id": "bldg_ingot_store",   "tex": "building_warehouse.png",       "rect": Rect2(920.0, 2480.0, 248.0, 166.0), "district": "foundry_row", "label": "Iron Ingot Warehouse", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "warehouse_hoist", "facing": "north", "stories": 2, "roof_style": "stepped_center", "wall_palette": "brick", "awning": "", "stall": "", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_smelter_row",   "tex": "city_leuven_house_4a.png",     "rect": Rect2(1560.0, 2340.0, 172.0, 142.0),"district": "foundry_row", "label": "Smelter's Tenement", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "foundry_shed", "facing": "west", "stories": 2, "roof_style": "pitched", "wall_palette": "soot_brick", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": false},
		{"id": "bldg_collier_shack", "tex": "city_cottage_4c.png",          "rect": Rect2(1800.0, 2380.0, 162.0, 134.0),"district": "foundry_row", "label": "Collier's Yard", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "timber_cottage", "facing": "north", "stories": 1, "roof_style": "pitched", "wall_palette": "plaster_timber", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": true},

		# === 7. ST. ELISABETH BEGUINAGE & APOTHECARY CLOISTER (E-Mid) ===
		{"id": "bldg_beg_mother",    "tex": "bldg_beguinage_court.png",     "rect": Rect2(4552.0, 1860.0, 268.0, 216.0),"district": "beguinage", "label": "St. Elisabeth Motherhouse", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "landmark_beguinage", "facing": "south", "stories": 2, "roof_style": "dormer", "wall_palette": "speklagen", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": true},
		{"id": "bldg_beg_dorm_w",    "tex": "city_leuven_begijnhof_5a.png", "rect": Rect2(4040.0, 1900.0, 200.0, 162.0),"district": "beguinage", "label": "West Cloister Dormitory", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "beguinage_almshouse", "facing": "east", "stories": 2, "roof_style": "stepped_center", "wall_palette": "brick", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": true},
		{"id": "bldg_beg_apoth_e",   "tex": "city_leuven_begijnhof_5a.png", "rect": Rect2(5120.0, 1900.0, 200.0, 162.0),"district": "beguinage", "label": "Apothecary Dispensary", "sign": "scroll", "spos": Vector2.ZERO,
			"arch_style": "beguinage_almshouse", "facing": "west", "stories": 2, "roof_style": "bell_gable", "wall_palette": "speklagen", "awning": "emerald", "stall": "herb", "hoist": false, "balcony": false, "ivy": true},
		{"id": "bldg_beg_herbs_w",   "tex": "city_leuven_cottage_4c.png",   "rect": Rect2(4060.0, 2680.0, 168.0, 136.0),"district": "beguinage", "label": "Herb-Dryer's Cottage", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "beguinage_almshouse", "facing": "north", "stories": 1, "roof_style": "pitched", "wall_palette": "plaster_timber", "awning": "", "stall": "herb", "hoist": false, "balcony": false, "ivy": true},
		{"id": "bldg_beg_lace_e",    "tex": "city_leuven_cottage_4c.png",   "rect": Rect2(5140.0, 2660.0, 168.0, 136.0),"district": "beguinage", "label": "Lace-Makers' Cottage", "sign": "cloth", "spos": Vector2.ZERO,
			"arch_style": "beguinage_almshouse", "facing": "north", "stories": 1, "roof_style": "dormer", "wall_palette": "plaster_timber", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": true},
		{"id": "bldg_beg_infirmary", "tex": "city_louvain_scholar_5a.png",  "rect": Rect2(4580.0, 2660.0, 192.0, 156.0),"district": "beguinage", "label": "Cloister Infirmary", "sign": "scroll", "spos": Vector2.ZERO,
			"arch_style": "scholar_cloister", "facing": "north", "stories": 2, "roof_style": "hipped_slate", "wall_palette": "gobertange_stone", "awning": "", "stall": "", "hoist": false, "balcony": true, "ivy": true},

		# === 8. GUILD-PIT ARENA & TOURNAMENT YARD (SW) ===
		{"id": "bldg_pit_hall",      "tex": "city_guild_7b.png",            "rect": Rect2(760.0, 3020.0, 240.0, 174.0), "district": "guild_pit", "label": "Guild-Pit Champions' Hall", "sign": "GUILD PIT", "spos": Vector2(880.0, 3012.0),
			"arch_style": "manor_twin_gable", "facing": "south", "stories": 3, "roof_style": "twin_gable", "wall_palette": "brick", "awning": "crimson", "stall": "", "hoist": false, "balcony": true, "ivy": false},
		{"id": "bldg_pit_tavern",    "tex": "city_tavern_6a.png",           "rect": Rect2(1660.0, 3020.0, 208.0, 166.0),"district": "guild_pit", "label": "The Broken Buckler Alehouse", "sign": "tankard", "spos": Vector2.ZERO,
			"arch_style": "market_arcaded_shop", "facing": "south", "stories": 2, "roof_style": "dormer", "wall_palette": "plaster_timber", "awning": "ochre", "stall": "bread", "hoist": false, "balcony": true, "ivy": true},
		{"id": "bldg_pit_armory",    "tex": "building_outpost.png",         "rect": Rect2(220.0, 3140.0, 200.0, 156.0), "district": "guild_pit", "label": "Gladiators' Armoury", "sign": "shield", "spos": Vector2.ZERO,
			"arch_style": "garrison_stone", "facing": "east", "stories": 2, "roof_style": "hipped_slate", "wall_palette": "soot_brick", "awning": "", "stall": "", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_pit_stables",   "tex": "bldg_feed_barn.png",           "rect": Rect2(220.0, 3500.0, 232.0, 168.0), "district": "guild_pit", "label": "Tourney Stables", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "warehouse_hoist", "facing": "east", "stories": 1, "roof_style": "pitched", "wall_palette": "brick", "awning": "", "stall": "", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_pit_tinker",    "tex": "city_house_4b.png",            "rect": Rect2(1680.0, 3520.0, 176.0, 142.0),"district": "guild_pit", "label": "Wager-Clerk's House", "sign": "scroll", "spos": Vector2.ZERO,
			"arch_style": "patershol_jettied", "facing": "west", "stories": 2, "roof_style": "neck_gable", "wall_palette": "speklagen", "awning": "navy", "stall": "", "hoist": false, "balcony": false, "ivy": false},
		{"id": "bldg_pit_mason",     "tex": "city_louvain_mason_4a.png",    "rect": Rect2(1020.0, 3920.0, 172.0, 140.0),"district": "guild_pit", "label": "South Bleacher Shed", "sign": "", "spos": Vector2.ZERO,
			"arch_style": "foundry_shed", "facing": "north", "stories": 1, "roof_style": "pitched", "wall_palette": "gobertange_stone", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": true},

		# === 9. SCHELDT SMUGGLER DOCKS & THE GHENT VAULT (SE) ===
		{"id": "bldg_ghent_vault",   "tex": "bldg_bruges_keep.png",         "rect": Rect2(4812.0, 3260.0, 300.0, 240.0),"district": "scheldt_vault", "label": "The Ghent Vault (Inquisitor-Seized)", "sign": "GHENT VAULT", "spos": Vector2(4962.0, 3252.0),
			"arch_style": "landmark_vault", "facing": "south", "stories": 3, "roof_style": "hipped_slate", "wall_palette": "gobertange_stone", "awning": "", "stall": "", "hoist": false, "balcony": true, "ivy": false},
		{"id": "bldg_vault_garr",    "tex": "city_garrison_7c.png",         "rect": Rect2(3940.0, 3140.0, 224.0, 164.0),"district": "scheldt_vault", "label": "Scheldt Customs Watch", "sign": "shield", "spos": Vector2.ZERO,
			"arch_style": "garrison_stone", "facing": "west", "stories": 2, "roof_style": "dormer", "wall_palette": "tracery", "awning": "", "stall": "", "hoist": false, "balcony": false, "ivy": false},
		{"id": "bldg_smug_whse1",    "tex": "building_warehouse.png",       "rect": Rect2(3940.0, 3440.0, 244.0, 166.0),"district": "scheldt_vault", "label": "Smuggler's Salt Warehouse", "sign": "anchor", "spos": Vector2.ZERO,
			"arch_style": "warehouse_hoist", "facing": "south", "stories": 2, "roof_style": "stepped_center", "wall_palette": "soot_brick", "awning": "", "stall": "fish", "hoist": true, "balcony": false, "ivy": false},
		{"id": "bldg_smug_den",      "tex": "city_leuven_tavern_6a.png",    "rect": Rect2(5380.0, 3460.0, 196.0, 158.0),"district": "scheldt_vault", "label": "The Bilge Rat Dockhouse", "sign": "tankard", "spos": Vector2.ZERO,
			"arch_style": "patershol_dyer_alley", "facing": "south", "stories": 2, "roof_style": "bell_gable", "wall_palette": "plaster_timber", "awning": "crimson", "stall": "", "hoist": false, "balcony": true, "ivy": true},
		{"id": "bldg_vault_boat",    "tex": "city_cottage_4c.png",          "rect": Rect2(5060.0, 4052.0, 160.0, 132.0),"district": "scheldt_vault", "label": "South Scheldt Boathouse", "sign": "anchor", "spos": Vector2.ZERO,
			"arch_style": "timber_cottage", "facing": "north", "stories": 1, "roof_style": "pitched", "wall_palette": "plaster_timber", "awning": "", "stall": "", "hoist": true, "balcony": false, "ivy": false},

		# === 10. GATEHOUSES & CARAVAN APPROACHES ===
		{"id": "bldg_west_customs",  "tex": "building_outpost.png",         "rect": Rect2(164.0, 1220.0, 184.0, 144.0), "district": "gatehouses", "label": "Brugsepoort Customs", "sign": "shield", "spos": Vector2.ZERO,
			"arch_style": "garrison_stone", "facing": "south", "stories": 2, "roof_style": "hipped_slate", "wall_palette": "gobertange_stone", "awning": "navy", "stall": "", "hoist": false, "balcony": false, "ivy": false},
		{"id": "bldg_east_toll",     "tex": "city_house_4a.png",            "rect": Rect2(5260.0, 1648.0, 176.0, 142.0),"district": "gatehouses", "label": "Brabantpoort Tollhouse", "sign": "scroll", "spos": Vector2.ZERO,
			"arch_style": "garrison_stone", "facing": "north", "stories": 2, "roof_style": "stepped_center", "wall_palette": "speklagen", "awning": "ochre", "stall": "", "hoist": false, "balcony": true, "ivy": true},
	]


static func get_stalls() -> Array[Dictionary]:
	# 6 distinct Vrijdagmarkt artisan stalls arranged around the Grand Bazaar square
	return [
		{
			"id": "stall_baker", "kind": "baker", "name": "Rye & Honey Bakery", "vendor_name": "Baker Hendrik",
			"tex": "prop_stall_food.png", "rect": Rect2(3880.0, 460.0, 88.0, 62.0), "pos": Vector2(3924.0, 526.0),
			"item_name": "Warm Spiced Rye Loaf", "price": 4, "awning_color": Color(0.84, 0.56, 0.24),
		},
		{
			"id": "stall_butcher", "kind": "butcher", "name": "Vleeshuis Smoked Meats", "vendor_name": "Butcher Claas",
			"tex": "prop_stall_food.png", "rect": Rect2(4240.0, 460.0, 88.0, 62.0), "pos": Vector2(4284.0, 526.0),
			"item_name": "Ghent Smoked Ham", "price": 7, "awning_color": Color(0.76, 0.24, 0.22),
		},
		{
			"id": "stall_alchemist", "kind": "alchemist", "name": "Tinctures & Brimstone", "vendor_name": "Apothecary Lieven",
			"tex": "prop_stall_gear.png", "rect": Rect2(4600.0, 460.0, 88.0, 62.0), "pos": Vector2(4644.0, 526.0),
			"item_name": "Alchemical Oil Flask", "price": 10, "awning_color": Color(0.32, 0.54, 0.68),
		},
		{
			"id": "stall_blacksmith", "kind": "blacksmith", "name": "Ironware & Bolts", "vendor_name": "Smith's Factor",
			"tex": "prop_stall_gear.png", "rect": Rect2(3880.0, 760.0, 88.0, 62.0), "pos": Vector2(3924.0, 826.0),
			"item_name": "Tempered Grapple Hook", "price": 12, "awning_color": Color(0.42, 0.44, 0.48),
		},
		{
			"id": "stall_cheese", "kind": "cheese", "name": "Flemish Wheel & Curd", "vendor_name": "Cheese-Wife Griet",
			"tex": "prop_stall_food.png", "rect": Rect2(4240.0, 760.0, 88.0, 62.0), "pos": Vector2(4284.0, 826.0),
			"item_name": "Aged Ghent Cheese Wheel", "price": 6, "awning_color": Color(0.90, 0.78, 0.30),
		},
		{
			"id": "stall_clothier", "kind": "clothier", "name": "Scarlet Broadcloth", "vendor_name": "Draper Boudewijn",
			"tex": "prop_stall_gear.png", "rect": Rect2(4600.0, 760.0, 88.0, 62.0), "pos": Vector2(4644.0, 826.0),
			"item_name": "Dyed Wool Cloak Bolt", "price": 9, "awning_color": Color(0.58, 0.24, 0.54),
		},
	]


static func get_props() -> Array[Dictionary]:
	return [
		# === 1. GRAVENSTEEN FORTRESS ===
		{"tex": "prop_evidence_chest.png",   "rect": Rect2(1012.0, 824.0, 42.0, 36.0),  "solid": true,  "cover": false, "kind": "evidence_chest"},
		{"tex": "prop_dragon_vent_grate.png","rect": Rect2(360.0, 608.0, 44.0, 36.0),   "solid": false, "cover": false, "kind": "culvert"},
		{"tex": "prop_winch_post.png",       "rect": Rect2(632.0, 948.0, 36.0, 44.0),   "solid": true,  "cover": false, "kind": "drawbridge_winch"},
		{"tex": "prop_ballista_wagon.png",   "rect": Rect2(952.0, 488.0, 78.0, 50.0),   "solid": true,  "cover": true},
		{"tex": "prop_ballista_wagon.png",   "rect": Rect2(316.0, 464.0, 78.0, 50.0),   "solid": true,  "cover": true},
		{"tex": "prop_garrison_rack.png",    "rect": Rect2(336.0, 848.0, 50.0, 36.0),   "solid": true,  "cover": false},
		{"tex": "prop_garrison_rack.png",    "rect": Rect2(432.0, 848.0, 50.0, 36.0),   "solid": true,  "cover": false},
		{"tex": "prop_iron_chain_wagon.png", "rect": Rect2(812.0, 868.0, 96.0, 62.0),   "solid": true,  "cover": true},
		{"tex": "prop_crate.png",            "rect": Rect2(560.0, 772.0, 36.0, 36.0),   "solid": true,  "cover": true},
		{"tex": "prop_barrel.png",           "rect": Rect2(604.0, 774.0, 34.0, 34.0),   "solid": true,  "cover": true},

		# === 2. PATERSHOL WEAVERS' & SMUGGLERS' QUARTER ===
		{"tex": "prop_tavern_sign.png",      "rect": Rect2(2804.0, 548.0, 36.0, 42.0),  "solid": false, "cover": false, "kind": "tavern_sign"},
		{"tex": "prop_dye_vat.png",          "rect": Rect2(1756.0, 360.0, 42.0, 36.0),  "solid": true,  "cover": false, "kind": "dye_vat"},
		{"tex": "prop_dye_vat.png",          "rect": Rect2(1808.0, 360.0, 42.0, 36.0),  "solid": true,  "cover": false, "kind": "dye_vat"},
		{"tex": "prop_dye_vat_red.png",      "rect": Rect2(2644.0, 1008.0, 38.0, 34.0), "solid": true,  "cover": false, "kind": "dye_vat"},
		{"tex": "prop_dye_vat_blue.png",     "rect": Rect2(2692.0, 1008.0, 38.0, 34.0), "solid": true,  "cover": false, "kind": "dye_vat"},
		{"tex": "prop_dye_vat.png",          "rect": Rect2(2740.0, 1008.0, 42.0, 36.0), "solid": true,  "cover": false, "kind": "dye_vat"},
		{"tex": "prop_cloth_bales.png",      "rect": Rect2(1520.0, 348.0, 50.0, 36.0),  "solid": true,  "cover": false},
		{"tex": "prop_cloth_bales.png",      "rect": Rect2(1988.0, 624.0, 50.0, 36.0),  "solid": true,  "cover": false},
		{"tex": "prop_cloth_bales.png",      "rect": Rect2(2892.0, 332.0, 50.0, 36.0),  "solid": true,  "cover": false},
		{"tex": "prop_tavern_table.png",     "rect": Rect2(2856.0, 620.0, 54.0, 38.0),  "solid": true,  "cover": false},
		{"tex": "prop_ale_barrel_rack.png",  "rect": Rect2(3012.0, 612.0, 46.0, 36.0),  "solid": true,  "cover": false},
		{"tex": "prop_crate.png",            "rect": Rect2(3324.0, 612.0, 36.0, 36.0),  "solid": true,  "cover": true},
		{"tex": "prop_barrel.png",           "rect": Rect2(3368.0, 614.0, 34.0, 34.0),  "solid": true,  "cover": true},
		{"tex": "prop_brick_bread_oven.png", "rect": Rect2(3072.0, 948.0, 52.0, 44.0),  "solid": true,  "cover": true},
		{"tex": "prop_lime_tree.png",        "rect": Rect2(2944.0, 668.0, 62.0, 78.0),  "solid": true,  "cover": false},

		# === 3. VRIJDAGMARKT GRAND BAZAAR & LIVESTOCK YARD ===
		{"tex": "prop_winch_post.png",       "rect": Rect2(4380.0, 616.0, 36.0, 46.0),  "solid": true,  "cover": false, "kind": "alarm_bell_post"},
		{"tex": "prop_wine_cask_cart.png",   "rect": Rect2(4040.0, 624.0, 68.0, 46.0),  "solid": true,  "cover": true},
		{"tex": "prop_tent_tan.png",         "rect": Rect2(3648.0, 996.0, 74.0, 54.0),  "solid": true,  "cover": true,  "kind": "wager_booth"},
		{"tex": "prop_hay_bale.png",         "rect": Rect2(3964.0, 1044.0, 38.0, 32.0), "solid": true,  "cover": false, "kind": "wager_target"},
		{"tex": "prop_hay_bale.png",         "rect": Rect2(3964.0, 1096.0, 38.0, 32.0), "solid": true,  "cover": false, "kind": "wager_target"},
		{"tex": "prop_water_trough.png",     "rect": Rect2(5180.0, 448.0, 52.0, 30.0),  "solid": true,  "cover": false},
		{"tex": "prop_hay_bale.png",         "rect": Rect2(5390.0, 456.0, 38.0, 32.0),  "solid": true,  "cover": false},
		# Livestock Pen Wooden Fences (gate opening on west side at y:620..700)
		{"tex": "prop_fence_h.png",          "rect": Rect2(5120.0, 412.0, 190.0, 20.0), "solid": true,  "cover": false},
		{"tex": "prop_fence_h.png",          "rect": Rect2(5310.0, 412.0, 190.0, 20.0), "solid": true,  "cover": false},
		{"tex": "prop_fence_h.png",          "rect": Rect2(5120.0, 872.0, 190.0, 20.0), "solid": true,  "cover": false},
		{"tex": "prop_fence_h.png",          "rect": Rect2(5310.0, 872.0, 190.0, 20.0), "solid": true,  "cover": false},
		{"tex": "prop_fence_v.png",          "rect": Rect2(5116.0, 432.0, 20.0, 188.0), "solid": true,  "cover": false},
		{"tex": "prop_fence_v.png",          "rect": Rect2(5116.0, 700.0, 20.0, 172.0), "solid": true,  "cover": false},
		{"tex": "prop_fence_v.png",          "rect": Rect2(5484.0, 432.0, 20.0, 440.0), "solid": true,  "cover": false},
		{"tex": "prop_lime_tree.png",        "rect": Rect2(3780.0, 360.0, 60.0, 76.0),  "solid": true,  "cover": false},
		{"tex": "prop_lime_tree.png",        "rect": Rect2(4920.0, 360.0, 60.0, 76.0),  "solid": true,  "cover": false},

		# === 4. KORENLEI & GRASLEI TWIN RIVER QUAYS ===
		{"tex": "prop_ghent_crane.png",      "rect": Rect2(2480.0, 1364.0, 92.0, 104.0),"solid": true,  "cover": true,  "kind": "harbour_crane"},
		{"tex": "prop_herring_bucket.png",   "rect": Rect2(2556.0, 1740.0, 30.0, 30.0), "solid": true,  "cover": false},
		{"tex": "prop_herring_bucket.png",   "rect": Rect2(2816.0, 1740.0, 30.0, 30.0), "solid": true,  "cover": false},
		{"tex": "prop_rope_coil.png",        "rect": Rect2(2568.0, 2040.0, 32.0, 32.0), "solid": false, "cover": false},
		{"tex": "prop_rope_coil.png",        "rect": Rect2(2812.0, 2360.0, 32.0, 32.0), "solid": false, "cover": false},
		{"tex": "prop_crate.png",            "rect": Rect2(2540.0, 2340.0, 36.0, 36.0), "solid": true,  "cover": true},
		{"tex": "prop_barrel.png",           "rect": Rect2(2808.0, 2040.0, 34.0, 34.0), "solid": true,  "cover": true},

		# === 5. THE THREE TOWERS CIVIC HEART ===
		{"tex": "prop_noticeboard.png",      "rect": Rect2(3024.0, 2460.0, 44.0, 52.0), "solid": true,  "cover": false, "kind": "wanted_board"},
		{"tex": "prop_stone_fountain.png",   "rect": Rect2(2924.0, 2828.0, 72.0, 64.0), "solid": true,  "cover": false, "kind": "fountain"},
		{"tex": "prop_church_pulpit.png",    "rect": Rect2(3140.0, 2980.0, 88.0, 54.0), "solid": true,  "cover": true},
		{"tex": "prop_cloth_bales.png",      "rect": Rect2(3200.0, 1924.0, 48.0, 34.0), "solid": true,  "cover": false},
		{"tex": "prop_tavern_table.png",     "rect": Rect2(3380.0, 1928.0, 52.0, 36.0), "solid": true,  "cover": false},
		{"tex": "prop_lime_tree.png",        "rect": Rect2(3108.0, 2448.0, 60.0, 76.0), "solid": true,  "cover": false},
		{"tex": "prop_lime_tree.png",        "rect": Rect2(3460.0, 2448.0, 60.0, 76.0), "solid": true,  "cover": false},

		# === 6. FOUNDRY, BLACKSMITH & POWDER ROW (W-Mid) ===
		{"tex": "prop_anvil_forge.png",      "rect": Rect2(740.0, 2140.0, 48.0, 36.0),  "solid": true,  "cover": false, "kind": "anvil_forge"},
		{"tex": "prop_foundry_gantry.png",   "rect": Rect2(1060.0, 2088.0, 84.0, 64.0), "solid": true,  "cover": true,  "kind": "scaffold"},
		{"tex": "prop_mason_yard.png",       "rect": Rect2(1188.0, 2104.0, 68.0, 48.0), "solid": true,  "cover": true,  "kind": "scaffold"},
		{"tex": "prop_bell_mould.png",       "rect": Rect2(944.0, 2092.0, 46.0, 40.0),  "solid": true,  "cover": false, "kind": "copper_boiler"},
		{"tex": "prop_iron_chain_wagon.png", "rect": Rect2(316.0, 1920.0, 96.0, 62.0),  "solid": true,  "cover": true,  "kind": "coal_cart"},
		{"tex": "prop_iron_chain_wagon.png", "rect": Rect2(800.0, 2680.0, 96.0, 62.0),  "solid": true,  "cover": true,  "kind": "coal_cart"},
		{"tex": "prop_rope_windlass.png",    "rect": Rect2(240.0, 2660.0, 48.0, 38.0),  "solid": true,  "cover": false},
		{"tex": "prop_rope_windlass.png",    "rect": Rect2(540.0, 2660.0, 48.0, 38.0),  "solid": true,  "cover": false},
		{"tex": "prop_garrison_rack.png",    "rect": Rect2(1620.0, 1920.0, 50.0, 36.0), "solid": true,  "cover": false},

		# === 7. ST. ELISABETH BEGUINAGE & APOTHECARY CLOISTER (E-Mid) ===
		{"tex": "prop_stone_fountain.png",   "rect": Rect2(4644.0, 2288.0, 72.0, 64.0), "solid": true,  "cover": false, "kind": "fountain"},
		{"tex": "prop_dragon_vent_grate.png","rect": Rect2(4812.0, 2820.0, 44.0, 36.0), "solid": false, "cover": false, "kind": "culvert"},
		{"tex": "prop_mess_table.png",       "rect": Rect2(4492.0, 2348.0, 56.0, 32.0), "solid": true,  "cover": false, "kind": "rest_bench"},
		{"tex": "prop_herb_planter.png",     "rect": Rect2(4220.0, 2140.0, 54.0, 36.0), "solid": true,  "cover": false},
		{"tex": "prop_herb_planter.png",     "rect": Rect2(4300.0, 2140.0, 54.0, 36.0), "solid": true,  "cover": false},
		{"tex": "prop_herb_planter.png",     "rect": Rect2(5020.0, 2140.0, 54.0, 36.0), "solid": true,  "cover": false},
		{"tex": "prop_herb_planter.png",     "rect": Rect2(5100.0, 2140.0, 54.0, 36.0), "solid": true,  "cover": false},
		{"tex": "prop_drying_herbs.png",     "rect": Rect2(4240.0, 2560.0, 58.0, 44.0), "solid": true,  "cover": true},
		{"tex": "prop_drying_herbs.png",     "rect": Rect2(5020.0, 2560.0, 58.0, 44.0), "solid": true,  "cover": true},
		{"tex": "prop_herb_cauldron.png",    "rect": Rect2(5180.0, 2080.0, 42.0, 42.0), "solid": true,  "cover": false},
		{"tex": "prop_pine_tree.png",        "rect": Rect2(4040.0, 2240.0, 72.0, 96.0), "solid": true,  "cover": false},
		{"tex": "prop_pine_tree.png",        "rect": Rect2(5340.0, 2240.0, 72.0, 96.0), "solid": true,  "cover": false},

		# === 8. GUILD-PIT ARENA & TOURNAMENT YARD (SW) ===
		# Wooden arena fences framing GUILD_PIT_RING_RECT with wide N & E entries
		{"tex": "prop_fence_h.png",          "rect": Rect2(760.0, 3360.0, 170.0, 20.0), "solid": true,  "cover": false},
		{"tex": "prop_fence_h.png",          "rect": Rect2(1090.0, 3360.0, 170.0, 20.0),"solid": true,  "cover": false},
		{"tex": "prop_fence_h.png",          "rect": Rect2(760.0, 3740.0, 250.0, 20.0), "solid": true,  "cover": false},
		{"tex": "prop_fence_h.png",          "rect": Rect2(1010.0, 3740.0, 250.0, 20.0),"solid": true,  "cover": false},
		{"tex": "prop_fence_v.png",          "rect": Rect2(740.0, 3380.0, 20.0, 360.0), "solid": true,  "cover": false},
		{"tex": "prop_fence_v.png",          "rect": Rect2(1260.0, 3380.0, 20.0, 130.0),"solid": true,  "cover": false},
		{"tex": "prop_fence_v.png",          "rect": Rect2(1260.0, 3610.0, 20.0, 130.0),"solid": true,  "cover": false},
		{"tex": "prop_garrison_rack.png",    "rect": Rect2(660.0, 3440.0, 50.0, 36.0),  "solid": true,  "cover": false},
		{"tex": "prop_garrison_rack.png",    "rect": Rect2(660.0, 3540.0, 50.0, 36.0),  "solid": true,  "cover": false},
		{"tex": "prop_tent_green.png",       "rect": Rect2(1320.0, 3380.0, 76.0, 56.0), "solid": true,  "cover": true,  "kind": "arena_promoter_booth"},
		{"tex": "prop_ale_barrel_rack.png",  "rect": Rect2(1680.0, 3204.0, 46.0, 36.0), "solid": true,  "cover": false},
		{"tex": "prop_tavern_table.png",     "rect": Rect2(1760.0, 3204.0, 54.0, 38.0), "solid": true,  "cover": false},

		# === 9. SCHELDT SMUGGLER DOCKS & THE GHENT VAULT (SE) ===
		{"tex": "prop_dragon_vent_grate.png","rect": Rect2(4938.0, 3742.0, 44.0, 36.0), "solid": false, "cover": false, "kind": "vault_culvert"},
		{"tex": "prop_evidence_chest.png",   "rect": Rect2(4940.0, 3520.0, 42.0, 36.0), "solid": true,  "cover": false, "kind": "vault_ledger_chest"},
		{"tex": "prop_garrison_rack.png",    "rect": Rect2(4680.0, 3560.0, 50.0, 36.0), "solid": true,  "cover": false},
		{"tex": "prop_garrison_rack.png",    "rect": Rect2(5180.0, 3560.0, 50.0, 36.0), "solid": true,  "cover": false},
		{"tex": "prop_crate.png",            "rect": Rect2(4220.0, 3520.0, 36.0, 36.0), "solid": true,  "cover": true},
		{"tex": "prop_barrel.png",           "rect": Rect2(4264.0, 3520.0, 34.0, 34.0), "solid": true,  "cover": true},
		{"tex": "prop_rope_coil.png",        "rect": Rect2(4420.0, 3856.0, 32.0, 32.0), "solid": false, "cover": false},

		# === 10. GATEHOUSE CARAVAN PROPS ===
		{"tex": "prop_wine_cask_cart.png",   "rect": Rect2(5320.0, 1440.0, 66.0, 44.0), "solid": true,  "cover": true},
		{"tex": "prop_hay_bale.png",         "rect": Rect2(260.0, 1612.0, 38.0, 32.0),  "solid": true,  "cover": false},
		{"tex": "prop_tent_tan.png",         "rect": Rect2(5260.0, 1812.0, 76.0, 56.0), "solid": true,  "cover": true},
	]


static func get_oil_slicks() -> Array[Dictionary]:
	# Flammable ground oil slicks for TOTK fire & powder-keg chain reactions
	return [
		{"id": "oil_powder_depot", "pos": Vector2(360.0, 2020.0),  "radius": 68.0, "district": "foundry_row"},
		{"id": "oil_forge_alley",  "pos": Vector2(880.0, 2220.0),  "radius": 60.0, "district": "foundry_row"},
		{"id": "oil_bell_yard",    "pos": Vector2(1140.0, 2220.0), "radius": 58.0, "district": "foundry_row"},
		{"id": "oil_vault_breach", "pos": Vector2(4520.0, 3480.0), "radius": 56.0, "district": "scheldt_vault"},
		{"id": "oil_korenlei_dock","pos": Vector2(2568.0, 1480.0), "radius": 48.0, "district": "korenlei"},
		{"id": "oil_patershol_vat","pos": Vector2(2720.0, 1060.0), "radius": 46.0, "district": "patershol"},
	]


static func get_sandbox_props() -> Array[Dictionary]:
	# Dynamic TOTK physics props passed into SandboxPhysicsHelper.spawn_prop(...)
	return [
		# Gravensteen
		{"id": "gh_grav_keg",     "kind": "powder_keg",  "name": "Garrison Powder Keg",  "tex": "prop_barrel.png",       "pos": Vector2(620.0, 660.0),  "weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.54, 0.40), "owner_faction": "inquisitor"},
		{"id": "gh_grav_chalice", "kind": "candlestick", "name": "Bailiff's Silver Seal","tex": "prop_altar_candle.png", "pos": Vector2(1072.0, 844.0), "weight": 0.7, "flammable": false, "shiny_value": 25, "owner_faction": "inquisitor"},
		# Patershol
		{"id": "gh_pat_dye1",     "kind": "barrel",      "name": "Indigo Dye Cask",      "tex": "prop_dye_vat.png",      "pos": Vector2(1876.0, 396.0), "weight": 1.3, "flammable": true, "tint": Color(0.76, 0.84, 1.0), "owner_faction": "merchant"},
		{"id": "gh_pat_ale",      "kind": "barrel",      "name": "Crooked Loom Ale Keg", "tex": "prop_barrel.png",       "pos": Vector2(2940.0, 648.0), "weight": 1.3, "flammable": true, "owner_faction": "smuggler"},
		{"id": "gh_pat_crate",    "kind": "crate",       "name": "Contraband Silk Crate","tex": "prop_crate.png",        "pos": Vector2(3336.0, 664.0), "weight": 1.1, "flammable": true, "shiny_value": 18, "owner_faction": "smuggler"},
		# Vrijdagmarkt
		{"id": "gh_vrij_bread",   "kind": "bread_loaf",  "name": "Spiced Rye Loaf",      "tex": "prop_bread_loaf.png",   "pos": Vector2(3976.0, 544.0), "weight": 0.6, "flammable": true, "owner_faction": "merchant", "owner_id": "npc_vrij_baker"},
		{"id": "gh_vrij_ham",     "kind": "meat_cut",    "name": "Smoked Ghent Ham",     "tex": "prop_mutton_joint.png", "pos": Vector2(4336.0, 544.0), "weight": 0.8, "flammable": true, "owner_faction": "merchant", "owner_id": "npc_vrij_butcher"},
		{"id": "gh_vrij_cheese",  "kind": "cheese_wheel","name": "Aged Cheese Wheel",    "tex": "prop_mutton_joint.png", "pos": Vector2(4336.0, 844.0), "weight": 0.9, "flammable": true, "owner_faction": "merchant", "owner_id": "npc_vrij_cheese"},
		{"id": "gh_vrij_oil",     "kind": "oil_keg",     "name": "Alchemist Lamp Oil",   "tex": "prop_barrel.png",       "pos": Vector2(4698.0, 544.0), "weight": 1.2, "flammable": true, "explosive": true, "tint": Color(0.98, 0.72, 0.36), "owner_faction": "merchant", "owner_id": "npc_vrij_alchemist"},
		{"id": "gh_vrij_wager_cr","kind": "crate",       "name": "Wager Throw Crate",    "tex": "prop_crate.png",        "pos": Vector2(3744.0, 1068.0),"weight": 1.0, "flammable": true},
		{"id": "gh_vrij_hay",     "kind": "hay_bale",    "name": "Dry Auction Hay",      "tex": "prop_hay_bale.png",     "pos": Vector2(5060.0, 650.0), "weight": 1.0, "flammable": true},
		# Korenlei & Graslei
		{"id": "gh_koren_crate1", "kind": "crate",       "name": "Harbour Grain Crate",  "tex": "prop_crate.png",        "pos": Vector2(2560.0, 1492.0),"weight": 1.2, "flammable": true},
		{"id": "gh_gras_crate1",  "kind": "crate",       "name": "Guild Toll Crate",     "tex": "prop_crate.png",        "pos": Vector2(2824.0, 1624.0),"weight": 1.2, "flammable": true, "owner_faction": "merchant"},
		{"id": "gh_gras_keg",     "kind": "barrel",      "name": "River Tar Barrel",     "tex": "prop_barrel.png",       "pos": Vector2(2824.0, 1920.0),"weight": 1.3, "flammable": true},
		# Three Towers
		{"id": "gh_bavo_candle",  "kind": "candlestick", "name": "Cathedral Gilded Censer","tex": "prop_altar_candle.png","pos": Vector2(3176.0, 3040.0),"weight": 0.8, "flammable": false, "shiny_value": 30, "owner_faction": "inquisitor"},
		{"id": "gh_vlees_crate",  "kind": "crate",       "name": "Vleeshuis Salt Crate", "tex": "prop_crate.png",        "pos": Vector2(3280.0, 1960.0),"weight": 1.2, "flammable": true, "owner_faction": "merchant"},
		# Foundry & Powder Row (chain-reaction playground + farm copper boiler!)
		{"id": "gh_fnd_keg1",     "kind": "powder_keg",  "name": "Saltpeter Powder Keg", "tex": "prop_barrel.png",       "pos": Vector2(320.0, 2000.0), "weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.50, 0.36)},
		{"id": "gh_fnd_keg2",     "kind": "powder_keg",  "name": "Saltpeter Powder Keg", "tex": "prop_barrel.png",       "pos": Vector2(408.0, 2040.0), "weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.50, 0.36)},
		{"id": "gh_fnd_keg3",     "kind": "powder_keg",  "name": "Blasting Keg",         "tex": "prop_barrel.png",       "pos": Vector2(912.0, 2236.0), "weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.52, 0.38)},
		{"id": "gh_fnd_oil1",     "kind": "oil_keg",     "name": "Quenching Oil Cask",   "tex": "prop_barrel.png",       "pos": Vector2(836.0, 2208.0), "weight": 1.3, "flammable": true, "explosive": true, "tint": Color(0.98, 0.72, 0.36)},
		{"id": "gh_fnd_keg4",     "kind": "powder_keg",  "name": "Bell-Yard Powder Keg", "tex": "prop_barrel.png",       "pos": Vector2(1144.0, 2244.0),"weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.50, 0.36)},
		{"id": "gh_fnd_boiler",   "kind": "crate",       "name": "Copper Boiler Coil",   "tex": "prop_bell_mould.png",   "pos": Vector2(1000.0, 2140.0),"weight": 1.5, "flammable": false, "shiny_value": 35, "owner_faction": "merchant"},
		# Beguinage
		{"id": "gh_beg_herb",     "kind": "crate",       "name": "Dried Valerian Crate", "tex": "prop_crate.png",        "pos": Vector2(5060.0, 2080.0),"weight": 1.0, "flammable": true, "shiny_value": 14, "owner_faction": "townfolk"},
		# Scheldt Smuggler Docks & Ghent Vault Breach Kegs!
		{"id": "gh_vault_keg1",   "kind": "powder_keg",  "name": "Smuggler Breach Keg",  "tex": "prop_barrel.png",       "pos": Vector2(4492.0, 3476.0),"weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.50, 0.36)},
		{"id": "gh_vault_keg2",   "kind": "powder_keg",  "name": "Smuggler Breach Keg",  "tex": "prop_barrel.png",       "pos": Vector2(4360.0, 3560.0),"weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.50, 0.36)},
		{"id": "gh_vault_chalice","kind": "candlestick", "name": "Church Tithe Reliquary","tex": "prop_altar_candle.png","pos": Vector2(5060.0, 3560.0),"weight": 0.9, "flammable": false, "shiny_value": 45, "owner_faction": "inquisitor"},
	]


static func get_interactables() -> Array[Dictionary]:
	return [
		{
			"id": "ghent_harbour_crane", "kind": "crane", "label": "Kraanlei Harbour Crane",
			"district": "korenlei", "pos": Vector2(2526.0, 1460.0), "radius": 92.0,
			"tex": "prop_ghent_crane.png", "hint": "Rig the crane rope (KnotMinigame) or swing cargo onto barges",
		},
		{
			"id": "ghent_kestrel_perch", "kind": "kestrel_perch", "label": "Kestrel Courier Perch",
			"district": "korenlei", "pos": KESTREL_PERCH_POS, "radius": 80.0,
			"tex": "prop_bollard.png", "hint": "Read Captain Anna's urgent courier dispatch on the Ghent Vault & Clara",
		},
		{
			"id": "ghent_vleeshuis_shift", "kind": "vleeshuis_butcher", "label": "Groot Vleeshuis Carving Block",
			"district": "three_towers", "pos": Vector2(3324.0, 1924.0), "radius": 84.0,
			"tex": "prop_tavern_table.png", "hint": "Work a carving shift (ButcherMinigame) for Florins and dragon meat",
		},
		{
			"id": "ghent_drawbridge_winch", "kind": "drawbridge_winch", "label": "Gravensteen Drawbridge Winch",
			"district": "gravensteen", "pos": Vector2(650.0, 976.0), "radius": 74.0,
			"tex": "prop_winch_post.png", "hint": "Raise or lower the fortress drawbridge",
		},
		{
			"id": "ghent_evidence_chest", "kind": "evidence_chest", "label": "Bailiff's Evidence Chest",
			"district": "gravensteen", "pos": Vector2(1032.0, 844.0), "radius": 70.0,
			"tex": "prop_evidence_chest.png", "hint": "Pry open confiscated contraband and Florins",
		},
		{
			"id": "ghent_tavern_fence", "kind": "tavern_fence", "label": "The Crooked Loom Fence (Joris)",
			"district": "patershol", "pos": Vector2(2952.0, 624.0), "radius": 82.0,
			"tex": "prop_tavern_sign.png", "hint": "Sell stolen goods or buy black-market powder kegs",
		},
		{
			"id": "ghent_target_wager", "kind": "target_wager", "label": "Vrijdagmarkt Target Wager",
			"district": "vrijdagmarkt", "pos": Vector2(3710.0, 1064.0), "radius": 80.0,
			"tex": "prop_tent_tan.png", "hint": "Wager Florins on parabolic crate-throw accuracy",
		},
		{
			"id": "ghent_master_forge", "kind": "anvil_forge", "label": "Master Smith's Forge",
			"district": "foundry_row", "pos": Vector2(764.0, 2160.0), "radius": 76.0,
			"tex": "prop_anvil_forge.png", "hint": "Temper tools, stoke dragon fire, or inspect copper boilers",
		},
		{
			"id": "ghent_belfry_bell", "kind": "belfry_bell", "label": "Ghent Belfry Bell Rope",
			"district": "three_towers", "pos": Vector2(3316.0, 2436.0), "radius": 82.0,
			"tex": "prop_rope_coil.png", "hint": "Ring Great Bell Roland to send acoustic shockwaves across Ghent",
		},
		{
			"id": "ghent_alarm_bell", "kind": "alarm_bell", "label": "Vrijdagmarkt Alarm Bell",
			"district": "vrijdagmarkt", "pos": Vector2(4398.0, 648.0), "radius": 70.0,
			"tex": "prop_winch_post.png", "hint": "Ring or sever the market alarm bell rope",
		},
		{
			"id": "ghent_wanted_board", "kind": "wanted_board", "label": "Chalk Wanted Board",
			"district": "three_towers", "pos": Vector2(3046.0, 2512.0), "radius": 74.0,
			"tex": "prop_noticeboard.png", "hint": "Inspect Ghent bounties, Tax-Wagon rumours, and your notoriety",
		},
		{
			"id": "ghent_culvert_gravensteen", "kind": "culvert", "label": "Gravensteen Drainage Culvert",
			"district": "gravensteen", "pos": Vector2(382.0, 626.0), "radius": 68.0,
			"tex": "prop_dragon_vent_grate.png", "hint": "Slip beneath the moat or send your hatchling through",
		},
		{
			"id": "ghent_culvert_beguinage", "kind": "culvert", "label": "Beguinage Apothecary Culvert",
			"district": "beguinage", "pos": Vector2(4834.0, 2838.0), "radius": 68.0,
			"tex": "prop_dragon_vent_grate.png", "hint": "Drainage grate into the hidden alchemical cellar stash",
		},
		{
			"id": "ghent_beguinage_bench", "kind": "rest_bench", "label": "Cloister Rest Bench",
			"district": "beguinage", "pos": Vector2(4520.0, 2368.0), "radius": 70.0,
			"tex": "prop_mess_table.png", "hint": "Rest in the quiet herb garden to restore vitality",
		},
		{
			"id": "ghent_guild_pit_bout", "kind": "guild_pit", "label": "Guild-Pit Sparring Promoter",
			"district": "guild_pit", "pos": Vector2(1344.0, 3452.0), "radius": 84.0,
			"tex": "prop_tent_green.png", "hint": "Enter tiered Pit-Fight bouts for escalating Florin purses",
		},
		{
			"id": "ghent_vault_culvert", "kind": "vault_culvert", "label": "Ghent Vault Drainage Grate",
			"district": "scheldt_vault", "pos": GHENT_VAULT_CULVERT_POS, "radius": 72.0,
			"tex": "prop_dragon_vent_grate.png", "hint": "Send your hatchling inside the Ghent Vault to unlatch the gate",
		},
		{
			"id": "ghent_vault_ledger", "kind": "vault_ledger", "label": "Ghent Vault Blood-Ledger & Clara's Tag",
			"district": "scheldt_vault", "pos": Vector2(4960.0, 3538.0), "radius": 76.0,
			"tex": "prop_evidence_chest.png", "hint": "Claim Inquisitor Vane's Blood-Ledger and Clara's Ropewalk Tag",
		},
	]


static func get_npcs() -> Array[Dictionary]:
	# 48 living citizens across 5 factions: townfolk, merchant, watch, inquisitor, smuggler
	return [
		# === 1. GRAVENSTEEN FORTRESS (6 NPCs) ===
		{"id": "npc_grav_inq1",     "name": "Inquisitor Vermeer", "role": "Garrison Commander", "faction": "inquisitor", "district": "gravensteen", "tex": "npc_inquisitor",      "pos": Vector2(720.0, 640.0),  "speed": 36.0, "waypoints": [Vector2(580.0, 640.0), Vector2(880.0, 640.0)], "courage": 0.92, "greed": 0.08, "bark": "Keep the drawbridge chained if any winged vermin shadows the moat."},
		{"id": "npc_grav_inq2",     "name": "Church Catchpole",   "role": "Vault Sentry",       "faction": "inquisitor", "district": "gravensteen", "tex": "npc_church_hunter",   "pos": Vector2(980.0, 864.0),  "speed": 38.0, "waypoints": [Vector2(900.0, 864.0), Vector2(1110.0, 864.0)], "courage": 0.85, "greed": 0.12, "bark": "No hand touches the Bailiff's evidence chest without a bishop's seal."},
		{"id": "npc_grav_guard1",   "name": "Barbican Pikeman",   "role": "Drawbridge Guard",   "faction": "watch",      "district": "gravensteen", "tex": "npc_city_guard",      "pos": Vector2(720.0, 964.0),  "speed": 0.0,  "waypoints": [Vector2(720.0, 964.0)], "courage": 0.72, "greed": 0.24, "bark": "State your guild writ before crossing Gravensteen Bridge."},
		{"id": "npc_grav_guard2",   "name": "Moat Patrolman",     "role": "Outer Moat Watch",   "faction": "watch",      "district": "gravensteen", "tex": "npc_watchman",        "pos": Vector2(860.0, 1172.0), "speed": 44.0, "waypoints": [Vector2(620.0, 1172.0), Vector2(1240.0, 1172.0)], "courage": 0.68, "greed": 0.28, "bark": "Patershol weavers are restless again—keep clear of the moat."},
		{"id": "npc_grav_clerk",    "name": "Bailiff's Scribe",   "role": "Records Clerk",      "faction": "townfolk",   "district": "gravensteen", "tex": "npc_louvain_scholar", "pos": Vector2(820.0, 740.0),  "speed": 26.0, "waypoints": [Vector2(760.0, 740.0), Vector2(880.0, 800.0)], "courage": 0.25, "greed": 0.55, "bark": "Confiscated Bruges rope and silver seals—all logged before the Inquisitors took the Scheldt Vault."},
		{"id": "npc_grav_hunter",   "name": "Houndmaster",        "role": "Inquisitor Scout",   "faction": "inquisitor", "district": "gravensteen", "tex": "npc_church_hunter",   "pos": Vector2(480.0, 760.0),  "speed": 40.0, "waypoints": [Vector2(380.0, 580.0), Vector2(580.0, 880.0)], "courage": 0.86, "greed": 0.10, "bark": "Something rattled in the courtyard culvert before dawn."},

		# === 2. PATERSHOL WEAVERS' & SMUGGLERS' QUARTER (7 NPCs) ===
		{"id": "npc_pat_fence",     "name": "Fence Joris",        "role": "Crooked Loom Fence", "faction": "smuggler",   "district": "patershol",   "tex": "npc_dockhand",        "pos": Vector2(2960.0, 640.0), "speed": 0.0,  "waypoints": [Vector2(2960.0, 640.0)], "courage": 0.65, "greed": 0.92, "bark": "Bring me anything shiny from the Bailiff or the Scheldt Vault—no questions at the Crooked Loom."},
		{"id": "npc_pat_smug1",     "name": "Loom Runner Kat",    "role": "Smuggler",           "faction": "smuggler",   "district": "patershol",   "tex": "npc_city_apprentice", "pos": Vector2(3200.0, 580.0), "speed": 46.0, "waypoints": [Vector2(3160.0, 420.0), Vector2(3340.0, 760.0)], "courage": 0.58, "greed": 0.85, "bark": "Watch patrols the bridge, so we float our wool bales down the Leie after dusk."},
		{"id": "npc_pat_smug2",     "name": "Red Pieter",         "role": "Alley Lookout",      "faction": "smuggler",   "district": "patershol",   "tex": "npc_city_sailor",     "pos": Vector2(3200.0, 368.0), "speed": 34.0, "waypoints": [Vector2(3140.0, 368.0), Vector2(3380.0, 368.0)], "courage": 0.64, "greed": 0.80, "bark": "If a Watchman pokes his pike down Fence Alley, drop a dye vat on his boots."},
		{"id": "npc_pat_weaver1",   "name": "Master Weaver Jan",  "role": "Guild Weaver",       "faction": "townfolk",   "district": "patershol",   "tex": "npc_louvain_weaver",  "pos": Vector2(1796.0, 480.0), "speed": 36.0, "waypoints": [Vector2(1796.0, 380.0), Vector2(1796.0, 820.0)], "courage": 0.52, "greed": 0.42, "bark": "The Counts' taxmen took half our indigo—weavers have long memories in Ghent."},
		{"id": "npc_pat_weaver2",   "name": "Dyer's Apprentice",  "role": "Cloth Dyer",         "faction": "townfolk",   "district": "patershol",   "tex": "npc_city_apprentice", "pos": Vector2(2720.0, 1068.0),"speed": 32.0, "waypoints": [Vector2(2620.0, 1068.0), Vector2(2920.0, 1068.0)], "courage": 0.34, "greed": 0.60, "bark": "Mind the vats! One splash of Ghent crimson stains wool for ten winters."},
		{"id": "npc_pat_watch",     "name": "Patershol Watchman", "role": "Bridge Patrol",      "faction": "watch",      "district": "patershol",   "tex": "npc_watchman",        "pos": Vector2(2320.0, 712.0), "speed": 44.0, "waypoints": [Vector2(1900.0, 712.0), Vector2(2740.0, 712.0)], "courage": 0.66, "greed": 0.32, "bark": "Keep the looms quiet after curfew, weavers!"},
		{"id": "npc_pat_baker",     "name": "Goodwife Anneke",    "role": "Alley Baker",        "faction": "merchant",   "district": "patershol",   "tex": "npc_villager_cook",   "pos": Vector2(3040.0, 1068.0),"speed": 26.0, "waypoints": [Vector2(2960.0, 1068.0), Vector2(3140.0, 1068.0)], "courage": 0.45, "greed": 0.52, "bark": "Fresh flatbread—cheap for weavers, double for taxmen."},

		# === 3. VRIJDAGMARKT GRAND BAZAAR & LIVESTOCK YARD (8 NPCs) ===
		{"id": "npc_vrij_baker",    "name": "Baker Hendrik",      "role": "Rye Baker",          "faction": "merchant",   "district": "vrijdagmarkt","tex": "npc_baker",           "pos": Vector2(3924.0, 540.0), "speed": 0.0,  "waypoints": [Vector2(3924.0, 540.0)], "courage": 0.56, "greed": 0.62, "bark": "Honeyed rye, hot off the hearth! Keep your hands off the cooling rack."},
		{"id": "npc_vrij_butcher",  "name": "Butcher Claas",      "role": "Master Butcher",     "faction": "merchant",   "district": "vrijdagmarkt","tex": "npc_city_cooper",     "pos": Vector2(4284.0, 540.0), "speed": 0.0,  "waypoints": [Vector2(4284.0, 540.0)], "courage": 0.74, "greed": 0.58, "bark": "Finest smoked hams north of Hainaut—steal one and meet my cleaver!"},
		{"id": "npc_vrij_alchemist","name": "Apothecary Lieven",  "role": "Alchemist",          "faction": "merchant",   "district": "vrijdagmarkt","tex": "npc_city_apothecary", "pos": Vector2(4644.0, 540.0), "speed": 0.0,  "waypoints": [Vector2(4644.0, 540.0)], "courage": 0.42, "greed": 0.70, "bark": "Lamp oil, pitch, and brimstone—keep sparks three paces back!"},
		{"id": "npc_vrij_cheese",   "name": "Cheese-Wife Griet",  "role": "Cheese Monger",      "faction": "merchant",   "district": "vrijdagmarkt","tex": "npc_city_fishwife",   "pos": Vector2(4284.0, 840.0), "speed": 0.0,  "waypoints": [Vector2(4284.0, 840.0)], "courage": 0.58, "greed": 0.65, "bark": "Aged Ghent wheels! Heavy enough to bowl a guard flat."},
		{"id": "npc_vrij_wager",    "name": "Wager-Master Dirk",  "role": "Throw-Lane Hawker",  "faction": "smuggler",   "district": "vrijdagmarkt","tex": "npc_city_burgher",    "pos": Vector2(3740.0, 1080.0),"speed": 0.0,  "waypoints": [Vector2(3740.0, 1080.0)], "courage": 0.50, "greed": 0.88, "bark": "Five Florins says you can't land a crate square on the hay targets!"},
		{"id": "npc_vrij_herdsman", "name": "Herdsman Bram",      "role": "Livestock Keeper",   "faction": "townfolk",   "district": "vrijdagmarkt","tex": "npc_villager_herdsman","pos": Vector2(5068.0, 660.0), "speed": 30.0, "waypoints": [Vector2(5068.0, 520.0), Vector2(5068.0, 800.0)], "courage": 0.48, "greed": 0.40, "bark": "Don't unlatch the pen! Last time a sheep got loose it chased the Bailiff into the canal."},
		{"id": "npc_vrij_burgher",  "name": "Draper Boudewijn",   "role": "Cloth Merchant",     "faction": "merchant",   "district": "vrijdagmarkt","tex": "npc_city_burgher",    "pos": Vector2(4160.0, 680.0), "speed": 36.0, "waypoints": [Vector2(3940.0, 680.0), Vector2(4720.0, 680.0)], "courage": 0.36, "greed": 0.72, "bark": "Vrijdagmarkt is the beating purse of Flanders."},
		{"id": "npc_vrij_watch",    "name": "Bazaar Constable",   "role": "Market Watch",       "faction": "watch",      "district": "vrijdagmarkt","tex": "npc_city_guard",      "pos": Vector2(4480.0, 700.0), "speed": 46.0, "waypoints": [Vector2(3880.0, 700.0), Vector2(4860.0, 700.0), Vector2(4480.0, 960.0)], "courage": 0.72, "greed": 0.25, "bark": "Eyes open around the alarm bell—pickpockets love market day."},

		# === 4. KORENLEI & GRASLEI TWIN RIVER QUAYS (6 NPCs) ===
		{"id": "npc_koren_crane",   "name": "Crane-Master Joost", "role": "Harbour Winchman",   "faction": "merchant",   "district": "korenlei",    "tex": "npc_quartermaster",   "pos": Vector2(2546.0, 1480.0),"speed": 0.0,  "waypoints": [Vector2(2546.0, 1480.0)], "courage": 0.62, "greed": 0.58, "bark": "Rig a proper knot on the Kraanlei hoist and it'll swing half a ton clear across the Leie!"},
		{"id": "npc_ferry_pieter",  "name": "Ferryman Pieter",    "role": "Canal Water-Taxi",   "faction": "townfolk",   "district": "korenlei",    "tex": "npc_shipmaster",      "pos": Vector2(2568.0, 1810.0),"speed": 0.0,  "waypoints": [Vector2(2568.0, 1810.0)], "courage": 0.54, "greed": 0.65, "bark": "Four piers across Ghent—Gravensteen, Korenlei, Vrijdagmarkt, or the Scheldt Vault dock!"},
		{"id": "npc_koren_skipper", "name": "Barge Skipper Ties", "role": "River Boatman",      "faction": "townfolk",   "district": "korenlei",    "tex": "npc_city_sailor",     "pos": Vector2(2564.0, 2060.0),"speed": 34.0, "waypoints": [Vector2(2564.0, 1880.0), Vector2(2564.0, 2340.0)], "courage": 0.52, "greed": 0.60, "bark": "Three barges ply the Leie today—tie a crate to one and it'll haul it south."},
		{"id": "npc_gras_tollman",  "name": "Toll-Clerk Floris",  "role": "Graslei Factor",     "faction": "merchant",   "district": "korenlei",    "tex": "npc_city_burgher",    "pos": Vector2(2832.0, 1840.0),"speed": 32.0, "waypoints": [Vector2(2832.0, 1680.0), Vector2(2832.0, 2140.0)], "courage": 0.35, "greed": 0.78, "bark": "A silver courier-hawk just landed on our bollard—squawking like a captain!"},
		{"id": "npc_gras_sailor",   "name": "Leie Deckhand",      "role": "Quay Porter",        "faction": "townfolk",   "district": "korenlei",    "tex": "npc_city_sailor",     "pos": Vector2(2832.0, 2320.0),"speed": 38.0, "waypoints": [Vector2(2832.0, 2180.0), Vector2(2832.0, 2500.0)], "courage": 0.48, "greed": 0.68, "bark": "Watch your footing on the wet quay stones."},
		{"id": "npc_koren_watch",   "name": "Bridge Sergeant",    "role": "Sint-Michielsbrug",  "faction": "watch",      "district": "korenlei",    "tex": "npc_city_guard",      "pos": Vector2(2700.0, 1568.0),"speed": 40.0, "waypoints": [Vector2(2520.0, 1568.0), Vector2(2880.0, 1568.0)], "courage": 0.74, "greed": 0.22, "bark": "Make way for the Inquisitor's Tax-Wagon rolling along the Grand Boulevard!"},

		# === 5. THE THREE TOWERS CIVIC HEART (5 NPCs) ===
		{"id": "npc_belfry_ringer", "name": "Bell-Ringer Maerten","role": "Belfry Keeper",      "faction": "townfolk",   "district": "three_towers","tex": "npc_louvain_mason",   "pos": Vector2(3260.0, 2460.0),"speed": 26.0, "waypoints": [Vector2(3180.0, 2460.0), Vector2(3420.0, 2460.0)], "courage": 0.50, "greed": 0.45, "bark": "When Great Bell Roland tolls from the Belfry, every soul in Ghent hears the shockwave."},
		{"id": "npc_bavo_inquis",   "name": "Canon-Inquisitor",   "role": "Cathedral Warden",   "faction": "inquisitor", "district": "three_towers","tex": "npc_inquisitor",      "pos": Vector2(3140.0, 2860.0),"speed": 36.0, "waypoints": [Vector2(3020.0, 2760.0), Vector2(3180.0, 3080.0)], "courage": 0.90, "greed": 0.08, "bark": "St. Bavo's tithes go straight into the Ghent Vault down by the Scheldt."},
		{"id": "npc_bavo_monk",     "name": "Brother Anselm",     "role": "Cathedral Novice",   "faction": "townfolk",   "district": "three_towers","tex": "npc_city_monk",       "pos": Vector2(2980.0, 2980.0),"speed": 28.0, "waypoints": [Vector2(2900.0, 2880.0), Vector2(3120.0, 3120.0)], "courage": 0.28, "greed": 0.20, "bark": "Even the gilded dragon atop the Belfry bows to the bells of St. Bavo."},
		{"id": "npc_vlees_merchant","name": "Guildmaster Roel",   "role": "Vleeshuis Warden",   "faction": "merchant",   "district": "three_towers","tex": "npc_city_burgher",    "pos": Vector2(3324.0, 1960.0),"speed": 0.0,  "waypoints": [Vector2(3324.0, 1960.0)], "courage": 0.55, "greed": 0.68, "bark": "Need coin or dragon meat? Take a carving shift at the Groot Vleeshuis block!"},
		{"id": "npc_towers_watch",  "name": "Plaza Halberdier",   "role": "Civic Watch",        "faction": "watch",      "district": "three_towers","tex": "npc_watchman",        "pos": Vector2(2960.0, 2600.0),"speed": 46.0, "waypoints": [Vector2(2880.0, 2520.0), Vector2(3540.0, 2520.0), Vector2(3540.0, 2700.0)], "courage": 0.72, "greed": 0.24, "bark": "Check the Chalk Board—bounties double for arsonists and keg-thieves."},

		# === 6. FOUNDRY, BLACKSMITH & POWDER ROW (5 NPCs) ===
		{"id": "npc_fnd_smith",     "name": "Master Smith Willem","role": "Master Blacksmith",  "faction": "merchant",   "district": "foundry_row", "tex": "npc_louvain_mason",   "pos": Vector2(812.0, 2168.0), "speed": 0.0,  "waypoints": [Vector2(812.0, 2168.0)], "courage": 0.80, "greed": 0.50, "bark": "Looking for copper boilers for a farm? Bring me dragon heat and Florins!"},
		{"id": "npc_fnd_collier",   "name": "Coal-Hauler Stijn",  "role": "Foundry Worker",     "faction": "townfolk",   "district": "foundry_row", "tex": "npc_dockhand",        "pos": Vector2(1140.0, 2224.0),"speed": 34.0, "waypoints": [Vector2(880.0, 2224.0), Vector2(1420.0, 2224.0)], "courage": 0.50, "greed": 0.62, "bark": "Careful near the oil slicks! One spark from the forge and Powder Row goes sky-high."},
		{"id": "npc_fnd_watch",     "name": "Powder Watchman",    "role": "Depot Guard",        "faction": "watch",      "district": "foundry_row", "tex": "npc_city_guard",      "pos": Vector2(490.0, 1980.0), "speed": 42.0, "waypoints": [Vector2(300.0, 1980.0), Vector2(580.0, 2200.0)], "courage": 0.70, "greed": 0.26, "bark": "No torches within fifty paces of the saltpeter warehouse!"},
		{"id": "npc_fnd_smug",      "name": "Soot-Fingered Bart", "role": "Powder Smuggler",    "faction": "smuggler",   "district": "foundry_row", "tex": "npc_city_cooper",     "pos": Vector2(1480.0, 2540.0),"speed": 36.0, "waypoints": [Vector2(1380.0, 2460.0), Vector2(1680.0, 2680.0)], "courage": 0.60, "greed": 0.88, "bark": "The hoist cable south drops straight into the Guild-Pit if the Watch gets nosy."},
		{"id": "npc_fnd_braider",   "name": "Ropewalk Master",    "role": "Cable Maker",        "faction": "townfolk",   "district": "foundry_row", "tex": "npc_city_sailor",     "pos": Vector2(400.0, 2700.0), "speed": 30.0, "waypoints": [Vector2(260.0, 2700.0), Vector2(580.0, 2700.0)], "courage": 0.52, "greed": 0.45, "bark": "Triple-braided hemp—strong enough to tether a Tax-Wagon."},

		# === 7. ST. ELISABETH BEGUINAGE & APOTHECARY CLOISTER (2 NPCs) ===
		{"id": "npc_beg_sister",    "name": "Sister Clara-Marie", "role": "Beguine Apothecary", "faction": "townfolk",   "district": "beguinage",   "tex": "npc_city_apothecary", "pos": Vector2(4920.0, 2180.0),"speed": 28.0, "waypoints": [Vector2(4760.0, 2240.0), Vector2(5060.0, 2080.0)], "courage": 0.35, "greed": 0.18, "bark": "Rest by our fountain, traveler. The old cellar culvert behind the infirmary hides rare herbs."},
		{"id": "npc_beg_novice",    "name": "Beguine Herbalist",  "role": "Garden Keeper",      "faction": "townfolk",   "district": "beguinage",   "tex": "npc_louvain_student", "pos": Vector2(4420.0, 2320.0),"speed": 30.0, "waypoints": [Vector2(4280.0, 2200.0), Vector2(4520.0, 2560.0)], "courage": 0.25, "greed": 0.22, "bark": "Peace inside the cloister walls—even the Watch lowers its voice here."},

		# === 8. GUILD-PIT ARENA & TOURNAMENT YARD (4 NPCs) ===
		{"id": "npc_pit_promoter",  "name": "Promoter Gerrit",    "role": "Arena Master",       "faction": "smuggler",   "district": "guild_pit",   "tex": "npc_quartermaster",   "pos": Vector2(1344.0, 3468.0),"speed": 0.0,  "waypoints": [Vector2(1344.0, 3468.0)], "courage": 0.70, "greed": 0.90, "bark": "Step into the Ghent Guild-Pit! Blade, dodge, and rope—survive the waves for fat Florin purses!"},
		{"id": "npc_pit_champ",     "name": "Iron-Knuckle Koen",  "role": "Pit Fighter",        "faction": "smuggler",   "district": "guild_pit",   "tex": "npc_dockhand",        "pos": Vector2(980.0, 3240.0), "speed": 34.0, "waypoints": [Vector2(820.0, 3240.0), Vector2(1180.0, 3240.0)], "courage": 0.88, "greed": 0.72, "bark": "A clean knot trips a heavy fighter faster than any dagger."},
		{"id": "npc_pit_spectator", "name": "Wagering Fuller",    "role": "Pit Spectator",      "faction": "townfolk",   "district": "guild_pit",   "tex": "npc_louvain_weaver",  "pos": Vector2(1040.0, 3820.0),"speed": 28.0, "waypoints": [Vector2(860.0, 3820.0), Vector2(1240.0, 3820.0)], "courage": 0.45, "greed": 0.65, "bark": "Three to one on the lad with the soot-black hatchling!"},
		{"id": "npc_pit_watch",     "name": "Arena Watchman",     "role": "South Patrol",       "faction": "watch",      "district": "guild_pit",   "tex": "npc_watchman",        "pos": Vector2(1580.0, 3368.0),"speed": 42.0, "waypoints": [Vector2(1420.0, 3368.0), Vector2(2140.0, 3368.0)], "courage": 0.68, "greed": 0.35, "bark": "Keep the blood inside the sand ring, fighters."},

		# === 9. SCHELDT SMUGGLER DOCKS & THE GHENT VAULT (3 NPCs) ===
		{"id": "npc_vault_inq1",    "name": "Inquisitor Vane's Aide","role": "Vault Commander", "faction": "inquisitor", "district": "scheldt_vault","tex": "npc_inquisitor",     "pos": Vector2(4960.0, 3168.0),"speed": 36.0, "waypoints": [Vector2(4760.0, 3168.0), Vector2(5160.0, 3168.0)], "courage": 0.94, "greed": 0.05, "bark": "The Ghent Vault is sealed by the Church—no Brotherhood courier gets near Vane's Blood-Ledger!"},
		{"id": "npc_vault_inq2",    "name": "Vault Catchpole",    "role": "West Wall Sentry",   "faction": "inquisitor", "district": "scheldt_vault","tex": "npc_church_hunter",  "pos": Vector2(4480.0, 3340.0),"speed": 38.0, "waypoints": [Vector2(4480.0, 3260.0), Vector2(4480.0, 3660.0)], "courage": 0.88, "greed": 0.10, "bark": "That west brickwork is crumbling—keep those smuggler powder kegs away from it!"},
		{"id": "npc_scheldt_smug",  "name": "Dock Smuggler Mieke","role": "Scheldt Runner",     "faction": "smuggler",   "district": "scheldt_vault","tex": "npc_city_sailor",    "pos": Vector2(4280.0, 3816.0),"speed": 34.0, "waypoints": [Vector2(4080.0, 3816.0), Vector2(4520.0, 3816.0)], "courage": 0.56, "greed": 0.88, "bark": "Heard your little dragon can squeeze through that south vault grate—or just blow the west wall!"},

		# === 10. GATEHOUSES & CARAVAN APPROACHES (2 NPCs) ===
		{"id": "npc_gate_east",     "name": "Brabantpoort Guard", "role": "East Gate Watch",    "faction": "watch",      "district": "gatehouses",  "tex": "npc_city_guard",      "pos": Vector2(5440.0, 1528.0),"speed": 36.0, "waypoints": [Vector2(5340.0, 1528.0), Vector2(5520.0, 1528.0)], "courage": 0.74, "greed": 0.26, "bark": "East road leads straight out to the Brabant Fens—watch for fog past the tollhouse."},
		{"id": "npc_gate_west",     "name": "Brugsepoort Guard",  "role": "West Gate Watch",    "faction": "watch",      "district": "gatehouses",  "tex": "npc_watchman",        "pos": Vector2(260.0, 1480.0), "speed": 36.0, "waypoints": [Vector2(200.0, 1480.0), Vector2(380.0, 1480.0)], "courage": 0.72, "greed": 0.28, "bark": "Brugsepoort stands open till dusk—declare your wool and powder!"},
	]


static func get_livestock() -> Array[Dictionary]:
	# Chickens, sheep, cows & pigs in Vrijdagmarkt pen + caravan yard.
	# Chickens use procedural rendering (`tex: ""`) since assets/sprites has animal_cow/animal_sheep/animal_pig.
	return [
		{"id": "lv_cow_1",     "kind": "cow",     "name": "Flemish Dairy Cow", "tex": "animal_cow",   "pos": Vector2(5240.0, 560.0), "home_rect": LIVESTOCK_PEN_RECT, "weight": 3.5, "carryable": false},
		{"id": "lv_cow_2",     "kind": "cow",     "name": "Spotted Ox",        "tex": "animal_cow",   "pos": Vector2(5380.0, 640.0), "home_rect": LIVESTOCK_PEN_RECT, "weight": 3.8, "carryable": false},
		{"id": "lv_sheep_1",   "kind": "sheep",   "name": "Woolly Ewe",        "tex": "animal_sheep", "pos": Vector2(5200.0, 740.0), "home_rect": LIVESTOCK_PEN_RECT, "weight": 1.4, "carryable": true},
		{"id": "lv_sheep_2",   "kind": "sheep",   "name": "Prize Ram",         "tex": "animal_sheep", "pos": Vector2(5320.0, 780.0), "home_rect": LIVESTOCK_PEN_RECT, "weight": 1.5, "carryable": true},
		{"id": "lv_sheep_3",   "kind": "sheep",   "name": "Fleece Lamb",       "tex": "animal_sheep", "pos": Vector2(5420.0, 800.0), "home_rect": LIVESTOCK_PEN_RECT, "weight": 1.2, "carryable": true},
		{"id": "lv_pig_1",     "kind": "pig",     "name": "Market Boar",       "tex": "animal_pig",   "pos": Vector2(5220.0, 640.0), "home_rect": LIVESTOCK_PEN_RECT, "weight": 1.6, "carryable": true},
		{"id": "lv_chicken_1", "kind": "chicken", "name": "Speckled Hen",      "tex": "",             "pos": Vector2(5190.0, 500.0), "home_rect": LIVESTOCK_PEN_RECT, "weight": 0.4, "carryable": true},
		{"id": "lv_chicken_2", "kind": "chicken", "name": "Barn Rooster",      "tex": "",             "pos": Vector2(5310.0, 496.0), "home_rect": LIVESTOCK_PEN_RECT, "weight": 0.4, "carryable": true},
		{"id": "lv_chicken_3", "kind": "chicken", "name": "Stray Market Hen",  "tex": "",             "pos": Vector2(5360.0, 1660.0),"home_rect": Rect2(5260.0, 1620.0, 220.0, 120.0), "weight": 0.4, "carryable": true},
	]


static func get_barge_routes() -> Array[Dictionary]:
	# 3 distinct patrol barge routes along the River Leie (cleanly clearing all stone bridges)
	return [
		{
			"id": "barge_patershol_north", "name": "Patershol Wool Barge",
			"tex": "prop_canal_barge_v_cargo.png", "rect": Rect2(2442.0, 220.0, 76.0, 128.0),
			"horiz": false, "axis_min": 160.0, "axis_max": 520.0,
			"speed": 42.0, "phase": 0.0, "cargo": true, "tetherable": true,
		},
		{
			"id": "barge_korenlei_central", "name": "Korenlei Guild Patrol Barge",
			"tex": "prop_canal_barge_v.png", "rect": Rect2(2662.0, 1740.0, 76.0, 128.0),
			"horiz": false, "axis_min": 1648.0, "axis_max": 2036.0,
			"speed": 48.0, "phase": 1.4, "cargo": false, "tetherable": true,
		},
		{
			"id": "barge_foundry_south", "name": "Scheldt Coal Scow",
			"tex": "prop_canal_barge_v_cargo.png", "rect": Rect2(2302.0, 3540.0, 76.0, 128.0),
			"horiz": false, "axis_min": 3448.0, "axis_max": 3780.0,
			"speed": 44.0, "phase": 2.7, "cargo": true, "tetherable": true,
		},
	]


static func get_lantern_positions() -> Array[Vector2]:
	return [
		# Gravensteen
		Vector2(620.0, 608.0), Vector2(820.0, 608.0), Vector2(668.0, 1020.0), Vector2(804.0, 1020.0),
		# Patershol & Crooked Loom
		Vector2(1800.0, 660.0), Vector2(2360.0, 656.0), Vector2(2592.0, 656.0),
		Vector2(2824.0, 604.0), Vector2(3056.0, 604.0), Vector2(3060.0, 1068.0),
		# Vrijdagmarkt
		Vector2(3820.0, 440.0), Vector2(4280.0, 440.0), Vector2(4740.0, 440.0),
		Vector2(3820.0, 880.0), Vector2(4396.0, 608.0), Vector2(4920.0, 880.0),
		# Korenlei & Graslei
		Vector2(2576.0, 1500.0), Vector2(2816.0, 1500.0), Vector2(2576.0, 2172.0), Vector2(2816.0, 2172.0),
		Vector2(2576.0, 2520.0), Vector2(2816.0, 2520.0),
		# Three Towers
		Vector2(3196.0, 1924.0), Vector2(3316.0, 2428.0), Vector2(3020.0, 2540.0),
		Vector2(3200.0, 2880.0), Vector2(3200.0, 3140.0), Vector2(2780.0, 3860.0),
		# Foundry & Powder Row
		Vector2(700.0, 2136.0), Vector2(900.0, 2136.0), Vector2(492.0, 1910.0),
		Vector2(1460.0, 2560.0), Vector2(2220.0, 3320.0),
		# Beguinage
		Vector2(4596.0, 1800.0), Vector2(4780.0, 1800.0), Vector2(3964.0, 2420.0),
		Vector2(4680.0, 2260.0), Vector2(4680.0, 2640.0),
		# Guild-Pit Arena
		Vector2(760.0, 3340.0), Vector2(1260.0, 3340.0), Vector2(760.0, 3760.0), Vector2(1260.0, 3760.0),
		# Scheldt Docks & Ghent Vault
		Vector2(4860.0, 3180.0), Vector2(5060.0, 3180.0), Vector2(4360.0, 3860.0), Vector2(4960.0, 3780.0),
		# Gatehouses
		Vector2(180.0, 1440.0), Vector2(180.0, 1600.0), Vector2(5560.0, 1500.0), Vector2(5560.0, 1660.0),
	]


static func get_chimney_positions() -> Array[Vector2]:
	return [
		Vector2(3000.0, 420.0), Vector2(3020.0, 900.0), Vector2(4400.0, 168.0),
		Vector2(4700.0, 162.0), Vector2(760.0, 1926.0), Vector2(1140.0, 1904.0),
		Vector2(1760.0, 3028.0), Vector2(3360.0, 1702.0), Vector2(4720.0, 1868.0),
		Vector2(5240.0, 1908.0), Vector2(2420.0, 1670.0), Vector2(2980.0, 1910.0),
		Vector2(5460.0, 3468.0),
	]


static func _compute_water_colliders() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var bridges: Array[Dictionary] = get_bridges()
	for c: Rect2 in get_water_rects():
		var horiz: bool = c.size.x > c.size.y
		var intervals: Array[Vector2] = []
		for br: Dictionary in bridges:
			var wr: Rect2 = br["walk"]
			if horiz:
				if wr.position.y < c.end.y and wr.end.y > c.position.y:
					var x0: float = maxf(c.position.x, wr.position.x)
					var x1: float = minf(c.end.x, wr.end.x)
					if x1 > x0:
						intervals.append(Vector2(x0, x1))
			else:
				if wr.position.x < c.end.x and wr.end.x > c.position.x:
					var y0: float = maxf(c.position.y, wr.position.y)
					var y1: float = minf(c.end.y, wr.end.y)
					if y1 > y0:
						intervals.append(Vector2(y0, y1))
		intervals.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var merged: Array[Vector2] = []
		for iv: Vector2 in intervals:
			if merged.is_empty() or iv.x > merged[merged.size() - 1].y:
				merged.append(iv)
			else:
				merged[merged.size() - 1].y = maxf(merged[merged.size() - 1].y, iv.y)
		var cursor: float = c.position.x if horiz else c.position.y
		var end_v: float = c.end.x if horiz else c.end.y
		for iv: Vector2 in merged:
			if iv.x > cursor + 2.0:
				out.append(Rect2(cursor, c.position.y, iv.x - cursor, c.size.y) if horiz else Rect2(c.position.x, cursor, c.size.x, iv.x - cursor))
			cursor = maxf(cursor, iv.y)
		if end_v > cursor + 2.0:
			out.append(Rect2(cursor, c.position.y, end_v - cursor, c.size.y) if horiz else Rect2(c.position.x, cursor, c.size.x, end_v - cursor))
	return out


static func _compute_wall_colliders() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for w: Dictionary in get_walls():
		var kind: String = String(w["kind"])
		if kind == "watergate":
			continue
		var r: Rect2 = w["rect"]
		if kind == "gatehouse":
			if r.size.x >= r.size.y:
				var pier_w: float = maxf(18.0, roundf(r.size.x * 0.22))
				out.append(Rect2(r.position.x, r.position.y, pier_w, r.size.y))
				out.append(Rect2(r.end.x - pier_w, r.position.y, pier_w, r.size.y))
			else:
				var pier_h: float = maxf(18.0, roundf(r.size.y * 0.22))
				out.append(Rect2(r.position.x, r.position.y, r.size.x, pier_h))
				out.append(Rect2(r.position.x, r.end.y - pier_h, r.size.x, pier_h))
		else:
			out.append(r)
	return out


static func get_static_colliders() -> Array[Rect2]:
	# World outer edges with clean open gaps at West, East, and South portal throats
	var list: Array[Rect2] = [
		Rect2(0.0, 0.0, WORLD_W, 36.0),                         # North edge
		Rect2(0.0, WORLD_H - 36.0, 2660.0, 36.0),               # South edge W of Kortrijkpoort
		Rect2(2900.0, WORLD_H - 36.0, WORLD_W - 2900.0, 36.0),  # South edge E of Kortrijkpoort
		Rect2(0.0, 0.0, 36.0, 1400.0),                          # West edge N of Brugsepoort
		Rect2(0.0, 1640.0, 36.0, WORLD_H - 1640.0),             # West edge S of Brugsepoort
		Rect2(WORLD_W - 36.0, 0.0, 36.0, 1460.0),               # East edge N of Brabantpoort
		Rect2(WORLD_W - 36.0, 1700.0, 36.0, WORLD_H - 1700.0),  # East edge S of Brabantpoort
	]
	list.append_array(_compute_water_colliders())
	list.append_array(_compute_wall_colliders())
	for b: Dictionary in get_buildings():
		var r: Rect2 = b["rect"]
		list.append(Rect2(r.position.x + 10.0, r.position.y + r.size.y * 0.36, r.size.x - 20.0, r.size.y * 0.60))
	for s: Dictionary in get_stalls():
		var sr: Rect2 = s["rect"]
		list.append(Rect2(sr.position.x + 6.0, sr.position.y + 12.0, sr.size.x - 12.0, sr.size.y - 14.0))
	for p: Dictionary in get_props():
		if bool(p.get("solid", false)):
			var pr: Rect2 = p["rect"]
			var tex: String = String(p.get("tex", ""))
			if tex == "prop_pine_tree.png" or tex == "prop_lime_tree.png":
				list.append(Rect2(pr.position.x + 20.0, pr.end.y - 22.0, pr.size.x - 40.0, 18.0))
			else:
				list.append(Rect2(pr.position.x + 4.0, pr.position.y + 10.0, maxf(12.0, pr.size.x - 8.0), maxf(10.0, pr.size.y - 12.0)))
	return list


static func get_sight_blockers() -> Array[Rect2]:
	var list: Array[Rect2] = []
	list.append_array(_compute_wall_colliders())
	for b: Dictionary in get_buildings():
		var r: Rect2 = b["rect"]
		list.append(Rect2(r.position.x + 8.0, r.position.y + r.size.y * 0.36, r.size.x - 16.0, r.size.y * 0.58))
	for s: Dictionary in get_stalls():
		list.append(Rect2(s["rect"]))
	for p: Dictionary in get_props():
		if bool(p.get("cover", false)):
			list.append(Rect2(p["rect"]))
	return list


static func get_alley_banners() -> Array[Dictionary]:
	# 6 overhead clothesline & dyed-cloth banner spans strung between opposing Patershol buildings
	return [
		{
			"id": "banner_pat_kraanlei_n",
			"from": Vector2(1676.0, 260.0),
			"to": Vector2(1740.0, 274.0),
			"height_m": 4.2,
			"colors": [Color(0.20, 0.34, 0.58), Color(0.74, 0.22, 0.20), Color(0.88, 0.68, 0.24), Color(0.92, 0.88, 0.78)],
		},
		{
			"id": "banner_pat_kraanlei_s",
			"from": Vector2(1656.0, 528.0),
			"to": Vector2(1940.0, 534.0),
			"height_m": 4.5,
			"colors": [Color(0.68, 0.18, 0.22), Color(0.92, 0.88, 0.78), Color(0.22, 0.44, 0.32), Color(0.24, 0.36, 0.56)],
		},
		{
			"id": "banner_pat_zuivel_w",
			"from": Vector2(2036.0, 612.0),
			"to": Vector2(2044.0, 860.0),
			"height_m": 4.8,
			"colors": [Color(0.84, 0.62, 0.22), Color(0.20, 0.48, 0.30), Color(0.58, 0.20, 0.24), Color(0.90, 0.86, 0.74)],
		},
		{
			"id": "banner_pat_crooked_loom",
			"from": Vector2(2960.0, 320.0),
			"to": Vector2(2952.0, 412.0),
			"height_m": 4.4,
			"colors": [Color(0.76, 0.20, 0.18), Color(0.92, 0.74, 0.24), Color(0.92, 0.88, 0.78), Color(0.76, 0.20, 0.18)],
		},
		{
			"id": "banner_pat_weaver_lane",
			"from": Vector2(3064.0, 512.0),
			"to": Vector2(3272.0, 526.0),
			"height_m": 4.6,
			"colors": [Color(0.86, 0.64, 0.20), Color(0.20, 0.32, 0.56), Color(0.54, 0.22, 0.48), Color(0.88, 0.84, 0.74)],
		},
		{
			"id": "banner_pat_dyer_south",
			"from": Vector2(2812.0, 924.0),
			"to": Vector2(2880.0, 944.0),
			"height_m": 4.1,
			"colors": [Color(0.78, 0.18, 0.20), Color(0.32, 0.36, 0.44), Color(0.88, 0.66, 0.24), Color(0.22, 0.48, 0.34)],
		},
	]


static func get_scheduled_citizens() -> Array[Dictionary]:
	# Exposes all 48 Ghent citizens in the exact format LivingWorldRoutineHelper.setup(region, specs) expects.
	var raw_npcs: Array[Dictionary] = get_npcs()
	var tavern_spots: Array[Vector2] = [
		Vector2(2924.0, 636.0), Vector2(2956.0, 640.0), Vector2(2988.0, 638.0),
		Vector2(2832.0, 646.0), Vector2(3078.0, 644.0), Vector2(2934.0, 656.0),
		Vector2(2976.0, 656.0), Vector2(3096.0, 658.0),
	]
	var shelter_by_district: Dictionary = {
		"gravensteen": Vector2(720.0, 620.0),
		"patershol": Vector2(2952.0, 626.0),
		"vrijdagmarkt": Vector2(4060.0, 344.0),
		"korenlei": Vector2(2836.0, 1780.0),
		"three_towers": Vector2(3324.0, 1940.0),
		"foundry_row": Vector2(820.0, 2140.0),
		"beguinage": Vector2(4686.0, 2110.0),
		"guild_pit": Vector2(1740.0, 3220.0),
		"scheldt_vault": Vector2(4080.0, 3640.0),
		"gatehouses": Vector2(280.0, 1468.0),
	}
	var out: Array[Dictionary] = []
	for i in range(raw_npcs.size()):
		var n: Dictionary = raw_npcs[i]
		var fac: String = String(n.get("faction", "townfolk"))
		var dist_id: String = String(n.get("district", "three_towers"))
		var pos: Vector2 = Vector2(n["pos"])
		var is_guard: bool = (fac == "watch" or fac == "inquisitor")
		var role_tag: String = "guard" if is_guard else ("merchant" if fac == "merchant" else ("smuggler" if fac == "smuggler" else "townsfolk"))
		var raw_wps: Array = n.get("waypoints", [pos])
		var patrol_pts: Array[Vector2] = []
		for wp in raw_wps:
			if wp is Vector2:
				patrol_pts.append(wp)
		if patrol_pts.is_empty():
			patrol_pts.append(pos)
		var base_spd: float = float(n.get("speed", 36.0))
		var sched_spd: float = base_spd if base_spd > 0.0 else (38.0 if not is_guard else 0.0)
		var tavern_pt: Vector2 = tavern_spots[i % tavern_spots.size()]
		var shelter_pt: Vector2 = Vector2(shelter_by_district.get(dist_id, pos))
		var home_pt: Vector2 = pos if is_guard else (pos + Vector2(0.0, -14.0))
		var day_bark: String = String(n.get("bark", "Another busy day in Ghent."))
		var barks: Dictionary = _build_citizen_barks(fac, dist_id, day_bark)
		out.append({
			"id": String(n["id"]),
			"name": String(n["name"]),
			"role": role_tag,
			"tex": String(n.get("tex", "npc_city_burgher")),
			"faction": "civilian" if fac == "townfolk" else fac,
			"courage": float(n.get("courage", 0.42)),
			"pos": pos,
			"home_pos": home_pt,
			"work_pos": pos,
			"tavern_pos": pos if is_guard else tavern_pt,
			"shelter_pos": shelter_pt,
			"patrol_pts": patrol_pts,
			"spd": sched_spd,
			"barks": barks,
			"hp": 4 if fac == "inquisitor" else (3 if fac == "watch" or fac == "smuggler" else 2),
		})
	return out


static func _build_citizen_barks(fac: String, dist_id: String, day_bark: String) -> Dictionary:
	match fac:
		"inquisitor":
			return {
				"dawn": ["Morning muster—check every wagon for smuggled dragon-relics."],
				"day": [day_bark],
				"dusk": ["Seal the iron gates before curfew tolls from St. Bavo."],
				"night": ["Lanterns up! The Brotherhood loves dark canals."],
				"rain": ["Rain won't wash heresy out of Ghent—keep your post!"],
				"dragon": ["Wings over the Belfry! Sound the Inquisitor alarm!"],
			}
		"watch":
			return {
				"dawn": ["Gates unbarred—keep the boulevards clear for grain carts."],
				"day": [day_bark],
				"dusk": ["Evening bell soon—trim your lanterns along the Leie."],
				"night": ["Keep to the lit streets after midnight, citizen."],
				"rain": ["Slick cobbles on every bridge tonight—mind your step."],
				"dragon": ["By the Saints—a dragon over Ghent! Hold formation!"],
			}
		"smuggler":
			return {
				"dawn": ["Mist on the Leie—best hour to pole a quiet barge."],
				"day": [day_bark],
				"dusk": ["Meet me by the Crooked Loom once the Watch changes shift."],
				"night": ["Dark water, muffled oars, fat Florins."],
				"rain": ["Downpour keeps the Catchpoles indoors—good for business."],
				"dragon": ["Ha! Look at that beast—Inquisitors are going to lose their wits!"],
			}
		"merchant":
			return {
				"dawn": ["Shutters up! First barges are unloading at Korenlei."],
				"day": [day_bark],
				"dusk": ["Counting Florins, then a warm pitcher at the Crooked Loom."],
				"night": ["Bolt the strongbox twice before turning in."],
				"rain": ["Tarps over the wool and spices—move it!"],
				"dragon": ["Merciful heaven—keep that fire away from my awnings!"],
			}
		_:
			var dawn_line := "Great Bell Roland wakes the whole city before sunrise." if dist_id == "three_towers" else "Morning mist rising off the River Leie."
			return {
				"dawn": [dawn_line],
				"day": [day_bark],
				"dusk": ["Looms quiet—off to the Crooked Loom for hot stew."],
				"night": ["Keep your lantern high down Patershol lanes."],
				"rain": ["Under the eaves! Ghent rain soaks through three cloaks."],
				"dragon": ["Look up! Black-and-gold wings right over the Three Towers!"],
			}


static func get_rage_spawns() -> Dictionary:
	# RAGE 3D vehicles (4 rideable Riding Horses, 1 Inquisitor Tax-Wagon, 1 Merchant Dray Cart),
	# 18 destructible roadside props, and 3 wooden hitching posts.
	return {
		"horses": [
			{"id": "ghent_horse_brugsepoort",  "type": 3, "pos": Vector2(360.0, 1524.0),  "heading": 0.0,       "faction": "civilian"},
			{"id": "ghent_horse_vrijdagmarkt", "type": 3, "pos": Vector2(4960.0, 660.0),  "heading": PI,        "faction": "merchant"},
			{"id": "ghent_horse_korenlei",     "type": 3, "pos": Vector2(2564.0, 1620.0), "heading": PI * 0.5,  "faction": "civilian"},
			{"id": "ghent_horse_brabantpoort", "type": 3, "pos": Vector2(5440.0, 1572.0), "heading": PI,        "faction": "civilian"},
		],
		"wagons": [
			{"id": "ghent_tax_wagon",     "type": 0, "pos": Vector2(1800.0, 1520.0), "heading": 0.0, "faction": "inquisitor"},
			{"id": "ghent_merchant_dray", "type": 0, "pos": Vector2(4160.0, 1568.0), "heading": PI,  "faction": "merchant"},
		],
		"destructibles": [
			# Vrijdagmarkt (5)
			{"kind": 0, "pos": Vector2(3820.0, 620.0),  "hp": 25.0, "explosive": false},
			{"kind": 1, "pos": Vector2(4140.0, 520.0),  "hp": 20.0, "explosive": false},
			{"kind": 0, "pos": Vector2(4520.0, 620.0),  "hp": 25.0, "explosive": false},
			{"kind": 2, "pos": Vector2(4820.0, 520.0),  "hp": 30.0, "explosive": false},
			{"kind": 1, "pos": Vector2(4840.0, 820.0),  "hp": 20.0, "explosive": true},
			# Patershol (4)
			{"kind": 0, "pos": Vector2(1708.0, 412.0),  "hp": 25.0, "explosive": false},
			{"kind": 1, "pos": Vector2(2180.0, 632.0),  "hp": 20.0, "explosive": false},
			{"kind": 0, "pos": Vector2(3108.0, 540.0),  "hp": 25.0, "explosive": false},
			{"kind": 2, "pos": Vector2(3112.0, 820.0),  "hp": 30.0, "explosive": false},
			# Foundry & Powder Row (5)
			{"kind": 1, "pos": Vector2(460.0, 2060.0),  "hp": 20.0, "explosive": true},
			{"kind": 1, "pos": Vector2(680.0, 2320.0),  "hp": 20.0, "explosive": true},
			{"kind": 0, "pos": Vector2(960.0, 2340.0),  "hp": 25.0, "explosive": false},
			{"kind": 2, "pos": Vector2(1280.0, 2340.0), "hp": 30.0, "explosive": false},
			{"kind": 1, "pos": Vector2(1504.0, 2120.0), "hp": 20.0, "explosive": true},
			# Guild-Pit Arena (4)
			{"kind": 0, "pos": Vector2(660.0, 3260.0),  "hp": 25.0, "explosive": false},
			{"kind": 1, "pos": Vector2(1380.0, 3280.0), "hp": 20.0, "explosive": false},
			{"kind": 2, "pos": Vector2(1460.0, 3620.0), "hp": 30.0, "explosive": false},
			{"kind": 0, "pos": Vector2(880.0, 3840.0),  "hp": 25.0, "explosive": false},
		],
		"hitching_posts": [
			Vector2(340.0, 1468.0),   # Brugsepoort Hitching Post
			Vector2(4996.0, 620.0),   # Vrijdagmarkt Hitching Post
			Vector2(5412.0, 1516.0),  # Brabantpoort Hitching Post
		],
	}


static func get_interior_doorways() -> Array[Dictionary]:
	# 8 Notable Landmark Interiors (12 entries: 8 doors, 3 culverts, 1 breachable wall).
	# Every return_spawn is >= 36px clear of its trigger rect and completely clear of all static colliders.
	return [
		{
			"wing_id": "tavern", "entry_kind": "door",
			"rect": Rect2(2922.0, 594.0, 60.0, 26.0),
			"return_spawn": Vector2(2952.0, 662.0), "return_facing": Vector2.DOWN,
			"label": "Enter The Crooked Loom Tavern",
			"banner_title": "THE CROOKED LOOM", "banner_sub": "Patershol Smugglers' Tavern & Fence Backroom",
		},
		{
			"wing_id": "gravensteen", "entry_kind": "door",
			"rect": Rect2(686.0, 570.0, 68.0, 28.0),
			"return_spawn": Vector2(720.0, 642.0), "return_facing": Vector2.DOWN,
			"label": "Enter Gravensteen Bailiff's Hall",
			"banner_title": "GRAVENSTEEN HALL", "banner_sub": "Castle of the Counts & Bailiff's Garrison",
		},
		{
			"wing_id": "gravensteen", "entry_kind": "culvert",
			"rect": Rect2(356.0, 604.0, 52.0, 44.0),
			"return_spawn": Vector2(452.0, 626.0), "return_facing": Vector2.RIGHT,
			"label": "Slip Into Gravensteen Drainage Culvert",
			"banner_title": "GRAVENSTEEN CULVERT", "banner_sub": "Moat Underpass into the Bailiff's Cellar",
		},
		{
			"wing_id": "ghent_vault", "entry_kind": "door",
			"rect": Rect2(4928.0, 3488.0, 68.0, 24.0),
			"return_spawn": Vector2(4880.0, 3556.0), "return_facing": Vector2.DOWN,
			"label": "Enter The Underground Ghent Vault",
			"banner_title": "THE GHENT VAULT", "banner_sub": "Inquisitor-Seized Brotherhood Strongroom",
		},
		{
			"wing_id": "ghent_vault", "entry_kind": "culvert",
			"rect": Rect2(4934.0, 3740.0, 52.0, 40.0),
			"return_spawn": Vector2(4960.0, 3822.0), "return_facing": Vector2.DOWN,
			"label": "Crawl Through Ghent Vault Culvert",
			"banner_title": "VAULT DRAINAGE VENT", "banner_sub": "Hatchling Underpass Beneath the Strongroom",
		},
		{
			"wing_id": "ghent_vault", "entry_kind": "breach",
			"rect": Rect2(4572.0, 3440.0, 44.0, 80.0),
			"return_spawn": Vector2(4526.0, 3480.0), "return_facing": Vector2.LEFT,
			"label": "Enter Breached Ghent Vault Wall",
			"banner_title": "VAULT WEST BREACH", "banner_sub": "Blasted Masonry Entry into the Ghent Vault",
		},
		{
			"wing_id": "st_bavo", "entry_kind": "door",
			"rect": Rect2(3226.0, 2904.0, 28.0, 64.0),
			"return_spawn": Vector2(3176.0, 2936.0), "return_facing": Vector2.LEFT,
			"label": "Enter St. Bavo's Cathedral",
			"banner_title": "ST. BAVO'S CATHEDRAL", "banner_sub": "Gothic Nave, Tithe Crypt & Choir Loft",
		},
		{
			"wing_id": "belfry", "entry_kind": "door",
			"rect": Rect2(3284.0, 2396.0, 64.0, 28.0),
			"return_spawn": Vector2(3316.0, 2468.0), "return_facing": Vector2.DOWN,
			"label": "Enter Ghent Belfry Bell-Chamber",
			"banner_title": "GHENT BELFRY", "banner_sub": "Great Bell Roland & Charter Strongbox",
		},
		{
			"wing_id": "vleeshuis", "entry_kind": "door",
			"rect": Rect2(3290.0, 1892.0, 68.0, 26.0),
			"return_spawn": Vector2(3324.0, 1962.0), "return_facing": Vector2.DOWN,
			"label": "Enter Groot Vleeshuis Butchers' Hall",
			"banner_title": "GROOT VLEESHUIS", "banner_sub": "Timber-Truss Guild Market & Smokehouse",
		},
		{
			"wing_id": "foundry", "entry_kind": "door",
			"rect": Rect2(804.0, 2106.0, 64.0, 26.0),
			"return_spawn": Vector2(836.0, 2178.0), "return_facing": Vector2.DOWN,
			"label": "Enter Master Smith's Foundry",
			"banner_title": "MASTER SMITH'S FOUNDRY", "banner_sub": "Copper Boiler Works & Smelting Hearth",
		},
		{
			"wing_id": "beguinage", "entry_kind": "door",
			"rect": Rect2(4652.0, 2064.0, 68.0, 26.0),
			"return_spawn": Vector2(4686.0, 2136.0), "return_facing": Vector2.DOWN,
			"label": "Enter St. Elisabeth Beguinage Chapel",
			"banner_title": "ST. ELISABETH CHAPEL", "banner_sub": "Cloister Sanctuary & Apothecary Dispensary",
		},
		{
			"wing_id": "beguinage", "entry_kind": "culvert",
			"rect": Rect2(4808.0, 2816.0, 52.0, 44.0),
			"return_spawn": Vector2(4904.0, 2838.0), "return_facing": Vector2.RIGHT,
			"label": "Crawl Into Beguinage Cellar Culvert",
			"banner_title": "CLOISTER CELLAR VENT", "banner_sub": "Hidden Apothecary Stash Beneath the Infirmary",
		},
	]


static func get_interior_doorway_return(wing_id: String, entry_kind: String = "door") -> Dictionary:
	var doorways: Array[Dictionary] = get_interior_doorways()
	for d: Dictionary in doorways:
		if String(d["wing_id"]) == wing_id and String(d["entry_kind"]) == entry_kind:
			return d
	for d: Dictionary in doorways:
		if String(d["wing_id"]) == wing_id:
			return d
	return {
		"wing_id": wing_id,
		"entry_kind": entry_kind,
		"return_spawn": SPAWN_DEFAULT,
		"return_facing": Vector2.DOWN,
	}
