class_name TrackGeoUtil
extends RefCounted

## Pure leaf geometry utility for Downhill Racing 2027 track data.
## ZERO dependencies on other project scripts to prevent cyclic preloads.


static func blender_to_godot(arr: Array) -> Vector3:
	# Blender (X, Y, Z) with +Z up -> Godot (X, Z, -Y) with +Y up
	var x_val: float = float(arr[0]) if arr.size() > 0 else 0.0
	var y_val: float = float(arr[1]) if arr.size() > 1 else 0.0
	var z_val: float = float(arr[2]) if arr.size() > 2 else 0.0
	return Vector3(x_val, z_val, -y_val)


static func get_waypoint_pose(track_data: Dictionary, idx: int) -> Dictionary:
	var wps_v: Variant = track_data.get("waypoints", [])
	if not (wps_v is Array):
		return {
			"pos": Vector3.ZERO,
			"fwd": Vector3.FORWARD,
			"right": Vector3.RIGHT,
			"width_m": 6.0,
			"bank_deg": 0.0,
			"grade_pct": 0.0,
			"surface": "dirt",
			"section": "S1",
			"t": 0.0,
		}
	var wps: Array = wps_v as Array
	if wps.is_empty():
		return {
			"pos": Vector3.ZERO,
			"fwd": Vector3.FORWARD,
			"right": Vector3.RIGHT,
			"width_m": 6.0,
			"bank_deg": 0.0,
			"grade_pct": 0.0,
			"surface": "dirt",
			"section": "S1",
			"t": 0.0,
		}
	var wi: int = clampi(idx, 0, wps.size() - 1)
	var wp: Dictionary = wps[wi] as Dictionary
	var pos_arr: Array = wp.get("pos", [0.0, 0.0, 0.0]) as Array
	var tan_arr: Array = wp.get("tan", [0.0, -1.0]) as Array
	var rgt_arr: Array = wp.get("right", [1.0, 0.0]) as Array
	var pos: Vector3 = blender_to_godot(pos_arr)
	var fwd: Vector3 = blender_to_godot(tan_arr)
	if fwd.length_squared() < 0.000001:
		fwd = Vector3.FORWARD
	else:
		fwd = fwd.normalized()
	var rgt: Vector3 = blender_to_godot(rgt_arr)
	if rgt.length_squared() < 0.000001:
		rgt = Vector3.RIGHT
	else:
		rgt = rgt.normalized()
	return {
		"pos": pos,
		"fwd": fwd,
		"right": rgt,
		"width_m": float(wp.get("width_m", 6.0)),
		"bank_deg": float(wp.get("bank_deg", 0.0)),
		"grade_pct": float(wp.get("grade_pct", 0.0)),
		"surface": String(wp.get("surface", "dirt")),
		"section": String(wp.get("section", "S1")),
		"t": float(wp.get("t", 0.0)),
	}


static func find_nearest_waypoint_idx(wp_positions: Array[Vector3], world_pos: Vector3) -> int:
	if wp_positions.is_empty():
		return 0
	var best_i: int = 0
	var best_d2: float = 1e20
	for i in range(wp_positions.size()):
		var d2: float = world_pos.distance_squared_to(wp_positions[i])
		if d2 < best_d2:
			best_d2 = d2
			best_i = i
	return best_i


static func find_nearest_waypoint_idx_hint(
	wp_positions: Array[Vector3],
	world_pos: Vector3,
	hint_idx: int,
	window: int = 45
) -> int:
	var count: int = wp_positions.size()
	if count == 0:
		return 0
	var center: int = clampi(hint_idx, 0, count - 1)
	var lo: int = maxi(0, center - window)
	var hi: int = mini(count - 1, center + window)
	var best_i: int = center
	var best_d2: float = 1e20
	for i in range(lo, hi + 1):
		var d2: float = world_pos.distance_squared_to(wp_positions[i])
		if d2 < best_d2:
			best_d2 = d2
			best_i = i
	# Fallback to global scan if rider jumped/teleported far from hint window (> 25 m)
	if best_d2 > 625.0:
		return find_nearest_waypoint_idx(wp_positions, world_pos)
	return best_i
