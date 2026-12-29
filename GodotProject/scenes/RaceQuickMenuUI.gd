class_name RaceQuickMenuUI
extends CanvasLayer

## Reference-Sheet-Matched In-Game HUD + Pause & Navigation Overlay (layer = 10).
## Brand Palette (Exact Design Sheet Spec):
##   Carbon Dark #0C0F14 | Deep Slate #1A222D | Neon Cyan #00E5FF
##   Volt Yellow #DFFF00 | Nitro Orange #FF5500 | Clean White #FFFFFF
## Features:
##   - Top-Left: Track # / Name | Rank + Checkpoint Indicator
##   - Top-Right: Run Timer + Live Split Times (FPS hidden by default!)
##   - Right-Mid: Sleek TRICK & DRIFT POINTS callout pill
##   - Bottom-Left: Dynamic Minimap + Live In-Game Elevation Profile mini-graph
##   - Bottom-Right: Cadence / Heart Rate / Power + Radial Speedo + Volt Stamina Arc + SPRINT READY
##   - Pause Menu & Results: Exact DOWNHILL RACING 2027 Logo + Neon Speed Emblem + Resolution & Display Mode!

signal weather_selected(preset_id: String)
signal auto_weather_toggled(enabled: bool)
signal map_selected(map_idx: int)
signal teleport_requested(zone: String)
signal racer_cycle_requested()
signal cam_cycle_requested()
signal respawn_requested()
signal sprint_button_toggled(active: bool)
signal pause_toggled(paused: bool)
signal checkpoint_restart_requested()
signal run_restart_requested()
signal photo_mode_toggled(active: bool)
signal quality_preset_changed(tier_idx: int)
signal racer_selected(pair_idx: int)
signal vsync_changed(mode: int)
signal next_track_requested()
signal return_to_main_menu_requested()
signal graphics_setting_changed(key: String, value: Variant)
signal ui_sound_requested(kind: String)
signal mp_map_vote_cast(map_idx: int)
signal mp_launch_voted_requested()

const WEATHER_LABELS: Array[String] = ["Clear", "Overcast", "Wet Mud", "Heavy Rain", "Snow", "Fog"]
const WEATHER_IDS: Array[String] = ["clear", "overcast", "wet_mud", "heavy_rain", "alpine_snow", "valley_fog"]
const MAP_META: Array[Dictionary] = [
	{"num": "01", "code": "ARG", "name": "Condor Ridge Descent", "country": "Argentina", "disc": "Alpine Ridge & Bowl", "diff": "MED", "len": "6.1 KM", "drop": "-943M"},
	{"num": "02", "code": "BGD", "name": "Sangu Ridge Run", "country": "Bangladesh", "disc": "Bamboo Switchbacks", "diff": "HARD", "len": "5.3 KM", "drop": "-884M"},
	{"num": "03", "code": "BRA", "name": "Araucaria Rush", "country": "Brazil", "disc": "Freeride Big-Air", "diff": "MED", "len": "6.5 KM", "drop": "-740M"},
	{"num": "04", "code": "IND", "name": "Deodar Descent", "country": "India", "disc": "Himalayan Endurance", "diff": "EXP", "len": "7.2 KM", "drop": "-960M"},
	{"num": "05", "code": "ITA", "name": "Pale Spire Downhill", "country": "Italy", "disc": "Dolomite Scree", "diff": "HARD", "len": "5.8 KM", "drop": "-880M"},
	{"num": "06", "code": "ENG", "name": "Slate & Fell", "country": "England", "disc": "Wet Slate Quarry", "diff": "HARD", "len": "5.5 KM", "drop": "-680M"},
]
const GARAGE_PAIRS: Array[Dictionary] = [
	{"rider": "Pessi Penlassino", "bike": "BIKE-001 Carbon Pro", "spd": 88, "susp": 87, "hand": 86, "grip": 87},
	{"rider": "Shahi Padnan", "bike": "BIKE-002 Ridge Runner", "spd": 82, "susp": 78, "hand": 95, "grip": 89},
	{"rider": "Tassi Junior", "bike": "BIKE-003 Apex DH", "spd": 92, "susp": 97, "hand": 81, "grip": 85},
	{"rider": "Samira Samiri", "bike": "BIKE-004 Kronos Air", "spd": 85, "susp": 82, "hand": 90, "grip": 84},
	{"rider": "Anito Papareo", "bike": "BIKE-005 Chimera GF", "spd": 97, "susp": 92, "hand": 79, "grip": 82},
	{"rider": "Rijlo Puff", "bike": "BIKE-006 Raptor Trail", "spd": 79, "susp": 84, "hand": 91, "grip": 95},
]
const VSYNC_NAMES: Array[String] = ["Off", "On", "Adaptive"]

const COL_DARK := Color("#0C0F14")
const COL_SLATE := Color("#1A222D")
const COL_CYAN := Color("#00E5FF")
const COL_VOLT := Color("#DFFF00")
const COL_ORANGE := Color("#FF5500")
const COL_WHITE := Color("#FFFFFF")
const COL_GLASS := Color(0.047, 0.059, 0.078, 0.36)
const COL_GLASS_HEAVY := Color(0.047, 0.059, 0.078, 0.72)
const COL_HUD_BORDER := Color(0.24, 0.36, 0.46, 0.45)
const COL_TEXT_STROKE := Color(0.0, 0.0, 0.0, 0.92)
const COL_MUTED := Color(0.70, 0.78, 0.86, 0.90)

