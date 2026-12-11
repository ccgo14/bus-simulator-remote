extends CanvasLayer

const FINE_ALERT_DURATION := 4.2
const TOAST_DURATION := 3.2
const LOW_FUEL_THRESHOLD := 20.0
const MAX_ARC_KMH := 90.0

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
		var pad_x := 16.0
		var pad_top := 24.0
		var pad_bottom := 22.0
		if map_bounds.size.x <= 0.001 or map_bounds.size.y <= 0.001:
			return rect_size * 0.5
		var usable_w := maxf(1.0, rect_size.x - pad_x * 2.0)
		var usable_h := maxf(1.0, rect_size.y - pad_top - pad_bottom)
		var scale := minf(usable_w / map_bounds.size.x, usable_h / map_bounds.size.y)
		var content_w := map_bounds.size.x * scale
		var content_h := map_bounds.size.y * scale
		var offset_x := pad_x + (usable_w - content_w) * 0.5 - map_bounds.position.x * scale
		var offset_y := pad_top + (usable_h - content_h) * 0.5 - map_bounds.position.y * scale
		return Vector2(wx * scale + offset_x, wz * scale + offset_y)

	func _draw() -> void:
		var s := size
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.020, 0.035, 0.067, 0.76), true)

		# Subtle radar grid lines
		var grid_col := Color(0.58, 0.64, 0.72, 0.08)
		var step := 28.0
		var gx := step
		while gx < s.x:
			draw_line(Vector2(gx, 0.0), Vector2(gx, s.y), grid_col, 1.0)
			gx += step
		var gy := step
		while gy < s.y:
			draw_line(Vector2(0.0, gy), Vector2(s.x, gy), grid_col, 1.0)
			gy += step

		if has_route and road_polyline.size() >= 2:
			var pts := PackedVector2Array()
			pts.resize(road_polyline.size() + 1)
			for i in range(road_polyline.size()):
				var p := road_polyline[i]
				pts[i] = _to_map(p.x, p.y, s)
			pts[road_polyline.size()] = pts[0]

			# Outer teal glow + dark casing + luminous cyan-teal centerline
			draw_polyline(pts, Color(0.078, 0.722, 0.651, 0.28), 9.0, true)
			draw_polyline(pts, Color(0.067, 0.110, 0.169, 1.0), 5.5, true)
			draw_polyline(pts, Color(0.176, 0.831, 0.749, 1.0), 2.2, true)

			# AI traffic dots
			for pos in traffic_positions:
				if pos is Vector3:
					var tp := _to_map(pos.x, pos.z, s)
					draw_circle(tp, 4.4, Color(0.984, 0.749, 0.141, 0.25))
					draw_circle(tp, 2.3, Color(0.984, 0.749, 0.141, 1.0))

			# Active stage pulsing cyan radar ring
			if has_stage:
				var sp := _to_map(stage_pos.x, stage_pos.z, s)
				var ring_r := 7.2 + 2.8 * sin(pulse_phase * 4.5)
				draw_circle(sp, ring_r + 2.0, Color(0.133, 0.827, 0.933, 0.14))
				draw_arc(sp, ring_r, 0.0, TAU, 24, Color(0.133, 0.827, 0.933, 0.92), 1.6, true)
				draw_circle(sp, 3.6, Color(0.133, 0.827, 0.933, 1.0))

			# Player bus directional chevron
			if has_bus:
				var bp := _to_map(bus_pos.x, bus_pos.z, s)
				var fwd := bus_fwd
				if fwd.length_squared() < 0.0001:
					fwd = Vector2(0.0, 1.0)
				else:
					fwd = fwd.normalized()
				var right := Vector2(-fwd.y, fwd.x)
				var arrow := PackedVector2Array([
					bp + fwd * 8.8,
					bp - fwd * 5.6 + right * 5.4,
					bp - fwd * 2.2,
					bp - fwd * 5.6 - right * 5.4,
				])
				draw_colored_polygon(arrow, Color(0.204, 0.827, 0.600, 1.0))
				var outline := PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]])
				draw_polyline(outline, Color(1.0, 1.0, 1.0, 0.94), 1.25, true)

		# Outer border + tactical corner brackets
		draw_rect(Rect2(Vector2.ZERO, s), Color(1.0, 1.0, 1.0, 0.12), false, 1.0)
		var b_len := 10.0
		var teal := Color(0.176, 0.831, 0.749, 0.85)
		var white_dim := Color(1.0, 1.0, 1.0, 0.30)
		draw_line(Vector2(1.0, 1.0), Vector2(b_len, 1.0), teal, 2.0)
		draw_line(Vector2(1.0, 1.0), Vector2(1.0, b_len), teal, 2.0)
		draw_line(Vector2(s.x - b_len, 1.0), Vector2(s.x - 1.0, 1.0), white_dim, 2.0)
		draw_line(Vector2(s.x - 1.0, 1.0), Vector2(s.x - 1.0, b_len), white_dim, 2.0)
		draw_line(Vector2(1.0, s.y - 1.0), Vector2(b_len, s.y - 1.0), white_dim, 2.0)
		draw_line(Vector2(1.0, s.y - b_len), Vector2(1.0, s.y - 1.0), white_dim, 2.0)
		draw_line(Vector2(s.x - b_len, s.y - 1.0), Vector2(s.x - 1.0, s.y - 1.0), teal, 2.0)
		draw_line(Vector2(s.x - 1.0, s.y - b_len), Vector2(s.x - 1.0, s.y - 1.0), teal, 2.0)


class SpeedArcControl extends Control:
	var speed_kmh: float = 0.0
	var speed_limit_kmh: float = 50.0
	var speeding: bool = false

	func _draw() -> void:
		var w := size.x
		var cx := w * 0.5
		var r := 384.0
		var cy := 396.0
		var start_rad := deg_to_rad(-30.0 - 90.0)
		var end_rad := deg_to_rad(30.0 - 90.0)

		# Track arc
		draw_arc(Vector2(cx, cy), r, start_rad, end_rad, 32, Color(0.58, 0.64, 0.72, 0.22), 4.5, true)

		# Active speed arc
		var ratio := clampf(speed_kmh / MAX_ARC_KMH, 0.0, 1.0)
		if ratio > 0.005:
			var fill_end := lerpf(start_rad, end_rad, ratio)
			var arc_col := Color(0.957, 0.247, 0.369, 1.0) if speeding else (Color(0.961, 0.620, 0.043, 1.0) if ratio > 0.7 else Color(0.176, 0.831, 0.749, 1.0))
			draw_arc(Vector2(cx, cy), r, start_rad, fill_end, 28, arc_col, 4.8, true)

		# Tick marks every 10 km/h
		for kmh in range(0, 91, 10):
			var t := float(kmh) / MAX_ARC_KMH
			var ang := lerpf(start_rad, end_rad, t)
			var dir := Vector2(cos(ang), sin(ang))
			var is_limit := absf(float(kmh) - speed_limit_kmh) < 0.5
			var p_out := Vector2(cx, cy) + dir * (r - 6.0)
			var p_in := Vector2(cx, cy) + dir * (r - (15.0 if is_limit else 11.0))
			var tcol := Color(0.957, 0.247, 0.369, 1.0) if is_limit else (Color(0.369, 0.918, 0.831, 1.0) if float(kmh) <= speed_kmh else Color(0.80, 0.84, 0.88, 0.38))
			draw_line(p_out, p_in, tcol, 2.5 if is_limit else 1.4, true)


var _root_ui: Control
var _edge_pulse_panel: Panel
var _edge_pulse_style: StyleBoxFlat
var _minimap_panel: PanelContainer
var _minimap: MiniMapControl
var _stage_label: Label
var _stage_dist_label: Label
var _checklist_panel: PanelContainer
var _checklist_waiting_label: Label
var _checklist_stop_label: Label
var _checklist_doors_label: Label
var _boarding_panel: PanelContainer
var _boarding_title_label: Label
var _boarding_pct_label: Label
var _boarding_bar: ProgressBar
var _fine_banner: PanelContainer
var _fine_label: Label
var _toast_banner: PanelContainer
var _toast_label: Label
var _toast_style: StyleBoxFlat

var _balance_panel: PanelContainer
var _balance_label: Label
var _breakdown_label: Label
var _cabin_label: Label
var _comfort_row_label: Label

var _cam_btn: Button
var _lights_btn: Button
var _audio_btn: Button
var _hud_toggle_btn: Button
var _touch_toggle_btn: Button
var _pause_btn: Button

var _telemetry_panel: PanelContainer
var _speed_arc: SpeedArcControl
var _speed_label: Label
var _speed_limit_panel: PanelContainer
var _speed_limit_style: StyleBoxFlat
var _speed_limit_label: Label
var _gear_panel: PanelContainer
var _gear_label: Label
var _rpm_label: Label
var _fuel_label: Label
var _fuel_segments: Array[ColorRect] = []
var _doors_btn: Button
var _handbrake_btn: Button
var _pax_strip_label: Label
var _cmft_strip_label: Label

var _touch_overlay: Control
var _pause_overlay: Control
var _pause_stage_label: Label
var _pause_fares_label: Label
var _pause_costs_label: Label
var _pause_net_label: Label
var _pause_stats_label: Label
var _master_vol_slider: HSlider
var _master_vol_val_label: Label
var _engine_vol_slider: HSlider
var _engine_vol_val_label: Label

var _connected_route: Node = null
var _hud_collapsed: bool = false
var _touch_visible: bool = false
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
	var touch_available := OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios") or DisplayServer.is_touchscreen_available()
	_set_touch_ui_visible(touch_available)
	_pause_overlay.visible = false
	_fine_banner.visible = false
	_toast_banner.visible = false
	_checklist_panel.visible = false
	_boarding_panel.visible = false
	_edge_pulse_panel.visible = false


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

	var speed_kmh := 0.0
	var gear := "N"
	var gear_label := "N"
	var rpm := 650.0
	var fuel := 100.0
	var doors_open := false
	var handbrake_on := false
	var lights_on := false
	var cam_mode := "chase"
	var pax := 0
	var max_pax := 40
	var seated := 0
	var standing := 0
	var seat_cap := 26
	var next_alight := 0
	var comfort := 100.0

	if bus != null:
		speed_kmh = float(bus.speed_kmh)
		gear = str(bus.gear)
		gear_label = str(bus.call("get_auto_gear_label")) if bus.has_method("get_auto_gear_label") else gear
		rpm = float(bus.current_rpm) if "current_rpm" in bus else 650.0
		fuel = clampf(float(bus.fuel_percent), 0.0, 100.0)
		doors_open = bool(bus.doors_open)
		handbrake_on = bool(bus.handbrake_on)
		lights_on = bool(bus.lights_on)
		cam_mode = str(bus.camera_mode) if "camera_mode" in bus else "chase"
		pax = int(bus.passengers_onboard)
		max_pax = maxi(1, int(bus.max_passengers))
		seated = int(bus.seated_count) if "seated_count" in bus else 0
		standing = int(bus.standing_count) if "standing_count" in bus else 0
		seat_cap = int(bus.seat_capacity) if "seat_capacity" in bus else 26
		next_alight = int(bus.next_stop_alighting) if "next_stop_alighting" in bus else 0
		comfort = float(bus.comfort_rating) if "comfort_rating" in bus else 100.0

	var speeding := speed_kmh > float(speed_limit)
	_edge_pulse_panel.visible = speeding or _fine_timer > 0.0
	if _edge_pulse_panel.visible:
		var pulse_a := 0.25 + 0.20 * sin(_pulse_time * 8.0)
		_edge_pulse_style.border_color = Color(0.957, 0.247, 0.369, pulse_a)

	# Utility buttons state
	match cam_mode:
		"cockpit":
			_cam_btn.text = "CAB"
		"passenger":
			_cam_btn.text = "PAX"
		_:
			_cam_btn.text = "CAM"
	_lights_btn.text = "ON" if lights_on else "LIGHTS"
	var save_mgr := get_node_or_null("/root/SaveManager")
	var is_muted := bool(save_mgr.call("is_audio_muted")) if (save_mgr != null and save_mgr.has_method("is_audio_muted")) else false
	_audio_btn.text = "MUTE" if is_muted else "AUDIO"

	# Speed & Speedometer Arc
	_speed_arc.speed_kmh = speed_kmh
	_speed_arc.speed_limit_kmh = float(speed_limit)
	_speed_arc.speeding = speeding
	_speed_arc.queue_redraw()

	_speed_label.text = "%d" % roundi(speed_kmh)
	_speed_limit_label.text = "%d" % speed_limit
	if speeding:
		_speed_label.add_theme_color_override("font_color", Color(0.984, 0.443, 0.522))
		_speed_limit_style.bg_color = Color(0.957, 0.247, 0.369, 1.0)
		_speed_limit_label.add_theme_color_override("font_color", Color.WHITE)
	else:
		_speed_label.add_theme_color_override("font_color", Color.WHITE)
		_speed_limit_style.bg_color = Color(0.945, 0.961, 0.976, 1.0)
		_speed_limit_label.add_theme_color_override("font_color", Color(0.05, 0.07, 0.11))

	_gear_label.text = gear_label
	_rpm_label.text = "%d RPM" % roundi(rpm)
	var gear_style := _gear_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if gear_style != null:
		match gear:
			"D":
				gear_style.border_color = Color(0.204, 0.827, 0.600, 0.65)
				gear_style.bg_color = Color(0.063, 0.725, 0.506, 0.16)
				_gear_label.add_theme_color_override("font_color", Color(0.431, 0.906, 0.718))
			"R":
				gear_style.border_color = Color(0.984, 0.573, 0.235, 0.65)
				gear_style.bg_color = Color(0.976, 0.451, 0.086, 0.16)
				_gear_label.add_theme_color_override("font_color", Color(0.992, 0.729, 0.455))
			_:
				gear_style.border_color = Color(0.984, 0.749, 0.141, 0.65)
				gear_style.bg_color = Color(0.961, 0.620, 0.043, 0.16)
				_gear_label.add_theme_color_override("font_color", Color(0.988, 0.827, 0.302))

	# 10-segment diesel fuel bar
	var low_fuel := fuel <= LOW_FUEL_THRESHOLD
	_fuel_label.text = "%d%%%s" % [roundi(fuel), " LOW" if low_fuel else ""]
	_fuel_label.add_theme_color_override("font_color", Color(0.984, 0.443, 0.522) if low_fuel else Color(0.431, 0.906, 0.718))
	var lit := ceili((fuel / 100.0) * float(_fuel_segments.size()))
	for idx in range(_fuel_segments.size()):
		var seg := _fuel_segments[idx]
		if idx < lit:
			if low_fuel:
				seg.color = Color(0.957, 0.247, 0.369)
			elif idx < 2:
				seg.color = Color(0.984, 0.749, 0.141)
			else:
				seg.color = Color(0.176, 0.831, 0.749)
		else:
			seg.color = Color(1.0, 1.0, 1.0, 0.14)

	# Interactive bottom strip
	_doors_btn.text = "DOORS %s" % ("OPEN" if doors_open else "CLOSED")
	_doors_btn.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600) if doors_open else Color(0.94, 0.96, 0.98))
	_handbrake_btn.text = "BRAKE %s" % ("ON" if handbrake_on else "OFF")
	_handbrake_btn.add_theme_color_override("font_color", Color(0.984, 0.749, 0.141) if handbrake_on else Color(0.94, 0.96, 0.98))
	_pax_strip_label.text = "PAX %d/%d" % [pax, max_pax]

	var cmft_col := Color(0.204, 0.827, 0.600) if comfort >= 80.0 else (Color(0.988, 0.827, 0.302) if comfort >= 50.0 else Color(0.984, 0.443, 0.522))
	_cmft_strip_label.text = "CMFT %d%%" % roundi(comfort)
	_cmft_strip_label.add_theme_color_override("font_color", cmft_col)

	# Route telemetry
	if route != null:
		var stage_name := str(route.get_active_stage_name())
		var dist := float(route.get_active_stage_distance())
		_stage_label.text = stage_name.to_upper()
		_stage_dist_label.text = "%d m" % roundi(dist)

		var in_zone := bool(route.in_stage_zone) if "in_stage_zone" in route else false
		var b_phase := str(route.call("get_boarding_phase")) if route.has_method("get_boarding_phase") else "idle"
		var b_prog := float(route.call("get_boarding_progress")) if route.has_method("get_boarding_progress") else 0.0
		var wait_cnt := int(route.call("get_waiting_at_active_stage")) if route.has_method("get_waiting_at_active_stage") else 0
		if "comfort_rating" in route:
			comfort = float(route.comfort_rating)

		_checklist_panel.visible = (not _hud_collapsed) and in_zone and (b_phase == "idle")
		if _checklist_panel.visible:
			var stopped := speed_kmh < 1.2
			_checklist_waiting_label.text = "STAGE BAY (%d WAITING)" % wait_cnt
			_checklist_stop_label.text = "%s STOP" % ("✓" if stopped else "○")
			_checklist_stop_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600) if stopped else Color(0.80, 0.84, 0.90))
			_checklist_doors_label.text = "%s E DOORS" % ("✓" if doors_open else "○")
			_checklist_doors_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600) if doors_open else Color(0.40, 0.90, 0.98))

		_boarding_panel.visible = (not _hud_collapsed) and (b_phase != "idle")
		if _boarding_panel.visible:
			_boarding_title_label.text = "ALIGHTING AT REAR DOOR" if b_phase == "alighting" else "BOARDING AT FRONT DOOR"
			_boarding_pct_label.text = "%d%%" % roundi(b_prog * 100.0)
			_boarding_bar.value = clampf(b_prog * 100.0, 8.0, 100.0)

		var net := int(route.get_net_kes())
		var gross := int(route.gross_fares)
		var fuel_cost := int(route.fuel_spent)
		var fines := int(route.fines)
		var loops := int(route.completed_loops)

		_balance_label.text = "KES %s" % _format_int(net)
		_balance_label.add_theme_color_override("font_color", Color.WHITE if net >= 0 else Color(0.984, 0.443, 0.522))
		_breakdown_label.text = "Fares +%d · Fuel -%d · Fines -%d" % [gross, fuel_cost, fines]
		_cabin_label.text = "Seated %d/%d · Standing %d · Total %d/%d" % [seated, seat_cap, standing, pax, max_pax]
		_comfort_row_label.text = "Next Alight %d · Comfort %d%% · Loops %d" % [next_alight, roundi(comfort), loops]
		_comfort_row_label.add_theme_color_override("font_color", cmft_col)
		_balance_panel.tooltip_text = (
			"Gross Fares: KES %d\nFuel Spent: -KES %d\nNTSA Fines: -KES %d\nNet Balance: KES %d"
			% [gross, fuel_cost, fines, net]
		)
	else:
		_stage_label.text = "STANDALONE PREVIEW"
		_stage_dist_label.text = "-- m"
		_checklist_panel.visible = false
		_boarding_panel.visible = false
		_balance_label.text = "KES 0"
		_breakdown_label.text = "Fares +0 · Fuel -0 · Fines -0"
		_cabin_label.text = "Seated %d/%d · Standing %d · Total %d/%d" % [seated, seat_cap, standing, pax, max_pax]
		_comfort_row_label.text = "Next Alight %d · Comfort %d%% · Loops 0" % [next_alight, roundi(comfort)]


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
	_fine_label.text = "⚠  NTSA FINE: -KES %d — %s" % [amount, reason]
	_fine_timer = FINE_ALERT_DURATION
	_fine_banner.visible = true
	_fine_banner.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _on_fare_collected(amount: int, passengers: int) -> void:
	_show_toast("+KES %d  (%d passengers)" % [amount, passengers], Color(0.027, 0.122, 0.086, 0.90), Color(0.204, 0.827, 0.600))


func _on_stage_changed(_index: int, stage_name: String) -> void:
	_show_toast("Next Stage: %s" % stage_name, Color(0.027, 0.094, 0.141, 0.90), Color(0.133, 0.827, 0.933))


func _on_status_message(text: String) -> void:
	_show_toast(text, Color(0.031, 0.051, 0.090, 0.88), Color(1.0, 1.0, 1.0, 0.40))


func _show_toast(text: String, bg: Color, border: Color) -> void:
	_toast_label.text = text
	_toast_style.bg_color = bg
	_toast_style.border_color = border
	_toast_timer = TOAST_DURATION
	_toast_banner.visible = true
	_toast_banner.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _on_cam_btn_pressed() -> void:
	var tree := get_tree()
	var bus: Variant = tree.get_first_node_in_group("player_bus") if tree != null else null
	if bus != null and bus.has_method("cycle_camera"):
		var mode := str(bus.call("cycle_camera"))
		match mode:
			"cockpit":
				_on_status_message("Camera: Driver Cockpit (RHD)")
			"passenger":
				_on_status_message("Camera: Passenger Cabin & Curb View")
			_:
				_on_status_message("Camera: Exterior Chase")


func _on_lights_btn_pressed() -> void:
	var tree := get_tree()
	var bus: Variant = tree.get_first_node_in_group("player_bus") if tree != null else null
	if bus != null and bus.has_method("toggle_lights"):
		bus.call("toggle_lights")


func _on_audio_btn_pressed() -> void:
	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr != null and save_mgr.has_method("toggle_audio_mute"):
		save_mgr.call("toggle_audio_mute")


func _on_hud_collapse_pressed() -> void:
	_hud_collapsed = not _hud_collapsed
	_minimap_panel.visible = not _hud_collapsed
	_balance_panel.visible = not _hud_collapsed
	_telemetry_panel.visible = not _hud_collapsed
	_hud_toggle_btn.text = "SHOW" if _hud_collapsed else "HUD"


func _on_doors_strip_pressed() -> void:
	if get_tree() != null and get_tree().paused:
		return
	var bus: Variant = get_tree().get_first_node_in_group("player_bus")
	if bus != null and bus.has_method("toggle_doors"):
		bus.call("toggle_doors")


func _on_handbrake_strip_pressed() -> void:
	if get_tree() != null and get_tree().paused:
		return
	var bus: Variant = get_tree().get_first_node_in_group("player_bus")
	if bus != null and bus.has_method("toggle_handbrake"):
		bus.call("toggle_handbrake")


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
	_touch_overlay.visible = _touch_visible and (not paused)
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
		_pause_stage_label.text = "Active Stage: %s" % str(route.get_active_stage_name())
		var gross := int(route.gross_fares)
		var costs := int(route.fuel_spent) + int(route.fines)
		var net := int(route.get_net_kes())
		var comfort := float(route.comfort_rating) if "comfort_rating" in route else 100.0
		_pause_fares_label.text = "+%d" % gross
		_pause_costs_label.text = "-%d" % costs
		_pause_net_label.text = "%d" % net
		_pause_net_label.add_theme_color_override("font_color", Color(0.431, 0.906, 0.718) if net >= 0 else Color(0.984, 0.443, 0.522))
		_pause_stats_label.text = "Carried: %d   ·   Comfort: %d%%   ·   Loops: %d" % [
			int(route.total_passengers_carried), roundi(comfort), int(route.completed_loops)
		]
	else:
		_pause_stage_label.text = "Standalone Preview Mode"
		_pause_fares_label.text = "+0"
		_pause_costs_label.text = "-0"
		_pause_net_label.text = "0"
		_pause_stats_label.text = "Carried: 0   ·   Comfort: 100%   ·   Loops: 0"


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
	_touch_visible = show_touch
	var paused := get_tree() != null and get_tree().paused
	_touch_overlay.visible = show_touch and (not paused)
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


func _make_box(bg: Color, border: Color, radius: int = 4, border_w: int = 1, pad_h: int = 10, pad_v: int = 6) -> StyleBoxFlat:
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


func _style_button(btn: Button, bg: Color, hover_bg: Color, border: Color, font_size: int = 13) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color(0.95, 0.97, 0.99))
	btn.add_theme_stylebox_override("normal", _make_box(bg, border, 4, 1, 10, 6))
	btn.add_theme_stylebox_override("hover", _make_box(hover_bg, border.lightened(0.2), 4, 1, 10, 6))
	btn.add_theme_stylebox_override("pressed", _make_box(bg.darkened(0.25), Color.WHITE, 4, 1, 10, 6))


func _make_touch_button(caption: String, action_name: String, min_size: Vector2, bg: Color, border: Color) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.custom_minimum_size = min_size
	_style_button(btn, bg, bg.lightened(0.12), border, 13)
	btn.button_down.connect(_on_touch_action_down.bind(action_name))
	btn.button_up.connect(_on_touch_action_up.bind(action_name))
	return btn


func _build_ui() -> void:
	_root_ui = Control.new()
	_root_ui.name = "RootUI"
	_root_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_ui)

	_edge_pulse_panel = Panel.new()
	_edge_pulse_panel.name = "SpeedEdgePulse"
	_edge_pulse_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_edge_pulse_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge_pulse_style = StyleBoxFlat.new()
	_edge_pulse_style.bg_color = Color(0, 0, 0, 0)
	_edge_pulse_style.border_color = Color(0.957, 0.247, 0.369, 0.28)
	_edge_pulse_style.set_border_width_all(12)
	_edge_pulse_panel.add_theme_stylebox_override("panel", _edge_pulse_style)
	_root_ui.add_child(_edge_pulse_panel)

	_build_minimap_panel()
	_build_top_center_banners()
	_build_top_right_balance()
	_build_telemetry_cluster()
	_build_touch_overlay()
	_build_pause_overlay()


func _build_minimap_panel() -> void:
	_minimap_panel = PanelContainer.new()
	_minimap_panel.name = "MiniMapPanel"
	_minimap_panel.position = Vector2(16, 16)
	_minimap_panel.custom_minimum_size = Vector2(206, 176)
	_minimap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var empty_sb := StyleBoxEmpty.new()
	_minimap_panel.add_theme_stylebox_override("panel", empty_sb)
	_root_ui.add_child(_minimap_panel)

	_minimap = MiniMapControl.new()
	_minimap.custom_minimum_size = Vector2(206, 176)
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_panel.add_child(_minimap)

	var overlay_vbox := VBoxContainer.new()
	overlay_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_panel.add_child(overlay_vbox)

	var top_pad := MarginContainer.new()
	top_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_pad.add_theme_constant_override("margin_left", 10)
	top_pad.add_theme_constant_override("margin_right", 10)
	top_pad.add_theme_constant_override("margin_top", 5)
	overlay_vbox.add_child(top_pad)

	var hdr := HBoxContainer.new()
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_pad.add_child(hdr)

	var r_lbl := Label.new()
	r_lbl.text = "ROUTE 33"
	r_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_lbl.add_theme_font_size_override("font_size", 10)
	r_lbl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.96, 0.92))
	hdr.add_child(r_lbl)

	var gps_lbl := Label.new()
	gps_lbl.text = "GPS"
	gps_lbl.add_theme_font_size_override("font_size", 9)
	gps_lbl.add_theme_color_override("font_color", Color(0.176, 0.831, 0.749))
	hdr.add_child(gps_lbl)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_vbox.add_child(spacer)

	var bot_pad := MarginContainer.new()
	bot_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_pad.add_theme_constant_override("margin_bottom", 4)
	overlay_vbox.add_child(bot_pad)

	var legend := Label.new()
	legend.text = "▲ Bus  ·  ● Stage  ·  ● Traffic"
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.add_theme_font_size_override("font_size", 10)
	legend.add_theme_color_override("font_color", Color(0.60, 0.67, 0.76))
	bot_pad.add_child(legend)


func _build_top_center_banners() -> void:
	var stack := VBoxContainer.new()
	stack.anchor_left = 0.5
	stack.anchor_right = 0.5
	stack.offset_left = -225
	stack.offset_right = 225
	stack.offset_top = 14
	stack.offset_bottom = 260
	stack.add_theme_constant_override("separation", 6)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ui.add_child(stack)

	var stage_panel := PanelContainer.new()
	stage_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stage_sb := _make_box(Color(0.020, 0.035, 0.067, 0.84), Color(0.176, 0.831, 0.749, 0.85), 2, 0, 14, 8)
	stage_sb.border_width_top = 2
	stage_panel.add_theme_stylebox_override("panel", stage_sb)
	stack.add_child(stage_panel)

	var stage_hbox := HBoxContainer.new()
	stage_hbox.add_theme_constant_override("separation", 10)
	stage_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_panel.add_child(stage_hbox)

	var next_lbl := Label.new()
	next_lbl.text = "NEXT"
	next_lbl.add_theme_font_size_override("font_size", 10)
	next_lbl.add_theme_color_override("font_color", Color(0.176, 0.831, 0.749))
	stage_hbox.add_child(next_lbl)

	_stage_label = Label.new()
	_stage_label.text = "--"
	_stage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_label.clip_text = true
	_stage_label.add_theme_font_size_override("font_size", 15)
	_stage_label.add_theme_color_override("font_color", Color.WHITE)
	stage_hbox.add_child(_stage_label)

	_stage_dist_label = Label.new()
	_stage_dist_label.text = "-- m"
	_stage_dist_label.add_theme_font_size_override("font_size", 17)
	_stage_dist_label.add_theme_color_override("font_color", Color(0.404, 0.910, 0.976))
	stage_hbox.add_child(_stage_dist_label)

	# Live Stage Bay Checklist
	_checklist_panel = PanelContainer.new()
	_checklist_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chk_sb := _make_box(Color(0.020, 0.063, 0.094, 0.90), Color(0.176, 0.831, 0.749, 0.9), 2, 0, 12, 6)
	chk_sb.border_width_left = 2
	_checklist_panel.add_theme_stylebox_override("panel", chk_sb)
	stack.add_child(_checklist_panel)

	var chk_row := HBoxContainer.new()
	chk_row.alignment = BoxContainer.ALIGNMENT_CENTER
	chk_row.add_theme_constant_override("separation", 10)
	_checklist_panel.add_child(chk_row)

	_checklist_waiting_label = Label.new()
	_checklist_waiting_label.text = "STAGE BAY (0 WAITING)"
	_checklist_waiting_label.add_theme_font_size_override("font_size", 11)
	_checklist_waiting_label.add_theme_color_override("font_color", Color(0.369, 0.918, 0.831))
	chk_row.add_child(_checklist_waiting_label)

	_checklist_stop_label = Label.new()
	_checklist_stop_label.text = "○ STOP"
	_checklist_stop_label.add_theme_font_size_override("font_size", 11)
	chk_row.add_child(_checklist_stop_label)

	_checklist_doors_label = Label.new()
	_checklist_doors_label.text = "○ E DOORS"
	_checklist_doors_label.add_theme_font_size_override("font_size", 11)
	chk_row.add_child(_checklist_doors_label)

	# Live Boarding / Alighting progress bar
	_boarding_panel = PanelContainer.new()
	_boarding_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var brd_sb := _make_box(Color(0.024, 0.078, 0.059, 0.92), Color(0.204, 0.827, 0.600, 1.0), 2, 0, 12, 7)
	brd_sb.border_width_left = 2
	_boarding_panel.add_theme_stylebox_override("panel", brd_sb)
	stack.add_child(_boarding_panel)

	var brd_vbox := VBoxContainer.new()
	brd_vbox.add_theme_constant_override("separation", 4)
	_boarding_panel.add_child(brd_vbox)

	var brd_hdr := HBoxContainer.new()
	brd_vbox.add_child(brd_hdr)
	_boarding_title_label = Label.new()
	_boarding_title_label.text = "BOARDING AT FRONT DOOR"
	_boarding_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boarding_title_label.add_theme_font_size_override("font_size", 11)
	_boarding_title_label.add_theme_color_override("font_color", Color(0.431, 0.906, 0.718))
	brd_hdr.add_child(_boarding_title_label)

	_boarding_pct_label = Label.new()
	_boarding_pct_label.text = "0%"
	_boarding_pct_label.add_theme_font_size_override("font_size", 11)
	_boarding_pct_label.add_theme_color_override("font_color", Color(0.431, 0.906, 0.718))
	brd_hdr.add_child(_boarding_pct_label)

	_boarding_bar = ProgressBar.new()
	_boarding_bar.min_value = 0.0
	_boarding_bar.max_value = 100.0
	_boarding_bar.show_percentage = false
	_boarding_bar.custom_minimum_size = Vector2(0, 6)
	_boarding_bar.add_theme_stylebox_override("background", _make_box(Color(1, 1, 1, 0.12), Color(0, 0, 0, 0), 2, 0, 0, 0))
	_boarding_bar.add_theme_stylebox_override("fill", _make_box(Color(0.204, 0.827, 0.600), Color(0, 0, 0, 0), 2, 0, 0, 0))
	brd_vbox.add_child(_boarding_bar)

	# Fine Alert Banner
	_fine_banner = PanelContainer.new()
	_fine_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fine_sb := _make_box(Color(0.149, 0.031, 0.051, 0.94), Color(0.957, 0.247, 0.369, 1.0), 2, 0, 14, 8)
	fine_sb.border_width_left = 2
	_fine_banner.add_theme_stylebox_override("panel", fine_sb)
	stack.add_child(_fine_banner)

	_fine_label = Label.new()
	_fine_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fine_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fine_label.add_theme_font_size_override("font_size", 13)
	_fine_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.90))
	_fine_banner.add_child(_fine_label)

	# Toast Banner
	_toast_banner = PanelContainer.new()
	_toast_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_style = _make_box(Color(0.031, 0.051, 0.090, 0.90), Color(0.176, 0.831, 0.749, 1.0), 2, 0, 14, 6)
	_toast_style.border_width_left = 2
	_toast_banner.add_theme_stylebox_override("panel", _toast_style)
	stack.add_child(_toast_banner)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.add_theme_font_size_override("font_size", 12)
	_toast_label.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0))
	_toast_banner.add_child(_toast_label)


func _build_top_right_balance() -> void:
	var vbox := VBoxContainer.new()
	vbox.anchor_left = 1.0
	vbox.anchor_right = 1.0
	vbox.offset_left = -356
	vbox.offset_right = -16
	vbox.offset_top = 14
	vbox.offset_bottom = 220
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ui.add_child(vbox)

	_balance_panel = PanelContainer.new()
	_balance_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_balance_panel.add_theme_stylebox_override("panel", _make_box(Color(0.020, 0.035, 0.067, 0.82), Color(1, 1, 1, 0.10), 4, 1, 14, 8))
	vbox.add_child(_balance_panel)

	var bal_vbox := VBoxContainer.new()
	bal_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bal_vbox.add_theme_constant_override("separation", 2)
	_balance_panel.add_child(bal_vbox)

	var net_row := HBoxContainer.new()
	net_row.alignment = BoxContainer.ALIGNMENT_END
	net_row.add_theme_constant_override("separation", 8)
	bal_vbox.add_child(net_row)

	var net_tag := Label.new()
	net_tag.text = "NET"
	net_tag.add_theme_font_size_override("font_size", 10)
	net_tag.add_theme_color_override("font_color", Color(0.176, 0.831, 0.749))
	net_row.add_child(net_tag)

	_balance_label = Label.new()
	_balance_label.text = "KES 0"
	_balance_label.add_theme_font_size_override("font_size", 24)
	_balance_label.add_theme_color_override("font_color", Color.WHITE)
	net_row.add_child(_balance_label)

	_breakdown_label = Label.new()
	_breakdown_label.text = "Fares +0 · Fuel -0 · Fines -0"
	_breakdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_breakdown_label.add_theme_font_size_override("font_size", 11)
	_breakdown_label.add_theme_color_override("font_color", Color(0.82, 0.87, 0.93))
	bal_vbox.add_child(_breakdown_label)

	_cabin_label = Label.new()
	_cabin_label.text = "Seated 0/26 · Standing 0 · Total 0/40"
	_cabin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cabin_label.add_theme_font_size_override("font_size", 10)
	_cabin_label.add_theme_color_override("font_color", Color(0.76, 0.82, 0.90))
	bal_vbox.add_child(_cabin_label)

	_comfort_row_label = Label.new()
	_comfort_row_label.text = "Next Alight 0 · Comfort 100% · Loops 0"
	_comfort_row_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_comfort_row_label.add_theme_font_size_override("font_size", 10)
	_comfort_row_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600))
	bal_vbox.add_child(_comfort_row_label)

	# Slim Game Utility Bar
	var util_row := HBoxContainer.new()
	util_row.alignment = BoxContainer.ALIGNMENT_END
	util_row.add_theme_constant_override("separation", 4)
	vbox.add_child(util_row)

	var util_bg := Color(0.020, 0.035, 0.067, 0.80)
	var util_hov := Color(0.055, 0.090, 0.160, 0.92)
	var util_bdr := Color(1, 1, 1, 0.14)

	_cam_btn = Button.new()
	_cam_btn.text = "CAM"
	_cam_btn.custom_minimum_size = Vector2(46, 32)
	_style_button(_cam_btn, util_bg, util_hov, util_bdr, 10)
	_cam_btn.pressed.connect(_on_cam_btn_pressed)
	util_row.add_child(_cam_btn)

	_lights_btn = Button.new()
	_lights_btn.text = "LIGHTS"
	_lights_btn.custom_minimum_size = Vector2(54, 32)
	_style_button(_lights_btn, util_bg, util_hov, util_bdr, 10)
	_lights_btn.pressed.connect(_on_lights_btn_pressed)
	util_row.add_child(_lights_btn)

	_audio_btn = Button.new()
	_audio_btn.text = "AUDIO"
	_audio_btn.custom_minimum_size = Vector2(50, 32)
	_style_button(_audio_btn, util_bg, util_hov, util_bdr, 10)
	_audio_btn.pressed.connect(_on_audio_btn_pressed)
	util_row.add_child(_audio_btn)

	_hud_toggle_btn = Button.new()
	_hud_toggle_btn.text = "HUD"
	_hud_toggle_btn.custom_minimum_size = Vector2(44, 32)
	_style_button(_hud_toggle_btn, util_bg, util_hov, util_bdr, 10)
	_hud_toggle_btn.pressed.connect(_on_hud_collapse_pressed)
	util_row.add_child(_hud_toggle_btn)

	_touch_toggle_btn = Button.new()
	_touch_toggle_btn.text = "TOUCH"
	_touch_toggle_btn.toggle_mode = true
	_touch_toggle_btn.custom_minimum_size = Vector2(52, 32)
	_style_button(_touch_toggle_btn, util_bg, util_hov, util_bdr, 10)
	_touch_toggle_btn.toggled.connect(_on_touch_toggle_toggled)
	util_row.add_child(_touch_toggle_btn)

	_pause_btn = Button.new()
	_pause_btn.text = "PAUSE"
	_pause_btn.custom_minimum_size = Vector2(54, 32)
	_style_button(_pause_btn, Color(0.957, 0.247, 0.369, 0.20), Color(0.957, 0.247, 0.369, 0.36), Color(0.957, 0.247, 0.369, 0.65), 10)
	_pause_btn.add_theme_color_override("font_color", Color(0.992, 0.643, 0.686))
	_pause_btn.pressed.connect(_toggle_pause)
	util_row.add_child(_pause_btn)


func _build_telemetry_cluster() -> void:
	_telemetry_panel = PanelContainer.new()
	_telemetry_panel.name = "TelemetryCluster"
	_telemetry_panel.anchor_left = 0.5
	_telemetry_panel.anchor_right = 0.5
	_telemetry_panel.anchor_top = 1.0
	_telemetry_panel.anchor_bottom = 1.0
	_telemetry_panel.offset_left = -250
	_telemetry_panel.offset_right = 250
	_telemetry_panel.offset_top = -148
	_telemetry_panel.offset_bottom = -8
	_telemetry_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_telemetry_panel.add_theme_stylebox_override("panel", _make_box(Color(0.016, 0.031, 0.059, 0.84), Color(1, 1, 1, 0.10), 8, 1, 14, 8))
	_root_ui.add_child(_telemetry_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 4)
	main_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_telemetry_panel.add_child(main_vbox)

	_speed_arc = SpeedArcControl.new()
	_speed_arc.custom_minimum_size = Vector2(440, 32)
	_speed_arc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(_speed_arc)

	var mid_row := HBoxContainer.new()
	mid_row.add_theme_constant_override("separation", 14)
	mid_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(mid_row)

	# Speed + Circular NTSA Limit Sign
	var speed_box := HBoxContainer.new()
	speed_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_box.alignment = BoxContainer.ALIGNMENT_END
	speed_box.add_theme_constant_override("separation", 10)
	mid_row.add_child(speed_box)

	var num_unit := HBoxContainer.new()
	num_unit.add_theme_constant_override("separation", 5)
	speed_box.add_child(num_unit)

	_speed_label = Label.new()
	_speed_label.text = "0"
	_speed_label.custom_minimum_size = Vector2(54, 0)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_size_override("font_size", 36)
	_speed_label.add_theme_color_override("font_color", Color.WHITE)
	num_unit.add_child(_speed_label)

	var kmh_lbl := Label.new()
	kmh_lbl.text = "km/h"
	kmh_lbl.size_flags_vertical = Control.SIZE_SHRINK_END
	kmh_lbl.add_theme_font_size_override("font_size", 11)
	kmh_lbl.add_theme_color_override("font_color", Color(0.76, 0.82, 0.90))
	num_unit.add_child(kmh_lbl)

	_speed_limit_panel = PanelContainer.new()
	_speed_limit_panel.custom_minimum_size = Vector2(36, 36)
	_speed_limit_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_speed_limit_style = _make_box(Color(0.945, 0.961, 0.976), Color(0.957, 0.247, 0.369), 18, 3, 2, 2)
	_speed_limit_panel.add_theme_stylebox_override("panel", _speed_limit_style)
	speed_box.add_child(_speed_limit_panel)

	_speed_limit_label = Label.new()
	_speed_limit_label.text = "50"
	_speed_limit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_limit_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speed_limit_label.add_theme_font_size_override("font_size", 12)
	_speed_limit_label.add_theme_color_override("font_color", Color(0.05, 0.07, 0.11))
	_speed_limit_panel.add_child(_speed_limit_label)

	# Center Gear + RPM
	var gear_col := VBoxContainer.new()
	gear_col.alignment = BoxContainer.ALIGNMENT_CENTER
	gear_col.add_theme_constant_override("separation", 2)
	mid_row.add_child(gear_col)

	_gear_panel = PanelContainer.new()
	_gear_panel.custom_minimum_size = Vector2(46, 38)
	_gear_panel.add_theme_stylebox_override("panel", _make_box(Color(0.961, 0.620, 0.043, 0.16), Color(0.984, 0.749, 0.141, 0.65), 4, 1, 4, 2))
	gear_col.add_child(_gear_panel)

	_gear_label = Label.new()
	_gear_label.text = "N"
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_gear_label.add_theme_font_size_override("font_size", 20)
	_gear_panel.add_child(_gear_label)

	_rpm_label = Label.new()
	_rpm_label.text = "650 RPM"
	_rpm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rpm_label.add_theme_font_size_override("font_size", 9)
	_rpm_label.add_theme_color_override("font_color", Color(0.62, 0.69, 0.78))
	gear_col.add_child(_rpm_label)

	# Right 10-segment Diesel Fuel Bar
	var fuel_col := VBoxContainer.new()
	fuel_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fuel_col.alignment = BoxContainer.ALIGNMENT_CENTER
	fuel_col.add_theme_constant_override("separation", 5)
	mid_row.add_child(fuel_col)

	var fuel_hdr := HBoxContainer.new()
	fuel_col.add_child(fuel_hdr)
	var f_tag := Label.new()
	f_tag.text = "FUEL"
	f_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_tag.add_theme_font_size_override("font_size", 11)
	f_tag.add_theme_color_override("font_color", Color(0.86, 0.90, 0.95))
	fuel_hdr.add_child(f_tag)

	_fuel_label = Label.new()
	_fuel_label.text = "100%"
	_fuel_label.add_theme_font_size_override("font_size", 11)
	_fuel_label.add_theme_color_override("font_color", Color(0.431, 0.906, 0.718))
	fuel_hdr.add_child(_fuel_label)

	var seg_row := HBoxContainer.new()
	seg_row.add_theme_constant_override("separation", 3)
	fuel_col.add_child(seg_row)
	_fuel_segments.clear()
	for i in range(10):
		var seg := ColorRect.new()
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.custom_minimum_size = Vector2(0, 8)
		seg.color = Color(0.176, 0.831, 0.749)
		seg_row.add_child(seg)
		_fuel_segments.append(seg)

	# Bottom 4-column interactive strip
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 6)
	main_vbox.add_child(strip)

	_doors_btn = Button.new()
	_doors_btn.text = "DOORS CLOSED"
	_doors_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_doors_btn.custom_minimum_size = Vector2(0, 24)
	_style_button(_doors_btn, Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.10), 11)
	_doors_btn.pressed.connect(_on_doors_strip_pressed)
	strip.add_child(_doors_btn)

	_handbrake_btn = Button.new()
	_handbrake_btn.text = "BRAKE OFF"
	_handbrake_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_handbrake_btn.custom_minimum_size = Vector2(0, 24)
	_style_button(_handbrake_btn, Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.10), 11)
	_handbrake_btn.pressed.connect(_on_handbrake_strip_pressed)
	strip.add_child(_handbrake_btn)

	_pax_strip_label = Label.new()
	_pax_strip_label.text = "PAX 0/40"
	_pax_strip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pax_strip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pax_strip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pax_strip_label.add_theme_font_size_override("font_size", 11)
	_pax_strip_label.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98))
	strip.add_child(_pax_strip_label)

	_cmft_strip_label = Label.new()
	_cmft_strip_label.text = "CMFT 100%"
	_cmft_strip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmft_strip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cmft_strip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cmft_strip_label.add_theme_font_size_override("font_size", 11)
	_cmft_strip_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600))
	strip.add_child(_cmft_strip_label)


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
	left_pad.offset_left = 16
	left_pad.offset_right = 228
	left_pad.offset_top = -104
	left_pad.offset_bottom = -16
	left_pad.add_theme_constant_override("separation", 10)
	_touch_overlay.add_child(left_pad)

	left_pad.add_child(_make_touch_button("◀ LEFT", "steer_left", Vector2(98, 82), Color(0.020, 0.035, 0.067, 0.84), Color(1, 1, 1, 0.22)))
	left_pad.add_child(_make_touch_button("RIGHT ▶", "steer_right", Vector2(98, 82), Color(0.020, 0.035, 0.067, 0.84), Color(1, 1, 1, 0.22)))

	# Bottom-Right Aux & Pedals
	var right_vbox := VBoxContainer.new()
	right_vbox.anchor_left = 1.0
	right_vbox.anchor_right = 1.0
	right_vbox.anchor_top = 1.0
	right_vbox.anchor_bottom = 1.0
	right_vbox.offset_left = -384
	right_vbox.offset_right = -16
	right_vbox.offset_top = -142
	right_vbox.offset_bottom = -16
	right_vbox.add_theme_constant_override("separation", 8)
	_touch_overlay.add_child(right_vbox)

	var aux_row := HBoxContainer.new()
	aux_row.alignment = BoxContainer.ALIGNMENT_END
	aux_row.add_theme_constant_override("separation", 6)
	right_vbox.add_child(aux_row)

	aux_row.add_child(_make_touch_button("HBRAKE", "handbrake", Vector2(68, 38), Color(0.102, 0.078, 0.047, 0.88), Color(0.984, 0.749, 0.141, 0.45)))
	aux_row.add_child(_make_touch_button("DOORS", "toggle_doors", Vector2(64, 38), Color(0.047, 0.110, 0.082, 0.88), Color(0.204, 0.827, 0.600, 0.45)))
	aux_row.add_child(_make_touch_button("HORN", "horn", Vector2(58, 38), Color(0.020, 0.035, 0.067, 0.88), Color(1, 1, 1, 0.20)))
	aux_row.add_child(_make_touch_button("CAM", "switch_camera", Vector2(54, 38), Color(0.039, 0.086, 0.133, 0.88), Color(0.133, 0.827, 0.933, 0.45)))
	aux_row.add_child(_make_touch_button("LIGHTS", "toggle_lights", Vector2(64, 38), Color(0.090, 0.080, 0.035, 0.88), Color(0.984, 0.749, 0.141, 0.45)))

	var pedal_row := HBoxContainer.new()
	pedal_row.alignment = BoxContainer.ALIGNMENT_END
	pedal_row.add_theme_constant_override("separation", 10)
	right_vbox.add_child(pedal_row)

	pedal_row.add_child(_make_touch_button("BRAKE / REV", "brake_reverse", Vector2(118, 82), Color(0.157, 0.055, 0.075, 0.88), Color(0.984, 0.443, 0.522, 0.50)))
	pedal_row.add_child(_make_touch_button("THROTTLE", "throttle", Vector2(132, 82), Color(0.043, 0.145, 0.098, 0.88), Color(0.204, 0.827, 0.600, 0.50)))


func _build_pause_overlay() -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.name = "PauseOverlay"
	_pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.color = Color(0.012, 0.024, 0.047, 0.78)
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_ui.add_child(_pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(430, 0)
	var card_sb := _make_box(Color(0.027, 0.047, 0.086, 0.96), Color(1, 1, 1, 0.14), 4, 1, 0, 0)
	card_sb.border_width_top = 2
	card_sb.border_color = Color(0.176, 0.831, 0.749)
	card.add_theme_stylebox_override("panel", card_sb)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	card.add_child(vbox)

	var hdr_margin := MarginContainer.new()
	hdr_margin.add_theme_constant_override("margin_left", 24)
	hdr_margin.add_theme_constant_override("margin_right", 24)
	hdr_margin.add_theme_constant_override("margin_top", 18)
	hdr_margin.add_theme_constant_override("margin_bottom", 14)
	vbox.add_child(hdr_margin)

	var hdr_v := VBoxContainer.new()
	hdr_v.add_theme_constant_override("separation", 4)
	hdr_margin.add_child(hdr_v)

	var ops := Label.new()
	ops.text = "ROUTE 33 OPERATIONS"
	ops.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ops.add_theme_font_size_override("font_size", 10)
	ops.add_theme_color_override("font_color", Color(0.176, 0.831, 0.749))
	hdr_v.add_child(ops)

	var title := Label.new()
	title.text = "SHIFT PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color.WHITE)
	hdr_v.add_child(title)

	_pause_stage_label = Label.new()
	_pause_stage_label.text = "Active Stage: --"
	_pause_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_stage_label.add_theme_font_size_override("font_size", 12)
	_pause_stage_label.add_theme_color_override("font_color", Color(0.76, 0.82, 0.90))
	hdr_v.add_child(_pause_stage_label)

	# 3-Column Financial Summary
	var fin_panel := PanelContainer.new()
	fin_panel.add_theme_stylebox_override("panel", _make_box(Color(0.020, 0.035, 0.067, 1.0), Color(1, 1, 1, 0.10), 0, 1, 16, 12))
	vbox.add_child(fin_panel)

	var fin_v := VBoxContainer.new()
	fin_v.add_theme_constant_override("separation", 8)
	fin_panel.add_child(fin_v)

	var fin_grid := HBoxContainer.new()
	fin_v.add_child(fin_grid)

	var c1 := VBoxContainer.new()
	c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fin_grid.add_child(c1)
	var l1 := Label.new(); l1.text = "FARES"; l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l1.add_theme_font_size_override("font_size", 10); l1.add_theme_color_override("font_color", Color(0.60, 0.67, 0.76)); c1.add_child(l1)
	_pause_fares_label = Label.new(); _pause_fares_label.text = "+0"; _pause_fares_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _pause_fares_label.add_theme_font_size_override("font_size", 17); _pause_fares_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600)); c1.add_child(_pause_fares_label)

	var c2 := VBoxContainer.new()
	c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fin_grid.add_child(c2)
	var l2 := Label.new(); l2.text = "FUEL / FINES"; l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l2.add_theme_font_size_override("font_size", 10); l2.add_theme_color_override("font_color", Color(0.60, 0.67, 0.76)); c2.add_child(l2)
	_pause_costs_label = Label.new(); _pause_costs_label.text = "-0"; _pause_costs_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _pause_costs_label.add_theme_font_size_override("font_size", 17); _pause_costs_label.add_theme_color_override("font_color", Color(0.90, 0.93, 0.97)); c2.add_child(_pause_costs_label)

	var c3 := VBoxContainer.new()
	c3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fin_grid.add_child(c3)
	var l3 := Label.new(); l3.text = "NET KES"; l3.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l3.add_theme_font_size_override("font_size", 10); l3.add_theme_color_override("font_color", Color(0.60, 0.67, 0.76)); c3.add_child(l3)
	_pause_net_label = Label.new(); _pause_net_label.text = "0"; _pause_net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _pause_net_label.add_theme_font_size_override("font_size", 17); _pause_net_label.add_theme_color_override("font_color", Color(0.431, 0.906, 0.718)); c3.add_child(_pause_net_label)

	_pause_stats_label = Label.new()
	_pause_stats_label.text = "Carried: 0   ·   Comfort: 100%   ·   Loops: 0"
	_pause_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_stats_label.add_theme_font_size_override("font_size", 11)
	_pause_stats_label.add_theme_color_override("font_color", Color(0.65, 0.74, 0.84))
	fin_v.add_child(_pause_stats_label)

	var body_margin := MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 24)
	body_margin.add_theme_constant_override("margin_right", 24)
	body_margin.add_theme_constant_override("margin_top", 16)
	body_margin.add_theme_constant_override("margin_bottom", 22)
	vbox.add_child(body_margin)

	var body_v := VBoxContainer.new()
	body_v.add_theme_constant_override("separation", 10)
	body_margin.add_child(body_v)

	# Audio sliders
	var vol_panel := PanelContainer.new()
	vol_panel.add_theme_stylebox_override("panel", _make_box(Color(0.020, 0.035, 0.067, 0.95), Color(1, 1, 1, 0.10), 4, 1, 12, 8))
	body_v.add_child(vol_panel)

	var vol_v := VBoxContainer.new()
	vol_v.add_theme_constant_override("separation", 6)
	vol_panel.add_child(vol_v)

	var m_row := HBoxContainer.new()
	m_row.add_theme_constant_override("separation", 10)
	vol_v.add_child(m_row)
	var m_lbl := Label.new(); m_lbl.text = "Master Vol"; m_lbl.custom_minimum_size = Vector2(88, 0); m_lbl.add_theme_font_size_override("font_size", 12); m_row.add_child(m_lbl)
	_master_vol_slider = HSlider.new(); _master_vol_slider.min_value = 0.0; _master_vol_slider.max_value = 1.0; _master_vol_slider.step = 0.02; _master_vol_slider.value = 0.85; _master_vol_slider.focus_mode = Control.FOCUS_NONE; _master_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _master_vol_slider.value_changed.connect(_on_master_volume_changed); m_row.add_child(_master_vol_slider)
	_master_vol_val_label = Label.new(); _master_vol_val_label.text = "85%"; _master_vol_val_label.custom_minimum_size = Vector2(40, 0); _master_vol_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; _master_vol_val_label.add_theme_font_size_override("font_size", 12); m_row.add_child(_master_vol_val_label)

	var e_row := HBoxContainer.new()
	e_row.add_theme_constant_override("separation", 10)
	vol_v.add_child(e_row)
	var e_lbl := Label.new(); e_lbl.text = "Engine Vol"; e_lbl.custom_minimum_size = Vector2(88, 0); e_lbl.add_theme_font_size_override("font_size", 12); e_row.add_child(e_lbl)
	_engine_vol_slider = HSlider.new(); _engine_vol_slider.min_value = 0.0; _engine_vol_slider.max_value = 1.0; _engine_vol_slider.step = 0.02; _engine_vol_slider.value = 0.80; _engine_vol_slider.focus_mode = Control.FOCUS_NONE; _engine_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _engine_vol_slider.value_changed.connect(_on_engine_volume_changed); e_row.add_child(_engine_vol_slider)
	_engine_vol_val_label = Label.new(); _engine_vol_val_label.text = "80%"; _engine_vol_val_label.custom_minimum_size = Vector2(40, 0); _engine_vol_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; _engine_vol_val_label.add_theme_font_size_override("font_size", 12); e_row.add_child(_engine_vol_val_label)

	var resume_btn := Button.new()
	resume_btn.text = "▶   RESUME SHIFT"
	resume_btn.custom_minimum_size = Vector2(0, 44)
	_style_button(resume_btn, Color(0.063, 0.725, 0.506), Color(0.204, 0.827, 0.600), Color(0.063, 0.725, 0.506), 15)
	resume_btn.add_theme_color_override("font_color", Color(0.02, 0.04, 0.07))
	resume_btn.add_theme_color_override("font_hover_color", Color(0.02, 0.04, 0.07))
	resume_btn.pressed.connect(_on_resume_pressed)
	body_v.add_child(resume_btn)

	var end_btn := Button.new()
	end_btn.text = "END SHIFT & SAVE TO LEDGER"
	end_btn.custom_minimum_size = Vector2(0, 42)
	_style_button(end_btn, Color(0.024, 0.145, 0.196), Color(0.039, 0.212, 0.282), Color(0.133, 0.827, 0.933, 0.45), 13)
	end_btn.add_theme_color_override("font_color", Color(0.647, 0.953, 0.988))
	end_btn.pressed.connect(_on_end_shift_pressed)
	body_v.add_child(end_btn)

	var restart_btn := Button.new()
	restart_btn.text = "RESTART SHIFT"
	restart_btn.custom_minimum_size = Vector2(0, 42)
	_style_button(restart_btn, Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.16), 13)
	restart_btn.pressed.connect(_on_restart_shift_pressed)
	body_v.add_child(restart_btn)
