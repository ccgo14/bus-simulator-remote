# Shared Interface Contract — Nairobi Route 33 Bus Simulator

- General: Godot 4.7.2 GDScript, typed where easy. NO `class_name` declarations (avoid global class cache issues). All `res://` paths lowercase. No external assets. Every script must parse with zero errors. Use `get_tree().get_first_node_in_group(...)` to find other systems; always null-check (scenes must run standalone if a peer is missing).

- SaveManager (autoload `/root/SaveManager`, `scripts/save_manager.gd`, extends `Node`):
  - `const SAVE_PATH := "user://nairobi_bus_ledger.json"`; `var save_path := SAVE_PATH` (test may override).
  - `var data: Dictionary` keys: `lifetime_kes_earned:int, best_shift_kes:int, total_passengers_carried:int, completed_loops:int, shifts:Array` (each shift Dict: `date:String, shift_time:String, gross_fares:int, fuel_spent:int, ntsa_fines:int, net_kes:int, passengers:int, loops:int`; keep last 10, newest first).
  - `var selected_shift_time: String = "daylight"` (`"daylight"`|`"sunset"`|`"night"`), set by main menu, read by world.
  - funcs: `load_ledger() -> void` (called in `_ready`; tolerant of missing/corrupt file), `save_ledger() -> bool`, `record_shift(gross:int, fuel:int, fines:int, passengers:int, loops:int) -> Dictionary` (computes `net = gross - fuel - fines`, updates totals/best, prepends, trims to 10, saves, returns shift dict), `get_stats() -> Dictionary`, `get_recent_shifts() -> Array`, `reset_ledger()`.

- Bus (`scenes/bus.tscn` root `VehicleBody3D` named `"Bus"`, `scripts/bus_controller.gd`, adds itself to group `"player_bus"`). Front faces local **+Z**; left side (curb/door side, Kenya drives on the left) is local **+X**.
  - Public members: `speed_kmh:float` (read), `gear:String` (`"D"`|`"N"`|`"R"`), `fuel_percent:float` 0–100, `doors_open:bool`, `handbrake_on:bool`, `passengers_onboard:int`, `max_passengers:int = 40`, `lights_on:bool`.
  - Funcs: `refuel(amount_percent: float) -> float` (returns percent actually added), `set_lights_enabled(on: bool)`, `toggle_doors()`.
  - Signals: `doors_toggled(open: bool)`, `horn_pressed`.
  - Reads Input actions only (`throttle`, `brake_reverse`, `steer_left`, `steer_right`, `handbrake`, `toggle_doors`, `switch_camera`, `horn`).
  - Audio: `AudioStreamGenerator` playback must guard `get_frames_available()` and null playback (headless uses dummy audio driver).
  - Owns its two cameras and makes the chase camera `current` on `_ready`.

- World/Route (`scenes/world.tscn` root `Node3D` `"World"` with `scripts/route_manager.gd`, group `"route_manager"`). Geometry generated in code in `_ready`. Loads bus via `load("res://scenes/bus.tscn")` and HUD via `load("res://scenes/hud.tscn")` at runtime (if file exists via `ResourceLoader.exists`) and adds them as children `"Bus"` and `"HUD"`; places bus at loop start on the left lane, facing travel direction; calls `bus.set_lights_enabled(SaveManager.selected_shift_time != "daylight")`. Child node `"TrafficManager"` (`scripts/traffic_manager.gd`, group `"traffic_manager"`).
  - Route public: `speed_limit_kmh:int = 50`, `gross_fares:int`, `fines:int`, `fuel_spent:int`, `total_passengers_carried:int`, `completed_loops:int`, `active_stage_index:int`, `STAGE_NAMES:Array[String]` (the 5 names).
  - Funcs: `get_net_kes()->int`, `get_active_stage_name()->String`, `get_active_stage_distance()->float` (m from bus), `get_active_stage_position()->Vector3`, `get_road_polyline()->PackedVector2Array` (loop centerline in world X/Z), `get_road_width()->float`, `get_map_bounds()->Rect2` (X/Z), `end_shift()->Dictionary` (calls `SaveManager.record_shift` and returns it), `restart_shift()` (unpause + `reload_current_scene`).
  - Signals: `fine_issued(reason:String, amount:int)`, `fare_collected(amount:int, passengers:int)`, `stage_changed(index:int, stage_name:String)`, `status_message(text:String)`.
  - Fuel bay: refills 10%/s while bus stopped (<1 km/h) + handbrake in bay; charges 15 KES per percent added into `fuel_spent`.
  - Boarding: inside active stage `Area3D`, speed<1, handbrake on, doors open -> over 3 s unload some + board 5–15 (capped by `max_passengers`), 50–100 KES each -> `gross_fares`; advance to next stage; after stage 5 wrap to 1 and `completed_loops += 1`.
  - Fines: 500 KES for >50 km/h in either of 2 radar zones (cooldown per zone pass) and for crossing an intersection stop line on red; emit `fine_issued`.

- Traffic: `traffic_manager.get_car_positions() -> Array` (`Vector3`), `get_car_count()->int`; cars in group `"traffic_car"`; traffic lights expose `is_red()` and are in group `"traffic_light"`. 12 s cycle (green 5, yellow 2, red 5 per direction).

- HUD (`scenes/hud.tscn` root `CanvasLayer`, `scripts/hud.gd`, `process_mode = PROCESS_MODE_ALWAYS`). Polls bus + route via groups each frame; connects to route signals for red fine alert. Pause: `get_tree().paused = true`. End Shift -> `route.end_shift()` then unpause and `change_scene_to_file("res://scenes/main_menu.tscn")`. Touch overlay buttons call `Input.action_press`/`action_release`; auto-show if `DisplayServer.is_touchscreen_available()`.

- Main menu: sets `SaveManager.selected_shift_time` then `change_scene_to_file("res://scenes/world.tscn")`.

- Validation each worker may run on its own files: `.\.tools\godot\godot.exe --headless --check-only --script res://scripts/<file>.gd` and for scenes a short smoke run. Don't run the full export.
