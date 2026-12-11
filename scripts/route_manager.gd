extends Node3D

signal fine_issued(reason: String, amount: int)
signal fare_collected(amount: int, passengers: int)
signal stage_changed(index: int, stage_name: String)
signal status_message(text: String)

const MombasaLandmarksScript := preload("res://scripts/mombasa_landmarks.gd")
const PassengerSystemScript := preload("res://scripts/passenger_system.gd")

const ROAD_WIDTH := 20.0
const FINE_AMOUNT := 500
const FINE_COOLDOWN_SEC := 8.0
const FUEL_REFILL_RATE := 10.0
const FUEL_COST_PER_PERCENT := 15.0

# Verified via measure_assets against res://assets/kenney/city_commercial & city_roads
const COMMERCIAL_BUILDINGS: Array[Dictionary] = [
	{"path": "res://assets/kenney/city_commercial/building-a.glb", "size": Vector3(0.8836, 1.2930, 0.9400), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": false},
	{"path": "res://assets/kenney/city_commercial/building-b.glb", "size": Vector3(0.9700, 1.2930, 0.9400), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": false},
	{"path": "res://assets/kenney/city_commercial/building-c.glb", "size": Vector3(0.8836, 0.8930, 1.0900), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": false},
	{"path": "res://assets/kenney/city_commercial/building-d.glb", "size": Vector3(0.8400, 1.2930, 0.9000), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": false},
	{"path": "res://assets/kenney/city_commercial/building-e.glb", "size": Vector3(1.6400, 0.8930, 1.0079), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": false},
	{"path": "res://assets/kenney/city_commercial/building-f.glb", "size": Vector3(0.8400, 1.6930, 1.0300), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": false},
	{"path": "res://assets/kenney/city_commercial/building-g.glb", "size": Vector3(0.9700, 1.6930, 0.9220), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": false},
	{"path": "res://assets/kenney/city_commercial/building-h.glb", "size": Vector3(0.8836, 1.2930, 1.0079), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": false},
	{"path": "res://assets/kenney/city_commercial/building-i.glb", "size": Vector3(1.2400, 1.6800, 1.3020), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": false},
	{"path": "res://assets/kenney/city_commercial/building-j.glb", "size": Vector3(2.0836, 1.6930, 1.3400), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": false},
	{"path": "res://assets/kenney/city_commercial/building-k.glb", "size": Vector3(2.0836, 1.4700, 0.9420), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": false},
	{"path": "res://assets/kenney/city_commercial/building-l.glb", "size": Vector3(1.3700, 2.2700, 1.4020), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": true},
	{"path": "res://assets/kenney/city_commercial/building-m.glb", "size": Vector3(1.2400, 3.1500, 1.2420), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": true},
	{"path": "res://assets/kenney/city_commercial/building-n.glb", "size": Vector3(2.3200, 2.4800, 1.8200), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": true},
	{"path": "res://assets/kenney/city_commercial/building-skyscraper-a.glb", "size": Vector3(1.3600, 2.8800, 1.3600), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": true},
	{"path": "res://assets/kenney/city_commercial/building-skyscraper-b.glb", "size": Vector3(1.3600, 4.4800, 1.3600), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": true},
	{"path": "res://assets/kenney/city_commercial/building-skyscraper-c.glb", "size": Vector3(1.2800, 4.0800, 1.3879), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": true},
	{"path": "res://assets/kenney/city_commercial/building-skyscraper-d.glb", "size": Vector3(1.2800, 5.4700, 1.3879), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": true},
	{"path": "res://assets/kenney/city_commercial/building-skyscraper-e.glb", "size": Vector3(1.2950, 4.0800, 1.2420), "min_y": 0.0, "center": Vector2(0.0, 0.0), "cbd": true},
]

const STREETLIGHT_GLB := "res://assets/kenney/city_roads/light-curved.glb"
const STREETLIGHT_HEIGHT := 0.6750
const STREETLIGHT_TARGET_H := 6.5
const BARRIER_GLB := "res://assets/kenney/city_roads/construction-barrier.glb"
const BARRIER_HEIGHT := 0.1300
const BARRIER_TARGET_H := 1.05
const CONE_GLB := "res://assets/kenney/city_roads/construction-cone.glb"
const CONE_HEIGHT := 0.0938
const CONE_TARGET_H := 0.75

const ASPHALT_COLOR_TEX := "res://assets/textures/asphalt/asphalt_color.jpg"
const ASPHALT_NORMAL_TEX := "res://assets/textures/asphalt/asphalt_normal.jpg"
const ASPHALT_ROUGH_TEX := "res://assets/textures/asphalt/asphalt_roughness.jpg"
const SKY_HDRI_PATH := "res://assets/textures/sky/nairobi_sky.hdr"
const AUDIO_FARE_CHIME := "res://assets/audio/fare_chime.wav"
const AUDIO_RADAR_FINE := "res://assets/audio/radar_fine.wav"

const STAGE_DEFS: Array[Dictionary] = [
	{"pos": Vector3(-140.0, 0.0, -200.0), "fwd": Vector3(1.0, 0.0, 0.0)},  # 1: Kencom / Railways Terminal
	{"pos": Vector3(280.0, 0.0, -10.0),   "fwd": Vector3(0.0, 0.0, 1.0)},  # 2: Nyayo Stadium Stage
	{"pos": Vector3(20.0, 0.0, 220.0),    "fwd": Vector3(-1.0, 0.0, 0.0)}, # 3: Bellevue / South C
	{"pos": Vector3(-340.0, 0.0, 90.0),   "fwd": Vector3(0.0, 0.0, -1.0)}, # 4: Cabanas Stage
	{"pos": Vector3(-340.0, 0.0, -110.0), "fwd": Vector3(0.0, 0.0, -1.0)}, # 5: Syokimau Terminus
]

var speed_limit_kmh: int = 50
var gross_fares: int = 0
var fines: int = 0
var fuel_spent: int = 0
var total_passengers_carried: int = 0
var completed_loops: int = 0
var active_stage_index: int = 0

# Extended state fields
var menu_mode: bool = false
var in_stage_zone: bool = false
var in_fuel_bay: bool = false
var comfort_rating: float = 100.0

var STAGE_NAMES: Array[String] = [
	"Kencom / Railways Terminal",
	"Nyayo Stadium Stage",
	"Bellevue / South C",
	"Cabanas Stage",
	"Syokimau Terminus",
]

var _road_polyline := PackedVector2Array()
var _map_bounds := Rect2(-420.0, -280.0, 780.0, 580.0)
var _bus: Node3D = null

var _stage_entries: Array[Dictionary] = []
var _radar_entries: Array[Dictionary] = []
var _intersection_entries: Array[Dictionary] = []
var _traffic_lights: Array = []
var _fuel_bay_area: Area3D = null

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _pano_sky_mat: PanoramaSkyMaterial = null
var _proc_sky_mat: ProceduralSkyMaterial = null
var _landmarks: Node3D = null
var _passenger_system: Node3D = null
var _menu_camera: Camera3D = null
var _menu_orbit_angle: float = 0.58

var _world_time: float = 0.0
var _stage_prompt_cooldown := 0.0
var _fuel_cost_accum := 0.0
var _fuel_prompt_cooldown := 0.0
var _comfort_warn_cooldown := 0.0
var _rng := RandomNumberGenerator.new()
var _glb_cache: Dictionary = {}
var _fare_audio: AudioStreamPlayer = null
var _radar_audio: AudioStreamPlayer = null


class TrafficLightNode extends Node3D:
	const GREEN_SEC := 5.0
	const YELLOW_SEC := 2.0
	const RED_SEC := 5.0
	const CYCLE_SEC := 12.0

	var timer := 0.0
	var state := 0 # 0=green, 1=yellow, 2=red
	var red_mat: StandardMaterial3D
	var yellow_mat: StandardMaterial3D
	var green_mat: StandardMaterial3D
	var stop_collider: CollisionShape3D
	var oncoming_stop_collider: CollisionShape3D

	func _ready() -> void:
		add_to_group("traffic_light")
		_apply_visuals()

	func _physics_process(delta: float) -> void:
		timer = fmod(timer + delta, CYCLE_SEC)
		var new_state := 0
		if timer < GREEN_SEC:
			new_state = 0
		elif timer < GREEN_SEC + YELLOW_SEC:
			new_state = 1
		else:
			new_state = 2
		if new_state != state:
			state = new_state
			_apply_visuals()

	func is_red() -> bool:
		return state == 2

	func _apply_visuals() -> void:
		if red_mat:
			red_mat.emission_enabled = (state == 2)
			red_mat.albedo_color = Color(1.0, 0.18, 0.14) if state == 2 else Color(0.28, 0.06, 0.05)
		if yellow_mat:
			yellow_mat.emission_enabled = (state == 1)
			yellow_mat.albedo_color = Color(1.0, 0.82, 0.12) if state == 1 else Color(0.28, 0.22, 0.04)
		if green_mat:
			green_mat.emission_enabled = (state == 0)
			green_mat.albedo_color = Color(0.16, 0.95, 0.35) if state == 0 else Color(0.05, 0.25, 0.09)
		if stop_collider != null:
			stop_collider.disabled = not is_red()
		if oncoming_stop_collider != null:
			oncoming_stop_collider.disabled = not is_red()


func _ready() -> void:
	if menu_mode:
		if is_in_group("route_manager"):
			remove_from_group("route_manager")
	elif not is_in_group("route_manager"):
		add_to_group("route_manager")
	_rng.randomize()

	var shift_time := _read_shift_time()
	var high_gfx := _is_high_gfx()
	_setup_environment(shift_time, high_gfx)
	_build_road_polyline()
	_build_ground_and_road()
	_build_stages()
	_build_radar_zones()
	_build_intersections()
	_build_fuel_bay()

	_landmarks = MombasaLandmarksScript.new()
	_landmarks.name = "MombasaLandmarks"
	add_child(_landmarks)
	_landmarks.build_corridor(_road_polyline, ROAD_WIDTH, high_gfx)

	_build_nairobi_buildings()
	_build_roadside_props()
	_setup_route_audio()

	_spawn_bus(shift_time)

	_passenger_system = PassengerSystemScript.new()
	_passenger_system.name = "PassengerSystem"
	add_child(_passenger_system)
	_passenger_system.initialize_stages(STAGE_DEFS, ROAD_WIDTH)
	_passenger_system.passenger_boarded.connect(_on_passenger_boarded)
	_passenger_system.passenger_alighted.connect(_on_passenger_alighted)
	_passenger_system.stage_exchange_completed.connect(_on_stage_exchange_completed)

	if menu_mode:
		_passenger_system.setup_menu_showroom(_bus)
		_setup_menu_camera()
	else:
		_passenger_system.reset_for_new_shift(_bus)
		_spawn_hud()

	var traffic_mgr := get_node_or_null("TrafficManager")
	if traffic_mgr != null:
		if menu_mode and traffic_mgr.is_in_group("traffic_manager"):
			traffic_mgr.remove_from_group("traffic_manager")
		if traffic_mgr.has_method("initialize_traffic"):
			traffic_mgr.initialize_traffic(_road_polyline, ROAD_WIDTH)

	set_shift_time(shift_time)
	_update_stage_visuals()
	if not menu_mode:
		stage_changed.emit(active_stage_index, get_active_stage_name())
		status_message.emit("Shift started (%s). Head to %s" % [shift_time.capitalize(), get_active_stage_name()])


func _is_high_gfx() -> bool:
	var is_mobile := OS.has_feature("android") or OS.has_feature("ios")
	var gfx_quality := "high"
	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr != null and save_mgr.has_method("get_graphics_quality"):
		gfx_quality = str(save_mgr.call("get_graphics_quality"))
	return (not is_mobile) and (gfx_quality != "low")


func _setup_route_audio() -> void:
	_fare_audio = AudioStreamPlayer.new()
	_fare_audio.name = "FareChimeAudio"
	_fare_audio.volume_db = -4.0
	if ResourceLoader.exists(AUDIO_FARE_CHIME):
		_fare_audio.stream = load(AUDIO_FARE_CHIME)
	add_child(_fare_audio)

	_radar_audio = AudioStreamPlayer.new()
	_radar_audio.name = "RadarFineAudio"
	_radar_audio.volume_db = -3.0
	if ResourceLoader.exists(AUDIO_RADAR_FINE):
		_radar_audio.stream = load(AUDIO_RADAR_FINE)
	add_child(_radar_audio)


func _read_shift_time() -> String:
	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr != null and "selected_shift_time" in save_mgr:
		var val := str(save_mgr.selected_shift_time)
		if val in ["daylight", "sunset", "night"]:
			return val
	return "daylight"


func _setup_environment(shift_time: String, high_gfx: bool) -> void:
	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "SunLight"
	if high_gfx:
		_sun_light.shadow_enabled = true
		_sun_light.directional_shadow_max_distance = 75.0
		_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		_sun_light.shadow_bias = 0.05
	else:
		_sun_light.shadow_enabled = false

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	if ResourceLoader.exists(SKY_HDRI_PATH):
		_pano_sky_mat = PanoramaSkyMaterial.new()
		_pano_sky_mat.panorama = load(SKY_HDRI_PATH)
		sky.sky_material = _pano_sky_mat
	else:
		_proc_sky_mat = ProceduralSkyMaterial.new()
		sky.sky_material = _proc_sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 85.0
	env.fog_depth_end = 450.0
	env.fog_sky_affect = 0.28

	env.glow_enabled = high_gfx
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.0

	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	_world_env.environment = env
	add_child(_world_env)
	add_child(_sun_light)

	set_shift_time(shift_time)


func set_shift_time(shift_time: String) -> void:
	if _world_env == null or _world_env.environment == null or _sun_light == null:
		return
	var env := _world_env.environment
	match shift_time:
		"sunset":
			if _pano_sky_mat != null:
				_pano_sky_mat.energy_multiplier = 0.65
			elif _proc_sky_mat != null:
				_proc_sky_mat.sky_top_color = Color(0.24, 0.22, 0.44)
				_proc_sky_mat.sky_horizon_color = Color(0.95, 0.52, 0.24)
				_proc_sky_mat.sky_curve = 0.12
				_proc_sky_mat.sky_energy_multiplier = 1.15
				_proc_sky_mat.ground_bottom_color = Color(0.18, 0.14, 0.12)
				_proc_sky_mat.ground_horizon_color = Color(0.76, 0.40, 0.20)
				_proc_sky_mat.sun_angle_max = 35.0
			env.background_energy_multiplier = 0.48
			env.ambient_light_sky_contribution = 0.55
			env.ambient_light_color = Color(0.95, 0.58, 0.34)
			env.ambient_light_energy = 0.72
			env.tonemap_exposure = 1.0
			env.tonemap_white = 5.0
			_sun_light.light_color = Color(1.0, 0.66, 0.40)
			_sun_light.light_energy = 1.15
			_sun_light.rotation_degrees = Vector3(-16.0, -35.0, 0.0)
			env.fog_light_color = Color(0.92, 0.56, 0.30)
		"night":
			if _pano_sky_mat != null:
				_pano_sky_mat.energy_multiplier = 0.12
			elif _proc_sky_mat != null:
				_proc_sky_mat.sky_top_color = Color(0.015, 0.03, 0.08)
				_proc_sky_mat.sky_horizon_color = Color(0.05, 0.08, 0.16)
				_proc_sky_mat.sky_curve = 0.20
				_proc_sky_mat.sky_energy_multiplier = 0.45
				_proc_sky_mat.ground_bottom_color = Color(0.015, 0.015, 0.03)
				_proc_sky_mat.ground_horizon_color = Color(0.04, 0.06, 0.11)
				_proc_sky_mat.sun_angle_max = 18.0
			env.background_energy_multiplier = 0.08
			env.ambient_light_sky_contribution = 0.25
			env.ambient_light_color = Color(0.18, 0.26, 0.45)
			env.ambient_light_energy = 0.38
			env.tonemap_exposure = 0.9
			env.tonemap_white = 4.0
			_sun_light.light_color = Color(0.55, 0.68, 0.95)
			_sun_light.light_energy = 0.40
			_sun_light.rotation_degrees = Vector3(-48.0, 25.0, 0.0)
			env.fog_light_color = Color(0.06, 0.09, 0.18)
		_:
			if _pano_sky_mat != null:
				_pano_sky_mat.energy_multiplier = 1.05
			elif _proc_sky_mat != null:
				_proc_sky_mat.sky_top_color = Color(0.22, 0.54, 0.88)
				_proc_sky_mat.sky_horizon_color = Color(0.74, 0.84, 0.92)
				_proc_sky_mat.sky_curve = 0.15
				_proc_sky_mat.sky_energy_multiplier = 1.1
				_proc_sky_mat.ground_bottom_color = Color(0.28, 0.24, 0.18)
				_proc_sky_mat.ground_horizon_color = Color(0.65, 0.64, 0.58)
				_proc_sky_mat.sun_angle_max = 28.0
			env.background_energy_multiplier = 1.0
			env.ambient_light_sky_contribution = 0.85
			env.ambient_light_color = Color(0.88, 0.92, 0.98)
			env.ambient_light_energy = 0.85
			env.tonemap_exposure = 1.05
			env.tonemap_white = 6.0
			_sun_light.light_color = Color(1.0, 0.97, 0.90)
			_sun_light.light_energy = 1.40
			_sun_light.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
			env.fog_light_color = Color(0.85, 0.78, 0.65)

	var night_or_sunset := (shift_time != "daylight")
	if _landmarks != null and _landmarks.has_method("set_night_lighting"):
		_landmarks.set_night_lighting(night_or_sunset)
	if _bus != null and is_instance_valid(_bus) and _bus.has_method("set_lights_enabled"):
		_bus.set_lights_enabled(night_or_sunset)


func _build_road_polyline() -> void:
	# Clockwise Nairobi Route 33 loop (radius 60m rounded rectangle: x in [-340, 280], z in [-200, 220]).
	var pts := PackedVector2Array()
	var radius := 60.0
	var arc_steps := 16

	_append_line_points(pts, Vector2(-280.0, -200.0), Vector2(220.0, -200.0), 16)
	_append_arc_points(pts, Vector2(220.0, -140.0), radius, -PI * 0.5, 0.0, arc_steps)
	_append_line_points(pts, Vector2(280.0, -140.0), Vector2(280.0, 160.0), 10)
	_append_arc_points(pts, Vector2(220.0, 160.0), radius, 0.0, PI * 0.5, arc_steps)
	_append_line_points(pts, Vector2(220.0, 220.0), Vector2(-280.0, 220.0), 16)
	_append_arc_points(pts, Vector2(-280.0, 160.0), radius, PI * 0.5, PI, arc_steps)
	_append_line_points(pts, Vector2(-340.0, 160.0), Vector2(-340.0, -140.0), 10)
	_append_arc_points(pts, Vector2(-280.0, -140.0), radius, PI, PI * 1.5, arc_steps)

	_road_polyline = pts

	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	for p in _road_polyline:
		min_p.x = minf(min_p.x, p.x)
		min_p.y = minf(min_p.y, p.y)
		max_p.x = maxf(max_p.x, p.x)
		max_p.y = maxf(max_p.y, p.y)
	var margin := 45.0
	_map_bounds = Rect2(min_p - Vector2(margin, margin), (max_p - min_p) + Vector2(margin * 2.0, margin * 2.0))


func _append_line_points(pts: PackedVector2Array, from_pt: Vector2, to_pt: Vector2, segments: int) -> void:
	for i in range(segments):
		var t := float(i) / float(segments)
		pts.append(from_pt.lerp(to_pt, t))


func _append_arc_points(pts: PackedVector2Array, center: Vector2, radius: float, start_a: float, end_a: float, segments: int) -> void:
	for i in range(segments):
		var t := float(i) / float(segments)
		var ang := lerpf(start_a, end_a, t)
		pts.append(center + Vector2(cos(ang), sin(ang)) * radius)


func _build_ground_and_road() -> void:
	var ground_body := StaticBody3D.new()
	ground_body.name = "GroundCollision"
	var ground_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2400.0, 2.0, 2400.0)
	ground_shape.shape = box
	ground_shape.position = Vector3(0.0, -1.0, 0.0)
	ground_body.add_child(ground_shape)
	add_child(ground_body)

	var ground_mesh_inst := MeshInstance3D.new()
	ground_mesh_inst.name = "GroundPlane"
	var plane := PlaneMesh.new()
	plane.size = Vector2(2400.0, 2400.0)
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.32, 0.36, 0.24)
	ground_mat.roughness = 0.95
	plane.material = ground_mat
	ground_mesh_inst.mesh = plane
	ground_mesh_inst.position = Vector3(0.0, -0.02, 0.0)
	add_child(ground_mesh_inst)

	var n := _road_polyline.size()
	var half_w := ROAD_WIDTH * 0.5

	var asphalt_st := SurfaceTool.new()
	asphalt_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var yellow_st := SurfaceTool.new()
	yellow_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var curb_st := SurfaceTool.new()
	curb_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var yellow_curb_st := SurfaceTool.new()
	yellow_curb_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var black_curb_st := SurfaceTool.new()
	black_curb_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var murram_st := SurfaceTool.new()
	murram_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dash_st := SurfaceTool.new()
	dash_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var hazard_zones: Array[Vector2] = [
		Vector2(-140.0, -200.0),
		Vector2(280.0, -10.0),
		Vector2(20.0, 220.0),
		Vector2(-340.0, 90.0),
		Vector2(-340.0, -110.0),
		Vector2(80.0, -200.0),
		Vector2(-170.0, 220.0),
	]

	for i in range(n):
		var i_next := (i + 1) % n
		var p0 := _road_polyline[i]
		var p1 := _road_polyline[i_next]
		var l0 := _get_left_dir(i)
		var l1 := _get_left_dir(i_next)

		var c0 := Vector3(p0.x, 0.01, p0.y)
		var c1 := Vector3(p1.x, 0.01, p1.y)
		_add_quad(asphalt_st, c0 + l0 * half_w, c0 - l0 * half_w, c1 - l1 * half_w, c1 + l1 * half_w, Vector3.UP)

		var y0 := Vector3(p0.x, 0.024, p0.y)
		var y1 := Vector3(p1.x, 0.024, p1.y)
		_add_quad(yellow_st, y0 + l0 * (half_w - 0.18), y0 + l0 * (half_w - 0.38), y1 + l1 * (half_w - 0.38), y1 + l1 * (half_w - 0.18), Vector3.UP)
		_add_quad(yellow_st, y0 - l0 * (half_w - 0.38), y0 - l0 * (half_w - 0.18), y1 - l1 * (half_w - 0.18), y1 - l1 * (half_w - 0.38), Vector3.UP)
		_add_quad(yellow_st, y0 + l0 * 0.31, y0 + l0 * 0.17, y1 + l1 * 0.17, y1 + l1 * 0.31, Vector3.UP)
		_add_quad(yellow_st, y0 - l0 * 0.17, y0 - l0 * 0.31, y1 - l1 * 0.31, y1 - l1 * 0.17, Vector3.UP)

		var m0 := Vector3(p0.x, 0.005, p0.y)
		var m1 := Vector3(p1.x, 0.005, p1.y)
		_add_quad(murram_st, m0 + l0 * (half_w + 3.5), m0 + l0 * (half_w + 0.9), m1 + l1 * (half_w + 0.9), m1 + l1 * (half_w + 3.5), Vector3.UP)
		_add_quad(murram_st, m0 - l0 * (half_w + 0.9), m0 - l0 * (half_w + 3.5), m1 - l1 * (half_w + 3.5), m1 - l1 * (half_w + 0.9), Vector3.UP)

		var mid2 := (p0 + p1) * 0.5
		var near_hazard := false
		for hz in hazard_zones:
			if mid2.distance_to(hz) < 24.0:
				near_hazard = true
				break
		if near_hazard:
			var curb_subs := 5
			for cs in range(curb_subs):
				var ct0 := float(cs) / float(curb_subs)
				var ct1 := float(cs + 1) / float(curb_subs)
				var cp0 := p0.lerp(p1, ct0)
				var cp1 := p0.lerp(p1, ct1)
				var cl0 := l0.lerp(l1, ct0).normalized()
				var cl1 := l0.lerp(l1, ct1).normalized()
				var target_st := yellow_curb_st if ((i * curb_subs + cs) % 2 == 0) else black_curb_st
				_add_curb_segment(target_st, cp0, cp1, cl0, cl1, half_w, half_w + 0.9)
				_add_curb_segment(target_st, cp0, cp1, -cl0, -cl1, half_w, half_w + 0.9)
		else:
			_add_curb_segment(curb_st, p0, p1, l0, l1, half_w, half_w + 0.9)
			_add_curb_segment(curb_st, p0, p1, -l0, -l1, half_w, half_w + 0.9)

		var seg_len := p0.distance_to(p1)
		var dash_count := maxi(1, int(round(seg_len / 7.0)))
		var lane_div := ROAD_WIDTH * 0.25
		for d in range(dash_count):
			var t0 := float(d) / float(dash_count)
			var t1 := (float(d) + 0.52) / float(dash_count)
			var dp0 := p0.lerp(p1, t0)
			var dp1 := p0.lerp(p1, t1)
			var dl := l0.lerp(l1, (t0 + t1) * 0.5).normalized()
			var dc0 := Vector3(dp0.x, 0.026, dp0.y)
			var dc1 := Vector3(dp1.x, 0.026, dp1.y)
			var c_left0 := dc0 + dl * lane_div
			var c_left1 := dc1 + dl * lane_div
			_add_quad(dash_st, c_left0 + dl * 0.11, c_left0 - dl * 0.11, c_left1 - dl * 0.11, c_left1 + dl * 0.11, Vector3.UP)
			var c_right0 := dc0 - dl * lane_div
			var c_right1 := dc1 - dl * lane_div
			_add_quad(dash_st, c_right0 + dl * 0.11, c_right0 - dl * 0.11, c_right1 - dl * 0.11, c_right1 + dl * 0.11, Vector3.UP)

	var asphalt_mat := StandardMaterial3D.new()
	if ResourceLoader.exists(ASPHALT_COLOR_TEX) and ResourceLoader.exists(ASPHALT_NORMAL_TEX) and ResourceLoader.exists(ASPHALT_ROUGH_TEX):
		asphalt_mat.albedo_color = Color.WHITE
		asphalt_mat.albedo_texture = load(ASPHALT_COLOR_TEX)
		asphalt_mat.normal_enabled = true
		asphalt_mat.normal_texture = load(ASPHALT_NORMAL_TEX)
		asphalt_mat.normal_scale = 0.85
		asphalt_mat.roughness = 1.0
		asphalt_mat.roughness_texture = load(ASPHALT_ROUGH_TEX)
		asphalt_mat.uv1_triplanar = true
		asphalt_mat.uv1_world_triplanar = true
		asphalt_mat.uv1_scale = Vector3(0.22, 0.22, 0.22)
	else:
		asphalt_mat.albedo_color = Color(0.18, 0.19, 0.21)
		asphalt_mat.roughness = 0.88
	_commit_mesh(asphalt_st, "RoadAsphalt", asphalt_mat)

	var yellow_mat := StandardMaterial3D.new()
	yellow_mat.albedo_color = Color(0.95, 0.76, 0.12)
	yellow_mat.roughness = 0.65
	_commit_mesh(yellow_st, "RoadEdgeLines", yellow_mat)

	var curb_mat := StandardMaterial3D.new()
	curb_mat.albedo_color = Color(0.55, 0.56, 0.54)
	curb_mat.roughness = 0.9
	_commit_mesh(curb_st, "RoadCurbs", curb_mat)

	var yellow_curb_mat := StandardMaterial3D.new()
	yellow_curb_mat.albedo_color = Color(0.95, 0.76, 0.10)
	yellow_curb_mat.roughness = 0.72
	_commit_mesh(yellow_curb_st, "RoadCurbsYellow", yellow_curb_mat)

	var black_curb_mat := StandardMaterial3D.new()
	black_curb_mat.albedo_color = Color(0.10, 0.10, 0.12)
	black_curb_mat.roughness = 0.75
	_commit_mesh(black_curb_st, "RoadCurbsBlack", black_curb_mat)

	var murram_mat := StandardMaterial3D.new()
	murram_mat.albedo_color = Color(0.54, 0.30, 0.19)
	murram_mat.roughness = 0.94
	_commit_mesh(murram_st, "RoadMurramShoulders", murram_mat)

	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.92, 0.93, 0.95)
	white_mat.roughness = 0.65
	_commit_mesh(dash_st, "RoadCenterDashes", white_mat)


func _get_left_dir(idx: int) -> Vector3:
	var n := _road_polyline.size()
	var prev_pt := _road_polyline[(idx - 1 + n) % n]
	var next_pt := _road_polyline[(idx + 1) % n]
	var t2 := (next_pt - prev_pt).normalized()
	if t2.length_squared() < 0.0001:
		t2 = Vector2.RIGHT
	var t3 := Vector3(t2.x, 0.0, t2.y).normalized()
	return Vector3.UP.cross(t3).normalized()


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want_normal: Vector3 = Vector3.UP) -> void:
	var n := want_normal.normalized()
	if n.length_squared() < 0.0001:
		n = Vector3.UP
	# Godot CW front-face convention: (b - a).cross(c - a) points opposite to outward normal
	if (b - a).cross(c - a).dot(n) <= 0.0:
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(b)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(d)
	else:
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(d)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(b)


func _add_curb_segment(st: SurfaceTool, p0: Vector2, p1: Vector2, dir0: Vector3, dir1: Vector3, inner_r: float, outer_r: float) -> void:
	var h := 0.14
	var i0_b := Vector3(p0.x, 0.0, p0.y) + dir0 * inner_r
	var i1_b := Vector3(p1.x, 0.0, p1.y) + dir1 * inner_r
	var i0_t := Vector3(p0.x, h, p0.y) + dir0 * inner_r
	var i1_t := Vector3(p1.x, h, p1.y) + dir1 * inner_r
	var o0_t := Vector3(p0.x, h, p0.y) + dir0 * outer_r
	var o1_t := Vector3(p1.x, h, p1.y) + dir1 * outer_r
	_add_quad(st, o0_t, i0_t, i1_t, o1_t, Vector3.UP)
	var side_n := -((dir0 + dir1) * 0.5).normalized()
	_add_quad(st, i0_t, i0_b, i1_b, i1_t, side_n)


func _commit_mesh(st: SurfaceTool, node_name: String, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)


func _build_stages() -> void:
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.23, 0.27, 0.31)
	steel_mat.metallic = 0.72
	steel_mat.roughness = 0.40

	var canopy_mat := StandardMaterial3D.new()
	canopy_mat.albedo_color = Color(0.66, 0.71, 0.75)
	canopy_mat.metallic = 0.55
	canopy_mat.roughness = 0.34

	var bench_mat := StandardMaterial3D.new()
	bench_mat.albedo_color = Color(0.38, 0.42, 0.45)
	bench_mat.metallic = 0.50
	bench_mat.roughness = 0.52

	var platform_mat := StandardMaterial3D.new()
	platform_mat.albedo_color = Color(0.55, 0.52, 0.48)
	platform_mat.roughness = 0.88

	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.55, 0.76, 0.87, 0.32)
	glass_mat.roughness = 0.14
	glass_mat.metallic = 0.22

	var layby_mat := StandardMaterial3D.new()
	layby_mat.albedo_color = Color(0.27, 0.29, 0.31)
	layby_mat.roughness = 0.88

	for i in range(STAGE_NAMES.size()):
		var cfg := STAGE_DEFS[i]
		var center_pos: Vector3 = cfg["pos"]
		var fwd: Vector3 = (cfg["fwd"] as Vector3).normalized()
		var left_dir := Vector3.UP.cross(fwd).normalized()
		var basis := Basis(left_dir, Vector3.UP, fwd).orthonormalized()

		var zone_pos := center_pos + left_dir * (ROAD_WIDTH * 0.375)
		var curb_pos := center_pos + left_dir * (ROAD_WIDTH * 0.5 + 2.8)

		var stage_root := Node3D.new()
		stage_root.name = "Stage_%d" % (i + 1)
		stage_root.position = zone_pos
		stage_root.basis = basis
		add_child(stage_root)

		var area := Area3D.new()
		area.name = "StageArea"
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(6.2, 4.5, 16.0)
		col.shape = shape
		col.position = Vector3(0.0, 1.5, 0.0)
		area.add_child(col)
		stage_root.add_child(area)

		var marker_mat := StandardMaterial3D.new()
		marker_mat.albedo_color = Color(0.15, 0.85, 0.45)
		marker_mat.emission_enabled = true
		marker_mat.emission = Color(0.15, 0.95, 0.5)
		marker_mat.emission_energy_multiplier = 2.0

		var ground_ring := MeshInstance3D.new()
		var ring_mesh := BoxMesh.new()
		ring_mesh.size = Vector3(5.2, 0.06, 14.5)
		ground_ring.mesh = ring_mesh
		ground_ring.material_override = marker_mat
		ground_ring.position = Vector3(0.0, 0.04, 0.0)
		stage_root.add_child(ground_ring)

		# Asphalt lay-by pad + curved Nairobi interlocking-paver shelter on left curb
		var shelter := Node3D.new()
		shelter.name = "Shelter_%d" % (i + 1)
		shelter.position = curb_pos
		shelter.basis = basis
		add_child(shelter)

		var layby := MeshInstance3D.new()
		var layby_box := BoxMesh.new()
		layby_box.size = Vector3(3.4, 0.04, 22.0)
		layby.mesh = layby_box
		layby.material_override = layby_mat
		layby.position = Vector3(-1.9, 0.015, 0.0)
		shelter.add_child(layby)

		var platform := MeshInstance3D.new()
		var plat_box := BoxMesh.new()
		plat_box.size = Vector3(3.4, 0.24, 12.6)
		platform.mesh = plat_box
		platform.material_override = platform_mat
		platform.position = Vector3(0.15, 0.06, 0.0)
		shelter.add_child(platform)

		var canopy := MeshInstance3D.new()
		var canopy_box := BoxMesh.new()
		canopy_box.size = Vector3(2.8, 0.14, 9.0)
		canopy.mesh = canopy_box
		canopy.material_override = canopy_mat
		canopy.position = Vector3(0.15, 3.16, 0.0)
		canopy.rotation = Vector3(0.0, 0.0, 0.14)
		shelter.add_child(canopy)

		var back_glass := MeshInstance3D.new()
		var bg_box := BoxMesh.new()
		bg_box.size = Vector3(0.08, 2.45, 8.2)
		back_glass.mesh = bg_box
		back_glass.material_override = glass_mat
		back_glass.position = Vector3(1.12, 1.65, 0.0)
		shelter.add_child(back_glass)

		for sz: float in [-4.15, 4.15]:
			var side_glass := MeshInstance3D.new()
			var sg_box := BoxMesh.new()
			sg_box.size = Vector3(1.7, 2.35, 0.08)
			side_glass.mesh = sg_box
			side_glass.material_override = glass_mat
			side_glass.position = Vector3(0.28, 1.60, sz)
			shelter.add_child(side_glass)

		# Slatted commuter bench (seat top at y = 0.62m)
		var bench := MeshInstance3D.new()
		var bench_box := BoxMesh.new()
		bench_box.size = Vector3(0.58, 0.09, 6.8)
		bench.mesh = bench_box
		bench.material_override = bench_mat
		bench.position = Vector3(0.58, 0.62, 0.0)
		shelter.add_child(bench)

		var post_box := BoxMesh.new()
		post_box.size = Vector3(0.14, 2.9, 0.14)
		for pz: float in [-4.15, -1.4, 1.4, 4.15]:
			var post := MeshInstance3D.new()
			post.mesh = post_box
			post.material_override = steel_mat
			post.position = Vector3(1.12, 1.62, pz)
			shelter.add_child(post)

		var beacon := MeshInstance3D.new()
		var beacon_box := BoxMesh.new()
		beacon_box.size = Vector3(0.36, 6.2, 0.36)
		beacon.mesh = beacon_box
		beacon.material_override = marker_mat
		beacon.position = Vector3(0.1, 3.1, 5.2)
		shelter.add_child(beacon)

		var label := Label3D.new()
		label.text = "%d. %s" % [i + 1, STAGE_NAMES[i]]
		label.font_size = 72
		label.pixel_size = 0.015
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.shaded = false
		label.modulate = Color(1.0, 0.96, 0.72)
		label.outline_modulate = Color(0.05, 0.08, 0.06)
		label.outline_size = 10
		label.position = Vector3(0.1, 7.6, 0.0)
		shelter.add_child(label)

		_stage_entries.append({
			"area": area,
			"world_pos": zone_pos,
			"fwd": fwd,
			"marker_mat": marker_mat,
			"beacon": beacon,
		})


func _build_radar_zones() -> void:
	var defs: Array[Dictionary] = [
		{"pos": Vector3(135.0, 0.0, 220.0),  "fwd": Vector3(-1.0, 0.0, 0.0)}, # Mombasa Rd
		{"pos": Vector3(-340.0, 0.0, -10.0), "fwd": Vector3(0.0, 0.0, -1.0)}, # Outer Expressway
	]
	for i in range(defs.size()):
		var cfg := defs[i]
		var pos: Vector3 = cfg["pos"]
		var fwd: Vector3 = (cfg["fwd"] as Vector3).normalized()
		var left_dir := Vector3.UP.cross(fwd).normalized()
		var basis := Basis(left_dir, Vector3.UP, fwd).orthonormalized()

		var radar := Node3D.new()
		radar.name = "SpeedRadar_%d" % (i + 1)
		radar.position = pos
		radar.basis = basis
		add_child(radar)

		var area := Area3D.new()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(ROAD_WIDTH, 4.5, 18.0)
		col.shape = shape
		col.position = Vector3(0.0, 1.5, 0.0)
		area.add_child(col)
		radar.add_child(area)

		var post := MeshInstance3D.new()
		var post_box := BoxMesh.new()
		post_box.size = Vector3(0.35, 4.5, 0.35)
		var post_mat := StandardMaterial3D.new()
		post_mat.albedo_color = Color(0.95, 0.72, 0.1)
		post.mesh = post_box
		post.material_override = post_mat
		post.position = Vector3(ROAD_WIDTH * 0.5 + 1.4, 2.25, 0.0)
		radar.add_child(post)

		var label := Label3D.new()
		label.text = "NTSA RADAR\n50 km/h"
		label.font_size = 64
		label.pixel_size = 0.014
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.shaded = false
		label.modulate = Color(1.0, 0.3, 0.22)
		label.position = Vector3(ROAD_WIDTH * 0.5 + 1.4, 5.2, 0.0)
		radar.add_child(label)

		_radar_entries.append({
			"area": area,
			"world_pos": pos,
			"cooldown": 0.0,
		})


func _build_intersections() -> void:
	var defs: Array[Dictionary] = [
		{"pos": Vector3(80.0, 0.0, -200.0),  "fwd": Vector3(1.0, 0.0, 0.0),  "phase": 0.0},
		{"pos": Vector3(-170.0, 0.0, 220.0), "fwd": Vector3(-1.0, 0.0, 0.0), "phase": 4.5},
	]
	var cross_mat := StandardMaterial3D.new()
	cross_mat.albedo_color = Color(0.14, 0.15, 0.17)
	cross_mat.roughness = 0.88

	var stop_line_mat := StandardMaterial3D.new()
	stop_line_mat.albedo_color = Color(0.95, 0.95, 0.95)

	for i in range(defs.size()):
		var cfg := defs[i]
		var pos: Vector3 = cfg["pos"]
		var fwd: Vector3 = (cfg["fwd"] as Vector3).normalized()
		var left_dir := Vector3.UP.cross(fwd).normalized()
		var basis := Basis(left_dir, Vector3.UP, fwd).orthonormalized()

		var cross := MeshInstance3D.new()
		cross.name = "CrossRoad_%d" % (i + 1)
		var cross_box := BoxMesh.new()
		cross_box.size = Vector3(95.0, 0.018, 12.0)
		cross.mesh = cross_box
		cross.material_override = cross_mat
		cross.position = pos + Vector3(0.0, 0.008, 0.0)
		cross.basis = basis
		add_child(cross)

		var stop_line := MeshInstance3D.new()
		var stop_box := BoxMesh.new()
		stop_box.size = Vector3(ROAD_WIDTH * 0.48, 0.03, 0.65)
		stop_line.mesh = stop_box
		stop_line.material_override = stop_line_mat
		stop_line.position = pos - fwd * 8.0 + left_dir * (ROAD_WIDTH * 0.25) + Vector3(0.0, 0.02, 0.0)
		stop_line.basis = basis
		add_child(stop_line)

		var light_node := TrafficLightNode.new()
		light_node.name = "TrafficLight_%d" % (i + 1)
		light_node.timer = float(cfg["phase"])
		light_node.position = pos + fwd * 6.5 + left_dir * (ROAD_WIDTH * 0.5 + 1.5)
		light_node.basis = basis

		var pole := MeshInstance3D.new()
		var pole_mesh := BoxMesh.new()
		pole_mesh.size = Vector3(0.3, 5.8, 0.3)
		var pole_mat := StandardMaterial3D.new()
		pole_mat.albedo_color = Color(0.22, 0.24, 0.26)
		pole.mesh = pole_mesh
		pole.material_override = pole_mat
		pole.position = Vector3(0.0, 2.9, 0.0)
		light_node.add_child(pole)

		var housing := MeshInstance3D.new()
		var housing_mesh := BoxMesh.new()
		housing_mesh.size = Vector3(0.65, 1.85, 0.55)
		housing.mesh = housing_mesh
		housing.material_override = pole_mat
		housing.position = Vector3(0.0, 5.2, 0.0)
		light_node.add_child(housing)

		light_node.red_mat = _make_signal_bulb(light_node, Vector3(0.0, 5.75, -0.32), Color(1.0, 0.18, 0.14))
		light_node.yellow_mat = _make_signal_bulb(light_node, Vector3(0.0, 5.20, -0.32), Color(1.0, 0.82, 0.12))
		light_node.green_mat = _make_signal_bulb(light_node, Vector3(0.0, 4.65, -0.32), Color(0.16, 0.95, 0.35))

		var stop_bar := StaticBody3D.new()
		stop_bar.collision_layer = 8
		stop_bar.collision_mask = 0
		stop_bar.position = Vector3(-(ROAD_WIDTH * 0.25 + 1.5), 1.0, -14.5)
		var bar_col := CollisionShape3D.new()
		var bar_shape := BoxShape3D.new()
		bar_shape.size = Vector3(ROAD_WIDTH * 0.49, 2.0, 0.6)
		bar_col.shape = bar_shape
		stop_bar.add_child(bar_col)
		light_node.add_child(stop_bar)

		var oncoming_stop_bar := StaticBody3D.new()
		oncoming_stop_bar.collision_layer = 8
		oncoming_stop_bar.collision_mask = 0
		oncoming_stop_bar.position = Vector3(-(ROAD_WIDTH * 0.75 + 1.5), 1.0, 1.5)
		var obar_col := CollisionShape3D.new()
		var obar_shape := BoxShape3D.new()
		obar_shape.size = Vector3(ROAD_WIDTH * 0.49, 2.0, 0.6)
		obar_col.shape = obar_shape
		oncoming_stop_bar.add_child(obar_col)
		light_node.add_child(oncoming_stop_bar)

		light_node.stop_collider = bar_col
		light_node.oncoming_stop_collider = obar_col

		add_child(light_node)
		_traffic_lights.append(light_node)

		var detector := Area3D.new()
		detector.name = "RedLightDetector_%d" % (i + 1)
		detector.position = pos - fwd * 5.0 + left_dir * (ROAD_WIDTH * 0.25)
		detector.basis = basis
		var det_col := CollisionShape3D.new()
		var det_shape := BoxShape3D.new()
		det_shape.size = Vector3(ROAD_WIDTH * 0.49, 4.0, 4.5)
		det_col.shape = det_shape
		det_col.position = Vector3(0.0, 1.5, 0.0)
		detector.add_child(det_col)
		add_child(detector)

		_intersection_entries.append({
			"area": detector,
			"light": light_node,
			"world_pos": detector.position,
			"cooldown": 0.0,
		})


func _make_signal_bulb(parent_node: Node3D, local_pos: Vector3, emission_color: Color) -> StandardMaterial3D:
	var bulb := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.42, 0.42, 0.14)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = emission_color * 0.25
	mat.emission = emission_color
	mat.emission_energy_multiplier = 3.2
	bulb.mesh = box
	bulb.material_override = mat
	bulb.position = local_pos
	parent_node.add_child(bulb)
	return mat


func _build_fuel_bay() -> void:
	var center_pos := Vector3(-80.0, 0.0, 220.0)
	var fwd := Vector3(-1.0, 0.0, 0.0)
	var left_dir := Vector3.UP.cross(fwd).normalized()
	var basis := Basis(left_dir, Vector3.UP, fwd).orthonormalized()

	var bay_root := Node3D.new()
	bay_root.name = "DieselFuelBay"
	bay_root.position = center_pos + left_dir * (ROAD_WIDTH * 0.375)
	bay_root.basis = basis
	add_child(bay_root)

	_fuel_bay_area = Area3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6.0, 4.5, 14.0)
	col.shape = shape
	col.position = Vector3(0.0, 1.5, 0.0)
	_fuel_bay_area.add_child(col)
	bay_root.add_child(_fuel_bay_area)

	var green_glow := StandardMaterial3D.new()
	green_glow.albedo_color = Color(0.12, 0.92, 0.35)
	green_glow.emission_enabled = true
	green_glow.emission = Color(0.15, 1.0, 0.4)
	green_glow.emission_energy_multiplier = 2.2

	var pad := MeshInstance3D.new()
	var pad_mesh := BoxMesh.new()
	pad_mesh.size = Vector3(5.2, 0.07, 13.0)
	pad.mesh = pad_mesh
	pad.material_override = green_glow
	pad.position = Vector3(0.0, 0.04, 0.0)
	bay_root.add_child(pad)

	var pump := MeshInstance3D.new()
	var pump_mesh := BoxMesh.new()
	pump_mesh.size = Vector3(1.4, 2.4, 3.2)
	pump.mesh = pump_mesh
	pump.material_override = green_glow
	pump.position = Vector3(ROAD_WIDTH * 0.125 + 1.8, 1.2, 0.0)
	bay_root.add_child(pump)

	var label := Label3D.new()
	label.text = "DIESEL FUEL BAY\n15 KES / %"
	label.font_size = 64
	label.pixel_size = 0.015
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.shaded = false
	label.modulate = Color(0.35, 1.0, 0.55)
	label.position = Vector3(ROAD_WIDTH * 0.125 + 1.8, 3.6, 0.0)
	bay_root.add_child(label)


func _build_nairobi_buildings() -> void:
	var build_rng := RandomNumberGenerator.new()
	build_rng.seed = 332026

	var footprints: Array[Rect2] = []
	if _landmarks != null and _landmarks.has_method("get_landmark_footprints"):
		footprints = _landmarks.get_landmark_footprints()

	var available_cbd: Array[Dictionary] = []
	var available_suburb: Array[Dictionary] = []
	for entry in COMMERCIAL_BUILDINGS:
		var p: String = str(entry["path"])
		if ResourceLoader.exists(p):
			if bool(entry["cbd"]):
				available_cbd.append(entry)
			else:
				available_suburb.append(entry)
	if available_cbd.is_empty():
		available_cbd = available_suburb

	if available_suburb.is_empty() and available_cbd.is_empty():
		_build_fallback_nairobi_buildings(build_rng, footprints)
		return

	var transforms_by_path: Dictionary = {}
	var placed_count := 0
	var fuel_pos := Vector2(-80.0, 220.0)
	var kicc_pos := Vector2(-90.0, -145.0)

	for _attempt in range(750):
		if placed_count >= 105:
			break
		var x := build_rng.randf_range(-440.0, 380.0)
		var z := build_rng.randf_range(-300.0, 320.0)
		var p2 := Vector2(x, z)

		if absf(x - 80.0) < 16.0 and absf(z - (-200.0)) < 58.0:
			continue
		if absf(x - (-170.0)) < 16.0 and absf(z - 220.0) < 58.0:
			continue
		if p2.distance_to(fuel_pos) < 22.0 or p2.distance_to(kicc_pos) < 24.0:
			continue

		var inside_landmark := false
		for fp in footprints:
			if fp.has_point(p2):
				inside_landmark = true
				break
		if inside_landmark:
			continue

		var near_stage := false
		for st_entry in _stage_entries:
			var st_pos: Vector3 = st_entry["world_pos"]
			if p2.distance_to(Vector2(st_pos.x, st_pos.z)) < 22.0:
				near_stage = true
				break
		if near_stage:
			continue

		var in_cbd := (z < -90.0 and x > -260.0 and x < 240.0)
		var pool: Array[Dictionary] = available_cbd if (in_cbd and not available_cbd.is_empty()) else available_suburb
		if pool.is_empty():
			pool = available_cbd
		var chosen: Dictionary = pool[build_rng.randi() % pool.size()]

		var floors := build_rng.randi_range(5, 8) if in_cbd else build_rng.randi_range(2, 4)
		var target_h := float(floors) * 3.2
		var sz: Vector3 = chosen["size"]
		var min_y: float = float(chosen["min_y"])
		var center_xz: Vector2 = chosen["center"]
		var s := target_h / maxf(sz.y, 0.01)
		var footprint_r := 0.5 * Vector2(sz.x, sz.z).length() * s

		if _distance_to_road(p2) < maxf(26.5, ROAD_WIDTH * 0.5 + 3.5 + 3.0 + footprint_r):
			continue

		var nearest := _nearest_road_point(p2)
		var dir2 := nearest - p2
		var yaw := atan2(dir2.x, dir2.y) if dir2.length_squared() > 0.0001 else 0.0

		var b_basis := Basis(Vector3.UP, yaw) * Basis().scaled(Vector3.ONE * s)
		var offset := b_basis * Vector3(-center_xz.x, -min_y, -center_xz.y)
		var b_xform := Transform3D(b_basis, Vector3(x, 0.0, z) + offset)

		var b_path: String = str(chosen["path"])
		if not transforms_by_path.has(b_path):
			var arr: Array[Transform3D] = []
			transforms_by_path[b_path] = arr
		(transforms_by_path[b_path] as Array[Transform3D]).append(b_xform)
		placed_count += 1

	var b_idx := 0
	for b_path_key in transforms_by_path.keys():
		var b_path := str(b_path_key)
		var list: Array[Transform3D] = transforms_by_path[b_path]
		_add_multimesh_group(b_path, list, "KenneyBuilding_%d" % b_idx)
		b_idx += 1

	_build_kicc_landmark()


func _build_fallback_nairobi_buildings(build_rng: RandomNumberGenerator, footprints: Array[Rect2]) -> void:
	var palettes: Array[Color] = [
		Color(0.68, 0.65, 0.60),
		Color(0.36, 0.48, 0.62),
		Color(0.72, 0.46, 0.34),
	]
	var transforms_by_palette: Array[Array] = [[], [], []]
	var candidates := 0
	for _attempt in range(500):
		if candidates >= 105:
			break
		var x := build_rng.randf_range(-430.0, 370.0)
		var z := build_rng.randf_range(-290.0, 310.0)
		var p2 := Vector2(x, z)
		if _distance_to_road(p2) < 22.0:
			continue
		var inside_landmark := false
		for fp in footprints:
			if fp.has_point(p2):
				inside_landmark = true
				break
		if inside_landmark:
			continue
		var in_cbd := (z < -90.0 and x > -260.0 and x < 240.0)
		var w := build_rng.randf_range(12.0, 24.0)
		var d := build_rng.randf_range(12.0, 24.0)
		var h := build_rng.randf_range(16.0, 26.0) if in_cbd else build_rng.randf_range(6.4, 12.8)
		var b_xform := Transform3D(Basis().scaled(Vector3(w, h, d)), Vector3(x, h * 0.5, z))
		transforms_by_palette[build_rng.randi() % palettes.size()].append(b_xform)
		candidates += 1

	for p_idx in range(palettes.size()):
		var list: Array = transforms_by_palette[p_idx]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		var mat := StandardMaterial3D.new()
		mat.albedo_color = palettes[p_idx]
		mat.roughness = 0.8
		box.material = mat
		mm.mesh = box
		mm.instance_count = list.size()
		for idx in range(list.size()):
			mm.set_instance_transform(idx, list[idx])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "CityBuildings_%d" % p_idx
		mmi.multimesh = mm
		add_child(mmi)

	_build_kicc_landmark()


func _build_kicc_landmark() -> void:
	var kicc_group := Node3D.new()
	kicc_group.name = "KICC_Landmark"
	kicc_group.position = Vector3(-90.0, 0.0, -145.0)
	add_child(kicc_group)

	var kicc_mat := StandardMaterial3D.new()
	kicc_mat.albedo_color = Color(0.76, 0.58, 0.42)
	kicc_mat.roughness = 0.75

	var tower := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 11.0
	cyl.bottom_radius = 12.5
	cyl.height = 76.0
	cyl.radial_segments = 16
	tower.mesh = cyl
	tower.material_override = kicc_mat
	tower.position = Vector3(0.0, 38.0, 0.0)
	kicc_group.add_child(tower)

	var cap := MeshInstance3D.new()
	var cap_cyl := CylinderMesh.new()
	cap_cyl.top_radius = 13.5
	cap_cyl.bottom_radius = 9.5
	cap_cyl.height = 5.0
	cap_cyl.radial_segments = 16
	cap.mesh = cap_cyl
	cap.material_override = kicc_mat
	cap.position = Vector3(0.0, 78.5, 0.0)
	kicc_group.add_child(cap)

	var beacon := MeshInstance3D.new()
	var beacon_sphere := SphereMesh.new()
	beacon_sphere.radius = 0.8
	beacon_sphere.height = 1.6
	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.albedo_color = Color(1.0, 0.18, 0.18)
	beacon_mat.emission_enabled = true
	beacon_mat.emission = Color(1.0, 0.18, 0.18)
	beacon_mat.emission_energy_multiplier = 3.2
	beacon.mesh = beacon_sphere
	beacon.material_override = beacon_mat
	beacon.position = Vector3(0.0, 86.0, 0.0)
	kicc_group.add_child(beacon)


func _build_roadside_props() -> void:
	var n := _road_polyline.size()
	if n < 3:
		return

	var light_xforms: Array[Transform3D] = []
	var barrier_xforms: Array[Transform3D] = []
	var cone_xforms: Array[Transform3D] = []
	var tree_trunk_xforms: Array[Transform3D] = []
	var tree_canopy_xforms: Array[Transform3D] = []

	var skip_points: Array[Vector2] = [
		Vector2(-80.0, 220.0),
		Vector2(80.0, -200.0),
		Vector2(-170.0, 220.0),
	]
	for st in _stage_entries:
		var p3: Vector3 = st["world_pos"]
		skip_points.append(Vector2(p3.x, p3.z))
	for rd in _radar_entries:
		var rp3: Vector3 = rd["world_pos"]
		skip_points.append(Vector2(rp3.x, rp3.z))
	for tl in _traffic_lights:
		if tl is Node3D:
			var tp3: Vector3 = (tl as Node3D).position
			skip_points.append(Vector2(tp3.x, tp3.z))

	var loop_centroid := Vector2(-30.0, 10.0)
	var half_w := ROAD_WIDTH * 0.5
	var accum_dist := 0.0
	var next_prop_dist := 20.0
	var slot_idx := 0

	for i in range(n):
		var p0 := _road_polyline[i]
		var p1 := _road_polyline[(i + 1) % n]
		var seg_len := p0.distance_to(p1)
		if seg_len < 0.01:
			continue
		var left3 := _get_left_dir(i)
		var left2 := Vector2(left3.x, left3.z).normalized()

		while accum_dist + seg_len >= next_prop_dist:
			var t := (next_prop_dist - accum_dist) / seg_len
			var pt2 := p0.lerp(p1, t)

			var cand_pos := pt2 + left2 * 10.0
			var cand_neg := pt2 - left2 * 10.0
			var outer2 := left2 if cand_pos.distance_to(loop_centroid) >= cand_neg.distance_to(loop_centroid) else -left2

			var blocked := false
			for sp in skip_points:
				if pt2.distance_to(sp) < 18.0:
					blocked = true
					break

			if not blocked:
				var to_road2 := -outer2
				var light_yaw := atan2(-to_road2.x, -to_road2.y)
				var light_pos2 := pt2 + outer2 * (half_w + 0.9 + 0.8)
				var light_scale := STREETLIGHT_TARGET_H / STREETLIGHT_HEIGHT
				light_xforms.append(Transform3D(
					Basis(Vector3.UP, light_yaw) * Basis().scaled(Vector3.ONE * light_scale),
					Vector3(light_pos2.x, 0.0, light_pos2.y)
				))

				if slot_idx % 2 == 1:
					var tree_pos2 := pt2 + outer2 * (half_w + 0.9 + 4.5)
					var tree_h := 4.4 + float(slot_idx % 3) * 0.9
					var trunk_h := tree_h * 0.48
					tree_trunk_xforms.append(Transform3D(
						Basis().scaled(Vector3(1.0, trunk_h, 1.0)),
						Vector3(tree_pos2.x, trunk_h * 0.5, tree_pos2.y)
					))
					var canopy_r := 1.65 + float(slot_idx % 2) * 0.35
					tree_canopy_xforms.append(Transform3D(
						Basis().scaled(Vector3(canopy_r, canopy_r * 1.15, canopy_r)),
						Vector3(tree_pos2.x, trunk_h + canopy_r * 0.75, tree_pos2.y)
					))

				if slot_idx % 5 == 2:
					var bar_pos2 := pt2 + outer2 * (half_w + 0.9 + 1.5)
					var bar_yaw := atan2(to_road2.x, to_road2.y)
					var bar_scale := BARRIER_TARGET_H / BARRIER_HEIGHT
					barrier_xforms.append(Transform3D(
						Basis(Vector3.UP, bar_yaw) * Basis().scaled(Vector3.ONE * bar_scale),
						Vector3(bar_pos2.x, 0.0, bar_pos2.y)
					))
					var cone_scale := CONE_TARGET_H / CONE_HEIGHT
					var along := Vector2(-outer2.y, outer2.x)
					var cone_pos2 := bar_pos2 + along * 1.4
					cone_xforms.append(Transform3D(
						Basis().scaled(Vector3.ONE * cone_scale),
						Vector3(cone_pos2.x, 0.0, cone_pos2.y)
					))

			slot_idx += 1
			next_prop_dist += 40.0

		accum_dist += seg_len

	if ResourceLoader.exists(STREETLIGHT_GLB):
		_add_multimesh_group(STREETLIGHT_GLB, light_xforms, "RoadsideStreetlights")
	if ResourceLoader.exists(BARRIER_GLB):
		_add_multimesh_group(BARRIER_GLB, barrier_xforms, "RoadsideBarriers")
	if ResourceLoader.exists(CONE_GLB):
		_add_multimesh_group(CONE_GLB, cone_xforms, "RoadsideCones")

	if not tree_trunk_xforms.is_empty():
		var trunk_mm := MultiMesh.new()
		trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
		var trunk_mesh := CylinderMesh.new()
		trunk_mesh.top_radius = 0.20
		trunk_mesh.bottom_radius = 0.28
		trunk_mesh.height = 1.0
		trunk_mesh.radial_segments = 6
		var trunk_mat := StandardMaterial3D.new()
		trunk_mat.albedo_color = Color(0.36, 0.24, 0.14)
		trunk_mat.roughness = 0.92
		trunk_mesh.material = trunk_mat
		trunk_mm.mesh = trunk_mesh
		trunk_mm.instance_count = tree_trunk_xforms.size()
		for idx in range(tree_trunk_xforms.size()):
			trunk_mm.set_instance_transform(idx, tree_trunk_xforms[idx])
		var trunk_mmi := MultiMeshInstance3D.new()
		trunk_mmi.name = "RoadsideTreeTrunks"
		trunk_mmi.multimesh = trunk_mm
		add_child(trunk_mmi)

	if not tree_canopy_xforms.is_empty():
		var canopy_mm := MultiMesh.new()
		canopy_mm.transform_format = MultiMesh.TRANSFORM_3D
		var canopy_mesh := SphereMesh.new()
		canopy_mesh.radius = 1.0
		canopy_mesh.height = 1.7
		canopy_mesh.radial_segments = 8
		canopy_mesh.rings = 4
		var canopy_mat := StandardMaterial3D.new()
		canopy_mat.albedo_color = Color(0.16, 0.44, 0.18)
		canopy_mat.roughness = 0.85
		canopy_mesh.material = canopy_mat
		canopy_mm.mesh = canopy_mesh
		canopy_mm.instance_count = tree_canopy_xforms.size()
		for idx in range(tree_canopy_xforms.size()):
			canopy_mm.set_instance_transform(idx, tree_canopy_xforms[idx])
		var canopy_mmi := MultiMeshInstance3D.new()
		canopy_mmi.name = "RoadsideTreeCanopies"
		canopy_mmi.multimesh = canopy_mm
		add_child(canopy_mmi)


func _glb_parts(path: String) -> Array:
	if _glb_cache.has(path):
		return _glb_cache[path]
	var parts: Array = []
	if not ResourceLoader.exists(path):
		_glb_cache[path] = parts
		return parts
	var packed := load(path) as PackedScene
	if packed == null:
		_glb_cache[path] = parts
		return parts
	var inst := packed.instantiate()
	if inst is Node3D:
		_collect_glb_parts_recursive(inst as Node3D, inst, parts)
	inst.free()
	_glb_cache[path] = parts
	return parts


func _collect_glb_parts_recursive(root_node: Node3D, cur: Node, out: Array) -> void:
	if cur is MeshInstance3D:
		var mi := cur as MeshInstance3D
		if mi.mesh != null:
			var rel := Transform3D.IDENTITY
			var p: Node = mi
			while p != null and p != root_node:
				if p is Node3D:
					rel = (p as Node3D).transform * rel
				p = p.get_parent()
			out.append({"mesh": mi.mesh, "xform": rel, "mat": mi.material_override})
	for ch in cur.get_children():
		_collect_glb_parts_recursive(root_node, ch, out)


func _add_multimesh_group(path: String, transforms: Array[Transform3D], group_name: String) -> void:
	if transforms.is_empty():
		return
	var parts := _glb_parts(path)
	if parts.is_empty():
		return
	for part_idx in range(parts.size()):
		var part: Dictionary = parts[part_idx]
		var mesh_res := part["mesh"] as Mesh
		if mesh_res == null:
			continue
		var part_xform: Transform3D = part["xform"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh_res
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i, transforms[i] * part_xform)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d" % [group_name, part_idx]
		mmi.multimesh = mm
		var mat := part["mat"] as Material
		if mat != null:
			mmi.material_override = mat
		add_child(mmi)


func _nearest_road_point(p: Vector2) -> Vector2:
	var best_pt := p
	var min_dist := INF
	var n := _road_polyline.size()
	for i in range(n):
		var a := _road_polyline[i]
		var b := _road_polyline[(i + 1) % n]
		var ab := b - a
		var len_sq := ab.length_squared()
		var t := 0.0 if len_sq < 0.0001 else clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
		var cand := a + ab * t
		var d := p.distance_to(cand)
		if d < min_dist:
			min_dist = d
			best_pt = cand
	return best_pt


func _distance_to_road(p: Vector2) -> float:
	var min_dist := INF
	var n := _road_polyline.size()
	for i in range(n):
		var a := _road_polyline[i]
		var b := _road_polyline[(i + 1) % n]
		var d := _point_segment_distance(p, a, b)
		if d < min_dist:
			min_dist = d
	return min_dist


func _point_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _spawn_bus(shift_time: String) -> void:
	if not ResourceLoader.exists("res://scenes/bus.tscn"):
		return
	var bus_scene := load("res://scenes/bus.tscn") as PackedScene
	if bus_scene == null:
		return

	var bus_inst := bus_scene.instantiate() as Node3D
	if bus_inst == null:
		return
	bus_inst.name = "Bus"

	var fwd := Vector3(1.0, 0.0, 0.0)
	var left_dir := Vector3.UP.cross(fwd).normalized()
	var spawn_pos := Vector3(-220.0, 0.0, -200.0) + left_dir * (ROAD_WIDTH * 0.375)
	bus_inst.position = spawn_pos
	bus_inst.basis = Basis(left_dir, Vector3.UP, fwd).orthonormalized()
	if menu_mode:
		bus_inst.set("menu_mode", true)
	add_child(bus_inst)
	_bus = bus_inst

	if menu_mode and _bus.has_method("set_menu_mode"):
		_bus.set_menu_mode(true)
	if _bus.has_method("set_lights_enabled"):
		_bus.set_lights_enabled(shift_time != "daylight")


func _setup_menu_camera() -> void:
	_menu_camera = Camera3D.new()
	_menu_camera.name = "MenuShowroomCamera"
	_menu_camera.fov = 50.0
	_menu_camera.far = 650.0
	_menu_camera.current = true
	add_child(_menu_camera)
	_update_menu_camera(0.0)


func _update_menu_camera(delta: float) -> void:
	if _menu_camera == null or _bus == null or not is_instance_valid(_bus):
		return
	_menu_orbit_angle += delta * 0.14
	var angle := -0.56 + sin(_menu_orbit_angle) * 0.22
	var radius := 14.5
	var bpos := _bus.global_position
	var cam_pos := Vector3(bpos.x + cos(angle) * radius, 3.05, bpos.z + sin(angle) * radius)
	var look_target := Vector3(bpos.x + 1.8, 1.78, bpos.z + 3.4)
	_menu_camera.global_position = cam_pos
	if cam_pos.distance_squared_to(look_target) > 0.01:
		_menu_camera.look_at(look_target, Vector3.UP)


func _spawn_hud() -> void:
	if not ResourceLoader.exists("res://scenes/hud.tscn"):
		return
	var hud_scene := load("res://scenes/hud.tscn") as PackedScene
	if hud_scene == null:
		return
	var hud_inst := hud_scene.instantiate()
	if hud_inst != null:
		hud_inst.name = "HUD"
		add_child(hud_inst)


func _physics_process(delta: float) -> void:
	_world_time += delta
	if _bus == null or not is_instance_valid(_bus):
		_bus = get_tree().get_first_node_in_group("player_bus") as Node3D
		if _bus == null:
			return

	if menu_mode:
		_update_menu_camera(delta)
		if _passenger_system != null and _passenger_system.has_method("update_passengers"):
			_passenger_system.update_passengers(delta, _world_time, _bus, false, active_stage_index, comfort_rating, true)
		return

	_stage_prompt_cooldown = maxf(0.0, _stage_prompt_cooldown - delta)
	_fuel_prompt_cooldown = maxf(0.0, _fuel_prompt_cooldown - delta)
	_comfort_warn_cooldown = maxf(0.0, _comfort_warn_cooldown - delta)

	_process_active_stage()
	if _passenger_system != null and _passenger_system.has_method("update_passengers"):
		_passenger_system.update_passengers(delta, _world_time, _bus, in_stage_zone, active_stage_index, comfort_rating, false)
	_process_comfort(delta)
	_process_radar_zones(delta)
	_process_intersections(delta)
	_process_fuel_bay(delta)


func _is_bus_in_area(area: Area3D, world_pos: Vector3, fallback_radius: float) -> bool:
	if area != null and area.overlaps_body(_bus):
		return true
	var d := Vector2(_bus.global_position.x, _bus.global_position.z).distance_to(Vector2(world_pos.x, world_pos.z))
	return d <= fallback_radius


func _process_active_stage() -> void:
	if _stage_entries.is_empty():
		in_stage_zone = false
		return
	var entry := _stage_entries[active_stage_index]
	var area := entry["area"] as Area3D
	var pos: Vector3 = entry["world_pos"]

	in_stage_zone = _is_bus_in_area(area, pos, 7.5)
	if not in_stage_zone:
		return

	var exchange_active := get_boarding_phase() != "idle"
	if not exchange_active and _stage_prompt_cooldown <= 0.0:
		var speed := float(_bus.get("speed_kmh")) if "speed_kmh" in _bus else 0.0
		var doors := bool(_bus.get("doors_open")) if "doors_open" in _bus else false
		if speed >= 1.2:
			_stage_prompt_cooldown = 3.5
			status_message.emit("Stop at %s (<1 km/h) & open doors (E)" % get_active_stage_name())
		elif not doors:
			_stage_prompt_cooldown = 3.5
			status_message.emit("Open doors (E) at %s for commuters" % get_active_stage_name())


func _process_comfort(delta: float) -> void:
	var speed := float(_bus.get("speed_kmh")) if "speed_kmh" in _bus else 0.0
	var doors := bool(_bus.get("doors_open")) if "doors_open" in _bus else false
	var onboard := int(_bus.get("passengers_onboard")) if "passengers_onboard" in _bus else 0
	var accel := float(_bus.get("longitudinal_accel_mps2")) if "longitudinal_accel_mps2" in _bus else 0.0
	var throttle := float(_bus.get("throttle_level")) if "throttle_level" in _bus else 0.0
	var exchanging := get_boarding_phase() != "idle"

	var res := PassengerSystemScript.step_passenger_comfort(
		comfort_rating,
		maxf(0.0, -accel),
		speed,
		onboard,
		doors,
		throttle,
		exchanging,
		delta
	)
	comfort_rating = float(res["comfort_rating"])
	if "comfort_rating" in _bus:
		_bus.set("comfort_rating", comfort_rating)

	if _comfort_warn_cooldown <= 0.0:
		if bool(res["doors_open_pullaway"]):
			_comfort_warn_cooldown = 3.0
			status_message.emit("Close doors (E) before departing! Passenger comfort dropped")
		elif bool(res["harsh_braking"]):
			_comfort_warn_cooldown = 3.2
			status_message.emit("Harsh braking! Smooth deceleration keeps passengers comfortable")


func _on_passenger_boarded(fare_kes: int, _dest_stage_index: int) -> void:
	gross_fares += fare_kes
	total_passengers_carried += 1
	if _fare_audio != null and _fare_audio.stream != null:
		_fare_audio.play()


func _on_passenger_alighted(_stage_index: int) -> void:
	pass


func _on_stage_exchange_completed(stage_idx: int, boarded: int, alighted: int, fares_collected: int) -> void:
	var stage_label := STAGE_NAMES[stage_idx] if (stage_idx >= 0 and stage_idx < STAGE_NAMES.size()) else get_active_stage_name()
	if boarded > 0:
		fare_collected.emit(fares_collected, boarded)
		status_message.emit("Boarded %d pax (+%d KES) at %s" % [boarded, fares_collected, stage_label])
	elif alighted > 0:
		status_message.emit("%d commuters alighted safely at %s" % [alighted, stage_label])

	active_stage_index += 1
	if active_stage_index >= STAGE_NAMES.size():
		active_stage_index = 0
		completed_loops += 1

	_update_stage_visuals()
	stage_changed.emit(active_stage_index, get_active_stage_name())


func _update_stage_visuals() -> void:
	for i in range(_stage_entries.size()):
		var mat := _stage_entries[i]["marker_mat"] as StandardMaterial3D
		var beacon := _stage_entries[i]["beacon"] as MeshInstance3D
		var is_active := (i == active_stage_index)
		if mat != null:
			if is_active:
				mat.albedo_color = Color(0.15, 0.95, 0.45)
				mat.emission = Color(0.15, 1.0, 0.5)
				mat.emission_energy_multiplier = 2.6
			else:
				mat.albedo_color = Color(0.35, 0.38, 0.40)
				mat.emission = Color(0.25, 0.25, 0.28)
				mat.emission_energy_multiplier = 0.3
		if beacon != null:
			beacon.visible = is_active


func _process_radar_zones(delta: float) -> void:
	var speed := float(_bus.get("speed_kmh")) if "speed_kmh" in _bus else 0.0
	for entry in _radar_entries:
		entry["cooldown"] = maxf(0.0, float(entry["cooldown"]) - delta)
		var area := entry["area"] as Area3D
		var pos: Vector3 = entry["world_pos"]
		if _is_bus_in_area(area, pos, 8.5):
			if speed > float(speed_limit_kmh) and float(entry["cooldown"]) <= 0.0:
				entry["cooldown"] = FINE_COOLDOWN_SEC
				fines += FINE_AMOUNT
				fine_issued.emit("NTSA Speeding (>%d km/h)" % speed_limit_kmh, FINE_AMOUNT)
				if _radar_audio != null and _radar_audio.stream != null:
					_radar_audio.play()
				status_message.emit("NTSA FINE: %d KES - Speed Radar (>%d km/h)!" % [FINE_AMOUNT, speed_limit_kmh])


func _process_intersections(delta: float) -> void:
	var speed := float(_bus.get("speed_kmh")) if "speed_kmh" in _bus else 0.0
	for entry in _intersection_entries:
		entry["cooldown"] = maxf(0.0, float(entry["cooldown"]) - delta)
		var area := entry["area"] as Area3D
		var light: TrafficLightNode = entry["light"]
		var pos: Vector3 = entry["world_pos"]
		if light != null and light.is_red() and speed > 2.0:
			if _is_bus_in_area(area, pos, 3.8) and float(entry["cooldown"]) <= 0.0:
				entry["cooldown"] = FINE_COOLDOWN_SEC
				fines += FINE_AMOUNT
				fine_issued.emit("Red Light Violation", FINE_AMOUNT)
				if _radar_audio != null and _radar_audio.stream != null:
					_radar_audio.play()
				status_message.emit("NTSA FINE: %d KES - Ran Red Light!" % FINE_AMOUNT)


func _process_fuel_bay(delta: float) -> void:
	if _fuel_bay_area == null:
		in_fuel_bay = false
		return
	var bay_pos := _fuel_bay_area.global_position
	in_fuel_bay = _is_bus_in_area(_fuel_bay_area, bay_pos, 7.0)
	if not in_fuel_bay:
		return

	var speed := float(_bus.get("speed_kmh")) if "speed_kmh" in _bus else 0.0
	var handbrake := bool(_bus.get("handbrake_on")) if "handbrake_on" in _bus else false
	var fuel := float(_bus.get("fuel_percent")) if "fuel_percent" in _bus else 100.0

	if speed < 1.0 and handbrake:
		if fuel < 99.95 and _bus.has_method("refuel"):
			var added: float = _bus.refuel(FUEL_REFILL_RATE * delta)
			if added > 0.0:
				_fuel_cost_accum += added * FUEL_COST_PER_PERCENT
				var whole_kes := int(floor(_fuel_cost_accum))
				if whole_kes > 0:
					fuel_spent += whole_kes
					_fuel_cost_accum -= float(whole_kes)
			if _fuel_prompt_cooldown <= 0.0:
				_fuel_prompt_cooldown = 2.0
				status_message.emit("Refueling diesel... (15 KES / %)")
	elif _fuel_prompt_cooldown <= 0.0 and fuel < 95.0:
		_fuel_prompt_cooldown = 3.5
		status_message.emit("Stop (<1 km/h) & apply handbrake (Space) to refuel")


func get_net_kes() -> int:
	return gross_fares - fuel_spent - fines


func get_active_stage_name() -> String:
	if active_stage_index >= 0 and active_stage_index < STAGE_NAMES.size():
		return STAGE_NAMES[active_stage_index]
	return ""


func get_active_stage_position() -> Vector3:
	if active_stage_index >= 0 and active_stage_index < _stage_entries.size():
		return _stage_entries[active_stage_index]["world_pos"]
	return Vector3.ZERO


func get_active_stage_distance() -> float:
	if _bus == null or not is_instance_valid(_bus):
		return 0.0
	return _bus.global_position.distance_to(get_active_stage_position())


func get_road_polyline() -> PackedVector2Array:
	return _road_polyline


func get_road_width() -> float:
	return ROAD_WIDTH


func get_map_bounds() -> Rect2:
	return _map_bounds


func get_boarding_phase() -> String:
	if _passenger_system != null and _passenger_system.has_method("get_exchange_status"):
		var ex: Dictionary = _passenger_system.get_exchange_status()
		return str(ex.get("phase", "idle"))
	return "idle"


func get_boarding_progress() -> float:
	if _passenger_system != null and _passenger_system.has_method("get_exchange_status"):
		var ex: Dictionary = _passenger_system.get_exchange_status()
		return float(ex.get("progress", 0.0))
	return 0.0


func get_waiting_at_active_stage() -> int:
	if _passenger_system != null and _passenger_system.has_method("get_waiting_count_at_stage"):
		return int(_passenger_system.get_waiting_count_at_stage(active_stage_index))
	return 0


func get_cabin_load() -> Dictionary:
	if _passenger_system != null and _passenger_system.has_method("get_cabin_load_state"):
		return _passenger_system.get_cabin_load_state(active_stage_index, comfort_rating, _bus)
	return {
		"seated_count": 0,
		"standing_count": 0,
		"total_onboard": 0,
		"seat_capacity": 26,
		"standing_capacity": 14,
		"capacity": 40,
		"next_stop_alighting": 0,
		"comfort_rating": comfort_rating,
	}


func end_shift() -> Dictionary:
	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr != null and save_mgr.has_method("record_shift"):
		return save_mgr.record_shift(gross_fares, fuel_spent, fines, total_passengers_carried, completed_loops)
	return {
		"gross_fares": gross_fares,
		"fuel_spent": fuel_spent,
		"ntsa_fines": fines,
		"net_kes": get_net_kes(),
		"passengers": total_passengers_carried,
		"loops": completed_loops,
	}


func restart_shift() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
