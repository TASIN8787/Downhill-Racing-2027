class_name ControllerInputSetup
extends RefCounted

## Full Xbox (XInput) & PlayStation (DualSense / DualShock) Gamepad Auto-Binder
## plus live controller family detection for dynamic Xbox (A/B/X/Y/LB/RB) vs
## PlayStation (✕/○/□/△/L1/R1) button glyph bars across Main Menu, Pause & Gameplay!

static var _bound_once: bool = false

static func _has_joy_button(action: StringName, btn: JoyButton) -> bool:
	if not InputMap.has_action(action):
		return false
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == btn:
			return true
	return false

static func _has_joy_axis(action: StringName, axis: JoyAxis, axis_val: float) -> bool:
	if not InputMap.has_action(action):
		return false
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadMotion:
			var jm := ev as InputEventJoypadMotion
			if jm.axis == axis and signf(jm.axis_value) == signf(axis_val):
				return true
	return false

static func _add_btn(action: StringName, btn: JoyButton) -> int:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	if _has_joy_button(action, btn):
		return 0
	var ev := InputEventJoypadButton.new()
	ev.button_index = btn
	ev.device = -1
	InputMap.action_add_event(action, ev)
	return 1

static func _add_axis(action: StringName, axis: JoyAxis, axis_val: float) -> int:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	if _has_joy_axis(action, axis, axis_val):
		return 0
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = axis_val
	ev.device = -1
	InputMap.action_add_event(action, ev)
	return 1

static func ensure_controller_bindings() -> int:
	var added: int = 0
	# Core Driving & Analog Controls (Xbox & PlayStation Standard Layout)
	added += _add_axis(&"throttle_forward", JOY_AXIS_TRIGGER_RIGHT, 1.0)    # RT / R2
	added += _add_axis(&"brake_rear", JOY_AXIS_TRIGGER_LEFT, 1.0)           # LT / L2
	added += _add_btn(&"brake_front", JOY_BUTTON_LEFT_SHOULDER)             # LB / L1
	added += _add_btn(&"handbrake_drift", JOY_BUTTON_RIGHT_SHOULDER)        # RB / R1
	added += _add_axis(&"steer_left", JOY_AXIS_LEFT_X, -1.0)                # L-Stick Left
	added += _add_axis(&"steer_right", JOY_AXIS_LEFT_X, 1.0)                # L-Stick Right

	# Jump, Sprint, Wheelie / Stoppie & Stunts
	added += _add_btn(&"jump_hop", JOY_BUTTON_A)                            # A / Cross
	added += _add_btn(&"sprint_tuck", JOY_BUTTON_B)                         # B / Circle
	added += _add_btn(&"sprint_tuck", JOY_BUTTON_LEFT_STICK)                # L3 Sprint Alt
	added += _add_axis(&"trick_wheelie", JOY_AXIS_LEFT_Y, 1.0)              # L-Stick Pull Back
	added += _add_axis(&"trick_stoppie", JOY_AXIS_LEFT_Y, -1.0)             # L-Stick Push Forward
	added += _add_btn(&"trick_whip", JOY_BUTTON_X)                          # X / Square (Air Whip)
	added += _add_btn(&"stunt_special", JOY_BUTTON_Y)                       # Y / Triangle (Superman/No-Hander)

	# Combat (Ground Punches on X/Y + Kicks on D-Pad Left/Right)
	added += _add_btn(&"attack_punch_l", JOY_BUTTON_X)                      # X / Square
	added += _add_btn(&"attack_punch_r", JOY_BUTTON_Y)                      # Y / Triangle
	added += _add_btn(&"attack_kick_l", JOY_BUTTON_DPAD_LEFT)               # D-Pad Left
	added += _add_btn(&"attack_kick_r", JOY_BUTTON_DPAD_RIGHT)              # D-Pad Right

	# Camera, Dismount, Push Bike, Respawn & Pause
	added += _add_btn(&"cam_cycle", JOY_BUTTON_DPAD_UP)                     # D-Pad Up
	added += _add_btn(&"mount_dismount", JOY_BUTTON_DPAD_DOWN)              # D-Pad Down
	added += _add_btn(&"push_bike", JOY_BUTTON_RIGHT_STICK)                 # R3
	added += _add_btn(&"respawn_reset", JOY_BUTTON_BACK)                    # View / Share
	added += _add_btn(&"pause_toggle", JOY_BUTTON_START)                    # Menu / Options

	# Menu & UI Navigation (Xbox & PlayStation full focus navigation!)
	added += _add_btn(&"ui_accept", JOY_BUTTON_A)
	added += _add_btn(&"ui_cancel", JOY_BUTTON_B)
	added += _add_btn(&"ui_up", JOY_BUTTON_DPAD_UP)
	added += _add_btn(&"ui_down", JOY_BUTTON_DPAD_DOWN)
	added += _add_btn(&"ui_left", JOY_BUTTON_DPAD_LEFT)
	added += _add_btn(&"ui_right", JOY_BUTTON_DPAD_RIGHT)
	added += _add_axis(&"ui_up", JOY_AXIS_LEFT_Y, -1.0)
	added += _add_axis(&"ui_down", JOY_AXIS_LEFT_Y, 1.0)
	added += _add_axis(&"ui_left", JOY_AXIS_LEFT_X, -1.0)
	added += _add_axis(&"ui_right", JOY_AXIS_LEFT_X, 1.0)
	added += _add_btn(&"ui_page_up", JOY_BUTTON_LEFT_SHOULDER)
	added += _add_btn(&"ui_page_down", JOY_BUTTON_RIGHT_SHOULDER)

	_bound_once = true
	return count_bound_joypad_actions()

static func count_bound_joypad_actions() -> int:
	var n: int = 0
	for act in [
		&"throttle_forward", &"brake_rear", &"brake_front", &"handbrake_drift",
		&"steer_left", &"steer_right", &"jump_hop", &"sprint_tuck",
		&"trick_wheelie", &"trick_stoppie", &"trick_whip", &"stunt_special",
		&"attack_punch_l", &"attack_punch_r", &"attack_kick_l", &"attack_kick_r",
		&"cam_cycle", &"mount_dismount", &"respawn_reset", &"ui_accept", &"ui_cancel"
	]:
		if not InputMap.has_action(act):
			continue
		for ev in InputMap.action_get_events(act):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				n += 1
				break
	return n

static func get_controller_family() -> String:
	var pads: Array[int] = Input.get_connected_joypads()
	if pads.is_empty():
		return "hybrid"
	var nm: String = Input.get_joy_name(pads[0]).to_lower()
	if nm.contains("dualsense") or nm.contains("dualshock") or nm.contains("ps5") or nm.contains("ps4") or nm.contains("playstation") or nm.contains("sony") or nm.contains("wireless controller"):
		return "playstation"
	return "xbox"

static func get_prompt_bar(context: String = "menu") -> String:
	var fam: String = get_controller_family()
	if context == "pause":
		if fam == "playstation":
			return "[✕] Select   •   [○] Resume   •   [L1/R1] Switch Tabs   •   [Options] Exit Pause"
		elif fam == "xbox":
			return "[A] Select   •   [B] Resume   •   [LB/RB] Switch Tabs   •   [Menu] Exit Pause"
		return "ESC / P / [B/○] Resume   •   [A/✕] Select   •   [LB/RB | L1/R1] Tabs   •   RT/R2 Pedal   •   LT/L2 Brake   •   RB/R1 Drift"
	if fam == "playstation":
		return "[L-Stick / D-Pad] Navigate   •   [✕] Confirm   •   [○] Back   •   [L1 / R1] Cycle Track / Bike / Rider"
	elif fam == "xbox":
		return "[L-Stick / D-Pad] Navigate   •   [A] Confirm   •   [B] Back   •   [LB / RB] Cycle Track / Bike / Rider"
	return "WASD / Arrows / Gamepad   •   [A / ✕] Select   •   [B / ○] Back   •   [LB/RB | L1/R1] Cycle   •   Online Cloud & LAN Ready"
