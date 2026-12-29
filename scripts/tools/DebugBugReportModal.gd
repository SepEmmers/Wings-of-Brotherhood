extends PanelContainer

## Fast 1-key in-game Bug / Problem Reporter modal for Debug Playthrough Mode.
## Captures a screenshot BEFORE opening, displays auto-collected diagnostic context,
## and lets the tester tag category + severity + short note in seconds.

signal report_submitted(category: String, severity: String, note: String, include_sections: Dictionary)
signal report_cancelled
signal categories_changed(categories: Array[String])

const DEFAULT_CATEGORIES: Array[String] = [
	"Collision/Clip",
	"Stuck/Fall",
	"Frametime Spike",
	"Visual/Z-Fight",
	"NPC/AI",
	"Dragon/Partner",
	"Physics/Rope",
	"Quest/Softlock",
	"Controls/Cam",
	"Other",
]
# Back-compat alias for any external scripts referencing CATEGORIES
const CATEGORIES: Array[String] = DEFAULT_CATEGORIES

const MAX_CATEGORY_NAME_LEN: int = 32
const DEFAULT_STATUS_TEXT: String = "Appends to docs/PLAYTHROUGH_BUG_LOG.md + tools/debug_playthrough/<session>/"
const VISUALS_STATUS_TEXT: String = "Appends to docs/PLAYTHROUGH_VISUALS_LOG.md (separate non-bug visuals log)"

const SEVERITIES: Array[String] = [
	"Blocker",
	"Major",
	"Minor",
	"Polish",
	"Visuals",
]

const INCLUDE_DEFS: Array[Dictionary] = [
	{"key": "location", "label": "Location", "tip": "Region, district & player/camera coords"},
	{"key": "raycasts", "label": "Raycasts", "tip": "Collider under crosshair & floor clearance"},
	{"key": "perf", "label": "Perf", "tip": "FPS, frametime, draw calls & last spike"},
	{"key": "world", "label": "World/NPC", "tip": "Player state, dragon, NPCs & nearby entities"},
	{"key": "errors", "label": "Errors", "tip": "Live Godot runtime errors (excludes exit leaks)"},
]

var categories: Array[String] = []
var categories_config_path: String = ""
var selected_category: String = "Collision/Clip"
var selected_severity: String = "Major"
var include_sections: Dictionary = {}
var _user_edited_includes: bool = false

var _cat_grid: GridContainer = null
var _cat_buttons: Dictionary = {}
var _cat_remove_buttons: Dictionary = {}
var _sev_buttons: Dictionary = {}
var _inc_buttons: Dictionary = {}
var _new_cat_edit: LineEdit = null
var _add_cat_btn: Button = null
var _reset_cat_btn: Button = null
var _preview_tex: TextureRect = null
var _ctx_label: Label = null
var _note_edit: TextEdit = null
var _status_lbl: Label = null

var _sb_chip_idle: StyleBoxFlat
var _sb_chip_active: StyleBoxFlat
var _sb_sev_active: StyleBoxFlat
var _sb_vis_active: StyleBoxFlat
var _sb_inc_active: StyleBoxFlat
var _sb_del_idle: StyleBoxFlat
var _sb_del_hover: StyleBoxFlat
var _sb_del_disabled: StyleBoxFlat


func _ready() -> void:
	name = "DebugBugReportModal"
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -400
	offset_top = -315
	offset_right = 400
	offset_bottom = 315
	visible = false

	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.07, 0.08, 0.11, 0.96)
	panel_sb.border_color = Color(0.95, 0.56, 0.24, 0.95)
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(6)
	panel_sb.content_margin_left = 14
	panel_sb.content_margin_right = 14
	panel_sb.content_margin_top = 12
	panel_sb.content_margin_bottom = 12
	add_theme_stylebox_override("panel", panel_sb)

	_sb_chip_idle = _flat_sb(Color(0.13, 0.15, 0.20, 0.95), Color(0.32, 0.37, 0.46, 0.85), 1)
	_sb_chip_active = _flat_sb(Color(0.22, 0.34, 0.48, 0.98), Color(0.42, 0.84, 1.0, 1.0), 2)
	_sb_sev_active = _flat_sb(Color(0.46, 0.16, 0.14, 0.98), Color(1.0, 0.48, 0.34, 1.0), 2)
	_sb_vis_active = _flat_sb(Color(0.32, 0.18, 0.46, 0.98), Color(0.78, 0.56, 1.0, 1.0), 2)
	_sb_inc_active = _flat_sb(Color(0.14, 0.32, 0.24, 0.96), Color(0.42, 0.86, 0.58, 0.96), 1, 6)
	_sb_del_idle = _flat_sb(Color(0.18, 0.12, 0.14, 0.92), Color(0.42, 0.24, 0.26, 0.80), 1, 2)
	_sb_del_hover = _flat_sb(Color(0.55, 0.16, 0.16, 0.98), Color(1.0, 0.44, 0.44, 1.0), 1, 2)
	_sb_del_disabled = _flat_sb(Color(0.11, 0.12, 0.15, 0.65), Color(0.22, 0.24, 0.28, 0.55), 1, 2)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# Header
	var hdr := HBoxContainer.new()
	root.add_child(hdr)
	var title := Label.new()
	title.text = "REPORT PROBLEM  •  Auto-Captures Screenshot + Full Telemetry"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.78, 0.42))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "Esc / X"
	close_btn.add_theme_font_size_override("font_size", 11)
	close_btn.pressed.connect(_cancel)
	hdr.add_child(close_btn)

	# Preview + Auto-captured telemetry row
	var top_split := HBoxContainer.new()
	top_split.add_theme_constant_override("separation", 10)
	root.add_child(top_split)

	_preview_tex = TextureRect.new()
	_preview_tex.custom_minimum_size = Vector2(224, 126)
	_preview_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_split.add_child(_preview_tex)

	var ctx_box := PanelContainer.new()
	ctx_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctx_box.add_theme_stylebox_override("panel", _flat_sb(Color(0.05, 0.06, 0.09, 0.95), Color(0.25, 0.30, 0.38, 0.8), 1))
	top_split.add_child(ctx_box)

	_ctx_label = Label.new()
	_ctx_label.add_theme_font_size_override("font_size", 11)
	_ctx_label.add_theme_color_override("font_color", Color(0.80, 0.90, 0.86))
	_ctx_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ctx_box.add_child(_ctx_label)

	# Category header + inline custom category controls
	var cat_hdr := HBoxContainer.new()
	cat_hdr.add_theme_constant_override("separation", 6)
	root.add_child(cat_hdr)

	var cat_lbl := Label.new()
	cat_lbl.text = "CATEGORY  (click to select, × to remove)"
	cat_lbl.add_theme_font_size_override("font_size", 11)
	cat_lbl.add_theme_color_override("font_color", Color(0.72, 0.82, 0.94))
	cat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat_hdr.add_child(cat_lbl)

	_new_cat_edit = LineEdit.new()
	_new_cat_edit.placeholder_text = "New category..."
	_new_cat_edit.max_length = MAX_CATEGORY_NAME_LEN
	_new_cat_edit.custom_minimum_size = Vector2(185, 24)
	_new_cat_edit.add_theme_font_size_override("font_size", 11)
	_new_cat_edit.text_submitted.connect(_on_new_category_submitted)
	cat_hdr.add_child(_new_cat_edit)

	_add_cat_btn = Button.new()
	_add_cat_btn.text = "+ Add"
	_add_cat_btn.custom_minimum_size = Vector2(58, 24)
	_add_cat_btn.add_theme_font_size_override("font_size", 11)
	_add_cat_btn.add_theme_stylebox_override("normal", _flat_sb(Color(0.14, 0.30, 0.22, 0.95), Color(0.38, 0.78, 0.52, 0.95), 1, 6))
	_add_cat_btn.tooltip_text = "Add custom category (saved across sessions)"
	_add_cat_btn.pressed.connect(_on_add_category_pressed)
	cat_hdr.add_child(_add_cat_btn)

	_reset_cat_btn = Button.new()
	_reset_cat_btn.text = "Reset"
	_reset_cat_btn.custom_minimum_size = Vector2(54, 24)
	_reset_cat_btn.add_theme_font_size_override("font_size", 11)
	_reset_cat_btn.add_theme_stylebox_override("normal", _flat_sb(Color(0.16, 0.16, 0.21, 0.92), Color(0.38, 0.42, 0.50, 0.85), 1, 6))
	_reset_cat_btn.tooltip_text = "Restore built-in default categories"
	_reset_cat_btn.pressed.connect(reset_categories)
	cat_hdr.add_child(_reset_cat_btn)

	# Scrollable category chips grid (handles many custom categories cleanly at 720p)
	var cat_scroll := ScrollContainer.new()
	cat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cat_scroll.custom_minimum_size = Vector2(0, 92)
	cat_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(cat_scroll)

	_cat_grid = GridContainer.new()
	_cat_grid.columns = 4
	_cat_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cat_grid.add_theme_constant_override("h_separation", 6)
	_cat_grid.add_theme_constant_override("v_separation", 5)
	cat_scroll.add_child(_cat_grid)

	# Severity chips
	var sev_row := HBoxContainer.new()
	sev_row.add_theme_constant_override("separation", 6)
	root.add_child(sev_row)
	var sev_lbl := Label.new()
	sev_lbl.text = "SEVERITY:"
	sev_lbl.add_theme_font_size_override("font_size", 11)
	sev_lbl.add_theme_color_override("font_color", Color(0.95, 0.72, 0.62))
	sev_row.add_child(sev_lbl)

	for s in SEVERITIES:
		var sb := Button.new()
		sb.text = s
		sb.custom_minimum_size = Vector2(92, 24)
		sb.add_theme_font_size_override("font_size", 11)
		if s == "Visuals":
			sb.tooltip_text = "Non-bug visual polish (looks bad / art tweak) — appends to docs/PLAYTHROUGH_VISUALS_LOG.md"
		sb.pressed.connect(func(): _select_severity(s))
		sev_row.add_child(sb)
		_sev_buttons[s] = sb

	# Selective context toggles (keeps PLAYTHROUGH_BUG_LOG.md lean & token-efficient)
	var inc_row := HBoxContainer.new()
	inc_row.add_theme_constant_override("separation", 6)
	root.add_child(inc_row)
	var inc_lbl := Label.new()
	inc_lbl.text = "LOG DATA:"
	inc_lbl.add_theme_font_size_override("font_size", 11)
	inc_lbl.add_theme_color_override("font_color", Color(0.68, 0.88, 0.76))
	inc_row.add_child(inc_lbl)

	for idef in INCLUDE_DEFS:
		var k: String = str(idef["key"])
		var ib := Button.new()
		ib.text = str(idef["label"])
		ib.tooltip_text = str(idef["tip"])
		ib.custom_minimum_size = Vector2(88, 22)
		ib.add_theme_font_size_override("font_size", 11)
		ib.pressed.connect(func(): _toggle_include_section(k))
		inc_row.add_child(ib)
		_inc_buttons[k] = ib

	include_sections = default_include_for_category(selected_category)

	# Note input
	var note_lbl := Label.new()
	note_lbl.text = "WHAT HAPPENED? (short note — Ctrl+Enter to save, Esc to cancel)"
	note_lbl.add_theme_font_size_override("font_size", 11)
	note_lbl.add_theme_color_override("font_color", Color(0.86, 0.86, 0.82))
	root.add_child(note_lbl)

	_note_edit = TextEdit.new()
	_note_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_note_edit.custom_minimum_size = Vector2(0, 86)
	_note_edit.placeholder_text = "e.g. Fell through bakery floor corner / invisible wall blocking bridge / huge 90ms stutter when dragon lands..."
	_note_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_note_edit.add_theme_font_size_override("font_size", 13)
	root.add_child(_note_edit)

	# Footer
	var ftr := HBoxContainer.new()
	ftr.add_theme_constant_override("separation", 8)
	root.add_child(ftr)

	_status_lbl = Label.new()
	_status_lbl.text = DEFAULT_STATUS_TEXT
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color(0.62, 0.72, 0.78))
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.clip_text = true
	ftr.add_child(_status_lbl)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel [Esc]"
	cancel_btn.custom_minimum_size = Vector2(110, 30)
	cancel_btn.pressed.connect(_cancel)
	ftr.add_child(cancel_btn)

	var save_btn := Button.new()
	save_btn.text = "Save Bug Report [Ctrl+Enter]"
	save_btn.custom_minimum_size = Vector2(210, 30)
	save_btn.add_theme_stylebox_override("normal", _flat_sb(Color(0.16, 0.44, 0.24, 0.98), Color(0.46, 0.94, 0.56, 1.0), 2))
	save_btn.pressed.connect(_submit)
	ftr.add_child(save_btn)

	load_categories()


