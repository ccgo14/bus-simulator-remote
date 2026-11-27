extends Control

const WORLD_SCENE_PATH := "res://scenes/world.tscn"

const SHIFT_OPTIONS := [
	{"id": "daylight", "label": "Daylight", "desc": "Bright Nairobi midday • Standard traffic visibility"},
	{"id": "sunset", "label": "Sunset", "desc": "Golden hour Mombasa Rd glare • Headlights active"},
	{"id": "night", "label": "Night", "desc": "Late evening commuter run • Headlights required"},
]

const COLOR_BG := Color(0.055, 0.075, 0.098, 1.0)
const COLOR_CARD := Color(0.102, 0.133, 0.173, 1.0)
const COLOR_CARD_ALT := Color(0.082, 0.110, 0.145, 1.0)
const COLOR_BORDER := Color(0.20, 0.26, 0.33, 1.0)
const COLOR_TEXT := Color(0.95, 0.96, 0.98, 1.0)
const COLOR_MUTED := Color(0.64, 0.70, 0.78, 1.0)
const COLOR_KENYA_BLACK := Color(0.07, 0.07, 0.08, 1.0)
const COLOR_KENYA_RED := Color(0.76, 0.13, 0.11, 1.0)
const COLOR_KENYA_GREEN := Color(0.05, 0.45, 0.22, 1.0)
const COLOR_KENYA_WHITE := Color(0.94, 0.95, 0.96, 1.0)
const COLOR_GOLD := Color(0.96, 0.68, 0.14, 1.0)
const COLOR_PROFIT_POS := Color(0.29, 0.85, 0.50, 1.0)
const COLOR_PROFIT_NEG := Color(0.96, 0.36, 0.36, 1.0)

var _selected_shift_time: String = "daylight"
var _shift_buttons: Dictionary = {}
var _shift_desc_label: Label
var _selected_graphics: String = "high"
var _graphics_buttons: Dictionary = {}
var _status_label: Label
var _stat_value_labels: Dictionary = {}
var _ledger_rows: VBoxContainer


func _ready() -> void:
	if get_tree() != null:
		get_tree().paused = false
	_load_initial_shift_time()
	_build_ui()
	_refresh_stats_and_ledger()
	_update_shift_selector_ui()
	_update_graphics_selector_ui()


func _load_initial_shift_time() -> void:
	var save_mgr := _get_save_manager()
	if save_mgr != null:
		var saved_time = save_mgr.get("selected_shift_time")
		if typeof(saved_time) == TYPE_STRING and _is_valid_shift_time(saved_time):
			_selected_shift_time = saved_time
		if save_mgr.has_method("get_graphics_quality"):
			_selected_graphics = str(save_mgr.call("get_graphics_quality"))


func _is_valid_shift_time(value: String) -> bool:
	for opt in SHIFT_OPTIONS:
		if opt["id"] == value:
			return true
	return false


func _get_save_manager() -> Node:
	return get_node_or_null("/root/SaveManager")


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = COLOR_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.name = "MainMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.name = "RootVBox"
	root_vbox.add_theme_constant_override("separation", 18)
	margin.add_child(root_vbox)

	root_vbox.add_child(_build_header_card())

	var body_hbox := HBoxContainer.new()
	body_hbox.name = "BodyHBox"
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 18)
	root_vbox.add_child(body_hbox)

	var left_col := VBoxContainer.new()
	left_col.name = "LeftColumn"
	left_col.custom_minimum_size = Vector2(410, 0)
	left_col.add_theme_constant_override("separation", 16)
	body_hbox.add_child(left_col)

	left_col.add_child(_build_stats_card())
	left_col.add_child(_build_dispatch_card())

	body_hbox.add_child(_build_ledger_card())


func _build_header_card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "HeaderCard"
	panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD, COLOR_BORDER, 10, 1))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	# Kenyan flag inspired commuter stripe bar
	var stripe_bar := HBoxContainer.new()
	stripe_bar.name = "KenyanAccentStripe"
	stripe_bar.custom_minimum_size = Vector2(0, 6)
	stripe_bar.add_theme_constant_override("separation", 0)
	vbox.add_child(stripe_bar)

	var stripe_specs := [
		{"color": COLOR_KENYA_BLACK, "ratio": 3.0},
		{"color": COLOR_KENYA_WHITE, "ratio": 0.45},
		{"color": COLOR_KENYA_RED, "ratio": 3.0},
		{"color": COLOR_KENYA_WHITE, "ratio": 0.45},
		{"color": COLOR_KENYA_GREEN, "ratio": 3.0},
	]
	for spec in stripe_specs:
		var seg := ColorRect.new()
		seg.color = spec["color"]
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.size_flags_stretch_ratio = spec["ratio"]
		stripe_bar.add_child(seg)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 16)
	vbox.add_child(header_row)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.add_theme_constant_override("separation", 4)
	header_row.add_child(title_vbox)

	var title := Label.new()
	title.name = "TitleLabel"
	title.text = "NAIROBI ROUTE 33: BUS SIMULATOR"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	title_vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.name = "SubtitleLabel"
	subtitle.text = "CBD  •  MOMBASA ROAD  •  SYOKIMAU   |   COMMUTER OPERATIONS LEDGER"
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", COLOR_GOLD)
	title_vbox.add_child(subtitle)

	var badge := PanelContainer.new()
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("panel", _make_panel_style(COLOR_KENYA_GREEN, Color(0.12, 0.65, 0.34, 1.0), 6, 1, 14, 8))
	header_row.add_child(badge)

	var badge_lbl := Label.new()
	badge_lbl.text = "ROUTE 33 EXPRESS"
	badge_lbl.add_theme_font_size_override("font_size", 13)
	badge_lbl.add_theme_color_override("font_color", COLOR_TEXT)
	badge.add_child(badge_lbl)

	return panel


func _build_stats_card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "CareerStatsCard"
	panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD, COLOR_BORDER, 10, 1))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var heading := Label.new()
	heading.text = "CAREER STATISTICS"
	heading.add_theme_font_size_override("font_size", 15)
	heading.add_theme_color_override("font_color", COLOR_GOLD)
	vbox.add_child(heading)

	var grid := GridContainer.new()
	grid.name = "CareerStatsGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(grid)

	var stat_defs := [
		{"key": "lifetime_kes_earned", "label": "Lifetime KES Earned", "accent": COLOR_PROFIT_POS},
		{"key": "best_shift_kes", "label": "Best Shift KES", "accent": COLOR_GOLD},
		{"key": "total_passengers_carried", "label": "Passengers Carried", "accent": COLOR_TEXT},
		{"key": "completed_loops", "label": "Completed Loops", "accent": COLOR_TEXT},
	]
	for item in stat_defs:
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD_ALT, COLOR_BORDER, 8, 1, 12, 10))
		grid.add_child(tile)

		var tile_vbox := VBoxContainer.new()
		tile_vbox.add_theme_constant_override("separation", 4)
		tile.add_child(tile_vbox)

		var lbl := Label.new()
		lbl.text = item["label"]
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", COLOR_MUTED)
		tile_vbox.add_child(lbl)

		var val := Label.new()
		val.name = "Stat_" + item["key"]
		val.text = "0"
		val.add_theme_font_size_override("font_size", 20)
		val.add_theme_color_override("font_color", item["accent"])
		tile_vbox.add_child(val)
		_stat_value_labels[item["key"]] = val

	return panel


