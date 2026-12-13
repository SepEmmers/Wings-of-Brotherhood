extends PanelContainer
class_name FarmBuildPanel

## Brabant Mill Farmstead Homestead Ledger UI (Milestones F1 & F2 — Polished):
## Tab 0: Crops, Seeds, Field Expansion & Harvest Market.
## Tab 1: Livestock Pens, Barn Produce & Illustrated Dragon Shiny Hoard Mound.

signal closed

const FarmCatalogScript := preload("res://scripts/data/FarmCatalog.gd")
const FarmMgrScript := preload("res://scripts/systems/FarmHomesteadManager.gd")
const LivestockMgrScript := preload("res://scripts/systems/FarmLivestockHoardHelper.gd")

const PRODUCE_ICONS := {
	"eggs": "animal_chicken_0.png",
	"pork": "prop_meat_cut.png",
	"wool": "animal_sheep_0.png",
	"milk": "prop_barrel.png",
}

var assets = null
var ui = null
var active_tab: int = 0

var coins_lbl: Label
var status_lbl: Label
var _kpi_plots_lbl: Label
var _kpi_livestock_lbl: Label
var _kpi_hoard_lbl: Label
var _kpi_rations_lbl: Label

var _tab_btns: Array[Button] = []
var _crops_cols: Control
var _livestock_cols: Control
var _auto_cols: Control

# Tab 2 (Syndicate & Automation) controls
var _station_rows: Dictionary = {}
var _auto_power_lbl: Label
var _auto_boiler_lbl: Label
var _auto_boiler_bar: ProgressBar
var _auto_hendrik_lbl: Label
var _auto_hendrik_bar: ProgressBar
var _auto_casks_lbl: Label
var _auto_coins_lbl: Label
var _auto_stats_lbl: Label
var _auto_collect_btn: Button

# Tab 0 controls
var sell_all_btn: Button
var pack_ration_btn: Button
var _expand_plot_lbl: Label
var _expand_plot_btn: Button
var _seed_rows: Dictionary = {}
var _harvest_rows: Dictionary = {}

# Tab 1 controls
var _pen0_bar: ProgressBar
var _pen1_bar: ProgressBar
var _pen0_lbl: Label
var _pen1_lbl: Label
var _livestock_rows: Dictionary = {}
var _produce_rows: Dictionary = {}
var _sell_produce_btn: Button
var _pack_pork_btn: Button
var _hoard_portrait: TextureRect
var _hoard_tier_lbl: Label
var _hoard_stage_lbl: Label
var _hoard_bar: ProgressBar
var _hoard_val_lbl: Label
var _toss25_btn: Button
var _toss100_btn: Button
var _shift_btn: Button


static func _make_card_style(bg: Color, border: Color, pad_h: int = 10, pad_v: int = 7, radius: int = 5, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func _format_duration(sec: float) -> String:
	var total := int(round(sec))
	var mins := total / 60
	var rem := total % 60
	if mins > 0 and rem > 0:
		return "%dm %02ds" % [mins, rem]
	if mins > 0:
		return "%dm" % mins
	return "%ds" % rem


func _make_progress_bar(fill_col: Color, h: int = 14) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, h)
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 100.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.07, 0.09, 0.95)
	bg.border_color = Color(0.46, 0.36, 0.20, 0.85)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(3)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar


func _make_icon_badge(tex_name: String, sz: int = 28, tint_bg: Color = Color(0.13, 0.10, 0.09, 0.92)) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(sz + 8, sz + 8)
	frame.add_theme_stylebox_override("panel", _make_card_style(tint_bg, Color(0.54, 0.42, 0.22, 0.85), 4, 4, 4, 1))
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(sz, sz)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if assets != null:
		icon.texture = assets.get_tex(tex_name)
	frame.add_child(icon)
	return frame


func _apply_button_polish(root_node: Node) -> void:
	var disabled_sb := _make_card_style(Color(0.14, 0.12, 0.11, 0.80), Color(0.36, 0.28, 0.20, 0.72), 8, 5, 4, 1)
	var queue: Array[Node] = [root_node]
	while not queue.is_empty():
		var n: Node = queue.pop_back()
		for ch in n.get_children():
			queue.append(ch)
		if n is Button:
			var b := n as Button
			b.add_theme_stylebox_override("disabled", disabled_sb)
			b.add_theme_color_override("font_disabled_color", Color(0.58, 0.54, 0.46, 0.90))
			# Tighten horizontal 9-slice padding on ledger buttons so numeric labels never push columns apart
			for st_name: String in ["normal", "hover", "pressed", "focus"]:
				var sb := b.get_theme_stylebox(st_name)
				if sb is StyleBox:
					var dup := sb.duplicate() as StyleBox
					dup.content_margin_left = 8.0
					dup.content_margin_right = 8.0
					dup.content_margin_top = 5.0
					dup.content_margin_bottom = 5.0
					b.add_theme_stylebox_override(st_name, dup)


func setup(assets_ref, ui_ref) -> void:
	assets = assets_ref
	ui = ui_ref
	visible = false
	custom_minimum_size = Vector2(920, 596)
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -460
	offset_top = -298
	offset_right = 460
	offset_bottom = 298
	if assets != null:
		assets.style_parchment_panel(self)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# 1. Header Bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)

	var crest := _make_icon_badge("icon_seed_pouch.png", 24, Color(0.18, 0.13, 0.08, 0.95))
	header.add_child(crest)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 0)
	header.add_child(title_vb)

	var title_lbl := Label.new()
	title_lbl.text = "BRABANT MILL — HOMESTEAD LEDGER"
	title_lbl.add_theme_font_size_override("font_size", 17)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44))
	title_vb.add_child(title_lbl)

	var sub_title := Label.new()
	sub_title.text = "Flemish Crop Accounts, Livestock Pens & Dragon Hoard Registry"
	sub_title.add_theme_font_size_override("font_size", 11)
	sub_title.add_theme_color_override("font_color", Color(0.78, 0.73, 0.62))
	title_vb.add_child(sub_title)

	# Gilded Groschen Purse Pill
	var purse_pill := PanelContainer.new()
	purse_pill.add_theme_stylebox_override("panel", _make_card_style(Color(0.14, 0.10, 0.06, 0.96), Color(0.86, 0.68, 0.28, 0.95), 12, 5, 6, 2))
	header.add_child(purse_pill)
	var purse_hb := HBoxContainer.new()
	purse_hb.add_theme_constant_override("separation", 6)
	purse_pill.add_child(purse_hb)

	var coin_icon := TextureRect.new()
	coin_icon.custom_minimum_size = Vector2(20, 20)
	coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if assets != null:
		coin_icon.texture = assets.get_tex("icon_groschen.png")
	purse_hb.add_child(coin_icon)

	coins_lbl = Label.new()
	coins_lbl.text = "0 Gr"
	coins_lbl.add_theme_font_size_override("font_size", 16)
	coins_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42))
	purse_hb.add_child(coins_lbl)

	var close_btn := Button.new()
	close_btn.custom_minimum_size = Vector2(104, 32)
	close_btn.text = "Close [Esc]"
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	# 2. Tab Switcher + KPI Ribbon
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	root.add_child(tab_row)
	_tab_btns.clear()
	var tab_titles: Array[String] = [
		"1. Crops & Seeds",
		"2. Livestock & Hoard",
		"3. Syndicate & Automation",
	]
	for ti in range(tab_titles.size()):
		var tb := Button.new()
		tb.custom_minimum_size = Vector2(0, 32)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.text = tab_titles[ti]
		var idx: int = ti
		tb.pressed.connect(func():
			active_tab = idx
			SoundManager.play_ui_click()
			refresh()
		)
		tab_row.add_child(tb)
		_tab_btns.append(tb)

	var kpi_row := HBoxContainer.new()
	kpi_row.add_theme_constant_override("separation", 8)
	root.add_child(kpi_row)
	_kpi_plots_lbl = _add_kpi_pill(kpi_row, Color(0.66, 0.88, 0.56))
	_kpi_livestock_lbl = _add_kpi_pill(kpi_row, Color(0.92, 0.84, 0.64))
	_kpi_hoard_lbl = _add_kpi_pill(kpi_row, Color(0.98, 0.82, 0.36))
	_kpi_rations_lbl = _add_kpi_pill(kpi_row, Color(0.94, 0.68, 0.54))

	# 3. Main Content Columns
	_crops_cols = _build_crops_tab()
	root.add_child(_crops_cols)

	_livestock_cols = _build_livestock_tab()
	root.add_child(_livestock_cols)

	_auto_cols = _build_automation_tab()
	root.add_child(_auto_cols)

	# 4. Transaction Feedback Footer
	var foot := PanelContainer.new()
	foot.add_theme_stylebox_override("panel", _make_card_style(Color(0.08, 0.07, 0.08, 0.90), Color(0.46, 0.36, 0.22, 0.75), 12, 5, 4, 1))
	root.add_child(foot)
	status_lbl = Label.new()
	status_lbl.add_theme_font_size_override("font_size", 12)
	status_lbl.add_theme_color_override("font_color", Color(0.86, 0.92, 0.78))
	status_lbl.text = "Tip: Dragon ember [R] chars soil for 2x growth speed; rustling city livestock saves a fortune in Groschen."
	foot.add_child(status_lbl)

	if assets != null:
		assets.style_buttons_recursive(self)
	_apply_button_polish(self)


func _add_kpi_pill(parent: HBoxContainer, col: Color) -> Label:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", _make_card_style(Color(0.11, 0.09, 0.08, 0.90), Color(0.44, 0.34, 0.20, 0.70), 8, 4, 4, 1))
	parent.add_child(p)
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", col)
	p.add_child(l)
	return l


func _make_section_box(parent: HBoxContainer, title_txt: String, stretch: float = 1.0) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = stretch
	panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.10, 0.08, 0.08, 0.88), Color(0.52, 0.40, 0.22, 0.85), 10, 8, 6, 1))
	parent.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)

	var hdr := Label.new()
	hdr.text = title_txt
	hdr.add_theme_font_size_override("font_size", 12)
	hdr.add_theme_color_override("font_color", Color(0.96, 0.82, 0.46))
	vb.add_child(hdr)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = Color(0.56, 0.44, 0.24, 0.55)
	vb.add_child(sep)
	return vb


func _build_crops_tab() -> Control:
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)

	var left_vb := _make_section_box(cols, "SEED MERCHANT & FIELD EXPANSION", 1.24)
	for cid: String in FarmCatalogScript.CROP_ORDER:
		_build_seed_row(left_vb, cid)

	# Field Expansion Card
	var exp_card := PanelContainer.new()
	exp_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.14, 0.12, 0.08, 0.94), Color(0.68, 0.54, 0.28, 0.90), 8, 6, 5, 1))
	left_vb.add_child(exp_card)
	var exp_hb := HBoxContainer.new()
	exp_hb.add_theme_constant_override("separation", 8)
	exp_card.add_child(exp_hb)

	_expand_plot_lbl = Label.new()
	_expand_plot_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_expand_plot_lbl.add_theme_font_size_override("font_size", 11)
	_expand_plot_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 0.74))
	exp_hb.add_child(_expand_plot_lbl)

	_expand_plot_btn = Button.new()
	_expand_plot_btn.custom_minimum_size = Vector2(172, 28)
	_expand_plot_btn.clip_text = true
	_expand_plot_btn.add_theme_font_size_override("font_size", 13)
	_expand_plot_btn.pressed.connect(_on_expand_plot_pressed)
	exp_hb.add_child(_expand_plot_btn)

	var right_vb := _make_section_box(cols, "HARVEST BARN & MARKET CRATES", 0.92)
	for cid: String in FarmCatalogScript.CROP_ORDER:
		_build_harvest_row(right_vb, cid)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vb.add_child(spacer)

	sell_all_btn = Button.new()
	sell_all_btn.custom_minimum_size = Vector2(0, 34)
	sell_all_btn.pressed.connect(_on_sell_all_pressed)
	right_vb.add_child(sell_all_btn)

	pack_ration_btn = Button.new()
	pack_ration_btn.custom_minimum_size = Vector2(0, 30)
	pack_ration_btn.pressed.connect(_on_pack_ration_pressed)
	right_vb.add_child(pack_ration_btn)
	return cols


func _build_livestock_tab() -> Control:
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)

	var left_vb := _make_section_box(cols, "LIVESTOCK MARKET & PEN CAPACITY", 1.0)

	# Two Pen Capacity Progress Bars
	var cap_row := HBoxContainer.new()
	cap_row.add_theme_constant_override("separation", 8)
	left_vb.add_child(cap_row)
	for pi in range(2):
		var pb := VBoxContainer.new()
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.add_theme_constant_override("separation", 2)
		cap_row.add_child(pb)
		var pl := Label.new()
		pl.add_theme_font_size_override("font_size", 10)
		pl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.78))
		pb.add_child(pl)
		var bar := _make_progress_bar(Color(0.46, 0.74, 0.36) if pi == 0 else Color(0.38, 0.68, 0.78), 10)
		pb.add_child(bar)
		if pi == 0:
			_pen0_lbl = pl
			_pen0_bar = bar
		else:
			_pen1_lbl = pl
			_pen1_bar = bar

	for kind: String in FarmCatalogScript.LIVESTOCK_ORDER:
		_build_livestock_row(left_vb, kind)

	var tip_card := PanelContainer.new()
	tip_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.14, 0.10, 0.08, 0.90), Color(0.56, 0.42, 0.24, 0.75), 8, 6, 4, 1))
	left_vb.add_child(tip_card)
	var tip_l := Label.new()
	tip_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_l.add_theme_font_size_override("font_size", 11)
	tip_l.add_theme_color_override("font_color", Color(0.90, 0.82, 0.66))
	tip_l.text = "Drover's Note: Legal livestock is pricey. Lasso sheep, hogs, or cattle in Louvain / Bruges Outskirts [F]—or airlift them with a Stage 2+ dragon [R]—to stock your pens for free!"
	tip_card.add_child(tip_l)

	var right_vb := _make_section_box(cols, "BARN PRODUCE & DRAGON HOARD", 1.0)

	for pid: String in FarmCatalogScript.PRODUCE_ORDER:
		_build_produce_row(right_vb, pid)

	var p_btn_row := HBoxContainer.new()
	p_btn_row.add_theme_constant_override("separation", 6)
	right_vb.add_child(p_btn_row)

	_sell_produce_btn = Button.new()
	_sell_produce_btn.custom_minimum_size = Vector2(0, 28)
	_sell_produce_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sell_produce_btn.pressed.connect(_on_sell_produce_pressed)
	p_btn_row.add_child(_sell_produce_btn)

	_pack_pork_btn = Button.new()
	_pack_pork_btn.custom_minimum_size = Vector2(156, 28)
	_pack_pork_btn.pressed.connect(_on_pack_pork_pressed)
	p_btn_row.add_child(_pack_pork_btn)

	# Illustrated Dragon Shiny Hoard Card
	var hoard_card := PanelContainer.new()
	hoard_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hoard_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.14, 0.10, 0.06, 0.95), Color(0.84, 0.66, 0.28, 0.92), 10, 8, 6, 2))
	right_vb.add_child(hoard_card)

	var hc_vb := VBoxContainer.new()
	hc_vb.add_theme_constant_override("separation", 6)
	hoard_card.add_child(hc_vb)

	var hc_top := HBoxContainer.new()
	hc_top.add_theme_constant_override("separation", 10)
	hc_vb.add_child(hc_top)

	var p_frame := PanelContainer.new()
	p_frame.custom_minimum_size = Vector2(56, 56)
	p_frame.add_theme_stylebox_override("panel", _make_card_style(Color(0.08, 0.06, 0.07, 0.96), Color(0.86, 0.68, 0.30, 0.95), 4, 4, 4, 1))
	hc_top.add_child(p_frame)
	_hoard_portrait = TextureRect.new()
	_hoard_portrait.custom_minimum_size = Vector2(48, 48)
	_hoard_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hoard_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p_frame.add_child(_hoard_portrait)

	var h_meta := VBoxContainer.new()
	h_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_meta.add_theme_constant_override("separation", 2)
	hc_top.add_child(h_meta)

	_hoard_tier_lbl = Label.new()
	_hoard_tier_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hoard_tier_lbl.add_theme_font_size_override("font_size", 12)
	_hoard_tier_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	h_meta.add_child(_hoard_tier_lbl)

	_hoard_stage_lbl = Label.new()
	_hoard_stage_lbl.add_theme_font_size_override("font_size", 11)
	_hoard_stage_lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	h_meta.add_child(_hoard_stage_lbl)

	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 8)
	hc_vb.add_child(bar_row)

	_hoard_bar = _make_progress_bar(Color(0.95, 0.76, 0.22), 14)
	_hoard_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_row.add_child(_hoard_bar)

	_hoard_val_lbl = Label.new()
	_hoard_val_lbl.custom_minimum_size = Vector2(118, 0)
	_hoard_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hoard_val_lbl.add_theme_font_size_override("font_size", 11)
	_hoard_val_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.44))
	bar_row.add_child(_hoard_val_lbl)

	var h_btn_row := HBoxContainer.new()
	h_btn_row.add_theme_constant_override("separation", 6)
	hc_vb.add_child(h_btn_row)

	_toss25_btn = Button.new()
	_toss25_btn.custom_minimum_size = Vector2(0, 28)
	_toss25_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toss25_btn.text = "Toss 25 Gr"
	_toss25_btn.pressed.connect(func(): _on_toss_hoard(25))
	h_btn_row.add_child(_toss25_btn)

	_toss100_btn = Button.new()
	_toss100_btn.custom_minimum_size = Vector2(0, 28)
	_toss100_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toss100_btn.text = "Toss 100 Gr"
	_toss100_btn.pressed.connect(func(): _on_toss_hoard(100))
	h_btn_row.add_child(_toss100_btn)

	_shift_btn = Button.new()
	_shift_btn.custom_minimum_size = Vector2(0, 28)
	_shift_btn.pressed.connect(_on_shift_stage_pressed)
	hc_vb.add_child(_shift_btn)

	return cols


func _build_seed_row(parent: VBoxContainer, cid: String) -> void:
	var crop := FarmCatalogScript.get_crop(cid)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(Color(0.13, 0.11, 0.10, 0.90), Color(0.42, 0.34, 0.22, 0.72), 8, 5, 4, 1))
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	card.add_child(row)

	row.add_child(_make_icon_badge(str(crop.get("sprite", "prop_crop_turnip.png")), 26))

	var info_vb := VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 1)
	row.add_child(info_vb)

	var name_lbl := Label.new()
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", Color(0.97, 0.93, 0.84))
	info_vb.add_child(name_lbl)

	var sub_lbl := Label.new()
	sub_lbl.add_theme_font_size_override("font_size", 10)
	sub_lbl.add_theme_color_override("font_color", Color(0.76, 0.78, 0.70))
	var grow_str := _format_duration(float(crop.get("grow_sec", 150.0)))
	var yld := int(crop.get("yield", 1))
	var sp := int(crop.get("sell_price", 10))
	var net := (yld * sp) - int(crop.get("seed_cost", 6))
	sub_lbl.text = "%s • Yield x%d (%d Gr ea • +%d net)" % [grow_str, yld, sp, net]
	info_vb.add_child(sub_lbl)

	var use_btn := Button.new()
	use_btn.custom_minimum_size = Vector2(72, 28)
	use_btn.clip_text = true
	use_btn.add_theme_font_size_override("font_size", 13)
	use_btn.pressed.connect(func():
		FarmMgrScript.select_seed(cid)
		SoundManager.play_ui_click()
		_set_status("Equipped %s seeds for planting." % str(crop.get("name", cid)), Color(0.96, 0.86, 0.48))
		refresh()
	)
	row.add_child(use_btn)

	var cost := int(crop.get("seed_cost", 6))
	var buy1_btn := Button.new()
	buy1_btn.custom_minimum_size = Vector2(78, 28)
	buy1_btn.clip_text = true
	buy1_btn.add_theme_font_size_override("font_size", 13)
	buy1_btn.text = "+1 (%d)" % cost
	buy1_btn.pressed.connect(func():
		if FarmMgrScript.buy_seed(cid, 1):
			SoundManager.play_chime()
			_set_status("Bought 1 %s seed for %d Groschen." % [str(crop.get("name", cid)), cost], Color(0.76, 0.94, 0.68))
		refresh()
	)
	row.add_child(buy1_btn)

	var buy3_btn := Button.new()
	buy3_btn.custom_minimum_size = Vector2(88, 28)
	buy3_btn.clip_text = true
	buy3_btn.add_theme_font_size_override("font_size", 13)
	buy3_btn.text = "+3 (%d)" % (cost * 3)
	buy3_btn.pressed.connect(func():
		if FarmMgrScript.buy_seed(cid, 3):
			SoundManager.play_chime()
			_set_status("Bought 3 %s seeds for %d Groschen." % [str(crop.get("name", cid)), cost * 3], Color(0.76, 0.94, 0.68))
		refresh()
	)
	row.add_child(buy3_btn)

	_seed_rows[cid] = {
		"card": card,
		"name_lbl": name_lbl,
		"use_btn": use_btn,
		"buy1_btn": buy1_btn,
		"buy3_btn": buy3_btn,
		"cost": cost,
	}


func _build_harvest_row(parent: VBoxContainer, cid: String) -> void:
	var crop := FarmCatalogScript.get_crop(cid)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(Color(0.13, 0.11, 0.10, 0.90), Color(0.42, 0.34, 0.22, 0.72), 8, 5, 4, 1))
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	card.add_child(row)

	row.add_child(_make_icon_badge(str(crop.get("sprite", "prop_crop_turnip.png")), 24))

	var info_vb := VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 1)
	row.add_child(info_vb)

	var count_lbl := Label.new()
	count_lbl.add_theme_font_size_override("font_size", 12)
	count_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	info_vb.add_child(count_lbl)

	var price_lbl := Label.new()
	price_lbl.add_theme_font_size_override("font_size", 10)
	price_lbl.add_theme_color_override("font_color", Color(0.80, 0.74, 0.58))
	price_lbl.text = "Rate: %d Gr / crate" % int(crop.get("sell_price", 10))
	info_vb.add_child(price_lbl)

	var sell_btn := Button.new()
	sell_btn.custom_minimum_size = Vector2(126, 28)
	sell_btn.clip_text = true
	sell_btn.add_theme_font_size_override("font_size", 13)
	sell_btn.pressed.connect(func():
		var earned := FarmMgrScript.sell_crop(cid)
		if earned > 0:
			SoundManager.play_chime()
			_set_status("Sold %s harvest crates for +%d Groschen!" % [str(crop.get("name", cid)), earned], Color(1.0, 0.88, 0.42))
		refresh()
	)
	row.add_child(sell_btn)
	_harvest_rows[cid] = {"count_lbl": count_lbl, "sell_btn": sell_btn}


func _build_livestock_row(parent: VBoxContainer, kind: String) -> void:
	var info := FarmCatalogScript.get_livestock(kind)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(Color(0.13, 0.11, 0.10, 0.90), Color(0.42, 0.34, 0.22, 0.72), 8, 5, 4, 1))
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	row.add_child(_make_icon_badge("%s_0.png" % str(info.get("sprite_prefix", "animal_chicken")), 28))

	var info_vb := VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 1)
	row.add_child(info_vb)

	var name_lbl := Label.new()
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", Color(0.97, 0.93, 0.84))
	info_vb.add_child(name_lbl)

	var sub_lbl := Label.new()
	sub_lbl.add_theme_font_size_override("font_size", 10)
	sub_lbl.add_theme_color_override("font_color", Color(0.76, 0.78, 0.70))
	var cyc := _format_duration(float(info.get("produce_sec", 180.0)))
	sub_lbl.text = "%s cycle • %s (%d Gr)" % [cyc, str(info.get("produce_name", "")), int(info.get("sell_price", 10))]
	info_vb.add_child(sub_lbl)

	var cost := int(info.get("buy_cost", 45))
	var buy_btn := Button.new()
	buy_btn.custom_minimum_size = Vector2(124, 28)
	buy_btn.clip_text = true
	buy_btn.add_theme_font_size_override("font_size", 13)
	buy_btn.text = "Buy (%d Gr)" % cost
	buy_btn.pressed.connect(func():
		if LivestockMgrScript.buy_livestock(kind):
			SoundManager.play_chime()
			_set_status("Purchased %s for %d Groschen!" % [str(info.get("name", kind)), cost], Color(0.76, 0.94, 0.68))
		refresh()
	)
	row.add_child(buy_btn)
	_livestock_rows[kind] = {"name_lbl": name_lbl, "buy_btn": buy_btn, "cost": cost, "pen": int(info.get("pen", 0))}


func _build_produce_row(parent: VBoxContainer, pid: String) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(Color(0.13, 0.11, 0.10, 0.88), Color(0.42, 0.34, 0.22, 0.65), 7, 3, 4, 1))
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var ic := TextureRect.new()
	ic.custom_minimum_size = Vector2(20, 20)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if assets != null:
		ic.texture = assets.get_tex(str(PRODUCE_ICONS.get(pid, "icon_groschen.png")))
	row.add_child(ic)

	var lbl := Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.84))
	row.add_child(lbl)

	var s_btn := Button.new()
	s_btn.custom_minimum_size = Vector2(124, 26)
	s_btn.clip_text = true
	s_btn.add_theme_font_size_override("font_size", 13)
	s_btn.pressed.connect(func():
		var earned := LivestockMgrScript.sell_produce(pid)
		if earned > 0:
			SoundManager.play_chime()
			_set_status("Sold %s for +%d Groschen!" % [str(FarmCatalogScript.PRODUCE_INFO[pid]["name"]), earned], Color(1.0, 0.88, 0.42))
		refresh()
	)
	row.add_child(s_btn)
	_produce_rows[pid] = {"lbl": lbl, "btn": s_btn}


func _set_status(msg: String, col: Color = Color(0.86, 0.92, 0.78)) -> void:
	if status_lbl != null:
		status_lbl.text = msg
		status_lbl.add_theme_color_override("font_color", col)


func open_ledger(tab_idx: int = 0) -> void:
	GameState.ensure_farm_initialized()
	active_tab = clampi(tab_idx, 0, 2)
	visible = true
	SoundManager.play_journal()
	refresh()
	if ui != null:
		ui.emit_signal("modal_state_changed")


func close_panel() -> void:
	if not visible:
		return
	visible = false
	SoundManager.play_ui_click()
	emit_signal("closed")
	if ui != null:
		ui.emit_signal("modal_state_changed")


func refresh() -> void:
	if coins_lbl == null:
		return
	GameState.ensure_farm_initialized()
	coins_lbl.text = "%d Gr" % GameState.player_coins

	var unlocked_plots := FarmMgrScript.get_unlocked_plot_count()
	var tier := FarmCatalogScript.get_hoard_tier(GameState.farm_hoard_value)
	_kpi_plots_lbl.text = "Cleared Beds: %d / %d" % [unlocked_plots, FarmCatalogScript.PLOT_POSITIONS.size()]
	_kpi_livestock_lbl.text = "Livestock: %d / 12" % GameState.farm_livestock.size()
	_kpi_hoard_lbl.text = "Hoard: %d Val (Tier %d/5)" % [GameState.farm_hoard_value, tier + 1]
	_kpi_rations_lbl.text = "Dragon Rations: %d" % GameState.raw_rations

	for ti in range(_tab_btns.size()):
		_tab_btns[ti].modulate = Color(1.18, 1.02, 0.62) if ti == active_tab else Color(0.76, 0.74, 0.70)
	_crops_cols.visible = (active_tab == 0)
	_livestock_cols.visible = (active_tab == 1)
	_auto_cols.visible = (active_tab == 2)

	if active_tab == 0:
		_refresh_crops_tab()
	elif active_tab == 1:
		_refresh_livestock_tab()
	else:
		_refresh_automation_tab()


func _refresh_crops_tab() -> void:
	for cid: String in FarmCatalogScript.CROP_ORDER:
		var crop := FarmCatalogScript.get_crop(cid)
		var sr: Dictionary = _seed_rows.get(cid, {})
		var scount := int(GameState.farm_seeds.get(cid, 0))
		var cost := int(sr.get("cost", 6))
		var is_sel := (GameState.farm_selected_seed == cid)
		sr["name_lbl"].text = "%s  (x%d)" % [str(crop.get("name", cid)), scount]
		var card: PanelContainer = sr["card"]
		card.add_theme_stylebox_override(
			"panel",
			_make_card_style(
				Color(0.17, 0.14, 0.09, 0.94) if is_sel else Color(0.13, 0.11, 0.10, 0.90),
				Color(0.88, 0.72, 0.34, 0.95) if is_sel else Color(0.42, 0.34, 0.22, 0.72),
				8, 5, 4, 1
			)
		)
		var ub: Button = sr["use_btn"]
		ub.text = "Active" if is_sel else "Use"
		ub.disabled = scount <= 0
		ub.modulate = Color(1.15, 0.98, 0.54) if is_sel else Color.WHITE
		sr["buy1_btn"].disabled = GameState.player_coins < cost
		sr["buy3_btn"].disabled = GameState.player_coins < (cost * 3)

		var hr: Dictionary = _harvest_rows.get(cid, {})
		var hcount := int(GameState.farm_harvest.get(cid, 0))
		var sprice := int(crop.get("sell_price", 10))
		hr["count_lbl"].text = "%s  x%d" % [str(crop.get("name", cid)), hcount]
		var sb: Button = hr["sell_btn"]
		sb.text = "Sell (+%d Gr)" % (hcount * sprice)
		sb.disabled = hcount <= 0

	var next_idx := FarmMgrScript.get_next_locked_plot_index()
	if next_idx < 0:
		_expand_plot_lbl.text = "South-West Mill Field: All 8 Fen Beds Cleared!"
		_expand_plot_btn.text = "Maxed (8/8)"
		_expand_plot_btn.disabled = true
	else:
		var pcost := FarmCatalogScript.get_plot_unlock_cost(next_idx)
		_expand_plot_lbl.text = "Clear Overgrown Bed #%d (South-West Field)" % (next_idx + 1)
		_expand_plot_btn.text = "Clear (%d Gr)" % pcost
		_expand_plot_btn.disabled = GameState.player_coins < pcost

	var total_val := FarmMgrScript.get_total_harvest_value()
	sell_all_btn.text = "Sell All Harvest Crates (+%d Gr)" % total_val
	sell_all_btn.disabled = total_val <= 0
	var turnips := int(GameState.farm_harvest.get("turnip", 0))
	pack_ration_btn.text = "Pack 2 Flemish Turnips -> +1 Ration (%d/2)" % turnips
	pack_ration_btn.disabled = turnips < 2


func _refresh_livestock_tab() -> void:
	var p0 := LivestockMgrScript.count_in_pen(0)
	var p1 := LivestockMgrScript.count_in_pen(1)
	_pen0_lbl.text = "Small Stock Yard: %d / 6 (Hens & Hogs)" % p0
	_pen0_bar.value = (float(p0) / 6.0) * 100.0
	_pen1_lbl.text = "East Fen Pasture: %d / 6 (Sheep & Cows)" % p1
	_pen1_bar.value = (float(p1) / 6.0) * 100.0

	for kind: String in FarmCatalogScript.LIVESTOCK_ORDER:
		var info := FarmCatalogScript.get_livestock(kind)
		var lr: Dictionary = _livestock_rows[kind]
		var owned := 0
		for a: Dictionary in GameState.farm_livestock:
			if str(a.get("kind", "")) == kind:
				owned += 1
		lr["name_lbl"].text = "%s  (%d in pen)" % [str(info["name"]), owned]
		var pen_idx := int(lr["pen"])
		var pen_full := LivestockMgrScript.count_in_pen(pen_idx) >= int(FarmCatalogScript.PEN_SPECS[pen_idx]["max_animals"])
		lr["buy_btn"].disabled = pen_full or GameState.player_coins < int(lr["cost"])

	for pid: String in FarmCatalogScript.PRODUCE_ORDER:
		var pr: Dictionary = _produce_rows[pid]
		var pinfo: Dictionary = FarmCatalogScript.PRODUCE_INFO[pid]
		var cnt := int(GameState.farm_produce.get(pid, 0))
		pr["lbl"].text = "%s  x%d  (%d Gr)" % [str(pinfo["name"]), cnt, int(pinfo["sell_price"])]
		pr["btn"].text = "Sell (+%d Gr)" % (cnt * int(pinfo["sell_price"]))
		pr["btn"].disabled = cnt <= 0

	var pval := LivestockMgrScript.get_total_produce_value()
	_sell_produce_btn.text = "Sell All Produce (+%d Gr)" % pval
	_sell_produce_btn.disabled = pval <= 0
	var pork := int(GameState.farm_produce.get("pork", 0))
	_pack_pork_btn.text = "1 Pork -> Ration (%d)" % pork
	_pack_pork_btn.disabled = pork < 1

	if assets != null and _hoard_portrait != null:
		_hoard_portrait.texture = assets.get_tex(GameState.get_hatchling_portrait())

	var tier := FarmCatalogScript.get_hoard_tier(GameState.farm_hoard_value)
	var tinfo := FarmCatalogScript.get_hoard_tier_info(tier)
	_hoard_tier_lbl.text = "Tier %d/5: %s" % [tier + 1, str(tinfo["title"])]
	_hoard_stage_lbl.text = "%s — Stage %d / Max Stage %d" % [GameState.gold_dragon_name, GameState.active_companion_stage, GameState.max_companion_stage]

	if tier + 1 < FarmCatalogScript.HOARD_TIERS.size():
		var cur_min := int(FarmCatalogScript.HOARD_TIERS[tier]["min_value"])
		var nxt_min := int(FarmCatalogScript.HOARD_TIERS[tier + 1]["min_value"])
		var pct := clampf(float(GameState.farm_hoard_value - cur_min) / maxf(1.0, float(nxt_min - cur_min)), 0.0, 1.0) * 100.0
		_hoard_bar.value = pct
		_hoard_val_lbl.text = "%d / %d Val" % [GameState.farm_hoard_value, nxt_min]
	else:
		_hoard_bar.value = 100.0
		_hoard_val_lbl.text = "%d Val (MAX)" % GameState.farm_hoard_value

	_toss25_btn.disabled = GameState.player_coins < 25
	_toss100_btn.disabled = GameState.player_coins < 100
	_shift_btn.disabled = GameState.max_companion_stage <= 1
	_shift_btn.text = "Size-Shift Dragon [Z] (Stage %d/%d)" % [GameState.active_companion_stage, GameState.max_companion_stage]


func _on_expand_plot_pressed() -> void:
	var idx := FarmMgrScript.get_next_locked_plot_index()
	if FarmMgrScript.unlock_next_plot():
		SoundManager.play_chime()
		_set_status("Cleared overgrown fen bed #%d! Walk over and till it for planting." % (idx + 1), Color(0.74, 0.96, 0.64))
	refresh()


func _on_sell_all_pressed() -> void:
	var earned := FarmMgrScript.sell_all_harvest()
	if earned > 0:
		SoundManager.play_chime()
		_set_status("Carted all ripe crates to market for +%d Groschen!" % earned, Color(1.0, 0.88, 0.42))
	refresh()


func _on_pack_ration_pressed() -> void:
	if FarmMgrScript.pack_turnip_ration():
		SoundManager.play_chime()
		_set_status("Packed 2 Flemish Turnips into a Dragon Ration for %s!" % GameState.gold_dragon_name, Color(0.84, 0.92, 0.72))
	refresh()


func _on_sell_produce_pressed() -> void:
	var earned := LivestockMgrScript.sell_all_produce()
	if earned > 0:
		SoundManager.play_chime()
		_set_status("Sold barn produce crates for +%d Groschen!" % earned, Color(1.0, 0.88, 0.42))
	refresh()


func _on_pack_pork_pressed() -> void:
	if LivestockMgrScript.pack_pork_ration():
		SoundManager.play_chime()
		_set_status("Packed Smoked Pork into a Dragon Ration!", Color(0.84, 0.92, 0.72))
	refresh()