# ---------------------------------------------------------------------------
# Custom-drawn Zoomed, Player-Centered, Heading-Up Auto-Rotating Minimap
# ---------------------------------------------------------------------------
class MinimapControl extends Control:
	var points_2d: PackedVector2Array = PackedVector2Array()
	var cp_fracs: PackedFloat32Array = PackedFloat32Array([0.18, 0.36, 0.54, 0.72, 0.90])
	var npc_fracs: PackedFloat32Array = PackedFloat32Array()
	var npc_xz: PackedVector2Array = PackedVector2Array()
	var player_xz: Vector2 = Vector2.ZERO
	var player_yaw: float = 0.0
	var _smooth_yaw: float = 0.0
	var _has_live_pose: bool = false
	var view_radius_m: float = 115.0
	var progress_01: float = 0.0
	var accent: Color = Color("#00E5FF")

	func set_track_points(pts: PackedVector2Array, cps: PackedFloat32Array, acc: Color) -> void:
		points_2d = pts; cp_fracs = cps; accent = acc
		_has_live_pose = false
		queue_redraw()

	func set_live_pose(p_xz: Vector2, p_yaw: float, n_xz: PackedVector2Array, prog: float) -> void:
		if not _has_live_pose:
			_smooth_yaw = p_yaw
			_has_live_pose = true
		else:
			_smooth_yaw = lerp_angle(_smooth_yaw, p_yaw, 0.28)
		player_xz = p_xz
		player_yaw = p_yaw
		npc_xz = n_xz
		progress_01 = prog
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.047, 0.059, 0.078, 0.32), true)
		if points_2d.size() >= 2:
			var split_i: int = clampi(int(round(progress_01 * float(points_2d.size() - 1))), 1, points_2d.size() - 1)
			var p_pos: Vector2 = player_xz if _has_live_pose else points_2d[split_i]
			var fwd_2d := Vector2(-sin(_smooth_yaw), -cos(_smooth_yaw))
			var rgt_2d := Vector2(cos(_smooth_yaw), -sin(_smooth_yaw))
			if not _has_live_pose:
				var fi: int = mini(split_i + 1, points_2d.size() - 1)
				var pi: int = maxi(split_i - 1, 0)
				var td: Vector2 = points_2d[fi] - points_2d[pi]
				if td.length_squared() > 0.01:
					fwd_2d = td.normalized()
					rgt_2d = Vector2(-fwd_2d.y, fwd_2d.x)
			var center := Vector2(size.x * 0.5, size.y * 0.64)
			var px_per_m: float = (minf(size.x, size.y) * 0.5) / maxf(20.0, view_radius_m)

			var scr_pts := PackedVector2Array()
			scr_pts.resize(points_2d.size())
			for i in range(points_2d.size()):
				var d: Vector2 = points_2d[i] - p_pos
				scr_pts[i] = center + Vector2(d.dot(rgt_2d) * px_per_m, -d.dot(fwd_2d) * px_per_m)

			draw_polyline(scr_pts, Color(0.0, 0.0, 0.0, 0.55), 9.0, true)
			draw_polyline(scr_pts, Color(1.0, 1.0, 1.0, 0.50), 5.2, true)
			if split_i >= 1:
				var done_pts := scr_pts.slice(0, split_i + 1)
				if done_pts.size() >= 2:
					draw_polyline(done_pts, Color("#00E5FF"), 5.4, true)

			for cf in cp_fracs:
				var ci: int = clampi(int(round(cf * float(scr_pts.size() - 1))), 0, scr_pts.size() - 1)
				draw_circle(scr_pts[ci], 4.2, Color(0.0, 0.0, 0.0, 0.72))
				draw_circle(scr_pts[ci], 3.0, Color.WHITE)

			var fin_p: Vector2 = scr_pts[scr_pts.size() - 1]
			draw_circle(fin_p, 5.2, Color("#0C0F14"))
			draw_circle(fin_p, 3.6, Color("#DFFF00"))

			if not npc_xz.is_empty():
				for nw in npc_xz:
					var dn: Vector2 = nw - p_pos
					var ns: Vector2 = center + Vector2(dn.dot(rgt_2d) * px_per_m, -dn.dot(fwd_2d) * px_per_m)
					draw_circle(ns, 4.4, Color(0.0, 0.0, 0.0, 0.85))
					draw_circle(ns, 3.0, Color("#FF5500"))
			else:
				for nf in npc_fracs:
					var ni: int = clampi(int(round(nf * float(scr_pts.size() - 1))), 0, scr_pts.size() - 1)
					draw_circle(scr_pts[ni], 4.4, Color(0.0, 0.0, 0.0, 0.85))
					draw_circle(scr_pts[ni], 3.0, Color("#FF5500"))

			# Player directional chevron locked at center pointing STRAIGHT UP!
			var tri := PackedVector2Array([
				center + Vector2(0.0, -8.5),
				center + Vector2(-5.5, 5.5),
				center + Vector2(0.0, 2.5),
				center + Vector2(5.5, 5.5),
			])
			draw_colored_polygon(tri, Color("#DFFF00"))
			draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[3], tri[0]]), Color("#0C0F14"), 1.6, true)

			# Auto-rotating North compass indicator around perimeter
			var n_world := Vector2(0.0, -1.0)
			var n_dir := Vector2(n_world.dot(rgt_2d), -n_world.dot(fwd_2d))
			if n_dir.length_squared() > 0.001:
				n_dir = n_dir.normalized()
			var np := Vector2(size.x * 0.5, size.y * 0.5) + n_dir * (minf(size.x, size.y) * 0.42)
			np.x = clampf(np.x, 11.0, size.x - 11.0)
			np.y = clampf(np.y, 12.0, size.y - 10.0)
			var font: Font = ThemeDB.fallback_font
			var n_sz := font.get_string_size("N", HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
			var n_pos := np + Vector2(-n_sz.x * 0.5, 3.5)
			draw_string_outline(font, n_pos, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 2, Color(0.0, 0.0, 0.0, 0.92))
			draw_string(font, n_pos, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#00E5FF"))

		draw_rect(Rect2(Vector2.ZERO, size), Color(0.24, 0.36, 0.46, 0.55), false, 1.5)

# ---------------------------------------------------------------------------
# Burnout Paradise-Inspired Horizontal Boost / Stamina Gauge (Pure MTB HUD!)
# ---------------------------------------------------------------------------
class BoostStaminaControl extends Control:
	var stamina_01: float = 1.0
	var exhausted: bool = false
	var is_sprinting: bool = false
	var accent: Color = Color("#00E5FF")
	var pulse_phase: float = 0.0

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var font: Font = ThemeDB.fallback_font
		var str_out := Color(0.0, 0.0, 0.0, 0.94)
		var pct_i: int = int(round(clampf(stamina_01, 0.0, 1.0) * 100.0))

		var frame_col: Color = Color(0.28, 0.44, 0.56, 0.85)
		var badge_col: Color = Color("#FFD000")
		var status_str: String = "STAMINA  %d%%" % pct_i
		if exhausted:
			frame_col = Color("#FF4D00")
			badge_col = Color("#FF5A1F")
			status_str = "RECOVERING  %d%%" % pct_i
		elif is_sprinting:
			frame_col = Color("#00E5FF")
			badge_col = Color("#00F0FF")
			status_str = "SPRINTING!  %d%%" % pct_i
		elif stamina_01 >= 0.99:
			frame_col = Color("#DFFF00")
			badge_col = Color("#DFFF00")
			status_str = "STAMINA FULL  100%"

		# Stylized chevron / lightning icon on top-left
		var bolt := PackedVector2Array([
			Vector2(18.0, 3.0), Vector2(24.0, 3.0), Vector2(20.0, 9.0),
			Vector2(25.0, 9.0), Vector2(15.5, 17.0), Vector2(18.5, 11.0),
			Vector2(14.0, 11.0),
		])
		draw_colored_polygon(bolt, badge_col)

		draw_string_outline(font, Vector2(29.0, 14.5), "STAMINA", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, str_out)
		draw_string(font, Vector2(29.0, 14.5), "STAMINA", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		var st_sz := font.get_string_size(status_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
		var st_pos := Vector2(w - 18.0 - st_sz.x, 14.0)
		draw_string_outline(font, st_pos, status_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 2, str_out)
		draw_string(font, st_pos, status_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, badge_col)

		# Slanted Burnout-style parallelogram nitro frame
		var skew: float = 12.0
		var y0: float = 20.0
		var y1: float = 54.0
		var x_l: float = 14.0
		var x_r: float = w - 6.0
		var outer_poly := PackedVector2Array([
			Vector2(x_l + skew, y0),
			Vector2(x_r, y0),
			Vector2(x_r - skew, y1),
			Vector2(x_l, y1),
		])
		if is_sprinting or stamina_01 >= 0.99:
			var glow_a: float = 0.22 + 0.14 * sin(pulse_phase * 8.0) if is_sprinting else 0.14
			var glow_poly := PackedVector2Array([
				Vector2(x_l + skew - 3.0, y0 - 3.0),
				Vector2(x_r + 3.0, y0 - 3.0),
				Vector2(x_r - skew + 3.0, y1 + 3.0),
				Vector2(x_l - 3.0, y1 + 3.0),
			])
			draw_colored_polygon(glow_poly, Color(badge_col.r, badge_col.g, badge_col.b, glow_a))

		draw_colored_polygon(outer_poly, Color(0.035, 0.048, 0.068, 0.72))
		var border_pts := PackedVector2Array([outer_poly[0], outer_poly[1], outer_poly[2], outer_poly[3], outer_poly[0]])
		draw_polyline(border_pts, frame_col, 2.0, true)

		# 16 angled Burnout nitro cells
		var seg_count: int = 16
		var pad_x: float = 5.0
		var pad_y: float = 5.0
		var gap: float = 2.6
		var inner_l: float = x_l + pad_x
		var inner_r: float = x_r - skew - pad_x
		var track_w: float = maxf(40.0, inner_r - inner_l)
		var cell_w: float = (track_w - gap * float(seg_count - 1)) / float(seg_count)
		var iy0: float = y0 + pad_y
		var iy1: float = y1 - pad_y
		var cell_skew: float = skew * ((iy1 - iy0) / maxf(1.0, y1 - y0))
		var stam_c: float = clampf(stamina_01, 0.0, 1.0)

		for i in range(seg_count):
			var c_l: float = inner_l + float(i) * (cell_w + gap)
			var c_r: float = c_l + cell_w
			var bg_cell := PackedVector2Array([
				Vector2(c_l + cell_skew, iy0),
				Vector2(c_r + cell_skew, iy0),
				Vector2(c_r, iy1),
				Vector2(c_l, iy1),
			])
			draw_colored_polygon(bg_cell, Color(0.11, 0.16, 0.22, 0.56))

			var seg_lo: float = float(i) / float(seg_count)
			var seg_hi: float = float(i + 1) / float(seg_count)
			var fill_01: float = clampf((stam_c - seg_lo) / maxf(0.001, seg_hi - seg_lo), 0.0, 1.0)
			if fill_01 > 0.01:
				var f_r: float = c_l + cell_w * fill_01
				var fg_cell := PackedVector2Array([
					Vector2(c_l + cell_skew, iy0),
					Vector2(f_r + cell_skew, iy0),
					Vector2(f_r, iy1),
					Vector2(c_l, iy1),
				])
				var t_bar: float = float(i) / float(seg_count - 1)
				var cell_col: Color
				if exhausted:
					var ex_p: float = 0.72 + 0.28 * sin(pulse_phase * 9.0)
					cell_col = Color("#C81E1E").lerp(Color("#FF6B1A"), t_bar) * Color(ex_p, ex_p, ex_p, 1.0)
				elif is_sprinting:
					var wave: float = 0.5 + 0.5 * sin(pulse_phase * 14.0 - t_bar * 6.5)
					cell_col = Color("#FF6A00").lerp(Color("#00E5FF"), clampf(t_bar * 0.75 + wave * 0.35, 0.0, 1.0))
					cell_col = cell_col.lerp(Color.WHITE, wave * 0.32)
				else:
					cell_col = Color("#FF7A00").lerp(Color("#FFD000"), clampf(t_bar * 1.35, 0.0, 1.0))
					if t_bar > 0.65:
						cell_col = cell_col.lerp(Color("#DFFF00"), (t_bar - 0.65) / 0.35)
				draw_colored_polygon(fg_cell, cell_col)
				# Top specular flame gloss strip
				var sheen_y1: float = lerpf(iy0, iy1, 0.30)
				var sh_skew: float = cell_skew * 0.70
				var sheen_cell := PackedVector2Array([
					Vector2(c_l + cell_skew, iy0),
					Vector2(f_r + cell_skew, iy0),
					Vector2(f_r + sh_skew, sheen_y1),
					Vector2(c_l + sh_skew, sheen_y1),
				])
				draw_colored_polygon(sheen_cell, Color(1.0, 1.0, 1.0, 0.38 if not exhausted else 0.18))

		# 25% recovery threshold tick mark
		var t25_x: float = inner_l + track_w * 0.25
		draw_line(Vector2(t25_x + cell_skew * 0.9, iy0 - 2.0), Vector2(t25_x, iy1 + 2.0), Color(1.0, 1.0, 1.0, 0.48), 1.4, true)

		var sub_txt: String = "WAIT FOR 25% TO RE-ENGAGE" if exhausted else ("SPRINTING ENGAGED!" if is_sprinting else "HOLD SHIFT / B TO SPRINT")
		var sub_sz := font.get_string_size(sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8)
		var sub_pos := Vector2(x_r - skew - 4.0 - sub_sz.x, h - 4.0)
		draw_string_outline(font, sub_pos, sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 2, str_out)
		draw_string(font, sub_pos, sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.82, 0.90, 0.96, 0.92))

# ---------------------------------------------------------------------------
# Custom-drawn Elevation Profile Graph (Used in BOTH In-Game HUD & Pause Overview!)
# ---------------------------------------------------------------------------
class ElevationGraphControl extends Control:
	var elev_32: Array = []
	var progress_01: float = 0.0
	var accent: Color = Color("#00E5FF")
	var compact: bool = false

	func _draw() -> void:
		if compact:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.047, 0.059, 0.078, 0.32), true)
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.24, 0.36, 0.46, 0.55), false, 1.5)
		if elev_32.size() < 2:
			return
		var w: float = size.x; var h: float = size.y
		var pad_l := 6.0; var pad_r := 6.0
		var pad_t := 18.0 if compact else 22.0
		var pad_b := 6.0 if compact else 18.0
		var mn_e: float = 1e9; var mx_e: float = -1e9
		for item in elev_32:
			var e: float = float((item as Array)[1])
			mn_e = minf(mn_e, e); mx_e = maxf(mx_e, e)
		var span_e: float = maxf(10.0, mx_e - mn_e)
		var line_pts := PackedVector2Array(); var fill_pts := PackedVector2Array()
		var gw: float = w - pad_l - pad_r; var gh: float = h - pad_t - pad_b
		fill_pts.append(Vector2(pad_l, h - pad_b))
		for item in elev_32:
			var arr := item as Array
			var px: float = pad_l + float(arr[0]) * gw
			var py: float = pad_t + (1.0 - (float(arr[1]) - mn_e) / span_e) * gh
			line_pts.append(Vector2(px, py)); fill_pts.append(Vector2(px, py))
		fill_pts.append(Vector2(pad_l + gw, h - pad_b))
		for frac in [0.25, 0.50, 0.75]:
			var gx: float = pad_l + frac * gw
			draw_line(Vector2(gx, pad_t - 2.0), Vector2(gx, h - pad_b), Color(1.0, 1.0, 1.0, 0.12), 1.0)
		draw_colored_polygon(fill_pts, Color(0.0, 0.90, 1.0, 0.22))
		draw_polyline(line_pts, Color("#DFFF00"), 2.0, true)
		var marker_i: int = clampi(int(round(progress_01 * float(line_pts.size() - 1))), 0, line_pts.size() - 1)
		var mp: Vector2 = line_pts[marker_i]
		draw_line(Vector2(mp.x, pad_t), Vector2(mp.x, h - pad_b), Color("#00E5FF"), 1.5)
		draw_circle(mp, 4.2, Color("#00E5FF")); draw_circle(mp, 2.0, Color.WHITE)
		var font: Font = ThemeDB.fallback_font
		var str_out := Color(0.0, 0.0, 0.0, 0.92)
		if compact:
			draw_string_outline(font, Vector2(pad_l, 12.0), "ELEVATION PROFILE", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 2, str_out)
			draw_string(font, Vector2(pad_l, 12.0), "ELEVATION PROFILE", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.75, 0.85, 0.94, 0.9))
		else:
			draw_string_outline(font, Vector2(pad_l, h - 4.0), "Summit", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 2, str_out)
			draw_string(font, Vector2(pad_l, h - 4.0), "Summit", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.82, 0.92, 0.85))
			draw_string_outline(font, Vector2(pad_l + gw * 0.23, h - 4.0), "CP1", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 2, str_out)
			draw_string(font, Vector2(pad_l + gw * 0.23, h - 4.0), "CP1", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.82, 0.92, 0.75))
			draw_string_outline(font, Vector2(pad_l + gw * 0.48, h - 4.0), "CP2", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 2, str_out)
			draw_string(font, Vector2(pad_l + gw * 0.48, h - 4.0), "CP2", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.82, 0.92, 0.75))
			draw_string_outline(font, Vector2(pad_l + gw * 0.73, h - 4.0), "CP3", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 2, str_out)
			draw_string(font, Vector2(pad_l + gw * 0.73, h - 4.0), "CP3", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.82, 0.92, 0.75))
			draw_string_outline(font, Vector2(w - pad_r - 28.0, h - 4.0), "Finish", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 2, str_out)
			draw_string(font, Vector2(w - pad_r - 28.0, h - 4.0), "Finish", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.82, 0.92, 0.85))

# ---------------------------------------------------------------------------
# UI Node References & State
# ---------------------------------------------------------------------------
var _root: Control
var _hud_layer: Control
var _hud_tl_stripe: ColorRect
var _hud_tl_label: Label
var _hud_cp_label: Label
var _hud_standings_panel: PanelContainer
var _hud_stand_pos_lbl: Label
var _hud_stand_hdr_lbl: Label
var _hud_stand_rows: Array[Dictionary] = []
var _hud_tr_timer: Label
var _hud_splits_panel: PanelContainer
var _hud_splits_box: VBoxContainer
var _last_splits_key: String = ""
var _hud_fps_panel: PanelContainer
var _hud_fps_lbl: Label
var _fps_accum: float = 0.0
var _show_fps: bool = false
var _minimap: MinimapControl
var _hud_elev: ElevationGraphControl
var _boost_gauge: BoostStaminaControl
var _boost_anim_accum: float = 0.0
var _sprint_btn: Button
var _last_stand_keys: Array[String] = []

var _photo_pill: PanelContainer
var _pause_root: Control
var _pause_subline: Label
var _pause_time_lbl: Label
var _pause_prog_lbl: Label
var _pause_hint_lbl: Label
var _right_area: Control
var _nav_btns: Dictionary = {}
var _tab_overview: Control
var _tab_tracks: Control
var _tab_garage: Control
var _tab_settings: Control
var _tab_controls: Control
var _countdown_lbl: Label
var _results_overlay: Control
var _results_title_lbl: Label
var _results_list_box: VBoxContainer
var _results_restart_btn: Button
var _results_next_btn: Button
var _results_exit_btn: Button
var _results_vote_box: VBoxContainer
var _results_vote_hdr: Label
var _results_vote_timer_lbl: Label
var _results_vote_bar: ProgressBar
var _results_vote_btns: Array[Button] = []
var _results_launch_btn: Button
var _last_vote_ui_key: String = ""
var _teleport_btns: Array[Button] = []
var _admin_mode_unlocked: bool = false
var _is_mp_race: bool = false
var _trick_panel: PanelContainer
var _trick_tag_lbl: Label
var _action_popup_lbl: Label
var _action_popup_timer: float = 0.0

var _st_rank_lbl: Label; var _st_time_lbl: Label; var _st_gold_lbl: Label
var _st_boost_lbl: Label; var _st_slope_lbl: Label; var _st_score_lbl: Label
var _st_air_lbl: Label; var _st_drift_lbl: Label
var _elev_graph: ElevationGraphControl; var _elev_pct_lbl: Label
var _ch_gold_lbl: Label; var _ch_whip_lbl: Label; var _ch_boost_lbl: Label
var _setup_rider_lbl: Label; var _setup_bike_lbl: Label; var _setup_surf_lbl: Label

var _map_card_btns: Array[Button] = []
var _weather_btns: Array[Button] = []
var _auto_weather_btn: Button
var _garage_btns: Array[Button] = []
var _res_btns: Array[Button] = []
var _dmode_btns: Array[Button] = []
var _quality_btns: Array[Button] = []
var _vsync_btns: Array[Button] = []
var _fpscap_btns: Array[Button] = []
var _rscale_btns: Array[Button] = []
var _shadow_btns: Array[Button] = []
var _veg_btns: Array[Button] = []
var _aniso_btns: Array[Button] = []
var _aa_btns: Array[Button] = []
var _wb_btns: Array[Button] = []
var _mus_btns: Array[Button] = []
var _sfx_btns: Array[Button] = []
var _haptics_btn: Button
var _cam_style_btns: Array[Button] = []
var _cam_h_slider: HSlider
var _cam_h_lbl: Label
var _sel_cam_h: float = 0.45
var _pom_btns: Array[Button] = []
var _cloud_btns: Array[Button] = []
var _bloom_btns: Array[Button] = []
var _mblur_btns: Array[Button] = []
var _fps_toggle_btn: Button
var _drs_toggle_btn: Button
var _gpu_info_lbl: Label