func _build_dispatch_card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "DispatchCard"
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD, COLOR_BORDER, 10, 1))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var heading := Label.new()
	heading.text = "SHIFT DISPATCH"
	heading.add_theme_font_size_override("font_size", 15)
	heading.add_theme_color_override("font_color", COLOR_GOLD)
	vbox.add_child(heading)

	var time_title := Label.new()
	time_title.text = "Select Shift Time"
	time_title.add_theme_font_size_override("font_size", 13)
	time_title.add_theme_color_override("font_color", COLOR_MUTED)
	vbox.add_child(time_title)

	var btn_row := HBoxContainer.new()
	btn_row.name = "ShiftTimeButtons"
	btn_row.add_theme_constant_override("separation", 8)
	vbox.add_child(btn_row)

	for opt in SHIFT_OPTIONS:
		var btn := Button.new()
		btn.name = opt["label"] + "Button"
		btn.text = opt["label"]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_shift_time_selected.bind(opt["id"]))
		btn_row.add_child(btn)
		_shift_buttons[opt["id"]] = btn

	_shift_desc_label = Label.new()
	_shift_desc_label.name = "ShiftDescLabel"
	_shift_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_shift_desc_label.add_theme_font_size_override("font_size", 12)
	_shift_desc_label.add_theme_color_override("font_color", COLOR_MUTED)
	vbox.add_child(_shift_desc_label)

	var gfx_title := Label.new()
	gfx_title.text = "Graphics Quality"
	gfx_title.add_theme_font_size_override("font_size", 13)
	gfx_title.add_theme_color_override("font_color", COLOR_MUTED)
	vbox.add_child(gfx_title)

	var gfx_row := HBoxContainer.new()
	gfx_row.name = "GraphicsButtons"
	gfx_row.add_theme_constant_override("separation", 8)
	vbox.add_child(gfx_row)

	for g_opt in [
		{"id": "low", "label": "Low (60 FPS)"},
		{"id": "high", "label": "High (Shadows + Glow)"},
	]:
		var gbtn := Button.new()
		gbtn.name = "Graphics_" + str(g_opt["id"])
		gbtn.text = str(g_opt["label"])
		gbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gbtn.custom_minimum_size = Vector2(0, 36)
		gbtn.focus_mode = Control.FOCUS_NONE
		gbtn.pressed.connect(_on_graphics_selected.bind(g_opt["id"]))
		gfx_row.add_child(gbtn)
		_graphics_buttons[g_opt["id"]] = gbtn

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = ""
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", COLOR_PROFIT_NEG)
	_status_label.visible = false
	vbox.add_child(_status_label)

	var start_btn := Button.new()
	start_btn.name = "StartShiftButton"
	start_btn.text = "Start Shift"
	start_btn.custom_minimum_size = Vector2(0, 48)
	start_btn.add_theme_font_size_override("font_size", 17)
	_apply_button_styles(start_btn, COLOR_KENYA_GREEN, Color(0.08, 0.56, 0.28, 1.0), Color(0.04, 0.36, 0.17, 1.0), Color(0.20, 0.72, 0.40, 1.0))
	start_btn.pressed.connect(_on_start_shift_pressed)
	vbox.add_child(start_btn)

	var quit_btn := Button.new()
	quit_btn.name = "QuitButton"
	quit_btn.text = "Quit"
	quit_btn.custom_minimum_size = Vector2(0, 40)
	quit_btn.add_theme_font_size_override("font_size", 15)
	_apply_button_styles(quit_btn, Color(0.22, 0.12, 0.13, 1.0), Color(0.45, 0.16, 0.16, 1.0), Color(0.16, 0.08, 0.09, 1.0), COLOR_KENYA_RED)
	quit_btn.pressed.connect(_on_quit_pressed)
	vbox.add_child(quit_btn)

	var controls_hint := Label.new()
	controls_hint.text = "WASD/Arrows: Drive  |  Space: Handbrake  |  E: Doors  |  C: Camera  |  H: Horn  |  Esc: Pause"
	controls_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls_hint.add_theme_font_size_override("font_size", 11)
	controls_hint.add_theme_color_override("font_color", COLOR_MUTED)
	vbox.add_child(controls_hint)

	return panel


func _build_ledger_card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "LedgerCard"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD, COLOR_BORDER, 10, 1))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var header_row := HBoxContainer.new()
	vbox.add_child(header_row)

	var heading := Label.new()
	heading.text = "RECENT SHIFT LEDGER"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 15)
	heading.add_theme_color_override("font_color", COLOR_GOLD)
	header_row.add_child(heading)

	var sub := Label.new()
	sub.text = "Last 10 shifts (Newest first)"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", COLOR_MUTED)
	header_row.add_child(sub)

	var col_header := PanelContainer.new()
	col_header.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD_ALT, COLOR_BORDER, 6, 1, 12, 8))
	vbox.add_child(col_header)

	var header_cols := _create_ledger_row_container()
	col_header.add_child(header_cols)

	var headers := [
		{"text": "Date / Shift", "ratio": 2.2, "align": HORIZONTAL_ALIGNMENT_LEFT},
		{"text": "Gross Fares", "ratio": 1.2, "align": HORIZONTAL_ALIGNMENT_RIGHT},
		{"text": "Fuel Spent", "ratio": 1.1, "align": HORIZONTAL_ALIGNMENT_RIGHT},
		{"text": "NTSA Fines", "ratio": 1.1, "align": HORIZONTAL_ALIGNMENT_RIGHT},
		{"text": "Net KES", "ratio": 1.3, "align": HORIZONTAL_ALIGNMENT_RIGHT},
	]
	for h in headers:
		header_cols.add_child(_make_cell_label(h["text"], h["ratio"], h["align"], COLOR_MUTED, 12))

	var scroll := ScrollContainer.new()
	scroll.name = "LedgerScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_ledger_rows = VBoxContainer.new()
	_ledger_rows.name = "LedgerRows"
	_ledger_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ledger_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_ledger_rows)

	return panel


