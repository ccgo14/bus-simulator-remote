extends VehicleBody3D

signal doors_toggled(open: bool)
signal horn_pressed
signal camera_changed(mode: String)

# Public contract properties (docs/interfaces.md)
var speed_kmh: float = 0.0
var gear: String = "N" # "D" | "N" | "R"
var fuel_percent: float = 100.0
var doors_open: bool = false
var handbrake_on: bool = false
var passengers_onboard: int = 0
var max_passengers: int = 40
var lights_on: bool = false
var current_rpm: float = 650.0

# Extended cabin & telemetry contract properties
var camera_mode: String = "chase" # "chase" | "cockpit" | "passenger"
var door_anim_progress: float = 0.0 # 0.0 closed .. 1.0 open
var longitudinal_accel_mps2: float = 0.0
var throttle_level: float = 0.0
var seat_capacity: int = 26
var standing_capacity: int = 14
var seated_count: int = 0
var standing_count: int = 0
var next_stop_alighting: int = 0
var comfort_rating: float = 100.0
var cabin_passengers_root: Node3D = null
var menu_mode: bool = false

# Tuned physics constants for 12,000 kg bus
const DRIVE_ENGINE_FORCE: float = 12000.0
const REVERSE_ENGINE_FORCE: float = 7000.0
const LIMP_ENGINE_FORCE: float = 4200.0
const MAX_BRAKE_FORCE: float = 420.0
const HANDBRAKE_FORCE: float = 650.0
const COAST_BRAKE_FORCE: float = 12.0
const MAX_FORWARD_KMH: float = 88.0
const MAX_REVERSE_KMH: float = 24.0
const LIMP_SPEED_KMH: float = 15.0
const FUEL_BURN_PER_SEC_FULL_THROTTLE: float = 0.20
const FUEL_BURN_IDLE_PER_SEC: float = 0.012
const STEER_SPEED_RAD: float = 1.8

const IDLE_RPM: float = 650.0
const MAX_RPM: float = 2250.0

# Door slide geometry (local +X curb side, slides along Z)
const FRONT_DOOR_CLOSED_Z: float = 2.85
const FRONT_DOOR_OPEN_Z: float = 1.82
const REAR_DOOR_CLOSED_Z: float = -1.25
const REAR_DOOR_OPEN_Z: float = -2.28
const CABIN_FLOOR_Y: float = 1.04

# Chase camera offsets relative to bus (+Z forward)
const CHASE_CAM_BACK_DIST: float = 10.8
const CHASE_CAM_HEIGHT: float = 4.5
const CHASE_CAM_LOOK_AHEAD: float = 4.2
const CHASE_CAM_LOOK_HEIGHT: float = 1.6

const WHEEL_GLB_PATH: String = "res://assets/kenney/car_kit/wheel-truck.glb"
const WHEEL_GLB_FALLBACK: String = "res://assets/kenney/car_kit/wheel-default.glb"
const WHEEL_GLB_DIAMETER: float = 0.60
const BASE_FOV: float = 65.0
const MAX_FOV: float = 76.0
const INTERIOR_FOV: float = 72.0
const STEER_WHEEL_POS: Vector3 = Vector3(-0.68, 2.02, 4.25)

# Real MAN SG 220 OGG audio paths (with WAV fallbacks)
const AUDIO_ENGINE_IDLE: String = "res://assets/audio/engine_idle.ogg"
const AUDIO_ENGINE_CRUISE: String = "res://assets/audio/engine_cruise.ogg"
const AUDIO_ENGINE_REV_HIGH: String = "res://assets/audio/engine_rev_high.ogg"
const AUDIO_ENGINE_BLIP: String = "res://assets/audio/engine_blip.ogg"
const AUDIO_AIR_BRAKE: String = "res://assets/audio/air_brake.ogg"
const AUDIO_DOOR_HISS: String = "res://assets/audio/door_hiss.ogg"
const AUDIO_HORN: String = "res://assets/audio/bus_horn.ogg"
const AUDIO_CITY_AMBIENCE: String = "res://assets/audio/city_ambience.ogg"

const FALLBACK_ENGINE_IDLE: String = "res://assets/audio/engine_idle.wav"
const FALLBACK_ENGINE_REV: String = "res://assets/audio/engine_rev.wav"
const FALLBACK_AIR_BRAKE: String = "res://assets/audio/air_brake.wav"
const FALLBACK_DOOR_HISS: String = "res://assets/audio/door_hiss.wav"
const FALLBACK_HORN: String = "res://assets/audio/bus_horn.wav"
const FALLBACK_CITY_AMBIENCE: String = "res://assets/audio/city_ambience.wav"

@onready var front_door: MeshInstance3D = get_node_or_null("Body/Doors/FrontDoor")
@onready var rear_door: MeshInstance3D = get_node_or_null("Body/Doors/RearDoor")
@onready var headlight_left: SpotLight3D = get_node_or_null("Lights/HeadlightLeft")
@onready var headlight_right: SpotLight3D = get_node_or_null("Lights/HeadlightRight")
@onready var headlight_lens_left: MeshInstance3D = get_node_or_null("Body/HeadlightLensLeft")
@onready var taillight_left: MeshInstance3D = get_node_or_null("Body/TaillightLeft")
@onready var chase_camera: Camera3D = get_node_or_null("ChaseCamera")
@onready var cockpit_camera: Camera3D = get_node_or_null("CockpitCamera")
@onready var passenger_camera: Camera3D = get_node_or_null("PassengerCamera")

var _door_tween: Tween = null
var _ambience_tween: Tween = null
var _horn_timer: float = 0.0
var _prev_throttle_input: float = 0.0
var _prev_forward_speed_mps: float = 0.0
var _is_braking: bool = false
var _headlight_mat: StandardMaterial3D = null
var _taillight_mat: StandardMaterial3D = null
var _prev_actions: Dictionary = {}
var _blob_shadow: MeshInstance3D = null
var _steering_wheel_spinner: Node3D = null
var _steering_wheel_angle: float = 0.0
var _vib_time: float = 0.0

var _seat_slots: Array[Dictionary] = []
var _stand_slots: Array[Dictionary] = []
var _cabin_waypoints: Dictionary = {}

var _engine_lpf: AudioEffectLowPassFilter = null
var _engine_idle_player: AudioStreamPlayer = null
var _engine_cruise_player: AudioStreamPlayer = null
var _engine_rev_player: AudioStreamPlayer = null
var _engine_blip_player: AudioStreamPlayer = null
var _air_brake_player: AudioStreamPlayer = null
var _door_hiss_player: AudioStreamPlayer = null
var _horn_player: AudioStreamPlayer = null
var _ambience_player: AudioStreamPlayer = null

