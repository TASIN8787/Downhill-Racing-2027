class_name ControllerHaptics
extends Node

## Tactile Xbox & PlayStation Controller Haptics (Rumble) Manager.
## Drives continuous terrain/drift feedback at 15 Hz plus crisp impulse pulses for
## landings, hops, combat hits, crashes, countdown beeps, checkpoints, and UI ticks.

var enabled: bool = true
var pulse_count: int = 0
var last_pulse_tag: String = ""

var _cont_accum: float = 0.0
var _impulse_lockout: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _vibrate_all(weak: float, strong: float, duration_s: float, tag: String, is_impulse: bool = false) -> void:
	if not enabled:
		return
	if is_impulse:
		pulse_count += 1
		last_pulse_tag = tag
		_impulse_lockout = maxf(_impulse_lockout, minf(duration_s, 0.45))
	var pads: Array[int] = Input.get_connected_joypads()
	if pads.is_empty():
		return
	var w: float = clampf(weak, 0.0, 1.0)
	var s: float = clampf(strong, 0.0, 1.0)
	for dev_id in pads:
		Input.start_joy_vibration(dev_id, w, s, duration_s)

func stop_all() -> void:
	for dev_id in Input.get_connected_joypads():
		Input.stop_joy_vibration(dev_id)

func update_continuous(delta: float, bike_phys: DownhillBikePhysics, active: bool) -> void:
	if _impulse_lockout > 0.0:
		_impulse_lockout = maxf(0.0, _impulse_lockout - delta)
	if not enabled or not active or bike_phys == null:
		return
	if _impulse_lockout > 0.0:
		return
	_cont_accum += delta
	if _cont_accum < 0.065: # 15 Hz efficient controller update
		return
	_cont_accum = 0.0

	if bike_phys.is_airborne or not (bike_phys.front_grounded or bike_phys.rear_grounded):
		return
	var spd: float = bike_phys.speed_mps
	if spd < 4.5:
		return
	var surf: String = bike_phys.current_surface.to_lower()
	var rough_mult: float = 1.35 if (surf.contains("gravel") or surf.contains("scree") or surf.contains("rock")) else 1.0
	var weak: float = clampf((spd - 4.5) / 28.0, 0.0, 0.24) * rough_mult
	var strong: float = 0.0
	if absf(bike_phys.drift_slip_rad) > deg_to_rad(5.0) or bike_phys.current_slip_norm > 0.45:
		strong = clampf(bike_phys.current_slip_norm * 0.26, 0.06, 0.24)
		weak = maxf(weak, 0.26)
	elif bike_phys.is_sprinting:
		weak = maxf(weak, 0.14)
	_vibrate_all(weak, strong, 0.08, "road_loop", false)

func pulse_landing(impact_v: float) -> void:
	var k: float = clampf(impact_v / 11.0, 0.25, 1.0)
	_vibrate_all(0.55 * k, 0.85 * k, 0.18 + 0.12 * k, "landing", true)

func pulse_combat_hit(heavy: bool) -> void:
	_vibrate_all(0.65 if heavy else 0.45, 0.95 if heavy else 0.65, 0.24 if heavy else 0.16, "combat_hit", true)

func pulse_got_hit(heavy: bool) -> void:
	_vibrate_all(0.85 if heavy else 0.60, 1.00 if heavy else 0.78, 0.30 if heavy else 0.20, "got_hit", true)

func pulse_crash() -> void:
	_vibrate_all(1.0, 1.0, 0.48, "crash", true)

func pulse_hop() -> void:
	_vibrate_all(0.32, 0.16, 0.09, "hop", true)

func pulse_countdown(is_go: bool) -> void:
	_vibrate_all(0.55 if is_go else 0.25, 0.75 if is_go else 0.18, 0.22 if is_go else 0.10, "countdown", true)

func pulse_checkpoint() -> void:
	_vibrate_all(0.38, 0.22, 0.12, "checkpoint", true)

func pulse_ui_tick() -> void:
	if _impulse_lockout > 0.0:
		return
	_vibrate_all(0.14, 0.0, 0.035, "ui_tick", false)
