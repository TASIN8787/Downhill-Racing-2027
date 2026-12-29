class_name NPCRacer
extends Node3D

## Lightweight AI Downhill Rival Racer (LOD1 rider + LOD1 bike, shadowless, distance-throttled IK).
## Races along track waypoints with lane offsets, hairpin braking, pedaling/coasting crank sync,
## bike-to-bike bump physics against the player, and combat hit / takedown reactions!

signal finished(npc: NPCRacer, finish_time_sec: float)
signal ai_struck_player(npc_name: String, side: float, heavy: bool)

const R_WHEEL: float = 0.36
static var ik_lod_scale: float = 1.0

const RIDER_TRAITS: Array[Dictionary] = [
	{
		"archetype": "carver", "trait_label": "APEX CARVER", "base_spd": 32.8,
		"corner_pen_mul": 0.62, "apex_mul": 1.28, "aggression": 0.45,
		"jump_boost": 1.05, "sprint_bonus": 3.9, "sprint_cd_min": 4.4, "sprint_cd_max": 6.4,
		"draft_bonus": 1.8, "late_boost": 0.7, "stun_resist": 0.90, "lean_mul": 1.20,
	},
	{
		"archetype": "brawler", "trait_label": "BRAWLER", "base_spd": 32.2,
		"corner_pen_mul": 0.85, "apex_mul": 0.95, "aggression": 1.30,
		"jump_boost": 1.00, "sprint_bonus": 3.8, "sprint_cd_min": 4.2, "sprint_cd_max": 6.2,
		"draft_bonus": 1.7, "late_boost": 0.8, "stun_resist": 0.75, "lean_mul": 1.05,
	},
	{
		"archetype": "jumper", "trait_label": "AIR FREAK", "base_spd": 32.6,
		"corner_pen_mul": 0.82, "apex_mul": 1.00, "aggression": 0.60,
		"jump_boost": 1.32, "sprint_bonus": 3.6, "sprint_cd_min": 4.6, "sprint_cd_max": 6.6,
		"draft_bonus": 1.8, "late_boost": 0.9, "stun_resist": 0.95, "lean_mul": 1.12,
	},
	{
		"archetype": "sprinter", "trait_label": "SPRINT QUEEN", "base_spd": 33.8,
		"corner_pen_mul": 0.80, "apex_mul": 1.05, "aggression": 0.70,
		"jump_boost": 1.05, "sprint_bonus": 4.6, "sprint_cd_min": 3.8, "sprint_cd_max": 5.8,
		"draft_bonus": 2.2, "late_boost": 0.9, "stun_resist": 0.92, "lean_mul": 1.08,
	},
	{
		"archetype": "closer", "trait_label": "LATE CHARGER", "base_spd": 31.8,
		"corner_pen_mul": 0.78, "apex_mul": 1.08, "aggression": 0.80,
		"jump_boost": 1.08, "sprint_bonus": 4.2, "sprint_cd_min": 4.0, "sprint_cd_max": 6.0,
		"draft_bonus": 2.0, "late_boost": 2.0, "stun_resist": 0.85, "lean_mul": 1.10,
	},
	{
		"archetype": "drifter", "trait_label": "WILDCARD DRIFTER", "base_spd": 32.4,
		"corner_pen_mul": 0.70, "apex_mul": 1.15, "aggression": 0.95,
		"jump_boost": 1.18, "sprint_bonus": 3.7, "sprint_cd_min": 4.2, "sprint_cd_max": 6.2,
		"draft_bonus": 1.9, "late_boost": 1.0, "stun_resist": 0.88, "lean_mul": 1.25,
	},
]

var display_name: String = "Rival"
var archetype: String = "carver"
var trait_label: String = "APEX CARVER"
var _trait: Dictionary = RIDER_TRAITS[0]
var char_slug: String = ""
var bike_slug: String = ""
var char_idx: int = 1
var bike_idx: int = 1
var base_speed_mps: float = 24.2
var lane_offset_m: float = 0.0

var bike_pivot: Node3D
var bike_driver: BikeRigDriver
var rider_pivot: Node3D
var rider_anim: RiderAnimationController

var current_wp_idx: int = 4
var progress_01: float = 0.0
var speed_mps: float = 0.0
var yaw_rad: float = 0.0
var pitch_rad: float = 0.0
var visual_roll_rad: float = 0.0
var crank_rad: float = 0.0
var wheel_rad: float = 0.0
var is_racing: bool = false
var is_finished: bool = false
var finish_time_sec: float = 0.0

