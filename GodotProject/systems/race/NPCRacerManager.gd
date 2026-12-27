class_name NPCRacerManager
extends Node3D

## Manages 5 randomized AI rival bikers using the OTHER unused CHAR-00X & BIKE-00X models.
## Places them on Start Grid Slots 2–6 alongside the player (Slot 1), updates race logic,
## handles player punch/kick combat strikes, and provides live standings + minimap dots!

signal npc_finished(npc: NPCRacer, finish_time_sec: float)
signal ai_struck_player(npc_name: String, side: float, heavy: bool)

const RIDER_NAMES: Array[String] = [
	"Pessi Penlassino",
	"Shahi Padnan",
	"Tassi Junior",
	"Samira Samiri",
	"Anito Papareo",
	"Rijlo Puff",
]

var npcs: Array[NPCRacer] = []
var racing: bool = false
var _rng := RandomNumberGenerator.new()

func spawn_grid(player_pair_idx: int, map_loader: MapLoader, start_wp_idx: int = 4) -> void:
	clear_npcs()
	if map_loader == null:
		return
	var wps: Array = map_loader.current_track_data.get("waypoints", [])
	if wps.size() < 12:
		return

	_rng.randomize()
	var unused_chars: Array[int] = []
	var unused_bikes: Array[int] = []
	for i in range(6):
		if i != posmod(player_pair_idx, 6):
			unused_chars.append(i)
			unused_bikes.append(i)
	# Shuffle characters & bikes independently so every race feels fresh & random!
	_shuffle_ints(unused_chars)
	_shuffle_ints(unused_bikes)

	# 2-row staggered starting grid (lateral_m, back_m) around player Slot 1!
	var grid_slots: Array[Vector2] = [
		Vector2(-2.1, 0.0),  # Slot 2 left of player
		Vector2(2.1, 0.0),   # Slot 3 right of player
		Vector2(-2.6, 2.8),  # Slot 4 back-left
		Vector2(0.0, 2.8),   # Slot 5 back-center
		Vector2(2.6, 2.8),   # Slot 6 back-right
	]
	# Each AI rival uses its own signature trait archetype speed (zero slow 19 m/s stragglers!)
	for i in range(mini(5, unused_chars.size())):
		var npc := NPCRacer.new()
		var c_idx: int = unused_chars[i]
		var b_idx: int = unused_bikes[i]
		var slot: Vector2 = grid_slots[i]
		var lane: float = clampf(slot.x + _rng.randf_range(-0.35, 0.35), -3.2, 3.2)
		add_child(npc)
		npc.setup(c_idx, b_idx, RIDER_NAMES[c_idx], lane, 0.0)
		npc.place_at_waypoint(map_loader, clampi(start_wp_idx, 2, wps.size() - 6), slot.x, slot.y)
		npc.finished.connect(_on_single_npc_finished)
		npc.ai_struck_player.connect(_on_npc_struck_player)
		npcs.append(npc)
	racing = false

func _shuffle_ints(arr: Array[int]) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: int = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

func _shuffle_floats(arr: Array[float]) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: float = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

func clear_npcs() -> void:
	for n in npcs:
		if is_instance_valid(n):
			n.queue_free()
	npcs.clear()
	racing = false

func start_race() -> void:
	racing = true
	for n in npcs:
		if is_instance_valid(n):
			n.is_racing = true

func stop_race() -> void:
	racing = false
	for n in npcs:
		if is_instance_valid(n):
			n.is_racing = false

func _on_single_npc_finished(npc: NPCRacer, fin_t: float) -> void:
	emit_signal("npc_finished", npc, fin_t)

func _on_npc_struck_player(npc_name: String, side: float, heavy: bool) -> void:
	emit_signal("ai_struck_player", npc_name, side, heavy)

