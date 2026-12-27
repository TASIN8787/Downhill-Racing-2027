class_name ControllerHaptics
extends Node

## Multi-Stage Tactile Xbox & PlayStation Controller Haptics Engine for Downhill Racing 2027.
## - Zero-allocation priority step queue for layered dual-motor impact waveforms
## - Progressive front brake bite + ABS chatter, rear tire-skid rumble, handbrake drift pulse
## - Distinct tactile feedback for:
##     * Hard vs soft obstacle/guardrail/wall collisions
##     * Bike-to-bike rival frame bumps
##     * Outgoing combat swings (punch/kick) & layered impact hits
##     * Incoming opponent punches & heavy kicks (double-jolt / side-slam)
##     * Landings, bunny hops, crashes, countdown beeps, checkpoints & UI ticks

var enabled: bool = true
var pulse_count: int = 0
var last_pulse_tag: String = ""
var last_brake_rumble: float = 0.0

var _cont_accum: float = 0.0
var _brake_phase: float = 0.0
var _drift_phase: float = 0.0
var _seq_steps: Array[Array] = [] # each: [weak, strong, duration_s]
var _seq_idx: int = 0
var _seq_timer: float = 0.0
var _seq_priority: int = 0
var _impulse_lockout: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(delta: float) -> void:
	if _impulse_lockout > 0.0:
		_impulse_lockout = maxf(0.0, _impulse_lockout - delta)
	if _seq_steps.is_empty():
		return
	_seq_timer -= delta
	if _seq_timer <= 0.0:
		_seq_idx += 1
		if _seq_idx >= _seq_steps.size():
			_seq_steps.clear()
			_seq_idx = 0
			_seq_priority = 0
			return
		var st: Array = _seq_steps[_seq_idx]
		_send_raw(float(st[0]), float(st[1]), float(st[2]))
		_seq_timer = float(st[2])

func _send_raw(weak: float, strong: float, duration_s: float) -> void:
	if not enabled:
		return
	var pads: Array[int] = Input.get_connected_joypads()
	if pads.is_empty():
		return
	var w: float = clampf(weak, 0.0, 1.0)
	var s: float = clampf(strong, 0.0, 1.0)
	for dev_id in pads:
		Input.start_joy_vibration(dev_id, w, s, duration_s)

func _play_seq(steps: Array[Array], priority: int, tag: String) -> void:
	if not enabled or steps.is_empty():
		return
	pulse_count += 1
	last_pulse_tag = tag
	if priority < _seq_priority and not _seq_steps.is_empty():
		return
	_seq_steps = steps
	_seq_idx = 0
	_seq_priority = priority
	var total_dur: float = 0.0
	for s in steps:
		total_dur += float(s[2])
	_impulse_lockout = maxf(_impulse_lockout, minf(total_dur, 0.55))
	var st0: Array = _seq_steps[0]
	_send_raw(float(st0[0]), float(st0[1]), float(st0[2]))
	_seq_timer = float(st0[2])

func stop_all() -> void:
	_seq_steps.clear()
	_seq_idx = 0
	_seq_priority = 0
	_seq_timer = 0.0
	_impulse_lockout = 0.0
	last_brake_rumble = 0.0
	for dev_id in Input.get_connected_joypads():
		Input.stop_joy_vibration(dev_id)

func update_continuous(delta: float, bike_phys: DownhillBikePhysics, active: bool) -> void:
	if not enabled or not active or bike_phys == null:
		last_brake_rumble = 0.0
		return
	_brake_phase += delta * 28.0
	_drift_phase += delta * 75.4 # ~12 Hz rhythmic tail-slide pulse
	if _impulse_lockout > 0.0 or not _seq_steps.is_empty():
		return
	_cont_accum += delta
	if _cont_accum < 0.055: # ~18 Hz crisp brake/terrain texture updates
		return
	_cont_accum = 0.0

	if bike_phys.is_airborne or not (bike_phys.front_grounded or bike_phys.rear_grounded):
		last_brake_rumble = 0.0
		return
	var spd: float = bike_phys.speed_mps
	if spd < 1.2:
		last_brake_rumble = 0.0
		return

	var inp: Dictionary = bike_phys.last_input
	var brk_f: float = float(inp.get("brake_front", 0.0))
	var brk_r: float = float(inp.get("brake_rear", 0.0))
	var surf: String = bike_phys.current_surface.to_lower()
	var is_loose: bool = surf.contains("gravel") or surf.contains("scree") or surf.contains("rock") or surf.contains("mud") or surf.contains("snow")
	var rough_mult: float = 1.38 if is_loose else 1.0
	var spd_n: float = clampf((spd - 2.0) / 24.0, 0.0, 1.0)

	# Baseline terrain chatter & suspension bump roughness
	var weak: float = clampf(spd_n * 0.22 * rough_mult + bike_phys.roughness_energy * 0.28, 0.0, 0.45)
	var strong: float = clampf(bike_phys.roughness_energy * 0.20, 0.0, 0.26)

	# 1. Front Hydraulic Disc Brake bite + subtle ABS chatter on hard loose braking
	var brake_mag: float = 0.0
	if brk_f > 0.10 and spd > 2.0:
		var abs_mod: float = (0.72 + 0.28 * sin(_brake_phase)) if (brk_f > 0.55 and is_loose) else 1.0
		var f_bite: float = clampf(brk_f * (0.28 + spd_n * 0.36) * abs_mod, 0.0, 0.68)
		weak = maxf(weak, f_bite)
		strong = maxf(strong, f_bite * 0.26)
		brake_mag = maxf(brake_mag, f_bite)

	# 2. Rear Brake tire-skid low-frequency rumble
	if brk_r > 0.10 and spd > 2.0:
		var r_skid: float = clampf(brk_r * (0.22 + spd_n * 0.42 + bike_phys.current_slip_norm * 0.22), 0.0, 0.72)
		strong = maxf(strong, r_skid)
		weak = maxf(weak, r_skid * 0.38)
		brake_mag = maxf(brake_mag, r_skid)

	# 3. Handbrake Drift rhythmic 12 Hz tail-slide alternating motors
	if bike_phys.is_handbraking and spd > 2.5:
		var alt: float = 0.5 + 0.5 * sin(_drift_phase)
		strong = maxf(strong, lerpf(0.28, 0.68, alt))
		weak = maxf(weak, lerpf(0.54, 0.24, alt))
		brake_mag = maxf(brake_mag, 0.65)
	elif bike_phys.is_stoppie and spd > 2.2:
		weak = maxf(weak, 0.48)
		strong = maxf(strong, 0.24)
		brake_mag = maxf(brake_mag, 0.48)
	elif bike_phys.current_slip_norm > 0.45:
		strong = maxf(strong, clampf(bike_phys.current_slip_norm * 0.36, 0.10, 0.38))
		weak = maxf(weak, 0.32)
	elif bike_phys.is_sprinting:
		weak = maxf(weak, 0.16)

	last_brake_rumble = brake_mag
	if weak > 0.03 or strong > 0.03:
		_send_raw(weak, strong, 0.07)

