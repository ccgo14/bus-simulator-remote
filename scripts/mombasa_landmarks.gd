extends Node3D

const ROAD_WIDTH := 20.0
const DECK_Y := 12.2
const DECK_HALF_W := 5.6

const ASPHALT_COLOR_TEX := "res://assets/textures/asphalt/asphalt_color.jpg"
const ASPHALT_NORMAL_TEX := "res://assets/textures/asphalt/asphalt_normal.jpg"
const ASPHALT_ROUGH_TEX := "res://assets/textures/asphalt/asphalt_roughness.jpg"

const INTERSECTION_POINTS: Array[Vector2] = [
	Vector2(80.0, -200.0),
	Vector2(-170.0, 220.0),
]

var _emissive_mats: Array[StandardMaterial3D] = []
var _flood_mats: Array[StandardMaterial3D] = []
var _upper_car_body_mat: StandardMaterial3D = null
var _upper_car_hl_mat: StandardMaterial3D = null
var _upper_car_tl_mat: StandardMaterial3D = null

var _viaduct_pts: PackedVector3Array = PackedVector3Array()
var _viaduct_lefts: PackedVector3Array = PackedVector3Array()
var _viaduct_cum_dist: PackedFloat32Array = PackedFloat32Array()
var _viaduct_total_len: float = 0.0

var _upper_vehicles: Array[Dictionary] = []
var _upper_body_mmi: MultiMeshInstance3D = null
var _upper_cab_mmi: MultiMeshInstance3D = null
var _upper_hl_mmi: MultiMeshInstance3D = null
var _upper_tl_mmi: MultiMeshInstance3D = null
var _is_night_or_sunset: bool = false


func get_landmark_footprints() -> Array[Rect2]:
	# XZ exclusion zones so random Kenney buildings do not overlap handcrafted landmarks
	return [
		Rect2(-275.0, -245.0, 440.0, 90.0),   # Zone 4: CBD Haile Selassie stone avenue
		Rect2(292.0, -90.0, 120.0, 175.0),    # Zone 3: Nyayo Stadium + Capital Centre
		Rect2(-25.0, 235.0, 135.0, 45.0),     # Zone 2: Panari Sky Centre + Vision Plaza
		Rect2(-405.0, -70.0, 120.0, 80.0),    # Zone 1: Gateway Mall complex
	]


func build_corridor(road_polyline: PackedVector2Array, road_width: float, high_gfx: bool) -> void:
	var concrete_mat := _make_std_mat(Color(0.71, 0.70, 0.66), 0.88, 0.04)
	var dark_concrete_mat := _make_std_mat(Color(0.52, 0.50, 0.47), 0.90, 0.05)
	var steel_mat := _make_std_mat(Color(0.36, 0.39, 0.43), 0.48, 0.68)
	var dark_steel_mat := _make_std_mat(Color(0.23, 0.26, 0.29), 0.45, 0.72)
	var corrugated_mat := _make_std_mat(Color(0.62, 0.61, 0.58), 0.60, 0.42)
	var paver_mat := _make_std_mat(Color(0.56, 0.54, 0.50), 0.88, 0.02)

	var glass_mat := _make_std_mat(Color(0.24, 0.38, 0.50), 0.16, 0.70)
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(1.0, 0.84, 0.54)
	glass_mat.emission_energy_multiplier = 0.0
	_emissive_mats.append(glass_mat)

	var service_asphalt_mat := _make_asphalt_material()

	_build_zone4_cbd_avenue(road_width, high_gfx, paver_mat, concrete_mat)
	_build_zone3_nyayo_bellevue(road_width, high_gfx, concrete_mat, dark_concrete_mat, steel_mat, dark_steel_mat, corrugated_mat, glass_mat)
	_build_zone2_industrial_area(road_width, high_gfx, concrete_mat, corrugated_mat, glass_mat, service_asphalt_mat)
	_build_zone1_syokimau_jkia(road_width, high_gfx, concrete_mat, steel_mat, dark_steel_mat, glass_mat)
	_build_expressway_viaduct(road_polyline, high_gfx, concrete_mat, dark_concrete_mat, steel_mat, dark_steel_mat, service_asphalt_mat)
	_build_billboards(steel_mat, dark_steel_mat)


func set_night_lighting(is_night_or_sunset: bool) -> void:
	_is_night_or_sunset = is_night_or_sunset
	var win_energy := 0.55 if is_night_or_sunset else 0.0
	for m in _emissive_mats:
		if m != null:
			m.emission_energy_multiplier = win_energy
	var flood_energy := 2.4 if is_night_or_sunset else 0.25
	for fm in _flood_mats:
		if fm != null:
			fm.emission_energy_multiplier = flood_energy
	if _upper_car_hl_mat != null:
		_upper_car_hl_mat.emission_energy_multiplier = 3.2 if is_night_or_sunset else 0.35
	if _upper_car_tl_mat != null:
		_upper_car_tl_mat.emission_energy_multiplier = 2.6 if is_night_or_sunset else 0.55


func _physics_process(delta: float) -> void:
	if _upper_vehicles.is_empty() or _viaduct_total_len <= 1.0:
		return
	var body_mm := _upper_body_mmi.multimesh if _upper_body_mmi != null else null
	var cab_mm := _upper_cab_mmi.multimesh if _upper_cab_mmi != null else null
	var hl_mm := _upper_hl_mmi.multimesh if _upper_hl_mmi != null else null
	var tl_mm := _upper_tl_mmi.multimesh if _upper_tl_mmi != null else null
	if body_mm == null or cab_mm == null or hl_mm == null or tl_mm == null:
		return

	var hidden_xform := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))

	for idx in range(_upper_vehicles.size()):
		var uv: Dictionary = _upper_vehicles[idx]
		var dir: int = int(uv["dir"])
		var speed: float = float(uv["speed"])
		var dist: float = float(uv["dist"]) + float(dir) * speed * delta
		if dist > _viaduct_total_len:
			dist -= _viaduct_total_len
		elif dist < 0.0:
			dist += _viaduct_total_len
		uv["dist"] = dist

		if dist < 12.0 or dist > _viaduct_total_len - 12.0:
			body_mm.set_instance_transform(idx, hidden_xform)
			cab_mm.set_instance_transform(idx, hidden_xform)
			hl_mm.set_instance_transform(idx, hidden_xform)
			tl_mm.set_instance_transform(idx, hidden_xform)
			continue

		var sample := _sample_viaduct(dist, dir, float(uv["lane_offset"]))
		var pos: Vector3 = sample["pos"]
		var fwd: Vector3 = sample["fwd"]
		var left_v := Vector3.UP.cross(fwd).normalized()
		var up_v := fwd.cross(left_v).normalized()
		var basis := Basis(left_v, up_v, fwd).orthonormalized()
		var base_xf := Transform3D(basis, pos)

		var is_van := bool(uv["is_van"])
		var body_scale := Vector3(1.9, 1.55, 4.8) if is_van else Vector3(1.85, 0.72, 4.4)
		var body_y := 1.05 if is_van else 0.62
		body_mm.set_instance_transform(idx, base_xf * Transform3D(Basis().scaled(body_scale), Vector3(0.0, body_y, 0.0)))

		var cab_scale := Vector3(1.94, 0.62, 3.6) if is_van else Vector3(1.62, 0.62, 2.2)
		var cab_pos := Vector3(0.0, 1.42, 0.15) if is_van else Vector3(0.0, 1.20, -0.1)
		cab_mm.set_instance_transform(idx, base_xf * Transform3D(Basis().scaled(cab_scale), cab_pos))

		var z_end := 2.42 if is_van else 2.22
		hl_mm.set_instance_transform(idx, base_xf * Transform3D(Basis().scaled(Vector3(1.5, 0.18, 0.1)), Vector3(0.0, 0.68, z_end)))
		tl_mm.set_instance_transform(idx, base_xf * Transform3D(Basis().scaled(Vector3(1.5, 0.18, 0.1)), Vector3(0.0, 0.68, -z_end)))


