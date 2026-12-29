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

	# 2-row wide staggered starting grid keeping dead-center behind player 100% clear for chase camera!
	var grid_slots: Array[Vector2] = [
		Vector2(-2.2, 0.0),  # Slot 2 left of player
		Vector2(2.2, 0.0),   # Slot 3 right of player
		Vector2(-3.2, 2.6),  # Slot 4 back-left
		Vector2(3.2, 2.6),   # Slot 5 back-right
		Vector2(-4.4, -0.4), # Slot 6 outer-left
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

## Accurate oriented 3D strike hitbox vs rider+bike hurtbox (2D XZ SAT + exact Y overlap).
## Target hurtbox (target local space): center (0, 0.92, 0), half-extents (0.48, 0.88, 1.05).
## Punch hitbox (attacker local, side=-1/+1): x in [0.28..1.45]*side, y in [0.72..1.88], z in [-1.05..+0.45].
## Kick hitbox  (attacker local, side=-1/+1): x in [0.32..1.72]*side, y in [0.18..1.38], z in [-1.00..+0.60].
static func check_strike_hitbox(attacker_xform: Transform3D, target_xform: Transform3D, side: float, is_kick: bool) -> Dictionary:
	var sgn: float = 1.0 if side >= 0.0 else -1.0
	var h_center := Vector3(sgn * (1.02 if is_kick else 0.865), 0.78 if is_kick else 1.30, -0.20 if is_kick else -0.30)
	var h_half := Vector3(0.70 if is_kick else 0.585, 0.60 if is_kick else 0.58, 0.80 if is_kick else 0.75)

	var rel_xf: Transform3D = attacker_xform.affine_inverse() * target_xform
	var t_local_center := Vector3(0.0, 0.92, 0.0)
	var t_half := Vector3(0.48, 0.88, 1.05)
	var t_center: Vector3 = rel_xf * t_local_center
	var bx: Vector3 = rel_xf.basis.x
	var by: Vector3 = rel_xf.basis.y
	var bz: Vector3 = rel_xf.basis.z

	# 1. Exact vertical interval overlap
	var t_ext_y: float = absf(bx.y) * t_half.x + absf(by.y) * t_half.y + absf(bz.y) * t_half.z
	if absf(t_center.y - h_center.y) > (h_half.y + t_ext_y):
		return {"hit": false, "dist_m": t_center.length()}

	# 2. Exact 2D XZ Separating Axis Theorem (4 horizontal axes)
	var dc := Vector2(t_center.x - h_center.x, t_center.z - h_center.z)
	var t_ax := Vector2(bx.x, bx.z)
	var t_az := Vector2(bz.x, bz.z)
	var axes: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(0.0, 1.0)]
	if t_ax.length_squared() > 0.001:
		axes.append(t_ax.normalized())
	if t_az.length_squared() > 0.001:
		axes.append(t_az.normalized())
	for ax in axes:
		var dist_p: float = absf(dc.dot(ax))
		var h_rad: float = absf(ax.x) * h_half.x + absf(ax.y) * h_half.z
		var t_rad: float = absf(t_ax.dot(ax)) * t_half.x + absf(Vector2(by.x, by.z).dot(ax)) * t_half.y + absf(t_az.dot(ax)) * t_half.z
		if dist_p > (h_rad + t_rad):
			return {"hit": false, "dist_m": t_center.length()}

	return {"hit": true, "dist_m": t_center.length()}

func handle_player_combat_strike(side: float, kind: String, player_xform: Transform3D) -> Dictionary:
	var best_npc: NPCRacer = null
	var best_d: float = 999.0
	var p_rgt: Vector3 = player_xform.basis.x
	var is_heavy: bool = kind.begins_with("kick")
	for n in npcs:
		if not is_instance_valid(n) or n.is_finished or n.knockdown_timer > 0.6:
			continue
		var chk: Dictionary = check_strike_hitbox(player_xform, n.global_transform, side, is_heavy)
		if bool(chk.get("hit", false)):
			var dist: float = float(chk.get("dist_m", 99.0))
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