var stun_timer: float = 0.0
var knockdown_timer: float = 0.0
var hit_buildup: float = 0.0
var wobble_roll: float = 0.0
var _kd_fall_side: float = 1.0
var _kd_roll_rad: float = 0.0
var _launch_burst_t: float = 3.5
var _land_boost_t: float = 0.0
var _race_jitter: float = 0.0
var _frame_tick: int = 0
var _bump_cooldown: float = 0.0
var _attack_cd: float = 3.0
var _sprint_timer: float = 0.0
var _sprint_cd: float = 3.5
var _overtake_bias: float = 0.0
var _air_y: float = 0.0
var _air_vy: float = 0.0
var _peak_up_slope: float = 0.0
var _was_air_npc: bool = false
var _ground_y_smooth: float = 0.0
var _has_ground_y: bool = false
var _fin_cached: bool = false
var _fin_arch_p: Vector3 = Vector3.ZERO
var _fin_arch_f: Vector3 = Vector3.FORWARD
var _ray_g: PhysicsRayQueryParameters3D

func setup(c_idx: int, b_idx: int, d_name: String, lane_m: float, base_spd: float) -> void:
	char_idx = posmod(c_idx, RiderAnimationController.CHAR_SLUGS.size())
	bike_idx = posmod(b_idx, BikeRigDriver.BIKE_SLUGS.size())
	char_slug = RiderAnimationController.CHAR_SLUGS[char_idx]
	bike_slug = BikeRigDriver.BIKE_SLUGS[bike_idx]
	display_name = d_name
	lane_offset_m = lane_m
	_trait = RIDER_TRAITS[posmod(char_idx, RIDER_TRAITS.size())]
	archetype = String(_trait["archetype"])
	trait_label = String(_trait["trait_label"])
	_race_jitter = randf_range(-0.35, 0.45)
	var b_stats: Dictionary = BikeStatsDB.get_bike(bike_idx)
	var b_spd_bonus: float = (float(b_stats.get("flat_top_kmh", 108.0)) - 108.0) * 0.14
	base_speed_mps = (float(_trait["base_spd"]) + b_spd_bonus + _race_jitter) if base_spd <= 0.0 else maxf(base_spd, float(_trait["base_spd"]) + b_spd_bonus - 0.35)
	name = "NPC_" + char_slug

	bike_pivot = Node3D.new()
	bike_pivot.name = "NPCBikePivot"
	bike_pivot.rotation.y = PI # glTF +Z fwd -> Godot -Z fwd
	add_child(bike_pivot)

	bike_driver = BikeRigDriver.new()
	bike_driver.name = "NPCBikeDriver"
	bike_pivot.add_child(bike_driver)
	bike_driver.load_bike(bike_slug, true, 2)

	rider_pivot = Node3D.new()
	rider_pivot.name = "NPCRiderPivot"
	rider_pivot.rotation.y = PI
	add_child(rider_pivot)

	rider_anim = RiderAnimationController.new()
	rider_anim.name = "NPCRiderAnim"
	rider_pivot.add_child(rider_anim)
	rider_anim.load_character(char_slug, true, 2)

	_apply_perf_flags(self)

	_ray_g = PhysicsRayQueryParameters3D.new()
	_ray_g.collision_mask = 1 | 2 # Layer 1 Road (includes ramp/bridge decks) + Layer 2 Terrain; ignore Layer 4 rails/obstacles!
	_ray_g.hit_from_inside = true

func _apply_perf_flags(root_node: Node) -> void:
	const HIDE_MICRO := ["caliper", "chainguide", "cockpitcnc", "lockring", "hardware", "pivothw", "swingarmhw", "shockdials", "saddleaccent", "derailleur", "cassette", "mudguard", "hub", "rotor", "helmethardware"]
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			var gi := n as GeometryInstance3D
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.visibility_range_end = 115.0
			gi.visibility_range_end_margin = 14.0
			var low_n: String = n.name.to_lower()
			for tok in HIDE_MICRO:
				if low_n.contains(tok):
					gi.visible = false
					break
		for ch in n.get_children():
			stack.append(ch)