var _toast_panel: PanelContainer; var _toast_label: Label; var _toast_timer: float = 0.0
var _missed_cp_panel: PanelContainer; var _missed_cp_title: Label; var _missed_cp_timer_lbl: Label
var _tex_logo: Texture2D; var _tex_emblem: Texture2D

var _sb_card: StyleBoxFlat; var _sb_nav_n: StyleBoxFlat; var _sb_nav_h: StyleBoxFlat; var _sb_nav_active: StyleBoxFlat
var _sb_btn_n: StyleBoxFlat; var _sb_btn_h: StyleBoxFlat; var _sb_btn_active: StyleBoxFlat; var _sb_btn_focus: StyleBoxFlat
var _sb_sprint_ready: StyleBoxFlat; var _sb_sprint_on: StyleBoxFlat; var _sb_sprint_tired: StyleBoxFlat

var _accent_color: Color = COL_CYAN
var _active_map_idx: int = 0; var _active_weather_id: String = "clear"; var _auto_weather_on: bool = true
var _active_pair_idx: int = 0; var _active_quality_idx: int = 0; var _active_vsync_mode: int = 1; var _sel_fpscap_idx: int = 0
var _sel_res_idx: int = 0; var _sel_dmode_idx: int = 0; var _sel_rscale_idx: int = 2; var _sel_shadow_idx: int = 1
var _sel_veg_idx: int = 2; var _sel_aniso_idx: int = 2; var _sel_aa_idx: int = 1; var _sel_wb_idx: int = 0
var _sel_mus_idx: int = 2; var _sel_sfx_idx: int = 2; var _haptics_on: bool = true; var _drs_on: bool = true; var _sel_cam_idx: int = 0
var _sel_pom_idx: int = 0; var _sel_cloud_idx: int = 1; var _sel_bloom_idx: int = 2; var _sel_mblur_idx: int = 1
var _ui_sprint_on: bool = false; var _last_sprint_state: int = -1; var _active_tab: String = "overview"

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists("res://assets/ui_art/logo_downhill_2027.png"):
		_tex_logo = load("res://assets/ui_art/logo_downhill_2027.png") as Texture2D
	if ResourceLoader.exists("res://assets/ui_art/emblem_world_tour.png"):
		_tex_emblem = load("res://assets/ui_art/emblem_world_tour.png") as Texture2D
	_init_styles()
	_build_ui()
	set_race_permissions(false, false)
	set_menu_visible(false)

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_timer = 0.0; _toast_panel.visible = false
		elif _toast_timer < 0.45:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.45, 0.0, 1.0)
	if _action_popup_timer > 0.0 and _trick_panel != null:
		_action_popup_timer -= delta
		if _action_popup_timer <= 0.0:
			_action_popup_timer = 0.0; _trick_panel.visible = false
		elif _action_popup_timer < 0.45:
			_trick_panel.modulate.a = clampf(_action_popup_timer / 0.45, 0.0, 1.0)
	if _boost_gauge != null and _hud_layer != null and _hud_layer.visible and (_boost_gauge.is_sprinting or _boost_gauge.exhausted):
		_boost_gauge.pulse_phase += delta
		_boost_anim_accum += delta
		if _boost_anim_accum >= 0.05:
			_boost_anim_accum = 0.0
			_boost_gauge.queue_redraw()
	if _hud_fps_panel != null:
		_hud_fps_panel.visible = _show_fps and _hud_layer.visible
		if _hud_fps_panel.visible:
			_fps_accum += delta
			if _fps_accum >= 0.25:
				_fps_accum = 0.0
				var fps_i: int = int(Engine.get_frames_per_second())
				_hud_fps_lbl.text = "%d FPS" % fps_i
				_hud_fps_lbl.add_theme_color_override("font_color", COL_VOLT if fps_i >= 52 else (COL_CYAN if fps_i >= 36 else COL_ORANGE))

func _unhandled_input(event: InputEvent) -> void:
	if not _pause_root.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		emit_signal("pause_toggled", false); get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_page_up") or event.is_action_pressed("ui_page_down"):
		var tabs: Array[String] = ["overview", "settings", "controls"]
		if _admin_mode_unlocked and not _is_mp_race:
			tabs.insert(1, "garage")
		var ci: int = maxi(0, tabs.find(_active_tab))
		set_pause_tab(tabs[posmod(ci + (-1 if event.is_action_pressed("ui_page_up") else 1), tabs.size())])
		get_viewport().set_input_as_handled()

