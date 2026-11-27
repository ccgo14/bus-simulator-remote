extends Node3D

const CAR_SCENE_PATH := "res://scenes/traffic_car.tscn"
const SENSOR_RANGE := 12.0
const STOP_DISTANCE := 3.8
const CAR_COUNT := 6

const CAR_COLORS: Array[Color] = [
	Color(0.92, 0.72, 0.12), # Nairobi Yellow Taxi
	Color(0.82, 0.18, 0.16), # Red Matatu
	Color(0.88, 0.90, 0.92), # White Saloon
	Color(0.16, 0.42, 0.78), # Blue Commuter
	Color(0.55, 0.58, 0.62), # Silver SUV
	Color(0.18, 0.58, 0.34), # Green Saloon
]

var _initialized := false
var _cars: Array[Dictionary] = []


func _ready() -> void:
	add_to_group("traffic_manager")
	call_deferred("_deferred_setup")


func _deferred_setup() -> void:
	if _initialized:
		return
	var route := get_tree().get_first_node_in_group("route_manager")
	if route != null and route.has_method("get_road_polyline"):
		var poly: PackedVector2Array = route.get_road_polyline()
		var width := 14.0
		if route.has_method("get_road_width"):
			width = route.get_road_width()
		initialize_traffic(poly, width)
	else:
		# Standalone fallback closed rectangle if world/route_manager is missing.
		var fallback := PackedVector2Array([
			Vector2(-120, -80),
			Vector2(120, -80),
			Vector2(120, 80),
			Vector2(-120, 80),
		])
		initialize_traffic(fallback, 14.0)


func initialize_traffic(centerline: PackedVector2Array, road_width: float) -> void:
	if _initialized or centerline.size() < 3:
		return
	_initialized = true

	if not ResourceLoader.exists(CAR_SCENE_PATH):
		return
	var car_scene := load(CAR_SCENE_PATH) as PackedScene
	if car_scene == null:
		return

	var lane_offset := road_width * 0.25 # 3.5m left of center for 14m dual-lane road
	var forward_points := _build_offset_loop(centerline, lane_offset, false)
	var reverse_points := _build_offset_loop(centerline, -lane_offset, true)

	var forward_path := _create_path("ForwardTrafficPath", forward_points)
	var reverse_path := _create_path("OncomingTrafficPath", reverse_points)

	# 4 cars driving with the bus (spaced well away from player spawn near ratio 0.0)
	var forward_ratios: Array[float] = [0.16, 0.38, 0.62, 0.85]
	for i in range(forward_ratios.size()):
		_spawn_car(car_scene, forward_path, forward_ratios[i], i, 10.5 + float(i % 2) * 1.2)

	# 2 cars driving in the opposite left-hand lane
	var reverse_ratios: Array[float] = [0.25, 0.72]
	for j in range(reverse_ratios.size()):
		var color_idx := forward_ratios.size() + j
		_spawn_car(car_scene, reverse_path, reverse_ratios[j], color_idx, 11.0 + float(j) * 0.8)


func _build_offset_loop(centerline: PackedVector2Array, left_offset: float, reversed_dir: bool) -> PackedVector3Array:
	var n := centerline.size()
	var pts := PackedVector3Array()
	for i in range(n):
		var prev_pt := centerline[(i - 1 + n) % n]
		var curr_pt := centerline[i]
		var next_pt := centerline[(i + 1) % n]
		var tangent_2d := (next_pt - prev_pt).normalized()
		if tangent_2d.length_squared() < 0.0001:
			tangent_2d = Vector2.RIGHT
		var tangent_3d := Vector3(tangent_2d.x, 0.0, tangent_2d.y).normalized()
		var left_3d := Vector3.UP.cross(tangent_3d).normalized()
		var pos_3d := Vector3(curr_pt.x, 0.0, curr_pt.y) + left_3d * left_offset
		pts.append(pos_3d)

	if reversed_dir:
		var rev := PackedVector3Array()
		for k in range(pts.size() - 1, -1, -1):
			rev.append(pts[k])
		return rev
	return pts


func _create_path(path_name: String, points: PackedVector3Array) -> Path3D:
	var path := Path3D.new()
	path.name = path_name
	var curve := Curve3D.new()
	for p in points:
		curve.add_point(p)
	if points.size() > 0:
		curve.add_point(points[0])
	path.curve = curve
	add_child(path)
	return path


func _spawn_car(car_scene: PackedScene, path: Path3D, start_ratio: float, idx: int, max_speed: float) -> void:
	var follow := PathFollow3D.new()
	follow.name = "CarFollow_%d" % idx
	follow.loop = true
	follow.rotation_mode = PathFollow3D.ROTATION_Y
	path.add_child(follow)
	follow.progress_ratio = start_ratio

	var car := car_scene.instantiate() as AnimatableBody3D
	if car == null:
		return
	car.name = "TrafficCar_%d" % idx
	car.add_to_group("traffic_car")
	follow.add_child(car)

	var body_mesh := car.get_node_or_null("BodyMesh") as MeshInstance3D
	if body_mesh != null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = CAR_COLORS[idx % CAR_COLORS.size()]
		mat.roughness = 0.45
		body_mesh.set_surface_override_material(0, mat)

	var ray := car.get_node_or_null("ForwardRay") as RayCast3D
	if ray != null:
		ray.add_exception(car)
		ray.enabled = true

	_cars.append({
		"follow": follow,
		"car": car,
		"ray": ray,
		"speed": max_speed * 0.7,
		"max_speed": max_speed,
	})


func _physics_process(delta: float) -> void:
	if not _initialized:
		return

	for entry in _cars:
		var follow := entry["follow"] as PathFollow3D
		var ray := entry["ray"] as RayCast3D
		if follow == null or not is_instance_valid(follow):
			continue

		var max_speed: float = entry["max_speed"]
		var current_speed: float = entry["speed"]
		var target_speed := max_speed

		if ray != null and is_instance_valid(ray):
			ray.force_raycast_update()
			if ray.is_colliding():
				var hit_dist := ray.global_position.distance_to(ray.get_collision_point())
				if hit_dist <= SENSOR_RANGE:
					var ratio := clampf((hit_dist - STOP_DISTANCE) / (SENSOR_RANGE - STOP_DISTANCE), 0.0, 1.0)
					target_speed = max_speed * ratio

		var accel := 16.0 if target_speed < current_speed else 5.5
		current_speed = move_toward(current_speed, target_speed, accel * delta)
		entry["speed"] = current_speed
		follow.progress += current_speed * delta


func get_car_positions() -> Array:
	var positions: Array = []
	for entry in _cars:
		var car := entry["car"] as Node3D
		if car != null and is_instance_valid(car):
			positions.append(car.global_position)
	return positions


func get_car_count() -> int:
	return _cars.size()