func _build_zone4_cbd_avenue(road_width: float, high_gfx: bool, paver_mat: StandardMaterial3D, concrete_mat: StandardMaterial3D) -> void:
	var cbd_root := Node3D.new()
	cbd_root.name = "Zone4_CBDAvenue"
	add_child(cbd_root)

	var paver_st := SurfaceTool.new()
	paver_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: int in [-1, 1]:
		_append_box(paver_st, Vector3(-60.0, 0.07, -200.0 + float(side) * (road_width * 0.5 + 3.9)), Vector3(360.0, 0.16, 6.4))
	_commit_st(cbd_root, paver_st, "CBDSidewalks", paver_mat, false)

	var stone_a_mat := _make_std_mat(Color(0.72, 0.67, 0.59), 0.86, 0.04)
	var stone_b_mat := _make_std_mat(Color(0.78, 0.74, 0.66), 0.85, 0.05)
	var canopy_mat := _make_std_mat(Color(0.76, 0.73, 0.66), 0.85, 0.04)
	var window_band_mat := _make_std_mat(Color(0.18, 0.24, 0.30), 0.22, 0.55)
	window_band_mat.emission_enabled = true
	window_band_mat.emission = Color(1.0, 0.86, 0.58)
	window_band_mat.emission_energy_multiplier = 0.0
	_emissive_mats.append(window_band_mat)

	var cbd_buildings: Array[Dictionary] = [
		{"x": -245.0, "z": -227.0, "w": 28.0, "h": 24.0, "d": 18.0, "v": 0},
		{"x": -210.0, "z": -227.0, "w": 32.0, "h": 32.0, "d": 18.0, "v": 1},
		{"x": -175.0, "z": -228.0, "w": 28.0, "h": 21.0, "d": 18.0, "v": 0},
		{"x": -102.0, "z": -227.0, "w": 30.0, "h": 28.0, "d": 18.0, "v": 1},
		{"x": -64.0,  "z": -228.0, "w": 32.0, "h": 36.0, "d": 18.0, "v": 0},
		{"x": -24.0,  "z": -227.0, "w": 30.0, "h": 24.0, "d": 18.0, "v": 1},
		{"x": 18.0,   "z": -227.0, "w": 32.0, "h": 30.0, "d": 18.0, "v": 0},
		{"x": 132.0,  "z": -227.0, "w": 32.0, "h": 26.0, "d": 18.0, "v": 1},
		{"x": -238.0, "z": -173.0, "w": 30.0, "h": 28.0, "d": 17.0, "v": 1},
		{"x": -198.0, "z": -173.0, "w": 34.0, "h": 22.0, "d": 17.0, "v": 0},
		{"x": -158.0, "z": -173.0, "w": 30.0, "h": 34.0, "d": 17.0, "v": 1},
		{"x": -32.0,  "z": -173.0, "w": 30.0, "h": 26.0, "d": 17.0, "v": 0},
		{"x": 12.0,   "z": -173.0, "w": 32.0, "h": 32.0, "d": 17.0, "v": 1},
		{"x": 132.0,  "z": -173.0, "w": 30.0, "h": 24.0, "d": 17.0, "v": 0},
	]

	var stone_a_st := SurfaceTool.new()
	stone_a_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone_b_st := SurfaceTool.new()
	stone_b_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var canopy_st := SurfaceTool.new()
	canopy_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var win_st := SurfaceTool.new()
	win_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var col_body := StaticBody3D.new()
	col_body.name = "CBDColliders"
	cbd_root.add_child(col_body)

	for b in cbd_buildings:
		var bx := float(b["x"])
		var bz := float(b["z"])
		var bw := float(b["w"])
		var bh := float(b["h"])
		var bd := float(b["d"])
		var target_st := stone_a_st if int(b["v"]) == 0 else stone_b_st
		_append_box(target_st, Vector3(bx, bh * 0.5, bz), Vector3(bw, bh, bd))

		var towards_road := 1.0 if bz < -200.0 else -1.0
		_append_box(canopy_st, Vector3(bx, 4.4, bz + towards_road * (bd * 0.5 + 1.3)), Vector3(bw + 0.6, 0.45, 2.8))
		_append_box(canopy_st, Vector3(bx, bh + 0.42, bz), Vector3(bw + 0.5, 0.85, bd + 0.5))

		# Subtle horizontal window floor bands on road-facing side
		var floors := int(bh / 4.2)
		for f in range(1, floors):
			var wy := float(f) * 4.0 + 1.8
			if wy < bh - 1.5:
				_append_box(win_st, Vector3(bx, wy, bz + towards_road * (bd * 0.5 + 0.05)), Vector3(bw - 2.4, 1.5, 0.12))

		_add_box_collider(col_body, Vector3(bx, bh * 0.5, bz), Vector3(bw, bh, bd))

	_commit_st(cbd_root, stone_a_st, "CBDStoneBlocksA", stone_a_mat, high_gfx)
	_commit_st(cbd_root, stone_b_st, "CBDStoneBlocksB", stone_b_mat, high_gfx)
	_commit_st(cbd_root, canopy_st, "CBDCanopiesParapets", canopy_mat, false)
	_commit_st(cbd_root, win_st, "CBDWindowBands", window_band_mat, false)