func _make_sb(bg: Color, border: Color, rad: int = 6, bw: int = 1, pl: int = 12, pt: int = 8, pr: int = 12, pb: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg; sb.border_color = border
	sb.set_border_width_all(bw); sb.set_corner_radius_all(rad)
	sb.content_margin_left = float(pl); sb.content_margin_right = float(pr)
	sb.content_margin_top = float(pt); sb.content_margin_bottom = float(pb)
	return sb

func _init_styles() -> void:
	_sb_card = _make_sb(COL_GLASS_HEAVY, COL_SLATE, 6, 1, 14, 11, 14, 11)
	_sb_card.border_color = COL_CYAN; _sb_card.border_width_left = 3
	_sb_nav_n = _make_sb(Color(0.047, 0.059, 0.078, 0.86), Color(0.28, 0.40, 0.50, 0.45), 4, 1, 14, 8, 12, 8); _sb_nav_n.border_width_left = 3
	_sb_nav_h = _make_sb(Color(0.0, 0.36, 0.44, 0.94), COL_CYAN, 4, 2, 14, 8, 12, 8)
	_sb_nav_active = _make_sb(COL_CYAN, COL_VOLT, 4, 2, 14, 8, 12, 8)
	_sb_btn_n = _make_sb(COL_SLATE, Color(1, 1, 1, 0.14), 4, 1, 10, 6, 10, 6)
	_sb_btn_h = _make_sb(Color(0.0, 0.36, 0.44, 0.94), COL_CYAN, 4, 2, 10, 6, 10, 6)
	_sb_btn_active = _make_sb(Color(0.0, 0.56, 0.68, 0.96), COL_CYAN, 4, 2, 10, 6, 10, 6)
	_sb_btn_focus = _make_sb(Color(0.06, 0.38, 0.46, 0.96), COL_VOLT, 4, 2, 10, 6, 10, 6)
	_sb_sprint_ready = _make_sb(Color(0.047, 0.059, 0.078, 0.42), COL_VOLT, 10, 1, 8, 2, 8, 2)
	_sb_sprint_on = _make_sb(COL_VOLT, COL_WHITE, 10, 1, 8, 2, 8, 2)
	_sb_sprint_tired = _make_sb(Color(0.32, 0.09, 0.11, 0.56), COL_ORANGE, 10, 1, 8, 2, 8, 2)

func _style_btn(btn: Button, n: StyleBox, h: StyleBox, font_sz: int = 12, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> void:
	btn.focus_mode = Control.FOCUS_ALL; btn.alignment = align
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", COL_DARK if n == _sb_nav_active else COL_WHITE)
	btn.add_theme_color_override("font_hover_color", COL_WHITE)
	btn.add_theme_color_override("font_pressed_color", COL_WHITE)
	btn.add_theme_stylebox_override("normal", n); btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", h); btn.add_theme_stylebox_override("focus", _sb_btn_focus)
	btn.pressed.connect(func(): emit_signal("ui_sound_requested", "click"))
	btn.focus_entered.connect(func(): emit_signal("ui_sound_requested", "hover"))

func _lbl(txt: String, sz: int = 12, col: Color = COL_WHITE, outline_px: int = 2) -> Label:
	var l := Label.new(); l.text = txt; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", sz); l.add_theme_color_override("font_color", col)
	if outline_px > 0:
		l.add_theme_constant_override("outline_size", outline_px)
		l.add_theme_color_override("font_outline_color", COL_TEXT_STROKE)
	return l

func _fmt_time(sec: float) -> String:
	var s_tot: float = maxf(0.0, sec); var mins: int = int(s_tot / 60.0)
	return "%02d:%05.2f" % [mins, s_tot - float(mins * 60)]

func _build_ui() -> void:
	_root = Control.new(); _root.name = "UIRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT); _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_minimal_gameplay_hud()
	_build_countdown_and_popups()
	_build_photo_mode_pill()
	_build_aaa_pause_menu()
	_build_results_overlay()
	_build_toast()

# ---------------------------------------------------------------------------
# IN-GAME HUD (Exact Match to Reference Sheet IN-GAME HUD BREAKDOWN!)
# ---------------------------------------------------------------------------
func _build_minimal_gameplay_hud() -> void:
	_hud_layer = Control.new(); _hud_layer.name = "MinimalHUD"
	_hud_layer.set_anchors_preset(Control.PRESET_FULL_RECT); _hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hud_layer)

	# 1. Top-Left: Track Name | Rank + Checkpoint Indicator
	var tl_panel := PanelContainer.new()
	tl_panel.anchor_left = 0.0; tl_panel.anchor_top = 0.0
	tl_panel.offset_left = 18.0; tl_panel.offset_top = 16.0
	tl_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_panel.add_theme_stylebox_override("panel", _make_sb(COL_GLASS, COL_HUD_BORDER, 4, 1, 0, 5, 14, 5))
	_hud_layer.add_child(tl_panel)
	var tl_row := HBoxContainer.new(); tl_row.mouse_filter = Control.MOUSE_FILTER_IGNORE; tl_row.add_theme_constant_override("separation", 10); tl_panel.add_child(tl_row)
	_hud_tl_stripe = ColorRect.new(); _hud_tl_stripe.custom_minimum_size = Vector2(4.0, 30.0); _hud_tl_stripe.color = COL_CYAN; tl_row.add_child(_hud_tl_stripe)
	var tl_v := VBoxContainer.new(); tl_v.mouse_filter = Control.MOUSE_FILTER_IGNORE; tl_v.add_theme_constant_override("separation", 0); tl_row.add_child(tl_v)
	_hud_tl_label = _lbl("01  CONDOR RIDGE DESCENT  |  POS 1 / 6", 13, COL_WHITE); tl_v.add_child(_hud_tl_label)
	_hud_cp_label = _lbl("CHECKPOINT 0 / 12  •  PROGRESS 0%", 9, COL_VOLT); tl_v.add_child(_hud_cp_label)

	# 1b. Top-Left Live Position + Race Standings Leaderboard Chart (6 pre-allocated rows!)
	_hud_standings_panel = PanelContainer.new()
	_hud_standings_panel.name = "LiveStandingsPanel"
	_hud_standings_panel.anchor_left = 0.0; _hud_standings_panel.anchor_top = 0.0
	_hud_standings_panel.offset_left = 18.0; _hud_standings_panel.offset_top = 64.0
	_hud_standings_panel.custom_minimum_size = Vector2(226.0, 0.0)
	_hud_standings_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_standings_panel.add_theme_stylebox_override("panel", _make_sb(Color(0.047, 0.059, 0.078, 0.42), COL_HUD_BORDER, 5, 1, 8, 5, 8, 5))
	_hud_layer.add_child(_hud_standings_panel)
	var st_col := VBoxContainer.new(); st_col.mouse_filter = Control.MOUSE_FILTER_IGNORE; st_col.add_theme_constant_override("separation", 2)
	_hud_standings_panel.add_child(st_col)
	var st_top := HBoxContainer.new(); st_top.mouse_filter = Control.MOUSE_FILTER_IGNORE; st_top.add_theme_constant_override("separation", 8)
	st_col.add_child(st_top)
	_hud_stand_pos_lbl = _lbl("POS 1 / 6", 13, COL_VOLT); st_top.add_child(_hud_stand_pos_lbl)
	var st_sp := Control.new(); st_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; st_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE; st_top.add_child(st_sp)
	_hud_stand_hdr_lbl = _lbl("RACE STANDINGS", 8, COL_MUTED); st_top.add_child(_hud_stand_hdr_lbl)
	var st_sep := ColorRect.new(); st_sep.custom_minimum_size = Vector2(0.0, 1.0); st_sep.color = Color(0.0, 0.90, 1.0, 0.30); st_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st_col.add_child(st_sep)
	_hud_stand_rows.clear()
	for ri in range(8):
		var r_bg := PanelContainer.new(); r_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r_bg.add_theme_stylebox_override("panel", _make_sb(Color(0.0, 0.0, 0.0, 0.0), Color(0, 0, 0, 0), 3, 0, 4, 1, 4, 1))
		var r_h := HBoxContainer.new(); r_h.mouse_filter = Control.MOUSE_FILTER_IGNORE; r_h.add_theme_constant_override("separation", 5)
		r_bg.add_child(r_h)
		var l_rk := _lbl("%d" % (ri + 1), 9, COL_MUTED); l_rk.custom_minimum_size = Vector2(16.0, 0.0); r_h.add_child(l_rk)
		var l_nm := _lbl("--", 9, COL_WHITE); l_nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l_nm.clip_text = true; r_h.add_child(l_nm)
		var l_pr := _lbl("0%", 9, COL_MUTED); l_pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; l_pr.custom_minimum_size = Vector2(36.0, 0.0); r_h.add_child(l_pr)
		st_col.add_child(r_bg)
		_hud_stand_rows.append({"bg": r_bg, "rank": l_rk, "name": l_nm, "prog": l_pr})

	# 2. Top-Right: Timer + Split Times (+ hidden-by-default FPS pill!)
	var tr_col := VBoxContainer.new()
	tr_col.anchor_left = 1.0; tr_col.anchor_right = 1.0; tr_col.anchor_top = 0.0
	tr_col.offset_left = -136.0; tr_col.offset_right = -18.0; tr_col.offset_top = 16.0
	tr_col.mouse_filter = Control.MOUSE_FILTER_IGNORE; tr_col.add_theme_constant_override("separation", 4)
	_hud_layer.add_child(tr_col)
	var tr_panel := PanelContainer.new(); tr_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_panel.add_theme_stylebox_override("panel", _make_sb(COL_GLASS, COL_HUD_BORDER, 4, 1, 10, 5, 10, 5))
	tr_col.add_child(tr_panel)
	_hud_tr_timer = _lbl("00:00.00", 17, COL_WHITE); _hud_tr_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; tr_panel.add_child(_hud_tr_timer)

	_hud_splits_panel = PanelContainer.new(); _hud_splits_panel.visible = false; _hud_splits_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_splits_panel.add_theme_stylebox_override("panel", _make_sb(COL_GLASS, COL_HUD_BORDER, 4, 1, 8, 4, 8, 4))
	tr_col.add_child(_hud_splits_panel)
	var sp_v := VBoxContainer.new(); sp_v.mouse_filter = Control.MOUSE_FILTER_IGNORE; sp_v.add_theme_constant_override("separation", 1); _hud_splits_panel.add_child(sp_v)
	sp_v.add_child(_lbl("SPLIT TIMES", 8, COL_MUTED))
	_hud_splits_box = VBoxContainer.new(); _hud_splits_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; sp_v.add_child(_hud_splits_box)

	_hud_fps_panel = PanelContainer.new(); _hud_fps_panel.visible = false
	_hud_fps_panel.anchor_left = 1.0; _hud_fps_panel.anchor_right = 1.0; _hud_fps_panel.anchor_top = 0.0
	_hud_fps_panel.offset_left = -212.0; _hud_fps_panel.offset_right = -142.0; _hud_fps_panel.offset_top = 16.0
	_hud_fps_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_fps_panel.add_theme_stylebox_override("panel", _make_sb(COL_GLASS, COL_HUD_BORDER, 4, 1, 6, 6, 6, 6))
	_hud_layer.add_child(_hud_fps_panel)
	_hud_fps_lbl = _lbl("60 FPS", 11, COL_VOLT); _hud_fps_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _hud_fps_panel.add_child(_hud_fps_lbl)

	# 3. Bottom-Left: Dual Dynamic Minimap + Live In-Game Elevation Profile Mini-Graph!
	var bl_row := HBoxContainer.new()
	bl_row.anchor_left = 0.0; bl_row.anchor_top = 1.0; bl_row.anchor_bottom = 1.0
	bl_row.offset_left = 18.0; bl_row.offset_right = 330.0
	bl_row.offset_top = -154.0; bl_row.offset_bottom = -16.0
	bl_row.mouse_filter = Control.MOUSE_FILTER_IGNORE; bl_row.add_theme_constant_override("separation", 8)
	_hud_layer.add_child(bl_row)

	_minimap = MinimapControl.new(); _minimap.name = "TrackMinimap"
	_minimap.clip_contents = true
	_minimap.custom_minimum_size = Vector2(138.0, 138.0); _minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl_row.add_child(_minimap)

	_hud_elev = ElevationGraphControl.new(); _hud_elev.name = "HudElevationProfile"
	_hud_elev.compact = true; _hud_elev.custom_minimum_size = Vector2(142.0, 74.0)
	_hud_elev.size_flags_vertical = Control.SIZE_SHRINK_END; _hud_elev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl_row.add_child(_hud_elev)

	# 4. Bottom-Right: Burnout Paradise-Inspired Horizontal Stamina / Sprint Gauge!
	var br_box := VBoxContainer.new(); br_box.name = "StaminaGaugeCluster"
	br_box.anchor_left = 1.0; br_box.anchor_right = 1.0; br_box.anchor_top = 1.0; br_box.anchor_bottom = 1.0
	br_box.offset_left = -318.0; br_box.offset_right = -18.0; br_box.offset_top = -120.0; br_box.offset_bottom = -16.0
	br_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; br_box.alignment = BoxContainer.ALIGNMENT_END; br_box.add_theme_constant_override("separation", 4)
	_hud_layer.add_child(br_box)

	_boost_gauge = BoostStaminaControl.new(); _boost_gauge.name = "StaminaGauge"
	_boost_gauge.custom_minimum_size = Vector2(296.0, 74.0); _boost_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	br_box.add_child(_boost_gauge)
	_sprint_btn = Button.new(); _sprint_btn.name = "SprintBtn"; _sprint_btn.text = "SPRINT READY  [SHIFT]"
	_sprint_btn.custom_minimum_size = Vector2(168.0, 22.0); _sprint_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_style_btn(_sprint_btn, _sb_sprint_ready, _sb_sprint_on, 9)
	_sprint_btn.pressed.connect(func(): _ui_sprint_on = not _ui_sprint_on; emit_signal("sprint_button_toggled", _ui_sprint_on))
	br_box.add_child(_sprint_btn)

func _build_countdown_and_popups() -> void:
	_countdown_lbl = _lbl("", 96, COL_VOLT); _countdown_lbl.visible = false
	_countdown_lbl.anchor_left = 0.0; _countdown_lbl.anchor_right = 1.0; _countdown_lbl.anchor_top = 0.30; _countdown_lbl.anchor_bottom = 0.54
	_countdown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _countdown_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_lbl.add_theme_constant_override("outline_size", 10); _countdown_lbl.add_theme_color_override("font_outline_color", COL_DARK)
	_root.add_child(_countdown_lbl)

	# Sleek Right-Mid TRICK & DRIFT POINTS callout (Matches Reference Sheet!)
	_trick_panel = PanelContainer.new(); _trick_panel.visible = false
	_trick_panel.anchor_left = 1.0; _trick_panel.anchor_right = 1.0
	_trick_panel.anchor_top = 0.36; _trick_panel.anchor_bottom = 0.44
	_trick_panel.offset_left = -280.0; _trick_panel.offset_right = -18.0
	_trick_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trick_panel.add_theme_stylebox_override("panel", _make_sb(Color(0.047, 0.059, 0.078, 0.44), COL_CYAN, 4, 2, 12, 6, 12, 6))
	_hud_layer.add_child(_trick_panel)
	var tv := VBoxContainer.new(); tv.mouse_filter = Control.MOUSE_FILTER_IGNORE; tv.add_theme_constant_override("separation", 1); _trick_panel.add_child(tv)
	_trick_tag_lbl = _lbl("TRICK & DRIFT POINTS", 8, COL_CYAN); _trick_tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; tv.add_child(_trick_tag_lbl)
	_action_popup_lbl = _lbl("", 14, COL_VOLT); _action_popup_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; tv.add_child(_action_popup_lbl)

func _build_photo_mode_pill() -> void:
	_photo_pill = PanelContainer.new(); _photo_pill.visible = false
	_photo_pill.anchor_left = 0.5; _photo_pill.anchor_right = 0.5; _photo_pill.anchor_top = 1.0; _photo_pill.anchor_bottom = 1.0
	_photo_pill.offset_left = -210.0; _photo_pill.offset_right = 210.0; _photo_pill.offset_top = -48.0; _photo_pill.offset_bottom = -16.0
	_photo_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo_pill.add_theme_stylebox_override("panel", _make_sb(Color(0.047, 0.059, 0.078, 0.44), COL_CYAN, 14, 1, 14, 5, 14, 5))
	_root.add_child(_photo_pill)
	var pl := _lbl("PHOTO MODE  |  Drag/AD Orbit  •  WS/Wheel Zoom  •  ESC Return", 10, COL_WHITE); pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_photo_pill.add_child(pl)

# ---------------------------------------------------------------------------
# PAUSE & NAVIGATION OVERLAY (Exact Match to Reference Sheet!)
# ---------------------------------------------------------------------------
func _build_aaa_pause_menu() -> void:
	_pause_root = Control.new(); _pause_root.name = "PauseMenuOverlay"
	_pause_root.set_anchors_preset(Control.PRESET_FULL_RECT); _pause_root.visible = false
	_root.add_child(_pause_root)

	var bg := ColorRect.new(); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.color = Color(0.047, 0.059, 0.078, 0.54); _pause_root.add_child(bg)

	# Top Brand Header with EXACT Logo + Emblem + PAUSED
	var hdr_l := HBoxContainer.new(); hdr_l.anchor_left = 0.0; hdr_l.anchor_top = 0.0; hdr_l.offset_left = 28.0; hdr_l.offset_top = 16.0; hdr_l.add_theme_constant_override("separation", 12); _pause_root.add_child(hdr_l)
	if _tex_logo != null:
		var pl := TextureRect.new(); pl.texture = _tex_logo; pl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pl.custom_minimum_size = Vector2(148.0, 44.0); pl.mouse_filter = Control.MOUSE_FILTER_IGNORE; hdr_l.add_child(pl)
	var hsep := ColorRect.new(); hsep.custom_minimum_size = Vector2(2.0, 32.0); hsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER; hsep.color = COL_VOLT; hdr_l.add_child(hsep)
	var hdr_tv := VBoxContainer.new(); hdr_tv.add_theme_constant_override("separation", 0)
	hdr_tv.add_child(_lbl("PAUSED", 28, COL_WHITE))
	_pause_subline = _lbl("01 CONDOR RIDGE DESCENT // ALPINE RIDGE & LAKE", 10, COL_CYAN); hdr_tv.add_child(_pause_subline)
	hdr_l.add_child(hdr_tv)

	var hdr_r := VBoxContainer.new(); hdr_r.anchor_left = 1.0; hdr_r.anchor_right = 1.0; hdr_r.anchor_top = 0.0
	hdr_r.offset_left = -280.0; hdr_r.offset_right = -28.0; hdr_r.offset_top = 24.0; hdr_r.add_theme_constant_override("separation", 2); _pause_root.add_child(hdr_r)
	_pause_time_lbl = _lbl("EVENT TIME: 00:00.00", 11, COL_WHITE); _pause_time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; hdr_r.add_child(_pause_time_lbl)
	_pause_prog_lbl = _lbl("RACE PROGRESS: 1ST / 6 (0%)", 10, COL_VOLT); _pause_prog_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; hdr_r.add_child(_pause_prog_lbl)

	var nav_col := VBoxContainer.new(); nav_col.anchor_left = 0.0; nav_col.anchor_top = 0.0
	nav_col.offset_left = 28.0; nav_col.offset_top = 86.0; nav_col.offset_right = 264.0; nav_col.add_theme_constant_override("separation", 6); _pause_root.add_child(nav_col)
	var nav_defs: Array[Array] = [
		["resume", "RESUME", func(): emit_signal("pause_toggled", false)],
		["cp_restart", "RESTART CHECKPOINT", func(): emit_signal("checkpoint_restart_requested")],
		["run_restart", "RESTART RUN", func(): emit_signal("run_restart_requested")],
		["photo", "PHOTO MODE", func(): emit_signal("photo_mode_toggled", true)],
		["tracks", "TRACKS & WEATHER", func(): set_pause_tab("tracks")],
		["garage", "BIKE SETUP", func(): set_pause_tab("garage")],
		["settings", "SETTINGS & DISPLAY", func(): set_pause_tab("settings")],
		["controls", "CONTROLS & KEYS", func(): set_pause_tab("controls")],
		["main_menu", "QUIT TO MAIN MENU", func(): emit_signal("return_to_main_menu_requested")],
		["quit", "QUIT TO DESKTOP", func(): get_tree().quit(0)],
	]
	for nd in nav_defs:
		var b := Button.new(); b.text = String(nd[1]); b.custom_minimum_size = Vector2(236.0, 35.0)
		_style_btn(b, _sb_nav_n, _sb_nav_h, 11, HORIZONTAL_ALIGNMENT_LEFT)
		b.pressed.connect(nd[2] as Callable); nav_col.add_child(b); _nav_btns[String(nd[0])] = b

	_right_area = Control.new()
	_right_area.anchor_left = 0.48; _right_area.anchor_right = 1.0; _right_area.anchor_top = 0.0; _right_area.anchor_bottom = 1.0
	_right_area.offset_left = 0.0; _right_area.offset_right = -28.0; _right_area.offset_top = 86.0; _right_area.offset_bottom = -42.0
	_pause_root.add_child(_right_area)
	_build_tab_overview(_right_area)
	_build_tab_tracks(_right_area)
	_build_tab_garage(_right_area)
	_build_tab_settings(_right_area)
	_build_tab_controls(_right_area)

	var hint_bar := PanelContainer.new()
	hint_bar.anchor_left = 0.0; hint_bar.anchor_right = 1.0; hint_bar.anchor_top = 1.0; hint_bar.anchor_bottom = 1.0
	hint_bar.offset_left = 28.0; hint_bar.offset_right = -28.0; hint_bar.offset_top = -32.0; hint_bar.offset_bottom = -8.0
	hint_bar.add_theme_stylebox_override("panel", _make_sb(COL_DARK, COL_SLATE, 4, 1, 14, 2, 14, 2)); _pause_root.add_child(hint_bar)
	_pause_hint_lbl = _lbl(ControllerInputSetup.get_prompt_bar("pause"), 9, COL_MUTED); _pause_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; hint_bar.add_child(_pause_hint_lbl)
	set_pause_tab("overview")

func _build_tab_overview(parent: Control) -> void:
	_tab_overview = HBoxContainer.new(); _tab_overview.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_tab_overview as HBoxContainer).add_theme_constant_override("separation", 12); (_tab_overview as HBoxContainer).alignment = BoxContainer.ALIGNMENT_END
	parent.add_child(_tab_overview)
	var sc := PanelContainer.new(); sc.custom_minimum_size = Vector2(198.0, 0.0); sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_theme_stylebox_override("panel", _sb_card); _tab_overview.add_child(sc)
	var sv := VBoxContainer.new(); sv.add_theme_constant_override("separation", 7); sc.add_child(sv)
	sv.add_child(_lbl("RACE STATISTICS", 10, COL_MUTED))
	_st_rank_lbl = _lbl("1ST / 6", 26, COL_CYAN); sv.add_child(_st_rank_lbl)
	sv.add_child(_lbl("RUN TIME", 9, COL_MUTED)); _st_time_lbl = _lbl("00:00.00", 19, COL_WHITE); sv.add_child(_st_time_lbl)
	_st_gold_lbl = _lbl("Target Gold: 03:50.00", 9, COL_MUTED); sv.add_child(_st_gold_lbl)
	sv.add_child(_lbl("STAMINA", 9, COL_MUTED)); _st_boost_lbl = _lbl("100% READY", 17, COL_VOLT); sv.add_child(_st_boost_lbl)
	_st_slope_lbl = _lbl("Trail Grade: 0%", 9, COL_MUTED); sv.add_child(_st_slope_lbl)
	sv.add_child(_lbl("TRICK SCORE", 9, COL_MUTED)); _st_score_lbl = _lbl("0 PTS", 17, COL_VOLT); sv.add_child(_st_score_lbl)
	var pr := HBoxContainer.new(); pr.add_theme_constant_override("separation", 16); sv.add_child(pr)
	var ab := VBoxContainer.new(); ab.add_child(_lbl("AIR TIME", 8, COL_MUTED)); _st_air_lbl = _lbl("0.0s", 14, COL_WHITE); ab.add_child(_st_air_lbl); pr.add_child(ab)
	var db := VBoxContainer.new(); db.add_child(_lbl("DRIFTS", 8, COL_MUTED)); _st_drift_lbl = _lbl("0", 14, COL_WHITE); db.add_child(_st_drift_lbl); pr.add_child(db)

	var r_stack := VBoxContainer.new(); r_stack.custom_minimum_size = Vector2(236.0, 0.0); r_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r_stack.add_theme_constant_override("separation", 9); _tab_overview.add_child(r_stack)
	var ec := PanelContainer.new(); ec.add_theme_stylebox_override("panel", _sb_card); r_stack.add_child(ec)
	var ev := VBoxContainer.new(); ev.add_theme_constant_override("separation", 3); ec.add_child(ev)
	var eh := HBoxContainer.new(); eh.add_child(_lbl("ELEVATION & CHECKPOINTS", 9, COL_MUTED))
	var esp := Control.new(); esp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; eh.add_child(esp)
	_elev_pct_lbl = _lbl("0%", 13, COL_VOLT); eh.add_child(_elev_pct_lbl); ev.add_child(eh)
	_elev_graph = ElevationGraphControl.new(); _elev_graph.custom_minimum_size = Vector2(220.0, 102.0); ev.add_child(_elev_graph)
	var cc := PanelContainer.new(); cc.add_theme_stylebox_override("panel", _sb_card); r_stack.add_child(cc)
	var cv := VBoxContainer.new(); cv.add_theme_constant_override("separation", 4); cc.add_child(cv)
	cv.add_child(_lbl("RUN CHALLENGES", 9, COL_MUTED))
	_ch_gold_lbl = _lbl("☐  Finish under Gold Target", 10, COL_WHITE); cv.add_child(_ch_gold_lbl)
	_ch_whip_lbl = _lbl("☐  Land a Whip or Big Air", 10, COL_WHITE); cv.add_child(_ch_whip_lbl)
	_ch_boost_lbl = _lbl("☐  Unleash Full Sprint", 10, COL_WHITE); cv.add_child(_ch_boost_lbl)
	var su := PanelContainer.new(); su.add_theme_stylebox_override("panel", _sb_card); r_stack.add_child(su)
	var suv := VBoxContainer.new(); suv.add_theme_constant_override("separation", 2); su.add_child(suv)
	suv.add_child(_lbl("RIDER & BIKE SETUP", 9, COL_MUTED))
	_setup_rider_lbl = _lbl("", 12, COL_WHITE); suv.add_child(_setup_rider_lbl)
	_setup_bike_lbl = _lbl("", 10, COL_CYAN); suv.add_child(_setup_bike_lbl)
	_setup_surf_lbl = _lbl("", 9, COL_MUTED); suv.add_child(_setup_surf_lbl)