func _resolve_categories_config_path() -> String:
	if not categories_config_path.is_empty():
		return categories_config_path
	var repo_dir := ProjectSettings.globalize_path("res://tools/debug_playthrough")
	if DirAccess.make_dir_recursive_absolute(repo_dir) == OK:
		categories_config_path = repo_dir.path_join("bug_categories.json")
	else:
		var user_dir := ProjectSettings.globalize_path("user://debug_playthrough")
		DirAccess.make_dir_recursive_absolute(user_dir)
		categories_config_path = user_dir.path_join("bug_categories.json")
	return categories_config_path


func get_categories() -> Array[String]:
	return categories.duplicate()


func load_categories(custom_path: String = "") -> void:
	if not custom_path.is_empty():
		categories_config_path = custom_path
	var cfg_path := _resolve_categories_config_path()
	var loaded: Array[String] = []

	if FileAccess.file_exists(cfg_path):
		var raw_txt := FileAccess.get_file_as_string(cfg_path)
		var parsed: Variant = JSON.parse_string(raw_txt)
		var raw_list: Variant = null
		if parsed is Dictionary and (parsed as Dictionary).has("categories"):
			raw_list = (parsed as Dictionary).get("categories")
		elif parsed is Array:
			raw_list = parsed
		if raw_list is Array:
			var seen_lower: Dictionary = {}
			for item in raw_list:
				var cleaned := _sanitize_category_name(str(item))
				if cleaned.is_empty():
					continue
				var key := cleaned.to_lower()
				if seen_lower.has(key):
					continue
				seen_lower[key] = true
				loaded.append(cleaned)

	if loaded.is_empty():
		categories = DEFAULT_CATEGORIES.duplicate()
	else:
		categories = loaded

	if not (selected_category in categories):
		selected_category = categories[0]
	_rebuild_category_chips()


