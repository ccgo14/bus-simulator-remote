extends Node

const SAVE_PATH := "user://nairobi_bus_ledger.json"
const VALID_SHIFT_TIMES: Array[String] = ["daylight", "sunset", "night"]

var save_path: String = SAVE_PATH
var selected_shift_time: String = "daylight"
var data: Dictionary = {}


func _ready() -> void:
	load_ledger()


func _default_data() -> Dictionary:
	return {
		"lifetime_kes_earned": 0,
		"best_shift_kes": 0,
		"total_passengers_carried": 0,
		"completed_loops": 0,
		"shifts": [],
		"selected_shift_time": "daylight",
		"graphics_quality": "high",
		"master_volume": 0.85,
		"engine_volume": 0.80,
		"audio_muted": false,
	}


func _normalize_shift_time(raw: String) -> String:
	var lower := raw.to_lower()
	if lower in VALID_SHIFT_TIMES:
		return lower
	return "daylight"


func _format_datetime_now() -> String:
	var dt := Time.get_datetime_string_from_system(false, true).replace("T", " ")
	if dt.length() >= 16:
		return dt.substr(0, 16)
	return dt


func load_ledger() -> void:
	data = _default_data()
	if not FileAccess.file_exists(save_path):
		selected_shift_time = "daylight"
		apply_audio_settings()
		return

	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		selected_shift_time = "daylight"
		apply_audio_settings()
		return

	var text := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK:
		selected_shift_time = "daylight"
		apply_audio_settings()
		return
	if not (json.data is Dictionary):
		selected_shift_time = "daylight"
		apply_audio_settings()
		return

	var parsed: Dictionary = json.data
	data["lifetime_kes_earned"] = int(parsed.get("lifetime_kes_earned", 0))
	data["best_shift_kes"] = int(parsed.get("best_shift_kes", 0))
	data["total_passengers_carried"] = int(parsed.get("total_passengers_carried", 0))
	data["completed_loops"] = int(parsed.get("completed_loops", 0))

	var saved_shift := _normalize_shift_time(str(parsed.get("selected_shift_time", "daylight")))
	data["selected_shift_time"] = saved_shift
	selected_shift_time = saved_shift

	var gq := str(parsed.get("graphics_quality", "high")).to_lower()
	data["graphics_quality"] = gq if (gq == "low" or gq == "high") else "high"
	data["master_volume"] = clampf(float(parsed.get("master_volume", 0.85)), 0.0, 1.0)
	data["engine_volume"] = clampf(float(parsed.get("engine_volume", 0.80)), 0.0, 1.0)
	data["audio_muted"] = bool(parsed.get("audio_muted", false))

	var loaded_shifts: Array = []
	var raw_shifts: Variant = parsed.get("shifts", [])
	if raw_shifts is Array:
		for entry: Variant in raw_shifts:
			if entry is Dictionary:
				loaded_shifts.append(_sanitize_shift(entry))
				if loaded_shifts.size() >= 10:
					break
	data["shifts"] = loaded_shifts
	apply_audio_settings()


func _sanitize_shift(entry: Dictionary) -> Dictionary:
	var gross := int(entry.get("gross_fares", 0))
	var fuel := int(entry.get("fuel_spent", 0))
	var fines := int(entry.get("ntsa_fines", 0))
	var net := int(entry["net_kes"]) if entry.has("net_kes") else (gross - fuel - fines)
	return {
		"date": str(entry.get("date", "")),
		"shift_time": _normalize_shift_time(str(entry.get("shift_time", "daylight"))),
		"gross_fares": gross,
		"fuel_spent": fuel,
		"ntsa_fines": fines,
		"net_kes": net,
		"passengers": int(entry.get("passengers", 0)),
		"loops": int(entry.get("loops", 0)),
	}


func save_ledger() -> bool:
	var base_dir := save_path.get_base_dir()
	if not base_dir.is_empty() and base_dir != "user://" and base_dir != "res://":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base_dir))

	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false

	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


func get_selected_shift_time() -> String:
	selected_shift_time = _normalize_shift_time(selected_shift_time)
	return selected_shift_time


func set_selected_shift_time(shift_time: String) -> void:
	var normalized := _normalize_shift_time(shift_time)
	selected_shift_time = normalized
	if data.is_empty():
		data = _default_data()
	data["selected_shift_time"] = normalized
	save_ledger()


func record_shift(gross: int, fuel: int, fines: int, passengers: int, loops: int) -> Dictionary:
	if data.is_empty():
		data = _default_data()

	var normalized_shift := _normalize_shift_time(selected_shift_time)
	selected_shift_time = normalized_shift
	data["selected_shift_time"] = normalized_shift

	var net: int = gross - fuel - fines
	var shift := {
		"date": _format_datetime_now(),
		"shift_time": normalized_shift,
		"gross_fares": gross,
		"fuel_spent": fuel,
		"ntsa_fines": fines,
		"net_kes": net,
		"passengers": passengers,
		"loops": loops,
	}

	data["lifetime_kes_earned"] = int(data.get("lifetime_kes_earned", 0)) + net
	data["best_shift_kes"] = maxi(int(data.get("best_shift_kes", 0)), net)
	data["total_passengers_carried"] = int(data.get("total_passengers_carried", 0)) + passengers
	data["completed_loops"] = int(data.get("completed_loops", 0)) + loops

	var shifts: Array = []
	var existing: Variant = data.get("shifts", [])
	if existing is Array:
		shifts = existing.duplicate()
	shifts.push_front(shift)
	if shifts.size() > 10:
		shifts.resize(10)
	data["shifts"] = shifts

	save_ledger()
	return shift


func get_stats() -> Dictionary:
	return {
		"lifetime_kes_earned": int(data.get("lifetime_kes_earned", 0)),
		"best_shift_kes": int(data.get("best_shift_kes", 0)),
		"total_passengers_carried": int(data.get("total_passengers_carried", 0)),
		"completed_loops": int(data.get("completed_loops", 0)),
	}


func get_recent_shifts() -> Array:
	var shifts: Variant = data.get("shifts", [])
	if shifts is Array:
		return shifts.duplicate(true)
	return []


func reset_ledger() -> void:
	var preserved_shift := get_selected_shift_time()
	var preserved_gfx := get_graphics_quality()
	var preserved_mv := get_master_volume()
	var preserved_ev := get_engine_volume()
	var preserved_mute := is_audio_muted()
	data = _default_data()
	data["selected_shift_time"] = preserved_shift
	data["graphics_quality"] = preserved_gfx
	data["master_volume"] = preserved_mv
	data["engine_volume"] = preserved_ev
	data["audio_muted"] = preserved_mute
	selected_shift_time = preserved_shift
	save_ledger()
	apply_audio_settings()


func get_graphics_quality() -> String:
	var gq := str(data.get("graphics_quality", "high")).to_lower()
	return gq if (gq == "low" or gq == "high") else "high"


func set_graphics_quality(quality: String) -> void:
	var q := quality.to_lower()
	if q != "low" and q != "high":
		q = "high"
	if data.is_empty():
		data = _default_data()
	data["graphics_quality"] = q
	save_ledger()


func get_master_volume() -> float:
	return clampf(float(data.get("master_volume", 0.85)), 0.0, 1.0)


func set_master_volume(vol: float) -> void:
	if data.is_empty():
		data = _default_data()
	data["master_volume"] = clampf(vol, 0.0, 1.0)
	apply_audio_settings()
	save_ledger()


func get_engine_volume() -> float:
	return clampf(float(data.get("engine_volume", 0.80)), 0.0, 1.0)


func set_engine_volume(vol: float) -> void:
	if data.is_empty():
		data = _default_data()
	data["engine_volume"] = clampf(vol, 0.0, 1.0)
	apply_audio_settings()
	save_ledger()


func is_audio_muted() -> bool:
	return bool(data.get("audio_muted", false))


func toggle_audio_mute() -> bool:
	if data.is_empty():
		data = _default_data()
	var next_muted := not is_audio_muted()
	data["audio_muted"] = next_muted
	apply_audio_settings()
	save_ledger()
	return next_muted


func apply_audio_settings() -> void:
	var muted := is_audio_muted()
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		var mv := get_master_volume()
		AudioServer.set_bus_mute(master_idx, muted or mv <= 0.001)
		AudioServer.set_bus_volume_db(master_idx, linear_to_db(maxf(mv, 0.0001)))

	var engine_idx := AudioServer.get_bus_index("Engine")
	if engine_idx >= 0:
		var ev := get_engine_volume()
		AudioServer.set_bus_mute(engine_idx, muted or ev <= 0.001)
		AudioServer.set_bus_volume_db(engine_idx, linear_to_db(maxf(ev, 0.0001)))