func place_at_waypoint(map_loader: MapLoader, wp_idx: int, lateral_m: float, back_m: float = 0.0) -> void:
	var wps: Array = map_loader.current_track_data.get("waypoints", [])
	if wps.is_empty():
		return
	current_wp_idx = clampi(wp_idx, 0, wps.size() - 1)
	var pose: Dictionary = map_loader.get_waypoint_pose(current_wp_idx)
	var pose_n: Dictionary = map_loader.get_waypoint_pose(mini(current_wp_idx + 1, wps.size() - 1))
	var p0: Vector3 = pose["pos"] as Vector3
	var p1: Vector3 = pose_n["pos"] as Vector3
	var fwd: Vector3 = p1 - p0
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = pose["fwd"] as Vector3
		fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var wp_pos: Vector3 = p0 + right * lateral_m - fwd * back_m
	wp_pos.y = _sample_ground_y(wp_pos)
	yaw_rad = atan2(-fwd.x, -fwd.z)
	pitch_rad = asin(clampf((p1 - p0).normalized().y, -0.45, 0.45)) if (p1 - p0).length_squared() > 0.01 else 0.0
	visual_roll_rad = 0.0
	wobble_roll = 0.0
	stun_timer = 0.0
	knockdown_timer = 0.0
	hit_buildup = 0.0
	_kd_roll_rad = 0.0
	_launch_burst_t = 3.5
	_land_boost_t = 0.0
	_was_air_npc = false
	speed_mps = 0.0
	var aggr: float = float(_trait.get("aggression", 1.0))
	_attack_cd = randf_range(1.9, 3.1) if archetype == "brawler" else randf_range(2.6, 4.4) / maxf(0.65, aggr)
	_sprint_timer = 0.0
	_sprint_cd = randf_range(float(_trait.get("sprint_cd_min", 4.0)) * 0.5, float(_trait.get("sprint_cd_max", 7.0)) * 0.6)
	_overtake_bias = 0.0
	_air_y = 0.0
	_air_vy = 0.0
	_peak_up_slope = 0.0
	_ground_y_smooth = wp_pos.y
	_has_ground_y = true
	_fin_cached = false
	is_finished = false
	finish_time_sec = 0.0
	progress_01 = float(current_wp_idx) / maxf(1.0, float(wps.size() - 1))
	global_transform = Transform3D(Basis(Vector3.UP, yaw_rad) * Basis(Vector3.RIGHT, pitch_rad), wp_pos)
	if bike_driver != null:
		bike_driver.apply_mechanical_state(0.0, 0.02, 0.12, wheel_rad, wheel_rad, crank_rad)
	if rider_anim != null:
		rider_anim.set_state(RiderAnimationController.AnimState.START_STRADDLE)
		rider_anim.update_pose(0.45, bike_driver, {"speed_mps": 0.0, "crank_rad": crank_rad})
		rider_anim.update_pose(0.45, bike_driver, {"speed_mps": 0.0, "crank_rad": crank_rad})
	reset_physics_interpolation()

func _sample_ground_y(world_pos: Vector3) -> float:
	if not is_inside_tree() or _ray_g == null:
		return world_pos.y
	var sp := get_world_3d().direct_space_state
	# +3.8 m ceiling keeps NPCs cleanly UNDER +8.5m 360-degree overpass road loops while catching every ramp!
	_ray_g.from = world_pos + Vector3(0.0, 3.8, 0.0)
	_ray_g.to = world_pos + Vector3(0.0, -24.0, 0.0)
	var hit := sp.intersect_ray(_ray_g)
	if not hit.is_empty():
		return (hit["position"] as Vector3).y
	return world_pos.y

func _sample_ground_y_fast(world_pos: Vector3, map_loader: MapLoader, player_dist: float, delta: float) -> float:
	# Always raycast real ramp/cliff decks within 95 m of player so NPCs jump ramps & cliffs right alongside player!
	if player_dist > 95.0:
		var wps: Array = map_loader.current_track_data.get("waypoints", [])
		if wps.size() >= 2:
			var p0: Vector3 = map_loader.get_waypoint_pose(current_wp_idx)["pos"] as Vector3
			var p1: Vector3 = map_loader.get_waypoint_pose(mini(current_wp_idx + 1, wps.size() - 1))["pos"] as Vector3
			var seg := Vector2(p1.x - p0.x, p1.z - p0.z)
			var seg_len2: float = maxf(0.01, seg.length_squared())
			var t: float = clampf(Vector2(world_pos.x - p0.x, world_pos.z - p0.z).dot(seg) / seg_len2, 0.0, 1.0)
			var interp_y: float = lerpf(p0.y, p1.y, t)
			_ground_y_smooth = interp_y if not _has_ground_y else lerpf(_ground_y_smooth, interp_y, 1.0 - exp(-12.0 * delta))
			_has_ground_y = true
			return _ground_y_smooth
	if (not _has_ground_y) or (player_dist < 55.0) or (_frame_tick % 2 == 0):
		var sampled: float = _sample_ground_y(world_pos)
		# Crisp immediate ramp tracking (no smoothing lag that would hide a ramp lip drop!)
		_ground_y_smooth = sampled
		_has_ground_y = true
	return _ground_y_smooth

func execute_attack_on_player(player_bike: DownhillBikePhysics, side_to_player: float, is_heavy: bool) -> Dictionary:
	var sgn: float = 1.0 if side_to_player >= 0.0 else -1.0
	var kind: String = ("kick_r" if sgn > 0.0 else "kick_l") if is_heavy else ("punch_r" if sgn > 0.0 else "punch_l")
	if rider_anim != null:
		rider_anim.trigger_combat_attack(kind)
	if player_bike != null and not player_bike.is_crashed:
		var hb_chk: Dictionary = NPCRacerManager.check_strike_hitbox(global_transform, player_bike.global_transform, sgn, is_heavy)
		if not bool(hb_chk.get("hit", false)):
			_attack_cd = 0.55
			return {"hit": false, "npc": display_name, "trait": trait_label, "kind": kind, "heavy": is_heavy}
		var push_dir: Vector3 = global_transform.basis.x * sgn
		push_dir.y = 0.0
		if push_dir.length_squared() > 0.001:
			push_dir = push_dir.normalized()
		var instab_add: float = 0.58 if is_heavy else 0.38
		player_bike.apply_external_bump(
			push_dir,
			0.62 if is_heavy else 0.42,
			-sgn * (4.1 if is_heavy else 2.8),
			0.82 if is_heavy else 0.90,
			instab_add
		)
	var aggr: float = float(_trait.get("aggression", 1.0))
	_attack_cd = randf_range(1.9, 3.1) if archetype == "brawler" else randf_range(2.8, 4.8) / maxf(0.65, aggr)
	emit_signal("ai_struck_player", display_name, -sgn, is_heavy)
	return {"hit": true, "npc": display_name, "trait": trait_label, "kind": kind, "heavy": is_heavy}

