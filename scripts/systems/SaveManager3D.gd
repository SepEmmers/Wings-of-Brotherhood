class_name SaveManager3D
extends RefCounted

## Full-3D JSON persistence manager for Wings of the Brotherhood.
## Saves and loads GameState + active 3D region & player position to user://wotb_3d_save.json.

const SAVE_PATH := "user://wotb_3d_save.json"


static func _gs() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("GameState")
	return null


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


static func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var abs_path := ProjectSettings.globalize_path(SAVE_PATH)
		DirAccess.remove_absolute(abs_path)


static func save_game(region_id: String, player_pos: Vector3) -> Dictionary:
	var gs := _gs()
	if gs == null:
		return {"ok": false, "error": "GameState autoload is not available."}
	gs.set("active_region_id", region_id)
	gs.set("current_region_id", region_id)
	gs.set("active_saved_pos", player_pos)
	gs.set("has_saved_pos", true)

	var payload: Dictionary = gs.call("to_save_dict")
	payload["save_version"] = 1
	payload["saved_at_unix"] = int(Time.get_unix_time_from_system())
	payload["region_id"] = region_id
	payload["player_pos"] = [player_pos.x, player_pos.y, player_pos.z]

	var json_text := JSON.stringify(payload, "\t")
	var fa := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if fa == null:
		return {
			"ok": false,
			"error": "Could not open %s for writing (err=%d)." % [SAVE_PATH, FileAccess.get_open_error()],
		}
	fa.store_string(json_text)
	fa.close()
	return {
		"ok": true,
		"path": SAVE_PATH,
		"region_id": region_id,
		"player_pos": player_pos,
	}


static func load_game() -> Dictionary:
	var gs := _gs()
	if gs == null:
		return {"ok": false, "error": "GameState autoload is not available."}
	if not has_save():
		return {"ok": false, "error": "No saved 3D expedition found."}
	var fa := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if fa == null:
		return {
			"ok": false,
			"error": "Could not open %s for reading (err=%d)." % [SAVE_PATH, FileAccess.get_open_error()],
		}
	var raw_text := fa.get_as_text()
	fa.close()

	var parser := JSON.new()
	var err := parser.parse(raw_text)
	if err != OK:
		return {
			"ok": false,
			"error": "Corrupt save file (line %d: %s)." % [parser.get_error_line(), parser.get_error_message()],
		}
	var data: Variant = parser.get_data()
	if not (data is Dictionary):
		return {"ok": false, "error": "Save payload is not a JSON object."}

	gs.call("from_save_dict", data as Dictionary)
	return {
		"ok": true,
		"region_id": str(gs.get("active_region_id")),
		"player_pos": Vector3(gs.get("active_saved_pos")),
		"has_saved_pos": bool(gs.get("has_saved_pos")),
	}
