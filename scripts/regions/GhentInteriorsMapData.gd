extends RefCounted

## Spatial blueprint & data tables for the 8-Wing Ghent Cutaway Interior Suite (`ghent_interiors`).
## 8 isolated 960 x 720 cutaway interior wings arranged in a clean 4 x 2 grid (WORLD_SIZE = 3840 x 1440):
##   Wing 0 ("tavern"):      The Crooked Loom Tavern (col 0, row 0)
##   Wing 1 ("gravensteen"): Gravensteen — Bailiff's Hall & Evidence Room (col 1, row 0)
##   Wing 2 ("ghent_vault"): The Underground Ghent Vault (col 2, row 0)
##   Wing 3 ("st_bavo"):     St. Bavo's Cathedral — Nave & Choir (col 3, row 0)
##   Wing 4 ("belfry"):      Ghent Belfry — Clockwork & Bell-Chamber (col 0, row 1)
##   Wing 5 ("vleeshuis"):   Groot Vleeshuis — Great Butchers' Hall (col 1, row 1)
##   Wing 6 ("foundry"):     Master Smith's Foundry & Boiler Works (col 2, row 1)
##   Wing 7 ("beguinage"):   St. Elisabeth Beguinage — Chapel & Apothecary (col 3, row 1)

const WORLD_SIZE := Vector2(3840.0, 1440.0)
const CELL_W := 960.0
const CELL_H := 720.0

const WING_ORDER: Array[String] = [
	"tavern",
	"gravensteen",
	"ghent_vault",
	"st_bavo",
	"belfry",
	"vleeshuis",
	"foundry",
	"beguinage",
]

const WING_TITLES: Dictionary = {
	"tavern": "The Crooked Loom Tavern",
	"gravensteen": "Gravensteen — Bailiff's Hall",
	"ghent_vault": "The Underground Ghent Vault",
	"st_bavo": "St. Bavo's Cathedral",
	"belfry": "Ghent Belfry — Bell-Chamber",
	"vleeshuis": "Groot Vleeshuis — Butchers' Hall",
	"foundry": "Master Smith's Foundry",
	"beguinage": "St. Elisabeth Beguinage",
}

const WING_SUBTITLES: Dictionary = {
	"tavern": "Patershol Taproom & Fence Joris's Back Booth",
	"gravensteen": "Count's Keep, Iron Cells & Confiscated Evidence",
	"ghent_vault": "Inquisitor-Seized Brotherhood Treasury",
	"st_bavo": "Gothic Nave, High Altar & Side Confessional",
	"belfry": "Clockwork Belfry Core & Great Bell Roland",
	"vleeshuis": "Timber-Framed Guild Meat Hall",
	"foundry": "Blast-Furnace, Anvil & Copper Boiler Works",
	"beguinage": "Candlelit Infirmary, Apothecary & Quiet Cot",
}

const FALLBACK_CITY_RETURNS: Dictionary = {
	"tavern": Vector2(2952.0, 624.0),
	"gravensteen": Vector2(720.0, 616.0),
	"gravensteen_culvert": Vector2(382.0, 656.0),
	"ghent_vault": Vector2(4962.0, 3538.0),
	"ghent_vault_culvert": Vector2(4960.0, 3788.0),
	"ghent_vault_breach": Vector2(4528.0, 3480.0),
	"st_bavo": Vector2(3396.0, 3164.0),
	"belfry": Vector2(3316.0, 2444.0),
	"vleeshuis": Vector2(3324.0, 1932.0),
	"foundry": Vector2(784.0, 2148.0),
	"beguinage": Vector2(4686.0, 2104.0),
}


static func normalize_wing_id(wing_id: String) -> String:
	var key: String = wing_id.strip_edges().to_lower()
	if WING_ORDER.has(key):
		return key
	return "tavern"


static func get_wing_index(wing_id: String) -> int:
	var idx: int = WING_ORDER.find(normalize_wing_id(wing_id))
	return idx if idx >= 0 else 0


static func get_wing_origin(wing_id: String) -> Vector2:
	var idx: int = get_wing_index(wing_id)
	var col: int = idx % 4
	var row: int = idx / 4
	return Vector2(float(col) * CELL_W, float(row) * CELL_H)


static func get_wing_cell_rect(wing_id: String) -> Rect2:
	return Rect2(get_wing_origin(wing_id), Vector2(CELL_W, CELL_H))


static func get_wing_bounds(wing_id: String) -> Rect2:
	var o: Vector2 = get_wing_origin(wing_id)
	match normalize_wing_id(wing_id):
		"belfry":
			return Rect2(o.x + 176.0, o.y + 112.0, 608.0, 496.0)
		"st_bavo":
			return Rect2(o.x + 128.0, o.y + 100.0, 704.0, 520.0)
		"vleeshuis":
			return Rect2(o.x + 112.0, o.y + 116.0, 736.0, 492.0)
		_:
			return Rect2(o.x + 128.0, o.y + 112.0, 704.0, 500.0)


static func get_exit_rect(wing_id: String) -> Rect2:
	var b: Rect2 = get_wing_bounds(wing_id)
	return Rect2(b.get_center().x - 36.0, b.end.y - 20.0, 72.0, 34.0)


