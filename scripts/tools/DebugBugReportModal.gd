extends PanelContainer

## Fast 1-key in-game Bug / Problem Reporter modal for Debug Playthrough Mode.
## Captures a screenshot BEFORE opening, displays auto-collected diagnostic context,
## and lets the tester tag category + severity + short note in seconds.

signal report_submitted(category: String, severity: String, note: String)
signal report_cancelled

const CATEGORIES: Array[String] = [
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

const SEVERITIES: Array[String] = [
	"Blocker",
	"Major",
	"Minor",
	"Polish",
]

var selected_category: String = "Collision/Clip"
var selected_severity: String = "Major"

var _cat_buttons: Dictionary = {}
var _sev_buttons: Dictionary = {}
var _preview_tex: TextureRect = null
var _ctx_label: Label = null
var _note_edit: TextEdit = null
var _status_lbl: Label = null

var _sb_chip_idle: StyleBoxFlat
var _sb_chip_active: StyleBoxFlat
var _sb_sev_active: StyleBoxFlat


func _ready() -> void:
	name = "DebugBugReportModal"
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -380
	offset_top = -275
	offset_right = 380
	offset_bottom = 275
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

	# Category chips
	var cat_lbl := Label.new()
	cat_lbl.text = "CATEGORY"
	cat_lbl.add_theme_font_size_override("font_size", 11)
	cat_lbl.add_theme_color_override("font_color", Color(0.72, 0.82, 0.94))
	root.add_child(cat_lbl)

	var cat_grid := GridContainer.new()
	cat_grid.columns = 5
	cat_grid.add_theme_constant_override("h_separation", 5)
	cat_grid.add_theme_constant_override("v_separation", 5)
	root.add_child(cat_grid)

	for c in CATEGORIES:
		var b := Button.new()
		b.text = c
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 26)
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(func(): _select_category(c))
		cat_grid.add_child(b)
		_cat_buttons[c] = b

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
		sb.pressed.connect(func(): _select_severity(s))
		sev_row.add_child(sb)
		_sev_buttons[s] = sb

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
	_status_lbl.text = "Appends to docs/PLAYTHROUGH_BUG_LOG.md + tools/debug_playthrough/<session>/"
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color(0.62, 0.72, 0.78))
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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

	_refresh_chip_styles()


func open_report(shot_img: Image, summary_text: String, default_category: String = "") -> void:
	if not default_category.is_empty() and default_category in CATEGORIES:
		selected_category = default_category
	_ctx_label.text = summary_text
	_note_edit.text = ""
	if shot_img != null and not shot_img.is_empty():
		_preview_tex.texture = ImageTexture.create_from_image(shot_img)
	else:
		_preview_tex.texture = null
	_refresh_chip_styles()
	visible = true
	_note_edit.grab_focus()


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
	_refresh_chip_styles()


func _select_severity(sev: String) -> void:
	selected_severity = sev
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
		sb.add_theme_stylebox_override("normal", _sb_sev_active if on else _sb_chip_idle)
		sb.add_theme_color_override("font_color", Color(1.0, 0.95, 0.90) if on else Color(0.78, 0.84, 0.90))


func _submit() -> void:
	var note := _note_edit.text.strip_edges()
	visible = false
	report_submitted.emit(selected_category, selected_severity, note)


func _cancel() -> void:
	visible = false
	report_cancelled.emit()


func _flat_sb(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb
