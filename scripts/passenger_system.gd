extends Node3D

signal passenger_boarded(fare_kes: int, dest_stage_index: int)
signal passenger_alighted(stage_index: int)
signal stage_exchange_completed(stage_index: int, boarded: int, alighted: int, fares_collected: int)

const CULL_HIDE_DIST_SQ := 135.0 * 135.0
const CULL_ANIM_DIST_SQ := 75.0 * 75.0
const REPLENISH_DIST := 70.0

var _rng := RandomNumberGenerator.new()
var _id_seq: int = 1
var _stage_anchors: Array[Dictionary] = []
var _stage_needs_replenish: Array[bool] = []

var _commuters: Array[Dictionary] = []
var _occupied_seats: Dictionary = {}
var _occupied_stands: Dictionary = {}

var _exchange_stage_index: int = -1
var _exchange_phase: String = "idle" # "idle" | "alighting" | "boarding"
var _exchange_stagger_timer: float = 0.0
var _exchange_total_planned: int = 0
var _exchange_completed_count: int = 0
var _exchange_boarded_count: int = 0
var _exchange_alighted_count: int = 0
var _exchange_fares_collected: int = 0

var _pool_ready: bool = false
var _head_mesh: SphereMesh
var _torso_mesh: BoxMesh
var _pelvis_mesh: BoxMesh
var _skirt_mesh: BoxMesh
var _thigh_mesh: CapsuleMesh
var _shin_mesh: CapsuleMesh
var _arm_mesh: CapsuleMesh
var _backpack_mesh: BoxMesh
var _briefcase_mesh: BoxMesh
var _shadow_mesh: QuadMesh

var _skin_mats: Array[StandardMaterial3D] = []
var _top_mats: Array[StandardMaterial3D] = []
var _bottom_mats: Array[StandardMaterial3D] = []
var _bag_mats: Array[StandardMaterial3D] = []
var _shoe_mat: StandardMaterial3D
var _hair_mat: StandardMaterial3D
var _shadow_mat: StandardMaterial3D


func _ready() -> void:
	_rng.seed = 3302026
	_ensure_shared_pool()


func initialize_stages(stage_defs: Array[Dictionary], road_width: float) -> void:
	_ensure_shared_pool()
	_stage_anchors.clear()
	_stage_needs_replenish.clear()

	for idx in range(stage_defs.size()):
		var cfg := stage_defs[idx]
		var center_pos: Vector3 = cfg["pos"]
		var fwd: Vector3 = (cfg["fwd"] as Vector3).normalized()
		var left_dir := Vector3.UP.cross(fwd).normalized()
		var platform_origin := center_pos + left_dir * (road_width * 0.5 + 2.8) + Vector3(0.0, 0.18, 0.0)
		_stage_anchors.append({
			"stage_index": idx,
			"platform_origin": platform_origin,
			"fwd": fwd,
			"left_dir": left_dir,
			"yaw": atan2(fwd.x, fwd.z),
		})
		_stage_needs_replenish.append(false)

	_populate_all_stage_queues()


func setup_menu_showroom(bus: Node3D) -> void:
	_clear_all_commuters()
	_populate_all_stage_queues()
	if bus == null or not is_instance_valid(bus):
		return
	var stage_count := maxi(2, _stage_anchors.size())
	for i in range(7):
		_spawn_instant_cabin_passenger(bus, 0, (i % (stage_count - 1)) + 1, "seated")
	_spawn_instant_cabin_passenger(bus, 0, mini(2, stage_count - 1), "standing")


func reset_for_new_shift(bus: Node3D) -> void:
	_clear_all_commuters()
	for i in range(_stage_needs_replenish.size()):
		_stage_needs_replenish[i] = false
	_populate_all_stage_queues()
	_sync_bus_telemetry(bus, 0, 100.0)


func get_seat_capacity(bus: Node3D = null) -> int:
	if bus != null and "seat_capacity" in bus:
		return int(bus.get("seat_capacity"))
	return 26


func get_standing_capacity(bus: Node3D = null) -> int:
	if bus != null and "standing_capacity" in bus:
		return int(bus.get("standing_capacity"))
	return 14


func get_total_capacity(bus: Node3D = null) -> int:
	return get_seat_capacity(bus) + get_standing_capacity(bus)


func get_cabin_load_state(active_stage_index: int, comfort_rating: float, bus: Node3D = null) -> Dictionary:
	var seated := 0
	var standing := 0
	var next_alight := 0
	for c in _commuters:
		var st := str(c["state"])
		var dest := int(c["dest_stage_index"])
		if st == "seated":
			seated += 1
			if dest == active_stage_index:
				next_alight += 1
		elif st == "standing":
			standing += 1
			if dest == active_stage_index:
				next_alight += 1
		elif st == "boarding" and bool(c["paid_fare"]):
			if int(c["seat_slot"]) >= 0:
				seated += 1
			elif int(c["stand_slot"]) >= 0:
				standing += 1
			if dest == active_stage_index:
				next_alight += 1
		elif st == "alighting" and str(c["space"]) == "cabin":
			if dest == active_stage_index:
				next_alight += 1

	var seat_cap := get_seat_capacity(bus)
	var stand_cap := get_standing_capacity(bus)
	return {
		"seated_count": seated,
		"standing_count": standing,
		"total_onboard": seated + standing,
		"seat_capacity": seat_cap,
		"standing_capacity": stand_cap,
		"capacity": seat_cap + stand_cap,
		"next_stop_alighting": next_alight,
		"comfort_rating": comfort_rating,
	}


func get_waiting_count_at_stage(stage_index: int) -> int:
	var n := 0
	for c in _commuters:
		if str(c["state"]) == "waiting" and int(c["waiting_stage_index"]) == stage_index:
			n += 1
	return n


func get_exchange_status() -> Dictionary:
	if _exchange_stage_index < 0 or _exchange_phase == "idle":
		return {"phase": "idle", "progress": 0.0, "is_active": false}
	var progress := 0.5
	if _exchange_total_planned > 0:
		progress = minf(1.0, float(_exchange_completed_count) / float(_exchange_total_planned))
	return {"phase": _exchange_phase, "progress": progress, "is_active": true}


func update_passengers(
	delta: float,
	world_time: float,
	bus: Node3D,
	in_stage_zone: bool,
	active_stage_index: int,
	comfort_rating: float,
	menu_mode: bool
) -> void:
	if bus == null or not is_instance_valid(bus):
		return

	var bus_pos := bus.global_position
	var speed_kmh := float(bus.get("speed_kmh")) if "speed_kmh" in bus else 0.0
	var doors_open := bool(bus.get("doors_open")) if "doors_open" in bus else false
	var door_prog := float(bus.get("door_anim_progress")) if "door_anim_progress" in bus else (1.0 if doors_open else 0.0)
	var accel_mps2 := float(bus.get("longitudinal_accel_mps2")) if "longitudinal_accel_mps2" in bus else 0.0
	var steer_ang := float(bus.get("steering")) if "steering" in bus else 0.0
	var cam_mode := str(bus.get("camera_mode")) if "camera_mode" in bus else "chase"
	var interior_cam := (cam_mode == "cockpit" or cam_mode == "passenger")

	# 1. Replenish cleared stages once bus drives > 70m away
	if not menu_mode:
		for s in range(_stage_anchors.size()):
			if _stage_needs_replenish[s] and s != active_stage_index:
				var origin: Vector3 = _stage_anchors[s]["platform_origin"]
				var d := Vector2(bus_pos.x - origin.x, bus_pos.z - origin.z).length()
				if d > REPLENISH_DIST:
					_stage_needs_replenish[s] = false
					_populate_stage_queue(s, _rng.randi_range(7, 10))

	# 2. Drive boarding/alighting exchange state machine when stopped with doors open
	var can_exchange := (not menu_mode) and in_stage_zone and speed_kmh < 1.2 and doors_open and door_prog > 0.55
	if can_exchange:
		_step_stage_exchange(delta, bus, active_stage_index, comfort_rating)
	elif _exchange_stage_index >= 0:
		for c in _commuters:
			if str(c["state"]) == "boarding" and str(c["space"]) == "world":
				c["state"] = "waiting"
				c["anim_state"] = "idle_wait"
				c["waypoints"] = []
				c["waiting_stage_index"] = _exchange_stage_index
		_reset_exchange_state()

	# 3. Update movement & poses with distance culling
	var keep_list: Array[Dictionary] = []
	for c in _commuters:
		var rig: Dictionary = c["rig"]
		var root := rig["root"] as Node3D
		if root == null or not is_instance_valid(root):
			continue

		var c_state := str(c["state"])
		var c_space := str(c["space"])

		if c_space == "world" and c_state == "waiting":
			var dx := root.position.x - bus_pos.x
			var dz := root.position.z - bus_pos.z
			var dist_sq := dx * dx + dz * dz
			if dist_sq > CULL_HIDE_DIST_SQ:
				root.visible = false
				keep_list.append(c)
				continue
			root.visible = true
			if dist_sq <= CULL_ANIM_DIST_SQ:
				if str(c["anim_state"]) != "sit" and dist_sq < 55.0 * 55.0:
					var look_yaw := atan2(-dx, -dz)
					c["current_yaw"] = _lerp_angle(float(c["current_yaw"]), look_yaw, 1.0 - exp(-3.5 * delta))
					root.rotation.y = float(c["current_yaw"])
				_apply_pose(c, world_time, 0.0, 0.0)
			keep_list.append(c)
			continue

		var wps: Array = c["waypoints"]
		if not wps.is_empty():
			_advance_waypoints(c, bus, delta)
		elif c_state == "alighting" and c_space == "world":
			c["disperse_timer"] = float(c["disperse_timer"]) + delta
			if float(c["disperse_timer"]) > 0.6:
				root.queue_free()
				continue

		# Skip heavy limb sway on static seated cabin riders unless interior cam or low speed
		if not wps.is_empty() or interior_cam or absf(accel_mps2) > 0.4 or absf(steer_ang) > 0.03 or str(c["anim_state"]) != "sit":
			_apply_pose(c, world_time, accel_mps2, steer_ang)
		keep_list.append(c)

	_commuters = keep_list
	_sync_bus_telemetry(bus, active_stage_index, comfort_rating)


func _sync_bus_telemetry(bus: Node3D, active_stage_index: int, comfort_rating: float) -> void:
	if bus == null or not is_instance_valid(bus):
		return
	var load_state := get_cabin_load_state(active_stage_index, comfort_rating, bus)
	if "passengers_onboard" in bus:
		bus.set("passengers_onboard", int(load_state["total_onboard"]))
	if "seated_count" in bus:
		bus.set("seated_count", int(load_state["seated_count"]))
	if "standing_count" in bus:
		bus.set("standing_count", int(load_state["standing_count"]))
	if "next_stop_alighting" in bus:
		bus.set("next_stop_alighting", int(load_state["next_stop_alighting"]))
	if "comfort_rating" in bus:
		bus.set("comfort_rating", comfort_rating)


func _step_stage_exchange(delta: float, bus: Node3D, stage_idx: int, comfort_rating: float) -> void:
	var cap := get_total_capacity(bus)
	if _exchange_stage_index != stage_idx:
		var alight_count := 0
		for c in _commuters:
			var st := str(c["state"])
			if (st == "seated" or st == "standing") and int(c["dest_stage_index"]) == stage_idx:
				alight_count += 1
		var wait_count := get_waiting_count_at_stage(stage_idx)
		var free_after_alight := cap - (_occupied_seats.size() + _occupied_stands.size() - alight_count)
		var planned_boards := mini(wait_count, maxi(0, free_after_alight))

		_exchange_stage_index = stage_idx
		_exchange_phase = "alighting" if alight_count > 0 else "boarding"
		_exchange_stagger_timer = 0.0
		_exchange_total_planned = maxi(1, alight_count + planned_boards)
		_exchange_completed_count = 0
		_exchange_boarded_count = 0
		_exchange_alighted_count = 0
		_exchange_fares_collected = 0

	_exchange_stagger_timer -= delta

	if _exchange_phase == "alighting":
		if _exchange_stagger_timer <= 0.0:
			for c in _commuters:
				var st := str(c["state"])
				if (st == "seated" or st == "standing") and int(c["dest_stage_index"]) == stage_idx:
					_dispatch_alighting(c, bus)
					_exchange_stagger_timer = 0.44
					break

		var still_alighting := false
		for c in _commuters:
			var st := str(c["state"])
			if ((st == "seated" or st == "standing") and int(c["dest_stage_index"]) == stage_idx) or (st == "alighting" and str(c["space"]) == "cabin"):
				still_alighting = true
				break
		if not still_alighting:
			_exchange_phase = "boarding"
			_exchange_stagger_timer = 0.15
		return

	if _exchange_phase == "boarding":
		var current_occ := _occupied_seats.size() + _occupied_stands.size()
		var boarding_in_flight := 0
		var unpaid_in_flight := 0
		for c in _commuters:
			if str(c["state"]) == "boarding":
				boarding_in_flight += 1
				if not bool(c["paid_fare"]):
					unpaid_in_flight += 1
		var reserved := current_occ + unpaid_in_flight

		if _exchange_stagger_timer <= 0.0 and reserved < cap:
			var front_curb := _get_bus_front_curb_world(bus)
			var best_idx := -1
			var best_dist_sq := INF
			for i in range(_commuters.size()):
				var c: Dictionary = _commuters[i]
				if str(c["state"]) == "waiting" and int(c["waiting_stage_index"]) == stage_idx:
					var root := c["rig"]["root"] as Node3D
					var d2 := Vector2(root.position.x - front_curb.x, root.position.z - front_curb.z).length_squared()
					if d2 < best_dist_sq:
						best_dist_sq = d2
						best_idx = i
			if best_idx >= 0:
				_dispatch_boarding(_commuters[best_idx], bus, comfort_rating)
				_exchange_stagger_timer = 0.40

		var remaining_waiting := get_waiting_count_at_stage(stage_idx)
		var bus_full := current_occ >= cap
		var any_outside_boarding := false
		for c in _commuters:
			if str(c["state"]) == "boarding" and str(c["space"]) == "world":
				any_outside_boarding = true
				break

		if (not any_outside_boarding) and (remaining_waiting == 0 or bus_full) and boarding_in_flight <= 1:
			var b_cnt := _exchange_boarded_count
			var a_cnt := _exchange_alighted_count
			var f_cnt := _exchange_fares_collected
			if stage_idx >= 0 and stage_idx < _stage_needs_replenish.size():
				_stage_needs_replenish[stage_idx] = true
			_reset_exchange_state()
			stage_exchange_completed.emit(stage_idx, b_cnt, a_cnt, f_cnt)


func _dispatch_alighting(c: Dictionary, bus: Node3D) -> void:
	var s_slot := int(c["seat_slot"])
	if s_slot >= 0:
		_occupied_seats.erase(s_slot)
		c["seat_slot"] = -1
	var st_slot := int(c["stand_slot"])
	if st_slot >= 0:
		_occupied_stands.erase(st_slot)
		c["stand_slot"] = -1

	c["state"] = "alighting"
	c["anim_state"] = "walk"

	var wps_dict: Dictionary = bus.get_cabin_waypoints() if bus.has_method("get_cabin_waypoints") else {}
	var rear_aisle: Vector3 = wps_dict.get("rear_aisle_exit", Vector3(0.06, 1.04, -1.25))
	var rear_thresh: Vector3 = wps_dict.get("rear_door_threshold", Vector3(1.12, 0.54, -1.25))
	var rear_curb: Vector3 = wps_dict.get("rear_curb_outside", Vector3(2.05, 0.0, -1.25))
	var root := c["rig"]["root"] as Node3D
	var cur_z := root.position.z
	c["waypoints"] = [
		{"pos": Vector3(0.06, 1.04, cur_z), "space": "cabin", "hook": ""},
		{"pos": rear_aisle, "space": "cabin", "hook": ""},
		{"pos": rear_thresh, "space": "cabin", "hook": ""},
		{"pos": rear_curb, "space": "cabin", "hook": "exit_to_world"},
	]


func _dispatch_boarding(c: Dictionary, bus: Node3D, comfort_rating: float) -> void:
	c["state"] = "boarding"
	c["anim_state"] = "walk"
	c["waiting_stage_index"] = -1
	c["fare_kes"] = compute_commuter_fare(int(c["origin_stage_index"]), int(c["dest_stage_index"]), maxi(2, _stage_anchors.size()), comfort_rating, _rng)

	var curb_world := _get_bus_front_curb_world(bus)
	c["waypoints"] = [
		{"pos": curb_world, "space": "world", "hook": "enter_cabin"},
	]


func _advance_waypoints(c: Dictionary, bus: Node3D, delta: float) -> void:
	var wps: Array = c["waypoints"]
	if wps.is_empty():
		return
	var wp: Dictionary = wps[0]
	var hook := str(wp.get("hook", ""))
	var wp_space := str(wp.get("space", "world"))
	var target_pos: Vector3 = wp["pos"]

	if hook == "enter_cabin" and wp_space == "world":
		target_pos = _get_bus_front_curb_world(bus)
		wp["pos"] = target_pos

	var root := c["rig"]["root"] as Node3D
	var pos := root.position
	var diff := target_pos - pos
	var dist := diff.length()
	var speed_scale := 1.45 if wp_space == "world" else 1.15
	var step := float(c["walk_speed"]) * speed_scale * delta

	if dist > 0.02:
		var move_yaw := atan2(diff.x, diff.z)
		c["current_yaw"] = _lerp_angle(float(c["current_yaw"]), move_yaw, 1.0 - exp(-12.0 * delta))
		root.rotation.y = float(c["current_yaw"])

	c["walk_phase"] = float(c["walk_phase"]) + delta * 7.8

	if dist <= maxf(0.08, step):
		root.position = target_pos
		wps.remove_at(0)
		if hook == "enter_cabin":
			_transition_into_cabin(c, bus)
		elif hook == "take_slot":
			_settle_into_slot(c, bus)
		elif hook == "exit_to_world":
			_transition_out_of_cabin(c, bus)
		elif hook == "despawn":
			c["disperse_timer"] = 1.0
	else:
		root.position = pos + diff * (step / dist)


func _transition_into_cabin(c: Dictionary, bus: Node3D) -> void:
	var seat_cap := get_seat_capacity(bus)
	var stand_cap := get_standing_capacity(bus)
	var alloc := allocate_cabin_slot(_occupied_seats, _occupied_stands, seat_cap, stand_cap)
	if str(alloc["kind"]) == "none":
		c["state"] = "waiting"
		c["anim_state"] = "idle_wait"
		c["waiting_stage_index"] = _exchange_stage_index if _exchange_stage_index >= 0 else int(c["origin_stage_index"])
		c["waypoints"] = []
		return

	var slot_idx := int(alloc["slot_index"])
	var kind := str(alloc["kind"])
	var anchor: Dictionary
	if kind == "seated":
		_occupied_seats[slot_idx] = true
		c["seat_slot"] = slot_idx
		c["stand_slot"] = -1
		var seats: Array[Dictionary] = bus.get_cabin_seat_anchors() if bus.has_method("get_cabin_seat_anchors") else []
		anchor = seats[slot_idx] if slot_idx < seats.size() else {"pos": Vector3(0.0, 1.04, 0.0), "yaw": 0.0}
	else:
		_occupied_stands[slot_idx] = true
		c["stand_slot"] = slot_idx
		c["seat_slot"] = -1
		var stands: Array[Dictionary] = bus.get_cabin_stand_anchors() if bus.has_method("get_cabin_stand_anchors") else []
		anchor = stands[slot_idx] if slot_idx < stands.size() else {"pos": Vector3(0.0, 1.04, 0.0), "yaw": 0.0, "grab_hand": "right"}
		c["grab_hand"] = str(anchor.get("grab_hand", "right"))

	var root := c["rig"]["root"] as Node3D
	var cabin_root: Node3D = bus.get("cabin_passengers_root") if "cabin_passengers_root" in bus else null
	if cabin_root == null:
		cabin_root = bus
	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	cabin_root.add_child(root)
	c["space"] = "cabin"

	var wps_dict: Dictionary = bus.get_cabin_waypoints() if bus.has_method("get_cabin_waypoints") else {}
	var front_thresh: Vector3 = wps_dict.get("front_door_threshold", Vector3(1.12, 0.54, 2.85))
	var front_aisle: Vector3 = wps_dict.get("front_aisle_entry", Vector3(0.06, 1.04, 2.85))
	root.position = front_thresh
	c["current_yaw"] = -PI * 0.5
	root.rotation.y = float(c["current_yaw"])

	if not bool(c["paid_fare"]):
		c["paid_fare"] = true
		var fare_kes := int(c["fare_kes"])
		var dest_idx := int(c["dest_stage_index"])
		_exchange_boarded_count += 1
		_exchange_completed_count += 1
		_exchange_fares_collected += fare_kes
		passenger_boarded.emit(fare_kes, dest_idx)

	var slot_pos: Vector3 = anchor["pos"]
	c["waypoints"] = [
		{"pos": front_aisle, "space": "cabin", "hook": ""},
		{"pos": Vector3(0.06, slot_pos.y, slot_pos.z), "space": "cabin", "hook": ""},
		{"pos": slot_pos, "space": "cabin", "hook": "take_slot"},
	]


func _settle_into_slot(c: Dictionary, bus: Node3D) -> void:
	var root := c["rig"]["root"] as Node3D
	var s_slot := int(c["seat_slot"])
	var st_slot := int(c["stand_slot"])
	if s_slot >= 0:
		var seats: Array[Dictionary] = bus.get_cabin_seat_anchors() if bus.has_method("get_cabin_seat_anchors") else []
		if s_slot < seats.size():
			var anchor := seats[s_slot]
			root.position = anchor["pos"]
			c["current_yaw"] = float(anchor["yaw"])
			root.rotation.y = float(c["current_yaw"])
		c["state"] = "seated"
		c["anim_state"] = "sit"
	elif st_slot >= 0:
		var stands: Array[Dictionary] = bus.get_cabin_stand_anchors() if bus.has_method("get_cabin_stand_anchors") else []
		if st_slot < stands.size():
			var anchor := stands[st_slot]
			root.position = anchor["pos"]
			c["current_yaw"] = float(anchor["yaw"])
			root.rotation.y = float(c["current_yaw"])
		c["state"] = "standing"
		c["anim_state"] = "stand_hold"
	c["waypoints"] = []


func _transition_out_of_cabin(c: Dictionary, bus: Node3D) -> void:
	var root := c["rig"]["root"] as Node3D
	var world_pos := root.global_position
	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	add_child(root)
	c["space"] = "world"
	root.position = Vector3(world_pos.x, 0.14, world_pos.z)

	var dest_idx := int(c["dest_stage_index"])
	_exchange_alighted_count += 1
	_exchange_completed_count += 1
	passenger_alighted.emit(dest_idx)

	if dest_idx >= 0 and dest_idx < _stage_anchors.size():
		var sa := _stage_anchors[dest_idx]
		var left_dir: Vector3 = sa["left_dir"]
		var fwd: Vector3 = sa["fwd"]
		var exit_target := Vector3(
			world_pos.x + left_dir.x * _rng.randf_range(2.6, 4.0) + fwd.x * _rng.randf_range(-2.5, 2.5),
			0.18,
			world_pos.z + left_dir.z * _rng.randf_range(2.6, 4.0) + fwd.z * _rng.randf_range(-2.5, 2.5)
		)
		c["waypoints"] = [{"pos": exit_target, "space": "world", "hook": "despawn"}]
	else:
		c["waypoints"] = []
		c["disperse_timer"] = 1.0


func _spawn_instant_cabin_passenger(bus: Node3D, origin_idx: int, dest_idx: int, preferred: String) -> void:
	var seat_cap := get_seat_capacity(bus)
	var stand_cap := get_standing_capacity(bus)
	var slot_idx := -1
	var kind := preferred

	if preferred == "seated":
		var alloc := allocate_cabin_slot(_occupied_seats, _occupied_stands, seat_cap, stand_cap)
		if str(alloc["kind"]) == "none":
			return
		kind = str(alloc["kind"])
		slot_idx = int(alloc["slot_index"])
	else:
		for i in range(stand_cap):
			if not _occupied_stands.has(i):
				slot_idx = i
				break
		if slot_idx < 0:
			return

	var anchor: Dictionary
	if kind == "seated":
		_occupied_seats[slot_idx] = true
		var seats: Array[Dictionary] = bus.get_cabin_seat_anchors() if bus.has_method("get_cabin_seat_anchors") else []
		if slot_idx >= seats.size():
			return
		anchor = seats[slot_idx]
	else:
		_occupied_stands[slot_idx] = true
		var stands: Array[Dictionary] = bus.get_cabin_stand_anchors() if bus.has_method("get_cabin_stand_anchors") else []
		if slot_idx >= stands.size():
			return
		anchor = stands[slot_idx]

	var rig := _create_commuter_rig()
	var root := rig["root"] as Node3D
	root.position = anchor["pos"]
	root.rotation.y = float(anchor["yaw"])

	var cabin_root: Node3D = bus.get("cabin_passengers_root") if "cabin_passengers_root" in bus else null
	if cabin_root == null:
		cabin_root = bus
	cabin_root.add_child(root)

	var entity := {
		"id": "pax-%d" % _id_seq,
		"state": kind,
		"anim_state": "sit" if kind == "seated" else "stand_hold",
		"origin_stage_index": origin_idx,
		"dest_stage_index": dest_idx,
		"seat_slot": slot_idx if kind == "seated" else -1,
		"stand_slot": slot_idx if kind == "standing" else -1,
		"grab_hand": str(anchor.get("grab_hand", "right")),
		"fare_kes": compute_commuter_fare(origin_idx, dest_idx, maxi(2, _stage_anchors.size()), 100.0, _rng),
		"paid_fare": true,
		"rig": rig,
		"walk_phase": _rng.randf() * TAU,
		"idle_seed": _rng.randf() * 100.0,
		"walk_speed": _rng.randf_range(1.55, 1.90),
		"space": "cabin",
		"waypoints": [],
		"current_yaw": float(anchor["yaw"]),
		"waiting_stage_index": -1,
		"disperse_timer": 0.0,
	}
	_id_seq += 1
	_apply_pose(entity, 0.0, 0.0, 0.0)
	_commuters.append(entity)


func _populate_all_stage_queues() -> void:
	for s in range(_stage_anchors.size()):
		_populate_stage_queue(s, _rng.randi_range(7, 10))


func _populate_stage_queue(stage_idx: int, count: int) -> void:
	if stage_idx < 0 or stage_idx >= _stage_anchors.size():
		return
	var anchor := _stage_anchors[stage_idx]
	var existing := get_waiting_count_at_stage(stage_idx)
	var to_spawn := maxi(0, count - existing)
	var origin: Vector3 = anchor["platform_origin"]
	var fwd: Vector3 = anchor["fwd"]
	var left_dir: Vector3 = anchor["left_dir"]
	var stage_count := maxi(2, _stage_anchors.size())

	for i in range(to_spawn):
		var slot_idx := existing + i
		var is_bench := (slot_idx < 3)
		var along := 0.0
		var lateral := 0.0
		var face_yaw := atan2(-left_dir.x, -left_dir.z)

		if is_bench:
			along = -2.1 + float(slot_idx) * 2.1 + _rng.randf_range(-0.09, 0.09)
			lateral = 0.52
			face_yaw += _rng.randf_range(-0.07, 0.07)
		else:
			var q_idx := slot_idx - 3
			along = 3.9 - float(q_idx) * 1.12 + _rng.randf_range(-0.07, 0.07)
			lateral = -1.06 + (-0.14 if (q_idx % 2 == 0) else 0.14)
			face_yaw += _rng.randf_range(-0.12, 0.12)

		var world_pos := origin + fwd * along + left_dir * lateral
		var rig := _create_commuter_rig()
		var root := rig["root"] as Node3D
		root.position = world_pos
		root.rotation.y = face_yaw
		add_child(root)

		var dest_idx := pick_destination_stage_index(stage_idx, stage_count, _rng)
		var entity := {
			"id": "pax-%d" % _id_seq,
			"state": "waiting",
			"anim_state": "sit" if is_bench else "idle_wait",
			"origin_stage_index": stage_idx,
			"dest_stage_index": dest_idx,
			"seat_slot": -1,
			"stand_slot": -1,
			"grab_hand": "right",
			"fare_kes": compute_commuter_fare(stage_idx, dest_idx, stage_count, 100.0, _rng),
			"paid_fare": false,
			"rig": rig,
			"walk_phase": _rng.randf() * TAU,
			"idle_seed": _rng.randf() * 100.0,
			"walk_speed": _rng.randf_range(1.55, 1.90),
			"space": "world",
			"waypoints": [],
			"current_yaw": face_yaw,
			"waiting_stage_index": stage_idx,
			"disperse_timer": 0.0,
		}
		_id_seq += 1
		_apply_pose(entity, 0.0, 0.0, 0.0)
		_commuters.append(entity)


func _clear_all_commuters() -> void:
	for c in _commuters:
		var root := c["rig"]["root"] as Node3D
		if root != null and is_instance_valid(root):
			root.queue_free()
	_commuters.clear()
	_occupied_seats.clear()
	_occupied_stands.clear()
	_reset_exchange_state()


func _reset_exchange_state() -> void:
	_exchange_stage_index = -1
	_exchange_phase = "idle"
	_exchange_stagger_timer = 0.0
	_exchange_total_planned = 0
	_exchange_completed_count = 0
	_exchange_boarded_count = 0
	_exchange_alighted_count = 0
	_exchange_fares_collected = 0


func _get_bus_front_curb_world(bus: Node3D) -> Vector3:
	var wps_dict: Dictionary = bus.get_cabin_waypoints() if bus.has_method("get_cabin_waypoints") else {}
	var front_curb: Vector3 = wps_dict.get("front_curb_outside", Vector3(2.05, 0.0, 2.85))
	var w := bus.global_transform * front_curb
	w.y = 0.08
	return w


func _apply_pose(c: Dictionary, world_time: float, accel_mps2: float, steer_angle: float) -> void:
	var r: Dictionary = c["rig"]
	var pelvis := r["pelvis"] as Node3D
	var torso := r["torso"] as Node3D
	var head := r["head"] as Node3D
	var l_hip := r["left_hip"] as Node3D
	var r_hip := r["right_hip"] as Node3D
	var l_knee := r["left_knee"] as Node3D
	var r_knee := r["right_knee"] as Node3D
	var l_sh := r["left_shoulder"] as Node3D
	var r_sh := r["right_shoulder"] as Node3D
	var shadow := r["shadow"] as Node3D
	var skirt := r["skirt"] as Node3D

	var anim_state := str(c["anim_state"])
	var t := world_time + float(c["idle_seed"])

	if anim_state == "sit":
		pelvis.position = Vector3(0.0, 0.56, -0.05)
		pelvis.rotation = Vector3.ZERO
		l_hip.rotation = Vector3(-1.42, 0.04, 0.0)
		r_hip.rotation = Vector3(-1.42, -0.04, 0.0)
		l_knee.rotation = Vector3(1.42, 0.0, 0.0)
		r_knee.rotation = Vector3(1.42, 0.0, 0.0)
		if skirt != null:
			skirt.rotation.x = -0.78
			skirt.position = Vector3(0.0, -0.14, 0.16)
		var pitch_sway := clampf(-accel_mps2 * 0.012, -0.14, 0.14)
		var roll_sway := clampf(steer_angle * 0.18, -0.10, 0.10)
		torso.rotation = Vector3(pitch_sway, 0.0, roll_sway)
		l_sh.rotation = Vector3(-0.55, 0.0, 0.08)
		r_sh.rotation = Vector3(-0.55, 0.0, -0.08)
		head.rotation = Vector3(0.03, sin(t * 0.55) * 0.16, 0.0)
		shadow.position = Vector3(0.0, 0.014, 0.22)
		return

	if skirt != null:
		skirt.rotation.x = 0.0
		skirt.position = Vector3(0.0, -0.24, 0.0)
	shadow.position = Vector3(0.0, 0.014, 0.0)

	if anim_state == "walk":
		var wp := float(c["walk_phase"])
		var s := sin(wp)
		var bounce := absf(cos(wp)) * 0.032
		pelvis.position = Vector3(0.0, 0.90 + bounce, 0.0)
		pelvis.rotation = Vector3(0.0, s * 0.06, 0.0)
		torso.rotation = Vector3(0.05, -s * 0.07, 0.0)
		l_hip.rotation = Vector3(s * 0.54, 0.0, 0.0)
		r_hip.rotation = Vector3(-s * 0.54, 0.0, 0.0)
		l_knee.rotation = Vector3(maxf(0.0, -s * 0.62), 0.0, 0.0)
		r_knee.rotation = Vector3(maxf(0.0, s * 0.62), 0.0, 0.0)
		l_sh.rotation = Vector3(-s * 0.44, 0.0, 0.06)
		r_sh.rotation = Vector3(s * 0.44, 0.0, -0.06)
		head.rotation = Vector3.ZERO
		return

	if anim_state == "stand_hold":
		var pitch_sway := clampf(-accel_mps2 * 0.018, -0.18, 0.18)
		var roll_sway := clampf(steer_angle * 0.22, -0.12, 0.12)
		pelvis.position = Vector3(0.0, 0.90 + sin(t * 2.1) * 0.008, 0.0)
		pelvis.rotation = Vector3.ZERO
		torso.rotation = Vector3(pitch_sway, 0.0, roll_sway)
		l_hip.rotation = Vector3(0.04, 0.06, 0.04)
		r_hip.rotation = Vector3(-0.04, -0.06, -0.04)
		l_knee.rotation = Vector3(0.04, 0.0, 0.0)
		r_knee.rotation = Vector3(0.04, 0.0, 0.0)
		if str(c["grab_hand"]) == "right":
			r_sh.rotation = Vector3(-2.35, 0.0, -0.18)
			l_sh.rotation = Vector3(0.06, 0.0, 0.08)
		else:
			l_sh.rotation = Vector3(-2.35, 0.0, 0.18)
			r_sh.rotation = Vector3(0.06, 0.0, -0.08)
		head.rotation = Vector3(0.0, sin(t * 0.65) * 0.18, 0.0)
		return

	# idle_wait
	var breathe := sin(t * 1.8) * 0.01
	pelvis.position = Vector3(0.0, 0.90 + breathe, 0.0)
	pelvis.rotation = Vector3(0.0, 0.0, sin(t * 0.7) * 0.02)
	torso.rotation = Vector3(0.0, sin(t * 0.5) * 0.05, 0.0)
	l_hip.rotation = Vector3(0.02, 0.04, 0.03)
	r_hip.rotation = Vector3(-0.02, -0.04, -0.03)
	l_knee.rotation = Vector3(0.02, 0.0, 0.0)
	r_knee.rotation = Vector3(0.02, 0.0, 0.0)
	l_sh.rotation = Vector3(0.04, 0.0, 0.08)
	r_sh.rotation = Vector3(0.04, 0.0, -0.08)
	head.rotation = Vector3(0.0, sin(t * 0.9) * 0.24, 0.0)


func _ensure_shared_pool() -> void:
	if _pool_ready:
		return
	_pool_ready = true

	_head_mesh = SphereMesh.new()
	_head_mesh.radius = 0.115
	_head_mesh.height = 0.24
	_head_mesh.radial_segments = 8
	_head_mesh.rings = 5

	_torso_mesh = BoxMesh.new()
	_torso_mesh.size = Vector3(0.36, 0.48, 0.22)

	_pelvis_mesh = BoxMesh.new()
	_pelvis_mesh.size = Vector3(0.30, 0.16, 0.20)

	_skirt_mesh = BoxMesh.new()
	_skirt_mesh.size = Vector3(0.34, 0.52, 0.26)

	_thigh_mesh = CapsuleMesh.new()
	_thigh_mesh.radius = 0.065
	_thigh_mesh.height = 0.38
	_thigh_mesh.radial_segments = 6
	_thigh_mesh.rings = 2

	_shin_mesh = CapsuleMesh.new()
	_shin_mesh.radius = 0.052
	_shin_mesh.height = 0.38
	_shin_mesh.radial_segments = 6
	_shin_mesh.rings = 2

	_arm_mesh = CapsuleMesh.new()
	_arm_mesh.radius = 0.042
	_arm_mesh.height = 0.46
	_arm_mesh.radial_segments = 6
	_arm_mesh.rings = 2

	_backpack_mesh = BoxMesh.new()
	_backpack_mesh.size = Vector3(0.26, 0.36, 0.14)

	_briefcase_mesh = BoxMesh.new()
	_briefcase_mesh.size = Vector3(0.08, 0.26, 0.34)

	_shadow_mesh = QuadMesh.new()
	_shadow_mesh.size = Vector2(0.72, 0.72)

	for c: Color in [Color(0.30, 0.18, 0.10), Color(0.36, 0.22, 0.13), Color(0.25, 0.14, 0.08), Color(0.42, 0.26, 0.16)]:
		_skin_mats.append(_make_mat(c, 0.75))

	for c: Color in [
		Color(0.91, 0.89, 0.85), Color(0.17, 0.40, 0.61), Color(0.79, 0.33, 0.17), Color(0.18, 0.49, 0.35),
		Color(0.85, 0.64, 0.16), Color(0.55, 0.20, 0.31), Color(0.15, 0.18, 0.23), Color(0.78, 0.27, 0.21),
	]:
		_top_mats.append(_make_mat(c, 0.78))

	for c: Color in [Color(0.11, 0.13, 0.17), Color(0.18, 0.20, 0.24), Color(0.29, 0.26, 0.22), Color(0.15, 0.20, 0.29)]:
		_bottom_mats.append(_make_mat(c, 0.85))

	for c: Color in [Color(0.13, 0.15, 0.19), Color(0.43, 0.23, 0.13), Color(0.55, 0.14, 0.16), Color(0.15, 0.29, 0.24)]:
		_bag_mats.append(_make_mat(c, 0.65))

	_shoe_mat = _make_mat(Color(0.09, 0.09, 0.10), 0.60)
	_hair_mat = _make_mat(Color(0.08, 0.07, 0.07), 0.92)

	var grad := Gradient.new()
	grad.set_color(0, Color(0.0, 0.0, 0.0, 0.55))
	grad.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.width = 32
	grad_tex.height = 32
	grad_tex.fill = GradientTexture2D.FILL_RADIAL
	grad_tex.fill_from = Vector2(0.5, 0.5)
	grad_tex.fill_to = Vector2(0.5, 0.0)
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.albedo_texture = grad_tex
	_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


func _create_commuter_rig() -> Dictionary:
	var root := Node3D.new()
	var height_scale := _rng.randf_range(0.94, 1.06)
	root.scale = Vector3.ONE * height_scale

	var shadow := MeshInstance3D.new()
	shadow.mesh = _shadow_mesh
	shadow.material_override = _shadow_mat
	shadow.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	shadow.position = Vector3(0.0, 0.014, 0.0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shadow)

	var skin_mat := _skin_mats[_rng.randi() % _skin_mats.size()]
	var top_mat := _top_mats[_rng.randi() % _top_mats.size()]
	var is_dress := (_rng.randf() < 0.22)
	var bottom_mat := top_mat if is_dress else _bottom_mats[_rng.randi() % _bottom_mats.size()]
	var bag_mat := _bag_mats[_rng.randi() % _bag_mats.size()]
	var prop_roll := _rng.randf()

	var pelvis := Node3D.new()
	pelvis.position = Vector3(0.0, 0.90, 0.0)
	root.add_child(pelvis)

	var pelvis_mi := _make_mi(_pelvis_mesh, bottom_mat, Vector3(0.0, 0.02, 0.0))
	pelvis.add_child(pelvis_mi)

	var skirt_mi: MeshInstance3D = null
	if is_dress:
		skirt_mi = _make_mi(_skirt_mesh, top_mat, Vector3(0.0, -0.24, 0.0))
		pelvis.add_child(skirt_mi)

	var torso := Node3D.new()
	torso.position = Vector3(0.0, 0.08, 0.0)
	pelvis.add_child(torso)
	torso.add_child(_make_mi(_torso_mesh, top_mat, Vector3(0.0, 0.24, 0.0)))

	if prop_roll < 0.30:
		torso.add_child(_make_mi(_backpack_mesh, bag_mat, Vector3(0.0, 0.26, -0.17)))

	var head := Node3D.new()
	head.position = Vector3(0.0, 0.48, 0.0)
	torso.add_child(head)
	head.add_child(_make_mi(_head_mesh, skin_mat, Vector3(0.0, 0.18, 0.0)))

	var left_shoulder := Node3D.new()
	left_shoulder.position = Vector3(0.22, 0.44, 0.0)
	torso.add_child(left_shoulder)
	left_shoulder.add_child(_make_mi(_arm_mesh, top_mat, Vector3(0.0, -0.22, 0.0)))
	if prop_roll >= 0.30 and prop_roll < 0.55:
		left_shoulder.add_child(_make_mi(_briefcase_mesh, bag_mat, Vector3(0.04, -0.54, 0.02)))

	var right_shoulder := Node3D.new()
	right_shoulder.position = Vector3(-0.22, 0.44, 0.0)
	torso.add_child(right_shoulder)
	right_shoulder.add_child(_make_mi(_arm_mesh, top_mat, Vector3(0.0, -0.22, 0.0)))

	var leg_mat := skin_mat if is_dress else bottom_mat
	var left_hip := Node3D.new()
	left_hip.position = Vector3(0.09, -0.04, 0.0)
	pelvis.add_child(left_hip)
	left_hip.add_child(_make_mi(_thigh_mesh, leg_mat, Vector3(0.0, -0.20, 0.0)))
	var left_knee := Node3D.new()
	left_knee.position = Vector3(0.0, -0.41, 0.0)
	left_hip.add_child(left_knee)
	left_knee.add_child(_make_mi(_shin_mesh, leg_mat, Vector3(0.0, -0.20, 0.0)))

	var right_hip := Node3D.new()
	right_hip.position = Vector3(-0.09, -0.04, 0.0)
	pelvis.add_child(right_hip)
	right_hip.add_child(_make_mi(_thigh_mesh, leg_mat, Vector3(0.0, -0.20, 0.0)))
	var right_knee := Node3D.new()
	right_knee.position = Vector3(0.0, -0.41, 0.0)
	right_hip.add_child(right_knee)
	right_knee.add_child(_make_mi(_shin_mesh, leg_mat, Vector3(0.0, -0.20, 0.0)))

	return {
		"root": root,
		"shadow": shadow,
		"pelvis": pelvis,
		"torso": torso,
		"head": head,
		"skirt": skirt_mi,
		"left_hip": left_hip,
		"right_hip": right_hip,
		"left_knee": left_knee,
		"right_knee": right_knee,
		"left_shoulder": left_shoulder,
		"right_shoulder": right_shoulder,
	}


func _make_mi(mesh_res: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh_res
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _make_mat(col: Color, rough: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	return mat


static func _lerp_angle(current: float, target: float, factor: float) -> float:
	var diff := wrapf(target - current, -PI, PI)
	return current + diff * factor


static func allocate_cabin_slot(occupied_seats: Dictionary, occupied_stands: Dictionary, seat_cap: int, stand_cap: int) -> Dictionary:
	for i in range(seat_cap):
		if not occupied_seats.has(i):
			return {"kind": "seated", "slot_index": i}
	for i in range(stand_cap):
		if not occupied_stands.has(i):
			return {"kind": "standing", "slot_index": i}
	return {"kind": "none", "slot_index": -1}


static func pick_destination_stage_index(origin_idx: int, stage_count: int, rng: RandomNumberGenerator) -> int:
	var safe_count := maxi(2, stage_count)
	var hops := rng.randi_range(1, safe_count - 1)
	return (origin_idx + hops) % safe_count


static func compute_commuter_fare(origin_idx: int, dest_idx: int, stage_count: int, comfort_rating: float, rng: RandomNumberGenerator) -> int:
	var safe_count := maxi(2, stage_count)
	var hops := posmod(dest_idx - origin_idx, safe_count)
	if hops == 0:
		hops = 1
	var base := 50.0 + float(mini(35, (hops - 1) * 12)) + float(rng.randi_range(0, 15))
	var comfort_factor := 1.0 if comfort_rating >= 80.0 else (0.92 if comfort_rating >= 50.0 else 0.82)
	var rounded := int(round((base * comfort_factor) / 5.0)) * 5
	return clampi(rounded, 50, 100)


static func step_passenger_comfort(
	current_comfort: float,
	decel_mps2: float,
	speed_kmh: float,
	onboard_count: int,
	doors_open: bool,
	throttle_input: float,
	is_exchanging: bool,
	delta: float
) -> Dictionary:
	var comfort := current_comfort
	var harsh_braking := false
	var doors_open_pullaway := false

	if doors_open and throttle_input > 0.1 and (onboard_count > 0 or is_exchanging):
		comfort -= 14.0 * delta + 2.5
		doors_open_pullaway = true
	elif onboard_count > 0 and speed_kmh > 10.0 and decel_mps2 > 7.2:
		var severity := minf(2.5, (decel_mps2 - 7.2) / 3.2)
		comfort -= (8.0 + severity * 9.0) * delta
		harsh_braking = true
	elif onboard_count > 0 and speed_kmh > 2.0 and speed_kmh <= 52.0:
		comfort += 1.4 * delta
	elif onboard_count == 0:
		comfort += 2.2 * delta

	return {
		"comfort_rating": clampf(comfort, 0.0, 100.0),
		"harsh_braking": harsh_braking,
		"doors_open_pullaway": doors_open_pullaway,
	}