func _build_zone3_nyayo_bellevue(
	road_width: float,
	high_gfx: bool,
	concrete_mat: StandardMaterial3D,
	dark_concrete_mat: StandardMaterial3D,
	steel_mat: StandardMaterial3D,
	dark_steel_mat: StandardMaterial3D,
	corrugated_mat: StandardMaterial3D,
	glass_mat: StandardMaterial3D
) -> void:
	var zone3 := Node3D.new()
	zone3.name = "Zone3_NyayoBellevue"
	add_child(zone3)

	# A. Nyayo National Stadium (x=348, z=-35)
	var stadium := Node3D.new()
	stadium.name = "NyayoStadium"
	stadium.position = Vector3(348.0, 0.0, -35.0)
	zone3.add_child(stadium)

	var bowl_outer := MeshInstance3D.new()
	var outer_cyl := CylinderMesh.new()
	outer_cyl.top_radius = 42.0
	outer_cyl.bottom_radius = 36.0
	outer_cyl.height = 17.0
	outer_cyl.radial_segments = 24
	outer_cyl.rings = 1
	bowl_outer.mesh = outer_cyl
	bowl_outer.material_override = concrete_mat
	bowl_outer.position = Vector3(0.0, 8.5, 0.0)
	bowl_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if high_gfx else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stadium.add_child(bowl_outer)

	var roof_ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 37.3
	torus.outer_radius = 41.7
	torus.rings = 24
	torus.ring_segments = 6
	roof_ring.mesh = torus
	roof_ring.material_override = corrugated_mat
	roof_ring.position = Vector3(0.0, 17.6, 0.0)
	roof_ring.scale = Vector3(1.0, 0.35, 1.0)
	roof_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stadium.add_child(roof_ring)

	# 24 Stadium structural ribs via MultiMesh
	var rib_mm := MultiMesh.new()
	rib_mm.transform_format = MultiMesh.TRANSFORM_3D
	var rib_box := BoxMesh.new()
	rib_box.size = Vector3(0.9, 19.5, 1.8)
	rib_box.material = dark_concrete_mat
	rib_mm.mesh = rib_box
	rib_mm.instance_count = 24
	for r in range(24):
		var ang := (float(r) / 24.0) * TAU
		var xf := Transform3D(Basis(Vector3.UP, -ang) * Basis(Vector3.BACK, -0.14), Vector3(cos(ang) * 41.2, 9.7, sin(ang) * 41.2))
		rib_mm.set_instance_transform(r, xf)
	var rib_mmi := MultiMeshInstance3D.new()
	rib_mmi.name = "StadiumRibs"
	rib_mmi.multimesh = rib_mm
	rib_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stadium.add_child(rib_mmi)

	# 4 Floodlight pylons
	var flood_mat := _make_std_mat(Color(1.0, 0.97, 0.90), 0.25, 0.1)
	flood_mat.emission_enabled = true
	flood_mat.emission = Color(1.0, 0.94, 0.78)
	flood_mat.emission_energy_multiplier = 0.25
	_flood_mats.append(flood_mat)

	var mast_mesh := CylinderMesh.new()
	mast_mesh.top_radius = 0.45
	mast_mesh.bottom_radius = 0.90
	mast_mesh.height = 38.0
	mast_mesh.radial_segments = 8
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(6.8, 3.6, 0.8)

	for ang: float in [0.6, 2.5, 3.8, 5.65]:
		var px := cos(ang) * 45.0
		var pz := sin(ang) * 45.0
		var mast := MeshInstance3D.new()
		mast.mesh = mast_mesh
		mast.material_override = steel_mat
		mast.position = Vector3(px, 19.0, pz)
		mast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stadium.add_child(mast)

		var head := MeshInstance3D.new()
		head.mesh = head_mesh
		head.material_override = flood_mat
		head.position = Vector3(px, 38.5, pz)
		head.look_at_from_position(Vector3(px, 38.5, pz), Vector3(0.0, 12.0, 0.0), Vector3.UP)
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stadium.add_child(head)

	# B. Capital Centre Mall (x=316, z=48)
	var cap := Node3D.new()
	cap.name = "CapitalCentreMall"
	cap.position = Vector3(316.0, 0.0, 48.0)
	zone3.add_child(cap)

	var cap_st := SurfaceTool.new()
	cap_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(cap_st, Vector3(0.0, 8.0, 0.0), Vector3(24.0, 16.0, 44.0))
	_commit_st(cap, cap_st, "CapBase", concrete_mat, high_gfx)

	var cap_canopy_st := SurfaceTool.new()
	cap_canopy_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(cap_canopy_st, Vector3(0.0, 4.2, 0.0), Vector3(27.0, 0.7, 45.0))
	_commit_st(cap, cap_canopy_st, "CapCanopy", dark_concrete_mat, false)

	var cap_glass_st := SurfaceTool.new()
	cap_glass_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(cap_glass_st, Vector3(0.0, 8.4, 0.0), Vector3(24.6, 10.5, 22.0))
	_commit_st(cap, cap_glass_st, "CapGlass", glass_mat, false)

	_add_sign_board(cap, "CAPITAL CENTRE", Color(0.93, 0.94, 0.95), Color(0.78, 0.12, 0.15), Vector3(-12.2, 17.5, 0.0), -PI * 0.5, 18.0, 2.8, dark_steel_mat)
	var cap_col := StaticBody3D.new()
	cap.add_child(cap_col)
	_add_box_collider(cap_col, Vector3(0.0, 8.0, 0.0), Vector3(28.0, 16.0, 46.0))

	# C. Covered Steel-Truss Pedestrian Footbridges
	_build_covered_footbridge(zone3, Vector3(280.0, 0.0, 72.0), 0.0, road_width + 7.2, "BELLEVUE", high_gfx, concrete_mat, dark_concrete_mat, steel_mat, dark_steel_mat, corrugated_mat)
	_build_covered_footbridge(zone3, Vector3(-182.0, 0.0, -200.0), PI * 0.5, road_width + 6.8, "RAILWAYS · CBD", high_gfx, concrete_mat, dark_concrete_mat, steel_mat, dark_steel_mat, corrugated_mat)
	_build_covered_footbridge(zone3, Vector3(-340.0, 0.0, -52.0), PI, road_width + 7.2, "SYOKIMAU · JKIA", high_gfx, concrete_mat, dark_concrete_mat, steel_mat, dark_steel_mat, corrugated_mat)