func _build_tab_tracks(parent: Control) -> void:
	_tab_tracks = VBoxContainer.new(); _tab_tracks.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_tab_tracks as VBoxContainer).add_theme_constant_override("separation", 10); parent.add_child(_tab_tracks)
	var tp := PanelContainer.new(); tp.add_theme_stylebox_override("panel", _sb_card); _tab_tracks.add_child(tp)
	var tv := VBoxContainer.new(); tv.add_theme_constant_override("separation", 7); tp.add_child(tv)
	tv.add_child(_lbl("WORLD TOUR — SELECT TRACK", 11, COL_CYAN))
	var mg := GridContainer.new(); mg.columns = 2; mg.add_theme_constant_override("h_separation", 8); mg.add_theme_constant_override("v_separation", 7); tv.add_child(mg)
	_map_card_btns.clear()
	for i in range(MAP_META.size()):
		var mm: Dictionary = MAP_META[i]
		var mb := Button.new()
		mb.text = "%s // %s (%s)\n%s • %s • %s" % [String(mm["num"]), String(mm["name"]), String(mm["country"]), String(mm["len"]), String(mm["drop"]), String(mm["diff"])]
		mb.custom_minimum_size = Vector2(0.0, 50.0); mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; mb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_btn(mb, _sb_btn_n, _sb_btn_h, 10, HORIZONTAL_ALIGNMENT_LEFT)
		var idx := i; mb.pressed.connect(func(): emit_signal("map_selected", idx)); mg.add_child(mb); _map_card_btns.append(mb)
	var wp := PanelContainer.new(); wp.add_theme_stylebox_override("panel", _sb_card); _tab_tracks.add_child(wp)
	var wv := VBoxContainer.new(); wv.add_theme_constant_override("separation", 7); wp.add_child(wv)
	var wh := HBoxContainer.new(); wh.add_child(_lbl("WEATHER & ATMOSPHERE", 11, COL_CYAN))
	var wsp := Control.new(); wsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; wh.add_child(wsp)
	_auto_weather_btn = Button.new(); _auto_weather_btn.text = "Auto Per Map: ON"; _auto_weather_btn.custom_minimum_size = Vector2(138.0, 26.0)
	_style_btn(_auto_weather_btn, _sb_btn_active, _sb_btn_h, 10)
	_auto_weather_btn.pressed.connect(func(): _auto_weather_on = not _auto_weather_on; _refresh_highlights(); emit_signal("auto_weather_toggled", _auto_weather_on))
	wh.add_child(_auto_weather_btn); wv.add_child(wh)
	var wg := GridContainer.new(); wg.columns = 3; wg.add_theme_constant_override("h_separation", 8); wg.add_theme_constant_override("v_separation", 6); wv.add_child(wg)
	_weather_btns.clear()
	for i in range(WEATHER_IDS.size()):
		var wb := Button.new(); wb.text = WEATHER_LABELS[i]; wb.custom_minimum_size = Vector2(0.0, 32.0); wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(wb, _sb_btn_n, _sb_btn_h, 10)
		var wid: String = WEATHER_IDS[i]
		wb.pressed.connect(func(): _active_weather_id = wid; _auto_weather_on = false; _refresh_highlights(); emit_signal("weather_selected", wid))
		wg.add_child(wb); _weather_btns.append(wb)

func _build_tab_garage(parent: Control) -> void:
	_tab_garage = PanelContainer.new(); _tab_garage.set_anchors_preset(Control.PRESET_FULL_RECT); (_tab_garage as PanelContainer).add_theme_stylebox_override("panel", _sb_card); parent.add_child(_tab_garage)
	var gv := VBoxContainer.new(); gv.add_theme_constant_override("separation", 8); _tab_garage.add_child(gv)
	gv.add_child(_lbl("BIKE & RIDER SETUP", 11, COL_CYAN))
	var grid := GridContainer.new(); grid.columns = 2; grid.add_theme_constant_override("h_separation", 8); grid.add_theme_constant_override("v_separation", 8); gv.add_child(grid)
	_garage_btns.clear()
	for i in range(GARAGE_PAIRS.size()):
		var gp: Dictionary = GARAGE_PAIRS[i]
		var gb := Button.new()
		gb.text = "%s\n%s\nSPD %d • SUSP %d • HAND %d • GRIP %d" % [String(gp["bike"]), String(gp["rider"]), int(gp["spd"]), int(gp["susp"]), int(gp["hand"]), int(gp["grip"])]
		gb.custom_minimum_size = Vector2(0.0, 74.0); gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; gb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_btn(gb, _sb_btn_n, _sb_btn_h, 10, HORIZONTAL_ALIGNMENT_LEFT)
		var pidx := i; gb.pressed.connect(func(): _active_pair_idx = pidx; _refresh_highlights(); emit_signal("racer_selected", pidx))
		grid.add_child(gb); _garage_btns.append(gb)

func _make_pause_opt_row(parent: VBoxContainer, title: String, labels: Array[String], cb: Callable) -> Array[Button]:
	parent.add_child(_lbl(title, 9, COL_MUTED))
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 5); parent.add_child(h)
	var out: Array[Button] = []
	for i in range(labels.size()):
		var b := Button.new(); b.text = labels[i]; b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.custom_minimum_size = Vector2(0.0, 25.0)
		_style_btn(b, _sb_btn_n, _sb_btn_h, 9); var idx := i; b.pressed.connect(func(): cb.call(idx)); h.add_child(b); out.append(b)
	return out