static func get_secondary_exits(wing_id: String) -> Array[Dictionary]:
	var w: String = normalize_wing_id(wing_id)
	var b: Rect2 = get_wing_bounds(w)
	if w == "gravensteen":
		return [
			{
				"entry_kind": "culvert",
				"label": "Drainage Culvert -> Castle Courtyard",
				"rect": Rect2(b.position.x - 10.0, b.position.y + 240.0, 34.0, 64.0),
			},
		]
	if w == "ghent_vault":
		return [
			{
				"entry_kind": "culvert",
				"label": "Drainage Culvert -> Scheldt Canal",
				"rect": Rect2(b.end.x - 24.0, b.position.y + 372.0, 34.0, 60.0),
			},
			{
				"entry_kind": "breach",
				"label": "Breached Masonry -> Vault Yard",
				"rect": Rect2(b.position.x - 10.0, b.position.y + 244.0, 34.0, 68.0),
			},
		]
	return []


static func get_spawn_for(wing_id: String, entry_kind: String = "door") -> Dictionary:
	var w: String = normalize_wing_id(wing_id)
	var b: Rect2 = get_wing_bounds(w)
	var ek: String = entry_kind.strip_edges().to_lower()
	if w == "gravensteen" and ek == "culvert":
		return {"pos": Vector2(b.position.x + 54.0, b.position.y + 272.0), "facing": Vector2.RIGHT}
	if w == "ghent_vault":
		if ek == "culvert":
			return {"pos": Vector2(b.end.x - 58.0, b.position.y + 402.0), "facing": Vector2.LEFT}
		if ek == "breach":
			return {"pos": Vector2(b.position.x + 58.0, b.position.y + 278.0), "facing": Vector2.RIGHT}
	return {"pos": Vector2(b.get_center().x, b.end.y - 54.0), "facing": Vector2.UP}


static func get_fallback_return_spawn(wing_id: String, entry_kind: String = "door") -> Vector2:
	var w: String = normalize_wing_id(wing_id)
	var ek: String = entry_kind.strip_edges().to_lower()
	var specific_key: String = "%s_%s" % [w, ek]
	if FALLBACK_CITY_RETURNS.has(specific_key):
		return Vector2(FALLBACK_CITY_RETURNS[specific_key])
	return Vector2(FALLBACK_CITY_RETURNS.get(w, Vector2(2860.0, 1568.0)))


# === WING-SPECIFIC KEY POSITIONS & PUZZLE GEOMETRY ===

static func get_vault_partition_rects(gate_open: bool) -> Array[Rect2]:
	var b: Rect2 = get_wing_bounds("ghent_vault")
	var y_wall: float = b.position.y + 214.0
	var gate_x0: float = b.get_center().x - 44.0
	var gate_x1: float = b.get_center().x + 44.0
	var out: Array[Rect2] = [
		Rect2(b.position.x, y_wall, gate_x0 - b.position.x, 24.0),
		Rect2(gate_x1, y_wall, b.end.x - gate_x1, 24.0),
	]
	if not gate_open:
		out.append(Rect2(gate_x0, y_wall, gate_x1 - gate_x0, 24.0))
	return out


static func get_vault_gate_rect() -> Rect2:
	var b: Rect2 = get_wing_bounds("ghent_vault")
	return Rect2(b.get_center().x - 44.0, b.position.y + 214.0, 88.0, 24.0)


static func get_vault_plate_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("ghent_vault")
	return Vector2(b.position.x + 178.0, b.position.y + 308.0)


static func get_vault_lever_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("ghent_vault")
	return Vector2(b.end.x - 146.0, b.position.y + 292.0)


static func get_vault_ledger_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("ghent_vault")
	return Vector2(b.get_center().x, b.position.y + 92.0)


static func get_tavern_hearth_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("tavern")
	return Vector2(b.position.x + 124.0, b.position.y + 28.0)


static func get_tavern_joris_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("tavern")
	return Vector2(b.end.x - 102.0, b.position.y + 114.0)


static func get_gravensteen_chest_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("gravensteen")
	return Vector2(b.end.x - 122.0, b.position.y + 94.0)


static func get_st_bavo_altar_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("st_bavo")
	return Vector2(b.get_center().x, b.position.y + 92.0)


static func get_st_bavo_confessional_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("st_bavo")
	return Vector2(b.position.x + 78.0, b.position.y + 224.0)


static func get_belfry_bell_rope_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("belfry")
	return Vector2(b.get_center().x, b.position.y + 224.0)


static func get_belfry_strongbox_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("belfry")
	return Vector2(b.end.x - 94.0, b.position.y + 96.0)


static func get_vleeshuis_block_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("vleeshuis")
	return Vector2(b.get_center().x, b.position.y + 216.0)


static func get_foundry_forge_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("foundry")
	return Vector2(b.position.x + 156.0, b.position.y + 108.0)


static func get_foundry_anvil_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("foundry")
	return Vector2(b.position.x + 258.0, b.position.y + 204.0)


static func get_beguinage_cot_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("beguinage")
	return Vector2(b.position.x + 118.0, b.position.y + 178.0)


static func get_beguinage_culvert_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("beguinage")
	return Vector2(b.end.x - 84.0, b.position.y + 88.0)


static func get_beguinage_cauldron_pos() -> Vector2:
	var b: Rect2 = get_wing_bounds("beguinage")
	return Vector2(b.get_center().x + 48.0, b.position.y + 184.0)


static func get_wing_furniture(wing_id: String) -> Array[Dictionary]:
	var w: String = normalize_wing_id(wing_id)
	var b: Rect2 = get_wing_bounds(w)
	var x0: float = b.position.x
	var y0: float = b.position.y
	match w:
		"tavern":
			return [
				{"kind": "hearth", "tex": "prop_hearth.png", "rect": Rect2(x0 + 80.0, y0 + 6.0, 92.0, 44.0), "solid": true},
				{"kind": "counter", "tex": "prop_stall_food.png", "rect": Rect2(x0 + 220.0, y0 + 82.0, 224.0, 40.0), "solid": true},
				{"kind": "keg_rack", "tex": "prop_ale_barrel_rack.png", "rect": Rect2(x0 + 236.0, y0 + 18.0, 64.0, 38.0), "solid": true},
				{"kind": "keg_rack", "tex": "prop_ale_barrel_rack.png", "rect": Rect2(x0 + 344.0, y0 + 18.0, 64.0, 38.0), "solid": true},
				{"kind": "booth_wall", "tex": "prop_library_shelf.png", "rect": Rect2(x0 + 510.0, y0 + 16.0, 26.0, 152.0), "solid": true},
				{"kind": "booth_table", "tex": "prop_tavern_table.png", "rect": Rect2(x0 + 566.0, y0 + 124.0, 76.0, 44.0), "solid": true},
				{"kind": "table", "tex": "prop_tavern_table.png", "rect": Rect2(x0 + 96.0, y0 + 228.0, 96.0, 48.0), "solid": true},
				{"kind": "table", "tex": "prop_tavern_table.png", "rect": Rect2(x0 + 96.0, y0 + 344.0, 96.0, 48.0), "solid": true},
				{"kind": "table", "tex": "prop_tavern_table.png", "rect": Rect2(x0 + 492.0, y0 + 286.0, 96.0, 48.0), "solid": true},
			]
		"gravensteen":
			return [
				{"kind": "cell_bars", "tex": "prop_hunter_cage.png", "rect": Rect2(x0 + 42.0, y0 + 22.0, 180.0, 96.0), "solid": true},
				{"kind": "cell_bars", "tex": "prop_hunter_cage.png", "rect": Rect2(x0 + 244.0, y0 + 22.0, 148.0, 96.0), "solid": true},
				{"kind": "chest", "tex": "prop_treasure_chest_closed.png", "rect": Rect2(b.end.x - 144.0, y0 + 72.0, 44.0, 36.0), "solid": true},
				{"kind": "desk", "tex": "prop_archive_desk.png", "rect": Rect2(x0 + 432.0, y0 + 164.0, 88.0, 46.0), "solid": true},
				{"kind": "rack", "tex": "prop_garrison_rack.png", "rect": Rect2(x0 + 586.0, y0 + 224.0, 62.0, 38.0), "solid": true},
				{"kind": "rack", "tex": "prop_garrison_rack.png", "rect": Rect2(x0 + 586.0, y0 + 324.0, 62.0, 38.0), "solid": true},
				{"kind": "pillar", "tex": "prop_crypt_pillar.png", "rect": Rect2(x0 + 188.0, y0 + 296.0, 36.0, 36.0), "solid": true},
				{"kind": "pillar", "tex": "prop_crypt_pillar.png", "rect": Rect2(x0 + 476.0, y0 + 296.0, 36.0, 36.0), "solid": true},
			]
		"ghent_vault":
			return [
				{"kind": "pedestal", "tex": "prop_stained_altar.png", "rect": Rect2(b.get_center().x - 42.0, y0 + 66.0, 84.0, 46.0), "solid": true},
				{"kind": "rack", "tex": "prop_garrison_rack.png", "rect": Rect2(x0 + 66.0, y0 + 66.0, 62.0, 38.0), "solid": true},
				{"kind": "rack", "tex": "prop_garrison_rack.png", "rect": Rect2(b.end.x - 128.0, y0 + 66.0, 62.0, 38.0), "solid": true},
				{"kind": "pillar", "tex": "prop_crypt_pillar.png", "rect": Rect2(x0 + 184.0, y0 + 124.0, 34.0, 34.0), "solid": true},
				{"kind": "pillar", "tex": "prop_crypt_pillar.png", "rect": Rect2(b.end.x - 218.0, y0 + 124.0, 34.0, 34.0), "solid": true},
				{"kind": "pillar", "tex": "prop_crypt_pillar.png", "rect": Rect2(x0 + 184.0, y0 + 382.0, 34.0, 34.0), "solid": true},
				{"kind": "pillar", "tex": "prop_crypt_pillar.png", "rect": Rect2(b.end.x - 218.0, y0 + 382.0, 34.0, 34.0), "solid": true},
			]
		"st_bavo":
			var out: Array[Dictionary] = [
				{"kind": "altar", "tex": "prop_stained_altar.png", "rect": Rect2(b.get_center().x - 58.0, y0 + 64.0, 116.0, 50.0), "solid": true},
				{"kind": "confessional", "tex": "prop_library_shelf.png", "rect": Rect2(x0 + 26.0, y0 + 186.0, 74.0, 64.0), "solid": true},
				{"kind": "pulpit", "tex": "prop_church_pulpit.png", "rect": Rect2(b.end.x - 122.0, y0 + 150.0, 72.0, 52.0), "solid": true},
			]
			for ry: float in [242.0, 316.0, 390.0]:
				out.append({"kind": "pew", "tex": "prop_church_pew.png", "rect": Rect2(x0 + 148.0, y0 + ry, 136.0, 38.0), "solid": true})
				out.append({"kind": "pew", "tex": "prop_church_pew.png", "rect": Rect2(b.end.x - 284.0, y0 + ry, 136.0, 38.0), "solid": true})
			for px: float in [x0 + 104.0, b.end.x - 138.0]:
				for py: float in [y0 + 132.0, y0 + 340.0]:
					out.append({"kind": "pillar", "tex": "prop_crypt_pillar.png", "rect": Rect2(px, py, 34.0, 34.0), "solid": true})
			return out
		"belfry":
			return [
				{"kind": "bell_frame", "tex": "prop_foundry_gantry.png", "rect": Rect2(b.get_center().x - 68.0, y0 + 106.0, 136.0, 64.0), "solid": true},
				{"kind": "gear_housing", "tex": "prop_rope_windlass.png", "rect": Rect2(x0 + 54.0, y0 + 78.0, 96.0, 64.0), "solid": true},
				{"kind": "gear_housing", "tex": "prop_rope_windlass.png", "rect": Rect2(x0 + 54.0, y0 + 286.0, 88.0, 62.0), "solid": true},
				{"kind": "strongbox", "tex": "prop_treasure_chest_closed.png", "rect": Rect2(b.end.x - 118.0, y0 + 76.0, 48.0, 38.0), "solid": true},
				{"kind": "stair_core", "tex": "prop_crypt_stairs.png", "rect": Rect2(b.end.x - 134.0, y0 + 294.0, 74.0, 66.0), "solid": true},
			]
		"vleeshuis":
			return [
				{"kind": "chopping_block", "tex": "prop_tavern_table.png", "rect": Rect2(b.get_center().x - 52.0, y0 + 190.0, 104.0, 50.0), "solid": true},
				{"kind": "butcher_stall", "tex": "prop_stall_food.png", "rect": Rect2(x0 + 56.0, y0 + 82.0, 132.0, 52.0), "solid": true},
				{"kind": "butcher_stall", "tex": "prop_stall_food.png", "rect": Rect2(b.end.x - 188.0, y0 + 82.0, 132.0, 52.0), "solid": true},
				{"kind": "butcher_stall", "tex": "prop_stall_food.png", "rect": Rect2(x0 + 56.0, y0 + 296.0, 132.0, 52.0), "solid": true},
				{"kind": "butcher_stall", "tex": "prop_stall_food.png", "rect": Rect2(b.end.x - 188.0, y0 + 296.0, 132.0, 52.0), "solid": true},
				{"kind": "ham_rack", "tex": "prop_dragon_feed_rack.png", "rect": Rect2(b.get_center().x - 64.0, y0 + 48.0, 128.0, 44.0), "solid": true},
			]
		"foundry":
			return [
				{"kind": "blast_furnace", "tex": "prop_brick_bread_oven.png", "rect": Rect2(x0 + 88.0, y0 + 26.0, 136.0, 82.0), "solid": true},
				{"kind": "anvil", "tex": "prop_anvil_forge.png", "rect": Rect2(x0 + 234.0, y0 + 184.0, 52.0, 40.0), "solid": true},
				{"kind": "trough", "tex": "prop_water_trough.png", "rect": Rect2(x0 + 104.0, y0 + 188.0, 74.0, 38.0), "solid": true},
				{"kind": "workbench", "tex": "prop_tavern_table.png", "rect": Rect2(b.end.x - 210.0, y0 + 96.0, 148.0, 50.0), "solid": true},
				{"kind": "workbench", "tex": "prop_tavern_table.png", "rect": Rect2(b.end.x - 210.0, y0 + 246.0, 148.0, 50.0), "solid": true},
				{"kind": "rack", "tex": "prop_garrison_rack.png", "rect": Rect2(x0 + 62.0, y0 + 324.0, 70.0, 40.0), "solid": true},
				{"kind": "coal_pile", "tex": "prop_mason_yard.png", "rect": Rect2(x0 + 278.0, y0 + 44.0, 92.0, 52.0), "solid": true},
			]
		"beguinage":
			return [
				{"kind": "cot", "tex": "prop_bed.png", "rect": Rect2(x0 + 78.0, y0 + 150.0, 82.0, 52.0), "solid": true},
				{"kind": "cot", "tex": "prop_bed.png", "rect": Rect2(x0 + 78.0, y0 + 286.0, 82.0, 52.0), "solid": true},
				{"kind": "herb_shelf", "tex": "prop_library_shelf.png", "rect": Rect2(x0 + 216.0, y0 + 26.0, 136.0, 46.0), "solid": true},
				{"kind": "herb_shelf", "tex": "prop_library_shelf.png", "rect": Rect2(x0 + 382.0, y0 + 26.0, 136.0, 46.0), "solid": true},
				{"kind": "cauldron", "tex": "prop_herb_cauldron.png", "rect": Rect2(b.get_center().x + 26.0, y0 + 162.0, 46.0, 46.0), "solid": true},
				{"kind": "drying_rack", "tex": "prop_drying_herbs.png", "rect": Rect2(b.end.x - 134.0, y0 + 244.0, 74.0, 48.0), "solid": true},
				{"kind": "chapel_altar", "tex": "prop_archive_desk.png", "rect": Rect2(b.end.x - 144.0, y0 + 344.0, 84.0, 44.0), "solid": true},
			]
	return []


static func get_wing_npcs(wing_id: String) -> Array[Dictionary]:
	var w: String = normalize_wing_id(wing_id)
	var b: Rect2 = get_wing_bounds(w)
	var x0: float = b.position.x
	var y0: float = b.position.y
	match w:
		"tavern":
			return [
				{"id": "int_tav_joris", "name": "Fence Joris", "faction": "smuggler", "tex": "npc_dockhand", "pos": get_tavern_joris_pos(), "speed": 0.0, "waypoints": [get_tavern_joris_pos()], "courage": 0.68, "greed": 0.94, "bark": "Quiet booth, sharp scales."},
				{"id": "int_tav_barkeep", "name": "Tapster Willemijn", "faction": "merchant", "tex": "npc_villager_cook", "pos": Vector2(x0 + 332.0, y0 + 66.0), "speed": 26.0, "waypoints": [Vector2(x0 + 256.0, y0 + 66.0), Vector2(x0 + 408.0, y0 + 66.0)], "courage": 0.56, "greed": 0.62, "bark": "Ale's warm, coin's cold."},
				{"id": "int_tav_weaver", "name": "Patershol Weaver", "faction": "civilian", "tex": "npc_louvain_weaver", "pos": Vector2(x0 + 218.0, y0 + 258.0), "speed": 0.0, "waypoints": [Vector2(x0 + 218.0, y0 + 258.0)], "courage": 0.52, "greed": 0.50, "bark": "Another pint before the night shift."},
				{"id": "int_tav_smug", "name": "Smuggler Dirk", "faction": "smuggler", "tex": "npc_city_sailor", "pos": Vector2(x0 + 462.0, y0 + 312.0), "speed": 28.0, "waypoints": [Vector2(x0 + 430.0, y0 + 312.0), Vector2(x0 + 468.0, y0 + 372.0)], "courage": 0.64, "greed": 0.86, "bark": "Watchmen drink too slow."},
				{"id": "int_tav_watch", "name": "Off-Duty Watchman", "faction": "watch", "tex": "npc_watchman", "pos": Vector2(x0 + 224.0, y0 + 368.0), "speed": 0.0, "waypoints": [Vector2(x0 + 224.0, y0 + 368.0)], "courage": 0.72, "greed": 0.30, "bark": "Keep the brawling outside."},
			]
		"gravensteen":
			return [
				{"id": "int_grav_inq1", "name": "Bailiff's Inquisitor", "faction": "inquisitor", "tex": "npc_inquisitor", "pos": Vector2(x0 + 286.0, y0 + 216.0), "speed": 38.0, "waypoints": [Vector2(x0 + 186.0, y0 + 216.0), Vector2(x0 + 488.0, y0 + 216.0)], "courage": 0.90, "greed": 0.08, "bark": "The evidence room stays sealed."},
				{"id": "int_grav_inq2", "name": "Gaoler Catchpole", "faction": "inquisitor", "tex": "npc_church_hunter", "pos": Vector2(x0 + 504.0, y0 + 376.0), "speed": 36.0, "waypoints": [Vector2(x0 + 332.0, y0 + 376.0), Vector2(x0 + 544.0, y0 + 376.0)], "courage": 0.86, "greed": 0.12, "bark": "Check the iron cell bolts."},
			]
		"ghent_vault":
			return [
				{"id": "int_vault_inq1", "name": "Vault Warden", "faction": "inquisitor", "tex": "npc_inquisitor", "pos": Vector2(x0 + 352.0, y0 + 346.0), "speed": 38.0, "waypoints": [Vector2(x0 + 256.0, y0 + 346.0), Vector2(x0 + 464.0, y0 + 346.0)], "courage": 0.94, "greed": 0.05, "bark": "No Brotherhood rat passes the iron gate."},
				{"id": "int_vault_inq2", "name": "Sanctum Scribe-Guard", "faction": "inquisitor", "tex": "npc_church_hunter", "pos": Vector2(x0 + 464.0, y0 + 148.0), "speed": 34.0, "waypoints": [Vector2(x0 + 244.0, y0 + 148.0), Vector2(x0 + 488.0, y0 + 148.0)], "courage": 0.88, "greed": 0.08, "bark": "Vane's Blood-Ledger leaves for Namur at dawn."},
			]
		"st_bavo":
			return [
				{"id": "int_bavo_zealot1", "name": "Cathedral Zealot", "faction": "inquisitor", "tex": "npc_inquisitor", "pos": Vector2(x0 + 352.0, y0 + 188.0), "speed": 34.0, "waypoints": [Vector2(x0 + 236.0, y0 + 188.0), Vector2(x0 + 468.0, y0 + 188.0)], "courage": 0.90, "greed": 0.06, "bark": "Guard the gilded altar vessels."},
				{"id": "int_bavo_zealot2", "name": "Choir Warden", "faction": "inquisitor", "tex": "npc_city_monk", "pos": Vector2(x0 + 352.0, y0 + 348.0), "speed": 30.0, "waypoints": [Vector2(x0 + 352.0, y0 + 248.0), Vector2(x0 + 352.0, y0 + 444.0)], "courage": 0.78, "greed": 0.12, "bark": "Silence inside St. Bavo's nave."},
			]
		"belfry":
			return [
				{"id": "int_belfry_keeper", "name": "Bell-Keeper Maerten", "faction": "watch", "tex": "npc_louvain_mason", "pos": Vector2(x0 + 216.0, y0 + 228.0), "speed": 26.0, "waypoints": [Vector2(x0 + 184.0, y0 + 206.0), Vector2(x0 + 248.0, y0 + 318.0)], "courage": 0.62, "greed": 0.40, "bark": "Keep hands off Great Bell Roland's rope!"},
			]
		"vleeshuis":
			return [
				{"id": "int_vlees_roel", "name": "Guildmaster Roel", "faction": "merchant", "tex": "npc_city_burgher", "pos": Vector2(b.get_center().x + 84.0, y0 + 214.0), "speed": 0.0, "waypoints": [Vector2(b.get_center().x + 84.0, y0 + 214.0)], "courage": 0.64, "greed": 0.70, "bark": "Step up to the block if you know a clean blade."},
				{"id": "int_vlees_butcher1", "name": "Rival Butcher Klaas", "faction": "merchant", "tex": "npc_city_cooper", "pos": Vector2(x0 + 216.0, y0 + 148.0), "speed": 28.0, "waypoints": [Vector2(x0 + 216.0, y0 + 148.0), Vector2(x0 + 216.0, y0 + 318.0)], "courage": 0.78, "greed": 0.66, "bark": "Touch my smoked hams and taste iron."},
				{"id": "int_vlees_butcher2", "name": "Butcher Hendrik", "faction": "merchant", "tex": "npc_dockhand", "pos": Vector2(b.end.x - 216.0, y0 + 278.0), "speed": 28.0, "waypoints": [Vector2(b.end.x - 216.0, y0 + 148.0), Vector2(b.end.x - 216.0, y0 + 318.0)], "courage": 0.74, "greed": 0.64, "bark": "Fresh quarters for the Guild Hall!"},
			]
		"foundry":
			return [
				{"id": "int_fnd_willem", "name": "Master Smith Willem", "faction": "merchant", "tex": "npc_louvain_mason", "pos": Vector2(x0 + 298.0, y0 + 166.0), "speed": 0.0, "waypoints": [Vector2(x0 + 298.0, y0 + 166.0)], "courage": 0.82, "greed": 0.54, "bark": "Hands off my copper boilers unless you've got coin!"},
				{"id": "int_fnd_apprentice", "name": "Bellows Apprentice", "faction": "civilian", "tex": "npc_city_apprentice", "pos": Vector2(x0 + 206.0, y0 + 286.0), "speed": 30.0, "waypoints": [Vector2(x0 + 180.0, y0 + 286.0), Vector2(x0 + 340.0, y0 + 286.0)], "courage": 0.40, "greed": 0.58, "bark": "Watch the pitch barrels near the hearth!"},
			]
		"beguinage":
			return [
				{"id": "int_beg_sister", "name": "Sister Clara-Marie", "faction": "civilian", "tex": "npc_city_apothecary", "pos": Vector2(b.get_center().x - 32.0, y0 + 188.0), "speed": 22.0, "waypoints": [Vector2(b.get_center().x - 68.0, y0 + 188.0), Vector2(b.get_center().x - 10.0, y0 + 244.0)], "courage": 0.34, "greed": 0.16, "bark": "Rest upon the cot, child. No Watchman shouts here."},
				{"id": "int_beg_herbalist", "name": "Novice Griet", "faction": "civilian", "tex": "npc_louvain_student", "pos": Vector2(b.end.x - 166.0, y0 + 216.0), "speed": 0.0, "waypoints": [Vector2(b.end.x - 166.0, y0 + 216.0)], "courage": 0.28, "greed": 0.18, "bark": "Valerian and ash-root steep best by candlelight."},
			]
	return []


static func get_wing_sandbox_props(wing_id: String) -> Array[Dictionary]:
	var w: String = normalize_wing_id(wing_id)
	var b: Rect2 = get_wing_bounds(w)
	var x0: float = b.position.x
	var y0: float = b.position.y
	match w:
		"tavern":
			return [
				{"id": "int_tav_keg", "kind": "barrel", "name": "Crooked Loom Ale Cask", "tex": "prop_barrel.png", "pos": Vector2(x0 + 198.0, y0 + 136.0), "weight": 1.3, "flammable": true},
				{"id": "int_tav_flagon", "kind": "candlestick", "name": "Silver Taproom Flagon", "tex": "prop_altar_candle.png", "pos": Vector2(x0 + 448.0, y0 + 140.0), "weight": 0.6, "flammable": false, "shiny_value": 16, "owner_faction": "merchant", "owner_id": "int_tav_barkeep"},
			]
		"gravensteen":
			return [
				{"id": "int_grav_keg", "kind": "powder_keg", "name": "Garrison Powder Keg", "tex": "prop_barrel.png", "pos": Vector2(x0 + 128.0, y0 + 382.0), "weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.52, 0.38), "owner_faction": "inquisitor"},
				{"id": "int_grav_seal", "kind": "candlestick", "name": "Bailiff's Silver Seal", "tex": "prop_altar_candle.png", "pos": Vector2(x0 + 474.0, y0 + 224.0), "weight": 0.7, "flammable": false, "shiny_value": 24, "owner_faction": "inquisitor", "owner_id": "int_grav_inq1"},
			]
		"ghent_vault":
			return [
				{"id": "int_vault_weight_crate", "kind": "crate", "name": "Ironbound Treasury Crate", "tex": "prop_crate.png", "pos": Vector2(x0 + 266.0, y0 + 384.0), "weight": 1.5, "flammable": false},
				{"id": "int_vault_keg", "kind": "powder_keg", "name": "Vault Blasting Keg", "tex": "prop_barrel.png", "pos": Vector2(x0 + 124.0, y0 + 386.0), "weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.50, 0.36)},
				{"id": "int_vault_reliquary", "kind": "candlestick", "name": "Gilded Church Reliquary", "tex": "prop_altar_candle.png", "pos": Vector2(b.get_center().x + 96.0, y0 + 102.0), "weight": 0.8, "flammable": false, "shiny_value": 45, "owner_faction": "inquisitor", "owner_id": "int_vault_inq2"},
			]
		"st_bavo":
			return [
				{"id": "int_bavo_candle_l", "kind": "candlestick", "name": "Gilded Altar Candelabra", "tex": "prop_altar_candle.png", "pos": Vector2(b.get_center().x - 86.0, y0 + 108.0), "weight": 0.7, "flammable": false, "shiny_value": 32, "owner_faction": "inquisitor", "owner_id": "int_bavo_zealot1"},
				{"id": "int_bavo_candle_r", "kind": "candlestick", "name": "Gilded Choir Candelabra", "tex": "prop_altar_candle.png", "pos": Vector2(b.get_center().x + 86.0, y0 + 108.0), "weight": 0.7, "flammable": false, "shiny_value": 32, "owner_faction": "inquisitor", "owner_id": "int_bavo_zealot1"},
			]
		"belfry":
			return [
				{"id": "int_belfry_crate", "kind": "crate", "name": "Clockwork Oil Crate", "tex": "prop_crate.png", "pos": Vector2(x0 + 168.0, y0 + 372.0), "weight": 1.1, "flammable": true},
			]
		"vleeshuis":
			return [
				{"id": "int_vlees_ham", "kind": "meat_cut", "name": "Prime Ghent Ham", "tex": "prop_mutton_joint.png", "pos": Vector2(x0 + 124.0, y0 + 156.0), "weight": 0.8, "flammable": true, "owner_faction": "merchant", "owner_id": "int_vlees_butcher1"},
				{"id": "int_vlees_salt", "kind": "crate", "name": "Curing Salt Crate", "tex": "prop_crate.png", "pos": Vector2(b.end.x - 124.0, y0 + 374.0), "weight": 1.2, "flammable": true, "owner_faction": "merchant", "owner_id": "int_vlees_butcher2"},
			]
		"foundry":
			return [
				{"id": "int_fnd_boiler_1", "kind": "copper_boiler", "name": "Riveted Copper Boiler", "tex": "prop_bell_mould.png", "pos": Vector2(b.end.x - 156.0, y0 + 158.0), "weight": 1.5, "flammable": false, "shiny_value": 40, "tint": Color(0.98, 0.72, 0.44), "owner_faction": "merchant", "owner_id": "int_fnd_willem"},
				{"id": "int_fnd_boiler_2", "kind": "copper_boiler", "name": "Distillery Copper Boiler", "tex": "prop_bell_mould.png", "pos": Vector2(b.end.x - 156.0, y0 + 308.0), "weight": 1.5, "flammable": false, "shiny_value": 40, "tint": Color(0.98, 0.72, 0.44), "owner_faction": "merchant", "owner_id": "int_fnd_willem"},
				{"id": "int_fnd_pitch_1", "kind": "powder_keg", "name": "Explosive Pitch Barrel", "tex": "prop_barrel.png", "pos": Vector2(x0 + 382.0, y0 + 236.0), "weight": 1.4, "flammable": true, "explosive": true, "tint": Color(1.0, 0.50, 0.34)},
				{"id": "int_fnd_pitch_2", "kind": "oil_keg", "name": "Quenching Pitch Cask", "tex": "prop_barrel.png", "pos": Vector2(x0 + 168.0, y0 + 356.0), "weight": 1.3, "flammable": true, "explosive": true, "tint": Color(0.98, 0.68, 0.32)},
			]
		"beguinage":
			return [
				{"id": "int_beg_herbs", "kind": "crate", "name": "Apothecary Herb Crate", "tex": "prop_crate.png", "pos": Vector2(b.end.x - 216.0, y0 + 344.0), "weight": 0.9, "flammable": true},
			]
	return []


static func get_wing_lights(wing_id: String) -> Array[Dictionary]:
	var w: String = normalize_wing_id(wing_id)
	var b: Rect2 = get_wing_bounds(w)
	var x0: float = b.position.x
	var y0: float = b.position.y
	var cx: float = b.get_center().x
	match w:
		"tavern":
			return [
				{"pos": get_tavern_hearth_pos() + Vector2(0.0, 26.0), "color": Color(1.0, 0.62, 0.24), "energy": 3.0, "range": 11.0},
				{"pos": Vector2(cx, y0 + 140.0), "color": Color(1.0, 0.78, 0.40), "energy": 2.3, "range": 9.5},
				{"pos": Vector2(b.end.x - 108.0, y0 + 140.0), "color": Color(1.0, 0.74, 0.36), "energy": 2.2, "range": 8.5},
				{"pos": Vector2(x0 + 148.0, y0 + 310.0), "color": Color(1.0, 0.76, 0.38), "energy": 2.0, "range": 8.5},
			]
		"gravensteen":
			return [
				{"pos": Vector2(x0 + 160.0, y0 + 170.0), "color": Color(1.0, 0.72, 0.34), "energy": 2.4, "range": 9.5},
				{"pos": Vector2(b.end.x - 140.0, y0 + 130.0), "color": Color(1.0, 0.78, 0.38), "energy": 2.6, "range": 9.5},
				{"pos": Vector2(cx, y0 + 340.0), "color": Color(0.95, 0.76, 0.44), "energy": 2.1, "range": 9.0},
			]
		"ghent_vault":
			return [
				{"pos": Vector2(cx, y0 + 112.0), "color": Color(1.0, 0.80, 0.36), "energy": 2.9, "range": 10.5},
				{"pos": Vector2(x0 + 172.0, y0 + 320.0), "color": Color(1.0, 0.68, 0.30), "energy": 2.4, "range": 9.5},
				{"pos": Vector2(b.end.x - 168.0, y0 + 320.0), "color": Color(1.0, 0.68, 0.30), "energy": 2.4, "range": 9.5},
			]
		"st_bavo":
			return [
				{"pos": Vector2(cx, y0 + 114.0), "color": Color(1.0, 0.84, 0.44), "energy": 2.9, "range": 11.0},
				{"pos": Vector2(x0 + 180.0, y0 + 260.0), "color": Color(0.74, 0.86, 1.0), "energy": 2.0, "range": 9.5},
				{"pos": Vector2(b.end.x - 180.0, y0 + 260.0), "color": Color(0.74, 0.86, 1.0), "energy": 2.0, "range": 9.5},
				{"pos": Vector2(cx, y0 + 420.0), "color": Color(1.0, 0.82, 0.48), "energy": 2.1, "range": 9.0},
			]
		"belfry":
			return [
				{"pos": Vector2(cx, y0 + 186.0), "color": Color(1.0, 0.80, 0.40), "energy": 2.8, "range": 10.5},
				{"pos": Vector2(x0 + 124.0, y0 + 206.0), "color": Color(1.0, 0.72, 0.34), "energy": 2.1, "range": 8.5},
				{"pos": Vector2(b.end.x - 118.0, y0 + 124.0), "color": Color(1.0, 0.82, 0.38), "energy": 2.2, "range": 8.5},
			]
		"vleeshuis":
			return [
				{"pos": Vector2(cx, y0 + 190.0), "color": Color(1.0, 0.80, 0.44), "energy": 2.7, "range": 10.5},
				{"pos": Vector2(x0 + 148.0, y0 + 190.0), "color": Color(1.0, 0.76, 0.38), "energy": 2.2, "range": 9.0},
				{"pos": Vector2(b.end.x - 148.0, y0 + 190.0), "color": Color(1.0, 0.76, 0.38), "energy": 2.2, "range": 9.0},
			]
		"foundry":
			return [
				{"pos": get_foundry_forge_pos() + Vector2(0.0, 32.0), "color": Color(1.0, 0.46, 0.14), "energy": 3.5, "range": 12.5},
				{"pos": get_foundry_anvil_pos(), "color": Color(1.0, 0.64, 0.24), "energy": 2.6, "range": 9.5},
				{"pos": Vector2(b.end.x - 156.0, y0 + 220.0), "color": Color(1.0, 0.76, 0.38), "energy": 2.2, "range": 9.0},
			]
		"beguinage":
			return [
				{"pos": get_beguinage_cauldron_pos(), "color": Color(0.68, 0.96, 0.74), "energy": 2.2, "range": 8.5},
				{"pos": get_beguinage_cot_pos() + Vector2(40.0, 12.0), "color": Color(1.0, 0.84, 0.52), "energy": 2.3, "range": 9.5},
				{"pos": Vector2(b.end.x - 140.0, y0 + 140.0), "color": Color(1.0, 0.82, 0.48), "energy": 2.1, "range": 9.0},
			]
	return []


static func get_static_colliders_for_wing(wing_id: String, vault_gate_open: bool = false) -> Array[Rect2]:
	var w: String = normalize_wing_id(wing_id)
	var b: Rect2 = get_wing_bounds(w)
	var out: Array[Rect2] = [
		Rect2(b.position.x - 40.0, b.position.y - 40.0, b.size.x + 80.0, 40.0),
		Rect2(b.position.x - 40.0, b.end.y, b.size.x + 80.0, 40.0),
		Rect2(b.position.x - 40.0, b.position.y, 40.0, b.size.y),
		Rect2(b.end.x, b.position.y, 40.0, b.size.y),
	]
	if w == "ghent_vault":
		out.append_array(get_vault_partition_rects(vault_gate_open))
	for f: Dictionary in get_wing_furniture(w):
		if bool(f.get("solid", true)):
			var fr: Rect2 = Rect2(f["rect"])
			out.append(Rect2(fr.position.x + 4.0, fr.position.y + 8.0, maxf(12.0, fr.size.x - 8.0), maxf(10.0, fr.size.y - 10.0)))
	return out