func save_categories() -> bool:
	var cfg_path := _resolve_categories_config_path()
	var dir_path := cfg_path.get_base_dir()
	if not dir_path.is_empty():
		DirAccess.make_dir_recursive_absolute(dir_path)
	var fa := FileAccess.open(cfg_path, FileAccess.WRITE)
	if fa == null:
		return false
	var payload := {"categories": categories}
	fa.store_string(JSON.stringify(payload, "\t"))
	fa.close()
	return true


func add_category(raw_name: String, auto_select: bool = true) -> bool:
	var cleaned := _sanitize_category_name(raw_name)
	if cleaned.is_empty():
		_set_status("Enter a category name first.", Color(0.95, 0.76, 0.42))
		return false

	var existing_idx := _find_category_index_ci(cleaned)
	if existing_idx != -1:
		var existing_name := categories[existing_idx]
		if auto_select:
			_select_category(existing_name)
		_set_status("Category '%s' already exists — selected." % existing_name, Color(0.95, 0.80, 0.45))
		return false

	categories.append(cleaned)
	if auto_select:
		selected_category = cleaned
	save_categories()
	_rebuild_category_chips()
	categories_changed.emit(get_categories())
	_set_status("Added category '%s' (saved)." % cleaned, Color(0.55, 0.94, 0.65))
	return true


func remove_category(cat_name: String) -> bool:
	if categories.size() <= 1:
		_set_status("Keep at least 1 category.", Color(0.96, 0.56, 0.46))
		return false

	var idx := categories.find(cat_name)
	if idx == -1:
		idx = _find_category_index_ci(cat_name)
	if idx == -1:
		return false

	var removed_name := categories[idx]
	categories.remove_at(idx)
	if selected_category == removed_name or not (selected_category in categories):
		var next_idx: int = clampi(idx, 0, categories.size() - 1)
		selected_category = categories[next_idx]

	save_categories()
	_rebuild_category_chips()
	categories_changed.emit(get_categories())
	_set_status("Removed category '%s' (saved)." % removed_name, Color(0.95, 0.72, 0.56))
	return true


