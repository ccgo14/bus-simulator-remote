extends CanvasLayer

const FINE_ALERT_DURATION := 4.2
const TOAST_DURATION := 3.2
const LOW_FUEL_THRESHOLD := 20.0

class MiniMapControl extends Control:
	var road_polyline: PackedVector2Array = PackedVector2Array()
	var map_bounds: Rect2 = Rect2()
	var bus_pos: Vector3 = Vector3.ZERO
	var bus_fwd: Vector2 = Vector2(0.0, 1.0)
	var has_bus: bool = false
	var stage_pos: Vector3 = Vector3.ZERO
	var has_stage: bool = false
	var traffic_positions: Array = []
	var pulse_phase: float = 0.0
	var has_route: bool = false

	func _to_map(wx: float, wz: float, rect_size: Vector2) -> Vector2:
		var pad := 14.0
		if map_bounds.size.x <= 0.001 or map_bounds.size.y <= 0.001:
			return rect_size * 0.5
		var usable_w := maxf(1.0, rect_size.x - pad * 2.0)
		var usable_h := maxf(1.0, rect_size.y - pad * 2.0)
		var scale := minf(usable_w / map_bounds.size.x, usable_h / map_bounds.size.y)
		var content_w := map_bounds.size.x * scale
		var content_h := map_bounds.size.y * scale
		var offset_x := (rect_size.x - content_w) * 0.5 - map_bounds.position.x * scale
		var offset_y := (rect_size.y - content_h) * 0.5 - map_bounds.position.y * scale
		return Vector2(wx * scale + offset_x, wz * scale + offset_y)

	func _draw() -> void:
		var s := size
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.05, 0.07, 0.10, 0.94), true)

		# Subtle reference grid
		var grid_col := Color(0.14, 0.19, 0.25, 0.45)
		var step := 32.0
		var gx := step
		while gx < s.x:
			draw_line(Vector2(gx, 0.0), Vector2(gx, s.y), grid_col, 1.0)
			gx += step
		var gy := step
		while gy < s.y:
			draw_line(Vector2(0.0, gy), Vector2(s.x, gy), grid_col, 1.0)
			gy += step

		if not has_route or road_polyline.size() < 2:
			draw_rect(Rect2(Vector2.ZERO, s), Color(0.25, 0.32, 0.40, 0.7), false, 1.0)
			return

		var pts := PackedVector2Array()
		pts.resize(road_polyline.size())
		for i in range(road_polyline.size()):
			var p := road_polyline[i]
			pts[i] = _to_map(p.x, p.y, s)

		draw_polyline(pts, Color(0.20, 0.25, 0.31, 1.0), 8.0, true)
		draw_polyline(pts, Color(0.54, 0.60, 0.68, 1.0), 3.5, true)

		# AI traffic dots
		for pos in traffic_positions:
			if pos is Vector3:
				var tp := _to_map(pos.x, pos.z, s)
				draw_circle(tp, 3.2, Color(1.0, 0.80, 0.22, 0.95))

		# Active stage beacon
		if has_stage:
			var sp := _to_map(stage_pos.x, stage_pos.z, s)
			var ring_r := 7.5 + 3.0 * sin(pulse_phase * 4.5)
			draw_arc(sp, ring_r, 0.0, TAU, 24, Color(0.16, 0.90, 0.98, 0.72), 2.0, true)
			draw_circle(sp, 4.2, Color(0.22, 0.96, 1.0, 1.0))

		# Player bus directional arrow
		if has_bus:
			var bp := _to_map(bus_pos.x, bus_pos.z, s)
			var fwd := bus_fwd
			if fwd.length_squared() < 0.0001:
				fwd = Vector2(0.0, 1.0)
			else:
				fwd = fwd.normalized()
			var right := Vector2(-fwd.y, fwd.x)
			var arrow := PackedVector2Array([
				bp + fwd * 8.5,
				bp - fwd * 5.5 + right * 5.2,
				bp - fwd * 2.2,
				bp - fwd * 5.5 - right * 5.2
			])
			draw_colored_polygon(arrow, Color(0.18, 0.92, 0.44, 1.0))
			var outline := PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]])
			draw_polyline(outline, Color(1.0, 1.0, 1.0, 0.92), 1.4, true)

		draw_rect(Rect2(Vector2.ZERO, s), Color(0.25, 0.34, 0.44, 0.85), false, 1.0)


var _root_ui: Control
var _minimap: MiniMapControl
var _stage_label: Label
var _stage_dist_label: Label
var _fine_banner: PanelContainer
var _fine_label: Label
var _toast_banner: PanelContainer
var _toast_label: Label
var _toast_style: StyleBoxFlat

var _balance_panel: PanelContainer
var _balance_label: Label
var _breakdown_label: Label
var _stats_label: Label
var _touch_toggle_btn: Button
var _pause_btn: Button

var _speed_label: Label
var _speed_limit_panel: PanelContainer
var _speed_limit_label: Label
var _gear_panel: PanelContainer
var _gear_label: Label
var _fuel_bar: ProgressBar
var _fuel_fill_style: StyleBoxFlat
var _fuel_label: Label
var _low_fuel_label: Label
var _doors_pill: PanelContainer
var _doors_label: Label
var _handbrake_pill: PanelContainer
var _handbrake_label: Label
var _passengers_label: Label

var _touch_overlay: Control
var _pause_overlay: Control
var _pause_summary_label: Label
var _master_vol_slider: HSlider
var _master_vol_val_label: Label
var _engine_vol_slider: HSlider
var _engine_vol_val_label: Label

var _connected_route: Node = null
var _fine_timer: float = 0.0
var _toast_timer: float = 0.0
var _pulse_time: float = 0.0
var _active_touch_actions: Dictionary = {}


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build_ui()
	var touch_available := DisplayServer.is_touchscreen_available()
	_set_touch_ui_visible(touch_available)
	_pause_overlay.visible = false
	_fine_banner.visible = false
	_toast_banner.visible = false


func _exit_tree() -> void:
	_release_all_touch_actions()


func _unhandled_input(event: InputEvent) -> void:
	var pressed_pause := false
	if InputMap.has_action("pause_game") and event.is_action_pressed("pause_game"):
		pressed_pause = true
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		pressed_pause = true

	if pressed_pause:
		_toggle_pause()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_pulse_time += delta

	var tree := get_tree()
	if tree == null:
		return

	var bus: Variant = tree.get_first_node_in_group("player_bus")
	var route: Variant = tree.get_first_node_in_group("route_manager")
	var traffic_mgr: Variant = tree.get_first_node_in_group("traffic_manager")

	if route != _connected_route:
		_connect_route_signals(route)

	_update_telemetry(bus, route)
	_update_minimap(bus, route, traffic_mgr)
	_update_banners(delta)


func _connect_route_signals(route: Variant) -> void:
	_connected_route = route
	if route == null:
		return
	if route.has_signal("fine_issued") and not route.is_connected("fine_issued", _on_fine_issued):
		route.connect("fine_issued", _on_fine_issued)
	if route.has_signal("fare_collected") and not route.is_connected("fare_collected", _on_fare_collected):
		route.connect("fare_collected", _on_fare_collected)
	if route.has_signal("stage_changed") and not route.is_connected("stage_changed", _on_stage_changed):
		route.connect("stage_changed", _on_stage_changed)
	if route.has_signal("status_message") and not route.is_connected("status_message", _on_status_message):
		route.connect("status_message", _on_status_message)


func _update_telemetry(bus: Variant, route: Variant) -> void:
	var speed_limit := 50
	if route != null:
		speed_limit = int(route.speed_limit_kmh)

	# Bus telemetry
	var speed_kmh := 0.0
	var gear := "N"
	var fuel := 100.0
	var doors_open := false
	var handbrake_on := false
	var pax := 0
	var max_pax := 40

	if bus != null:
		speed_kmh = float(bus.speed_kmh)
		gear = str(bus.gear)
		fuel = clampf(float(bus.fuel_percent), 0.0, 100.0)
		doors_open = bool(bus.doors_open)
		handbrake_on = bool(bus.handbrake_on)
		pax = int(bus.passengers_onboard)
		max_pax = maxi(1, int(bus.max_passengers))

	var speeding := speed_kmh > float(speed_limit)
	_speed_label.text = "%d" % roundi(speed_kmh)
	_speed_limit_label.text = "LIMIT %d km/h" % speed_limit
	if speeding:
		_speed_label.add_theme_color_override("font_color", Color(1.0, 0.28, 0.28))
		var limit_style := _speed_limit_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if limit_style != null:
			limit_style.bg_color = Color(0.72, 0.10, 0.12, 0.95)
			limit_style.border_color = Color(1.0, 0.35, 0.35, 1.0)
	else:
		_speed_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
		var limit_style := _speed_limit_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if limit_style != null:
			limit_style.bg_color = Color(0.12, 0.16, 0.22, 0.92)
			limit_style.border_color = Color(0.35, 0.42, 0.52, 0.9)

	_gear_label.text = gear
	var gear_style := _gear_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if gear_style != null:
		match gear:
			"D":
				gear_style.border_color = Color(0.20, 0.85, 0.45)
				_gear_label.add_theme_color_override("font_color", Color(0.28, 0.95, 0.52))
			"R":
				gear_style.border_color = Color(0.95, 0.42, 0.22)
				_gear_label.add_theme_color_override("font_color", Color(1.0, 0.48, 0.28))
			_:
				gear_style.border_color = Color(0.95, 0.78, 0.22)
				_gear_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.28))

	_fuel_bar.value = fuel
	_fuel_label.text = "FUEL %d%%" % roundi(fuel)
	var low_fuel := fuel <= LOW_FUEL_THRESHOLD
	_low_fuel_label.visible = low_fuel
	if low_fuel:
		var flash := 0.55 + 0.45 * sin(_pulse_time * 7.0)
		_low_fuel_label.modulate = Color(1.0, 0.35, 0.30, flash)
		_fuel_fill_style.bg_color = Color(0.92, 0.22, 0.20)
	else:
		_fuel_fill_style.bg_color = Color(0.18, 0.76, 0.42)

	_doors_label.text = "DOORS: OPEN" if doors_open else "DOORS: CLOSED"
	var doors_style := _doors_pill.get_theme_stylebox("panel") as StyleBoxFlat
	if doors_style != null:
		doors_style.bg_color = Color(0.12, 0.42, 0.25, 0.92) if doors_open else Color(0.13, 0.16, 0.22, 0.88)
		doors_style.border_color = Color(0.28, 0.88, 0.50) if doors_open else Color(0.32, 0.38, 0.46)

	_handbrake_label.text = "HANDBRAKE: ENGAGED" if handbrake_on else "HANDBRAKE: OFF"
	var hb_style := _handbrake_pill.get_theme_stylebox("panel") as StyleBoxFlat
	if hb_style != null:
		hb_style.bg_color = Color(0.55, 0.20, 0.12, 0.92) if handbrake_on else Color(0.13, 0.16, 0.22, 0.88)
		hb_style.border_color = Color(0.98, 0.48, 0.26) if handbrake_on else Color(0.32, 0.38, 0.46)

	_passengers_label.text = "PAX: %d/%d" % [pax, max_pax]

	# Route telemetry
	if route != null:
		var stage_name := str(route.get_active_stage_name())
		var dist := float(route.get_active_stage_distance())
		_stage_label.text = "NEXT STAGE: %s" % stage_name.to_upper()
		_stage_dist_label.text = "%d m" % roundi(dist)

		var net := int(route.get_net_kes())
		var gross := int(route.gross_fares)
		var fuel_cost := int(route.fuel_spent)
		var fines := int(route.fines)
		var carried := int(route.total_passengers_carried)
		var loops := int(route.completed_loops)

		_balance_label.text = "NET: KES %d" % net
		if net >= 0:
			_balance_label.add_theme_color_override("font_color", Color(0.32, 0.95, 0.55))
		else:
			_balance_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.36))

		_breakdown_label.text = "Fares +%d  |  Fuel -%d  |  Fines -%d" % [gross, fuel_cost, fines]
		_stats_label.text = "Onboard: %d/%d  |  Carried: %d  |  Loops: %d" % [pax, max_pax, carried, loops]
		_balance_panel.tooltip_text = (
			"Shift Financial Breakdown\n"
			+ "Gross Fares: KES %d\n" % gross
			+ "Fuel Spent: KES %d\n" % fuel_cost
			+ "NTSA Fines: KES %d\n" % fines
			+ "Net Shift Balance: KES %d" % net
		)
	else:
		_stage_label.text = "STAGE: STANDALONE MODE"
		_stage_dist_label.text = "-- m"
		_balance_label.text = "NET: KES 0"
		_balance_label.add_theme_color_override("font_color", Color(0.75, 0.82, 0.90))
		_breakdown_label.text = "Fares +0  |  Fuel -0  |  Fines -0"
		_stats_label.text = "Onboard: %d/%d  |  Carried: 0  |  Loops: 0" % [pax, max_pax]