func _on_toss_hoard(amt: int) -> void:
	var res := LivestockMgrScript.deposit_coins_to_hoard(amt)
	if bool(res.get("ok", false)):
		SoundManager.play_chime()
		SoundManager.play_dragon_purr()
		if bool(res.get("unlocked_stage", false)):
			SoundManager.play_dragon_cry()
			_set_status("Hoard grew! Unlocked Stage %d Dragon Form!" % int(res.get("max_stage", 2)), Color(1.0, 0.86, 0.34))
		else:
			_set_status("Tossed %d Groschen onto %s's Shiny Hoard!" % [amt, GameState.gold_dragon_name], Color(1.0, 0.88, 0.48))
	refresh()


func _on_shift_stage_pressed() -> void:
	var ns := GameState.cycle_companion_stage()
	SoundManager.play_dragon_purr() if ns == 1 else SoundManager.play_dragon_cry()
	_set_status("%s shifted to Stage %d!" % [GameState.gold_dragon_name, ns], Color(1.0, 0.86, 0.44))
	refresh()


# ── Tab 2: Syndicate & Medieval-Dragon Automation ───────────────────────────

func _build_automation_tab() -> Control:
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)

	var left_vb := _make_section_box(cols, "SYNDICATE CONTRAPTIONS & CAPER PROVENANCE", 1.32)
	for sid: String in FarmCatalogScript.AUTOMATION_ORDER:
		_build_station_row(left_vb, sid)

	var right_vb := _make_section_box(cols, "MOONSHINE VAULT & SYNDICATE PAYOUT", 0.90)

	var status_card := PanelContainer.new()
	status_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.13, 0.11, 0.09, 0.92), Color(0.56, 0.44, 0.24, 0.85), 10, 8, 5, 1))
	right_vb.add_child(status_card)
	var sc_vb := VBoxContainer.new()
	sc_vb.add_theme_constant_override("separation", 5)
	status_card.add_child(sc_vb)

	_auto_power_lbl = Label.new()
	_auto_power_lbl.add_theme_font_size_override("font_size", 12)
	_auto_power_lbl.add_theme_color_override("font_color", Color(0.68, 0.90, 0.98))
	sc_vb.add_child(_auto_power_lbl)

	_auto_boiler_lbl = Label.new()
	_auto_boiler_lbl.add_theme_font_size_override("font_size", 11)
	_auto_boiler_lbl.add_theme_color_override("font_color", Color(0.98, 0.78, 0.42))
	sc_vb.add_child(_auto_boiler_lbl)
	_auto_boiler_bar = _make_progress_bar(Color(0.92, 0.52, 0.18), 11)
	sc_vb.add_child(_auto_boiler_bar)

	_auto_hendrik_lbl = Label.new()
	_auto_hendrik_lbl.add_theme_font_size_override("font_size", 11)
	_auto_hendrik_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 0.68))
	sc_vb.add_child(_auto_hendrik_lbl)
	_auto_hendrik_bar = _make_progress_bar(Color(0.48, 0.78, 0.36), 11)
	sc_vb.add_child(_auto_hendrik_bar)

	var vault_card := PanelContainer.new()
	vault_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vault_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.15, 0.11, 0.07, 0.95), Color(0.86, 0.68, 0.28, 0.92), 10, 8, 6, 2))
	right_vb.add_child(vault_card)
	var vc_vb := VBoxContainer.new()
	vc_vb.add_theme_constant_override("separation", 6)
	vault_card.add_child(vc_vb)

	_auto_casks_lbl = Label.new()
	_auto_casks_lbl.add_theme_font_size_override("font_size", 13)
	_auto_casks_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.44))
	vc_vb.add_child(_auto_casks_lbl)

	_auto_coins_lbl = Label.new()
	_auto_coins_lbl.add_theme_font_size_override("font_size", 12)
	_auto_coins_lbl.add_theme_color_override("font_color", Color(0.82, 0.96, 0.72))
	vc_vb.add_child(_auto_coins_lbl)

	_auto_stats_lbl = Label.new()
	_auto_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_auto_stats_lbl.add_theme_font_size_override("font_size", 11)
	_auto_stats_lbl.add_theme_color_override("font_color", Color(0.82, 0.78, 0.68))
	vc_vb.add_child(_auto_stats_lbl)

	var v_sp := Control.new()
	v_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vc_vb.add_child(v_sp)

	_auto_collect_btn = Button.new()
	_auto_collect_btn.custom_minimum_size = Vector2(0, 36)
	_auto_collect_btn.pressed.connect(_on_collect_payout_pressed)
	vc_vb.add_child(_auto_collect_btn)

	var tip_card := PanelContainer.new()
	tip_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.12, 0.10, 0.08, 0.90), Color(0.52, 0.40, 0.22, 0.75), 8, 6, 4, 1))
	right_vb.add_child(tip_card)
	var tip_l := Label.new()
	tip_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_l.add_theme_font_size_override("font_size", 10)
	tip_l.add_theme_color_override("font_color", Color(0.88, 0.82, 0.68))
	tip_l.text = "Syndicate Tip: Breathe dragon embers [R] onto the Copper Boiler for 2.4x overdrive. Operations keep running while you roam Flanders!"
	tip_card.add_child(tip_l)

	return cols


func _build_station_row(parent: VBoxContainer, sid: String) -> void:
	var spec := FarmCatalogScript.get_station(sid)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(Color(0.13, 0.11, 0.10, 0.90), Color(0.46, 0.36, 0.22, 0.78), 8, 6, 4, 1))
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	row.add_child(_make_icon_badge(str(spec.get("icon", "prop_rope_coil.png")), 28))

	var info_vb := VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 1)
	row.add_child(info_vb)

	var name_lbl := Label.new()
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.80))
	info_vb.add_child(name_lbl)

	var power_lbl := Label.new()
	power_lbl.add_theme_font_size_override("font_size", 10)
	power_lbl.add_theme_color_override("font_color", Color(0.74, 0.88, 0.70))
	power_lbl.text = str(spec.get("power_label", ""))
	info_vb.add_child(power_lbl)

	var prov_lbl := Label.new()
	prov_lbl.add_theme_font_size_override("font_size", 10)
	prov_lbl.add_theme_color_override("font_color", Color(0.94, 0.78, 0.44))
	info_vb.add_child(prov_lbl)

	var build_btn := Button.new()
	build_btn.custom_minimum_size = Vector2(126, 30)
	build_btn.clip_text = true
	build_btn.add_theme_font_size_override("font_size", 12)
	build_btn.pressed.connect(func():
		var res := FarmMgrScript.build_station(sid, _get_active_region())
		if bool(res.get("ok", false)):
			_set_status("Constructed %s! Head outside to see it running at the mill." % str(spec.get("name", sid)), Color(0.76, 0.96, 0.64))
		else:
			_set_status(str(res.get("reason", "Cannot build yet.")), Color(0.96, 0.62, 0.46))
		refresh()
	)
	row.add_child(build_btn)

	_station_rows[sid] = {
		"card": card,
		"name_lbl": name_lbl,
		"prov_lbl": prov_lbl,
		"build_btn": build_btn,
	}