func _build_covered_footbridge(
	parent_node: Node3D,
	pos: Vector3,
	yaw: float,
	span_w: float,
	badge_label: String,
	high_gfx: bool,
	concrete_mat: StandardMaterial3D,
	dark_concrete_mat: StandardMaterial3D,
	steel_mat: StandardMaterial3D,
	dark_steel_mat: StandardMaterial3D,
	corrugated_mat: StandardMaterial3D
) -> void:
	var fb := Node3D.new()
	fb.name = "Footbridge_" + badge_label.replace(" ", "_")
	fb.position = pos
	fb.rotation = Vector3(0.0, yaw, 0.0)
	parent_node.add_child(fb)

	var dark_st := SurfaceTool.new()
	dark_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var light_st := SurfaceTool.new()
	light_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel_st := SurfaceTool.new()
	steel_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var roof_st := SurfaceTool.new()
	roof_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for sx: float in [-span_w * 0.5, span_w * 0.5]:
		_append_box(dark_st, Vector3(sx, 5.6, 0.0), Vector3(3.2, 11.2, 4.4))
		_append_box(dark_st, Vector3(sx, 1.55, -7.05), Vector3(1.6, 3.1, 0.9))
		_append_box(light_st, Vector3(sx, 0.12, -12.35), Vector3(2.5, 0.24, 1.8))

		# Angled stair flight
		var stair_mi := MeshInstance3D.new()
		var stair_box := BoxMesh.new()
		stair_box.size = Vector3(2.2, 0.45, 11.8)
		stair_mi.mesh = stair_box
		stair_mi.material_override = concrete_mat
		stair_mi.position = Vector3(sx, 3.22, -7.05)
		stair_mi.rotation = Vector3(-0.52, 0.0, 0.0)
		stair_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fb.add_child(stair_mi)

	_append_box(dark_st, Vector3(0.0, 6.4, 0.0), Vector3(span_w + 1.6, 0.75, 3.4))
	_append_box(roof_st, Vector3(0.0, 9.65, 0.0), Vector3(span_w + 1.6, 0.28, 3.8))

	for rz: float in [-1.62, 1.62]:
		_append_box(steel_st, Vector3(0.0, 9.45, rz), Vector3(span_w, 0.18, 0.18))
		_append_box(steel_st, Vector3(0.0, 7.95, rz), Vector3(span_w, 0.12, 0.12))
		var post_count := int(floor(span_w / 2.6))
		for i in range(post_count + 1):
			var px := -span_w * 0.5 + (float(i) / float(maxi(1, post_count))) * span_w
			_append_box(steel_st, Vector3(px, 8.05, rz), Vector3(0.14, 2.9, 0.14))

	_commit_st(fb, dark_st, "FBConcrete", dark_concrete_mat, high_gfx)
	_commit_st(fb, light_st, "FBLandings", concrete_mat, false)
	_commit_st(fb, steel_st, "FBSteelTruss", steel_mat, false)
	_commit_st(fb, roof_st, "FBRoof", corrugated_mat, high_gfx)

	if not badge_label.is_empty():
		_add_sign_board(fb, badge_label, Color(0.87, 0.88, 0.90), Color(0.09, 0.11, 0.13), Vector3(0.0, 6.42, 1.76), 0.0, 6.4, 1.15, dark_steel_mat)
		_add_sign_board(fb, badge_label, Color(0.87, 0.88, 0.90), Color(0.09, 0.11, 0.13), Vector3(0.0, 6.42, -1.76), PI, 6.4, 1.15, dark_steel_mat)


func _build_zone2_industrial_area(
	road_width: float,
	high_gfx: bool,
	concrete_mat: StandardMaterial3D,
	corrugated_mat: StandardMaterial3D,
	glass_mat: StandardMaterial3D,
	service_asphalt_mat: StandardMaterial3D
) -> void:
	var zone2 := Node3D.new()
	zone2.name = "Zone2_IndustrialArea"
	add_child(zone2)

	var grass_mat := _make_std_mat(Color(0.36, 0.43, 0.24), 0.95, 0.0)
	var grass_st := SurfaceTool.new()
	grass_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(grass_st, Vector3(-15.0, 0.05, 220.0 + road_width * 0.5 + 3.2), Vector3(360.0, 0.18, 3.8))
	_commit_st(zone2, grass_st, "ServiceMedian", grass_mat, false)

	var svc_st := SurfaceTool.new()
	svc_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(svc_st, Vector3(-15.0, 0.015, 220.0 + road_width * 0.5 + 9.0), Vector3(360.0, 0.04, 7.6))
	_commit_st(zone2, svc_st, "ServiceRoad", service_asphalt_mat, false)

	var dark_steel_mat := _make_std_mat(Color(0.23, 0.26, 0.29), 0.45, 0.72)

	# Panari Sky Centre (x=72, z=256)
	var panari := Node3D.new()
	panari.name = "PanariSkyCentre"
	panari.position = Vector3(72.0, 0.0, 256.0)
	zone2.add_child(panari)

	var panari_glass_st := SurfaceTool.new()
	panari_glass_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(panari_glass_st, Vector3(0.0, 12.0, 0.0), Vector3(34.0, 24.0, 18.0))
	_append_box(panari_glass_st, Vector3(-22.0, 15.0, -1.0), Vector3(16.0, 30.0, 16.0))
	_commit_st(panari, panari_glass_st, "PanariGlass", glass_mat, high_gfx)

	var panari_frame_st := SurfaceTool.new()
	panari_frame_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(panari_frame_st, Vector3(0.0, 24.4, 0.0), Vector3(35.2, 2.2, 19.2))
	_append_box(panari_frame_st, Vector3(-22.0, 30.2, -1.0), Vector3(17.2, 2.0, 17.2))
	_commit_st(panari, panari_frame_st, "PanariFrames", concrete_mat, false)

	_add_sign_board(panari, "PANARI SKY CENTRE", Color(0.84, 0.82, 0.78), Color(0.17, 0.22, 0.26), Vector3(0.0, 24.5, -9.8), PI, 22.0, 2.6, dark_steel_mat)
	var panari_col := StaticBody3D.new()
	panari.add_child(panari_col)
	_add_box_collider(panari_col, Vector3(-6.0, 15.0, 0.0), Vector3(52.0, 30.0, 22.0))

	# Vision Plaza (x=16, z=255)
	var vision := Node3D.new()
	vision.name = "VisionPlaza"
	vision.position = Vector3(16.0, 0.0, 255.0)
	zone2.add_child(vision)

	var wall_mat := _make_std_mat(Color(0.72, 0.67, 0.60), 0.88, 0.04)
	var shutter_mat := _make_std_mat(Color(0.36, 0.38, 0.41), 0.58, 0.40)
	var awning_mat := _make_std_mat(Color(0.23, 0.40, 0.54), 0.55, 0.15)

	var v_wall_st := SurfaceTool.new()
	v_wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_shutter_st := SurfaceTool.new()
	v_shutter_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_awning_st := SurfaceTool.new()
	v_awning_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var gable_mesh := CylinderMesh.new()
	gable_mesh.top_radius = 0.1
	gable_mesh.bottom_radius = 13.5
	gable_mesh.height = 18.4
	gable_mesh.radial_segments = 3

	var offsets: Array[float] = [-12.0, 12.0]
	for idx in range(offsets.size()):
		var ox := offsets[idx]
		_append_box(v_wall_st, Vector3(ox, 5.5, 0.0), Vector3(22.0, 11.0, 18.0))
		_append_box(v_shutter_st, Vector3(ox, 2.6, -9.1), Vector3(7.2, 5.2, 0.3))
		_append_box(v_awning_st, Vector3(ox, 5.6, -9.8), Vector3(9.2, 0.5, 1.8))

		var gable := MeshInstance3D.new()
		gable.mesh = gable_mesh
		gable.material_override = corrugated_mat
		gable.position = Vector3(ox, 12.6, 0.0)
		gable.rotation = Vector3(PI * 0.5, PI / 6.0, 0.0)
		gable.scale = Vector3(1.15, 1.0, 0.36)
		gable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vision.add_child(gable)

		_add_sign_board(
			vision,
			"VISION PLAZA" if idx == 0 else "VISION",
			Color(0.89, 0.87, 0.82),
			Color(0.17, 0.16, 0.14),
			Vector3(ox, 9.6, -9.2),
			PI,
			14.0 if idx == 0 else 9.5,
			2.2,
			dark_steel_mat
		)

	_commit_st(vision, v_wall_st, "VisionWalls", wall_mat, high_gfx)
	_commit_st(vision, v_shutter_st, "VisionShutters", shutter_mat, false)
	_commit_st(vision, v_awning_st, "VisionAwnings", awning_mat, false)
	var vision_col := StaticBody3D.new()
	vision.add_child(vision_col)
	_add_box_collider(vision_col, Vector3(0.0, 6.0, 0.0), Vector3(48.0, 12.0, 22.0))


func _build_zone1_syokimau_jkia(
	road_width: float,
	high_gfx: bool,
	concrete_mat: StandardMaterial3D,
	steel_mat: StandardMaterial3D,
	dark_steel_mat: StandardMaterial3D,
	glass_mat: StandardMaterial3D
) -> void:
	var zone1 := Node3D.new()
	zone1.name = "Zone1_SyokimauJKIA"
	add_child(zone1)

	var red_accent_mat := _make_std_mat(Color(0.72, 0.16, 0.16), 0.62, 0.08)

	for block_cfg: Dictionary in [
		{"x": -376.0, "z": -32.0, "face": 1.0},
		{"x": -304.0, "z": -32.0, "face": -1.0},
	]:
		var gx := float(block_cfg["x"])
		var gz := float(block_cfg["z"])
		var face_sign := float(block_cfg["face"])
		var gm := Node3D.new()
		gm.position = Vector3(gx, 0.0, gz)
		zone1.add_child(gm)

		var main_st := SurfaceTool.new()
		main_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_box(main_st, Vector3(0.0, 7.75, 0.0), Vector3(24.0, 15.5, 48.0))
		_commit_st(gm, main_st, "GatewayMain", concrete_mat, high_gfx)

		var glass_st := SurfaceTool.new()
		glass_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_box(glass_st, Vector3(face_sign * 12.1, 6.4, 0.0), Vector3(0.6, 11.5, 20.0))
		_commit_st(gm, glass_st, "GatewayGlass", glass_mat, false)

		var red_st := SurfaceTool.new()
		red_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_box(red_st, Vector3(face_sign * 12.2, 4.25, -14.0), Vector3(1.1, 8.5, 7.5))
		_commit_st(gm, red_st, "GatewayPortal", red_accent_mat, false)

		_add_sign_board(gm, "GATEWAY MALL", Color(0.94, 0.93, 0.91), Color(0.75, 0.15, 0.16), Vector3(face_sign * 12.4, 12.8, 0.0), PI * 0.5 if face_sign > 0.0 else -PI * 0.5, 18.0, 2.8, dark_steel_mat)

		var gm_col := StaticBody3D.new()
		gm.add_child(gm_col)
		_add_box_collider(gm_col, Vector3(0.0, 7.75, 0.0), Vector3(26.0, 15.5, 50.0))

	# Twin-panel green Kenyan highway direction gantries
	_build_twin_gantry(zone1, Vector3(-340.0, 0.0, 22.0), PI, road_width, "JKIA\n↓", "NAIROBI CBD\n↗", steel_mat, dark_steel_mat)
	_build_twin_gantry(zone1, Vector3(280.0, 0.0, -86.0), 0.0, road_width, "NYAYO · BELLEVUE\n↓", "MOMBASA RD · JKIA\n↓", steel_mat, dark_steel_mat)


func _build_twin_gantry(
	parent_node: Node3D,
	pos: Vector3,
	yaw: float,
	road_width: float,
	left_text: String,
	right_text: String,
	steel_mat: StandardMaterial3D,
	dark_steel_mat: StandardMaterial3D
) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation = Vector3(0.0, yaw, 0.0)
	parent_node.add_child(g)

	var gw := road_width + 4.4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx: float in [-gw * 0.5, gw * 0.5]:
		_append_box(st, Vector3(sx, 4.2, 0.0), Vector3(0.56, 8.4, 0.56))
	_append_box(st, Vector3(0.0, 8.4, 0.0), Vector3(gw + 0.6, 0.24, 0.32))
	_append_box(st, Vector3(0.0, 7.1, 0.0), Vector3(gw + 0.6, 0.24, 0.32))
	var px := -gw * 0.46
	while px <= gw * 0.46:
		_append_box(st, Vector3(px, 7.75, 0.0), Vector3(0.12, 1.3, 0.12))
		px += 2.2
	_commit_st(g, st, "GantryTruss", steel_mat, false)

	var hwy_green := Color(0.08, 0.42, 0.25)
	_add_sign_board(g, left_text, hwy_green, Color.WHITE, Vector3(-4.6, 7.75, 0.22), 0.0, 6.8, 3.1, dark_steel_mat)
	_add_sign_board(g, right_text, hwy_green, Color.WHITE, Vector3(4.6, 7.75, 0.22), 0.0, 6.8, 3.1, dark_steel_mat)