func _refresh_stats_and_ledger() -> void:
	var stats := {
		"lifetime_kes_earned": 0,
		"best_shift_kes": 0,
		"total_passengers_carried": 0,
		"completed_loops": 0,
	}
	var recent_shifts: Array = []

	var save_mgr := _get_save_manager()
	if save_mgr != null:
		if save_mgr.has_method("get_stats"):
			var raw_stats = save_mgr.call("get_stats")
			if typeof(raw_stats) == TYPE_DICTIONARY:
				for k in stats.keys():
					if raw_stats.has(k):
						stats[k] = int(raw_stats[k])
		elif typeof(save_mgr.get("data")) == TYPE_DICTIONARY:
			var raw_data: Dictionary = save_mgr.get("data")
			for k in stats.keys():
				if raw_data.has(k):
					stats[k] = int(raw_data[k])

		if save_mgr.has_method("get_recent_shifts"):
			var raw_shifts = save_mgr.call("get_recent_shifts")
			if typeof(raw_shifts) == TYPE_ARRAY:
				recent_shifts = raw_shifts
		elif typeof(save_mgr.get("data")) == TYPE_DICTIONARY:
			var d: Dictionary = save_mgr.get("data")
			if d.has("shifts") and typeof(d["shifts"]) == TYPE_ARRAY:
				recent_shifts = d["shifts"]

	_stat_value_labels["lifetime_kes_earned"].text = "KES " + _format_int(int(stats["lifetime_kes_earned"]))
	_stat_value_labels["best_shift_kes"].text = "KES " + _format_int(int(stats["best_shift_kes"]))
	_stat_value_labels["total_passengers_carried"].text = _format_int(int(stats["total_passengers_carried"]))
	_stat_value_labels["completed_loops"].text = _format_int(int(stats["completed_loops"]))

	_populate_ledger(recent_shifts)


func _populate_ledger(shifts: Array) -> void:
	for child in _ledger_rows.get_children():
		child.queue_free()

	if shifts.is_empty():
		var empty_panel := PanelContainer.new()
		empty_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD_ALT, COLOR_BORDER, 6, 1, 16, 20))
		_ledger_rows.add_child(empty_panel)

		var empty_lbl := Label.new()
		empty_lbl.name = "EmptyLedgerLabel"
		empty_lbl.text = "No completed shifts recorded yet. Select a shift time and press Start Shift."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 13)
		empty_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		empty_panel.add_child(empty_lbl)
		return

	var max_count: int = mini(shifts.size(), 10)
	for i in range(max_count):
		var entry = shifts[i]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var shift: Dictionary = entry
		var row_bg := COLOR_CARD_ALT if i % 2 == 0 else Color(0.115, 0.148, 0.192, 1.0)
		var row_panel := PanelContainer.new()
		row_panel.name = "ShiftRow_%d" % i
		row_panel.add_theme_stylebox_override("panel", _make_panel_style(row_bg, Color(0.16, 0.21, 0.27, 1.0), 6, 1, 12, 9))
		_ledger_rows.add_child(row_panel)

		var cols := _create_ledger_row_container()
		row_panel.add_child(cols)

		var date_str := str(shift.get("date", "--"))
		var time_str := str(shift.get("shift_time", "daylight")).capitalize()
		var gross := int(shift.get("gross_fares", 0))
		var fuel := int(shift.get("fuel_spent", 0))
		var fines := int(shift.get("ntsa_fines", 0))
		var net := int(shift.get("net_kes", gross - fuel - fines))
		var net_color := COLOR_PROFIT_POS if net >= 0 else COLOR_PROFIT_NEG

		cols.add_child(_make_cell_label("%s (%s)" % [date_str, time_str], 2.2, HORIZONTAL_ALIGNMENT_LEFT, COLOR_TEXT, 13))
		cols.add_child(_make_cell_label(_format_int(gross), 1.2, HORIZONTAL_ALIGNMENT_RIGHT, COLOR_TEXT, 13))
		cols.add_child(_make_cell_label(_format_int(fuel), 1.1, HORIZONTAL_ALIGNMENT_RIGHT, COLOR_MUTED, 13))
		cols.add_child(_make_cell_label(_format_int(fines), 1.1, HORIZONTAL_ALIGNMENT_RIGHT, COLOR_KENYA_RED if fines > 0 else COLOR_MUTED, 13))
		cols.add_child(_make_cell_label(_format_int(net), 1.3, HORIZONTAL_ALIGNMENT_RIGHT, net_color, 13))