func receive_combat_hit(push_dir: Vector3, heavy: bool = false) -> bool:
	var pd := Vector3(push_dir.x, 0.0, push_dir.z)
	if pd.length_squared() > 0.001:
		pd = pd.normalized()
		global_position += pd * (1.05 if heavy else 0.68)
	var s_res: float = float(_trait.get("stun_resist", 0.90))
	hit_buildup += (1.15 if heavy else 0.58) * s_res
	var fall_side: float = signf(pd.dot(global_transform.basis.x))
	if absf(fall_side) < 0.1:
		fall_side = 1.0
	var triggered_kd: bool = false
	if hit_buildup >= 1.0:
		triggered_kd = true
		knockdown_timer = 2.4 * s_res
		stun_timer = knockdown_timer
		hit_buildup = 0.0
		_kd_fall_side = fall_side
		speed_mps *= 0.22
		wobble_roll = fall_side * deg_to_rad(32.0)
	else:
		stun_timer = maxf(stun_timer, (1.55 if heavy else 0.95) * s_res)
		wobble_roll = fall_side * deg_to_rad(28.0 if heavy else 20.0)
		speed_mps *= (0.48 if heavy else 0.64)
	if rider_anim != null:
		rider_anim.trigger_hit_react(fall_side)
		rider_anim.set_state(RiderAnimationController.AnimState.CRASH_RAGDOLL if triggered_kd else RiderAnimationController.AnimState.HARD_BRAKING)
	return triggered_kd

func add_overtake_nudge(delta_lat: float) -> void:
	_overtake_bias = clampf(_overtake_bias + delta_lat, -2.8, 2.8)

