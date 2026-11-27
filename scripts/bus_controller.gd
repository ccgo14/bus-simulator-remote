extends VehicleBody3D

signal doors_toggled(open: bool)
signal horn_pressed

# Public contract properties (docs/interfaces.md)
var speed_kmh: float = 0.0
var gear: String = "N" # "D" | "N" | "R"
var fuel_percent: float = 100.0
var doors_open: bool = false
var handbrake_on: bool = false
var passengers_onboard: int = 0
var max_passengers: int = 40
var lights_on: bool = false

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
const FUEL_BURN_PER_SEC_FULL_THROTTLE: float = 1.2 # ~0.02% per 60Hz tick
const STEER_SPEED_RAD: float = 1.8

# Door slide geometry (local +X curb side, slides along Z)
const FRONT_DOOR_CLOSED_Z: float = 2.85
const FRONT_DOOR_OPEN_Z: float = 1.82
const REAR_DOOR_CLOSED_Z: float = -1.25
const REAR_DOOR_OPEN_Z: float = -2.28

# Chase camera offsets relative to bus (+Z forward)
const CHASE_CAM_BACK_DIST: float = 10.8
const CHASE_CAM_HEIGHT: float = 4.5
const CHASE_CAM_LOOK_AHEAD: float = 4.2
const CHASE_CAM_LOOK_HEIGHT: float = 1.6

@onready var front_door: MeshInstance3D = get_node_or_null("Body/Doors/FrontDoor")
@onready var rear_door: MeshInstance3D = get_node_or_null("Body/Doors/RearDoor")
@onready var headlight_left: SpotLight3D = get_node_or_null("Lights/HeadlightLeft")
@onready var headlight_right: SpotLight3D = get_node_or_null("Lights/HeadlightRight")
@onready var headlight_lens_left: MeshInstance3D = get_node_or_null("Body/HeadlightLensLeft")
@onready var taillight_left: MeshInstance3D = get_node_or_null("Body/TaillightLeft")
@onready var chase_camera: Camera3D = get_node_or_null("ChaseCamera")
@onready var cockpit_camera: Camera3D = get_node_or_null("CockpitCamera")
@onready var bus_audio: AudioStreamPlayer = get_node_or_null("BusAudio")

var _door_tween: Tween = null
var _using_cockpit_cam: bool = false
var _horn_timer: float = 0.0
var _throttle_level: float = 0.0
var _is_braking: bool = false
var _engine_phase: float = 0.0
var _horn_phase_a: float = 0.0
var _horn_phase_b: float = 0.0
var _headlight_mat: StandardMaterial3D = null
var _taillight_mat: StandardMaterial3D = null
var _prev_actions: Dictionary = {}


func _ready() -> void:
	if not is_in_group("player_bus"):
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

	if chase_camera != null:
		chase_camera.top_level = true
		chase_camera.current = true
		_snap_chase_camera()
	if cockpit_camera != null:
		cockpit_camera.current = false

	if bus_audio != null and bus_audio.stream is AudioStreamGenerator:
		bus_audio.play()


func _process(delta: float) -> void:
	_handle_discrete_inputs()
	if _horn_timer > 0.0:
		_horn_timer = maxf(0.0, _horn_timer - delta)
	_update_chase_camera(delta)
	_update_audio()


func _physics_process(delta: float) -> void:

	var throttle_input: float = _get_action_strength(&"throttle")
	var brake_input: float = _get_action_strength(&"brake_reverse")
	var steer_input: float = _get_action_strength(&"steer_left") - _get_action_strength(&"steer_right")

	var forward_dir: Vector3 = global_basis.z
	var forward_speed_mps: float = linear_velocity.dot(forward_dir)
	speed_kmh = linear_velocity.length() * 3.6
	_throttle_level = throttle_input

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
			# Air-brake stopping while moving forward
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
			# Brake to a stop before engaging forward gear
			applied_engine = 0.0
			applied_brake = MAX_BRAKE_FORCE * throttle_input
			_is_braking = true
		else:
			gear = "D"
			if doors_open:
				# Doors open blocks acceleration
				applied_engine = 0.0
				applied_brake = COAST_BRAKE_FORCE
			else:
				fuel_percent = maxf(0.0, fuel_percent - FUEL_BURN_PER_SEC_FULL_THROTTLE * throttle_input * delta)
				if fuel_percent <= 0.0:
					# Out of diesel: limp speed cap at 15 km/h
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
	_update_taillight_visuals(_is_braking)


func refuel(amount_percent: float) -> float:
	if amount_percent <= 0.0:
		return 0.0
	var before: float = fuel_percent
	fuel_percent = clampf(fuel_percent + amount_percent, 0.0, 100.0)
	return fuel_percent - before


func set_lights_enabled(on: bool) -> void:
	lights_on = on
	if headlight_left != null:
		headlight_left.visible = lights_on
	if headlight_right != null:
		headlight_right.visible = lights_on
	if _headlight_mat != null:
		_headlight_mat.emission_enabled = lights_on
		_headlight_mat.emission_energy_multiplier = 3.5 if lights_on else 0.0
	_update_taillight_visuals(_is_braking)


func toggle_doors() -> void:
	doors_open = not doors_open
	doors_toggled.emit(doors_open)

	if not is_inside_tree():
		return

	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()

	var target_front_z: float = FRONT_DOOR_OPEN_Z if doors_open else FRONT_DOOR_CLOSED_Z
	var target_rear_z: float = REAR_DOOR_OPEN_Z if doors_open else REAR_DOOR_CLOSED_Z

	_door_tween = create_tween()
	_door_tween.set_parallel(true)
	if front_door != null:
		_door_tween.tween_property(front_door, "position:z", target_front_z, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if rear_door != null:
		_door_tween.tween_property(rear_door, "position:z", target_rear_z, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _handle_discrete_inputs() -> void:
	if _is_action_just_pressed(&"handbrake"):
		handbrake_on = not handbrake_on

	if _is_action_just_pressed(&"toggle_doors"):
		toggle_doors()

	if _is_action_just_pressed(&"switch_camera"):
		_using_cockpit_cam = not _using_cockpit_cam
		if _using_cockpit_cam and cockpit_camera != null:
			cockpit_camera.current = true
			if chase_camera != null:
				chase_camera.current = false
		elif chase_camera != null:
			chase_camera.current = true
			if cockpit_camera != null:
				cockpit_camera.current = false
			_snap_chase_camera()

	if _is_action_just_pressed(&"horn"):
		_horn_timer = 0.25
		horn_pressed.emit()
	elif _get_action_strength(&"horn") > 0.5:
		_horn_timer = maxf(_horn_timer, 0.08)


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
		_taillight_mat.emission = Color(1.0, 0.12, 0.08)
		_taillight_mat.emission_energy_multiplier = 4.0
	elif lights_on:
		_taillight_mat.emission_enabled = true
		_taillight_mat.emission = Color(0.85, 0.08, 0.05)
		_taillight_mat.emission_energy_multiplier = 1.2
	else:
		_taillight_mat.emission_enabled = false
		_taillight_mat.emission_energy_multiplier = 0.0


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


func _update_audio() -> void:
	if bus_audio == null or not bus_audio.playing:
		return
	var playback: AudioStreamGeneratorPlayback = bus_audio.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var frames_available: int = playback.get_frames_available()
	if frames_available <= 0:
		return

	var stream_gen: AudioStreamGenerator = bus_audio.stream as AudioStreamGenerator
	var mix_rate: float = stream_gen.mix_rate if stream_gen != null else 22050.0
	var frames_to_push: int = mini(frames_available, 1024)

	# Diesel engine frequency scales with speed and throttle
	var rpm_ratio: float = clampf(speed_kmh / 70.0 + _throttle_level * 0.35, 0.0, 1.0)
	var engine_freq: float = lerpf(42.0, 128.0, rpm_ratio)
	var horn_active: bool = _horn_timer > 0.0 or _get_action_strength(&"horn") > 0.5

	var engine_inc: float = engine_freq / mix_rate
	var horn_inc_a: float = 340.0 / mix_rate
	var horn_inc_b: float = 425.0 / mix_rate

	for i: int in range(frames_to_push):
		_engine_phase = fmod(_engine_phase + engine_inc, 1.0)
		var saw: float = (_engine_phase * 2.0 - 1.0) * 0.5
		var sub: float = sin(_engine_phase * TAU) * 0.5
		var engine_sample: float = (saw + sub) * (0.06 + 0.05 * _throttle_level)

		var horn_sample: float = 0.0
		if horn_active:
			_horn_phase_a = fmod(_horn_phase_a + horn_inc_a, 1.0)
			_horn_phase_b = fmod(_horn_phase_b + horn_inc_b, 1.0)
			horn_sample = (sin(_horn_phase_a * TAU) + sin(_horn_phase_b * TAU)) * 0.14

		var sample: float = clampf(engine_sample + horn_sample, -0.8, 0.8)
		playback.push_frame(Vector2(sample, sample))