func step_all(delta: float, map_loader: MapLoader, player_bike: DownhillBikePhysics, race_elapsed_s: float, player_prog: float = -1.0) -> void:
	# Peer-to-peer lateral separation so AI rivals overtake cleanly without stacking
	var cnt: int = npcs.size()
	for i in range(cnt):
		var a: NPCRacer = npcs[i]
		if not is_instance_valid(a):
			continue
		for j in range(i + 1, cnt):
			var b: NPCRacer = npcs[j]
			if not is_instance_valid(b):
				continue
			var d := Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z)
			if d.length_squared() < 3.6:
				var sgn: float = 1.0 if (i % 2 == 0) else -1.0
				a.add_overtake_nudge(sgn * 1.4 * delta)
				b.add_overtake_nudge(-sgn * 1.4 * delta)
	for n in npcs:
		if is_instance_valid(n):
			n.step_ai(delta, map_loader, player_bike, race_elapsed_s, player_prog)

func trigger_test_ai_attack(player_bike: DownhillBikePhysics) -> Dictionary:
	if npcs.is_empty() or player_bike == null:
		return {"hit": false}
	var attacker: NPCRacer = npcs[0]
	if not is_instance_valid(attacker):
		return {"hit": false}
	var p_rgt: Vector3 = player_bike.global_transform.basis.x
	attacker.global_position = player_bike.global_position - p_rgt * 1.65
	attacker.yaw_rad = player_bike.yaw_rad
	attacker.global_transform = Transform3D(Basis(Vector3.UP, attacker.yaw_rad), attacker.global_position)
	return attacker.execute_attack_on_player(player_bike, 1.0, false)

func handle_player_combat_strike(side: float, kind: String, player_xform: Transform3D) -> Dictionary:
	var best_npc: NPCRacer = null
	var best_d: float = 999.0
	var p_pos: Vector3 = player_xform.origin
	var p_rgt: Vector3 = player_xform.basis.x
	var p_fwd: Vector3 = -player_xform.basis.z
	var is_heavy: bool = kind.begins_with("kick")
	var reach_m: float = 4.3 if is_heavy else 3.6
	for n in npcs:
		if not is_instance_valid(n) or n.is_finished or n.knockdown_timer > 0.6:
			continue
		var rel: Vector3 = n.global_position - p_pos
		var rel_y: float = rel.y
		rel.y = 0.0
		var d_lat: float = rel.dot(p_rgt)
		var d_fwd: float = rel.dot(p_fwd)
		var dist: float = rel.length()
		if dist <= reach_m and absf(d_fwd) <= 3.4 and absf(rel_y) <= 2.2 and (d_lat * side >= -0.65):
			if dist < best_d:
				best_d = dist
				best_npc = n
	if best_npc != null:
		var did_kd: bool = best_npc.receive_combat_hit(p_rgt * side, is_heavy)
		return {"hit": true, "name": best_npc.display_name, "trait": best_npc.trait_label, "heavy": is_heavy, "knockdown": did_kd}
	return {"hit": false, "name": "", "trait": "", "heavy": is_heavy, "knockdown": false}

func get_npc_progress_fracs() -> PackedFloat32Array:
	var arr := PackedFloat32Array()
	for n in npcs:
		if is_instance_valid(n):
			arr.append(clampf(n.progress_01, 0.0, 1.0))
	return arr

func get_npc_xz_positions() -> PackedVector2Array:
	var arr := PackedVector2Array()
	for n in npcs:
		if is_instance_valid(n):
			arr.append(Vector2(n.global_position.x, n.global_position.z))
	return arr

func get_live_standings(player_name: String, player_prog: float, player_finished: bool, player_fin_t: float) -> Array:
	var rows: Array = [{
		"name": player_name,
		"is_player": true,
		"progress_01": player_prog,
		"finished": player_finished,
		"time_sec": player_fin_t,
	}]
	for n in npcs:
		if is_instance_valid(n):
			rows.append({
				"name": n.display_name,
				"trait": n.trait_label,
				"is_player": false,
				"progress_01": n.progress_01,
				"finished": n.is_finished,
				"time_sec": n.finish_time_sec,
			})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var af: bool = bool(a["finished"])
		var bf: bool = bool(b["finished"])
		if af and bf:
			return float(a["time_sec"]) < float(b["time_sec"])
		if af != bf:
			return af
		return float(a["progress_01"]) > float(b["progress_01"])
	)
	return rows

func get_player_rank(standings: Array) -> int:
	for i in range(standings.size()):
		if bool((standings[i] as Dictionary).get("is_player", false)):
			return i + 1
	return 1