var _air_brake_cooldown: float = 0.0
var _blip_cooldown: float = 0.0
var _was_above_brake_speed: bool = false
var _auto_gear: int = 1
var _shift_drop_timer: float = 0.0
var _governor_phase: float = 0.0
var _lpf_cutoff_smooth: float = 1200.0


func _ready() -> void:
	if menu_mode:
		if is_in_group("player_bus"):
			remove_from_group("player_bus")
	elif not is_in_group("player_bus"):
		add_to_group("player_bus")

	mass = 12000.0
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.4, 0.0)

	if headlight_lens_left != null:
		_headlight_mat = headlight_lens_left.get_active_material(0) as StandardMaterial3D
	if taillight_left != null:
		_taillight_mat = taillight_left.get_active_material(0) as StandardMaterial3D

	set_lights_enabled(lights_on)
	_update_taillight_visuals(false)

	_setup_blob_shadow()
	_setup_kenney_wheels()
	_setup_steering_wheel()
	_setup_bus_details()
	_setup_cabin_interior()
	_setup_audio_rig()

	_apply_active_camera()


func _process(delta: float) -> void:
	if not menu_mode:
		_handle_discrete_inputs()
	if _horn_timer > 0.0:
		_horn_timer = maxf(0.0, _horn_timer - delta)
	_vib_time += delta
	if not menu_mode:
		_update_chase_camera(delta)
		_update_camera_juice(delta)
	_update_blob_shadow()
	_update_steering_wheel(delta)
	_update_horn_audio()


func _physics_process(delta: float) -> void:
	var target_door_prog: float = 1.0 if doors_open else 0.0
	door_anim_progress = move_toward(door_anim_progress, target_door_prog, delta / 0.45)

	if menu_mode:
		engine_force = 0.0
		brake = HANDBRAKE_FORCE
		speed_kmh = 0.0
		throttle_level = 0.0
		longitudinal_accel_mps2 = 0.0
		_prev_forward_speed_mps = 0.0
		current_rpm = IDLE_RPM
		return

	var throttle_input: float = _get_action_strength(&"throttle")
	var brake_input: float = _get_action_strength(&"brake_reverse")
	var steer_input: float = _get_action_strength(&"steer_left") - _get_action_strength(&"steer_right")

	var forward_dir: Vector3 = global_basis.z
	var forward_speed_mps: float = linear_velocity.dot(forward_dir)
	var raw_accel: float = (forward_speed_mps - _prev_forward_speed_mps) / maxf(delta, 0.001)
	longitudinal_accel_mps2 = lerpf(longitudinal_accel_mps2, clampf(raw_accel, -25.0, 25.0), 1.0 - exp(-10.0 * delta))
	_prev_forward_speed_mps = forward_speed_mps

	speed_kmh = linear_velocity.length() * 3.6
	throttle_level = throttle_input

	if _air_brake_cooldown > 0.0:
		_air_brake_cooldown = maxf(0.0, _air_brake_cooldown - delta)
	if _blip_cooldown > 0.0:
		_blip_cooldown = maxf(0.0, _blip_cooldown - delta)
	if _shift_drop_timer > 0.0:
		_shift_drop_timer = maxf(0.0, _shift_drop_timer - delta)
	if speed_kmh > 15.0:
		_was_above_brake_speed = true

	# Speed-sensitive steering (positive steering turns +Z toward +X, i.e. left)
	var max_steer: float = lerpf(0.45, 0.14, clampf(speed_kmh / 70.0, 0.0, 1.0))
	steering = move_toward(steering, steer_input * max_steer, STEER_SPEED_RAD * delta)

	var applied_engine: float = 0.0
	var applied_brake: float = 0.0
	_is_braking = false

	if handbrake_on:
		applied_engine = 0.0
		applied_brake = HANDBRAKE_FORCE
		_is_braking = true
	elif brake_input > 0.05:
		if forward_speed_mps > 0.8 or (gear == "D" and forward_speed_mps > 0.35):
			applied_engine = 0.0
			applied_brake = MAX_BRAKE_FORCE * brake_input
			_is_braking = true
		else:
			if doors_open:
				applied_engine = 0.0
				applied_brake = MAX_BRAKE_FORCE * brake_input
				_is_braking = true
			else:
				gear = "R"
				if speed_kmh < MAX_REVERSE_KMH:
					applied_engine = -REVERSE_ENGINE_FORCE * brake_input
				else:
					applied_engine = 0.0
				applied_brake = 0.0
	elif throttle_input > 0.05:
		if gear == "R" and forward_speed_mps < -0.8:
			applied_engine = 0.0
			applied_brake = MAX_BRAKE_FORCE * throttle_input
			_is_braking = true
		else:
			if doors_open:
				applied_engine = 0.0
				applied_brake = COAST_BRAKE_FORCE
			else:
				gear = "D"
				if fuel_percent <= 0.0:
					if speed_kmh < LIMP_SPEED_KMH:
						applied_engine = LIMP_ENGINE_FORCE * throttle_input
					else:
						applied_engine = 0.0
						applied_brake = COAST_BRAKE_FORCE * 2.0
				else:
					if speed_kmh < MAX_FORWARD_KMH:
						applied_engine = DRIVE_ENGINE_FORCE * throttle_input
					else:
						applied_engine = 0.0
				applied_brake = 0.0
	else:
		applied_engine = 0.0
		applied_brake = COAST_BRAKE_FORCE

	engine_force = applied_engine
	brake = applied_brake
	var brake_lit: bool = _is_braking or brake_input > 0.05 or handbrake_on
	_update_taillight_visuals(brake_lit)

	if _was_above_brake_speed and speed_kmh < 3.5 and (_is_braking or handbrake_on):
		_play_air_brake()
		_was_above_brake_speed = false

	_update_rpm_and_engine_audio(delta, throttle_input)

	var load_factor: float = clampf((current_rpm - IDLE_RPM) / (MAX_RPM - IDLE_RPM), 0.15, 1.0)
	var active_throttle: float = throttle_input if fuel_percent > 0.0 else 0.0
	fuel_percent = maxf(0.0, fuel_percent - (FUEL_BURN_IDLE_PER_SEC + FUEL_BURN_PER_SEC_FULL_THROTTLE * active_throttle * load_factor) * delta)
	_prev_throttle_input = throttle_input


func set_menu_mode(enabled: bool) -> void:
	menu_mode = enabled
	if enabled:
		if is_in_group("player_bus"):
			remove_from_group("player_bus")
		if chase_camera != null:
			chase_camera.current = false
		if cockpit_camera != null:
			cockpit_camera.current = false
		if passenger_camera != null:
			passenger_camera.current = false
		for p: AudioStreamPlayer in [_engine_idle_player, _engine_cruise_player, _engine_rev_player, _ambience_player]:
			if p != null and p.playing:
				p.stop()
	else:
		if not is_in_group("player_bus"):
			add_to_group("player_bus")
		_apply_active_camera()


func refuel(amount_percent: float) -> float:
	if amount_percent <= 0.0:
		return 0.0
	var prev: float = fuel_percent
	fuel_percent = minf(100.0, fuel_percent + amount_percent)
	return fuel_percent - prev


func set_lights_enabled(on: bool) -> void:
	lights_on = on
	if headlight_left != null:
		headlight_left.visible = on
	if headlight_right != null:
		headlight_right.visible = on
	if _headlight_mat != null:
		_headlight_mat.emission_enabled = on
		_headlight_mat.emission = Color(1.0, 0.96, 0.82)
		_headlight_mat.emission_energy_multiplier = 3.5 if on else 0.0
	_update_taillight_visuals(_is_braking or handbrake_on)


func toggle_lights() -> void:
	set_lights_enabled(not lights_on)


func toggle_handbrake() -> void:
	handbrake_on = not handbrake_on
	if handbrake_on:
		_play_air_brake()


func toggle_doors() -> void:
	doors_open = not doors_open
	doors_toggled.emit(doors_open)

	if _door_hiss_player != null and _door_hiss_player.stream != null:
		_door_hiss_player.play()

	if _ambience_player != null:
		if _ambience_tween != null and _ambience_tween.is_valid():
			_ambience_tween.kill()
		_ambience_tween = create_tween()
		var target_db: float = -9.0 if doors_open else -18.0
		_ambience_tween.tween_property(_ambience_player, "volume_db", target_db, 0.45)

	var target_front_z: float = FRONT_DOOR_OPEN_Z if doors_open else FRONT_DOOR_CLOSED_Z
	var target_rear_z: float = REAR_DOOR_OPEN_Z if doors_open else REAR_DOOR_CLOSED_Z
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	if front_door == null and rear_door == null:
		return
	_door_tween = create_tween()
	_door_tween.set_parallel(true)
	if front_door != null:
		_door_tween.tween_property(front_door, "position:z", target_front_z, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if rear_door != null:
		_door_tween.tween_property(rear_door, "position:z", target_rear_z, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func cycle_camera() -> String:
	var order: Array[String] = ["chase", "cockpit", "passenger"]
	var idx := order.find(camera_mode)
	camera_mode = order[(idx + 1) % order.size()]
	_apply_active_camera()
	camera_changed.emit(camera_mode)
	return camera_mode


func _apply_active_camera() -> void:
	if menu_mode:
		return
	match camera_mode:
		"cockpit":
			if cockpit_camera != null:
				cockpit_camera.fov = INTERIOR_FOV
				cockpit_camera.current = true
			if chase_camera != null:
				chase_camera.current = false
			if passenger_camera != null:
				passenger_camera.current = false
		"passenger":
			if passenger_camera != null:
				passenger_camera.fov = INTERIOR_FOV
				passenger_camera.current = true
			if chase_camera != null:
				chase_camera.current = false
			if cockpit_camera != null:
				cockpit_camera.current = false
		_:
			camera_mode = "chase"
			if chase_camera != null:
				chase_camera.top_level = true
				chase_camera.fov = BASE_FOV
				_snap_chase_camera()
				chase_camera.current = true
			if cockpit_camera != null:
				cockpit_camera.current = false
			if passenger_camera != null:
				passenger_camera.current = false


func get_auto_gear_label() -> String:
	if gear == "D":
		return "D%d" % _auto_gear
	return gear


func get_cabin_seat_anchors() -> Array[Dictionary]:
	return _seat_slots


func get_cabin_stand_anchors() -> Array[Dictionary]:
	return _stand_slots


func get_cabin_waypoints() -> Dictionary:
	return _cabin_waypoints


func _handle_discrete_inputs() -> void:
	if _is_action_just_pressed(&"handbrake"):
		toggle_handbrake()

	if _is_action_just_pressed(&"toggle_doors"):
		toggle_doors()

	if _is_action_just_pressed(&"switch_camera"):
		cycle_camera()

	if _is_action_just_pressed(&"toggle_lights"):
		toggle_lights()

	if _is_action_just_pressed(&"horn"):
		_horn_timer = 0.22
		horn_pressed.emit()


func _get_action_strength(action: StringName) -> float:
	if not InputMap.has_action(action):
		return 0.0
	return Input.get_action_strength(action)


func _is_action_just_pressed(action: StringName) -> bool:
	if not InputMap.has_action(action):
		return false
	var pressed: bool = Input.is_action_pressed(action)
	var was_pressed: bool = bool(_prev_actions.get(action, false))
	_prev_actions[action] = pressed
	if Input.is_action_just_pressed(action):
		return true
	return pressed and not was_pressed


func _update_taillight_visuals(braking: bool) -> void:
	if _taillight_mat == null:
		return
	if braking:
		_taillight_mat.emission_enabled = true
		_taillight_mat.emission = Color(1.0, 0.14, 0.08)
		_taillight_mat.emission_energy_multiplier = 5.0
	elif lights_on:
		_taillight_mat.emission_enabled = true
		_taillight_mat.emission = Color(0.90, 0.08, 0.05)
		_taillight_mat.emission_energy_multiplier = 0.85
	else:
		_taillight_mat.emission_enabled = true
		_taillight_mat.emission = Color(0.65, 0.06, 0.04)
		_taillight_mat.emission_energy_multiplier = 0.35


func _setup_blob_shadow() -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.0, 0.0, 0.0, 0.48)
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var shadow := MeshInstance3D.new()
	shadow.name = "BlobShadow"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.74, 10.0)
	shadow.mesh = quad
	shadow.material_override = mat
	shadow.top_level = true
	add_child(shadow)
	_blob_shadow = shadow
	_update_blob_shadow()


func _update_blob_shadow() -> void:
	if _blob_shadow == null or not is_instance_valid(_blob_shadow):
		return
	var flat_fwd: Vector3 = global_basis.z
	flat_fwd.y = 0.0
	var yaw: float = 0.0
	if flat_fwd.length_squared() > 0.0001:
		flat_fwd = flat_fwd.normalized()
		yaw = atan2(flat_fwd.x, flat_fwd.z)
	_blob_shadow.global_position = Vector3(global_position.x, 0.05, global_position.z)
	_blob_shadow.global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5)


func _setup_kenney_wheels() -> void:
	var wheel_path: String = WHEEL_GLB_PATH
	if not ResourceLoader.exists(wheel_path):
		wheel_path = WHEEL_GLB_FALLBACK
	if not ResourceLoader.exists(wheel_path):
		return
	var packed := load(wheel_path) as PackedScene
	if packed == null:
		return

	var wheel_names: Array[String] = ["WheelFrontLeft", "WheelFrontRight", "WheelRearLeft", "WheelRearRight"]
	for wname in wheel_names:
		var wheel_node := get_node_or_null(wname) as VehicleWheel3D
		if wheel_node == null:
			continue
		var old_mesh := wheel_node.get_node_or_null("WheelMesh") as MeshInstance3D
		if old_mesh != null:
			old_mesh.visible = false
		var inst := packed.instantiate() as Node3D
		if inst == null:
			continue
		inst.name = "KenneyWheel"
		var scale_factor: float = (2.0 * wheel_node.wheel_radius) / WHEEL_GLB_DIAMETER
		inst.scale = Vector3.ONE * scale_factor
		if wheel_node.position.x < 0.0:
			inst.rotation = Vector3(0.0, PI, 0.0)
		wheel_node.add_child(inst)


func _setup_steering_wheel() -> void:
	var pivot := Node3D.new()
	pivot.name = "SteeringWheelPivot"
	pivot.position = STEER_WHEEL_POS
	pivot.rotation = Vector3(deg_to_rad(65.0), 0.0, 0.0)
	add_child(pivot)

	var spinner := Node3D.new()
	spinner.name = "WheelSpinner"
	pivot.add_child(spinner)
	_steering_wheel_spinner = spinner

	var wheel_mat := StandardMaterial3D.new()
	wheel_mat.albedo_color = Color(0.10, 0.11, 0.13)
	wheel_mat.roughness = 0.55

	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.17
	torus.outer_radius = 0.21
	torus.rings = 16
	torus.ring_segments = 6
	rim.mesh = torus
	rim.material_override = wheel_mat
	spinner.add_child(rim)

	var hub := MeshInstance3D.new()
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.055
	hub_mesh.bottom_radius = 0.055
	hub_mesh.height = 0.04
	hub_mesh.radial_segments = 10
	hub.mesh = hub_mesh
	hub.material_override = wheel_mat
	spinner.add_child(hub)

	var spoke_h := MeshInstance3D.new()
	var spoke_h_box := BoxMesh.new()
	spoke_h_box.size = Vector3(0.36, 0.025, 0.032)
	spoke_h.mesh = spoke_h_box
	spoke_h.material_override = wheel_mat
	spinner.add_child(spoke_h)

	var spoke_v := MeshInstance3D.new()
	var spoke_v_box := BoxMesh.new()
	spoke_v_box.size = Vector3(0.032, 0.025, 0.18)
	spoke_v.mesh = spoke_v_box
	spoke_v.material_override = wheel_mat
	spoke_v.position = Vector3(0.0, 0.0, 0.09)
	spinner.add_child(spoke_v)


func _setup_bus_details() -> void:
	var body := get_node_or_null("Body") as Node3D
	if body == null:
		return

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.11, 0.12, 0.14)
	trim_mat.roughness = 0.55
	trim_mat.metallic = 0.15

	var ac_mat := StandardMaterial3D.new()
	ac_mat.albedo_color = Color(0.92, 0.93, 0.95)
	ac_mat.metallic = 0.22
	ac_mat.roughness = 0.25
	ac_mat.clearcoat_enabled = true
	ac_mat.clearcoat = 0.55

	var mirror_glass_mat := StandardMaterial3D.new()
	mirror_glass_mat.albedo_color = Color(0.75, 0.80, 0.85)
	mirror_glass_mat.metallic = 0.92
	mirror_glass_mat.roughness = 0.05

	for side_cfg in [
		{"name": "SideMirrorLeft", "x": 1.32, "arm_x": 1.24},
		{"name": "SideMirrorRight", "x": -1.32, "arm_x": -1.24},
	]:
		var mirror_root := Node3D.new()
		mirror_root.name = str(side_cfg["name"])
		body.add_child(mirror_root)

		var arm := MeshInstance3D.new()
		var arm_box := BoxMesh.new()
		arm_box.size = Vector3(0.24, 0.06, 0.06)
		arm.mesh = arm_box
		arm.material_override = trim_mat
		arm.position = Vector3(float(side_cfg["arm_x"]), 2.38, 4.65)
		mirror_root.add_child(arm)

		var housing := MeshInstance3D.new()
		var housing_box := BoxMesh.new()
		housing_box.size = Vector3(0.14, 0.34, 0.12)
		housing.mesh = housing_box
		housing.material_override = trim_mat
		housing.position = Vector3(float(side_cfg["x"]), 2.30, 4.70)
		mirror_root.add_child(housing)

		var glass := MeshInstance3D.new()
		var glass_box := BoxMesh.new()
		glass_box.size = Vector3(0.11, 0.28, 0.02)
		glass.mesh = glass_box
		glass.material_override = mirror_glass_mat
		glass.position = Vector3(float(side_cfg["x"]), 2.30, 4.63)
		mirror_root.add_child(glass)

	var ac_unit := Node3D.new()
	ac_unit.name = "RoofACUnit"
	ac_unit.position = Vector3(0.0, 3.31, 0.4)
	body.add_child(ac_unit)

	var ac_body := MeshInstance3D.new()
	var ac_box := BoxMesh.new()
	ac_box.size = Vector3(1.65, 0.26, 2.8)
	ac_body.mesh = ac_box
	ac_body.material_override = ac_mat
	ac_unit.add_child(ac_body)

	var grille_box := BoxMesh.new()
	grille_box.size = Vector3(1.25, 0.04, 0.95)
	for gz in [-0.72, 0.72]:
		var grille := MeshInstance3D.new()
		grille.mesh = grille_box
		grille.material_override = trim_mat
		grille.position = Vector3(0.0, 0.14, gz)
		ac_unit.add_child(grille)

	var arch_top_box := BoxMesh.new()
	arch_top_box.size = Vector3(0.14, 0.10, 1.12)
	var arch_leg_box := BoxMesh.new()
	arch_leg_box.size = Vector3(0.14, 0.42, 0.10)
	for arch_cfg in [
		{"name": "WheelArchFL", "x": 1.19, "z": 3.1},
		{"name": "WheelArchFR", "x": -1.19, "z": 3.1},
		{"name": "WheelArchRL", "x": 1.19, "z": -2.9},
		{"name": "WheelArchRR", "x": -1.19, "z": -2.9},
	]:
		var arch := Node3D.new()
		arch.name = str(arch_cfg["name"])
		arch.position = Vector3(float(arch_cfg["x"]), 1.24, float(arch_cfg["z"]))
		body.add_child(arch)

		var top_bar := MeshInstance3D.new()
		top_bar.mesh = arch_top_box
		top_bar.material_override = trim_mat
		arch.add_child(top_bar)

		for lz in [-0.52, 0.52]:
			var leg := MeshInstance3D.new()
			leg.mesh = arch_leg_box
			leg.material_override = trim_mat
			leg.position = Vector3(0.0, -0.22, lz)
			arch.add_child(leg)


func _setup_cabin_interior() -> void:
	var body := get_node_or_null("Body") as Node3D
	if body == null:
		body = self

	cabin_passengers_root = Node3D.new()
	cabin_passengers_root.name = "BusCabinPassengers"
	body.add_child(cabin_passengers_root)

	# Build batched interior meshes (floor, vinyl seats, chrome rails/poles, steel dashboard/frames)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.38, 0.25, 0.15)
	floor_mat.roughness = 0.82

	var vinyl_mat := StandardMaterial3D.new()
	vinyl_mat.albedo_color = Color(0.12, 0.36, 0.24)
	vinyl_mat.roughness = 0.55

	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = Color(0.84, 0.87, 0.90)
	chrome_mat.metallic = 0.85
	chrome_mat.roughness = 0.22

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.14, 0.16, 0.19)
	steel_mat.roughness = 0.68
	steel_mat.metallic = 0.20

	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "CabinWoodFloor"
	var floor_box := BoxMesh.new()
	floor_box.size = Vector3(2.18, 0.05, 9.36)
	floor_mi.mesh = floor_box
	floor_mi.material_override = floor_mat
	floor_mi.position = Vector3(0.0, 1.015, -0.02)
	body.add_child(floor_mi)

	var vinyl_st := SurfaceTool.new()
	vinyl_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var chrome_st := SurfaceTool.new()
	chrome_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel_st := SurfaceTool.new()
	steel_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# RHD Driver dashboard & engine console (stay below y = 1.90 so CockpitCamera has clear view)
	_append_box(steel_st, Vector3(0.0, 1.38, 4.42), Vector3(2.14, 0.68, 0.56))
	_append_box(steel_st, Vector3(-0.68, 1.80, 4.46), Vector3(0.76, 0.18, 0.32))
	_append_box(steel_st, Vector3(-0.68, 1.24, 3.55), Vector3(0.36, 0.40, 0.36))
	_append_box(vinyl_st, Vector3(-0.68, 1.50, 3.55), Vector3(0.52, 0.12, 0.50))
	_append_box(vinyl_st, Vector3(-0.68, 1.84, 3.31), Vector3(0.52, 0.60, 0.11))

	# Overhead longitudinal chrome grab rails & vertical stanchions
	for rx: float in [-0.42, 0.42]:
		_append_box(chrome_st, Vector3(rx, 2.74, -0.3), Vector3(0.035, 0.035, 7.2))
		for sz: float in [-3.4, -1.4, 0.6, 2.6]:
			_append_box(chrome_st, Vector3(rx, 2.86, sz), Vector3(0.03, 0.24, 0.03))
	for pole_pt: Vector2 in [
		Vector2(0.42, 2.15),
		Vector2(0.42, 0.55),
		Vector2(0.42, -1.85),
		Vector2(-0.42, 2.15),
		Vector2(-0.42, -1.10),
		Vector2(0.0, -3.75),
	]:
		_append_box(chrome_st, Vector3(pole_pt.x, 1.98, pole_pt.y), Vector3(0.038, 1.88, 0.038))

	# Bench seats: 7 driver side (-X), 4 curb side (+X, leaving door stepwells clear), 1 rear 4-seater
	var driver_bench_zs: Array[float] = [2.35, 1.45, 0.55, -0.35, -1.25, -2.15, -3.05]
	for sz in driver_bench_zs:
		_add_bench_to_builders(vinyl_st, chrome_st, steel_st, Vector3(-0.74, CABIN_FLOOR_Y, sz), 0.76)

	var curb_bench_zs: Array[float] = [1.45, 0.55, -0.25, -2.55]
	for sz in curb_bench_zs:
		_add_bench_to_builders(vinyl_st, chrome_st, steel_st, Vector3(0.74, CABIN_FLOOR_Y, sz), 0.76)

	_add_bench_to_builders(vinyl_st, chrome_st, steel_st, Vector3(0.0, CABIN_FLOOR_Y, -4.15), 2.08)

	_commit_interior_mesh(body, vinyl_st, "CabinSeatsVinyl", vinyl_mat)
	_commit_interior_mesh(body, chrome_st, "CabinChromeRails", chrome_mat)
	_commit_interior_mesh(body, steel_st, "CabinSteelFrames", steel_mat)

	# 26 Seated anchors (window seats first for strong exterior silhouette, then aisle seats, then rear bench)
	_seat_slots.clear()
	var window_pairs: Array[Vector2] = [
		Vector2(0.90, 1.45),
		Vector2(-0.90, 2.35),
		Vector2(0.90, 0.55),
		Vector2(-0.90, 1.45),
		Vector2(0.90, -0.25),
		Vector2(-0.90, 0.55),
		Vector2(0.90, -2.55),
		Vector2(-0.90, -0.35),
		Vector2(-0.90, -1.25),
		Vector2(-0.90, -2.15),
		Vector2(-0.90, -3.05),
	]
	for wp in window_pairs:
		_seat_slots.append({"pos": Vector3(wp.x, CABIN_FLOOR_Y, wp.y + 0.04), "yaw": 0.0, "window": true})

	var aisle_pairs: Array[Vector2] = [
		Vector2(0.54, 1.45),
		Vector2(-0.54, 2.35),
		Vector2(0.54, 0.55),
		Vector2(-0.54, 1.45),
		Vector2(0.54, -0.25),
		Vector2(-0.54, 0.55),
		Vector2(0.54, -2.55),
		Vector2(-0.54, -0.35),
		Vector2(-0.54, -1.25),
		Vector2(-0.54, -2.15),
		Vector2(-0.54, -3.05),
	]
	for ap in aisle_pairs:
		_seat_slots.append({"pos": Vector3(ap.x, CABIN_FLOOR_Y, ap.y + 0.04), "yaw": 0.0, "window": false})

	for rx: float in [0.78, -0.78, 0.26, -0.26]:
		_seat_slots.append({"pos": Vector3(rx, CABIN_FLOOR_Y, -4.11), "yaw": 0.0, "window": absf(rx) > 0.5})

	# 14 Standing grab-pole aisle slots (front-to-back so PassengerCamera stays clear until high occupancy)
	_stand_slots = [
		{"pos": Vector3(0.24, CABIN_FLOOR_Y, 2.05), "yaw": -0.45, "grab_hand": "right"},
		{"pos": Vector3(-0.15, CABIN_FLOOR_Y, 1.85), "yaw": 0.35, "grab_hand": "left"},
		{"pos": Vector3(0.22, CABIN_FLOOR_Y, 1.35), "yaw": -0.50, "grab_hand": "right"},
		{"pos": Vector3(-0.16, CABIN_FLOOR_Y, 0.95), "yaw": 0.42, "grab_hand": "left"},
		{"pos": Vector3(0.16, CABIN_FLOOR_Y, 0.45), "yaw": -0.32, "grab_hand": "right"},
		{"pos": Vector3(-0.16, CABIN_FLOOR_Y, 0.05), "yaw": 0.48, "grab_hand": "left"},
		{"pos": Vector3(0.15, CABIN_FLOOR_Y, -0.45), "yaw": -0.40, "grab_hand": "right"},
		{"pos": Vector3(-0.15, CABIN_FLOOR_Y, -0.90), "yaw": 0.36, "grab_hand": "left"},
		{"pos": Vector3(0.16, CABIN_FLOOR_Y, -1.45), "yaw": -0.44, "grab_hand": "right"},
		{"pos": Vector3(-0.16, CABIN_FLOOR_Y, -1.90), "yaw": 0.40, "grab_hand": "left"},
		{"pos": Vector3(0.22, CABIN_FLOOR_Y, -2.35), "yaw": -0.38, "grab_hand": "right"},
		{"pos": Vector3(-0.20, CABIN_FLOOR_Y, -2.95), "yaw": 0.40, "grab_hand": "left"},
		{"pos": Vector3(0.18, CABIN_FLOOR_Y, -3.35), "yaw": -0.35, "grab_hand": "right"},
		{"pos": Vector3(-0.14, CABIN_FLOOR_Y, -3.65), "yaw": 0.30, "grab_hand": "left"},
	]

	_cabin_waypoints = {
		"front_curb_outside": Vector3(2.05, 0.0, FRONT_DOOR_CLOSED_Z),
		"front_door_threshold": Vector3(1.12, 0.54, FRONT_DOOR_CLOSED_Z),
		"front_aisle_entry": Vector3(0.06, CABIN_FLOOR_Y, FRONT_DOOR_CLOSED_Z),
		"rear_aisle_exit": Vector3(0.06, CABIN_FLOOR_Y, REAR_DOOR_CLOSED_Z),
		"rear_door_threshold": Vector3(1.12, 0.54, REAR_DOOR_CLOSED_Z),
		"rear_curb_outside": Vector3(2.05, 0.0, REAR_DOOR_CLOSED_Z),
	}


func _add_bench_to_builders(vinyl_st: SurfaceTool, chrome_st: SurfaceTool, steel_st: SurfaceTool, base_pos: Vector3, width: float) -> void:
	# Seat cushion + backrest
	_append_box(vinyl_st, base_pos + Vector3(0.0, 0.40, 0.04), Vector3(width, 0.11, 0.44))
	_append_box(vinyl_st, base_pos + Vector3(0.0, 0.72, -0.17), Vector3(width, 0.54, 0.09))
	# Chrome top grab bar
	_append_box(chrome_st, base_pos + Vector3(0.0, 1.02, -0.17), Vector3(width + 0.02, 0.032, 0.032))
	# Seat support legs
	_append_box(steel_st, base_pos + Vector3(-width * 0.40, 0.19, 0.16), Vector3(0.035, 0.38, 0.035))
	_append_box(steel_st, base_pos + Vector3(width * 0.40, 0.19, 0.16), Vector3(0.035, 0.38, 0.035))
	_append_box(steel_st, base_pos + Vector3(-width * 0.40, 0.19, -0.14), Vector3(0.035, 0.38, 0.035))
	_append_box(steel_st, base_pos + Vector3(width * 0.40, 0.19, -0.14), Vector3(0.035, 0.38, 0.035))


func _append_box(st: SurfaceTool, center: Vector3, sz: Vector3) -> void:
	var hx := sz.x * 0.5
	var hy := sz.y * 0.5
	var hz := sz.z * 0.5
	var p000 := center + Vector3(-hx, -hy, -hz)
	var p001 := center + Vector3(-hx, -hy, hz)
	var p010 := center + Vector3(-hx, hy, -hz)
	var p011 := center + Vector3(-hx, hy, hz)
	var p100 := center + Vector3(hx, -hy, -hz)
	var p101 := center + Vector3(hx, -hy, hz)
	var p110 := center + Vector3(hx, hy, -hz)
	var p111 := center + Vector3(hx, hy, hz)

	# +Y top
	_append_quad(st, p010, p110, p111, p011, Vector3.UP)
	# -Y bottom
	_append_quad(st, p001, p101, p100, p000, Vector3.DOWN)
	# +Z front
	_append_quad(st, p011, p111, p101, p001, Vector3.BACK)
	# -Z back
	_append_quad(st, p110, p010, p000, p100, Vector3.FORWARD)
	# +X left
	_append_quad(st, p111, p110, p100, p101, Vector3.RIGHT)
	# -X right
	_append_quad(st, p010, p011, p001, p000, Vector3.LEFT)


func _append_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	st.set_normal(normal)
	st.add_vertex(a)
	st.set_normal(normal)
	st.add_vertex(b)
	st.set_normal(normal)
	st.add_vertex(c)

	st.set_normal(normal)
	st.add_vertex(a)
	st.set_normal(normal)
	st.add_vertex(c)
	st.set_normal(normal)
	st.add_vertex(d)


func _commit_interior_mesh(parent_node: Node3D, st: SurfaceTool, node_name: String, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent_node.add_child(mi)


func _ensure_engine_audio_bus() -> void:
	var idx := AudioServer.get_bus_index("Engine")
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "Engine")
		AudioServer.set_bus_send(idx, "Master")

	var found_lpf := false
	for e_i in range(AudioServer.get_bus_effect_count(idx)):
		var eff := AudioServer.get_bus_effect(idx, e_i)
		if eff is AudioEffectLowPassFilter:
			_engine_lpf = eff as AudioEffectLowPassFilter
			found_lpf = true
			break
	if not found_lpf:
		_engine_lpf = AudioEffectLowPassFilter.new()
		_engine_lpf.cutoff_hz = 1200.0
		_engine_lpf.resonance = 0.55
		AudioServer.add_bus_effect(idx, _engine_lpf)

	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr != null and save_mgr.has_method("apply_audio_settings"):
		save_mgr.call("apply_audio_settings")


func _setup_audio_rig() -> void:
	_ensure_engine_audio_bus()
	var auto_loop: bool = not menu_mode
	_engine_idle_player = _make_audio_player("EngineIdleAudio", AUDIO_ENGINE_IDLE, FALLBACK_ENGINE_IDLE, -4.0, true, auto_loop, "Engine")
	_engine_cruise_player = _make_audio_player("EngineCruiseAudio", AUDIO_ENGINE_CRUISE, FALLBACK_ENGINE_REV, -28.0, true, auto_loop, "Engine")
	_engine_rev_player = _make_audio_player("EngineRevAudio", AUDIO_ENGINE_REV_HIGH, FALLBACK_ENGINE_REV, -34.0, true, auto_loop, "Engine")
	_engine_blip_player = _make_audio_player("EngineBlipAudio", AUDIO_ENGINE_BLIP, "", -2.0, false, false, "Engine")
	_air_brake_player = _make_audio_player("AirBrakeAudio", AUDIO_AIR_BRAKE, FALLBACK_AIR_BRAKE, -4.0, false, false, "Master")
	_door_hiss_player = _make_audio_player("DoorHissAudio", AUDIO_DOOR_HISS, FALLBACK_DOOR_HISS, -4.0, false, false, "Master")
	_horn_player = _make_audio_player("HornAudio", AUDIO_HORN, FALLBACK_HORN, -3.0, false, false, "Master")
	_ambience_player = _make_audio_player("CityAmbienceAudio", AUDIO_CITY_AMBIENCE, FALLBACK_CITY_AMBIENCE, -18.0, true, auto_loop, "Master")


func _make_audio_player(node_name: String, res_path: String, fallback_path: String, db: float, loop_enabled: bool, autoplay: bool, bus_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.volume_db = db
	player.bus = bus_name

	var chosen_path: String = ""
	if ResourceLoader.exists(res_path):
		chosen_path = res_path
	elif not fallback_path.is_empty() and ResourceLoader.exists(fallback_path):
		chosen_path = fallback_path

	if not chosen_path.is_empty():
		var stream := load(chosen_path)
		if loop_enabled:
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
			elif stream is AudioStreamWAV:
				(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		player.stream = stream

	add_child(player)
	if autoplay and player.stream != null:
		player.play()
	return player


func _update_rpm_and_engine_audio(delta: float, throttle_input: float) -> void:
	if throttle_input > 0.65 and _prev_throttle_input < 0.2 and _blip_cooldown <= 0.0:
		_blip_cooldown = 0.6
		if _engine_blip_player != null and _engine_blip_player.stream != null:
			_engine_blip_player.pitch_scale = lerpf(0.92, 1.16, clampf((current_rpm - IDLE_RPM) / (MAX_RPM - IDLE_RPM), 0.0, 1.0))
			_engine_blip_player.play()

	var free_revving: bool = (gear == "N") or handbrake_on or doors_open or menu_mode
	var target_rpm: float = IDLE_RPM

	if free_revving:
		_governor_phase += delta
		if throttle_input > 0.05:
			var raw_target: float = lerpf(IDLE_RPM, MAX_RPM, throttle_input)
			if current_rpm > MAX_RPM - 120.0 and throttle_input > 0.75:
				raw_target = (MAX_RPM - 40.0) + sin(_governor_phase * 24.0) * 48.0
			target_rpm = raw_target
		else:
			target_rpm = IDLE_RPM
		var rev_rate: float = 5.5 if target_rpm > current_rpm else 3.2
		current_rpm = lerpf(current_rpm, target_rpm, 1.0 - exp(-rev_rate * delta))
	else:
		var prev_gear := _auto_gear
		if _auto_gear == 1 and speed_kmh > 18.0:
			_auto_gear = 2
		elif _auto_gear == 2 and speed_kmh > 36.0:
			_auto_gear = 3
		elif _auto_gear == 3 and speed_kmh > 58.0:
			_auto_gear = 4
		elif _auto_gear == 4 and speed_kmh < 50.0:
			_auto_gear = 3
		elif _auto_gear == 3 and speed_kmh < 30.0:
			_auto_gear = 2
		elif _auto_gear == 2 and speed_kmh < 14.0:
			_auto_gear = 1

		if _auto_gear > prev_gear:
			_shift_drop_timer = 0.18

		var gear_ratios: Array[float] = [1.0, 0.62, 0.42, 0.30]
		var ratio: float = gear_ratios[_auto_gear - 1]
		var wheel_rpm: float = IDLE_RPM + speed_kmh * 52.0 * ratio
		var converter_slip: float = 420.0 * throttle_input * clampf(1.0 - speed_kmh / 30.0, 0.0, 1.0)
		target_rpm = clampf(wheel_rpm + converter_slip, IDLE_RPM, MAX_RPM)
		if _shift_drop_timer > 0.0:
			target_rpm = maxf(IDLE_RPM, target_rpm - 380.0)

		var drive_rate: float = 6.2 if target_rpm > current_rpm else 3.8
		current_rpm = lerpf(current_rpm, target_rpm, 1.0 - exp(-drive_rate * delta))

	current_rpm = clampf(current_rpm, IDLE_RPM, MAX_RPM)

	var load_val: float = clampf(throttle_input * 0.85 + ((current_rpm - IDLE_RPM) / (MAX_RPM - IDLE_RPM)) * 0.25, 0.0, 1.0)
	var target_cutoff: float = lerpf(850.0, 6500.0, load_val)
	_lpf_cutoff_smooth = lerpf(_lpf_cutoff_smooth, target_cutoff, 1.0 - exp(-10.0 * delta))
	if _engine_lpf != null:
		_engine_lpf.cutoff_hz = _lpf_cutoff_smooth

	var w_idle: float = clampf(1.0 - (current_rpm - 720.0) / 480.0, 0.0, 1.0)
	var w_cruise_in: float = clampf((current_rpm - 880.0) / 360.0, 0.0, 1.0)
	var w_cruise_out: float = clampf(1.0 - (current_rpm - 1480.0) / 420.0, 0.0, 1.0)
	var w_cruise: float = minf(w_cruise_in, w_cruise_out)
	var w_high: float = clampf((current_rpm - 1350.0) / 620.0, 0.0, 1.0)

	var total_w: float = maxf(0.001, w_idle + w_cruise + w_high)
	w_idle /= total_w
	w_cruise /= total_w
	w_high /= total_w

	var load_boost: float = lerpf(0.70, 1.10, throttle_input)

	if _engine_idle_player != null:
		if not _engine_idle_player.playing and _engine_idle_player.stream != null:
			_engine_idle_player.play()
		_engine_idle_player.volume_db = linear_to_db(maxf(0.001, w_idle * 0.72 * load_boost))
		_engine_idle_player.pitch_scale = clampf(lerpf(0.88, 1.25, (current_rpm - IDLE_RPM) / 500.0), 0.85, 1.38)

	if _engine_cruise_player != null:
		if not _engine_cruise_player.playing and _engine_cruise_player.stream != null:
			_engine_cruise_player.play()
		_engine_cruise_player.volume_db = linear_to_db(maxf(0.001, w_cruise * 0.82 * load_boost))
		_engine_cruise_player.pitch_scale = clampf(lerpf(0.85, 1.32, (current_rpm - 950.0) / 800.0), 0.85, 1.38)

	if _engine_rev_player != null:
		if not _engine_rev_player.playing and _engine_rev_player.stream != null:
			_engine_rev_player.play()
		_engine_rev_player.volume_db = linear_to_db(maxf(0.001, w_high * 0.95 * load_boost))
		_engine_rev_player.pitch_scale = clampf(lerpf(0.88, 1.38, (current_rpm - 1450.0) / 800.0), 0.85, 1.38)


func _play_air_brake() -> void:
	if _air_brake_cooldown > 0.0:
		return
	_air_brake_cooldown = 1.2
	if _air_brake_player != null and _air_brake_player.stream != null:
		_air_brake_player.play()


func _update_horn_audio() -> void:
	if _horn_player == null or _horn_player.stream == null:
		return
	var active: bool = (not menu_mode) and (_horn_timer > 0.0 or _get_action_strength(&"horn") > 0.5)
	if active and not _horn_player.playing:
		_horn_player.play()
	elif not active and _horn_player.playing:
		_horn_player.stop()


func _update_steering_wheel(delta: float) -> void:
	if _steering_wheel_spinner == null or not is_instance_valid(_steering_wheel_spinner):
		return
	var target_angle: float = -steering * 6.0
	_steering_wheel_angle = lerpf(_steering_wheel_angle, target_angle, 1.0 - exp(-12.0 * delta))
	_steering_wheel_spinner.rotation.y = _steering_wheel_angle


func _update_camera_juice(delta: float) -> void:
	var speed_ratio: float = clampf(speed_kmh / 80.0, 0.0, 1.0)
	var rpm_ratio: float = clampf((current_rpm - IDLE_RPM) / (MAX_RPM - IDLE_RPM), 0.0, 1.0)
	var target_fov: float = lerpf(BASE_FOV, MAX_FOV, speed_ratio)
	var fov_weight: float = 1.0 - exp(-4.0 * delta)
	var road_amp: float = 0.018 * speed_ratio
	var eng_amp: float = 0.006 * (throttle_level * 0.5 + rpm_ratio * 0.5)
	var vib_y: float = road_amp * (sin(_vib_time * 37.0) * 0.6 + sin(_vib_time * 61.0) * 0.4) + eng_amp * sin(_vib_time * 88.0)

	if chase_camera != null:
		chase_camera.fov = lerpf(chase_camera.fov, target_fov, fov_weight)
		chase_camera.v_offset = vib_y
	if cockpit_camera != null:
		cockpit_camera.fov = lerpf(cockpit_camera.fov, INTERIOR_FOV, fov_weight)
		cockpit_camera.v_offset = vib_y * 0.65
	if passenger_camera != null:
		passenger_camera.fov = lerpf(passenger_camera.fov, INTERIOR_FOV, fov_weight)
		passenger_camera.v_offset = vib_y * 0.55


func _desired_chase_pos() -> Vector3:
	var flat_forward: Vector3 = global_basis.z
	flat_forward.y = 0.0
	if flat_forward.length_squared() < 0.001:
		flat_forward = Vector3.BACK
	else:
		flat_forward = flat_forward.normalized()
	return global_position - flat_forward * CHASE_CAM_BACK_DIST + Vector3.UP * CHASE_CAM_HEIGHT


func _desired_chase_target() -> Vector3:
	var flat_forward: Vector3 = global_basis.z
	flat_forward.y = 0.0
	if flat_forward.length_squared() < 0.001:
		flat_forward = Vector3.BACK
	else:
		flat_forward = flat_forward.normalized()
	return global_position + flat_forward * CHASE_CAM_LOOK_AHEAD + Vector3.UP * CHASE_CAM_LOOK_HEIGHT


func _snap_chase_camera() -> void:
	if chase_camera == null:
		return
	var pos: Vector3 = _desired_chase_pos()
	var target: Vector3 = _desired_chase_target()
	chase_camera.global_position = pos
	if pos.distance_squared_to(target) > 0.01:
		chase_camera.look_at(target, Vector3.UP)


func _update_chase_camera(delta: float) -> void:
	if chase_camera == null or not chase_camera.current:
		return
	var desired_pos: Vector3 = _desired_chase_pos()
	if chase_camera.global_position.distance_to(desired_pos) > 25.0:
		_snap_chase_camera()
		return
	var follow_weight: float = 1.0 - exp(-6.5 * delta)
	chase_camera.global_position = chase_camera.global_position.lerp(desired_pos, follow_weight)
	var target: Vector3 = _desired_chase_target()
	if chase_camera.global_position.distance_squared_to(target) > 0.01:
		chase_camera.look_at(target, Vector3.UP)
