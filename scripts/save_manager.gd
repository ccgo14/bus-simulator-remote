extends Node

const SAVE_PATH := "user://nairobi_bus_ledger.json"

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
	}


func load_ledger() -> void:
	data = _default_data()
	if not FileAccess.file_exists(save_path):
		return

	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return

	var text := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(text) != OK:
		return
	if not (json.data is Dictionary):
		return

	var parsed: Dictionary = json.data
	data["lifetime_kes_earned"] = int(parsed.get("lifetime_kes_earned", 0))
	data["best_shift_kes"] = int(parsed.get("best_shift_kes", 0))
	data["total_passengers_carried"] = int(parsed.get("total_passengers_carried", 0))
	data["completed_loops"] = int(parsed.get("completed_loops", 0))

	var loaded_shifts: Array = []
	var raw_shifts: Variant = parsed.get("shifts", [])
	if raw_shifts is Array:
		for entry: Variant in raw_shifts:
			if entry is Dictionary:
				loaded_shifts.append(_sanitize_shift(entry))
				if loaded_shifts.size() >= 10:
					break
	data["shifts"] = loaded_shifts


func _sanitize_shift(entry: Dictionary) -> Dictionary:
	return {
		"date": str(entry.get("date", "")),
		"shift_time": str(entry.get("shift_time", "daylight")),
		"gross_fares": int(entry.get("gross_fares", 0)),
		"fuel_spent": int(entry.get("fuel_spent", 0)),
		"ntsa_fines": int(entry.get("ntsa_fines", 0)),
		"net_kes": int(entry.get("net_kes", 0)),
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


func record_shift(gross: int, fuel: int, fines: int, passengers: int, loops: int) -> Dictionary:
	if data.is_empty():
		data = _default_data()

	var net: int = gross - fuel - fines
	var shift := {
		"date": Time.get_datetime_string_from_system(false, true),
		"shift_time": selected_shift_time,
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
	data = _default_data()
	save_ledger()