func _get_active_region():
	if ui != null and ui.get("current_region") != null:
		return ui.get("current_region")
	return null


func _refresh_automation_tab() -> void:
	var summary := FarmMgrScript.get_automation_summary()
	var built: Dictionary = summary.get("built", {})

	for sid: String in FarmCatalogScript.AUTOMATION_ORDER:
		var spec := FarmCatalogScript.get_station(sid)
		var sr: Dictionary = _station_rows[sid]
		var is_built := bool(built.get(sid, false))
		var unlock := FarmMgrScript.get_station_unlock_status(sid)
		var is_unlocked := bool(unlock.get("unlocked", false))
		var cost := int(unlock.get("cost", spec.get("cost", 0)))

		var tag := "ACTIVE" if is_built else ("READY" if is_unlocked else "LOCKED")
		sr["name_lbl"].text = "%s  [%s]" % [str(spec.get("name", sid)), tag]
		sr["prov_lbl"].text = str(unlock.get("provenance", ""))
		sr["prov_lbl"].add_theme_color_override(
			"font_color",
			Color(0.68, 0.94, 0.58) if bool(unlock.get("via_caper", false)) else (Color(0.92, 0.80, 0.48) if is_unlocked else Color(0.86, 0.56, 0.46))
		)

		var card: PanelContainer = sr["card"]
		card.add_theme_stylebox_override(
			"panel",
			_make_card_style(
				Color(0.14, 0.16, 0.12, 0.94) if is_built else Color(0.13, 0.11, 0.10, 0.90),
				Color(0.56, 0.84, 0.42, 0.92) if is_built else (Color(0.68, 0.54, 0.28, 0.85) if is_unlocked else Color(0.38, 0.30, 0.24, 0.72)),
				8, 6, 4, 1
			)
		)

		var btn: Button = sr["build_btn"]
		if is_built:
			btn.text = "Running"
			btn.disabled = true
		elif not is_unlocked:
			btn.text = "Locked"
			btn.disabled = true
		else:
			btn.text = "Build (%d Gr)" % cost
			btn.disabled = GameState.player_coins < cost

	var pwr := int(summary.get("power_pct", 100))
	var wheel_on := bool(built.get("great_waterwheel", false))
	var pulley_on := bool(built.get("rope_pulley_conveyor", false))
	_auto_power_lbl.text = "Mill Torque: %d%% %s  •  Pulley Chute: %s" % [
		pwr,
		"(Waterwheel Active)" if wheel_on else "(Manual)",
		"Auto-Hauling" if pulley_on else "Not Built",
	]

	var boiler_on := bool(built.get("copper_boiler_still", false))
	var fired := bool(summary.get("boiler_dragon_fired", false))
	if not boiler_on:
		_auto_boiler_lbl.text = "Copper Boiler Still: Not Built"
		_auto_boiler_bar.value = 0.0
	else:
		var state_txt := "DRAGON-FIRED OVERDRIVE (%ds)" % int(ceil(float(summary.get("boiler_fired_t", 0.0)))) if fired else "Simmering Fen-Mash"
		_auto_boiler_lbl.text = "Copper Boiler: %s" % state_txt
		_auto_boiler_bar.value = float(summary.get("boiler_progress", 0.0)) * 100.0

	var hendrik_on := bool(built.get("slacker_brewery_hand", false))
	if not hendrik_on:
		_auto_hendrik_lbl.text = "Lazy Hendrik: Not Hired"
		_auto_hendrik_bar.value = 0.0
	else:
		_auto_hendrik_lbl.text = "Lazy Hendrik: Skimming Stash & Hoard"
		_auto_hendrik_bar.value = float(summary.get("hendrik_progress", 0.0)) * 100.0

	var casks := int(summary.get("moonshine_casks", 0))
	var uprice := int(summary.get("moonshine_unit_price", 48))
	var mval := int(summary.get("moonshine_value", 0))
	var smuggle_tag := " (Bruges Smuggle Bonus!)" if bool(summary.get("smuggle_route_active", false)) else ""
	_auto_casks_lbl.text = "Brabant Fen-Moonshine: %d / 24 Casks  (%d Gr ea%s = %d Gr)" % [casks, uprice, smuggle_tag, mval]

	var scoins := int(summary.get("stored_coins", 0))
	_auto_coins_lbl.text = "Hendrik's Smuggling Purse: %d Gr" % scoins
	_auto_stats_lbl.text = "Lifetime Output: %d Casks Brewed  •  %d Crops Pulley-Hauled  •  +%d Hoard Val by Hendrik" % [
		int(summary.get("total_casks_brewed", 0)),
		int(summary.get("total_pulley_hauled", 0)),
		int(summary.get("total_shinies_deposited", 0)),
	]

	var payout := int(summary.get("pending_payout", 0))
	_auto_collect_btn.text = "Collect Syndicate Payout (+%d Gr)" % payout
	_auto_collect_btn.disabled = payout <= 0


func _on_collect_payout_pressed() -> void:
	var res := FarmMgrScript.collect_syndicate_payout()
	if bool(res.get("ok", false)):
		SoundManager.play_chime()
		SoundManager.play_dragon_purr()
		var total := int(res.get("coins_collected", 0))
		var casks := int(res.get("casks_sold", 0))
		_set_status("Collected +%d Groschen from your Brabant Syndicate (%d moonshine casks + smuggling proceeds)!" % [total, casks], Color(1.0, 0.88, 0.42))
	refresh()