func _update_minimap(bus: Variant, route: Variant, traffic_mgr: Variant) -> void:
	_minimap.pulse_phase = _pulse_time

	if route != null:
		_minimap.has_route = true
		_minimap.road_polyline = route.get_road_polyline()
		_minimap.map_bounds = route.get_map_bounds()
		_minimap.stage_pos = route.get_active_stage_position()
		_minimap.has_stage = true
	else:
		_minimap.has_route = false
		_minimap.road_polyline = PackedVector2Array()
		_minimap.has_stage = false

	if bus != null and bus is Node3D:
		_minimap.has_bus = true
		_minimap.bus_pos = bus.global_position
		var fwd3: Vector3 = bus.global_transform.basis.z
		_minimap.bus_fwd = Vector2(fwd3.x, fwd3.z)
	else:
		_minimap.has_bus = false

	if traffic_mgr != null and traffic_mgr.has_method("get_car_positions"):
		_minimap.traffic_positions = traffic_mgr.get_car_positions()
	else:
		_minimap.traffic_positions = []

	_minimap.queue_redraw()


func _update_banners(delta: float) -> void:
	if _fine_timer > 0.0:
		_fine_timer = maxf(0.0, _fine_timer - delta)
		if _fine_timer <= 0.0:
			_fine_banner.visible = false
		else:
			var pulse := 0.72 + 0.28 * sin(_pulse_time * 12.0)
			var fade := minf(1.0, _fine_timer * 2.0)
			_fine_banner.modulate = Color(1.0, pulse, pulse, fade)

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			_toast_banner.visible = false
		else:
			var fade := minf(1.0, _toast_timer * 2.0)
			_toast_banner.modulate = Color(1.0, 1.0, 1.0, fade)


func _on_fine_issued(reason: String, amount: int) -> void:
	_fine_label.text = "NTSA FINE: -KES %d  —  %s" % [amount, reason]
	_fine_timer = FINE_ALERT_DURATION
	_fine_banner.visible = true
	_fine_banner.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _on_fare_collected(amount: int, passengers: int) -> void:
	_show_toast("+KES %d  (%d passengers)" % [amount, passengers], Color(0.10, 0.45, 0.24, 0.95), Color(0.28, 0.92, 0.50))


func _on_stage_changed(_index: int, stage_name: String) -> void:
	_show_toast("Next Stage: %s" % stage_name, Color(0.09, 0.26, 0.40, 0.95), Color(0.28, 0.78, 0.98))


func _on_status_message(text: String) -> void:
	_show_toast(text, Color(0.14, 0.18, 0.25, 0.95), Color(0.65, 0.75, 0.88))


func _show_toast(text: String, bg: Color, border: Color) -> void:
	_toast_label.text = text
	_toast_style.bg_color = bg
	_toast_style.border_color = border
	_toast_timer = TOAST_DURATION
	_toast_banner.visible = true
	_toast_banner.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _toggle_pause() -> void:
	var tree := get_tree()
	if tree == null:
		return
	_set_paused(not tree.paused)


func _set_paused(paused: bool) -> void:
	var tree := get_tree()
	if tree == null:
		return
	tree.paused = paused
	_pause_overlay.visible = paused
	if paused:
		_release_all_touch_actions()
		_refresh_pause_summary()
		_refresh_audio_sliders()


func _refresh_audio_sliders() -> void:
	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr == null:
		return
	if _master_vol_slider != null and save_mgr.has_method("get_master_volume"):
		var mv := float(save_mgr.call("get_master_volume"))
		_master_vol_slider.set_value_no_signal(mv)
		if _master_vol_val_label != null:
			_master_vol_val_label.text = "%d%%" % int(round(mv * 100.0))
	if _engine_vol_slider != null and save_mgr.has_method("get_engine_volume"):
		var ev := float(save_mgr.call("get_engine_volume"))
		_engine_vol_slider.set_value_no_signal(ev)
		if _engine_vol_val_label != null:
			_engine_vol_val_label.text = "%d%%" % int(round(ev * 100.0))


func _on_master_volume_changed(val: float) -> void:
	if _master_vol_val_label != null:
		_master_vol_val_label.text = "%d%%" % int(round(val * 100.0))
	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr != null and save_mgr.has_method("set_master_volume"):
		save_mgr.call("set_master_volume", val)


func _on_engine_volume_changed(val: float) -> void:
	if _engine_vol_val_label != null:
		_engine_vol_val_label.text = "%d%%" % int(round(val * 100.0))
	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr != null and save_mgr.has_method("set_engine_volume"):
		save_mgr.call("set_engine_volume", val)


func _refresh_pause_summary() -> void:
	var tree := get_tree()
	var route: Variant = tree.get_first_node_in_group("route_manager") if tree != null else null
	if route != null:
		_pause_summary_label.text = (
			"Active Stage: %s\n" % str(route.get_active_stage_name())
			+ "Gross Fares: KES %d   |   Fuel: KES %d   |   Fines: KES %d\n" % [
				int(route.gross_fares), int(route.fuel_spent), int(route.fines)
			]
			+ "Net Shift Balance: KES %d   |   Carried: %d   |   Loops: %d" % [
				int(route.get_net_kes()), int(route.total_passengers_carried), int(route.completed_loops)
			]
		)
	else:
		_pause_summary_label.text = "Running HUD in standalone preview mode."


func _on_resume_pressed() -> void:
	_set_paused(false)


func _on_end_shift_pressed() -> void:
	_release_all_touch_actions()
	var tree := get_tree()
	if tree == null:
		return
	var route: Variant = tree.get_first_node_in_group("route_manager")
	if route != null and route.has_method("end_shift"):
		route.end_shift()
	tree.paused = false
	_pause_overlay.visible = false
	tree.change_scene_to_file("res://scenes/main_menu.tscn")


func _on_restart_shift_pressed() -> void:
	_release_all_touch_actions()
	var tree := get_tree()
	if tree == null:
		return
	var route: Variant = tree.get_first_node_in_group("route_manager")
	tree.paused = false
	_pause_overlay.visible = false
	if route != null and route.has_method("restart_shift"):
		route.restart_shift()
	else:
		tree.reload_current_scene()


func _on_touch_toggle_toggled(toggled_on: bool) -> void:
	_set_touch_ui_visible(toggled_on)


func _set_touch_ui_visible(show_touch: bool) -> void:
	_touch_overlay.visible = show_touch
	if _touch_toggle_btn.button_pressed != show_touch:
		_touch_toggle_btn.set_pressed_no_signal(show_touch)
	if not show_touch:
		_release_all_touch_actions()


func _on_touch_action_down(action_name: String) -> void:
	if get_tree() != null and get_tree().paused:
		return
	_active_touch_actions[action_name] = true
	if InputMap.has_action(action_name):
		Input.action_press(action_name)


func _on_touch_action_up(action_name: String) -> void:
	_active_touch_actions.erase(action_name)
	if InputMap.has_action(action_name):
		Input.action_release(action_name)


func _release_all_touch_actions() -> void:
	for action_name in _active_touch_actions.keys():
		if InputMap.has_action(action_name):
			Input.action_release(action_name)
	_active_touch_actions.clear()


func _make_box(bg: Color, border: Color, radius: int = 8, border_w: int = 2, pad_h: int = 10, pad_v: int = 8) -> StyleBoxFlat:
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


func _style_button(btn: Button, bg: Color, hover_bg: Color, border: Color, font_size: int = 15) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	btn.add_theme_stylebox_override("normal", _make_box(bg, border, 8, 2, 12, 8))
	btn.add_theme_stylebox_override("hover", _make_box(hover_bg, border.lightened(0.2), 8, 2, 12, 8))
	btn.add_theme_stylebox_override("pressed", _make_box(bg.darkened(0.25), Color.WHITE, 8, 2, 12, 8))


func _make_touch_button(caption: String, action_name: String, min_size: Vector2, bg: Color, border: Color) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.custom_minimum_size = min_size
	_style_button(btn, bg, bg.lightened(0.12), border, 14)
	btn.button_down.connect(_on_touch_action_down.bind(action_name))
	btn.button_up.connect(_on_touch_action_up.bind(action_name))
	return btn


func _build_ui() -> void:
	_root_ui = Control.new()
	_root_ui.name = "RootUI"
	_root_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_ui)

	_build_minimap_panel()
	_build_top_center_banners()
	_build_top_right_balance()
	_build_telemetry_cluster()
	_build_touch_overlay()
	_build_pause_overlay()


func _build_minimap_panel() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(214, 236)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _make_box(Color(0.06, 0.08, 0.12, 0.88), Color(0.18, 0.58, 0.34, 0.9), 10, 2, 8, 8))
	_root_ui.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var header := Label.new()
	header.text = "ROUTE 33 MINI-MAP"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(0.84, 0.92, 0.88))
	vbox.add_child(header)

	_minimap = MiniMapControl.new()
	_minimap.custom_minimum_size = Vector2(194, 184)
	_minimap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_minimap)

	var legend := Label.new()
	legend.text = "▲ Bus   ● Stage   ● Traffic"
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.add_theme_font_size_override("font_size", 11)
	legend.add_theme_color_override("font_color", Color(0.68, 0.76, 0.84))
	vbox.add_child(legend)


func _build_top_center_banners() -> void:
	var stack := VBoxContainer.new()
	stack.anchor_left = 0.5
	stack.anchor_right = 0.5
	stack.offset_left = -245
	stack.offset_right = 245
	stack.offset_top = 16
	stack.offset_bottom = 200
	stack.add_theme_constant_override("separation", 8)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ui.add_child(stack)

	var stage_panel := PanelContainer.new()
	stage_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_panel.add_theme_stylebox_override("panel", _make_box(Color(0.07, 0.09, 0.13, 0.90), Color(0.24, 0.68, 0.92, 0.9), 10, 2, 14, 9))
	stack.add_child(stage_panel)

	var stage_hbox := HBoxContainer.new()
	stage_hbox.add_theme_constant_override("separation", 12)
	stage_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_panel.add_child(stage_hbox)

	_stage_label = Label.new()
	_stage_label.text = "NEXT STAGE: --"
	_stage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_label.add_theme_font_size_override("font_size", 15)
	_stage_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	stage_hbox.add_child(_stage_label)

	_stage_dist_label = Label.new()
	_stage_dist_label.text = "-- m"
	_stage_dist_label.add_theme_font_size_override("font_size", 16)
	_stage_dist_label.add_theme_color_override("font_color", Color(0.32, 0.92, 1.0))
	stage_hbox.add_child(_stage_dist_label)

	_fine_banner = PanelContainer.new()
	_fine_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fine_banner.add_theme_stylebox_override("panel", _make_box(Color(0.68, 0.08, 0.10, 0.96), Color(1.0, 0.45, 0.45, 1.0), 10, 2, 14, 10))
	stack.add_child(_fine_banner)

	_fine_label = Label.new()
	_fine_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fine_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fine_label.add_theme_font_size_override("font_size", 16)
	_fine_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.96))
	_fine_banner.add_child(_fine_label)

	_toast_banner = PanelContainer.new()
	_toast_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_style = _make_box(Color(0.12, 0.22, 0.34, 0.94), Color(0.35, 0.78, 0.98, 1.0), 8, 2, 14, 8)
	_toast_banner.add_theme_stylebox_override("panel", _toast_style)
	stack.add_child(_toast_banner)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	_toast_banner.add_child(_toast_label)


func _build_top_right_balance() -> void:
	var vbox := VBoxContainer.new()
	vbox.anchor_left = 1.0
	vbox.anchor_right = 1.0
	vbox.offset_left = -336
	vbox.offset_right = -16
	vbox.offset_top = 16
	vbox.offset_bottom = 170
	vbox.add_theme_constant_override("separation", 8)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ui.add_child(vbox)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 8)
	vbox.add_child(btn_row)

	_touch_toggle_btn = Button.new()
	_touch_toggle_btn.text = "TOUCH UI"
	_touch_toggle_btn.toggle_mode = true
	_style_button(_touch_toggle_btn, Color(0.14, 0.18, 0.25, 0.92), Color(0.20, 0.26, 0.36, 0.95), Color(0.38, 0.50, 0.65), 13)
	_touch_toggle_btn.toggled.connect(_on_touch_toggle_toggled)
	btn_row.add_child(_touch_toggle_btn)

	_pause_btn = Button.new()
	_pause_btn.text = "PAUSE"
	_style_button(_pause_btn, Color(0.20, 0.14, 0.14, 0.94), Color(0.34, 0.18, 0.18, 0.96), Color(0.86, 0.30, 0.28), 13)
	_pause_btn.pressed.connect(_toggle_pause)
	btn_row.add_child(_pause_btn)

	_balance_panel = PanelContainer.new()
	_balance_panel.add_theme_stylebox_override("panel", _make_box(Color(0.06, 0.08, 0.12, 0.90), Color(0.75, 0.18, 0.18, 0.9), 10, 2, 12, 9))
	vbox.add_child(_balance_panel)

	var bal_vbox := VBoxContainer.new()
	bal_vbox.add_theme_constant_override("separation", 3)
	_balance_panel.add_child(bal_vbox)

	_balance_label = Label.new()
	_balance_label.text = "NET: KES 0"
	_balance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_balance_label.add_theme_font_size_override("font_size", 20)
	bal_vbox.add_child(_balance_label)

	_breakdown_label = Label.new()
	_breakdown_label.text = "Fares +0  |  Fuel -0  |  Fines -0"
	_breakdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_breakdown_label.add_theme_font_size_override("font_size", 12)
	_breakdown_label.add_theme_color_override("font_color", Color(0.78, 0.84, 0.90))
	bal_vbox.add_child(_breakdown_label)

	_stats_label = Label.new()
	_stats_label.text = "Onboard: 0/40  |  Carried: 0  |  Loops: 0"
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stats_label.add_theme_font_size_override("font_size", 12)
	_stats_label.add_theme_color_override("font_color", Color(0.68, 0.80, 0.88))
	bal_vbox.add_child(_stats_label)


func _build_telemetry_cluster() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -245
	panel.offset_right = 245
	panel.offset_top = -132
	panel.offset_bottom = -16
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _make_box(Color(0.06, 0.08, 0.12, 0.92), Color(0.25, 0.34, 0.45, 0.95), 12, 2, 14, 10))
	_root_ui.add_child(panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 8)
	main_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(main_vbox)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 14)
	top_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(top_hbox)

	# Speed + Limit
	var speed_box := HBoxContainer.new()
	speed_box.add_theme_constant_override("separation", 6)
	top_hbox.add_child(speed_box)

	_speed_label = Label.new()
	_speed_label.text = "0"
	_speed_label.custom_minimum_size = Vector2(56, 0)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_size_override("font_size", 34)
	_speed_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	speed_box.add_child(_speed_label)

	var unit_vbox := VBoxContainer.new()
	unit_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	speed_box.add_child(unit_vbox)

	var kmh_lbl := Label.new()
	kmh_lbl.text = "km/h"
	kmh_lbl.add_theme_font_size_override("font_size", 12)
	kmh_lbl.add_theme_color_override("font_color", Color(0.72, 0.80, 0.88))
	unit_vbox.add_child(kmh_lbl)

	_speed_limit_panel = PanelContainer.new()
	_speed_limit_panel.add_theme_stylebox_override("panel", _make_box(Color(0.12, 0.16, 0.22, 0.92), Color(0.35, 0.42, 0.52, 0.9), 6, 1, 6, 2))
	unit_vbox.add_child(_speed_limit_panel)

	_speed_limit_label = Label.new()
	_speed_limit_label.text = "LIMIT 50 km/h"
	_speed_limit_label.add_theme_font_size_override("font_size", 11)
	_speed_limit_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.98))
	_speed_limit_panel.add_child(_speed_limit_label)

	# Gear
	_gear_panel = PanelContainer.new()
	_gear_panel.custom_minimum_size = Vector2(48, 48)
	_gear_panel.add_theme_stylebox_override("panel", _make_box(Color(0.09, 0.12, 0.17, 0.96), Color(0.95, 0.78, 0.22), 8, 2, 6, 4))
	top_hbox.add_child(_gear_panel)

	_gear_label = Label.new()
	_gear_label.text = "N"
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_gear_label.add_theme_font_size_override("font_size", 24)
	_gear_panel.add_child(_gear_label)

	# Fuel bar + warning
	var fuel_vbox := VBoxContainer.new()
	fuel_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fuel_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	fuel_vbox.add_theme_constant_override("separation", 4)
	top_hbox.add_child(fuel_vbox)

	var fuel_hdr := HBoxContainer.new()
	fuel_vbox.add_child(fuel_hdr)

	_fuel_label = Label.new()
	_fuel_label.text = "FUEL 100%"
	_fuel_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fuel_label.add_theme_font_size_override("font_size", 13)
	_fuel_label.add_theme_color_override("font_color", Color(0.88, 0.94, 0.96))
	fuel_hdr.add_child(_fuel_label)

	_low_fuel_label = Label.new()
	_low_fuel_label.text = "LOW FUEL!"
	_low_fuel_label.visible = false
	_low_fuel_label.add_theme_font_size_override("font_size", 12)
	_low_fuel_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.30))
	fuel_hdr.add_child(_low_fuel_label)

	_fuel_bar = ProgressBar.new()
	_fuel_bar.min_value = 0.0
	_fuel_bar.max_value = 100.0
	_fuel_bar.value = 100.0
	_fuel_bar.show_percentage = false
	_fuel_bar.custom_minimum_size = Vector2(0, 14)
	_fuel_bar.add_theme_stylebox_override("background", _make_box(Color(0.12, 0.15, 0.20, 1.0), Color(0.28, 0.34, 0.42), 5, 1, 0, 0))
	_fuel_fill_style = _make_box(Color(0.18, 0.76, 0.42), Color(0.30, 0.90, 0.55), 5, 0, 0, 0)
	_fuel_bar.add_theme_stylebox_override("fill", _fuel_fill_style)
	fuel_vbox.add_child(_fuel_bar)

	# Bottom status pills row
	var pills_hbox := HBoxContainer.new()
	pills_hbox.add_theme_constant_override("separation", 8)
	main_vbox.add_child(pills_hbox)

	_doors_pill = PanelContainer.new()
	_doors_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_doors_pill.add_theme_stylebox_override("panel", _make_box(Color(0.13, 0.16, 0.22, 0.88), Color(0.32, 0.38, 0.46), 6, 1, 8, 4))
	pills_hbox.add_child(_doors_pill)

	_doors_label = Label.new()
	_doors_label.text = "DOORS: CLOSED"
	_doors_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_doors_label.add_theme_font_size_override("font_size", 12)
	_doors_pill.add_child(_doors_label)

	_handbrake_pill = PanelContainer.new()
	_handbrake_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_handbrake_pill.add_theme_stylebox_override("panel", _make_box(Color(0.13, 0.16, 0.22, 0.88), Color(0.32, 0.38, 0.46), 6, 1, 8, 4))
	pills_hbox.add_child(_handbrake_pill)

	_handbrake_label = Label.new()
	_handbrake_label.text = "HANDBRAKE: OFF"
	_handbrake_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_handbrake_label.add_theme_font_size_override("font_size", 12)
	_handbrake_pill.add_child(_handbrake_label)

	var pax_pill := PanelContainer.new()
	pax_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pax_pill.add_theme_stylebox_override("panel", _make_box(Color(0.13, 0.16, 0.22, 0.88), Color(0.32, 0.38, 0.46), 6, 1, 8, 4))
	pills_hbox.add_child(pax_pill)

	_passengers_label = Label.new()
	_passengers_label.text = "PAX: 0/40"
	_passengers_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_passengers_label.add_theme_font_size_override("font_size", 12)
	pax_pill.add_child(_passengers_label)