func _build_tab_settings(parent: Control) -> void:
	_tab_settings = PanelContainer.new(); _tab_settings.set_anchors_preset(Control.PRESET_FULL_RECT); (_tab_settings as PanelContainer).add_theme_stylebox_override("panel", _sb_card); parent.add_child(_tab_settings)
	var scroll := ScrollContainer.new(); scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; scroll.follow_focus = true; _tab_settings.add_child(scroll)
	var qv := VBoxContainer.new(); qv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; qv.add_theme_constant_override("separation", 5); scroll.add_child(qv)
	qv.add_child(_lbl("DISPLAY, GRAPHICS, WHITE BALANCE, AUDIO & HAPTICS", 11, COL_CYAN))
	_res_btns = _make_pause_opt_row(qv, "RESOLUTION", GraphicsQualityManager.RESOLUTION_LABELS, func(i: int): _sel_res_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "resolution_idx", i))
	_dmode_btns = _make_pause_opt_row(qv, "DISPLAY MODE", GraphicsQualityManager.DISPLAY_MODE_NAMES, func(i: int): _sel_dmode_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "display_mode", i))
	_quality_btns = _make_pause_opt_row(qv, "QUALITY PRESET", ["Low (iGPU)", "Medium", "High", "Ultra"], func(qidx: int): _active_quality_idx = qidx; _refresh_highlights(); emit_signal("quality_preset_changed", qidx); emit_signal("graphics_setting_changed", "quality_tier", qidx))
	_rscale_btns = _make_pause_opt_row(qv, "3D RENDER SCALE", ["65%", "75%", "85%", "100%"], func(i: int): _sel_rscale_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "render_scale", [0.65, 0.75, 0.85, 1.00][i]))
	_aniso_btns = _make_pause_opt_row(qv, "ANISOTROPIC FILTERING", ["Off", "2x", "4x", "8x", "16x"], func(i: int): _sel_aniso_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "anisotropic_level", i))
	_aa_btns = _make_pause_opt_row(qv, "ANTI-ALIASING", ["Off", "FXAA", "MSAA 2x", "MSAA 4x"], func(i: int): _sel_aa_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "aa_mode", i))
	_wb_btns = _make_pause_opt_row(qv, "WHITE BALANCE", ["Auto Map", "Cool", "Warm", "Daylight"], func(i: int): _sel_wb_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "white_balance_mode", i))
	_cam_style_btns = _make_pause_opt_row(qv, "CAMERA STYLE", ["Pro Chase", "Close Chase", "Handlebar POV", "Cinematic"], func(i: int): _sel_cam_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "camera_style", i))
	var ch_p := HBoxContainer.new(); ch_p.add_theme_constant_override("separation", 10); qv.add_child(ch_p)
	_cam_h_lbl = _lbl("CAMERA HEIGHT: +0.45 m", 9, COL_VOLT); _cam_h_lbl.custom_minimum_size = Vector2(165.0, 0.0); ch_p.add_child(_cam_h_lbl)
	_cam_h_slider = HSlider.new(); _cam_h_slider.min_value = -0.30; _cam_h_slider.max_value = 0.85; _cam_h_slider.step = 0.05; _cam_h_slider.value = _sel_cam_h
	_cam_h_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _cam_h_slider.custom_minimum_size = Vector2(0.0, 20.0)
	_cam_h_slider.value_changed.connect(func(v: float):
		_sel_cam_h = v
		if _cam_h_lbl != null: _cam_h_lbl.text = "CAMERA HEIGHT: %+.2f m" % v
		emit_signal("graphics_setting_changed", "camera_height", v)
	)
	ch_p.add_child(_cam_h_slider)
	_shadow_btns = _make_pause_opt_row(qv, "SHADOW QUALITY", ["Off", "Low", "Med", "High", "Ultra"], func(i: int): _sel_shadow_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "shadow_quality", i))
	_veg_btns = _make_pause_opt_row(qv, "VEGETATION DENSITY", ["40%", "65%", "85%", "100%"], func(i: int): _sel_veg_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "vegetation_density", [0.40, 0.65, 0.85, 1.00][i]))
	_pom_btns = _make_pause_opt_row(qv, "PARALLAX OCCLUSION (POM)", ["Off", "Low", "High"], func(i: int): _sel_pom_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "pom_quality", i))
	_cloud_btns = _make_pause_opt_row(qv, "VOLUMETRIC CLOUDS", ["Off", "Low", "Med", "High"], func(i: int): _sel_cloud_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "cloud_quality", i))
	_bloom_btns = _make_pause_opt_row(qv, "BLOOM & HDR GLOW", ["Off", "Low", "Med", "High"], func(i: int): _sel_bloom_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "bloom_level", i))
	_mblur_btns = _make_pause_opt_row(qv, "SPEED MOTION BLUR", ["Off", "Low", "High"], func(i: int): _sel_mblur_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "motion_blur_level", i))
	_vsync_btns = _make_pause_opt_row(qv, "V-SYNC MODE", VSYNC_NAMES, func(vm: int): _active_vsync_mode = vm; _refresh_highlights(); emit_signal("vsync_changed", vm); emit_signal("graphics_setting_changed", "vsync_mode", vm))
	_fpscap_btns = _make_pause_opt_row(qv, "FPS LIMIT (15 FPS IN BACKGROUND)", ["60", "90", "120", "144", "Max"], func(i: int): _sel_fpscap_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "fps_cap_idx", i))
	_mus_btns = _make_pause_opt_row(qv, "MUSIC VOLUME", ["Off", "35%", "75%", "100%"], func(i: int): _sel_mus_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "music_volume", [0.0, 0.35, 0.75, 1.0][i]))
	_sfx_btns = _make_pause_opt_row(qv, "SFX VOLUME", ["Off", "50%", "90%", "100%"], func(i: int): _sel_sfx_idx = i; _refresh_highlights(); emit_signal("graphics_setting_changed", "sfx_volume", [0.0, 0.50, 0.90, 1.0][i]))
	var util_row := HBoxContainer.new(); util_row.add_theme_constant_override("separation", 6); qv.add_child(util_row)
	_haptics_btn = Button.new(); _haptics_btn.text = "Haptics: ON"; _haptics_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _haptics_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_style_btn(_haptics_btn, _sb_btn_active, _sb_btn_h, 9); _haptics_btn.pressed.connect(func(): _haptics_on = not _haptics_on; _refresh_highlights(); emit_signal("graphics_setting_changed", "haptics_enabled", _haptics_on)); util_row.add_child(_haptics_btn)
	_fps_toggle_btn = Button.new(); _fps_toggle_btn.text = "Live FPS: OFF"; _fps_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _fps_toggle_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_style_btn(_fps_toggle_btn, _sb_btn_n, _sb_btn_h, 9); _fps_toggle_btn.pressed.connect(func(): _show_fps = not _show_fps; _refresh_highlights(); emit_signal("graphics_setting_changed", "show_fps", _show_fps)); util_row.add_child(_fps_toggle_btn)
	_drs_toggle_btn = Button.new(); _drs_toggle_btn.text = "Dyn Res: ON"; _drs_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _drs_toggle_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_style_btn(_drs_toggle_btn, _sb_btn_active, _sb_btn_h, 9); _drs_toggle_btn.pressed.connect(func(): _drs_on = not _drs_on; _refresh_highlights(); emit_signal("graphics_setting_changed", "dynamic_res_enabled", _drs_on)); util_row.add_child(_drs_toggle_btn)
	for def in [["Start", "start"], ["Bridge", "bridge"], ["Finish", "finish"]]:
		var jb := Button.new(); jb.text = String(def[0]); jb.custom_minimum_size = Vector2(62.0, 26.0); _style_btn(jb, _sb_btn_n, _sb_btn_h, 9); var z: String = String(def[1]); jb.pressed.connect(func(): emit_signal("teleport_requested", z)); util_row.add_child(jb); _teleport_btns.append(jb)
	_gpu_info_lbl = _lbl("GPU: Detecting...", 9, COL_MUTED); qv.add_child(_gpu_info_lbl)

func _build_tab_controls(parent: Control) -> void:
	_tab_controls = PanelContainer.new(); _tab_controls.set_anchors_preset(Control.PRESET_FULL_RECT); (_tab_controls as PanelContainer).add_theme_stylebox_override("panel", _sb_card); parent.add_child(_tab_controls)
	var cv := VBoxContainer.new(); cv.add_theme_constant_override("separation", 8); _tab_controls.add_child(cv)
	cv.add_child(_lbl("CONTROLS  //  KEYBOARD + XBOX + PLAYSTATION", 11, COL_CYAN))
	var rows := [
		["Move / Steer (Drive Only)", "W A S D / ↑↓←→", "RT / LT / L-Stick"],
		["Front Brake / Drift", "B / Ctrl", "LB / RB • L1 / R1"],
		["Sprint / Bunny Hop", "Shift / Space", "B/L3 / A • ○ / ✕"],
		["Wheelie / Stoppie (Stroppy)", "K / I (Num 5/8)", "R-Stick Down / Up"],
		["Mid-Air Spin L / R", "J / L (Num 4/6)", "R-Stick Left / Right"],
		["Tail Whip / Special", "U / O (Num 7/9)", "X / Y (□/△ Air)"],
		["Left / Right Punch", "Q / E (Mouse L/R)", "X / Y • □ / △"],
		["Left / Right Kick", "Z / V", "D-Pad Left / Right"],
		["Camera / Dismount", "C / F", "D-Pad Up / Down"],
		["Respawn / Pause", "R / ESC", "View/Share • Menu/Opt"],
	]
	for rw in rows:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l1 := _lbl(String(rw[0]), 10, COL_WHITE); l1.custom_minimum_size = Vector2(210.0, 0.0)
		var l2 := _lbl(String(rw[1]), 10, COL_VOLT); l2.custom_minimum_size = Vector2(160.0, 0.0)
		var l3 := _lbl(String(rw[2]), 10, COL_CYAN); l3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l1); h.add_child(l2); h.add_child(l3); cv.add_child(h)

func _build_results_overlay() -> void:
	_results_overlay = Control.new(); _results_overlay.name = "RaceResultsOverlay"; _results_overlay.set_anchors_preset(Control.PRESET_FULL_RECT); _results_overlay.visible = false; _root.add_child(_results_overlay)
	var bg := ColorRect.new(); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.color = Color(0.047, 0.059, 0.078, 0.86); _results_overlay.add_child(bg)
	var card := PanelContainer.new(); card.anchor_left = 0.16; card.anchor_right = 0.84; card.anchor_top = 0.08; card.anchor_bottom = 0.92; card.add_theme_stylebox_override("panel", _sb_card); _results_overlay.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 8); card.add_child(v)
	if _tex_logo != null:
		var lr := TextureRect.new(); lr.texture = _tex_logo; lr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; lr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lr.custom_minimum_size = Vector2(0.0, 48.0); lr.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(lr)
	_results_title_lbl = _lbl("VICTORY — 1ST PLACE!", 24, COL_VOLT); _results_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(_results_title_lbl)
	var list_scroll := ScrollContainer.new()
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.custom_minimum_size = Vector2(0.0, 128.0)
	v.add_child(list_scroll)
	_results_list_box = VBoxContainer.new(); _results_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _results_list_box.add_theme_constant_override("separation", 4); list_scroll.add_child(_results_list_box)

	# Post-race Multiplayer Next-Map Voting Panel (Always visible with clear countdown bar!)
	_results_vote_box = VBoxContainer.new(); _results_vote_box.name = "MultiplayerVoteBox"; _results_vote_box.visible = false; _results_vote_box.add_theme_constant_override("separation", 6); v.add_child(_results_vote_box)
	var v_hdr_row := HBoxContainer.new(); v_hdr_row.add_theme_constant_override("separation", 10); _results_vote_box.add_child(v_hdr_row)
	_results_vote_hdr = _lbl("VOTE FOR NEXT TRACK", 13, COL_CYAN); v_hdr_row.add_child(_results_vote_hdr)
	var v_sp := Control.new(); v_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v_hdr_row.add_child(v_sp)
	_results_vote_timer_lbl = _lbl("15s REMAINING", 14, COL_VOLT); v_hdr_row.add_child(_results_vote_timer_lbl)
	_results_vote_bar = ProgressBar.new()
	_results_vote_bar.name = "VoteTimerBar"
	_results_vote_bar.min_value = 0.0; _results_vote_bar.max_value = 15.0; _results_vote_bar.value = 15.0
	_results_vote_bar.show_percentage = false; _results_vote_bar.custom_minimum_size = Vector2(0.0, 8.0)
	_results_vote_bar.add_theme_stylebox_override("background", _make_sb(Color(0.07, 0.10, 0.15, 0.90), COL_SLATE, 4, 1, 0, 0, 0, 0))
	_results_vote_bar.add_theme_stylebox_override("fill", _make_sb(COL_CYAN, COL_VOLT, 4, 0, 0, 0, 0, 0))
	_results_vote_box.add_child(_results_vote_bar)
	var vgrid := GridContainer.new(); vgrid.columns = 3; vgrid.add_theme_constant_override("h_separation", 8); vgrid.add_theme_constant_override("v_separation", 6); _results_vote_box.add_child(vgrid)
	_results_vote_btns.clear()
	for i in range(MAP_META.size()):
		var mm: Dictionary = MAP_META[i]
		var vb := Button.new()
		vb.text = "%s %s [0]" % [String(mm["num"]), String(mm["country"])]
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.custom_minimum_size = Vector2(0.0, 36.0)
		_style_btn(vb, _sb_btn_n, _sb_btn_h, 11)
		var vidx := i
		vb.pressed.connect(func(): emit_signal("mp_map_vote_cast", vidx))
		vgrid.add_child(vb)
		_results_vote_btns.append(vb)

	var brow := HBoxContainer.new(); brow.alignment = BoxContainer.ALIGNMENT_CENTER; brow.add_theme_constant_override("separation", 12); v.add_child(brow)
	var rb := Button.new(); rb.text = "↻  RESTART RACE"; rb.custom_minimum_size = Vector2(162.0, 38.0); _style_btn(rb, _sb_btn_n, _sb_btn_h, 11); rb.pressed.connect(func(): hide_race_results(); emit_signal("run_restart_requested")); brow.add_child(rb); _results_restart_btn = rb
	var nb := Button.new(); nb.text = ">>  NEXT RACE"; nb.custom_minimum_size = Vector2(162.0, 38.0); _style_btn(nb, _sb_nav_active, _sb_btn_h, 11); nb.pressed.connect(func(): hide_race_results(); emit_signal("next_track_requested")); brow.add_child(nb); _results_next_btn = nb
	var lb := Button.new(); lb.text = "▶  LAUNCH VOTED MAP"; lb.visible = false; lb.custom_minimum_size = Vector2(186.0, 38.0); _style_btn(lb, _sb_nav_active, _sb_btn_h, 11); lb.pressed.connect(func(): emit_signal("mp_launch_voted_requested")); brow.add_child(lb); _results_launch_btn = lb
	var eb := Button.new(); eb.text = "⌂  EXIT TO MAIN MENU"; eb.custom_minimum_size = Vector2(186.0, 38.0); _style_btn(eb, _sb_btn_n, _sb_btn_h, 11); eb.pressed.connect(func(): hide_race_results(); emit_signal("return_to_main_menu_requested")); brow.add_child(eb); _results_exit_btn = eb

func set_race_permissions(admin_unlocked: bool, is_multiplayer: bool) -> void:
	_admin_mode_unlocked = admin_unlocked
	_is_mp_race = is_multiplayer
	var allow_admin: bool = admin_unlocked and (not is_multiplayer)
	for k in ["cp_restart", "run_restart", "garage"]:
		if _nav_btns.has(k):
			(_nav_btns[k] as Button).visible = allow_admin
	# Weather & Map switching are STRICTLY pre-race only — NEVER allowed mid-race!
	if _nav_btns.has("tracks"):
		var trk_b := _nav_btns["tracks"] as Button
		trk_b.visible = false
		trk_b.disabled = true
	for mb in _map_card_btns:
		mb.disabled = true
	for wb in _weather_btns:
		wb.disabled = true
	if _auto_weather_btn != null:
		_auto_weather_btn.disabled = true
	for tb in _teleport_btns:
		tb.visible = allow_admin
	if _active_tab == "tracks" or (not allow_admin and _active_tab == "garage"):
		set_pause_tab("overview")

func update_map_vote_ui(tally: Dictionary, seconds_left: float, my_vote: int, is_host: bool) -> void:
	if _results_vote_box == null: return
	var sec_i: int = maxi(0, int(ceil(seconds_left)))
	var tally_sig: String = ""
	var max_v: int = 0
	for m in range(6):
		var c_m: int = int(tally.get(m, 0))
		tally_sig += str(c_m) + ","
		max_v = maxi(max_v, c_m)
	var ui_key: String = "%d|%d|%d|%s" % [sec_i, my_vote, 1 if is_host else 0, tally_sig]
	if _results_vote_bar != null:
		_results_vote_bar.value = clampf(seconds_left, 0.0, 15.0)
	if ui_key == _last_vote_ui_key:
		return
	_last_vote_ui_key = ui_key
	if _results_vote_hdr != null:
		_results_vote_hdr.text = "VOTE FOR NEXT TRACK  (CLICK ONCE TO LOCK VOTE)"
	if _results_vote_timer_lbl != null:
		_results_vote_timer_lbl.text = "%ds REMAINING" % sec_i
		_results_vote_timer_lbl.add_theme_color_override("font_color", COL_ORANGE if sec_i <= 5 else COL_VOLT)
	for i in range(mini(MAP_META.size(), _results_vote_btns.size())):
		var mm: Dictionary = MAP_META[i]
		var c: int = int(tally.get(i, 0))
		var b := _results_vote_btns[i]
		var is_mine: bool = (i == my_vote)
		var is_lead: bool = (max_v > 0 and c == max_v)
		b.text = "%s%s %s  [%d]" % ["✓ " if is_mine else "", String(mm["num"]), String(mm["country"]), c]
		var sb_sel: StyleBox = _sb_btn_active if is_mine else _sb_btn_n
		var sb_hov: StyleBox = _sb_btn_active if is_mine else _sb_btn_h
		b.add_theme_stylebox_override("normal", sb_sel)
		b.add_theme_stylebox_override("hover", sb_hov)
		b.add_theme_stylebox_override("pressed", _sb_btn_active)
		b.add_theme_stylebox_override("focus", _sb_btn_active if is_mine else _sb_btn_focus)
		b.add_theme_color_override("font_color", COL_VOLT if (is_mine or is_lead) else COL_WHITE)
		b.add_theme_color_override("font_hover_color", COL_VOLT if is_mine else COL_WHITE)
	if _results_launch_btn != null:
		_results_launch_btn.visible = _is_mp_race and is_host
		_results_launch_btn.disabled = not is_host

func _build_toast() -> void:
	_toast_panel = PanelContainer.new(); _toast_panel.visible = false
	_toast_panel.anchor_left = 0.5; _toast_panel.anchor_right = 0.5; _toast_panel.anchor_top = 0.0
	_toast_panel.offset_left = -165.0; _toast_panel.offset_right = 165.0; _toast_panel.offset_top = 60.0
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", _make_sb(Color(0.047, 0.059, 0.078, 0.44), COL_CYAN, 6, 1, 14, 5, 14, 5)); _root.add_child(_toast_panel)
	_toast_label = _lbl("", 11, COL_VOLT); _toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _toast_panel.add_child(_toast_label)

	_missed_cp_panel = PanelContainer.new(); _missed_cp_panel.name = "MissedCheckpointBanner"; _missed_cp_panel.visible = false
	_missed_cp_panel.anchor_left = 0.5; _missed_cp_panel.anchor_right = 0.5; _missed_cp_panel.anchor_top = 0.14
	_missed_cp_panel.offset_left = -220.0; _missed_cp_panel.offset_right = 220.0; _missed_cp_panel.offset_bottom = 86.0
	_missed_cp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_missed_cp_panel.add_theme_stylebox_override("panel", _make_sb(Color(0.14, 0.03, 0.02, 0.88), COL_ORANGE, 8, 2, 18, 10, 18, 10))
	_hud_layer.add_child(_missed_cp_panel)
	var mcv := VBoxContainer.new(); mcv.mouse_filter = Control.MOUSE_FILTER_IGNORE; mcv.add_theme_constant_override("separation", 3)
	_missed_cp_panel.add_child(mcv)
	_missed_cp_title = _lbl("CHECKPOINT MISSED!", 20, COL_ORANGE); _missed_cp_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; mcv.add_child(_missed_cp_title)
	_missed_cp_timer_lbl = _lbl("Returning through gate in 5.0s...", 13, COL_VOLT); _missed_cp_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; mcv.add_child(_missed_cp_timer_lbl)

func show_missed_checkpoint(seconds_left: float, cp_num: int) -> void:
	if _missed_cp_panel == null:
		return
	_missed_cp_title.text = "CHECKPOINT %d MISSED!" % cp_num
	_missed_cp_timer_lbl.text = "Returning through gate in %.1fs..." % maxf(0.0, seconds_left)
	_missed_cp_panel.visible = true

func hide_missed_checkpoint() -> void:
	if _missed_cp_panel != null:
		_missed_cp_panel.visible = false

func show_countdown(text_str: String, col: Color = COL_VOLT) -> void:
	if _countdown_lbl != null:
		_countdown_lbl.text = text_str; _countdown_lbl.add_theme_color_override("font_color", col); _countdown_lbl.visible = true

func hide_countdown() -> void:
	if _countdown_lbl != null: _countdown_lbl.visible = false

func show_action_popup(label_str: String, col: Color = COL_VOLT) -> void:
	if _trick_panel == null or _action_popup_lbl == null: return
	_action_popup_lbl.text = label_str; _action_popup_lbl.add_theme_color_override("font_color", col)
	_action_popup_lbl.visible = true
	_trick_panel.modulate.a = 1.0; _trick_panel.visible = true; _action_popup_timer = 1.65

func show_race_results(standings: Array, player_won: bool, trick_score: int, takedowns: int, is_multiplayer: bool = false, is_host: bool = true) -> void:
	if _results_overlay == null: return
	_is_mp_race = is_multiplayer
	_results_title_lbl.text = "VICTORY — 1ST PLACE!" if player_won else "RACE COMPLETE"
	_results_title_lbl.add_theme_color_override("font_color", COL_VOLT if player_won else COL_CYAN)
	for ch in _results_list_box.get_children(): ch.queue_free()
	for i in range(standings.size()):
		var row: Dictionary = standings[i] as Dictionary
		var is_pl: bool = bool(row.get("is_player", false))
		var tm_s: String = _fmt_time(float(row.get("time_sec", 0.0))) if bool(row.get("finished", false)) else "RACING..."
		var rl := _lbl("%d.  %s%s   —   %s" % [i + 1, String(row.get("name", "Racer")), " (YOU)" if is_pl else "", tm_s], 13, COL_VOLT if i == 0 else (COL_CYAN if is_pl else COL_WHITE))
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _results_list_box.add_child(rl)
	var extra := _lbl("Trick Score: %d PTS   •   Takedowns: %d" % [trick_score, takedowns], 11, COL_MUTED); extra.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _results_list_box.add_child(extra)
	if _results_vote_box != null:
		_results_vote_box.visible = is_multiplayer
		if is_multiplayer:
			_last_vote_ui_key = ""
			if _results_vote_timer_lbl != null:
				_results_vote_timer_lbl.text = "15s REMAINING"
				_results_vote_timer_lbl.add_theme_color_override("font_color", COL_VOLT)
			if _results_vote_bar != null:
				_results_vote_bar.value = 15.0
	if _results_restart_btn != null: _results_restart_btn.visible = not is_multiplayer
	if _results_next_btn != null: _results_next_btn.visible = not is_multiplayer
	if _results_launch_btn != null: _results_launch_btn.visible = is_multiplayer and is_host
	if _results_exit_btn != null: _results_exit_btn.visible = true
	_results_overlay.visible = true; _hud_layer.visible = false; _pause_root.visible = false
	var focus_b: Button = (_results_vote_btns[0] if (is_multiplayer and not _results_vote_btns.is_empty()) else (_results_exit_btn if is_multiplayer else _results_restart_btn))
	if focus_b != null: focus_b.call_deferred("grab_focus")

func hide_race_results() -> void:
	if _results_overlay != null: _results_overlay.visible = false

func _refresh_highlights() -> void:
	for k in _nav_btns.keys():
		var b := _nav_btns[k] as Button
		var active: bool = (k == "resume" and _active_tab == "overview") or (k == _active_tab)
		b.add_theme_stylebox_override("normal", _sb_nav_active if active else _sb_nav_n)
		b.add_theme_color_override("font_color", COL_DARK if active else COL_WHITE)
	for i in range(_map_card_btns.size()):
		_map_card_btns[i].add_theme_stylebox_override("normal", _sb_btn_active if i == _active_map_idx else _sb_btn_n)
	for i in range(_weather_btns.size()):
		_weather_btns[i].add_theme_stylebox_override("normal", _sb_btn_active if WEATHER_IDS[i] == _active_weather_id else _sb_btn_n)
	if _auto_weather_btn != null:
		_auto_weather_btn.text = "Auto Per Map: ON" if _auto_weather_on else "Auto Per Map: OFF"
		_auto_weather_btn.add_theme_stylebox_override("normal", _sb_btn_active if _auto_weather_on else _sb_btn_n)
	for i in range(_garage_btns.size()):
		_garage_btns[i].add_theme_stylebox_override("normal", _sb_btn_active if i == _active_pair_idx else _sb_btn_n)
	for pair in [
		[_res_btns, _sel_res_idx], [_dmode_btns, _sel_dmode_idx], [_quality_btns, _active_quality_idx],
		[_vsync_btns, _active_vsync_mode], [_fpscap_btns, _sel_fpscap_idx], [_rscale_btns, _sel_rscale_idx], [_shadow_btns, _sel_shadow_idx],
		[_veg_btns, _sel_veg_idx], [_aniso_btns, _sel_aniso_idx], [_aa_btns, _sel_aa_idx], [_wb_btns, _sel_wb_idx],
		[_mus_btns, _sel_mus_idx], [_sfx_btns, _sel_sfx_idx], [_cam_style_btns, _sel_cam_idx],
		[_pom_btns, _sel_pom_idx], [_cloud_btns, _sel_cloud_idx], [_bloom_btns, _sel_bloom_idx], [_mblur_btns, _sel_mblur_idx],
	]:
		var arr := pair[0] as Array[Button]; var ai: int = int(pair[1])
		for bi in range(arr.size()): arr[bi].add_theme_stylebox_override("normal", _sb_btn_active if bi == ai else _sb_btn_n)
	if _haptics_btn != null:
		_haptics_btn.text = "Haptics: ON" if _haptics_on else "Haptics: OFF"
		_haptics_btn.add_theme_stylebox_override("normal", _sb_btn_active if _haptics_on else _sb_btn_n)
	if _fps_toggle_btn != null:
		_fps_toggle_btn.text = "Live FPS: ON" if _show_fps else "Live FPS: OFF"
		_fps_toggle_btn.add_theme_stylebox_override("normal", _sb_btn_active if _show_fps else _sb_btn_n)
	if _drs_toggle_btn != null:
		_drs_toggle_btn.text = "Dyn Res: ON" if _drs_on else "Dyn Res: OFF"
		_drs_toggle_btn.add_theme_stylebox_override("normal", _sb_btn_active if _drs_on else _sb_btn_n)
	if _pause_hint_lbl != null: _pause_hint_lbl.text = ControllerInputSetup.get_prompt_bar("pause")

func set_graphics_state(qm: GraphicsQualityManager) -> void:
	if qm == null: return
	_sel_res_idx = clampi(qm.resolution_idx, 0, GraphicsQualityManager.RESOLUTION_PRESETS.size() - 1)
	_sel_dmode_idx = clampi(qm.display_mode, 0, 2)
	_active_quality_idx = clampi(qm.current_tier, 0, 3); _active_vsync_mode = clampi(qm.current_vsync_mode, 0, 2); _sel_fpscap_idx = clampi(qm.fps_cap_idx, 0, 4)
	_sel_shadow_idx = clampi(qm.shadow_quality, 0, 4); _sel_aniso_idx = clampi(qm.anisotropic_level, 0, 4)
	_sel_aa_idx = clampi(qm.aa_mode, 0, 3); _sel_wb_idx = clampi(qm.white_balance_mode, 0, 3)
	_haptics_on = qm.haptics_enabled; _drs_on = qm.dynamic_res_enabled; _sel_cam_idx = clampi(qm.camera_style, 0, 3)
	_sel_cam_h = clampf(qm.camera_height, -0.30, 0.85)
	if _cam_h_slider != null: _cam_h_slider.set_value_no_signal(_sel_cam_h)
	if _cam_h_lbl != null: _cam_h_lbl.text = "CAMERA HEIGHT: %+.2f m" % _sel_cam_h
	if _gpu_info_lbl != null:
		_gpu_info_lbl.text = "HW: " + qm.get_hardware_summary()
	_sel_pom_idx = clampi(qm.pom_quality, 0, 2); _sel_cloud_idx = clampi(qm.cloud_quality, 0, 3)
	_sel_bloom_idx = clampi(qm.bloom_level, 0, 3); _sel_mblur_idx = clampi(qm.motion_blur_level, 0, 2)
	_show_fps = qm.show_fps
	var mus_vals := [0.0, 0.35, 0.75, 1.0]; var d_m: float = 9.0
	for i in range(mus_vals.size()):
		if absf(mus_vals[i] - qm.music_volume) < d_m: d_m = absf(mus_vals[i] - qm.music_volume); _sel_mus_idx = i
	var sfx_vals := [0.0, 0.50, 0.90, 1.0]; var d_s: float = 9.0
	for i in range(sfx_vals.size()):
		if absf(sfx_vals[i] - qm.sfx_volume) < d_s: d_s = absf(sfx_vals[i] - qm.sfx_volume); _sel_sfx_idx = i
	var rs_vals := [0.65, 0.75, 0.85, 1.00]; var d_rs: float = 9.0
	for i in range(rs_vals.size()):
		if absf(rs_vals[i] - qm.render_scale) < d_rs: d_rs = absf(rs_vals[i] - qm.render_scale); _sel_rscale_idx = i
	var vg_vals := [0.40, 0.65, 0.85, 1.00]; var d_vg: float = 9.0
	for i in range(vg_vals.size()):
		if absf(vg_vals[i] - qm.vegetation_density) < d_vg: d_vg = absf(vg_vals[i] - qm.vegetation_density); _sel_veg_idx = i
	_refresh_highlights()

func set_pause_tab(tab_name: String) -> void:
	if tab_name == "tracks":
		tab_name = "overview"
	if tab_name == "garage" and not (_admin_mode_unlocked and not _is_mp_race):
		tab_name = "overview"
	_active_tab = tab_name
	_tab_overview.visible = (tab_name == "overview"); _tab_tracks.visible = false
	_tab_garage.visible = (tab_name == "garage"); _tab_settings.visible = (tab_name == "settings")
	if _tab_controls != null: _tab_controls.visible = (tab_name == "controls")
	if _right_area != null: _right_area.anchor_left = 0.48 if tab_name == "overview" else 0.27
	_refresh_highlights()

func set_menu_visible(vis: bool) -> void:
	_pause_root.visible = vis
	_hud_layer.visible = (not vis) and (not _photo_pill.visible)
	if vis:
		_refresh_highlights()
		if _nav_btns.has("resume"): (_nav_btns["resume"] as Button).call_deferred("grab_focus")

func toggle_menu() -> void: set_menu_visible(not _pause_root.visible)
func is_menu_visible() -> bool: return _pause_root.visible

func set_photo_mode_ui(active: bool) -> void:
	_photo_pill.visible = active; _pause_root.visible = false; _hud_layer.visible = not active

func set_map_buttons_enabled(en: bool) -> void:
	for b in _map_card_btns: b.disabled = not en

func set_quality_info(tier_idx: int, vsync_mode: int, gpu_name: String, is_fplus: bool) -> void:
	_active_quality_idx = clampi(tier_idx, 0, 3); _active_vsync_mode = clampi(vsync_mode, 0, 2)
	if _gpu_info_lbl != null:
		_gpu_info_lbl.text = "GPU: %s  (%s)" % [gpu_name, "Forward+" if is_fplus else "Fixed Lighting"]
	_refresh_highlights()

func set_track_minimap_data(pts: PackedVector2Array, cp_fracs: PackedFloat32Array, elev_32: Array, accent: Color) -> void:
	_accent_color = accent
	_minimap.set_track_points(pts, cp_fracs, accent)
	if _boost_gauge != null:
		_boost_gauge.accent = accent
		_boost_gauge.queue_redraw()
	_elev_graph.elev_32 = elev_32; _elev_graph.accent = accent; _elev_graph.queue_redraw()
	if _hud_elev != null:
		_hud_elev.elev_32 = elev_32; _hud_elev.accent = accent; _hud_elev.queue_redraw()
	_hud_tl_stripe.color = accent

func update_minimap_pose(p_xz: Vector2, p_yaw: float, n_xz: PackedVector2Array, prog: float) -> void:
	if _minimap != null:
		_minimap.set_live_pose(p_xz, p_yaw, n_xz, prog)

func show_toast(msg: String) -> void:
	_toast_label.text = msg; _toast_panel.visible = true; _toast_panel.modulate.a = 1.0; _toast_timer = 2.1

func update_telemetry(data: Dictionary) -> void:
	if data.has("map_idx"): _active_map_idx = int(data["map_idx"])
	if data.has("weather_id"): _active_weather_id = String(data["weather_id"])
	if data.has("auto_weather"): _auto_weather_on = bool(data["auto_weather"])
	if data.has("pair_idx"): _active_pair_idx = int(data["pair_idx"])
	if data.has("ui_sprint_active"): _ui_sprint_on = bool(data["ui_sprint_active"])

	var meta: Dictionary = MAP_META[clampi(_active_map_idx, 0, MAP_META.size() - 1)]
	var map_name: String = String(data.get("map_name", meta["name"])).to_upper()
	var rank_str: String = String(data.get("rank_text", "1ST / 6"))
	var run_time_s: float = float(data.get("run_time_sec", 0.0))
	var gold_s: float = float(data.get("target_gold_sec", 220.0))
	var prog_01: float = clampf(float(data.get("progress_01", 0.0)), 0.0, 1.0)
	var stam_01: float = clampf(float(data.get("stamina_01", 1.0)), 0.0, 1.0)
	var exhausted: bool = bool(data.get("stamina_exhausted", false))
	var sprinting: bool = bool(data.get("is_sprinting", false))
	var slope_pct: float = float(data.get("slope_pct", 0.0))
	var cp_num: int = int(data.get("checkpoint_num", 0))
	var cp_tot: int = maxi(1, int(data.get("checkpoints_total", 12)))

	_hud_tl_label.text = "%s  %s  |  POS %s" % [String(meta["num"]), map_name, rank_str]
	_hud_cp_label.text = "CHECKPOINT %d / %d  •  PROGRESS %d%%" % [cp_num, cp_tot, int(round(prog_01 * 100.0))]
	if _hud_stand_pos_lbl != null:
		_hud_stand_pos_lbl.text = "POS %s" % rank_str
	if _hud_stand_hdr_lbl != null:
		var is_mp_r: bool = bool(data.get("is_mp_race", false))
		var hdr_txt: String = "MULTIPLAYER" if is_mp_r else "STANDINGS"
		if _hud_stand_hdr_lbl.text != hdr_txt:
			_hud_stand_hdr_lbl.text = hdr_txt
			_hud_stand_hdr_lbl.add_theme_color_override("font_color", COL_CYAN if is_mp_r else COL_MUTED)
	if data.has("standings") and not _hud_stand_rows.is_empty():
		var st_arr: Array = data["standings"] as Array
		var max_rows: int = _hud_stand_rows.size()
		if _last_stand_keys.size() != max_rows:
			_last_stand_keys.resize(max_rows)
			for ki in range(max_rows): _last_stand_keys[ki] = ""
		var show_cnt: int = mini(st_arr.size(), max_rows)
		if _hud_standings_panel != null:
			_hud_standings_panel.visible = show_cnt > 0
		var pl_true_idx: int = -1
		for pi in range(st_arr.size()):
			if bool((st_arr[pi] as Dictionary).get("is_player", false)):
				pl_true_idx = pi
				break
		var pin_player_last: bool = (st_arr.size() > max_rows and pl_true_idx >= max_rows)
		for ri in range(max_rows):
			var rd: Dictionary = _hud_stand_rows[ri]
			var r_bg := rd["bg"] as PanelContainer
			if ri >= show_cnt:
				if r_bg.visible:
					r_bg.visible = false
					_last_stand_keys[ri] = ""
				continue
			r_bg.visible = true
			var src_i: int = pl_true_idx if (pin_player_last and ri == max_rows - 1) else ri
			var row: Dictionary = st_arr[src_i] as Dictionary
			var is_pl: bool = bool(row.get("is_player", false))
			var is_rem: bool = bool(row.get("is_remote", false))
			var is_fin: bool = bool(row.get("finished", false))
			var r_nm: String = String(row.get("name", "Rider"))
			if r_nm.length() > 16:
				r_nm = r_nm.substr(0, 15) + "…"
			var pr_str: String = "FIN" if is_fin else ("%d%%" % int(round(clampf(float(row.get("progress_01", 0.0)), 0.0, 1.0) * 100.0)))
			var row_key: String = "%d|%s|%s|%d|%d|%d" % [src_i, r_nm, pr_str, 1 if is_pl else 0, 1 if is_rem else 0, 1 if is_fin else 0]
			if row_key == _last_stand_keys[ri]:
				continue
			_last_stand_keys[ri] = row_key
			var l_rk := rd["rank"] as Label
			var l_nm := rd["name"] as Label
			var l_pr := rd["prog"] as Label
			l_rk.text = "%d" % (src_i + 1)
			var rk_col: Color = Color("#FACC15") if src_i == 0 else (Color("#E2E8F0") if src_i == 1 else (Color("#D97706") if src_i == 2 else COL_MUTED))
			l_rk.add_theme_color_override("font_color", rk_col)
			l_nm.text = (r_nm + " (YOU)") if is_pl and r_nm.length() <= 10 else r_nm
			l_nm.add_theme_color_override("font_color", COL_VOLT if is_pl else (COL_CYAN if is_rem else COL_WHITE))
			l_pr.text = pr_str
			l_pr.add_theme_color_override("font_color", COL_VOLT if (is_pl or is_fin) else (COL_CYAN if is_rem else COL_MUTED))
			var sb_r := r_bg.get_theme_stylebox("panel") as StyleBoxFlat
			if sb_r != null:
				sb_r.bg_color = Color(0.87, 1.0, 0.0, 0.14) if is_pl else (Color(0.0, 0.90, 1.0, 0.10) if is_rem else Color(0.0, 0.0, 0.0, 0.0))
	_hud_tr_timer.text = _fmt_time(run_time_s)
	if data.has("split_deltas") and _hud_splits_box != null:
		var splits: Array = data["split_deltas"] as Array
		_hud_splits_panel.visible = not splits.is_empty()
		var s_key: String = str(splits.size()) + ":" + (str(snappedf(float(splits[splits.size() - 1]), 0.01)) if not splits.is_empty() else "")
		if s_key != _last_splits_key:
			_last_splits_key = s_key
			for ch in _hud_splits_box.get_children(): ch.queue_free()
			if not splits.is_empty():
				var start_si: int = maxi(0, splits.size() - 2)
				for si in range(start_si, splits.size()):
					var d_s: float = float(splits[si])
					_hud_splits_box.add_child(_lbl("%+.2fs" % d_s, 11, COL_VOLT if d_s <= 0.0 else COL_ORANGE))
	if data.has("npc_fracs"): _minimap.npc_fracs = data["npc_fracs"] as PackedFloat32Array
	if _hud_elev != null and absf(_hud_elev.progress_01 - prog_01) >= 0.004:
		_hud_elev.progress_01 = prog_01; _hud_elev.queue_redraw()
	if _boost_gauge != null:
		var bg_changed: bool = absf(_boost_gauge.stamina_01 - stam_01) >= 0.005 or _boost_gauge.exhausted != exhausted or _boost_gauge.is_sprinting != sprinting
		_boost_gauge.stamina_01 = stam_01; _boost_gauge.exhausted = exhausted; _boost_gauge.is_sprinting = sprinting
		if bg_changed:
			_boost_gauge.queue_redraw()

	var sb_state: int = 2 if exhausted else (1 if sprinting else 0)
	if sb_state != _last_sprint_state:
		_last_sprint_state = sb_state
		if sb_state == 2:
			_sprint_btn.text = "RECOVERING"; _sprint_btn.add_theme_stylebox_override("normal", _sb_sprint_tired); _sprint_btn.add_theme_color_override("font_color", COL_WHITE)
			_sprint_btn.add_theme_constant_override("outline_size", 2); _sprint_btn.add_theme_color_override("font_outline_color", COL_TEXT_STROKE)
		elif sb_state == 1:
			_sprint_btn.text = "SPRINTING!"; _sprint_btn.add_theme_stylebox_override("normal", _sb_sprint_on); _sprint_btn.add_theme_color_override("font_color", COL_DARK)
			_sprint_btn.add_theme_constant_override("outline_size", 0)
		else:
			_sprint_btn.text = "SPRINT READY  [SHIFT]"; _sprint_btn.add_theme_stylebox_override("normal", _sb_sprint_ready); _sprint_btn.add_theme_color_override("font_color", COL_VOLT)
			_sprint_btn.add_theme_constant_override("outline_size", 2); _sprint_btn.add_theme_color_override("font_outline_color", COL_TEXT_STROKE)

	if _pause_root.visible:
		_pause_subline.text = "%s %s // %s" % [String(meta["num"]), map_name, String(meta["disc"]).to_upper()]
		_pause_time_lbl.text = "EVENT TIME: %s" % _fmt_time(run_time_s)
		_pause_prog_lbl.text = "RACE PROGRESS: %s  (%d%%)" % [rank_str, int(round(prog_01 * 100.0))]
		_st_rank_lbl.text = rank_str; _st_time_lbl.text = _fmt_time(run_time_s); _st_gold_lbl.text = "Target Gold: %s" % _fmt_time(gold_s)
		var boost_tag: String = "RECOVERING" if exhausted else ("SPRINTING!" if sprinting else "READY")
		_st_boost_lbl.text = "%d%% %s" % [int(round(stam_01 * 100.0)), boost_tag]
		_st_slope_lbl.text = "Trail Grade: %+.0f%%" % slope_pct
		_st_score_lbl.text = "%d PTS" % int(data.get("trick_score", 0)); _st_air_lbl.text = "%.1fs" % float(data.get("total_airtime_sec", 0.0))
		_st_drift_lbl.text = "%d" % int(data.get("berm_drifts", 0))
		_elev_graph.progress_01 = prog_01; _elev_graph.queue_redraw(); _elev_pct_lbl.text = "%d%%" % int(round(prog_01 * 100.0))
		_ch_gold_lbl.text = "%s  Finish under %s" % ["☑" if (prog_01 >= 0.99 and run_time_s <= gold_s) else "☐", _fmt_time(gold_s)]
		_ch_whip_lbl.text = "%s  Land a Whip or Big Air" % ["☑" if bool(data.get("whip_landed", false)) else "☐"]
		_ch_boost_lbl.text = "%s  Unleash Full Sprint" % ["☑" if (sprinting or stam_01 < 0.72) else "☐"]
		var gp: Dictionary = GARAGE_PAIRS[clampi(_active_pair_idx, 0, GARAGE_PAIRS.size() - 1)]
		_setup_rider_lbl.text = "%s  [PRO]" % String(gp["rider"]); _setup_bike_lbl.text = String(gp["bike"])
		var wx_mode_s: String = "Auto" if _auto_weather_on else "Custom"
		_setup_surf_lbl.text = "Weather: %s (%s • Locked)  |  %s" % [_active_weather_id.capitalize().replace("_", " "), wx_mode_s, String(data.get("grip_text", "1.00 (dirt)"))]