func step_ai(delta: float, map_loader: MapLoader, player_bike: DownhillBikePhysics, race_elapsed_s: float, player_prog: float = -1.0) -> void:
	_frame_tick += 1
	if _bump_cooldown > 0.0:
		_bump_cooldown -= delta
	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _sprint_cd > 0.0:
		_sprint_cd -= delta
	if _sprint_timer > 0.0:
		_sprint_timer = maxf(0.0, _sprint_timer - delta)
	_overtake_bias = lerpf(_overtake_bias, 0.0, 1.0 - exp(-1.8 * delta))
	if map_loader == null:
		return
	var wps: Array = map_loader.current_track_data.get("waypoints", [])
	if wps.size() < 4:
		return

	if not is_racing:
		# Still idle-breathe on the starting grid during 3-2-1 countdown
		if _frame_tick % 4 == 0 and rider_anim != null:
			rider_anim.update_pose(delta * 4.0, bike_driver, {"speed_mps": 0.0, "crank_rad": crank_rad})
		return

	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
	hit_buildup = maxf(0.0, hit_buildup - 0.22 * delta)
	if _launch_burst_t > 0.0:
		_launch_burst_t = maxf(0.0, _launch_burst_t - delta)
	if _land_boost_t > 0.0:
		_land_boost_t = maxf(0.0, _land_boost_t - delta)
	wobble_roll = lerpf(wobble_roll, 0.0, 1.0 - exp(-5.0 * delta))

	# Real Knockdown Wipeout state: bike skids flat onto dirt, skips attacks/bumps, then rises cleanly!
	if knockdown_timer > 0.0:
		knockdown_timer = maxf(0.0, knockdown_timer - delta)
		speed_mps = maxf(0.0, speed_mps - 11.0 * delta)
		var kd_tgt: float = (_kd_fall_side * deg_to_rad(78.0)) if knockdown_timer > 0.65 else 0.0
		_kd_roll_rad = lerpf(_kd_roll_rad, kd_tgt, 1.0 - exp(-9.0 * delta))
		var kd_fwd := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
		var kd_p: Vector3 = global_position + kd_fwd * (speed_mps * delta)
		kd_p.y = _sample_ground_y_fast(kd_p, map_loader, 0.0, delta)
		global_transform = Transform3D(Basis(Vector3.UP, yaw_rad) * Basis(Vector3.RIGHT, pitch_rad) * Basis(Vector3.BACK, _kd_roll_rad), kd_p)
		if rider_anim != null:
			rider_anim.set_state(RiderAnimationController.AnimState.CRASH_RAGDOLL if knockdown_timer > 0.65 else RiderAnimationController.AnimState.OFF_GET_UP)
			rider_anim.update_pose(delta, bike_driver, {"speed_mps": speed_mps, "visual_roll_rad": _kd_roll_rad, "crank_rad": crank_rad})
		return
	elif absf(_kd_roll_rad) > 0.005:
		_kd_roll_rad = lerpf(_kd_roll_rad, 0.0, 1.0 - exp(-10.0 * delta))

	# Estimate player distance up front to enable 75% raycast reduction!
	var player_dist: float = 999.0
	if player_bike != null:
		var dp0: Vector3 = global_position - player_bike.global_position
		player_dist = Vector2(dp0.x, dp0.z).length()

	# 3-point curve lookahead (+2, +5, +10 waypoints) so AI anticipates C-turns, U-turns & 360° loops cleanly
	var tgt_wi: int = mini(current_wp_idx + 2, wps.size() - 1)
	var mid_wi: int = mini(current_wp_idx + 5, wps.size() - 1)
	var look_wi: int = mini(current_wp_idx + 10, wps.size() - 1)
	var cur_pose: Dictionary = map_loader.get_waypoint_pose(current_wp_idx)
	var tgt_pose: Dictionary = map_loader.get_waypoint_pose(tgt_wi)
	var mid_pose: Dictionary = map_loader.get_waypoint_pose(mid_wi)
	var far_pose: Dictionary = map_loader.get_waypoint_pose(look_wi)

	var half_w: float = float(tgt_pose.get("half_w", 6.5))
	var t_fwd: Vector3 = tgt_pose["fwd"] as Vector3
	t_fwd.y = 0.0
	t_fwd = t_fwd.normalized() if t_fwd.length_squared() > 0.01 else Vector3.FORWARD
	var m_fwd: Vector3 = mid_pose["fwd"] as Vector3
	m_fwd.y = 0.0
	m_fwd = m_fwd.normalized() if m_fwd.length_squared() > 0.01 else t_fwd
	var f_fwd: Vector3 = far_pose["fwd"] as Vector3
	f_fwd.y = 0.0
	f_fwd = f_fwd.normalized() if f_fwd.length_squared() > 0.01 else m_fwd
	var t_rgt: Vector3 = t_fwd.cross(Vector3.UP).normalized()

	# Smart apex cutting scaled by rider trait using 3-point curvature anticipation!
	var turn_ang_mid: float = absf(t_fwd.angle_to(m_fwd))
	var turn_ang_far: float = absf(t_fwd.angle_to(f_fwd))
	var turn_ang: float = maxf(turn_ang_mid, turn_ang_far * 0.85)
	var turn_cross_y: float = t_fwd.cross(m_fwd).y if turn_ang_mid >= turn_ang_far * 0.7 else t_fwd.cross(f_fwd).y
	var apex_shift: float = 0.0
	if turn_ang > 0.09:
		# turn_cross_y > 0 means turning left (-t_rgt), < 0 means turning right (+t_rgt)
		apex_shift = -signf(turn_cross_y) * minf(turn_ang / 0.65, 1.0) * half_w * 0.42 * float(_trait.get("apex_mul", 1.0))

	# Slipstream Drafting + Overtake / Brawler Battle Line!
	var draft_bonus_live: float = 0.0
	if player_bike != null and not is_finished:
		var rel_pl: Vector3 = player_bike.global_position - global_position
		var ahead_d: float = rel_pl.dot(t_fwd)
		var lat_d: float = rel_pl.dot(t_rgt)
		if ahead_d > 2.5 and ahead_d < 18.0 and absf(lat_d) < 2.4:
			draft_bonus_live = float(_trait.get("draft_bonus", 1.8))
			if ahead_d < 9.0:
				_overtake_bias = lerpf(_overtake_bias, -signf(lat_d if absf(lat_d) > 0.1 else 1.0) * 2.1, 1.0 - exp(-5.0 * delta))
		elif archetype == "brawler" and player_dist < 12.0 and absf(ahead_d) < 3.5 and stun_timer <= 0.0:
			# Brawlers pull close alongside to trade elbows & kicks!
			var battle_off: float = clampf(lat_d - signf(lat_d if absf(lat_d) > 0.1 else 1.0) * 1.55, -2.5, 2.5)
			_overtake_bias = lerpf(_overtake_bias, battle_off, 1.0 - exp(-4.0 * delta))
		elif ahead_d > 0.8 and ahead_d < 7.0 and absf(lat_d) < 1.8:
			_overtake_bias = lerpf(_overtake_bias, -signf(lat_d if absf(lat_d) > 0.1 else 1.0) * 2.1, 1.0 - exp(-5.0 * delta))

	var eff_lane: float = clampf(lane_offset_m + apex_shift + _overtake_bias, -half_w * 0.62, half_w * 0.62)
	var target_pt: Vector3 = (tgt_pose["pos"] as Vector3) + t_rgt * eff_lane

	# Trait-driven straightaway sprint bursts (Late Charger sprints harder past 50%!)
	if _sprint_timer <= 0.0 and _sprint_cd <= 0.0 and turn_ang < 0.16 and stun_timer <= 0.0 and not is_finished:
		_sprint_timer = randf_range(2.2, 3.8)
		var cd_scale: float = 0.65 if (archetype == "closer" and progress_01 >= 0.50) else 1.0
		_sprint_cd = randf_range(float(_trait.get("sprint_cd_min", 4.0)), float(_trait.get("sprint_cd_max", 7.5))) * cd_scale

	# Balanced player-matched pack pacing (fair symmetric rubber-banding: rewards clean player riding!)
	var slope_s: float = clampf(-(cur_pose["fwd"] as Vector3).y, -0.4, 0.55)
	var rubber_mult: float = 1.0
	var catchup_active: bool = false
	if player_prog >= 0.0 and not is_finished:
		var d_prog: float = progress_01 - player_prog
		if d_prog < -0.008:
			rubber_mult = 1.0 + clampf((-d_prog - 0.008) * 6.5, 0.0, 0.22)
			catchup_active = (d_prog < -0.024)
		elif d_prog <= 0.012:
			rubber_mult = 1.0
		elif d_prog > 0.012:
			rubber_mult = 1.0 - clampf((d_prog - 0.012) * 3.8, 0.0, 0.14)

	var launch_bonus: float = 1.2 if _launch_burst_t > 0.0 else 0.0
	var sprint_bonus: float = float(_trait.get("sprint_bonus", 2.8)) if _sprint_timer > 0.0 else 0.0
	var late_bonus: float = float(_trait.get("late_boost", 0.7)) * clampf((progress_01 - 0.45) / 0.45, 0.0, 1.0)
	var land_bonus: float = 1.4 if _land_boost_t > 0.0 else 0.0
	var corner_pen: float = clampf(turn_ang / 0.90, 0.0, 1.0) * 5.6 * float(_trait.get("corner_pen_mul", 0.80))
	var desired_spd: float = (base_speed_mps + slope_s * 16.5 + sprint_bonus + launch_bonus + draft_bonus_live + late_bonus + land_bonus) * rubber_mult - corner_pen
	if catchup_active and stun_timer <= 0.0:
		var pl_spd: float = player_bike.fwd_speed_mps if player_bike != null else 32.0
		desired_spd = maxf(desired_spd, clampf(pl_spd + 2.5, 30.0, 40.2))
	if stun_timer > 0.0:
		desired_spd *= 0.48
	if is_finished:
		desired_spd = maxf(0.0, speed_mps - 4.0 * delta)
	var spd_cap: float = 40.8 if catchup_active else 39.8
	# Fair AI water & pothole drag matching the player!
	var npc_in_water: bool = false
	if _air_y <= 0.08 and map_loader != null and not is_finished:
		var w_d_npc: float = map_loader.get_water_depth_at(global_position) if map_loader.has_method("get_water_depth_at") else 0.0
		var ph_npc: Dictionary = map_loader.get_pothole_interaction_at(global_position) if map_loader.has_method("get_pothole_interaction_at") else {"in_pothole": false}
		if w_d_npc > 0.06:
			npc_in_water = true
			if archetype == "jumper" and w_d_npc >= 0.22 and _air_vy <= 0.0 and speed_mps > 12.0 and stun_timer <= 0.0:
				_air_y = 0.06
				_air_vy = clampf(5.2 + speed_mps * 0.06, 5.2, 7.2)
				_was_air_npc = true
			else:
				desired_spd *= lerpf(1.0, 0.48, clampf(w_d_npc / 0.34, 0.0, 1.0))
				speed_mps = maxf(6.5, speed_mps - clampf(speed_mps * 0.48, 3.8, 15.0) * delta)
		elif bool(ph_npc.get("in_pothole", false)):
			npc_in_water = true
			desired_spd *= 0.72
			speed_mps = maxf(7.5, speed_mps - 7.5 * delta)
	desired_spd = clampf(desired_spd, 6.5 if not is_finished else 0.0, spd_cap)
	if not npc_in_water:
		speed_mps = lerpf(speed_mps, desired_spd, 1.0 - exp(-4.6 * delta))
	else:
		speed_mps = lerpf(speed_mps, desired_spd, 1.0 - exp(-2.5 * delta))

	# Advance along XZ toward target_pt
	var to_t: Vector3 = target_pt - global_position
	to_t.y = 0.0
	var dist_xz: float = to_t.length()
	var move_dir: Vector3 = to_t / maxf(dist_xz, 0.01)
	var desired_yaw: float = atan2(-move_dir.x, -move_dir.z)
	var dyaw: float = wrapf(desired_yaw - yaw_rad, -PI, PI)
	yaw_rad = wrapf(yaw_rad + clampf(dyaw, -4.8 * delta, 4.8 * delta), -PI, PI)
	var flat_fwd := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
	var next_p: Vector3 = global_position + flat_fwd * (speed_mps * delta)
	var prev_gy: float = _ground_y_smooth if _has_ground_y else global_position.y
	var ground_y: float = _sample_ground_y_fast(next_p, map_loader, player_dist, delta)

	# Velocity-based Ramp & Cliff Drop Jump Physics matching the Player!
	var step_dist: float = maxf(speed_mps * delta, 0.08)
	var step_slope: float = (ground_y - prev_gy) / step_dist
	var drop_lip: float = prev_gy - ground_y
	var j_boost: float = float(_trait.get("jump_boost", 1.0))
	if _air_y <= 0.02 and _air_vy <= 0.0:
		if step_slope > 0.05:
			_peak_up_slope = maxf(_peak_up_slope, atan(step_slope))
		else:
			_peak_up_slope = lerpf(_peak_up_slope, 0.0, 1.0 - exp(-5.0 * delta))
		var npc_ramp_lip: bool = (_peak_up_slope > 0.11 and drop_lip > 0.18 and speed_mps > 6.5)
		var npc_cliff_drop: bool = (not npc_ramp_lip) and (drop_lip > 0.55 and speed_mps > 7.5)
		if (npc_ramp_lip or npc_cliff_drop) and stun_timer <= 0.0:
			_air_y = maxf(0.05, drop_lip)
			if npc_ramp_lip:
				var l_ang: float = clampf(_peak_up_slope, 0.18, 0.54)
				_air_vy = clampf(speed_mps * sin(l_ang) * 0.92 * j_boost + 0.65, 2.4, 10.2)
			else:
				_air_vy = clampf(speed_mps * sin(clampf(pitch_rad, -0.35, 0.25)), -5.0, 1.4)
			_was_air_npc = true
			_peak_up_slope = 0.0
	if _air_y > 0.0 or _air_vy > 0.0:
		# Track world Y across lip/cliff drop so NPC doesn't teleport down with sudden terrain cliff drops!
		var cur_world_y: float = global_position.y
		var eff_g_npc: float = 15.2 if _air_vy > -2.5 else 21.5
		_air_vy -= eff_g_npc * delta
		var next_world_y: float = cur_world_y + _air_vy * delta
		if next_world_y <= ground_y:
			_air_y = 0.0
			_air_vy = 0.0
			if _was_air_npc and archetype == "jumper":
				_land_boost_t = 1.5
			_was_air_npc = false
		else:
			_air_y = next_world_y - ground_y
	next_p.y = ground_y + _air_y

	# Advance waypoint pointer monotonically
	while current_wp_idx < wps.size() - 2:
		var wp_p: Vector3 = map_loader.get_waypoint_pose(current_wp_idx)["pos"] as Vector3
		var wn_p: Vector3 = map_loader.get_waypoint_pose(current_wp_idx + 1)["pos"] as Vector3
		var d_cur: float = Vector2(next_p.x - wp_p.x, next_p.z - wp_p.z).length_squared()
		var d_nxt: float = Vector2(next_p.x - wn_p.x, next_p.z - wn_p.z).length_squared()
		if d_nxt <= d_cur + 1.5:
			current_wp_idx += 1
		else:
			break

	progress_01 = float(current_wp_idx) / maxf(1.0, float(wps.size() - 1))
	if not is_finished and current_wp_idx >= wps.size() - 24:
		if not _fin_cached:
			var fin_info: Dictionary = map_loader.get_finish_arena_info()
			if not fin_info.is_empty():
				_fin_arch_p = fin_info.get("arch_pos", Vector3.ZERO) as Vector3
				var af: Vector3 = fin_info.get("fwd", Vector3.FORWARD) as Vector3
				af.y = 0.0
				_fin_arch_f = af.normalized() if af.length_squared() > 0.001 else Vector3.ZERO
				_fin_cached = true
		if _fin_cached and _fin_arch_f.length_squared() > 0.001:
			var rel_f: Vector3 = Vector3(next_p.x - _fin_arch_p.x, 0.0, next_p.z - _fin_arch_p.z)
			if rel_f.dot(_fin_arch_f) >= 1.5:
				is_finished = true
				finish_time_sec = race_elapsed_s
				emit_signal("finished", self, finish_time_sec)
		elif current_wp_idx >= wps.size() - 4:
			is_finished = true
			finish_time_sec = race_elapsed_s
			emit_signal("finished", self, finish_time_sec)

	# Bike-to-bike bump + AI Combat Attacks against player!
	if player_bike != null:
		var diff_p: Vector3 = next_p - player_bike.global_position
		player_dist = Vector2(diff_p.x, diff_p.z).length()
		if _bump_cooldown <= 0.0 and player_dist < 1.35 and absf(diff_p.y) < 1.8:
			_bump_cooldown = 0.65
			var n_sep: Vector3 = Vector3(diff_p.x, 0.0, diff_p.z)
			n_sep = n_sep.normalized() if n_sep.length_squared() > 0.001 else Vector3.RIGHT
			next_p += n_sep * 0.42
			wobble_roll += signf(randf_range(-1.0, 1.0)) * deg_to_rad(14.0)
			speed_mps *= 0.88
			player_bike.apply_external_bump(-n_sep, 0.36, -signf(n_sep.dot(player_bike.global_transform.basis.x)) * 2.4, 0.90)
		elif _attack_cd <= 0.0 and stun_timer <= 0.0 and not is_finished and not player_bike.is_crashed and player_dist < 2.25 and absf(diff_p.y) < 1.65:
			var rel_to_pl: Vector3 = player_bike.global_position - next_p
			var fwd_diff: float = rel_to_pl.dot(flat_fwd)
			if absf(fwd_diff) < 1.85:
				var npc_rgt := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
				var side_pl: float = signf(rel_to_pl.dot(npc_rgt))
				if absf(side_pl) < 0.1:
					side_pl = 1.0
				var is_heavy: bool = (player_dist > 1.75) or (randf() < (0.60 if archetype == "brawler" else 0.38))
				var atk_xf := Transform3D(Basis(Vector3.UP, yaw_rad), next_p)
				if bool(NPCRacerManager.check_strike_hitbox(atk_xf, player_bike.global_transform, side_pl, is_heavy).get("hit", false)):
					execute_attack_on_player(player_bike, side_pl, is_heavy)

	var lean_mul: float = float(_trait.get("lean_mul", 1.10))
	var target_roll: float = clampf(dyaw * 2.0 * lean_mul, -deg_to_rad(32.0), deg_to_rad(32.0)) + wobble_roll
	visual_roll_rad = lerpf(visual_roll_rad, target_roll, 1.0 - exp(-9.5 * delta))
	var target_pitch: float = clampf(_air_vy * 0.06, -0.35, 0.35) if _air_y > 0.08 else asin(clampf((next_p.y - global_position.y) / maxf(speed_mps * delta, 0.05), -0.45, 0.45))
	pitch_rad = lerpf(pitch_rad, target_pitch, 1.0 - exp(-8.0 * delta))
	global_transform = Transform3D(Basis(Vector3.UP, yaw_rad) * Basis(Vector3.RIGHT, pitch_rad) * Basis(Vector3.BACK, visual_roll_rad + _kd_roll_rad), next_p)

	wheel_rad += (speed_mps / R_WHEEL) * delta
	var is_sprinting_ai: bool = ((_sprint_timer > 0.0 or _launch_burst_t > 0.0) and stun_timer <= 0.0 and _air_y < 0.08)
	if speed_mps > 3.0 and turn_ang < 0.38 and _air_y < 0.08:
		crank_rad += clampf((6.5 if is_sprinting_ai else 5.0) + speed_mps * 0.28, 5.0, 11.5) * delta

	# Distance-throttled skeletal IK & rig update scaled for CPU tier
	var near_d: float = 30.0 / maxf(0.5, ik_lod_scale)
	var mid_d: float = 65.0 / maxf(0.5, ik_lod_scale)
	var far_d: float = 120.0 / maxf(0.5, ik_lod_scale)
	var do_pose: bool = (player_dist < near_d) or (player_dist < mid_d and _frame_tick % 2 == 0) or (player_dist < far_d and _frame_tick % 4 == 0)
	if do_pose and bike_driver != null and rider_anim != null:
		bike_driver.apply_mechanical_state(clampf(dyaw * 0.5, -0.35, 0.35), 0.025, 0.14, wheel_rad, wheel_rad, crank_rad)
		var is_ped: bool = (turn_ang < 0.38 and speed_mps > 2.5 and not is_finished and _air_y < 0.08)
		if stun_timer > 0.0:
			rider_anim.set_state(RiderAnimationController.AnimState.HARD_BRAKING)
		elif _air_y > 0.18:
			rider_anim.set_state(RiderAnimationController.AnimState.AIRBORNE_WHIP if archetype == "jumper" else RiderAnimationController.AnimState.AIRBORNE_NEUTRAL)
		elif archetype == "drifter" and turn_ang > 0.24:
			rider_anim.set_state(RiderAnimationController.AnimState.HANDBRAKE_DRIFT)
		elif absf(visual_roll_rad) > deg_to_rad(13.0):
			rider_anim.set_state(RiderAnimationController.AnimState.CORNER_LEAN)
		elif is_sprinting_ai:
			rider_anim.set_state(RiderAnimationController.AnimState.SPRINT_PEDAL)
		elif is_ped:
			rider_anim.set_state(RiderAnimationController.AnimState.SEATED_CRUISE)
		else:
			rider_anim.set_state(RiderAnimationController.AnimState.ATTACK_COAST)
		var dt_scale: float = 1.0 if player_dist < near_d else (2.0 if player_dist < mid_d else 4.0)
		rider_anim.update_pose(delta * dt_scale, bike_driver, {
			"speed_mps": speed_mps,
			"lean_norm": clampf(visual_roll_rad / deg_to_rad(30.0), -1.0, 1.0),
			"visual_roll_rad": visual_roll_rad,
			"slope_sin": slope_s,
			"pedaling_weight": 1.0 if is_ped else 0.0,
			"is_sprinting": is_sprinting_ai,
			"is_airborne": _air_y > 0.18,
			"crank_rad": crank_rad,
		})