func _create_ledger_row_container() -> HBoxContainer:
	var hbox := HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 8)
	return hbox


func _make_cell_label(text_val: String, ratio: float, align: HorizontalAlignment, color: Color, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_stretch_ratio = ratio
	lbl.horizontal_alignment = align
	lbl.clip_text = true
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _on_shift_time_selected(shift_id: String) -> void:
	_selected_shift_time = shift_id
	var save_mgr := _get_save_manager()
	if save_mgr != null:
		save_mgr.set("selected_shift_time", _selected_shift_time)
	_update_shift_selector_ui()


func _on_graphics_selected(quality_id: String) -> void:
	_selected_graphics = quality_id
	var save_mgr := _get_save_manager()
	if save_mgr != null and save_mgr.has_method("set_graphics_quality"):
		save_mgr.call("set_graphics_quality", quality_id)
	_update_graphics_selector_ui()


func _update_graphics_selector_ui() -> void:
	for g_id_raw in _graphics_buttons.keys():
		var g_id: String = str(g_id_raw)
		var btn: Button = _graphics_buttons[g_id]
		if btn == null:
			continue
		if g_id == _selected_graphics:
			_apply_button_styles(btn, Color(0.13, 0.27, 0.20, 1.0), Color(0.16, 0.34, 0.24, 1.0), Color(0.10, 0.22, 0.16, 1.0), COLOR_GOLD)
			btn.add_theme_color_override("font_color", COLOR_GOLD)
		else:
			_apply_button_styles(btn, COLOR_CARD_ALT, Color(0.14, 0.19, 0.25, 1.0), COLOR_CARD, COLOR_BORDER)
			btn.add_theme_color_override("font_color", COLOR_TEXT)


func _update_shift_selector_ui() -> void:
	for opt in SHIFT_OPTIONS:
		var opt_id: String = opt["id"]
		var btn: Button = _shift_buttons.get(opt_id)
		if btn == null:
			continue
		var selected := (opt_id == _selected_shift_time)
		if selected:
			_apply_button_styles(btn, Color(0.13, 0.27, 0.20, 1.0), Color(0.16, 0.34, 0.24, 1.0), Color(0.10, 0.22, 0.16, 1.0), COLOR_GOLD)
			btn.add_theme_color_override("font_color", COLOR_GOLD)
			_shift_desc_label.text = opt["desc"]
		else:
			_apply_button_styles(btn, COLOR_CARD_ALT, Color(0.14, 0.19, 0.25, 1.0), COLOR_CARD, COLOR_BORDER)
			btn.add_theme_color_override("font_color", COLOR_TEXT)


func _on_start_shift_pressed() -> void:
	var save_mgr := _get_save_manager()
	if save_mgr != null:
		save_mgr.set("selected_shift_time", _selected_shift_time)
	if ResourceLoader.exists(WORLD_SCENE_PATH):
		get_tree().change_scene_to_file(WORLD_SCENE_PATH)
	else:
		_status_label.text = "World scene not yet available (%s)." % WORLD_SCENE_PATH
		_status_label.visible = true


func _on_quit_pressed() -> void:
	get_tree().quit()


func _format_int(value: int) -> String:
	var negative := value < 0
	var digits := str(abs(value))
	var parts: PackedStringArray = []
	while digits.length() > 3:
		parts.insert(0, digits.substr(digits.length() - 3, 3))
		digits = digits.substr(0, digits.length() - 3)
	parts.insert(0, digits)
	var formatted := ",".join(parts)
	return "-" + formatted if negative else formatted


func _make_panel_style(bg: Color, border: Color, radius: int = 8, border_width: int = 1, pad_h: int = 16, pad_v: int = 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _apply_button_styles(btn: Button, normal_col: Color, hover_col: Color, pressed_col: Color, border_col: Color) -> void:
	btn.add_theme_stylebox_override("normal", _make_panel_style(normal_col, border_col, 8, 1, 12, 8))
	btn.add_theme_stylebox_override("hover", _make_panel_style(hover_col, border_col, 8, 1, 12, 8))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(pressed_col, border_col, 8, 2, 12, 8))
	btn.add_theme_stylebox_override("focus", _make_panel_style(hover_col, border_col, 8, 1, 12, 8))
	btn.add_theme_color_override("font_color", COLOR_TEXT)
	btn.add_theme_color_override("font_hover_color", COLOR_TEXT)
	btn.add_theme_color_override("font_pressed_color", COLOR_TEXT)
