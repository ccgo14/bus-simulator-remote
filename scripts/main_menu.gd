extends Control

const WORLD_SCENE_PATH := "res://scenes/world.tscn"

const SHIFT_OPTIONS := [
	{"id": "daylight", "label": "Daylight", "desc": "Bright Nairobi midday · Clear visibility"},
	{"id": "sunset", "label": "Sunset", "desc": "Golden-hour Mombasa Rd · Headlights active"},
	{"id": "night", "label": "Night", "desc": "Evening commuter run · Headlights required"},
]

const COLOR_BG := Color(0.020, 0.031, 0.063, 1.0)
const COLOR_PANEL := Color(0.024, 0.043, 0.078, 0.80)
const COLOR_DRAWER := Color(0.027, 0.047, 0.086, 0.96)
const COLOR_CARD_ALT := Color(0.043, 0.071, 0.125, 0.95)
const COLOR_BORDER := Color(1.0, 1.0, 1.0, 0.14)
const COLOR_TEAL := Color(0.369, 0.918, 0.831, 1.0)
const COLOR_TEAL_SOLID := Color(0.176, 0.831, 0.749, 1.0)
const COLOR_EMERALD := Color(0.063, 0.725, 0.506, 1.0)
const COLOR_EMERALD_TEXT := Color(0.204, 0.827, 0.600, 1.0)
const COLOR_GOLD := Color(0.988, 0.827, 0.302, 1.0)
const COLOR_ROSE := Color(0.984, 0.443, 0.522, 1.0)
const COLOR_TEXT := Color(0.95, 0.97, 0.99, 1.0)
const COLOR_MUTED := Color(0.62, 0.69, 0.78, 1.0)

var _selected_shift_time: String = "daylight"
var _selected_graphics: String = "high"
var _ledger_open: bool = false
var _confirm_reset: bool = false

var _world_viewport_container: SubViewportContainer = null
var _world_viewport: SubViewport = null
var _world_preview: Node = null

var _shift_buttons: Dictionary = {}
var _shift_indicators: Dictionary = {}
var _shift_desc_label: Label = null
var _graphics_buttons: Dictionary = {}
var _status_label: Label = null
var _top_ledger_btn: Button = null
var _summary_kpi_label: Label = null
var _stat_value_labels: Dictionary = {}
var _ledger_rows: VBoxContainer = null
var _ledger_overlay: Control = null
var _reset_ledger_btn: Button = null
var _confirm_reset_row: HBoxContainer = null


func _ready() -> void:
	if get_tree() != null:
		get_tree().paused = false
	_load_initial_preferences()
	_build_background_showroom()
	_build_ui()
	_refresh_stats_and_ledger()
	_update_shift_selector_ui()
	_update_graphics_selector_ui()
	_set_ledger_open(false)


func _exit_tree() -> void:
	if _world_preview != null and is_instance_valid(_world_preview):
		_world_preview.queue_free()
		_world_preview = null


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		if kev.keycode == KEY_ESCAPE and _ledger_open:
			_set_ledger_open(false)
			get_viewport().set_input_as_handled()
			return
		if (kev.keycode == KEY_ENTER or kev.keycode == KEY_KP_ENTER) and not _ledger_open and not _confirm_reset:
			_on_start_shift_pressed()
			get_viewport().set_input_as_handled()


func _load_initial_preferences() -> void:
	var save_mgr := _get_save_manager()
	if save_mgr != null:
		if save_mgr.has_method("get_selected_shift_time"):
			_selected_shift_time = str(save_mgr.call("get_selected_shift_time"))
		else:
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


func _build_background_showroom() -> void:
	var fallback_bg := ColorRect.new()
	fallback_bg.name = "Backdrop"
	fallback_bg.color = COLOR_BG
	fallback_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fallback_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fallback_bg)

	if ResourceLoader.exists(WORLD_SCENE_PATH):
		_world_viewport_container = SubViewportContainer.new()
		_world_viewport_container.name = "ShowroomViewportContainer"
		_world_viewport_container.stretch = true
		_world_viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_world_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_world_viewport_container)

		_world_viewport = SubViewport.new()
		_world_viewport.name = "ShowroomViewport"
		_world_viewport.own_world_3d = true
		_world_viewport.audio_listener_enable_3d = false
		_world_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_world_viewport_container.add_child(_world_viewport)

		var world_packed := load(WORLD_SCENE_PATH) as PackedScene
		if world_packed != null:
			var world_inst := world_packed.instantiate()
			if world_inst != null:
				world_inst.set("menu_mode", true)
				_world_viewport.add_child(world_inst)
				_world_preview = world_inst

	# Directional left scrim so floating dispatch typography stays readable over the 3D showroom
	var left_grad := Gradient.new()
	left_grad.set_offset(0, 0.0)
	left_grad.set_color(0, Color(0.016, 0.027, 0.055, 0.92))
	left_grad.set_offset(1, 0.42)
	left_grad.set_color(1, Color(0.016, 0.027, 0.055, 0.62))
	left_grad.add_point(0.82, Color(0.016, 0.027, 0.055, 0.0))
	var left_tex := GradientTexture2D.new()
	left_tex.gradient = left_grad
	left_tex.width = 256
	left_tex.height = 8
	left_tex.fill_from = Vector2(0.0, 0.5)
	left_tex.fill_to = Vector2(1.0, 0.5)
	var left_scrim := TextureRect.new()
	left_scrim.name = "LeftScrim"
	left_scrim.texture = left_tex
	left_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	left_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left_scrim)

	var bot_grad := Gradient.new()
	bot_grad.set_color(0, Color(0.016, 0.027, 0.055, 0.0))
	bot_grad.set_color(1, Color(0.016, 0.027, 0.055, 0.86))
	var bot_tex := GradientTexture2D.new()
	bot_tex.gradient = bot_grad
	bot_tex.width = 8
	bot_tex.height = 128
	bot_tex.fill_from = Vector2(0.5, 0.0)
	bot_tex.fill_to = Vector2(0.5, 1.0)
	var bot_scrim := TextureRect.new()
	bot_scrim.name = "BottomScrim"
	bot_scrim.texture = bot_tex
	bot_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bot_scrim.anchor_top = 1.0
	bot_scrim.anchor_right = 1.0
	bot_scrim.anchor_bottom = 1.0
	bot_scrim.offset_top = -120
	bot_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bot_scrim)


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.name = "MainMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.name = "RootVBox"
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_theme_constant_override("separation", 12)
	margin.add_child(root_vbox)

	root_vbox.add_child(_build_top_strip())
	root_vbox.add_child(_build_left_dispatch_area())
	root_vbox.add_child(_build_bottom_strip())

	_build_ledger_drawer()


func _build_top_strip() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "TopStrip"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)

	var left_box := HBoxContainer.new()
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_box.add_theme_constant_override("separation", 10)
	row.add_child(left_box)

	# Kenyan Flag vertical micro-stripe
	var flag := VBoxContainer.new()
	flag.custom_minimum_size = Vector2(6, 18)
	flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flag.add_theme_constant_override("separation", 0)
	left_box.add_child(flag)
	for seg: Dictionary in [
		{"col": Color(0.07, 0.08, 0.10), "ratio": 3.0},
		{"col": Color.WHITE, "ratio": 0.8},
		{"col": Color(0.81, 0.13, 0.18), "ratio": 3.0},
		{"col": Color.WHITE, "ratio": 0.8},
		{"col": Color(0.06, 0.52, 0.27), "ratio": 3.0},
	]:
		var cr := ColorRect.new()
		cr.color = seg["col"]
		cr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cr.size_flags_stretch_ratio = float(seg["ratio"])
		flag.add_child(cr)

	var strip_lbl := Label.new()
	strip_lbl.text = "ROUTE 33 EXPRESS · CBD — MOMBASA RD — SYOKIMAU"
	strip_lbl.add_theme_font_size_override("font_size", 12)
	strip_lbl.add_theme_color_override("font_color", COLOR_TEAL)
	left_box.add_child(strip_lbl)

	_top_ledger_btn = Button.new()
	_top_ledger_btn.name = "TopLedgerButton"
	_top_ledger_btn.text = "LEDGER   KES 0"
	_top_ledger_btn.custom_minimum_size = Vector2(180, 36)
	_top_ledger_btn.focus_mode = Control.FOCUS_NONE
	_apply_button_styles(_top_ledger_btn, Color(0.024, 0.043, 0.078, 0.82), Color(0.039, 0.075, 0.133, 0.94), Color(0.02, 0.035, 0.06), COLOR_BORDER)
	_top_ledger_btn.add_theme_font_size_override("font_size", 12)
	_top_ledger_btn.pressed.connect(_on_toggle_ledger_pressed)
	row.add_child(_top_ledger_btn)

	return row


func _build_left_dispatch_area() -> HBoxContainer:
	var area := HBoxContainer.new()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var center_col := VBoxContainer.new()
	center_col.alignment = BoxContainer.ALIGNMENT_CENTER
	center_col.custom_minimum_size = Vector2(415, 0)
	center_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_col.add_theme_constant_override("separation", 16)
	area.add_child(center_col)

	# Title lockup
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 4)
	center_col.add_child(title_box)

	var tag_row := HBoxContainer.new()
	tag_row.add_theme_constant_override("separation", 10)
	title_box.add_child(tag_row)

	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", _make_panel_style(COLOR_TEAL_SOLID, COLOR_TEAL_SOLID, 2, 0, 8, 3))
	tag_row.add_child(badge)

	var badge_lbl := Label.new()
	badge_lbl.text = "KENCOM · 33"
	badge_lbl.add_theme_font_size_override("font_size", 11)
	badge_lbl.add_theme_color_override("font_color", Color(0.02, 0.04, 0.07))
	badge.add_child(badge_lbl)

	var sim_lbl := Label.new()
	sim_lbl.text = "NAIROBI COMMUTER SIM"
	sim_lbl.add_theme_font_size_override("font_size", 11)
	sim_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	tag_row.add_child(sim_lbl)

	var h1_a := Label.new()
	h1_a.text = "NAIROBI"
	h1_a.add_theme_font_size_override("font_size", 46)
	h1_a.add_theme_color_override("font_color", Color.WHITE)
	title_box.add_child(h1_a)

	var h1_b := Label.new()
	h1_b.text = "ROUTE 33"
	h1_b.add_theme_font_size_override("font_size", 46)
	h1_b.add_theme_color_override("font_color", COLOR_TEAL)
	title_box.add_child(h1_b)

	var sub_lbl := Label.new()
	sub_lbl.text = "BUS SIMULATOR"
	sub_lbl.add_theme_font_size_override("font_size", 14)
	sub_lbl.add_theme_color_override("font_color", Color(0.80, 0.84, 0.90))
	title_box.add_child(sub_lbl)

	# Shift lighting selector
	var light_box := VBoxContainer.new()
	light_box.add_theme_constant_override("separation", 6)
	center_col.add_child(light_box)

	var light_hdr := HBoxContainer.new()
	light_box.add_child(light_hdr)

	var light_title := Label.new()
	light_title.text = "SHIFT LIGHTING"
	light_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	light_title.add_theme_font_size_override("font_size", 11)
	light_title.add_theme_color_override("font_color", COLOR_MUTED)
	light_hdr.add_child(light_title)

	_shift_desc_label = Label.new()
	_shift_desc_label.name = "ShiftDescLabel"
	_shift_desc_label.add_theme_font_size_override("font_size", 11)
	_shift_desc_label.add_theme_color_override("font_color", COLOR_MUTED)
	light_hdr.add_child(_shift_desc_label)

	var shift_row := HBoxContainer.new()
	shift_row.name = "ShiftTimeButtons"
	shift_row.add_theme_constant_override("separation", 6)
	light_box.add_child(shift_row)

	for opt in SHIFT_OPTIONS:
		var holder := VBoxContainer.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_theme_constant_override("separation", 0)
		shift_row.add_child(holder)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(0, 2)
		bar.color = COLOR_TEAL_SOLID
		holder.add_child(bar)
		_shift_indicators[opt["id"]] = bar

		var btn := Button.new()
		btn.name = str(opt["label"]) + "Button"
		btn.text = str(opt["label"]).to_upper()
		btn.custom_minimum_size = Vector2(0, 40)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(_on_shift_time_selected.bind(opt["id"]))
		holder.add_child(btn)
		_shift_buttons[opt["id"]] = btn

	# Graphics Quality toggle
	var gfx_row := HBoxContainer.new()
	gfx_row.add_theme_constant_override("separation", 6)
	center_col.add_child(gfx_row)

	var gfx_lbl := Label.new()
	gfx_lbl.text = "QUALITY"
	gfx_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gfx_lbl.custom_minimum_size = Vector2(68, 0)
	gfx_lbl.add_theme_font_size_override("font_size", 11)
	gfx_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	gfx_row.add_child(gfx_lbl)

	for g_opt: Dictionary in [
		{"id": "low", "label": "LOW (60 FPS)"},
		{"id": "high", "label": "HIGH (SHADOWS)"},
	]:
		var gbtn := Button.new()
		gbtn.name = "Graphics_" + str(g_opt["id"])
		gbtn.text = str(g_opt["label"])
		gbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gbtn.custom_minimum_size = Vector2(0, 32)
		gbtn.focus_mode = Control.FOCUS_NONE
		gbtn.add_theme_font_size_override("font_size", 11)
		gbtn.pressed.connect(_on_graphics_selected.bind(g_opt["id"]))
		gfx_row.add_child(gbtn)
		_graphics_buttons[g_opt["id"]] = gbtn

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.visible = false
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", COLOR_ROSE)
	center_col.add_child(_status_label)

	# Dominant Primary CTA: DRIVE SHIFT
	var start_btn := Button.new()
	start_btn.name = "StartShiftButton"
	start_btn.text = "▶   DRIVE SHIFT                         ›"
	start_btn.custom_minimum_size = Vector2(0, 54)
	start_btn.focus_mode = Control.FOCUS_NONE
	start_btn.add_theme_font_size_override("font_size", 19)
	_apply_button_styles(start_btn, COLOR_EMERALD, Color(0.20, 0.83, 0.60), Color(0.04, 0.56, 0.39), COLOR_EMERALD)
	start_btn.add_theme_color_override("font_color", Color(0.02, 0.04, 0.07))
	start_btn.add_theme_color_override("font_hover_color", Color(0.02, 0.04, 0.07))
	start_btn.add_theme_color_override("font_pressed_color", Color(0.02, 0.04, 0.07))
	start_btn.pressed.connect(_on_start_shift_pressed)
	center_col.add_child(start_btn)

	# Operations Ledger Summary Card Button
	var summary_btn := Button.new()
	summary_btn.name = "OperationsLedgerButton"
	summary_btn.custom_minimum_size = Vector2(0, 56)
	summary_btn.focus_mode = Control.FOCUS_NONE
	_apply_button_styles(summary_btn, COLOR_PANEL, Color(0.039, 0.075, 0.133, 0.90), Color(0.02, 0.035, 0.06), COLOR_BORDER)
	summary_btn.pressed.connect(_on_toggle_ledger_pressed)
	center_col.add_child(summary_btn)

	var sum_margin := MarginContainer.new()
	sum_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sum_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sum_margin.add_theme_constant_override("margin_left", 14)
	sum_margin.add_theme_constant_override("margin_right", 14)
	summary_btn.add_child(sum_margin)

	var sum_hbox := HBoxContainer.new()
	sum_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sum_margin.add_child(sum_hbox)

	var sum_vbox := VBoxContainer.new()
	sum_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	sum_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sum_hbox.add_child(sum_vbox)

	var sum_hdr := Label.new()
	sum_hdr.text = "OPERATIONS LEDGER"
	sum_hdr.add_theme_font_size_override("font_size", 10)
	sum_hdr.add_theme_color_override("font_color", COLOR_TEAL)
	sum_vbox.add_child(sum_hdr)

	_summary_kpi_label = Label.new()
	_summary_kpi_label.text = "KES 0  ·  0 Pax  ·  0 Loops"
	_summary_kpi_label.add_theme_font_size_override("font_size", 13)
	_summary_kpi_label.add_theme_color_override("font_color", COLOR_TEXT)
	sum_vbox.add_child(_summary_kpi_label)

	var chev := Label.new()
	chev.text = "›"
	chev.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chev.add_theme_font_size_override("font_size", 20)
	chev.add_theme_color_override("font_color", COLOR_MUTED)
	sum_hbox.add_child(chev)

	var quit_btn := Button.new()
	quit_btn.name = "QuitButton"
	quit_btn.text = "QUIT TO DESKTOP"
	quit_btn.custom_minimum_size = Vector2(0, 34)
	quit_btn.focus_mode = Control.FOCUS_NONE
	quit_btn.add_theme_font_size_override("font_size", 11)
	_apply_button_styles(quit_btn, Color(0.14, 0.05, 0.07, 0.72), Color(0.26, 0.08, 0.11, 0.88), Color(0.10, 0.04, 0.05, 0.90), Color(0.95, 0.35, 0.42, 0.35))
	quit_btn.visible = not (OS.has_feature("mobile") or OS.has_feature("web"))
	quit_btn.pressed.connect(_on_quit_pressed)
	center_col.add_child(quit_btn)

	return area


func _build_bottom_strip() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "BottomStrip"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var hint := Label.new()
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.text = "WASD / Arrows Drive  ·  Space Handbrake  ·  E Doors  ·  C Cam  ·  H Horn  ·  L Lights  ·  Esc Pause"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", COLOR_MUTED)
	row.add_child(hint)

	var enter_lbl := Label.new()
	enter_lbl.text = "PRESS ENTER TO DRIVE"
	enter_lbl.add_theme_font_size_override("font_size", 10)
	enter_lbl.add_theme_color_override("font_color", Color(0.45, 0.52, 0.62))
	row.add_child(enter_lbl)

	return row


func _build_ledger_drawer() -> void:
	_ledger_overlay = Control.new()
	_ledger_overlay.name = "LedgerDrawerOverlay"
	_ledger_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ledger_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_ledger_overlay)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 0)
	_ledger_overlay.add_child(hbox)

	var backdrop := Button.new()
	backdrop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	backdrop.focus_mode = Control.FOCUS_NONE
	backdrop.flat = true
	var bg_dim := StyleBoxFlat.new()
	bg_dim.bg_color = Color(0.012, 0.024, 0.047, 0.65)
	backdrop.add_theme_stylebox_override("normal", bg_dim)
	backdrop.add_theme_stylebox_override("hover", bg_dim)
	backdrop.add_theme_stylebox_override("pressed", bg_dim)
	backdrop.pressed.connect(_set_ledger_open.bind(false))
	hbox.add_child(backdrop)

	var drawer := PanelContainer.new()
	drawer.custom_minimum_size = Vector2(540, 0)
	drawer.add_theme_stylebox_override("panel", _make_panel_style(COLOR_DRAWER, COLOR_BORDER, 0, 1, 24, 22))
	hbox.add_child(drawer)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	drawer.add_child(vbox)

	# Drawer Header
	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var hdr_left := VBoxContainer.new()
	hdr_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(hdr_left)

	var kpi_tag := Label.new()
	kpi_tag.text = "ROUTE 33 COMMUTER RECORDS"
	kpi_tag.add_theme_font_size_override("font_size", 10)
	kpi_tag.add_theme_color_override("font_color", COLOR_TEAL)
	hdr_left.add_child(kpi_tag)

	var drawer_title := Label.new()
	drawer_title.text = "OPERATIONS LEDGER"
	drawer_title.add_theme_font_size_override("font_size", 22)
	drawer_title.add_theme_color_override("font_color", Color.WHITE)
	hdr_left.add_child(drawer_title)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(36, 36)
	close_btn.focus_mode = Control.FOCUS_NONE
	_apply_button_styles(close_btn, Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.2), COLOR_BORDER)
	close_btn.pressed.connect(_set_ledger_open.bind(false))
	hdr.add_child(close_btn)

	# Career KPIs 4-column grid
	var kpi_grid := GridContainer.new()
	kpi_grid.columns = 4
	kpi_grid.add_theme_constant_override("h_separation", 8)
	kpi_grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(kpi_grid)

	for item: Dictionary in [
		{"key": "lifetime_kes_earned", "label": "LIFETIME KES", "col": COLOR_EMERALD_TEXT},
		{"key": "best_shift_kes", "label": "BEST SHIFT", "col": COLOR_GOLD},
		{"key": "total_passengers_carried", "label": "PASSENGERS", "col": COLOR_TEXT},
		{"key": "completed_loops", "label": "LOOPS", "col": COLOR_TEXT},
	]:
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD_ALT, Color(1, 1, 1, 0.08), 4, 1, 10, 10))
		kpi_grid.add_child(tile)

		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 4)
		tile.add_child(tv)

		var kl := Label.new()
		kl.text = str(item["label"])
		kl.add_theme_font_size_override("font_size", 10)
		kl.add_theme_color_override("font_color", COLOR_MUTED)
		tv.add_child(kl)

		var kv := Label.new()
		kv.text = "0"
		kv.add_theme_font_size_override("font_size", 17)
		kv.add_theme_color_override("font_color", item["col"])
		tv.add_child(kv)
		_stat_value_labels[item["key"]] = kv

	# Recent Shifts header
	var sec_hdr := HBoxContainer.new()
	vbox.add_child(sec_hdr)
	var sec_l := Label.new()
	sec_l.text = "RECENT SHIFTS"
	sec_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec_l.add_theme_font_size_override("font_size", 11)
	sec_l.add_theme_color_override("font_color", COLOR_TEXT)
	sec_hdr.add_child(sec_l)

	var sec_r := Label.new()
	sec_r.text = "Last 10 · Newest first"
	sec_r.add_theme_font_size_override("font_size", 11)
	sec_r.add_theme_color_override("font_color", COLOR_MUTED)
	sec_hdr.add_child(sec_r)

	var col_hdr := HBoxContainer.new()
	col_hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(col_hdr)
	for h: Dictionary in [
		{"text": "DATE / SHIFT", "ratio": 2.2, "align": HORIZONTAL_ALIGNMENT_LEFT},
		{"text": "FARES", "ratio": 1.0, "align": HORIZONTAL_ALIGNMENT_RIGHT},
		{"text": "FUEL", "ratio": 0.9, "align": HORIZONTAL_ALIGNMENT_RIGHT},
		{"text": "FINES", "ratio": 0.9, "align": HORIZONTAL_ALIGNMENT_RIGHT},
		{"text": "NET KES", "ratio": 1.1, "align": HORIZONTAL_ALIGNMENT_RIGHT},
	]:
		col_hdr.add_child(_make_cell_label(str(h["text"]), float(h["ratio"]), h["align"], COLOR_MUTED, 10))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_ledger_rows = VBoxContainer.new()
	_ledger_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ledger_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_ledger_rows)

	# Reset Footer
	_reset_ledger_btn = Button.new()
	_reset_ledger_btn.name = "ResetLedgerButton"
	_reset_ledger_btn.text = "↺   RESET CAREER LEDGER"
	_reset_ledger_btn.custom_minimum_size = Vector2(0, 40)
	_reset_ledger_btn.focus_mode = Control.FOCUS_NONE
	_reset_ledger_btn.add_theme_font_size_override("font_size", 12)
	_apply_button_styles(_reset_ledger_btn, Color(1, 1, 1, 0.03), Color(0.95, 0.25, 0.35, 0.14), Color(0.95, 0.25, 0.35, 0.22), COLOR_BORDER)
	_reset_ledger_btn.pressed.connect(_on_request_reset_pressed)
	vbox.add_child(_reset_ledger_btn)

	_confirm_reset_row = HBoxContainer.new()
	_confirm_reset_row.visible = false
	_confirm_reset_row.add_theme_constant_override("separation", 8)
	vbox.add_child(_confirm_reset_row)

	var confirm_btn := Button.new()
	confirm_btn.name = "ConfirmResetButton"
	confirm_btn.text = "CONFIRM CLEAR HISTORY"
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_btn.custom_minimum_size = Vector2(0, 40)
	confirm_btn.focus_mode = Control.FOCUS_NONE
	confirm_btn.add_theme_font_size_override("font_size", 12)
	_apply_button_styles(confirm_btn, Color(0.88, 0.11, 0.28), Color(0.95, 0.22, 0.36), Color(0.70, 0.08, 0.22), Color(0.98, 0.44, 0.52))
	confirm_btn.pressed.connect(_on_confirm_reset_pressed)
	_confirm_reset_row.add_child(confirm_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "CANCEL"
	cancel_btn.custom_minimum_size = Vector2(96, 40)
	cancel_btn.focus_mode = Control.FOCUS_NONE
	cancel_btn.add_theme_font_size_override("font_size", 12)
	_apply_button_styles(cancel_btn, Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.18), COLOR_BORDER)
	cancel_btn.pressed.connect(_on_cancel_reset_pressed)
	_confirm_reset_row.add_child(cancel_btn)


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
		if save_mgr.has_method("get_recent_shifts"):
			var raw_shifts = save_mgr.call("get_recent_shifts")
			if typeof(raw_shifts) == TYPE_ARRAY:
				recent_shifts = raw_shifts

	var life_kes := int(stats["lifetime_kes_earned"])
	var best_kes := int(stats["best_shift_kes"])
	var pax := int(stats["total_passengers_carried"])
	var loops := int(stats["completed_loops"])

	if _top_ledger_btn != null:
		_top_ledger_btn.text = "LEDGER   KES %s" % _format_int(life_kes)
	if _summary_kpi_label != null:
		_summary_kpi_label.text = "KES %s  ·  %s Pax  ·  %s Loops" % [_format_int(life_kes), _format_int(pax), _format_int(loops)]

	if _stat_value_labels.has("lifetime_kes_earned"):
		_stat_value_labels["lifetime_kes_earned"].text = _format_int(life_kes)
	if _stat_value_labels.has("best_shift_kes"):
		_stat_value_labels["best_shift_kes"].text = _format_int(best_kes)
	if _stat_value_labels.has("total_passengers_carried"):
		_stat_value_labels["total_passengers_carried"].text = _format_int(pax)
	if _stat_value_labels.has("completed_loops"):
		_stat_value_labels["completed_loops"].text = _format_int(loops)

	_populate_ledger(recent_shifts)


func _populate_ledger(shifts: Array) -> void:
	for child in _ledger_rows.get_children():
		child.queue_free()

	if shifts.is_empty():
		var empty_panel := PanelContainer.new()
		empty_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_CARD_ALT, COLOR_BORDER, 4, 1, 16, 26))
		_ledger_rows.add_child(empty_panel)

		var empty_lbl := Label.new()
		empty_lbl.name = "EmptyLedgerLabel"
		empty_lbl.text = "No shifts recorded yet.\nComplete a run and end shift to log your earnings here."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		empty_panel.add_child(empty_lbl)
		return

	var max_count: int = mini(shifts.size(), 10)
	for i in range(max_count):
		var entry = shifts[i]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var shift: Dictionary = entry
		var row_bg := COLOR_CARD_ALT if i % 2 == 0 else Color(0.035, 0.055, 0.098, 0.95)
		var row_panel := PanelContainer.new()
		row_panel.name = "ShiftRow_%d" % i
		row_panel.add_theme_stylebox_override("panel", _make_panel_style(row_bg, Color(1, 1, 1, 0.06), 4, 1, 10, 8))
		_ledger_rows.add_child(row_panel)

		var cols := HBoxContainer.new()
		cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_theme_constant_override("separation", 8)
		row_panel.add_child(cols)

		var date_str := str(shift.get("date", "--"))
		var time_str := str(shift.get("shift_time", "daylight")).capitalize()
		var gross := int(shift.get("gross_fares", 0))
		var fuel := int(shift.get("fuel_spent", 0))
		var fines := int(shift.get("ntsa_fines", 0))
		var net := int(shift.get("net_kes", gross - fuel - fines))
		var net_color := COLOR_EMERALD_TEXT if net >= 0 else COLOR_ROSE

		cols.add_child(_make_cell_label("%s  %s" % [date_str, time_str], 2.2, HORIZONTAL_ALIGNMENT_LEFT, COLOR_TEXT, 12))
		cols.add_child(_make_cell_label(_format_int(gross), 1.0, HORIZONTAL_ALIGNMENT_RIGHT, COLOR_TEXT, 12))
		cols.add_child(_make_cell_label(_format_int(fuel), 0.9, HORIZONTAL_ALIGNMENT_RIGHT, COLOR_MUTED, 12))
		cols.add_child(_make_cell_label(_format_int(fines), 0.9, HORIZONTAL_ALIGNMENT_RIGHT, COLOR_ROSE if fines > 0 else COLOR_MUTED, 12))
		cols.add_child(_make_cell_label(_format_int(net), 1.1, HORIZONTAL_ALIGNMENT_RIGHT, net_color, 12))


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
		if save_mgr.has_method("set_selected_shift_time"):
			save_mgr.call("set_selected_shift_time", _selected_shift_time)
		else:
			save_mgr.set("selected_shift_time", _selected_shift_time)
	if _world_preview != null and is_instance_valid(_world_preview) and _world_preview.has_method("set_shift_time"):
		_world_preview.call("set_shift_time", _selected_shift_time)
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
			_apply_button_styles(btn, Color(0.08, 0.32, 0.29, 0.90), Color(0.10, 0.40, 0.36, 0.95), Color(0.06, 0.25, 0.22, 0.95), COLOR_TEAL_SOLID)
			btn.add_theme_color_override("font_color", Color.WHITE)
		else:
			_apply_button_styles(btn, COLOR_PANEL, Color(0.05, 0.08, 0.14, 0.90), COLOR_PANEL, COLOR_BORDER)
			btn.add_theme_color_override("font_color", COLOR_MUTED)


func _update_shift_selector_ui() -> void:
	for opt in SHIFT_OPTIONS:
		var opt_id: String = opt["id"]
		var btn: Button = _shift_buttons.get(opt_id)
		var bar: ColorRect = _shift_indicators.get(opt_id)
		var selected := (opt_id == _selected_shift_time)
		if bar != null:
			bar.color = COLOR_TEAL_SOLID if selected else Color(1, 1, 1, 0.0)
		if btn != null:
			if selected:
				_apply_button_styles(btn, Color(0.078, 0.36, 0.33, 0.85), Color(0.10, 0.44, 0.40, 0.92), Color(0.06, 0.28, 0.26, 0.95), COLOR_TEAL_SOLID)
				btn.add_theme_color_override("font_color", Color.WHITE)
				if _shift_desc_label != null:
					_shift_desc_label.text = str(opt["desc"])
			else:
				_apply_button_styles(btn, COLOR_PANEL, Color(0.05, 0.09, 0.16, 0.88), COLOR_PANEL, COLOR_BORDER)
				btn.add_theme_color_override("font_color", COLOR_MUTED)


func _on_toggle_ledger_pressed() -> void:
	_set_ledger_open(not _ledger_open)


func _set_ledger_open(open_state: bool) -> void:
	_ledger_open = open_state
	_confirm_reset = false
	if _ledger_overlay != null:
		_ledger_overlay.visible = open_state
	if _reset_ledger_btn != null:
		_reset_ledger_btn.visible = true
	if _confirm_reset_row != null:
		_confirm_reset_row.visible = false
	if open_state:
		_refresh_stats_and_ledger()


func _on_request_reset_pressed() -> void:
	_confirm_reset = true
	if _reset_ledger_btn != null:
		_reset_ledger_btn.visible = false
	if _confirm_reset_row != null:
		_confirm_reset_row.visible = true


func _on_cancel_reset_pressed() -> void:
	_confirm_reset = false
	if _reset_ledger_btn != null:
		_reset_ledger_btn.visible = true
	if _confirm_reset_row != null:
		_confirm_reset_row.visible = false


func _on_confirm_reset_pressed() -> void:
	var save_mgr := _get_save_manager()
	if save_mgr != null and save_mgr.has_method("reset_ledger"):
		save_mgr.call("reset_ledger")
	_on_cancel_reset_pressed()
	_refresh_stats_and_ledger()


func _on_start_shift_pressed() -> void:
	var save_mgr := _get_save_manager()
	if save_mgr != null:
		save_mgr.set("selected_shift_time", _selected_shift_time)
	if ResourceLoader.exists(WORLD_SCENE_PATH):
		if _world_preview != null and is_instance_valid(_world_preview):
			_world_preview.queue_free()
			_world_preview = null
		get_tree().change_scene_to_file(WORLD_SCENE_PATH)
	else:
		if _status_label != null:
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


func _make_panel_style(bg: Color, border: Color, radius: int = 4, border_width: int = 1, pad_h: int = 12, pad_v: int = 10) -> StyleBoxFlat:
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
	btn.add_theme_stylebox_override("normal", _make_panel_style(normal_col, border_col, 4, 1, 10, 6))
	btn.add_theme_stylebox_override("hover", _make_panel_style(hover_col, border_col, 4, 1, 10, 6))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(pressed_col, border_col, 4, 2, 10, 6))
	btn.add_theme_stylebox_override("focus", _make_panel_style(hover_col, border_col, 4, 1, 10, 6))
	btn.add_theme_color_override("font_color", COLOR_TEXT)
	btn.add_theme_color_override("font_hover_color", COLOR_TEXT)
	btn.add_theme_color_override("font_pressed_color", COLOR_TEXT)