func reset_categories() -> void:
	categories = DEFAULT_CATEGORIES.duplicate()
	if not (selected_category in categories):
		selected_category = categories[0]
	save_categories()
	_rebuild_category_chips()
	categories_changed.emit(get_categories())
	_set_status("Restored default categories.", Color(0.70, 0.86, 0.98))


func _sanitize_category_name(raw_name: String) -> String:
	var s := raw_name.strip_edges().replace("\n", " ").replace("\r", " ")
	while s.find("  ") != -1:
		s = s.replace("  ", " ")
	if s.length() > MAX_CATEGORY_NAME_LEN:
		s = s.substr(0, MAX_CATEGORY_NAME_LEN).strip_edges()
	return s


func _find_category_index_ci(cat_name: String) -> int:
	var target := cat_name.strip_edges().to_lower()
	for i in range(categories.size()):
		if categories[i].to_lower() == target:
			return i
	return -1


func _on_new_category_submitted(submitted_text: String) -> void:
	if add_category(submitted_text, true):
		if _new_cat_edit != null:
			_new_cat_edit.text = ""


func _on_add_category_pressed() -> void:
	if _new_cat_edit == null:
		return
	if add_category(_new_cat_edit.text, true):
		_new_cat_edit.text = ""


func _rebuild_category_chips() -> void:
	if _cat_grid == null:
		return
	for ch in _cat_grid.get_children():
		_cat_grid.remove_child(ch)
		ch.queue_free()
	_cat_buttons.clear()
	_cat_remove_buttons.clear()

	var can_remove := categories.size() > 1
	for c in categories:
		var cell := HBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 2)

		var b := Button.new()
		b.text = c
		b.tooltip_text = c
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 26)
		b.add_theme_font_size_override("font_size", 11)
		var cat_copy := c
		b.pressed.connect(func(): _select_category(cat_copy))
		cell.add_child(b)
		_cat_buttons[c] = b

		var del_btn := Button.new()
		del_btn.text = "×"
		del_btn.custom_minimum_size = Vector2(22, 26)
		del_btn.disabled = not can_remove
		del_btn.tooltip_text = ("Remove '%s'" % c) if can_remove else "Keep at least 1 category"
		del_btn.add_theme_font_size_override("font_size", 12)
		del_btn.add_theme_stylebox_override("normal", _sb_del_idle)
		del_btn.add_theme_stylebox_override("hover", _sb_del_hover)
		del_btn.add_theme_stylebox_override("pressed", _sb_del_hover)
		del_btn.add_theme_stylebox_override("disabled", _sb_del_disabled)
		del_btn.add_theme_color_override("font_color", Color(0.95, 0.66, 0.66))
		del_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.94))
		del_btn.add_theme_color_override("font_disabled_color", Color(0.42, 0.44, 0.48))
		del_btn.pressed.connect(func(): remove_category(cat_copy))
		cell.add_child(del_btn)
		_cat_remove_buttons[c] = del_btn

		_cat_grid.add_child(cell)

	_refresh_chip_styles()


func _set_status(msg: String, col: Color = Color(0.62, 0.72, 0.78)) -> void:
	if _status_lbl == null:
		return
	_status_lbl.text = msg
	_status_lbl.add_theme_color_override("font_color", col)


func open_report(shot_img: Image, summary_text: String, default_category: String = "") -> void:
	if not default_category.is_empty():
		var idx := _find_category_index_ci(default_category)
		if idx != -1:
			selected_category = categories[idx]
	if not (selected_category in categories) and not categories.is_empty():
		selected_category = categories[0]
	_user_edited_includes = false
	include_sections = default_include_for_category(selected_category)
	_ctx_label.text = summary_text
	_note_edit.text = ""
	if _new_cat_edit != null:
		_new_cat_edit.text = ""
	if selected_severity == "Visuals":
		_set_status(VISUALS_STATUS_TEXT, Color(0.80, 0.68, 0.98))
	else:
		_set_status(DEFAULT_STATUS_TEXT)
	if shot_img != null and not shot_img.is_empty():
		_preview_tex.texture = ImageTexture.create_from_image(shot_img)
	else:
		_preview_tex.texture = null
	_refresh_chip_styles()
	visible = true
	_note_edit.grab_focus()