func _build_expressway_viaduct(
	road_polyline: PackedVector2Array,
	high_gfx: bool,
	concrete_mat: StandardMaterial3D,
	dark_concrete_mat: StandardMaterial3D,
	steel_mat: StandardMaterial3D,
	dark_steel_mat: StandardMaterial3D,
	asphalt_mat: StandardMaterial3D
) -> void:
	var exp_root := Node3D.new()
	exp_root.name = "NairobiExpresswayViaduct"
	add_child(exp_root)

	_viaduct_pts.clear()
	_viaduct_lefts.clear()
	_viaduct_cum_dist.clear()
	_viaduct_total_len = 0.0

	var ramp_steps := 6
	var ramp_len := 120.0
	for s in range(ramp_steps):
		var t := float(s) / float(ramp_steps)
		var smooth := t * t * (3.0 - 2.0 * t)
		_viaduct_pts.append(Vector3(280.0, 0.25 + (DECK_Y - 0.25) * smooth, -140.0 - ramp_len * (1.0 - t)))

	var east_start_idx := -1
	var west_end_idx := -1
	var best_east_d := INF
	var best_west_d := INF
	for i in range(road_polyline.size()):
		var p := road_polyline[i]
		var de := p.distance_to(Vector2(280.0, -140.0))
		if de < best_east_d:
			best_east_d = de
			east_start_idx = i
		var dw := p.distance_to(Vector2(-340.0, -140.0))
		if dw < best_west_d:
			best_west_d = dw
			west_end_idx = i

	if east_start_idx >= 0 and west_end_idx > east_start_idx:
		for i in range(east_start_idx, west_end_idx + 1):
			var p := road_polyline[i]
			_viaduct_pts.append(Vector3(p.x, DECK_Y, p.y))

	for s in range(1, ramp_steps + 1):
		var t := float(s) / float(ramp_steps)
		var smooth := 1.0 - t * t * (3.0 - 2.0 * t)
		_viaduct_pts.append(Vector3(-340.0, 0.25 + (DECK_Y - 0.25) * smooth, -140.0 - ramp_len * t))

	if _viaduct_pts.size() < 4:
		return

	for i in range(_viaduct_pts.size()):
		var prev := _viaduct_pts[maxi(0, i - 1)]
		var next := _viaduct_pts[mini(_viaduct_pts.size() - 1, i + 1)]
		var dir := next - prev
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			dir = Vector3.BACK
		else:
			dir = dir.normalized()
		_viaduct_lefts.append(Vector3.UP.cross(dir).normalized())

	var deck_top_st := SurfaceTool.new()
	deck_top_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var deck_conc_st := SurfaceTool.new()
	deck_conc_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var deck_stripe_st := SurfaceTool.new()
	deck_stripe_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var inner_w := DECK_HALF_W - 0.55
	var pier_xforms: Array[Dictionary] = []
	var pier_accum := 0.0
	_viaduct_cum_dist.append(0.0)

	for i in range(_viaduct_pts.size() - 1):
		var p0 := _viaduct_pts[i]
		var p1 := _viaduct_pts[i + 1]
		var l0 := _viaduct_lefts[i]
		var l1 := _viaduct_lefts[i + 1]
		var seg_len := p0.distance_to(p1)
		if seg_len < 0.01 or seg_len > 85.0:
			_viaduct_cum_dist.append(_viaduct_total_len)
			continue

		var v0 := _viaduct_total_len / 16.0
		var v1 := (_viaduct_total_len + seg_len) / 16.0
		_viaduct_total_len += seg_len
		_viaduct_cum_dist.append(_viaduct_total_len)

		_push_oriented_quad_uv(
			deck_top_st,
			p0 + l0 * inner_w + Vector3(0.0, 0.04, 0.0),
			p1 + l1 * inner_w + Vector3(0.0, 0.04, 0.0),
			p1 - l1 * inner_w + Vector3(0.0, 0.04, 0.0),
			p0 - l0 * inner_w + Vector3(0.0, 0.04, 0.0),
			Vector3.UP,
			Vector2(0.0, v0), Vector2(0.0, v1), Vector2(1.0, v1), Vector2(1.0, v0)
		)

		var soffit0 := maxf(0.02, p0.y - 1.35)
		var soffit1 := maxf(0.02, p1.y - 1.35)
		var para0 := p0.y + 1.05
		var para1 := p1.y + 1.05

		_push_oriented_quad(
			deck_conc_st,
			Vector3(p0.x + l0.x * DECK_HALF_W, soffit0, p0.z + l0.z * DECK_HALF_W),
			Vector3(p1.x + l1.x * DECK_HALF_W, soffit1, p1.z + l1.z * DECK_HALF_W),
			Vector3(p1.x - l1.x * DECK_HALF_W, soffit1, p1.z - l1.z * DECK_HALF_W),
			Vector3(p0.x - l0.x * DECK_HALF_W, soffit0, p0.z - l0.z * DECK_HALF_W),
			Vector3.DOWN
		)

		for side: float in [-1.0, 1.0]:
			var s0 := l0 * side
			var s1 := l1 * side
			_push_oriented_quad(
				deck_conc_st,
				Vector3(p0.x + s0.x * DECK_HALF_W, para0, p0.z + s0.z * DECK_HALF_W),
				Vector3(p1.x + s1.x * DECK_HALF_W, para1, p1.z + s1.z * DECK_HALF_W),
				Vector3(p1.x + s1.x * DECK_HALF_W, soffit1, p1.z + s1.z * DECK_HALF_W),
				Vector3(p0.x + s0.x * DECK_HALF_W, soffit0, p0.z + s0.z * DECK_HALF_W),
				s0
			)
			_push_oriented_quad(
				deck_conc_st,
				Vector3(p0.x + s0.x * inner_w, para0, p0.z + s0.z * inner_w),
				Vector3(p1.x + s1.x * inner_w, para1, p1.z + s1.z * inner_w),
				Vector3(p1.x + s1.x * inner_w, p1.y + 0.04, p1.z + s1.z * inner_w),
				Vector3(p0.x + s0.x * inner_w, p0.y + 0.04, p0.z + s0.z * inner_w),
				-s0
			)
			_push_oriented_quad(
				deck_conc_st,
				Vector3(p0.x + s0.x * DECK_HALF_W, para0, p0.z + s0.z * DECK_HALF_W),
				Vector3(p1.x + s1.x * DECK_HALF_W, para1, p1.z + s1.z * DECK_HALF_W),
				Vector3(p1.x + s1.x * inner_w, para1, p1.z + s1.z * inner_w),
				Vector3(p0.x + s0.x * inner_w, para0, p0.z + s0.z * inner_w),
				Vector3.UP
			)

		_push_oriented_quad(
			deck_stripe_st,
			p0 + l0 * 0.22 + Vector3(0.0, 0.08, 0.0),
			p1 + l1 * 0.22 + Vector3(0.0, 0.08, 0.0),
			p1 - l1 * 0.22 + Vector3(0.0, 0.08, 0.0),
			p0 - l0 * 0.22 + Vector3(0.0, 0.08, 0.0),
			Vector3.UP
		)

		pier_accum += seg_len
		if pier_accum >= 36.0 and p0.y > 2.8:
			pier_accum -= 36.0
			var clear := true
			var p2 := Vector2(p0.x, p0.z)
			for inter in INTERSECTION_POINTS:
				if p2.distance_to(inter) < 26.0:
					clear = false
					break
			if p2.distance_to(Vector2(280.0, 72.0)) < 18.0 or p2.distance_to(Vector2(-340.0, -52.0)) < 18.0:
				clear = false
			if clear:
				var yaw := atan2(p1.x - p0.x, p1.z - p0.z)
				var col_h := maxf(1.2, p0.y - 1.3)
				pier_xforms.append({"x": p0.x, "z": p0.z, "yaw": yaw, "col_h": col_h, "cap_y": p0.y - 1.65})

	# Concrete ramp abutments
	for end_pt: Vector3 in [_viaduct_pts[0], _viaduct_pts[_viaduct_pts.size() - 1]]:
		_append_box(deck_conc_st, Vector3(end_pt.x, 0.68, end_pt.z), Vector3(DECK_HALF_W * 2.0 + 0.6, 1.4, 4.0))

	var stripe_mat := _make_std_mat(Color(0.92, 0.72, 0.14), 0.70, 0.04)
	_commit_st(exp_root, deck_top_st, "ExpresswayDeckAsphalt", asphalt_mat, false)
	_commit_st(exp_root, deck_conc_st, "ExpresswayConcreteBox", concrete_mat, high_gfx)
	_commit_st(exp_root, deck_stripe_st, "ExpresswayYellowStripe", stripe_mat, false)

	if not pier_xforms.is_empty():
		var col_mm := MultiMesh.new()
		col_mm.transform_format = MultiMesh.TRANSFORM_3D
		var col_box := BoxMesh.new()
		col_box.size = Vector3(1.15, 1.0, 2.2)
		col_box.material = dark_concrete_mat
		col_mm.mesh = col_box
		col_mm.instance_count = pier_xforms.size()

		var cap_mm := MultiMesh.new()
		cap_mm.transform_format = MultiMesh.TRANSFORM_3D
		var cap_box := BoxMesh.new()
		cap_box.size = Vector3(8.4, 1.15, 2.5)
		cap_box.material = concrete_mat
		cap_mm.mesh = cap_box
		cap_mm.instance_count = pier_xforms.size()

		for idx in range(pier_xforms.size()):
			var pt: Dictionary = pier_xforms[idx]
			var pyaw := float(pt["yaw"])
			var ch := float(pt["col_h"])
			col_mm.set_instance_transform(idx, Transform3D(Basis(Vector3.UP, pyaw) * Basis().scaled(Vector3(1.0, ch, 1.0)), Vector3(float(pt["x"]), ch * 0.5, float(pt["z"]))))
			cap_mm.set_instance_transform(idx, Transform3D(Basis(Vector3.UP, pyaw), Vector3(float(pt["x"]), float(pt["cap_y"]), float(pt["z"]))))

		var col_mmi := MultiMeshInstance3D.new()
		col_mmi.name = "ExpresswayPierCols"
		col_mmi.multimesh = col_mm
		col_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		exp_root.add_child(col_mmi)

		var cap_mmi := MultiMeshInstance3D.new()
		cap_mmi.name = "ExpresswayPierCaps"
		cap_mmi.multimesh = cap_mm
		cap_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		exp_root.add_child(cap_mmi)

	# 3 Overhead Expressway ETC/MTC Gantries
	var exp_blue := Color(0.05, 0.25, 0.42)
	for eg: Dictionary in [
		{"x": 280.0, "z": -20.0, "yaw": 0.0},
		{"x": 45.0, "z": 220.0, "yaw": -PI * 0.5},
		{"x": -340.0, "z": 65.0, "yaw": PI},
	]:
		var grp := Node3D.new()
		grp.position = Vector3(float(eg["x"]), DECK_Y, float(eg["z"]))
		grp.rotation = Vector3(0.0, float(eg["yaw"]), 0.0)
		exp_root.add_child(grp)

		var gst := SurfaceTool.new()
		gst.begin(Mesh.PRIMITIVE_TRIANGLES)
		for sx: float in [-DECK_HALF_W + 0.3, DECK_HALF_W - 0.3]:
			_append_box(gst, Vector3(sx, 3.2, 0.0), Vector3(0.42, 6.4, 0.42))
		_append_box(gst, Vector3(0.0, 6.3, 0.0), Vector3(DECK_HALF_W * 2.0, 0.48, 0.48))
		_commit_st(grp, gst, "ExpGantryFrame", steel_mat, false)

		_add_sign_board(grp, "ETC / MTC · NAIROBI EXPRESSWAY\n↓  ↓  ↓", exp_blue, Color.WHITE, Vector3(0.0, 5.85, 0.16), 0.0, 10.0, 2.2, dark_steel_mat)

	_setup_upper_deck_traffic(exp_root)


func _setup_upper_deck_traffic(exp_root: Node3D) -> void:
	if _viaduct_total_len <= 1.0:
		return
	var count := 10
	_upper_car_body_mat = _make_std_mat(Color(0.84, 0.87, 0.90), 0.38, 0.28)
	var cab_mat := _make_std_mat(Color(0.11, 0.16, 0.22), 0.18, 0.55)
	_upper_car_hl_mat = _make_std_mat(Color(1.0, 0.96, 0.82), 0.20, 0.1)
	_upper_car_hl_mat.emission_enabled = true
	_upper_car_hl_mat.emission = Color(1.0, 0.94, 0.76)
	_upper_car_hl_mat.emission_energy_multiplier = 0.35

	_upper_car_tl_mat = _make_std_mat(Color(0.80, 0.13, 0.13), 0.25, 0.1)
	_upper_car_tl_mat.emission_enabled = true
	_upper_car_tl_mat.emission = Color(1.0, 0.14, 0.14)
	_upper_car_tl_mat.emission_energy_multiplier = 0.55

	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE

	_upper_body_mmi = _make_upper_mmi(exp_root, "UpperDeckBodies", unit_box, _upper_car_body_mat, count)
	_upper_cab_mmi = _make_upper_mmi(exp_root, "UpperDeckCabins", unit_box, cab_mat, count)
	_upper_hl_mmi = _make_upper_mmi(exp_root, "UpperDeckHeadlights", unit_box, _upper_car_hl_mat, count)
	_upper_tl_mmi = _make_upper_mmi(exp_root, "UpperDeckTaillights", unit_box, _upper_car_tl_mat, count)

	_upper_vehicles.clear()
	for i in range(count):
		var dir := 1 if (i % 2 == 0) else -1
		_upper_vehicles.append({
			"dist": (float(i) / float(count)) * _viaduct_total_len,
			"speed": 17.5 + float(i % 4) * 2.8,
			"dir": dir,
			"lane_offset": 2.5 if dir > 0 else -2.5,
			"is_van": (i % 3 == 0),
		})
	_physics_process(0.016)


