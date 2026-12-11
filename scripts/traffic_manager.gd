extends Node3D

const CAR_SCENE_PATH := "res://scenes/traffic_car.tscn"
const SENSOR_RANGE := 12.0
const STOP_DISTANCE := 3.8
const CAR_COUNT := 12

# Measured via tests/measure_assets.gd against res://assets/kenney/car_kit/*.glb:
# All car_kit models face +Z (front wheels at +Z), min_y = 0.0, rotated PI around Y to travel -Z.
const CAR_MODELS: Array[Dictionary] = [
	{"path": "res://assets/kenney/car_kit/sedan.glb", "size": Vector3(1.50, 1.30, 2.55), "min_y": 0.0, "center": Vector2(0.0, -0.025), "target_len": 4.50},
	{"path": "res://assets/kenney/car_kit/sedan-sports.glb", "size": Vector3(1.30, 1.10, 2.55), "min_y": 0.0, "center": Vector2(0.0, -0.025), "target_len": 4.50},
	{"path": "res://assets/kenney/car_kit/suv.glb", "size": Vector3(1.50, 1.30, 2.70), "min_y": 0.0, "center": Vector2(0.0, 0.0), "target_len": 4.60},
	{"path": "res://assets/kenney/car_kit/suv-luxury.glb", "size": Vector3(1.50, 1.30, 2.85), "min_y": 0.0, "center": Vector2(0.0, 0.025), "target_len": 4.70},
	{"path": "res://assets/kenney/car_kit/taxi.glb", "size": Vector3(1.50, 1.50, 2.75), "min_y": 0.0, "center": Vector2(0.0, -0.025), "target_len": 4.55},
	{"path": "res://assets/kenney/car_kit/van.glb", "size": Vector3(1.50, 1.35, 2.75), "min_y": 0.0, "center": Vector2(0.0, -0.025), "target_len": 4.65},
	{"path": "res://assets/kenney/car_kit/hatchback-sports.glb", "size": Vector3(1.30, 1.10, 2.85), "min_y": 0.0, "center": Vector2(0.0, -0.025), "target_len": 4.45},
	{"path": "res://assets/kenney/car_kit/delivery.glb", "size": Vector3(1.50, 1.65, 3.25), "min_y": 0.0, "center": Vector2(0.0, -0.025), "target_len": 4.80},
]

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
var _rng := RandomNumberGenerator.new()
var _blob_shadow_mat: StandardMaterial3D = null


func _is_menu_mode() -> bool:
	var p := get_parent()
	return p != null and ("menu_mode" in p) and bool(p.get("menu_mode"))


func _ready() -> void:
	if _is_menu_mode():
		if is_in_group("traffic_manager"):
			remove_from_group("traffic_manager")
	elif not is_in_group("traffic_manager"):
		add_to_group("traffic_manager")
	_rng.randomize()
	call_deferred("_deferred_setup")


func _deferred_setup() -> void:
	if _initialized:
		return
	var route: Node = get_parent()
	if route == null or not route.has_method("get_road_polyline"):
		route = get_tree().get_first_node_in_group("route_manager")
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

	_ensure_blob_shadow_material()

	var outer_fwd_points := _build_offset_loop(centerline, road_width * 0.375, false)
	var inner_fwd_points := _build_offset_loop(centerline, road_width * 0.125, false)
	var inner_rev_points := _build_offset_loop(centerline, -road_width * 0.125, true)
	var outer_rev_points := _build_offset_loop(centerline, -road_width * 0.375, true)

	var outer_fwd_path := _create_path("OuterForwardTrafficPath", outer_fwd_points)
	var inner_fwd_path := _create_path("InnerForwardTrafficPath", inner_fwd_points)
	var inner_rev_path := _create_path("InnerOncomingTrafficPath", inner_rev_points)
	var outer_rev_path := _create_path("OuterOncomingTrafficPath", outer_rev_points)

	# Shuffle model indices so each run displays a varied mix of sedans, SUVs, vans, and taxis.
	var model_order: Array[int] = []
	for m in range(CAR_MODELS.size()):
		model_order.append(m)
	for m in range(model_order.size() - 1, 0, -1):
		var swap_idx := _rng.randi_range(0, m)
		var tmp := model_order[m]
		model_order[m] = model_order[swap_idx]
		model_order[swap_idx] = tmp

	# 12 vehicles distributed evenly across 4 lanes (3 per lane, staggered away from player spawn at 0.0)
	var car_idx := 0
	var outer_fwd_ratios: Array[float] = [0.18, 0.50, 0.82]
	for i in range(outer_fwd_ratios.size()):
		_spawn_car(car_scene, outer_fwd_path, outer_fwd_ratios[i], car_idx, 9.5 + float(i % 3) * 0.75, model_order[car_idx % model_order.size()])
		car_idx += 1

	var inner_fwd_ratios: Array[float] = [0.10, 0.43, 0.76]
	for i in range(inner_fwd_ratios.size()):
		_spawn_car(car_scene, inner_fwd_path, inner_fwd_ratios[i], car_idx, 13.5 + float(i % 3) * 1.0, model_order[car_idx % model_order.size()])
		car_idx += 1

	var inner_rev_ratios: Array[float] = [0.15, 0.48, 0.81]
	for i in range(inner_rev_ratios.size()):
		_spawn_car(car_scene, inner_rev_path, inner_rev_ratios[i], car_idx, 13.5 + float(i % 3) * 1.0, model_order[car_idx % model_order.size()])
		car_idx += 1

	var outer_rev_ratios: Array[float] = [0.28, 0.61, 0.94]
	for i in range(outer_rev_ratios.size()):
		_spawn_car(car_scene, outer_rev_path, outer_rev_ratios[i], car_idx, 9.5 + float(i % 3) * 0.75, model_order[car_idx % model_order.size()])
		car_idx += 1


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


func _spawn_car(car_scene: PackedScene, path: Path3D, start_ratio: float, idx: int, max_speed: float, model_idx: int) -> void:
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
	if _is_menu_mode():
		if car.is_in_group("traffic_car"):
			car.remove_from_group("traffic_car")
	else:
		car.add_to_group("traffic_car")
	follow.add_child(car)

	_attach_car_visuals(car, idx, model_idx)
	_attach_car_blob_shadow(car)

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


func _attach_car_visuals(car: Node3D, idx: int, model_idx: int) -> void:
	var model_root := car.get_node_or_null("Model") as Node3D
	if model_root == null:
		model_root = Node3D.new()
		model_root.name = "Model"
		car.add_child(model_root)

	var entry: Dictionary = CAR_MODELS[model_idx % CAR_MODELS.size()]
	var model_path: String = str(entry["path"])
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				var sz: Vector3 = entry["size"]
				var min_y: float = float(entry["min_y"])
				var center_xz: Vector2 = entry["center"]
				var target_len: float = float(entry["target_len"])
				var horiz_len := maxf(sz.x, sz.z)
				var scale_factor := target_len / maxf(horiz_len, 0.01)

				inst.scale = Vector3.ONE * scale_factor
				# Rotate +Z model 180 deg around Y to align with -Z travel direction.
				inst.rotation = Vector3(0.0, PI, 0.0)
				inst.position = Vector3(center_xz.x * scale_factor, -min_y * scale_factor, center_xz.y * scale_factor)
				model_root.add_child(inst)
				return

	# Procedural fallback if GLB resource is unavailable
	var fallback_mesh := MeshInstance3D.new()
	fallback_mesh.name = "FallbackBody"
	var box := BoxMesh.new()
	box.size = Vector3(1.85, 0.95, 4.2)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = CAR_COLORS[idx % CAR_COLORS.size()]
	mat.roughness = 0.45
	box.material = mat
	fallback_mesh.mesh = box
	fallback_mesh.position = Vector3(0.0, 0.55, 0.0)
	model_root.add_child(fallback_mesh)


func _ensure_blob_shadow_material() -> void:
	if _blob_shadow_mat != null:
		return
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
	mat.albedo_color = Color(0.0, 0.0, 0.0, 0.45)
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blob_shadow_mat = mat


func _attach_car_blob_shadow(car: Node3D) -> void:
	var shadow := MeshInstance3D.new()
	shadow.name = "BlobShadow"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.3, 5.0)
	shadow.mesh = quad
	shadow.material_override = _blob_shadow_mat
	shadow.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	shadow.position = Vector3(0.0, 0.04, 0.0)
	car.add_child(shadow)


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
