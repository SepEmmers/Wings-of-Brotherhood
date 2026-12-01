extends RefCounted

## Isolated 3-Chamber Subterranean First Golden Dragon Shrine (1600x960):
##   Room 1 (West, x=112..534):   Hall of the Devildragon Relief — Fallen Inquisitor Sapper's journal,
##                                Pushable Keystone Boulder + Reset Counterweight Lever -> Bronze Weight Plate
##                                -> Runic Conduit -> Serpent Vent -> Sculpted Portcullis Gate 1.
##   Room 2 (Mid,  x=572..1068):  Chasm of the Flooded Conduit — Subterranean waterfall & broken bridge stubs,
##                                Rope Grapple Posts, Timed Retractable Floor Spikes, Twin Golden Braziers,
##                                Bronze Suppression Lever & Secret Brotherhood Reliquary Chest -> Gate 2.
##   Room 3 (East, x=1106..1492): Golden Sanctum Vault — 4 Sanctum Flame Columns, Ancient Vow Tablet,
##                                Stepped Golden Dais (Old Heverlee Shrine Key) -> Golden Bond Pulse
##                                -> Sliding East Wall Seal & Sun-Lit Escape Stairs to Overlook Camp.

const WORLD_SIZE := Vector2(1600, 960)

const ENTRY_SPAWN := Vector2(328, 742)
const EXIT_SOUTH_RECT := Rect2(288, 768, 80, 44)
const BACK_STAIRS_RECT := Rect2(1416, 444, 68, 72)

# Room 1: Hall of the Devildragon Relief
const RELIEF_POS := Vector2(328, 184)
const BOULDER_START_POS := Vector2(228, 480)
const PLATE_POS := Vector2(396, 480)
const SERPENT_VENT_POS := Vector2(492, 344)
const RESET_LEVER_POS := Vector2(158, 560)
const SCOUT_NOTE_POS := Vector2(174, 718)
const GATE1_RECT := Rect2(534, 434, 38, 92)

# Room 2: Chasm of the Flooded Conduit
const CHASM_RECT := Rect2(764, 152, 116, 656)
const WATERFALL_POS := Vector2(822, 156)
const CHASM_POST_W := Vector2(732, 480)
const CHASM_POST_E := Vector2(912, 480)
const SCONCE_W_POS := Vector2(708, 340)
const SCONCE_E_POS := Vector2(936, 340)
const SPIKE_LEVER_POS := Vector2(1028, 636)
const SECRET_CHEST_POS := Vector2(982, 204)
const GATE2_RECT := Rect2(1068, 434, 38, 92)

# Room 3: Golden Sanctum Vault
const PEDESTAL_POS := Vector2(1284, 476)
const TABLET_POS := Vector2(1284, 188)


static func get_room_floors() -> Array[Rect2]:
	return [
		Rect2(112, 152, 422, 656),   # Room 1: Hall of the Devildragon Relief
		Rect2(572, 152, 496, 656),   # Room 2: Chasm of the Flooded Conduit
		Rect2(1106, 152, 386, 656),  # Room 3: Golden Sanctum Vault
		Rect2(534, 434, 38, 92),     # Threshold 1->2
		Rect2(1068, 434, 38, 92),    # Threshold 2->3
	]


static func get_pillars() -> Array[Vector2]:
	return [
		# Room 1 colonnade framing North Apse & South Entry
		Vector2(204, 244),
		Vector2(452, 244),
		Vector2(204, 646),
		Vector2(452, 646),
		# Room 2 colonnade
		Vector2(624, 244),
		Vector2(624, 686),
		Vector2(1020, 720),
	]


static func get_sanctum_columns() -> Array[Vector2]:
	return [
		Vector2(1176, 356),
		Vector2(1392, 356),
		Vector2(1176, 596),
		Vector2(1392, 596),
	]


static func get_wall_braziers() -> Array[Vector2]:
	return [
		Vector2(228, 162),
		Vector2(428, 162),
		Vector2(636, 162),
		Vector2(1184, 162),
		Vector2(1384, 162),
	]


static func get_guardian_statues() -> Array[Vector2]:
	return [
		Vector2(506, 404),
		Vector2(506, 556),
		Vector2(1042, 404),
		Vector2(1042, 556),
	]


static func get_spike_traps() -> Array[Dictionary]:
	# Rhythmic floor spike plates in Room 2 (never blocking spawns, grapple landings, or sconce stand points)
	return [
		{"id": "spk_w1", "pos": Vector2(650, 398), "phase": 0.0},
		{"id": "spk_w2", "pos": Vector2(708, 406), "phase": 0.5},
		{"id": "spk_e1", "pos": Vector2(936, 406), "phase": 0.25},
		{"id": "spk_e2", "pos": Vector2(996, 398), "phase": 0.75},
		{"id": "spk_ne1", "pos": Vector2(954, 274), "phase": 0.5},
		{"id": "spk_ne2", "pos": Vector2(1012, 274), "phase": 0.0},
	]


static func get_conduit_segments() -> Array[Dictionary]:
	# Floor-inset golden runic conduit channels linking puzzle triggers to gates
	return [
		# Group "plate": Weight Plate -> Serpent Vent
		{"group": "plate", "rect": Rect2(396, 476, 98, 8)},
		{"group": "plate", "rect": Rect2(488, 344, 8, 140)},
		# Group "gate1": Serpent Vent -> Gate 1
		{"group": "gate1", "rect": Rect2(492, 340, 44, 8)},
		{"group": "gate1", "rect": Rect2(522, 344, 8, 136)},
		# Group "sconce_w": West Sconce -> Chasm West Rim
		{"group": "sconce_w", "rect": Rect2(704, 340, 8, 140)},
		{"group": "sconce_w", "rect": Rect2(708, 476, 56, 8)},
		# Group "sconce_e": East Sconce -> Gate 2
		{"group": "sconce_e", "rect": Rect2(932, 340, 8, 140)},
		{"group": "sconce_e", "rect": Rect2(936, 476, 134, 8)},
	]


static func get_static_colliders(gate1_open: bool, gate2_open: bool) -> Array[Rect2]:
	var out: Array[Rect2] = [
		# Outer chamber boundaries
		Rect2(60, 100, 1480, 52),
		Rect2(60, 808, 1480, 52),
		Rect2(60, 100, 52, 760),
		Rect2(1492, 100, 52, 760),
		# Inner dividing walls around Thresholds 1 (x=534..572) & 2 (x=1068..1106)
		Rect2(534, 152, 38, 282),
		Rect2(534, 526, 38, 282),
		Rect2(1068, 152, 38, 282),
		Rect2(1068, 526, 38, 282),
		# Chasm water gap (passable only via Rope Anchor posts)
		CHASM_RECT,
		# Pedestal, sconces, grapple posts, chest, levers
		Rect2(PEDESTAL_POS - Vector2(18, 14), Vector2(36, 28)),
		Rect2(SCONCE_W_POS - Vector2(12, 10), Vector2(24, 22)),
		Rect2(SCONCE_E_POS - Vector2(12, 10), Vector2(24, 22)),
		Rect2(CHASM_POST_W - Vector2(10, 10), Vector2(20, 20)),
		Rect2(CHASM_POST_E - Vector2(10, 10), Vector2(20, 20)),
		Rect2(SECRET_CHEST_POS - Vector2(16, 12), Vector2(32, 24)),
		Rect2(RESET_LEVER_POS - Vector2(10, 10), Vector2(20, 20)),
		Rect2(SPIKE_LEVER_POS - Vector2(10, 10), Vector2(20, 20)),
	]
	for p: Vector2 in get_pillars():
		out.append(Rect2(p - Vector2(14, 14), Vector2(28, 28)))
	for sc: Vector2 in get_sanctum_columns():
		out.append(Rect2(sc - Vector2(14, 14), Vector2(28, 28)))
	for gs: Vector2 in get_guardian_statues():
		out.append(Rect2(gs - Vector2(12, 12), Vector2(24, 24)))
	if not gate1_open:
		out.append(GATE1_RECT)
	if not gate2_open:
		out.append(GATE2_RECT)
	return out