func _make_upper_mmi(parent_node: Node3D, node_name: String, mesh_res: Mesh, mat: Material, count: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh_res
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent_node.add_child(mmi)
	return mmi


func _sample_viaduct(dist: float, dir: int, lane_offset: float) -> Dictionary:
	var d := fposmod(dist, _viaduct_total_len)
	var lo := 0
	var hi := _viaduct_pts.size() - 2
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if _viaduct_cum_dist[mid] <= d:
			lo = mid
		else:
			hi = mid - 1
	var seg_start := _viaduct_cum_dist[lo]
	var seg_end := _viaduct_cum_dist[lo + 1]
	var t := (d - seg_start) / maxf(0.001, seg_end - seg_start)
	var pos := _viaduct_pts[lo].lerp(_viaduct_pts[lo + 1], t)
	var left_v := _viaduct_lefts[lo].lerp(_viaduct_lefts[lo + 1], t).normalized()
	pos += left_v * lane_offset
	var fwd := (_viaduct_pts[lo + 1] - _viaduct_pts[lo]).normalized()
	if dir < 0:
		fwd = -fwd
	return {"pos": pos, "fwd": fwd}


func _build_billboards(steel_mat: StandardMaterial3D, dark_steel_mat: StandardMaterial3D) -> void:
	var bb_root := Node3D.new()
	bb_root.name = "MombasaBillboards"
	add_child(bb_root)

	var defs: Array[Dictionary] = [
		{"x": -120.0, "z": -220.0, "yaw": 0.32, "bg": Color(0.05, 0.48, 0.25), "fg": Color(1.0, 0.92, 0.40), "text": "NAIROBI EXPRESS PAY\nFAST · EVERY STAGE"},
		{"x": 155.0,  "z": -219.0, "yaw": -0.35, "bg": Color(0.07, 0.16, 0.30), "fg": Color(0.95, 0.72, 0.10), "text": "MOMBASA RD · PRIDE OF AFRICA\nJKIA · SYOKIMAU · CBD"},
		{"x": 300.0,  "z": -65.0,  "yaw": -1.25, "bg": Color(0.68, 0.14, 0.13), "fg": Color.WHITE, "text": "NYAYO BUS SERVICE\nROUTE 33 DAILY"},
		{"x": 185.0,  "z": 240.0,  "yaw": 2.80,  "bg": Color(0.05, 0.48, 0.25), "fg": Color(1.0, 0.92, 0.40), "text": "NAIROBI EXPRESS PAY\nFAST · EVERY STAGE"},
		{"x": -115.0, "z": 240.0,  "yaw": -2.85, "bg": Color(0.07, 0.16, 0.30), "fg": Color(0.95, 0.72, 0.10), "text": "MOMBASA RD · PRIDE OF AFRICA\nJKIA · SYOKIMAU · CBD"},
		{"x": -360.0, "z": -55.0,  "yaw": 1.25,  "bg": Color(0.68, 0.14, 0.13), "fg": Color.WHITE, "text": "NYAYO BUS SERVICE\nROUTE 33 DAILY"},
	]

	for bb in defs:
		var grp := Node3D.new()
		grp.position = Vector3(float(bb["x"]), 0.0, float(bb["z"]))
		grp.rotation = Vector3(0.0, float(bb["yaw"]), 0.0)
		bb_root.add_child(grp)

		var pole_st := SurfaceTool.new()
		pole_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_box(pole_st, Vector3(0.0, 4.3, 0.0), Vector3(0.68, 8.6, 0.68))
		_append_box(pole_st, Vector3(0.0, 8.8, 0.0), Vector3(9.2, 4.7, 0.36))
		_commit_st(grp, pole_st, "BillboardFrame", steel_mat, false)

		_add_sign_board(grp, str(bb["text"]), bb["bg"], bb["fg"], Vector3(0.0, 8.8, 0.20), 0.0, 8.9, 4.4, dark_steel_mat)


func _add_sign_board(
	parent_node: Node3D,
	text_val: String,
	bg_color: Color,
	text_color: Color,
	local_pos: Vector3,
	yaw: float,
	w: float,
	h: float,
	frame_mat: StandardMaterial3D
) -> void:
	var holder := Node3D.new()
	holder.position = local_pos
	holder.rotation = Vector3(0.0, yaw, 0.0)
	parent_node.add_child(holder)

	var bg_mat := _make_std_mat(bg_color, 0.45, 0.06)
	var board := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(w, h, 0.20)
	board.mesh = box
	board.material_override = bg_mat
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(board)

	var frame := MeshInstance3D.new()
	var frame_box := BoxMesh.new()
	frame_box.size = Vector3(w + 0.16, h + 0.16, 0.14)
	frame.mesh = frame_box
	frame.material_override = frame_mat
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(frame)

	for side_z: float in [0.115, -0.115]:
		var lbl := Label3D.new()
		lbl.text = text_val
		lbl.shaded = false
		lbl.modulate = text_color
		lbl.outline_modulate = Color(0.05, 0.07, 0.09)
		lbl.outline_size = 6
		lbl.font_size = 64
		lbl.pixel_size = clampf(minf(w / 10.5, h / 2.6) * 0.013, 0.008, 0.022)
		lbl.position = Vector3(0.0, 0.0, side_z)
		if side_z < 0.0:
			lbl.rotation = Vector3(0.0, PI, 0.0)
		lbl.visibility_range_end = 240.0
		lbl.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		holder.add_child(lbl)


func _add_box_collider(body: StaticBody3D, center: Vector3, sz: Vector3) -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	col.shape = shape
	col.position = center
	body.add_child(col)


func _make_std_mat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.metallic = metal
	return mat


func _make_asphalt_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if ResourceLoader.exists(ASPHALT_COLOR_TEX) and ResourceLoader.exists(ASPHALT_NORMAL_TEX) and ResourceLoader.exists(ASPHALT_ROUGH_TEX):
		mat.albedo_color = Color.WHITE
		mat.albedo_texture = load(ASPHALT_COLOR_TEX)
		mat.normal_enabled = true
		mat.normal_texture = load(ASPHALT_NORMAL_TEX)
		mat.normal_scale = 0.75
		mat.roughness = 1.0
		mat.roughness_texture = load(ASPHALT_ROUGH_TEX)
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.22, 0.22, 0.22)
	else:
		mat.albedo_color = Color(0.22, 0.23, 0.25)
		mat.roughness = 0.90
	return mat


func _commit_st(parent_node: Node3D, st: SurfaceTool, node_name: String, mat: Material, cast_shadows: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent_node.add_child(mi)


func _push_oriented_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want_normal: Vector3) -> void:
	var n := want_normal.normalized()
	if n.length_squared() < 0.0001:
		n = Vector3.UP
	# Godot CW front-face convention: (b - a).cross(c - a) points opposite to outward normal
	var cross := (b - a).cross(c - a)
	if cross.dot(n) <= 0.0:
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


func _push_oriented_quad_uv(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3, d: Vector3,
	want_normal: Vector3,
	ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2
) -> void:
	var n := want_normal.normalized()
	if n.length_squared() < 0.0001:
		n = Vector3.UP
	var cross := (b - a).cross(c - a)
	if cross.dot(n) <= 0.0:
		st.set_normal(n); st.set_uv(ua); st.add_vertex(a)
		st.set_normal(n); st.set_uv(ub); st.add_vertex(b)
		st.set_normal(n); st.set_uv(uc); st.add_vertex(c)
		st.set_normal(n); st.set_uv(ua); st.add_vertex(a)
		st.set_normal(n); st.set_uv(uc); st.add_vertex(c)
		st.set_normal(n); st.set_uv(ud); st.add_vertex(d)
	else:
		st.set_normal(n); st.set_uv(ua); st.add_vertex(a)
		st.set_normal(n); st.set_uv(ud); st.add_vertex(d)
		st.set_normal(n); st.set_uv(uc); st.add_vertex(c)
		st.set_normal(n); st.set_uv(ua); st.add_vertex(a)
		st.set_normal(n); st.set_uv(uc); st.add_vertex(c)
		st.set_normal(n); st.set_uv(ub); st.add_vertex(b)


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

	_push_oriented_quad(st, p010, p110, p111, p011, Vector3.UP)
	_push_oriented_quad(st, p001, p101, p100, p000, Vector3.DOWN)
	_push_oriented_quad(st, p011, p111, p101, p001, Vector3.BACK)
	_push_oriented_quad(st, p110, p010, p000, p100, Vector3.FORWARD)
	_push_oriented_quad(st, p111, p110, p100, p101, Vector3.RIGHT)
	_push_oriented_quad(st, p010, p011, p001, p000, Vector3.LEFT)