func pulse_collision(impact_speed_mps: float, is_soft: bool) -> void:
	var k: float = clampf(impact_speed_mps / 10.0, 0.28, 1.0)
	if is_soft:
		# Elastic B-net / tape brush bounce
		_play_seq([
			[0.42 * k, 0.28 * k, 0.06],
			[0.24 * k, 0.44 * k, 0.09],
			[0.10 * k, 0.16 * k, 0.06],
		], 3, "collision_soft")
	else:
		# Hard tree / rock / wood / wall impact slam + frame ring-down
		_play_seq([
			[0.95 * k, 1.00 * k, 0.075],
			[0.52 * k, 0.72 * k, 0.095],
			[0.22 * k, 0.30 * k, 0.080],
		], 4, "collision_hard")

func pulse_bike_bump(intensity: float = 0.6) -> void:
	var k: float = clampf(intensity, 0.30, 1.0)
	_play_seq([
		[0.58 * k, 0.68 * k, 0.055],
		[0.18 * k, 0.22 * k, 0.035],
		[0.44 * k, 0.56 * k, 0.065],
	], 3, "bike_bump")

func pulse_combat_swing(is_kick: bool) -> void:
	# Instant tactile arm/leg snap whoosh when throwing punch or kick (even on miss!)
	if is_kick:
		_play_seq([
			[0.28, 0.38, 0.055],
			[0.14, 0.18, 0.045],
		], 2, "swing_kick")
	else:
		_play_seq([
			[0.26, 0.16, 0.045],
		], 2, "swing_punch")

func pulse_combat_hit(heavy: bool) -> void:
	if heavy:
		# Player heavy kick: crisp boot crack -> massive body knockback -> decay
		_play_seq([
			[0.88, 0.62, 0.045],
			[0.64, 1.00, 0.115],
			[0.28, 0.45, 0.090],
		], 4, "combat_kick_hit")
	else:
		# Player punch: sharp knuckle snap -> solid shoulder thud
		_play_seq([
			[0.84, 0.44, 0.040],
			[0.42, 0.76, 0.085],
			[0.16, 0.28, 0.055],
		], 4, "combat_punch_hit")

func pulse_got_hit(heavy: bool) -> void:
	if heavy:
		# Opponent kicked player: massive side-slam + handlebar wobble jolt
		_play_seq([
			[1.00, 1.00, 0.090],
			[0.32, 0.48, 0.045],
			[0.74, 0.90, 0.110],
			[0.28, 0.36, 0.085],
		], 5, "got_kicked")
	else:
		# Opponent punched player: staggered double-jolt shock
		_play_seq([
			[0.88, 0.84, 0.065],
			[0.22, 0.24, 0.040],
			[0.54, 0.66, 0.085],
		], 5, "got_punched")

func pulse_landing(impact_v: float) -> void:
	var k: float = clampf(impact_v / 11.0, 0.28, 1.0)
	_play_seq([
		[0.48 * k, 0.92 * k, 0.075],
		[0.62 * k, 0.56 * k, 0.095],
		[0.20 * k, 0.24 * k, 0.070],
	], 3, "landing")

func pulse_crash() -> void:
	_play_seq([
		[1.00, 1.00, 0.16],
		[0.65, 0.92, 0.14],
		[0.42, 0.68, 0.12],
		[0.20, 0.32, 0.10],
	], 6, "crash")

func pulse_hop() -> void:
	_play_seq([
		[0.28, 0.24, 0.045],
		[0.40, 0.18, 0.055],
	], 2, "hop")

func pulse_countdown(is_go: bool) -> void:
	if is_go:
		_play_seq([[0.60, 0.80, 0.18]], 2, "countdown_go")
	else:
		_play_seq([[0.28, 0.20, 0.09]], 1, "countdown_tick")

func pulse_checkpoint() -> void:
	_play_seq([
		[0.34, 0.18, 0.06],
		[0.48, 0.26, 0.08],
	], 2, "checkpoint")

func pulse_ui_tick() -> void:
	if _impulse_lockout > 0.0 or not _seq_steps.is_empty():
		return
	_send_raw(0.14, 0.0, 0.032)
