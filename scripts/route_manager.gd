extends Node3D

signal fine_issued(reason: String, amount: int)
signal fare_collected(amount: int, passengers: int)
signal stage_changed(index: int, stage_name: String)
signal status_message(text: String)

const ROAD_WIDTH := 14.0
const FINE_AMOUNT := 500
const FINE_COOLDOWN_SEC := 8.0
const BOARDING_DURATION := 3.0
const FUEL_REFILL_RATE := 10.0
const FUEL_COST_PER_PERCENT := 15.0

var speed_limit_kmh: int = 50
var gross_fares: int = 0
var fines: int = 0
var fuel_spent: int = 0
var total_passengers_carried: int = 0
var completed_loops: int = 0
var active_stage_index: int = 0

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

var _boarding_timer := 0.0
var _stage_prompt_cooldown := 0.0
var _fuel_cost_accum := 0.0
var _fuel_prompt_cooldown := 0.0
var _rng := RandomNumberGenerator.new()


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
	add_to_group("route_manager")
	_rng.randomize()

	var shift_time := _read_shift_time()
	_setup_environment(shift_time)
	_build_road_polyline()
	_build_ground_and_road()
	_build_stages()
	_build_radar_zones()
	_build_intersections()
	_build_fuel_bay()
	_build_nairobi_buildings()

	_spawn_bus(shift_time)
	_spawn_hud()

	var traffic_mgr := get_node_or_null("TrafficManager")
	if traffic_mgr != null and traffic_mgr.has_method("initialize_traffic"):
		traffic_mgr.initialize_traffic(_road_polyline, ROAD_WIDTH)

	_update_stage_visuals()
	stage_changed.emit(active_stage_index, get_active_stage_name())
	status_message.emit("Shift started (%s). Head to %s" % [shift_time.capitalize(), get_active_stage_name()])


func _read_shift_time() -> String:
	var save_mgr := get_node_or_null("/root/SaveManager")
	if save_mgr != null and "selected_shift_time" in save_mgr:
		var val := str(save_mgr.selected_shift_time)
		if val in ["daylight", "sunset", "night"]:
			return val
	return "daylight"


func _setup_environment(shift_time: String) -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.shadow_enabled = false

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY

	match shift_time:
		"sunset":
			sky_mat.sky_top_color = Color(0.26, 0.24, 0.45)
			sky_mat.sky_horizon_color = Color(0.95, 0.52, 0.24)
			sky_mat.ground_bottom_color = Color(0.18, 0.14, 0.12)
			sky_mat.ground_horizon_color = Color(0.76, 0.40, 0.20)
			sun.light_color = Color(1.0, 0.68, 0.42)
			sun.light_energy = 1.05
			sun.rotation_degrees = Vector3(-16.0, -35.0, 0.0)
			env.ambient_light_energy = 0.75
		"night":
			sky_mat.sky_top_color = Color(0.02, 0.04, 0.10)
			sky_mat.sky_horizon_color = Color(0.06, 0.09, 0.18)
			sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.04)
			sky_mat.ground_horizon_color = Color(0.05, 0.07, 0.13)
			sun.light_color = Color(0.55, 0.68, 0.95)
			sun.light_energy = 0.42
			sun.rotation_degrees = Vector3(-48.0, 25.0, 0.0)
			env.ambient_light_energy = 0.45
		_:
			sky_mat.sky_top_color = Color(0.24, 0.56, 0.90)
			sky_mat.sky_horizon_color = Color(0.68, 0.84, 0.96)
			sky_mat.ground_bottom_color = Color(0.28, 0.24, 0.18)
			sky_mat.ground_horizon_color = Color(0.58, 0.64, 0.68)
			sun.light_color = Color(1.0, 0.97, 0.90)
			sun.light_energy = 1.35
			sun.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
			env.ambient_light_energy = 0.85

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)
	add_child(sun)


func _build_road_polyline() -> void:
	# Clockwise Nairobi Route 33 loop (radius 60m rounded rectangle: x in [-340, 280], z in [-200, 220]).
	var pts := PackedVector2Array()
	var radius := 60.0
	var arc_steps := 14

	# Top straight (CBD): (-280, -200) -> (220, -200)
	_append_line_points(pts, Vector2(-280.0, -200.0), Vector2(220.0, -200.0), 16)
	# Top-right corner: center (220, -140), -PI/2 -> 0
	_append_arc_points(pts, Vector2(220.0, -140.0), radius, -PI * 0.5, 0.0, arc_steps)
	# Right straight (Uhuru Hwy): (280, -140) -> (280, 160)
	_append_line_points(pts, Vector2(280.0, -140.0), Vector2(280.0, 160.0), 10)
	# Bottom-right corner: center (220, 160), 0 -> PI/2
	_append_arc_points(pts, Vector2(220.0, 160.0), radius, 0.0, PI * 0.5, arc_steps)
	# Bottom straight (Mombasa Rd): (220, 220) -> (-280, 220)
	_append_line_points(pts, Vector2(220.0, 220.0), Vector2(-280.0, 220.0), 16)
	# Bottom-left corner: center (-280, 160), PI/2 -> PI
	_append_arc_points(pts, Vector2(-280.0, 160.0), radius, PI * 0.5, PI, arc_steps)
	# Left straight (Outer Expressway): (-340, 160) -> (-340, -140)
	_append_line_points(pts, Vector2(-340.0, 160.0), Vector2(-340.0, -140.0), 10)
	# Top-left corner: center (-280, -140), PI -> 1.5*PI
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
	# Single flat collision ground plane at y=0.0 so VehicleWheel3D never snags on seams.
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

	# Procedural road asphalt, curbs, yellow edge lines, and dashed white center line.
	var n := _road_polyline.size()
	var half_w := ROAD_WIDTH * 0.5

	var asphalt_st := SurfaceTool.new()
	asphalt_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var yellow_st := SurfaceTool.new()
	yellow_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var curb_st := SurfaceTool.new()
	curb_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var dash_st := SurfaceTool.new()
	dash_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(n):
		var i_next := (i + 1) % n
		var p0 := _road_polyline[i]
		var p1 := _road_polyline[i_next]
		var l0 := _get_left_dir(i)
		var l1 := _get_left_dir(i_next)

		var c0 := Vector3(p0.x, 0.01, p0.y)
		var c1 := Vector3(p1.x, 0.01, p1.y)

		_add_quad(asphalt_st, c0 + l0 * half_w, c0 - l0 * half_w, c1 - l1 * half_w, c1 + l1 * half_w)

		# Yellow edge lines along both edges
		var y0 := Vector3(p0.x, 0.024, p0.y)
		var y1 := Vector3(p1.x, 0.024, p1.y)
		_add_quad(yellow_st, y0 + l0 * (half_w - 0.18), y0 + l0 * (half_w - 0.38), y1 + l1 * (half_w - 0.38), y1 + l1 * (half_w - 0.18))
		_add_quad(yellow_st, y0 - l0 * (half_w - 0.38), y0 - l0 * (half_w - 0.18), y1 - l1 * (half_w - 0.18), y1 - l1 * (half_w - 0.38))

		# Raised concrete curbs (left and right sides)
		_add_curb_segment(curb_st, p0, p1, l0, l1, half_w, half_w + 0.9)
		_add_curb_segment(curb_st, p0, p1, -l0, -l1, half_w, half_w + 0.9)

		# Dashed white center line (subdivide long segments cleanly)
		var seg_len := p0.distance_to(p1)
		var dash_count := maxi(1, int(round(seg_len / 7.0)))
		for d in range(dash_count):
			var t0 := float(d) / float(dash_count)
			var t1 := (float(d) + 0.52) / float(dash_count)
			var dp0 := p0.lerp(p1, t0)
			var dp1 := p0.lerp(p1, t1)
			var dl := l0.lerp(l1, (t0 + t1) * 0.5).normalized()
			var dc0 := Vector3(dp0.x, 0.026, dp0.y)
			var dc1 := Vector3(dp1.x, 0.026, dp1.y)
			_add_quad(dash_st, dc0 + dl * 0.12, dc0 - dl * 0.12, dc1 - dl * 0.12, dc1 + dl * 0.12)

	var asphalt_mat := StandardMaterial3D.new()
	asphalt_mat.albedo_color = Color(0.14, 0.15, 0.17)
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


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.set_normal(Vector3.UP)
	st.add_vertex(a)
	st.set_normal(Vector3.UP)
	st.add_vertex(b)
	st.set_normal(Vector3.UP)
	st.add_vertex(c)

	st.set_normal(Vector3.UP)
	st.add_vertex(a)
	st.set_normal(Vector3.UP)
	st.add_vertex(c)
	st.set_normal(Vector3.UP)
	st.add_vertex(d)


func _add_curb_segment(st: SurfaceTool, p0: Vector2, p1: Vector2, dir0: Vector3, dir1: Vector3, inner_r: float, outer_r: float) -> void:
	var h := 0.14
	var i0_b := Vector3(p0.x, 0.0, p0.y) + dir0 * inner_r
	var i1_b := Vector3(p1.x, 0.0, p1.y) + dir1 * inner_r
	var i0_t := Vector3(p0.x, h, p0.y) + dir0 * inner_r
	var i1_t := Vector3(p1.x, h, p1.y) + dir1 * inner_r
	var o0_t := Vector3(p0.x, h, p0.y) + dir0 * outer_r
	var o1_t := Vector3(p1.x, h, p1.y) + dir1 * outer_r
	# Top face
	_add_quad(st, o0_t, i0_t, i1_t, o1_t)
	# Inner vertical face
	var side_n := -((dir0 + dir1) * 0.5).normalized()
	st.set_normal(side_n)
	st.add_vertex(i0_t)
	st.set_normal(side_n)
	st.add_vertex(i0_b)
	st.set_normal(side_n)
	st.add_vertex(i1_b)
	st.set_normal(side_n)
	st.add_vertex(i0_t)
	st.set_normal(side_n)
	st.add_vertex(i1_b)
	st.set_normal(side_n)
	st.add_vertex(i1_t)


func _commit_mesh(st: SurfaceTool, node_name: String, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)


func _build_stages() -> void:
	# 5 sequential left-curb stages along the clockwise loop.
	var defs: Array[Dictionary] = [
		{"pos": Vector3(-140.0, 0.0, -200.0), "fwd": Vector3(1.0, 0.0, 0.0)},  # 1: Kencom / Railways Terminal
		{"pos": Vector3(280.0, 0.0, -10.0),   "fwd": Vector3(0.0, 0.0, 1.0)},  # 2: Nyayo Stadium Stage
		{"pos": Vector3(20.0, 0.0, 220.0),    "fwd": Vector3(-1.0, 0.0, 0.0)}, # 3: Bellevue / South C
		{"pos": Vector3(-340.0, 0.0, 90.0),   "fwd": Vector3(0.0, 0.0, -1.0)}, # 4: Cabanas Stage
		{"pos": Vector3(-340.0, 0.0, -110.0), "fwd": Vector3(0.0, 0.0, -1.0)}, # 5: Syokimau Terminus
	]

	for i in range(STAGE_NAMES.size()):
		var cfg := defs[i]
		var center_pos: Vector3 = cfg["pos"]
		var fwd: Vector3 = cfg["fwd"].normalized()
		var left_dir := Vector3.UP.cross(fwd).normalized()
		var basis := Basis(left_dir, Vector3.UP, fwd).orthonormalized()

		# Zone covers the left lane & curb so stopping in the left lane cleanly registers.
		var zone_pos := center_pos + left_dir * 4.2
		var curb_pos := center_pos + left_dir * (ROAD_WIDTH * 0.5 + 2.4)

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

		# Glowing ground strip marker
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

		# Shelter canopy & vertical beacon on the left curb
		var shelter := Node3D.new()
		shelter.name = "Shelter"
		shelter.position = curb_pos
		shelter.basis = basis
		add_child(shelter)

		var roof_mesh := MeshInstance3D.new()
		var roof_box := BoxMesh.new()
		roof_box.size = Vector3(2.8, 0.2, 9.0)
		var roof_mat := StandardMaterial3D.new()
		roof_mat.albedo_color = Color(0.12, 0.42, 0.25)
		roof_mesh.mesh = roof_box
		roof_mesh.material_override = roof_mat
		roof_mesh.position = Vector3(0.0, 3.2, 0.0)
		shelter.add_child(roof_mesh)

		var beacon := MeshInstance3D.new()
		var beacon_box := BoxMesh.new()
		beacon_box.size = Vector3(0.45, 7.0, 0.45)
		beacon.mesh = beacon_box
		beacon.material_override = marker_mat
		beacon.position = Vector3(0.0, 3.5, 0.0)
		shelter.add_child(beacon)

		var label := Label3D.new()
		label.text = "%d. %s" % [i + 1, STAGE_NAMES[i]]
		label.font_size = 72
		label.pixel_size = 0.015
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = Color(1.0, 0.96, 0.72)
		label.outline_modulate = Color(0.05, 0.08, 0.06)
		label.outline_size = 10
		label.position = Vector3(0.0, 7.6, 0.0)
		shelter.add_child(label)

		_stage_entries.append({
			"area": area,
			"world_pos": zone_pos,
			"marker_mat": marker_mat,
			"beacon": beacon,
		})


func _build_radar_zones() -> void:
	# 2 NTSA 50 km/h Speed Radar Zones on fast straightaways
	var defs: Array[Dictionary] = [
		{"pos": Vector3(135.0, 0.0, 220.0),  "fwd": Vector3(-1.0, 0.0, 0.0)}, # Mombasa Rd
		{"pos": Vector3(-340.0, 0.0, -10.0), "fwd": Vector3(0.0, 0.0, -1.0)}, # Outer Expressway
	]
	for i in range(defs.size()):
		var cfg := defs[i]
		var pos: Vector3 = cfg["pos"]
		var fwd: Vector3 = cfg["fwd"].normalized()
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

		# Roadside NTSA speed camera post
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
		label.modulate = Color(1.0, 0.3, 0.22)
		label.position = Vector3(ROAD_WIDTH * 0.5 + 1.4, 5.2, 0.0)
		radar.add_child(label)

		_radar_entries.append({
			"area": area,
			"world_pos": pos,
			"cooldown": 0.0,
		})


func _build_intersections() -> void:
	# 2 major signalized cross-street intersections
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
		var fwd: Vector3 = cfg["fwd"].normalized()
		var left_dir := Vector3.UP.cross(fwd).normalized()
		var basis := Basis(left_dir, Vector3.UP, fwd).orthonormalized()

		# Cross-road visual strip
		var cross := MeshInstance3D.new()
		cross.name = "CrossRoad_%d" % (i + 1)
		var cross_box := BoxMesh.new()
		cross_box.size = Vector3(95.0, 0.018, 12.0)
		cross.mesh = cross_box
		cross.material_override = cross_mat
		cross.position = pos + Vector3(0.0, 0.008, 0.0)
		cross.basis = basis
		add_child(cross)

		# White stop line just before intersection on left lane
		var stop_line := MeshInstance3D.new()
		var stop_box := BoxMesh.new()
		stop_box.size = Vector3(ROAD_WIDTH * 0.45, 0.03, 0.65)
		stop_line.mesh = stop_box
		stop_line.material_override = stop_line_mat
		stop_line.position = pos - fwd * 8.0 + left_dir * 3.5 + Vector3(0.0, 0.02, 0.0)
		stop_line.basis = basis
		add_child(stop_line)

		# Traffic light pole (TrafficLightNode exposes is_red() and joins group "traffic_light")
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

		# Layer-4 stop bars for AI traffic RayCast3D sensors (player bus ignores layer 4)
		var stop_bar := StaticBody3D.new()
		stop_bar.collision_layer = 8
		stop_bar.collision_mask = 0
		stop_bar.position = Vector3(-(ROAD_WIDTH * 0.25 + 1.5), 1.0, -14.5)
		var bar_col := CollisionShape3D.new()
		var bar_shape := BoxShape3D.new()
		bar_shape.size = Vector3(ROAD_WIDTH * 0.48, 2.0, 0.6)
		bar_col.shape = bar_shape
		stop_bar.add_child(bar_col)
		light_node.add_child(stop_bar)

		var oncoming_stop_bar := StaticBody3D.new()
		oncoming_stop_bar.collision_layer = 8
		oncoming_stop_bar.collision_mask = 0
		oncoming_stop_bar.position = Vector3(-(ROAD_WIDTH * 0.75 + 1.5), 1.0, 1.5)
		var obar_col := CollisionShape3D.new()
		var obar_shape := BoxShape3D.new()
		obar_shape.size = Vector3(ROAD_WIDTH * 0.48, 2.0, 0.6)
		obar_col.shape = obar_shape
		oncoming_stop_bar.add_child(obar_col)
		light_node.add_child(oncoming_stop_bar)

		light_node.stop_collider = bar_col
		light_node.oncoming_stop_collider = obar_col

		add_child(light_node)
		_traffic_lights.append(light_node)

		# Red-light violation detector Area3D just past the stop line
		var detector := Area3D.new()
		detector.name = "RedLightDetector_%d" % (i + 1)
		detector.position = pos - fwd * 5.0 + left_dir * 3.5
		detector.basis = basis
		var det_col := CollisionShape3D.new()
		var det_shape := BoxShape3D.new()
		det_shape.size = Vector3(ROAD_WIDTH * 0.5, 4.0, 4.5)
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
	# Glowing green Diesel Fuel Bay along Mombasa Rd (left curb)
	var center_pos := Vector3(-80.0, 0.0, 220.0)
	var fwd := Vector3(-1.0, 0.0, 0.0)
	var left_dir := Vector3.UP.cross(fwd).normalized()
	var basis := Basis(left_dir, Vector3.UP, fwd).orthonormalized()

	var bay_root := Node3D.new()
	bay_root.name = "DieselFuelBay"
	bay_root.position = center_pos + left_dir * 4.5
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
	pump.position = Vector3(ROAD_WIDTH * 0.5 - 0.5, 1.2, 0.0)
	bay_root.add_child(pump)

	var label := Label3D.new()
	label.text = "DIESEL FUEL BAY\n15 KES / %"
	label.font_size = 64
	label.pixel_size = 0.015
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.35, 1.0, 0.55)
	label.position = Vector3(ROAD_WIDTH * 0.5 - 0.5, 3.6, 0.0)
	bay_root.add_child(label)


func _build_nairobi_buildings() -> void:
	# MultiMesh low-poly buildings outside the road corridor for Intel Iris Xe efficiency.
	var palettes: Array[Color] = [
		Color(0.68, 0.65, 0.60), # Concrete tower
		Color(0.36, 0.48, 0.62), # Glass CBD facade
		Color(0.72, 0.46, 0.34), # Terracotta / brick
	]

	var transforms_by_palette: Array[Array] = [[], [], []]
	var build_rng := RandomNumberGenerator.new()
	build_rng.seed = 332026

	var candidates := 0
	for _attempt in range(500):
		if candidates >= 140:
			break
		var x := build_rng.randf_range(-430.0, 370.0)
		var z := build_rng.randf_range(-290.0, 310.0)
		var p2 := Vector2(x, z)
		if _distance_to_road(p2) < 22.0:
			continue
		# Avoid cross-road strips near intersections
		if absf(x - 80.0) < 14.0 and absf(z - (-200.0)) < 55.0:
			continue
		if absf(x - (-170.0)) < 14.0 and absf(z - 220.0) < 55.0:
			continue

		var in_cbd := (z < -90.0 and x > -260.0 and x < 240.0)
		var w := build_rng.randf_range(12.0, 26.0)
		var d := build_rng.randf_range(12.0, 26.0)
		var h := build_rng.randf_range(18.0, 58.0) if in_cbd else build_rng.randf_range(7.0, 22.0)

		var b_basis := Basis().scaled(Vector3(w, h, d))
		var b_xform := Transform3D(b_basis, Vector3(x, h * 0.5, z))
		var p_idx := build_rng.randi() % palettes.size()
		transforms_by_palette[p_idx].append(b_xform)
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

	# Iconic KICC-style tower near Kencom CBD (outside road loop)
	var kicc := MeshInstance3D.new()
	kicc.name = "KICC_Landmark"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 11.0
	cyl.bottom_radius = 12.5
	cyl.height = 76.0
	cyl.radial_segments = 14
	var kicc_mat := StandardMaterial3D.new()
	kicc_mat.albedo_color = Color(0.76, 0.58, 0.42)
	kicc_mat.roughness = 0.75
	kicc.mesh = cyl
	kicc.material_override = kicc_mat
	kicc.position = Vector3(-90.0, 38.0, -145.0)
	add_child(kicc)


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

	# Place at loop start on the left lane facing travel direction (+X, left curb is -Z)
	var fwd := Vector3(1.0, 0.0, 0.0)
	var left_dir := Vector3.UP.cross(fwd).normalized()
	var spawn_pos := Vector3(-220.0, 0.0, -200.0) + left_dir * (ROAD_WIDTH * 0.25)
	bus_inst.position = spawn_pos
	bus_inst.basis = Basis(left_dir, Vector3.UP, fwd).orthonormalized()
	add_child(bus_inst)
	_bus = bus_inst

	if _bus.has_method("set_lights_enabled"):
		_bus.set_lights_enabled(shift_time != "daylight")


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
	if _bus == null or not is_instance_valid(_bus):
		_bus = get_tree().get_first_node_in_group("player_bus") as Node3D
		if _bus == null:
			return

	_stage_prompt_cooldown = maxf(0.0, _stage_prompt_cooldown - delta)
	_fuel_prompt_cooldown = maxf(0.0, _fuel_prompt_cooldown - delta)

	_process_active_stage(delta)
	_process_radar_zones(delta)
	_process_intersections(delta)
	_process_fuel_bay(delta)


func _is_bus_in_area(area: Area3D, world_pos: Vector3, fallback_radius: float) -> bool:
	if area != null and area.overlaps_body(_bus):
		return true
	var d := Vector2(_bus.global_position.x, _bus.global_position.z).distance_to(Vector2(world_pos.x, world_pos.z))
	return d <= fallback_radius


func _process_active_stage(delta: float) -> void:
	if _stage_entries.is_empty():
		return
	var entry := _stage_entries[active_stage_index]
	var area := entry["area"] as Area3D
	var pos: Vector3 = entry["world_pos"]

	if not _is_bus_in_area(area, pos, 7.5):
		_boarding_timer = 0.0
		return

	var speed := float(_bus.get("speed_kmh")) if "speed_kmh" in _bus else 0.0
	var handbrake := bool(_bus.get("handbrake_on")) if "handbrake_on" in _bus else false
	var doors := bool(_bus.get("doors_open")) if "doors_open" in _bus else false

	if speed < 1.0 and handbrake and doors:
		_boarding_timer += delta
		if _boarding_timer >= BOARDING_DURATION:
			_complete_boarding()
			_boarding_timer = 0.0
	else:
		if speed >= 2.0 or not handbrake or not doors:
			_boarding_timer = 0.0
		if _stage_prompt_cooldown <= 0.0:
			_stage_prompt_cooldown = 3.5
			if speed >= 1.0:
				status_message.emit("Stop at %s (<1 km/h), apply handbrake & open doors" % get_active_stage_name())
			elif not handbrake:
				status_message.emit("Engage handbrake (Space) to board at %s" % get_active_stage_name())
			elif not doors:
				status_message.emit("Open doors (E) to board passengers")


func _complete_boarding() -> void:
	var onboard := int(_bus.get("passengers_onboard")) if "passengers_onboard" in _bus else 0
	var max_pax := int(_bus.get("max_passengers")) if "max_passengers" in _bus else 40

	# Unload some passengers first so there is room to board new commuters.
	if onboard > 0:
		var unloaded := _rng.randi_range(2, mini(onboard, 12))
		onboard = maxi(0, onboard - unloaded)

	var space := maxi(0, max_pax - onboard)
	var desired_board := _rng.randi_range(5, 15)
	var boarded := mini(desired_board, space)
	onboard += boarded

	if "passengers_onboard" in _bus:
		_bus.set("passengers_onboard", onboard)

	var fare_each := _rng.randi_range(50, 100)
	var earned := boarded * fare_each
	gross_fares += earned
	total_passengers_carried += boarded

	fare_collected.emit(earned, boarded)
	status_message.emit("Boarded %d pax (+%d KES) at %s" % [boarded, earned, get_active_stage_name()])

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
				status_message.emit("NTSA FINE: %d KES - Ran Red Light!" % FINE_AMOUNT)


func _process_fuel_bay(delta: float) -> void:
	if _fuel_bay_area == null:
		return
	var bay_pos := _fuel_bay_area.global_position
	if not _is_bus_in_area(_fuel_bay_area, bay_pos, 7.0):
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