static func default_include_for_category(cat: String) -> Dictionary:
	var c := cat.strip_edges().to_lower()
	var inc := {
		"location": true,
		"raycasts": false,
		"perf": false,
		"world": false,
		"errors": true,
	}
	if c.find("spike") != -1 or c.find("perf") != -1 or c.find("fps") != -1 or c.find("lag") != -1 or c.find("stutter") != -1:
		inc["perf"] = true
	elif c.find("collision") != -1 or c.find("clip") != -1 or c.find("stuck") != -1 or c.find("fall") != -1 or c.find("physics") != -1 or c.find("rope") != -1:
		inc["raycasts"] = true
		inc["world"] = true
	elif c.find("visual") != -1 or c.find("z-fight") != -1 or c.find("control") != -1 or c.find("cam") != -1:
		inc["raycasts"] = true
	elif c.find("npc") != -1 or c.find("ai") != -1 or c.find("dragon") != -1 or c.find("partner") != -1 or c.find("quest") != -1 or c.find("softlock") != -1 or c.find("story") != -1:
		inc["world"] = true
	return inc


func get_include_sections() -> Dictionary:
	return include_sections.duplicate()


func set_include_section(key: String, enabled: bool) -> void:
	include_sections[key] = enabled
	_user_edited_includes = true
	_refresh_chip_styles()


func _toggle_include_section(key: String) -> void:
	set_include_section(key, not bool(include_sections.get(key, false)))


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE:
			_cancel()
			get_viewport().set_input_as_handled()
		elif (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER) and ke.ctrl_pressed:
			_submit()
			get_viewport().set_input_as_handled()


func _select_category(cat: String) -> void:
	selected_category = cat
	if not _user_edited_includes:
		include_sections = default_include_for_category(cat)
	_refresh_chip_styles()


func _select_severity(sev: String) -> void:
	selected_severity = sev
	if sev == "Visuals":
		if not _user_edited_includes:
			include_sections = {
				"location": true,
				"raycasts": true,
				"perf": false,
				"world": false,
				"errors": false,
			}
		_set_status(VISUALS_STATUS_TEXT, Color(0.80, 0.68, 0.98))
	else:
		if not _user_edited_includes:
			include_sections = default_include_for_category(selected_category)
		_set_status(DEFAULT_STATUS_TEXT)
	_refresh_chip_styles()


func _refresh_chip_styles() -> void:
	for c in _cat_buttons.keys():
		var b: Button = _cat_buttons[c]
		var on := (str(c) == selected_category)
		b.add_theme_stylebox_override("normal", _sb_chip_active if on else _sb_chip_idle)
		b.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0) if on else Color(0.78, 0.84, 0.90))
	for s in _sev_buttons.keys():
		var sb: Button = _sev_buttons[s]
		var on := (str(s) == selected_severity)
		var active_sb := _sb_vis_active if str(s) == "Visuals" else _sb_sev_active
		sb.add_theme_stylebox_override("normal", active_sb if on else _sb_chip_idle)
		sb.add_theme_color_override("font_color", Color(1.0, 0.95, 0.90) if on else Color(0.78, 0.84, 0.90))
	for idef in INCLUDE_DEFS:
		var k: String = str(idef["key"])
		if not _inc_buttons.has(k):
			continue
		var ib: Button = _inc_buttons[k]
		var on := bool(include_sections.get(k, false))
		ib.text = ("%s %s" % ["✓" if on else "✗", str(idef["label"])])
		ib.add_theme_stylebox_override("normal", _sb_inc_active if on else _sb_chip_idle)
		ib.add_theme_color_override("font_color", Color(0.88, 1.0, 0.92) if on else Color(0.55, 0.60, 0.68))


func _submit() -> void:
	var note := _note_edit.text.strip_edges()
	visible = false
	report_submitted.emit(selected_category, selected_severity, note, get_include_sections())


func _cancel() -> void:
	visible = false
	report_cancelled.emit()


func _flat_sb(bg: Color, border: Color, bw: int, pad_x: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb
