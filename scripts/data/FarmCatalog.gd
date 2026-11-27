class_name FarmCatalog
extends RefCounted

## Canonical Milestone F1 definitions for Brabant Farmstead hub stations,
## crop plots, seed prices, growth times, and market sell values.

const CROP_ORDER: Array[String] = ["turnip", "barley", "hops", "flax", "fen_herb"]

const CROPS: Dictionary = {
	"turnip": {
		"name": "Flemish Turnips",
		"seed_cost": 6,
		"grow_sec": 150.0,
		"sell_price": 7,
		"yield": 2,
		"bond_bonus": 0,
		"sprite": "prop_crop_turnip.png",
		"tint": Color(0.86, 0.72, 0.94),
		"desc": "Hardy fen staple (2m30s). Pack 2 into a Dragon Ration.",
	},
	"barley": {
		"name": "Brabant Barley",
		"seed_cost": 12,
		"grow_sec": 240.0,
		"sell_price": 14,
		"yield": 2,
		"bond_bonus": 0,
		"sprite": "prop_crop_barley.png",
		"tint": Color(0.96, 0.84, 0.42),
		"desc": "Golden malting grain (4m) for water-mill mash vats.",
	},
	"hops": {
		"name": "Fen Hops",
		"seed_cost": 22,
		"grow_sec": 340.0,
		"sell_price": 24,
		"yield": 2,
		"bond_bonus": 0,
		"sprite": "prop_crop_hops.png",
		"tint": Color(0.56, 0.88, 0.44),
		"desc": "Aromatic cones (5m40s) prized by illegal Brabant brewers.",
	},
	"flax": {
		"name": "Bruges Blue Flax",
		"seed_cost": 34,
		"grow_sec": 450.0,
		"sell_price": 36,
		"yield": 2,
		"bond_bonus": 0,
		"sprite": "prop_crop_flax.png",
		"tint": Color(0.54, 0.78, 0.98),
		"desc": "Fine Flemish linen stalks (7m30s) sought by city guilds.",
	},
	"fen_herb": {
		"name": "Alchemical Fen-Herb",
		"seed_cost": 55,
		"grow_sec": 600.0,
		"sell_price": 95,
		"yield": 1,
		"bond_bonus": 2,
		"sprite": "prop_crop_fen_herb.png",
		"tint": Color(0.96, 0.78, 0.34),
		"desc": "Slow ember-moss herb (10m). Grants +2 Dragon Bond.",
	},
}

const PLOT_POSITIONS: Array[Vector2] = [
	# West Meadow 2x2 Bed (unlocked at start)
	Vector2(400, 492),
	Vector2(484, 492),
	Vector2(400, 576),
	Vector2(484, 576),
	# South-West Mill Field 2x2 Bed (overgrown until cleared)
	Vector2(604, 814),
	Vector2(688, 814),
	Vector2(604, 898),
	Vector2(688, 898),
]

const PLOT_UNLOCK_COSTS: Array[int] = [0, 0, 0, 0, 40, 75, 120, 180]

const MAIL_PERCH_POS := Vector2(868, 566)
const TRAVEL_POST_POS := Vector2(772, 650)
const SEED_SHED_POS := Vector2(1062, 512)
const HOARD_ALCOVE_POS := Vector2(1196, 512)

const LIVESTOCK_ORDER: Array[String] = ["chicken", "pig", "sheep", "cow"]

const LIVESTOCK: Dictionary = {
	"chicken": {
		"name": "Fen Hen",
		"pen": 0,
		"buy_cost": 45,
		"produce_id": "eggs",
		"produce_name": "Fen Eggs",
		"produce_sec": 180.0,
		"sell_price": 10,
		"sprite_prefix": "animal_chicken",
		"pixel_size": 0.044,
	},
	"pig": {
		"name": "Flemish Hog",
		"pen": 0,
		"buy_cost": 95,
		"produce_id": "pork",
		"produce_name": "Smoked Pork",
		"produce_sec": 260.0,
		"sell_price": 22,
		"sprite_prefix": "animal_pig",
		"pixel_size": 0.052,
	},
	"sheep": {
		"name": "Brabant Ewe",
		"pen": 1,
		"buy_cost": 135,
		"produce_id": "wool",
		"produce_name": "Flanders Wool",
		"produce_sec": 320.0,
		"sell_price": 32,
		"sprite_prefix": "animal_sheep",
		"pixel_size": 0.054,
	},
	"cow": {
		"name": "Flemish Dairy Cow",
		"pen": 1,
		"buy_cost": 240,
		"produce_id": "milk",
		"produce_name": "Brabant Milk",
		"produce_sec": 400.0,
		"sell_price": 55,
		"sprite_prefix": "animal_cow",
		"pixel_size": 0.062,
	},
}

const PRODUCE_ORDER: Array[String] = ["eggs", "pork", "wool", "milk"]
const PRODUCE_INFO: Dictionary = {
	"eggs": {"name": "Fen Eggs", "sell_price": 10},
	"pork": {"name": "Smoked Pork", "sell_price": 22},
	"wool": {"name": "Flanders Wool", "sell_price": 32},
	"milk": {"name": "Brabant Milk", "sell_price": 55},
}

const PEN_SPECS: Array[Dictionary] = [
	{
		"id": 0,
		"name": "Small Stock Yard — Hens & Hogs",
		"rect": Rect2(1144, 834, 180, 146),
		"gate_pos": Vector2(1188, 834),
		"max_animals": 6,
	},
	{
		"id": 1,
		"name": "East Fen Pasture — Sheep & Cows",
		"rect": Rect2(1432, 448, 244, 184),
		"gate_pos": Vector2(1432, 540),
		"max_animals": 6,
	},
]

const HOARD_TIERS: Array[Dictionary] = [
	{"min_value": 0, "max_stage": 1, "title": "Straw Roost & Loose Coppers"},
	{"min_value": 180, "max_stage": 2, "title": "Glinting Chalice Heap (Stage 2 Fledgling Unlocked!)"},
	{"min_value": 480, "max_stage": 2, "title": "Gilded Candlestick Pile"},
	{"min_value": 950, "max_stage": 3, "title": "Vault-Worthy Gold Mound (Stage 3 Young Drake Unlocked!)"},
	{"min_value": 1800, "max_stage": 4, "title": "Sovereign Dragon Mountain (Stage 4 Awakened Wyrm Unlocked!)"},
]


static func get_plot_unlock_cost(idx: int) -> int:
	if idx < 0 or idx >= PLOT_UNLOCK_COSTS.size():
		return 0
	return PLOT_UNLOCK_COSTS[idx]


static func get_crop(crop_id: String) -> Dictionary:
	return CROPS.get(crop_id, {})


static func get_livestock(kind: String) -> Dictionary:
	return LIVESTOCK.get(kind, {})


static func get_hoard_tier(value: int) -> int:
	var tier := 0
	for i in range(HOARD_TIERS.size()):
		if value >= int(HOARD_TIERS[i]["min_value"]):
			tier = i
	return tier


static func get_hoard_tier_info(tier: int) -> Dictionary:
	var idx := clampi(tier, 0, HOARD_TIERS.size() - 1)
	return HOARD_TIERS[idx]


static func get_max_stage_for_hoard(value: int) -> int:
	return int(get_hoard_tier_info(get_hoard_tier(value)).get("max_stage", 1))
