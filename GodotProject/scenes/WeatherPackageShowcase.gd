extends Node3D

## Downhill Racing 2027 — Interactive Weather, Volumetric Clouds, Wet Mud, Road Puddles & V2 Asset Showcase.
## Hotkeys: 1 Clear | 2 Overcast | 3 Wet Mud & Puddles | 4 Heavy Rainstorm | 5 Alpine Snow | 6 Valley Fog
##          M Cycle Map | C Cycle Camera
## Automated GPU QA capture:
##   godot --path GodotProject --windowed --resolution 1280x720 res://scenes/WeatherPackageShowcase.tscn -- --auto-capture <out_dir>

@onready var map_loader: MapLoader = $MapLoader
@onready var weather: WeatherSystem = $WeatherSystem
@onready var racer: RacerActorLOD = $RacerActorLOD
@onready var camera: Camera3D = $Camera3D
@onready var hud_label: Label = $HUD/Panel/StatusLabel
@onready var hud_panel: Control = $HUD/Panel

var map_order: PackedStringArray = PackedStringArray([
	"MAP-ARG-01", "MAP-BGD-02", "MAP-BRA-03", "MAP-IND-04", "MAP-ITA-05", "MAP-ENG-06"
])
var _map_idx: int = 0
var _cam_idx: int = 0
var _road_anchor: Vector3 = Vector3.ZERO
var _road_fwd: Vector3 = Vector3.FORWARD
var _road_right: Vector3 = Vector3.RIGHT
var _wp_idx: int = 12
var _auto_capture_dir: String = ""

func _ready() -> void:
	_parse_cli_args()
	_load_active_map("MAP-ARG-01")
	weather.set_follow_target(camera)
	_apply_camera_shot(0)
	_refresh_hud()
	if not _auto_capture_dir.is_empty():
		call_deferred("_run_auto_capture")

func _parse_cli_args() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--auto-capture" and i + 1 < args.size():
			_auto_capture_dir = args[i + 1]

func _load_active_map(map_id: String) -> void:
	if not map_loader.load_map(map_id):
		return
	# Pick scenic mid-mountain dirt/forest/meadow section (~46% down the mountain, below permanent snowline!)
	var wps: Array = map_loader.current_track_data.get("waypoints", [])
	_wp_idx = clampi(int(round(wps.size() * 0.46)), 12, max(12, wps.size() - 20))
	var pose := map_loader.get_waypoint_pose(_wp_idx)
	# Seat racer EXACTLY on the TrackRibbon surface at _wp_idx (no floating or sinking on sloped track!)
	_road_anchor = pose["pos"] + Vector3(0.0, 0.58, 0.0)
	_road_fwd = (pose["fwd"] as Vector3).normalized()
	_road_right = (pose["right"] as Vector3).normalized()
	var flat_fwd := Vector3(_road_fwd.x, 0.0, _road_fwd.z).normalized()
	if flat_fwd.length() < 0.1:
		flat_fwd = Vector3.FORWARD
	racer.global_position = _road_anchor
	racer.basis = Basis.looking_at(flat_fwd, Vector3.UP)
	var look_pose := map_loader.get_waypoint_pose(_wp_idx + 12)
	weather.set_valley_anchor(look_pose["pos"] + Vector3(0.0, -14.0, 0.0))

func _apply_camera_shot(idx: int) -> void:
	_cam_idx = idx % 3
	var cam_up_pose := map_loader.get_waypoint_pose(_wp_idx - 3)
	var cam_dn_pose := map_loader.get_waypoint_pose(_wp_idx + 8)
	var up_pos: Vector3 = cam_up_pose["pos"] + Vector3(0.0, 0.58, 0.0)
	var dn_pos: Vector3 = cam_dn_pose["pos"] + Vector3(0.0, 0.58, 0.0)
	var up_right: Vector3 = (cam_up_pose["right"] as Vector3).normalized()
	var flat_fwd := Vector3(_road_fwd.x, 0.0, _road_fwd.z).normalized()
	if _cam_idx == 0:
		# Wide downhill panorama framing dramatic volumetric cloud sky + towering peaks + curving road ribbon
		camera.global_position = up_pos + Vector3(0.0, 4.2, 0.0) + up_right * 1.4
		camera.look_at(dn_pos + Vector3(0.0, 14.0, 0.0), Vector3.UP)
		camera.fov = 68.0
	elif _cam_idx == 1:
		# Low grazing road shot proving wet mud texture, wheel-rut puddles w/ rain ripples & peaks ahead!
		camera.global_position = up_pos + Vector3(0.0, 1.45, 0.0) - up_right * 0.45
		camera.look_at(dn_pos + Vector3(0.0, 0.4, 0.0), Vector3.UP)
		camera.fov = 58.0
	else:
		# Hero close-up 3/4 of V2 Rider + V2 Bike grounded cleanly on sloped TrackRibbon via physics raycast!
		var rp := racer.global_position
		camera.global_position = rp - flat_fwd * 3.8 + _road_right * 2.0 + Vector3(0.0, 1.65, 0.0)
		camera.look_at(rp + Vector3(0.0, 0.82, 0.0), Vector3.UP)
		camera.fov = 50.0

func _ground_racer_to_road() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var q_center := PhysicsRayQueryParameters3D.create(racer.global_position + Vector3(0.0, 8.0, 0.0), racer.global_position + Vector3(0.0, -8.0, 0.0))
	var hit_c := space.intersect_ray(q_center)
	if not hit_c.is_empty():
		racer.global_position.y = (hit_c["position"] as Vector3).y
	# Align child rider & bike individually so neither hovers nor sinks on the banked/sloped trail!
	if racer.bike_root != null:
		var bp := racer.bike_root.global_position
		var hit_b := space.intersect_ray(PhysicsRayQueryParameters3D.create(bp + Vector3(0.0, 6.0, 0.0), bp + Vector3(0.0, -6.0, 0.0)))
		if not hit_b.is_empty():
			racer.bike_root.global_position.y = (hit_b["position"] as Vector3).y + 0.02
			var nrm := (hit_b["normal"] as Vector3).normalized()
			var b_fwd := -racer.bike_root.global_transform.basis.z
			var b_rgt := b_fwd.cross(nrm).normalized()
			var aligned_fwd := nrm.cross(b_rgt).normalized()
			racer.bike_root.global_transform.basis = Basis(b_rgt, nrm, -aligned_fwd)
	if racer.rider_root != null:
		var rdp := racer.rider_root.global_position
		var hit_r := space.intersect_ray(PhysicsRayQueryParameters3D.create(rdp + Vector3(0.0, 6.0, 0.0), rdp + Vector3(0.0, -6.0, 0.0)))
		if not hit_r.is_empty():
			racer.rider_root.global_position.y = (hit_r["position"] as Vector3).y + 0.01

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: weather.apply_preset("clear", false)
			KEY_2: weather.apply_preset("overcast", false)
			KEY_3: weather.apply_preset("wet_mud", false)
			KEY_4: weather.apply_preset("heavy_rain", false)
			KEY_5: weather.apply_preset("alpine_snow", false)
			KEY_6: weather.apply_preset("valley_fog", false)
			KEY_M:
				_map_idx = (_map_idx + 1) % map_order.size()
				_load_active_map(map_order[_map_idx])
				_apply_camera_shot(_cam_idx)
			KEY_C:
				_apply_camera_shot(_cam_idx + 1)
		_refresh_hud()

func _process(_delta: float) -> void:
	_refresh_hud()

func _refresh_hud() -> void:
	if hud_label == null:
		return
	hud_label.text = "DOWNHILL RACING 2027  |  %s  |  %s\n[1] Clear  [2] Overcast  [3] Wet Mud & Puddles  [4] Heavy Rain  [5] Snow  [6] Valley Fog  [M] Map  [C] Cam" % [
		map_loader.current_map_id, weather.get_status_summary()
	]

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _run_auto_capture() -> void:
	DirAccess.make_dir_recursive_absolute(_auto_capture_dir)
	var shots := [
		{"file": "01_clear_volumetric_clouds.png", "map": "MAP-ARG-01", "weather": "clear", "cam": 0, "frames": 18},
		{"file": "02_wet_mud_road_puddles.png", "map": "MAP-ARG-01", "weather": "wet_mud", "cam": 1, "frames": 18},
		{"file": "03_heavy_rainstorm.png", "map": "MAP-ARG-01", "weather": "heavy_rain", "cam": 1, "frames": 24},
		{"file": "04_alpine_snow.png", "map": "MAP-ARG-01", "weather": "alpine_snow", "cam": 0, "frames": 24},
		{"file": "05_rider_bike_v2_wet_track.png", "map": "MAP-ARG-01", "weather": "wet_mud", "cam": 2, "frames": 18},
		{"file": "06_bgd_wet_mud_rain.png", "map": "MAP-BGD-02", "weather": "heavy_rain", "cam": 1, "frames": 24},
	]
	hud_panel.visible = true
	for s in shots:
		if map_loader.current_map_id != String(s["map"]):
			_load_active_map(String(s["map"]))
		await _ground_racer_to_road()
		weather.apply_preset(String(s["weather"]), true)
		_apply_camera_shot(int(s["cam"]))
		_refresh_hud()
		await _wait_frames(int(s["frames"]))
		var img := get_viewport().get_texture().get_image()
		var out_p := _auto_capture_dir.path_join(String(s["file"]))
		img.save_png(out_p)
		print("[CAPTURED] ", out_p)
	get_tree().quit(0)