func _build_touch_overlay() -> void:
	_touch_overlay = Control.new()
	_touch_overlay.name = "TouchOverlay"
	_touch_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ui.add_child(_touch_overlay)

	# Bottom-Left Steering
	var left_pad := HBoxContainer.new()
	left_pad.anchor_top = 1.0
	left_pad.anchor_bottom = 1.0
	left_pad.offset_left = 18
	left_pad.offset_right = 270
	left_pad.offset_top = -114
	left_pad.offset_bottom = -18
	left_pad.add_theme_constant_override("separation", 12)
	_touch_overlay.add_child(left_pad)

	left_pad.add_child(_make_touch_button("◀ LEFT", "steer_left", Vector2(114, 88), Color(0.12, 0.16, 0.24, 0.82), Color(0.35, 0.56, 0.85)))
	left_pad.add_child(_make_touch_button("RIGHT ▶", "steer_right", Vector2(114, 88), Color(0.12, 0.16, 0.24, 0.82), Color(0.35, 0.56, 0.85)))

	# Bottom-Right Pedals & Aux Controls
	var right_vbox := VBoxContainer.new()
	right_vbox.anchor_left = 1.0
	right_vbox.anchor_right = 1.0
	right_vbox.anchor_top = 1.0
	right_vbox.anchor_bottom = 1.0
	right_vbox.offset_left = -336
	right_vbox.offset_right = -18
	right_vbox.offset_top = -172
	right_vbox.offset_bottom = -18
	right_vbox.add_theme_constant_override("separation", 10)
	_touch_overlay.add_child(right_vbox)

	var aux_row := HBoxContainer.new()
	aux_row.alignment = BoxContainer.ALIGNMENT_END
	aux_row.add_theme_constant_override("separation", 8)
	right_vbox.add_child(aux_row)

	aux_row.add_child(_make_touch_button("HBRAKE", "handbrake", Vector2(74, 48), Color(0.28, 0.16, 0.14, 0.84), Color(0.92, 0.45, 0.30)))
	aux_row.add_child(_make_touch_button("DOORS", "toggle_doors", Vector2(74, 48), Color(0.14, 0.26, 0.20, 0.84), Color(0.32, 0.82, 0.50)))
	aux_row.add_child(_make_touch_button("HORN", "horn", Vector2(70, 48), Color(0.24, 0.22, 0.12, 0.84), Color(0.92, 0.78, 0.28)))
	aux_row.add_child(_make_touch_button("CAM", "switch_camera", Vector2(68, 48), Color(0.16, 0.20, 0.28, 0.84), Color(0.45, 0.65, 0.92)))

	var pedal_row := HBoxContainer.new()
	pedal_row.alignment = BoxContainer.ALIGNMENT_END
	pedal_row.add_theme_constant_override("separation", 12)
	right_vbox.add_child(pedal_row)

	pedal_row.add_child(_make_touch_button("BRAKE\nREV", "brake_reverse", Vector2(128, 92), Color(0.36, 0.12, 0.14, 0.86), Color(0.95, 0.32, 0.32)))
	pedal_row.add_child(_make_touch_button("THROTTLE\nGAS", "throttle", Vector2(148, 92), Color(0.10, 0.34, 0.18, 0.86), Color(0.26, 0.90, 0.46)))


func _build_pause_overlay() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.name = "PauseOverlay"
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.color = Color(0.03, 0.04, 0.07, 0.78)
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_ui.add_child(_pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(460, 0)
	card.add_theme_stylebox_override("panel", _make_box(Color(0.08, 0.10, 0.15, 0.98), Color(0.22, 0.74, 0.42), 14, 2, 24, 22))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "SHIFT PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	vbox.add_child(title)

	_pause_summary_label = Label.new()
	_pause_summary_label.text = ""
	_pause_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_summary_label.add_theme_font_size_override("font_size", 14)
	_pause_summary_label.add_theme_color_override("font_color", Color(0.78, 0.86, 0.92))
	vbox.add_child(_pause_summary_label)

	var vol_panel := PanelContainer.new()
	vol_panel.add_theme_stylebox_override("panel", _make_box(Color(0.05, 0.07, 0.11, 0.95), Color(0.18, 0.28, 0.40), 8, 1, 12, 10))
	vbox.add_child(vol_panel)

	var vol_vbox := VBoxContainer.new()
	vol_vbox.add_theme_constant_override("separation", 8)
	vol_panel.add_child(vol_vbox)

	var master_row := HBoxContainer.new()
	master_row.add_theme_constant_override("separation", 10)
	vol_vbox.add_child(master_row)
	var master_lbl := Label.new()
	master_lbl.text = "Master Vol"
	master_lbl.custom_minimum_size = Vector2(96, 0)
	master_lbl.add_theme_font_size_override("font_size", 13)
	master_lbl.add_theme_color_override("font_color", Color(0.86, 0.92, 0.98))
	master_row.add_child(master_lbl)
	_master_vol_slider = HSlider.new()
	_master_vol_slider.min_value = 0.0
	_master_vol_slider.max_value = 1.0
	_master_vol_slider.step = 0.02
	_master_vol_slider.value = 0.85
	_master_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_master_vol_slider.value_changed.connect(_on_master_volume_changed)
	master_row.add_child(_master_vol_slider)
	_master_vol_val_label = Label.new()
	_master_vol_val_label.text = "85%"
	_master_vol_val_label.custom_minimum_size = Vector2(42, 0)
	_master_vol_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_master_vol_val_label.add_theme_font_size_override("font_size", 13)
	master_row.add_child(_master_vol_val_label)

	var engine_row := HBoxContainer.new()
	engine_row.add_theme_constant_override("separation", 10)
	vol_vbox.add_child(engine_row)
	var engine_lbl := Label.new()
	engine_lbl.text = "Engine Vol"
	engine_lbl.custom_minimum_size = Vector2(96, 0)
	engine_lbl.add_theme_font_size_override("font_size", 13)
	engine_lbl.add_theme_color_override("font_color", Color(0.86, 0.92, 0.98))
	engine_row.add_child(engine_lbl)
	_engine_vol_slider = HSlider.new()
	_engine_vol_slider.min_value = 0.0
	_engine_vol_slider.max_value = 1.0
	_engine_vol_slider.step = 0.02
	_engine_vol_slider.value = 0.80
	_engine_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_engine_vol_slider.value_changed.connect(_on_engine_volume_changed)
	engine_row.add_child(_engine_vol_slider)
	_engine_vol_val_label = Label.new()
	_engine_vol_val_label.text = "80%"
	_engine_vol_val_label.custom_minimum_size = Vector2(42, 0)
	_engine_vol_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_engine_vol_val_label.add_theme_font_size_override("font_size", 13)
	engine_row.add_child(_engine_vol_val_label)

	var resume_btn := Button.new()
	resume_btn.text = "Resume Shift"
	resume_btn.custom_minimum_size = Vector2(0, 44)
	_style_button(resume_btn, Color(0.12, 0.42, 0.24), Color(0.16, 0.54, 0.30), Color(0.30, 0.90, 0.52), 16)
	resume_btn.pressed.connect(_on_resume_pressed)
	vbox.add_child(resume_btn)

	var end_btn := Button.new()
	end_btn.text = "End Shift & Save to Ledger"
	end_btn.custom_minimum_size = Vector2(0, 44)
	_style_button(end_btn, Color(0.14, 0.24, 0.42), Color(0.18, 0.32, 0.54), Color(0.38, 0.68, 0.98), 16)
	end_btn.pressed.connect(_on_end_shift_pressed)
	vbox.add_child(end_btn)

	var restart_btn := Button.new()
	restart_btn.text = "Restart Shift"
	restart_btn.custom_minimum_size = Vector2(0, 44)
	_style_button(restart_btn, Color(0.42, 0.14, 0.14), Color(0.56, 0.18, 0.18), Color(0.95, 0.36, 0.34), 16)
	restart_btn.pressed.connect(_on_restart_shift_pressed)
	vbox.add_child(restart_btn)
