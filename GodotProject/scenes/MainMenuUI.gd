class_name MainMenuUI
extends CanvasLayer

## Reference-Sheet-Matched UI/UX for Downhill Racing 2027 (layer = 20).
## Brand Palette (Exact Design Sheet Spec):
##   Carbon Dark #0C0F14 | Deep Slate #1A222D | Neon Cyan #00E5FF
##   Volt Yellow #DFFF00 | Nitro Orange #FF5500 | Clean White #FFFFFF
## Uses the exact extracted DOWNHILL RACING 2027 logo & 2027 Neon Speed Emblem in EVERY view!
## Supports: 24/7 Worldwide Online Multiplayer (Supabase Cloud), LAN/IP fallback,
##   Resolution & Display Mode settings, Anisotropic Filtering, Anti-Aliasing,
##   White Balance, Audio, Haptics, FPS toggle (hidden by default), and full Xbox/PS Gamepad!

signal solo_race_requested()
signal track_preview_requested(map_idx: int)
signal weather_preview_requested(preset_id: String, auto_per_map: bool)
signal bike_preview_requested(bike_idx: int)
signal character_preview_requested(char_idx: int)
signal quality_changed(tier_idx: int)
signal vsync_changed(mode: int)
signal motion_blur_toggled(enabled: bool)
signal bloom_level_changed(level: int)
signal fov_changed(fov_deg: float)
signal graphics_setting_changed(key: String, value: Variant)
signal multiplayer_create_requested(lobby_name: String, port: int, map_idx: int, weather_id: String, ai_fill: bool, max_players: int)
signal multiplayer_join_requested(host_ip: String, port: int, player_name: String)
signal multiplayer_create_online_requested(lobby_name: String, map_idx: int, weather_id: String, ai_fill: bool, max_players: int, player_name: String)
signal multiplayer_join_online_requested(room_code: String, player_name: String)
signal multiplayer_settings_changed(map_idx: int, weather_id: String, ai_fill: bool, max_players: int, lobby_name: String)
signal multiplayer_refresh_lobbies_requested()
signal multiplayer_leave_requested()
signal multiplayer_start_requested(map_idx: int, weather_id: String, ai_fill: bool)
signal ui_sound_requested(kind: String)
signal quit_requested()

const COL_DARK := Color("#0C0F14")
const COL_SLATE := Color("#1A222D")
const COL_CYAN := Color("#00E5FF")
const COL_VOLT := Color("#DFFF00")
const COL_ORANGE := Color("#FF5500")
const COL_WHITE := Color("#FFFFFF")
const COL_GREEN := Color("#22C55E")
const COL_RED := Color("#EF4444")
const COL_MUTED := Color(0.68, 0.77, 0.86, 0.92)
const COL_GLASS := Color(0.047, 0.059, 0.078, 0.88)
const COL_GLASS_HEAVY := Color(0.047, 0.059, 0.078, 0.95)

const TRACK_DATA: Array[Dictionary] = [
	{"num": "01", "name": "Condor Ridge Descent", "country": "Argentina", "region": "South America", "len": "6.1 KM", "drop": "-943M", "diff": "MEDIUM", "stars": "★★★☆☆", "terrain": "Alpine Ridge, Bridges & Lake Bowl", "gold": "03:02.00", "map_xy": Vector2(0.285, 0.745), "shot": "map_01_ARG.png", "accent": Color("#00E5FF")},
	{"num": "02", "name": "Sangu Ridge Run", "country": "Bangladesh", "region": "South Asia", "len": "5.3 KM", "drop": "-884M", "diff": "HARD", "stars": "★★★★☆", "terrain": "Bamboo Switchbacks & Laterite", "gold": "02:42.00", "map_xy": Vector2(0.735, 0.435), "shot": "map_02_BGD.png", "accent": Color("#22C55E")},
	{"num": "03", "name": "Araucaria Rush", "country": "Brazil", "region": "South America", "len": "6.5 KM", "drop": "-740M", "diff": "MEDIUM", "stars": "★★★☆☆", "terrain": "Freeride Flow, Kickers & Fords", "gold": "03:12.00", "map_xy": Vector2(0.355, 0.655), "shot": "map_03_BRA.png", "accent": Color("#DFFF00")},
	{"num": "04", "name": "Deodar Descent", "country": "India", "region": "Himalayas", "len": "7.2 KM", "drop": "-960M", "diff": "EXPERT", "stars": "★★★★★", "terrain": "Himalayan Endurance & Snow", "gold": "03:35.00", "map_xy": Vector2(0.700, 0.365), "shot": "map_04_IND.png", "accent": Color("#00E5FF")},
	{"num": "05", "name": "Pale Spire Downhill", "country": "Italy", "region": "Dolomites", "len": "5.8 KM", "drop": "-880M", "diff": "HARD", "stars": "★★★★☆", "terrain": "Dolomite Scree Chutes & Galleries", "gold": "02:55.00", "map_xy": Vector2(0.520, 0.285), "shot": "map_05_ITA.png", "accent": Color("#FF5500")},
	{"num": "06", "name": "Slate & Fell", "country": "England", "region": "Lake District", "len": "5.5 KM", "drop": "-680M", "diff": "HARD", "stars": "★★★★☆", "terrain": "Wet Slate Quarry & Moorland", "gold": "02:48.00", "map_xy": Vector2(0.478, 0.238), "shot": "map_06_ENG.png", "accent": Color("#A78BFA")},
]

const BIKE_DATA: Array[Dictionary] = BikeStatsDB.BIKES

const CHAR_DATA: Array[Dictionary] = [
	{"name": "Pessi Penlassino", "country": "Argentina", "div": "PRO DIVISION // #01", "spec": "High-Speed Alpine Lines", "helmet": "Clearcoat Aero Full-Face", "jersey": "Ripstop Ice Blue/Black", "boots": "Lock-Grip DH Pro"},
	{"name": "Shahi Padnan", "country": "Bangladesh", "div": "PRO DIVISION // #02", "spec": "Switchbacks & Wet Mud", "helmet": "Emerald Vent Shell", "jersey": "Breathable Forest/White", "boots": "Reinforced Mud Boot"},
	{"name": "Tassi Junior", "country": "Brazil", "div": "FREERIDE // #03", "spec": "Big-Air Whips & Spins", "helmet": "Apex Matte Carbon", "jersey": "Sunburst Flow Kit", "boots": "Shock-Absorb Sole"},
	{"name": "Samira Samiri", "country": "India", "div": "ENDURANCE // #04", "spec": "Steep Snow & Rock Gardens", "helmet": "Glacier Clearcoat", "jersey": "Polar White/Teal", "boots": "Thermal DH Boot"},
	{"name": "Anito Papareo", "country": "Italy", "div": "WORLD CUP // #05", "spec": "Dolomite Scree Braking", "helmet": "Crimson Race Shell", "jersey": "Tuscany Red/Charcoal", "boots": "Carbon Shank DH"},
	{"name": "Rijlo Puff", "country": "England", "div": "TECHNICAL // #06", "spec": "Slippery Slate & Roots", "helmet": "Storm Slate Pro", "jersey": "Moorland Navy/Gold", "boots": "High-Traction Lug"},
]

const WEATHER_LABELS: Array[String] = ["Auto", "Clear", "Overcast", "Wet Mud", "Rain", "Snow", "Fog"]
const WEATHER_IDS: Array[String] = ["auto", "clear", "overcast", "wet_mud", "heavy_rain", "alpine_snow", "valley_fog"]
const QUALITY_NAMES: Array[String] = ["Low (iGPU)", "Medium", "High", "Ultra"]
const VSYNC_NAMES: Array[String] = ["Off", "On", "Adaptive"]
const RSCALE_NAMES: Array[String] = ["65%", "75%", "85%", "100%"]
const RSCALE_VALS: Array[float] = [0.65, 0.75, 0.85, 1.00]
const SHADOW_NAMES: Array[String] = ["Off", "Low", "Med", "High", "Ultra"]
const VEG_NAMES: Array[String] = ["40%", "65%", "85%", "100%"]
const VEG_VALS: Array[float] = [0.40, 0.65, 0.85, 1.00]
const DRAW_NAMES: Array[String] = ["Near", "Med", "Far", "Ultra"]
const DRAW_VALS: Array[float] = [0.70, 0.85, 1.15, 1.45]
const POM_NAMES: Array[String] = ["Off", "Low", "High"]
const CLOUD_NAMES: Array[String] = ["Off", "Low", "Med", "High"]
const BLOOM_NAMES: Array[String] = ["Off", "Low", "Med", "High"]
const MBLUR_NAMES: Array[String] = ["Off", "Low", "High"]
const ANISO_NAMES: Array[String] = ["Off", "2x", "4x", "8x", "16x"]
const AA_NAMES: Array[String] = ["Off", "FXAA", "MSAA 2x", "MSAA 4x"]
const WB_NAMES: Array[String] = ["Auto Map", "Cool", "Warm", "Daylight"]
const MUS_NAMES: Array[String] = ["Off", "35%", "75%", "100%"]
const MUS_VALS: Array[float] = [0.0, 0.35, 0.75, 1.0]
const SFX_NAMES: Array[String] = ["Off", "50%", "90%", "100%"]
const SFX_VALS: Array[float] = [0.0, 0.50, 0.90, 1.0]
const CAM_STYLE_NAMES: Array[String] = ["Pro Chase", "Close Chase", "Handlebar POV", "Cinematic"]
const FOV_VALUES: Array[float] = [58.0, 64.0, 72.0]

# ---------------------------------------------------------------------------
# Custom-drawn Slanted Carbon Sidebar (Reference Design Sheet Main Menu!)
# ---------------------------------------------------------------------------
class AngledSidebarControl extends Control:
	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var top_r: float = w * 0.345
		var bot_r: float = w * 0.275
		var poly := PackedVector2Array([Vector2(0, 0), Vector2(top_r, 0), Vector2(bot_r, h), Vector2(0, h)])
		draw_colored_polygon(poly, Color(0.047, 0.059, 0.078, 0.92))
		# Diagonal speed sheen stripes on the carbon edge
		draw_line(Vector2(top_r, 0), Vector2(bot_r, h), Color("#00E5FF"), 3.0, true)
		draw_line(Vector2(top_r + 6.0, 0), Vector2(bot_r + 6.0, h), Color(0.87, 1.0, 0.0, 0.55), 1.5, true)

# ---------------------------------------------------------------------------
# Custom-drawn Vector World Map
# ---------------------------------------------------------------------------
class WorldMapControl extends Control:
	signal pin_clicked(idx: int)
	var selected_idx: int = 0
	var tracks: Array[Dictionary] = []
	var _pulse: float = 0.0
	var _redraw_acc: float = 0.0

	func _process(delta: float) -> void:
		if visible:
			_pulse += delta * 3.0
			_redraw_acc += delta
			if _redraw_acc >= 0.083: # 12 Hz smooth pin pulse instead of every-frame redraw!
				_redraw_acc = 0.0
				queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				for i in range(tracks.size()):
					var nxy: Vector2 = tracks[i]["map_xy"] as Vector2
					var pt := Vector2(nxy.x * size.x, nxy.y * size.y)
					if pt.distance_to(mb.position) <= 26.0:
						selected_idx = i
						emit_signal("pin_clicked", i)
						accept_event()
						return

	func _draw_poly_norm(pts: Array, fill_c: Color, edge_c: Color) -> void:
		var poly := PackedVector2Array()
		for p in pts:
			var v: Vector2 = p as Vector2
			poly.append(Vector2(v.x * size.x, v.y * size.y))
		draw_colored_polygon(poly, fill_c)
		poly.append(poly[0])
		draw_polyline(poly, edge_c, 1.2, true)

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color("#0C0F14"), true)
		var gc := Color(0.0, 0.90, 1.0, 0.12)
		for xi in range(1, 8):
			draw_line(Vector2(w * float(xi) / 8.0, 0), Vector2(w * float(xi) / 8.0, h), gc, 1.0)
		for yi in range(1, 6):
			draw_line(Vector2(0, h * float(yi) / 6.0), Vector2(w, h * float(yi) / 6.0), gc, 1.0)
		var land_f := Color("#1A222D")
		var land_e := Color(0.0, 0.90, 1.0, 0.36)
		_draw_poly_norm([Vector2(0.08,0.14), Vector2(0.27,0.12), Vector2(0.32,0.28), Vector2(0.26,0.43), Vector2(0.21,0.48), Vector2(0.15,0.40), Vector2(0.11,0.27)], land_f, land_e)
		_draw_poly_norm([Vector2(0.33,0.06), Vector2(0.41,0.07), Vector2(0.39,0.16), Vector2(0.34,0.14)], land_f, land_e)
		_draw_poly_norm([Vector2(0.24,0.50), Vector2(0.34,0.53), Vector2(0.38,0.65), Vector2(0.32,0.83), Vector2(0.27,0.89), Vector2(0.25,0.72), Vector2(0.22,0.59)], land_f, land_e)
		_draw_poly_norm([Vector2(0.45,0.16), Vector2(0.58,0.14), Vector2(0.60,0.31), Vector2(0.52,0.34), Vector2(0.46,0.29)], land_f, land_e)
		_draw_poly_norm([Vector2(0.46,0.38), Vector2(0.59,0.37), Vector2(0.63,0.53), Vector2(0.57,0.78), Vector2(0.51,0.76), Vector2(0.47,0.56)], land_f, land_e)
		_draw_poly_norm([Vector2(0.58,0.13), Vector2(0.86,0.16), Vector2(0.88,0.36), Vector2(0.79,0.50), Vector2(0.71,0.48), Vector2(0.65,0.44), Vector2(0.60,0.32)], land_f, land_e)
		_draw_poly_norm([Vector2(0.78,0.63), Vector2(0.89,0.63), Vector2(0.91,0.77), Vector2(0.80,0.79)], land_f, land_e)

		if tracks.size() < 2:
			return
		var sel_n: Vector2 = tracks[selected_idx]["map_xy"] as Vector2
		var sel_p := Vector2(sel_n.x * w, sel_n.y * h)
		for i in range(tracks.size()):
			if i == selected_idx:
				continue
			var tn: Vector2 = tracks[i]["map_xy"] as Vector2
			var tp := Vector2(tn.x * w, tn.y * h)
			var mid := (sel_p + tp) * 0.5 + Vector2(0.0, -clampf(sel_p.distance_to(tp) * 0.24, 18.0, 68.0))
			var arc_pts := PackedVector2Array()
			for s in range(19):
				var t: float = float(s) / 18.0
				arc_pts.append((1.0 - t) * (1.0 - t) * sel_p + 2.0 * (1.0 - t) * t * mid + t * t * tp)
			draw_polyline(arc_pts, Color(0.0, 0.90, 1.0, 0.40), 1.8, true)

		var font: Font = ThemeDB.fallback_font
		for i in range(tracks.size()):
			var td: Dictionary = tracks[i]
			var nxy: Vector2 = td["map_xy"] as Vector2
			var pt := Vector2(nxy.x * w, nxy.y * h)
			var is_sel: bool = (i == selected_idx)
			var acc: Color = Color("#DFFF00") if is_sel else (td["accent"] as Color)
			if is_sel:
				draw_arc(pt, 13.0 + sin(_pulse) * 4.5, 0.0, TAU, 24, Color("#00E5FF"), 2.0, true)
				draw_circle(pt, 8.0, acc)
				draw_circle(pt, 3.5, Color("#0C0F14"))
			else:
				draw_circle(pt, 5.5, Color("#0C0F14"))
				draw_circle(pt, 3.8, acc)
			var tag := "%s %s" % [String(td["num"]), String(td["country"])]
			var lx: float = clampf(pt.x + 11.0, 6.0, w - 115.0)
			var ly: float = clampf(pt.y + 4.0, 14.0, h - 8.0)
			if i == 5: ly -= 16.0
			elif i == 1: ly += 14.0
			draw_rect(Rect2(lx - 3.0, ly - 11.0, float(tag.length()) * 6.5 + 8.0, 15.0), Color(0.047, 0.059, 0.078, 0.88), true)
			draw_string(font, Vector2(lx, ly), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#DFFF00") if is_sel else Color(0.84, 0.90, 0.96))

# ---------------------------------------------------------------------------
# Internal State & UI Nodes
# ---------------------------------------------------------------------------
var _root: Control
var _view_home: Control
var _view_mp: Control
var _view_track: Control
var _view_bike: Control
var _view_char: Control
var _view_options: Control
var _active_view: String = "home"

var _sb_card: StyleBoxFlat
var _sb_btn: StyleBoxFlat
var _sb_btn_h: StyleBoxFlat
var _sb_btn_focus: StyleBoxFlat
var _sb_btn_act: StyleBoxFlat
var _sb_primary: StyleBoxFlat
var _sb_primary_h: StyleBoxFlat
var _sb_input: StyleBoxFlat

var _sel_map_idx: int = 0
var _sel_bike_idx: int = 0
var _sel_char_idx: int = 0
var _sel_weather_id: String = "auto"

var _sel_quality_idx: int = 0
var _sel_vsync_idx: int = 1
var _sel_fpscap_idx: int = 0
var _sel_res_idx: int = 0
var _sel_dmode_idx: int = 0
var _sel_rscale_idx: int = 2
var _sel_shadow_idx: int = 1
var _sel_veg_idx: int = 2
var _sel_draw_idx: int = 1
var _sel_pom_idx: int = 0
var _sel_cloud_idx: int = 1
var _sel_bloom_idx: int = 2
var _sel_mblur_idx: int = 1
var _sel_aniso_idx: int = 2
var _sel_aa_idx: int = 1
var _sel_wb_idx: int = 0
var _sel_mus_idx: int = 2
var _sel_sfx_idx: int = 2
var _haptics_on: bool = true
var _drs_on: bool = true
var _sel_cam_idx: int = 0
var _sel_fov_idx: int = 1
var _show_fps: bool = false

var _tex_logo: Texture2D
var _tex_emblem: Texture2D
var _tex_keyart: Texture2D

var _focus_home_btn: Button
var _focus_mp_btn: Button
var _focus_track_btn: Button
var _focus_bike_btn: Button
var _focus_char_btn: Button
var _focus_opt_btn: Button

var _home_profile_lbl: Label
var _home_season_lbl: Label
var _home_hint_lbl: Label

# Multiplayer nodes (Online 24/7 Cloud + LAN toggle)
var _mp_online_mode: bool = true
var _mp_mode_bar: Control
var _mp_mode_online_btn: Button
var _mp_mode_lan_btn: Button
var _mp_online_panel: Control
var _mp_lan_panel: Control
var _mp_roster_card: PanelContainer
var _mp_stage_code_lbl: Label
var _mp_stage_copy_btn: Button
var _mp_stage_host_row: Control
var _mp_stage_track_btn: Button
var _mp_stage_wx_btn: Button
var _mp_stage_maxp_btn: Button
var _mp_stage_start_btn: Button
var _mp_stage_leave_btn: Button
var _mp_stage_wait_lbl: Label
var _mp_stage_garage_btn: Button
var _mp_on_name_ed: LineEdit
var _mp_on_track_btn: Button
var _mp_on_weather_btn: Button
var _mp_on_aifill_btn: Button
var _mp_on_maxp_btn: Button
var _mp_on_code_lbl: Label
var _mp_on_copy_btn: Button
var _mp_on_create_btn: Button
var _mp_on_start_btn: Button
var _mp_on_join_code_ed: LineEdit
var _mp_on_join_name_ed: LineEdit
var _mp_on_join_btn: Button
var _mp_on_leave_btn: Button
var _mp_pub_list_box: VBoxContainer
var _mp_host_name_ed: LineEdit
var _mp_name_modal: Control
var _mp_reg_title_lbl: Label
var _mp_reg_sub_lbl: Label
var _mp_reg_name_ed: LineEdit
var _mp_reg_err_lbl: Label
var _mp_pending_join_mode: String = "" # "online" | "lan"
var _mp_pending_join_code: String = ""
var _mp_pending_join_ip: String = ""
var _mp_pending_join_port: int = 7777
var _saved_player_name: String = ""

var _mp_lobby_name_ed: LineEdit
var _mp_host_port_ed: LineEdit
var _mp_track_btn: Button
var _mp_lan_weather_btn: Button
var _mp_aifill_btn: Button
var _mp_lan_maxp_btn: Button
var _mp_create_btn: Button
var _mp_start_btn: Button
var _mp_lan_ip_lbl: Label
var _mp_join_ip_ed: LineEdit
var _mp_join_port_ed: LineEdit
var _mp_join_name_ed: LineEdit
var _mp_join_btn: Button
var _mp_leave_btn: Button
var _mp_room_summary_lbl: Label
var _mp_track_preview_tex: TextureRect
var _mp_my_rider_btn: Button
var _mp_my_bike_btn: Button
var _solo_wizard_active: bool = false
var _mp_garage_return: bool = false
var _practice_admin_on: bool = false
var _opt_admin_btn: Button
var _bk_header_lbl: Label
var _bk_cta_btn: Button
var _bk_rider_btns: Array[Button] = []
var _trk_setup_summary_lbl: Label
var _mp_status_lbl: Label
var _mp_roster_box: VBoxContainer
var _mp_ai_fill: bool = false # Strictly zero AI in multiplayer!
var _mp_max_players: int = 12
var _mp_room_code_live: String = ""
var _mp_copy_reset_t: float = 0.0
var _mp_lobby_active: bool = false
var _mp_is_host: bool = false

var _world_map: WorldMapControl
var _trk_title: Label
var _trk_region: Label
var _trk_stats: Label
var _trk_diff: Label
var _trk_terrain: Label
var _trk_gold: Label
var _trk_preview_tex: TextureRect
var _trk_btns: Array[Button] = []
var _wx_btns: Array[Button] = []

var _bk_title: Label
var _bk_cls: Label
var _bk_bars: Array[ProgressBar] = []
var _bk_vals: Array[Label] = []
var _bk_part_vals: Array[Label] = []
var _bk_part_cards: Array[PanelContainer] = []
var _bk_btns: Array[Button] = []
var _sel_part_idx: int = 0

var _ch_title: Label
var _ch_div: Label
var _ch_spec: Label
var _ch_gear: Label
var _ch_btns: Array[Button] = []

var _active_grade_lbl: Label
var _opt_res_btns: Array[Button] = []
var _opt_dmode_btns: Array[Button] = []
var _opt_qual_btns: Array[Button] = []
var _opt_rscale_btns: Array[Button] = []
var _opt_shadow_btns: Array[Button] = []
var _opt_veg_btns: Array[Button] = []
var _opt_draw_btns: Array[Button] = []
var _opt_pom_btns: Array[Button] = []
var _opt_cloud_btns: Array[Button] = []
var _opt_bloom_btns: Array[Button] = []
var _opt_mblur_btns: Array[Button] = []
var _opt_aniso_btns: Array[Button] = []
var _opt_aa_btns: Array[Button] = []
var _opt_wb_btns: Array[Button] = []
var _opt_mus_btns: Array[Button] = []
var _opt_sfx_btns: Array[Button] = []
var _opt_haptics_btn: Button
var _opt_cam_btns: Array[Button] = []
var _opt_cam_h_slider: HSlider
var _opt_cam_h_lbl: Label
var _sel_cam_h: float = 0.45
var _opt_fov_btns: Array[Button] = []
var _opt_vsync_btns: Array[Button] = []
var _opt_fpscap_btns: Array[Button] = []
var _opt_fps_btn: Button
var _opt_drs_btn: Button
var _opt_hw_lbl: Label

var _preview_cache: Dictionary = {}

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_ui_art()
	_init_styles()
	_root = Control.new()
	_root.name = "MainMenuRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_root)

	_build_home_view()
	_build_multiplayer_view()
	_build_track_view()
	_build_bike_view()
	_build_char_view()
	_build_options_view()

	_refresh_all_labels()
	set_view("home")

func _load_ui_art() -> void:
	if ResourceLoader.exists("res://assets/ui_art/logo_downhill_2027.png"):
		_tex_logo = load("res://assets/ui_art/logo_downhill_2027.png") as Texture2D
	if ResourceLoader.exists("res://assets/ui_art/emblem_world_tour.png"):
		_tex_emblem = load("res://assets/ui_art/emblem_world_tour.png") as Texture2D
	if ResourceLoader.exists("res://assets/ui_art/keyart_hero_banner.png"):
		_tex_keyart = load("res://assets/ui_art/keyart_hero_banner.png") as Texture2D

func _add_sheet_header(parent: Control, subtitle: String, show_back: bool = true) -> void:
	var bar := PanelContainer.new()
	bar.anchor_left = 0.0; bar.anchor_right = 1.0; bar.anchor_top = 0.0
	bar.offset_left = 0.0; bar.offset_right = 0.0; bar.offset_top = 0.0; bar.offset_bottom = 58.0
	var b_sb := _make_sb(Color(0.047, 0.059, 0.078, 0.94), Color("#1A222D"), 0, 1, 20, 6, 20, 6)
	b_sb.border_width_bottom = 2
	b_sb.border_color = COL_CYAN
	bar.add_theme_stylebox_override("panel", b_sb)
	parent.add_child(bar)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	bar.add_child(hdr)
	if _tex_logo != null:
		var lr := TextureRect.new()
		lr.texture = _tex_logo
		lr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lr.custom_minimum_size = Vector2(150.0, 42.0)
		lr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(lr)
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(2.0, 26.0)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sep.color = COL_VOLT
	hdr.add_child(sep)
	var sl := _lbl(subtitle, 16, COL_WHITE)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr.add_child(sl)
	if show_back:
		var b_back := Button.new()
		b_back.text = "←  BACK"
		b_back.custom_minimum_size = Vector2(106.0, 32.0)
		b_back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_style_btn(b_back, _sb_btn, _sb_btn_h, 11)
		b_back.pressed.connect(func(): set_view("home"))
		hdr.add_child(b_back)

func _add_keyart_backdrop(parent: Control, alpha: float = 0.22) -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.047, 0.059, 0.078, 0.94)
	parent.add_child(bg)
	if _tex_keyart != null:
		var tr := TextureRect.new()
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.texture = _tex_keyart
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.modulate = Color(1.0, 1.0, 1.0, alpha)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(tr)

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") and _active_view != "home":
		set_view("home")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_page_up") or event.is_action_pressed("ui_page_down"):
		var delta_i: int = -1 if event.is_action_pressed("ui_page_up") else 1
		if _active_view == "track":
			_sel_map_idx = posmod(_sel_map_idx + delta_i, TRACK_DATA.size())
			_refresh_all_labels(); emit_signal("track_preview_requested", _sel_map_idx)
			get_viewport().set_input_as_handled()
		elif _active_view == "bike":
			_sel_bike_idx = posmod(_sel_bike_idx + delta_i, BIKE_DATA.size())
			_refresh_all_labels(); emit_signal("bike_preview_requested", _sel_bike_idx)
			get_viewport().set_input_as_handled()
		elif _active_view == "character":
			_sel_char_idx = posmod(_sel_char_idx + delta_i, CHAR_DATA.size())
			_refresh_all_labels(); emit_signal("character_preview_requested", _sel_char_idx)
			get_viewport().set_input_as_handled()

func _make_sb(bg: Color, bd: Color, r: int, bw: int, pl: int, pt: int, pr: int, pb: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = bd
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(r)
	sb.content_margin_left = pl; sb.content_margin_top = pt
	sb.content_margin_right = pr; sb.content_margin_bottom = pb
	return sb

func _init_styles() -> void:
	_sb_card = _make_sb(COL_GLASS, COL_SLATE, 6, 1, 14, 11, 14, 11)
	_sb_card.border_color = COL_CYAN
	_sb_card.border_width_left = 3
	_sb_card.border_width_top = 1
	_sb_card.border_width_right = 1
	_sb_card.border_width_bottom = 1

	_sb_btn = _make_sb(COL_SLATE, Color(1, 1, 1, 0.14), 4, 1, 12, 6, 12, 6)
	_sb_btn.border_width_left = 3
	_sb_btn.border_color = Color(0.28, 0.40, 0.50, 0.65)
	_sb_btn_h = _make_sb(Color(0.0, 0.36, 0.44, 0.94), COL_CYAN, 4, 2, 12, 6, 12, 6)
	_sb_btn_focus = _make_sb(Color(0.06, 0.38, 0.46, 0.96), COL_VOLT, 4, 2, 12, 6, 12, 6)
	_sb_btn_act = _make_sb(Color(0.0, 0.56, 0.68, 0.96), COL_CYAN, 4, 2, 12, 6, 12, 6)
	_sb_primary = _make_sb(COL_CYAN, COL_VOLT, 4, 2, 18, 9, 18, 9)
	_sb_primary_h = _make_sb(COL_VOLT, COL_WHITE, 4, 2, 18, 9, 18, 9)
	_sb_input = _make_sb(COL_DARK, Color(0.0, 0.90, 1.0, 0.45), 4, 1, 6, 5, 6, 5)

func _lbl(txt: String, sz: int, col: Color = COL_WHITE) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l

func _style_btn(b: Button, n_sb: StyleBoxFlat, h_sb: StyleBoxFlat, sz: int, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, dark_txt: bool = false) -> void:
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", n_sb)
	b.add_theme_stylebox_override("hover", h_sb)
	b.add_theme_stylebox_override("pressed", h_sb)
	b.add_theme_stylebox_override("focus", _sb_btn_focus)
	b.add_theme_font_size_override("font_size", sz)
	b.add_theme_color_override("font_color", COL_DARK if dark_txt else COL_WHITE)
	b.add_theme_color_override("font_hover_color", COL_DARK if h_sb == _sb_primary_h else COL_WHITE)
	b.add_theme_color_override("font_focus_color", COL_WHITE)
	b.alignment = align
	b.clip_text = true
	b.pressed.connect(func(): emit_signal("ui_sound_requested", "click"))
	b.focus_entered.connect(func(): emit_signal("ui_sound_requested", "hover"))

func _style_edit(ed: LineEdit) -> void:
	ed.focus_mode = Control.FOCUS_ALL
	ed.add_theme_stylebox_override("normal", _sb_input)
	ed.add_theme_stylebox_override("focus", _sb_btn_focus)
	ed.add_theme_font_size_override("font_size", 11)
	ed.add_theme_color_override("font_color", COL_WHITE)
	ed.custom_minimum_size = Vector2(ed.custom_minimum_size.x, 27.0)

func _make_option_row(parent: VBoxContainer, title: String, labels: Array[String], cb: Callable) -> Array[Button]:
	parent.add_child(_lbl(title, 9, COL_MUTED))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	parent.add_child(h)
	var out: Array[Button] = []
	for i in range(labels.size()):
		var b := Button.new()
		b.text = labels[i]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0.0, 25.0)
		_style_btn(b, _sb_btn, _sb_btn_h, 9)
		var idx := i
		b.pressed.connect(func(): cb.call(idx))
		h.add_child(b)
		out.append(b)
	return out

# ---------------------------------------------------------------------------
# 1. HOME SCREEN (Exact Match to Reference Sheet MAIN MENU SCREEN!)
# ---------------------------------------------------------------------------
func _build_home_view() -> void:
	_view_home = Control.new()
	_view_home.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_home.mouse_filter = Control.MOUSE_FILTER_PASS
	_root.add_child(_view_home)

	var sidebar := AngledSidebarControl.new()
	sidebar.set_anchors_preset(Control.PRESET_FULL_RECT)
	sidebar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view_home.add_child(sidebar)

	# Top-Left Exact Extracted DOWNHILL RACING 2027 Logo
	if _tex_logo != null:
		var logo_rect := TextureRect.new()
		logo_rect.texture = _tex_logo
		logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo_rect.anchor_left = 0.0; logo_rect.anchor_top = 0.0
		logo_rect.offset_left = 26.0; logo_rect.offset_top = 20.0
		logo_rect.offset_right = 310.0; logo_rect.offset_bottom = 112.0
		logo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_view_home.add_child(logo_rect)

	# Left Slanted Navigation Stack
	var nav := VBoxContainer.new()
	nav.anchor_left = 0.0; nav.anchor_top = 0.0
	nav.offset_left = 30.0; nav.offset_top = 128.0
	nav.offset_right = 278.0
	nav.add_theme_constant_override("separation", 7)
	_view_home.add_child(nav)

	var b_solo := Button.new()
	b_solo.text = "SOLO RACE  (VS AI)"
	b_solo.custom_minimum_size = Vector2(248.0, 42.0)
	_style_btn(b_solo, _sb_primary, _sb_primary_h, 14, HORIZONTAL_ALIGNMENT_LEFT, true)
	b_solo.pressed.connect(func():
		_solo_wizard_active = true
		_mp_garage_return = false
		set_view("bike")
	)
	nav.add_child(b_solo)
	_focus_home_btn = b_solo

	var nav_items: Array[Array] = [
		["MULTIPLAYER", func(): set_view("multiplayer")],
		["BIKE & GARAGE", func(): set_view("bike")],
		["WORLD TOUR MAP", func(): set_view("track")],
		["CHARACTER ROSTER", func(): set_view("character")],
		["OPTIONS", func(): set_view("options")],
		["QUIT", func(): emit_signal("quit_requested")],
	]
	for item in nav_items:
		var bt := Button.new()
		bt.text = String(item[0])
		bt.custom_minimum_size = Vector2(248.0, 34.0)
		_style_btn(bt, _sb_btn, _sb_btn_h, 12, HORIZONTAL_ALIGNMENT_LEFT)
		bt.pressed.connect(item[1] as Callable)
		nav.add_child(bt)

	# Top-Right Player Profile Pill (Matches Sheet: LVL 34 | APEX_RIDER + XP bar + Emblem)
	var prof := PanelContainer.new()
	prof.anchor_left = 1.0; prof.anchor_right = 1.0
	prof.anchor_top = 0.0; prof.anchor_bottom = 0.0
	prof.offset_left = -256.0; prof.offset_right = -24.0
	prof.offset_top = 22.0; prof.offset_bottom = 70.0
	prof.add_theme_stylebox_override("panel", _make_sb(COL_GLASS_HEAVY, COL_CYAN, 6, 1, 10, 6, 12, 6))
	_view_home.add_child(prof)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 10)
	prof.add_child(ph)
	if _tex_emblem != null:
		var pem := TextureRect.new()
		pem.texture = _tex_emblem
		pem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pem.custom_minimum_size = Vector2(34.0, 34.0)
		pem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ph.add_child(pem)
	var pv := VBoxContainer.new()
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.add_theme_constant_override("separation", 3)
	_home_profile_lbl = _lbl("LVL 34  |  PESSI PENLASSINO", 10, COL_WHITE)
	pv.add_child(_home_profile_lbl)
	var xp := ProgressBar.new()
	xp.min_value = 0; xp.max_value = 100; xp.value = 68; xp.show_percentage = false
	xp.custom_minimum_size = Vector2(0.0, 6.0)
	var xpf := StyleBoxFlat.new(); xpf.bg_color = COL_VOLT; xpf.set_corner_radius_all(3)
	var xpb := StyleBoxFlat.new(); xpb.bg_color = COL_SLATE; xpb.set_corner_radius_all(3)
	xp.add_theme_stylebox_override("fill", xpf)
	xp.add_theme_stylebox_override("background", xpb)
	pv.add_child(xp)
	ph.add_child(pv)

	# Bottom Full-Width Footer Bar (Exact Reference Sheet Layout!)
	var bot := PanelContainer.new()
	bot.anchor_left = 0.0; bot.anchor_right = 1.0
	bot.anchor_top = 1.0; bot.anchor_bottom = 1.0
	bot.offset_left = 0.0; bot.offset_right = 0.0
	bot.offset_top = -36.0; bot.offset_bottom = 0.0
	var b_sb := _make_sb(Color(0.047, 0.059, 0.078, 0.94), COL_SLATE, 0, 1, 20, 4, 20, 4)
	b_sb.border_width_top = 1; b_sb.border_color = COL_CYAN
	bot.add_theme_stylebox_override("panel", b_sb)
	_view_home.add_child(bot)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	bot.add_child(bh)
	if _tex_emblem != null:
		var bem := TextureRect.new()
		bem.texture = _tex_emblem
		bem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bem.custom_minimum_size = Vector2(24.0, 24.0)
		bh.add_child(bem)
	_home_season_lbl = _lbl("SEASON 1: CONDOR RIDGE DESCENT CHAMPIONSHIP", 10, COL_VOLT)
	_home_season_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(_home_season_lbl)
	_home_hint_lbl = _lbl(ControllerInputSetup.get_prompt_bar("menu"), 10, COL_MUTED)
	bh.add_child(_home_hint_lbl)

# ---------------------------------------------------------------------------
# 2. MULTIPLAYER (24/7 FREE SUPABASE CLOUD ONLINE + LAN FALLBACK!)
# ---------------------------------------------------------------------------
func _build_multiplayer_view() -> void:
	_view_mp = Control.new()
	_view_mp.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_mp.visible = false
	_root.add_child(_view_mp)
	_add_keyart_backdrop(_view_mp, 0.22)
	_add_sheet_header(_view_mp, "MULTIPLAYER  //  WORLDWIDE ONLINE & LAN LOBBIES")

	# Mode Switch Bar
	var mrow := HBoxContainer.new()
	mrow.anchor_left = 0.0; mrow.anchor_right = 1.0; mrow.anchor_top = 0.0
	mrow.offset_left = 24.0; mrow.offset_right = -24.0; mrow.offset_top = 66.0; mrow.offset_bottom = 98.0
	mrow.add_theme_constant_override("separation", 10)
	_mp_mode_bar = mrow
	_view_mp.add_child(mrow)

	_mp_mode_online_btn = Button.new()
	_mp_mode_online_btn.text = "🌐  ONLINE WORLDWIDE  (24/7 FREE CLOUD — ROOM CODES)"
	_mp_mode_online_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(_mp_mode_online_btn, _sb_primary, _sb_primary_h, 11, HORIZONTAL_ALIGNMENT_CENTER, true)
	_mp_mode_online_btn.pressed.connect(func(): _set_mp_mode(true))
	mrow.add_child(_mp_mode_online_btn)

	_mp_mode_lan_btn = Button.new()
	_mp_mode_lan_btn.text = "⚡  LAN / DIRECT IP  (LOCAL WI-FI)"
	_mp_mode_lan_btn.custom_minimum_size = Vector2(240.0, 0.0)
	_style_btn(_mp_mode_lan_btn, _sb_btn, _sb_btn_h, 11)
	_mp_mode_lan_btn.pressed.connect(func(): _set_mp_mode(false))
	mrow.add_child(_mp_mode_lan_btn)

	# ONLINE PANEL (Stage 1: Clean spacious Host + Join & Public Browser!)
	_mp_online_panel = HBoxContainer.new()
	_mp_online_panel.anchor_left = 0.0; _mp_online_panel.anchor_right = 1.0
	_mp_online_panel.anchor_top = 0.19; _mp_online_panel.anchor_bottom = 0.78
	_mp_online_panel.offset_left = 24.0; _mp_online_panel.offset_right = -24.0
	(_mp_online_panel as HBoxContainer).add_theme_constant_override("separation", 14)
	_view_mp.add_child(_mp_online_panel)

	var oc1 := PanelContainer.new(); oc1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	oc1.add_theme_stylebox_override("panel", _sb_card); _mp_online_panel.add_child(oc1)
	var ov1 := VBoxContainer.new(); ov1.add_theme_constant_override("separation", 8); oc1.add_child(ov1)
	ov1.add_child(_lbl("1.  HOST AN ONLINE ROOM  (HUMAN VS HUMAN • ZERO AI)", 12, COL_CYAN))
	var oh_host := HBoxContainer.new(); oh_host.add_theme_constant_override("separation", 8); ov1.add_child(oh_host)
	_mp_on_name_ed = LineEdit.new(); _mp_on_name_ed.text = "World Tour Pro Room"; _mp_on_name_ed.placeholder_text = "Room Name"; _mp_on_name_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_on_name_ed.size_flags_stretch_ratio = 1.3; _mp_on_name_ed.custom_minimum_size = Vector2(0.0, 30.0); _style_edit(_mp_on_name_ed)
	oh_host.add_child(_mp_on_name_ed)
	_mp_host_name_ed = LineEdit.new(); _mp_host_name_ed.placeholder_text = "Your Racer Name"; _mp_host_name_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_host_name_ed.custom_minimum_size = Vector2(180.0, 30.0); _style_edit(_mp_host_name_ed)
	oh_host.add_child(_mp_host_name_ed)
	var oh1 := HBoxContainer.new(); oh1.add_theme_constant_override("separation", 8); ov1.add_child(oh1)
	_mp_on_track_btn = Button.new(); _mp_on_track_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_on_track_btn.custom_minimum_size = Vector2(0.0, 30.0)
	_style_btn(_mp_on_track_btn, _sb_btn, _sb_btn_h, 10, HORIZONTAL_ALIGNMENT_LEFT)
	_mp_on_track_btn.pressed.connect(func():
		_sel_map_idx = posmod(_sel_map_idx + 1, TRACK_DATA.size())
		_refresh_all_labels()
		_emit_mp_settings_if_host()
	)
	oh1.add_child(_mp_on_track_btn)
	_mp_on_weather_btn = Button.new(); _mp_on_weather_btn.custom_minimum_size = Vector2(138.0, 30.0)
	_style_btn(_mp_on_weather_btn, _sb_btn, _sb_btn_h, 10)
	_mp_on_weather_btn.pressed.connect(func(): _cycle_mp_weather())
	oh1.add_child(_mp_on_weather_btn)

	var oh1b := HBoxContainer.new(); oh1b.add_theme_constant_override("separation", 8); ov1.add_child(oh1b)
	_mp_on_aifill_btn = Button.new(); _mp_on_aifill_btn.text = "PVP ONLY • NO AI"; _mp_on_aifill_btn.disabled = true; _mp_on_aifill_btn.visible = false
	_mp_on_maxp_btn = Button.new(); _mp_on_maxp_btn.text = "Max: 12 Riders"; _mp_on_maxp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_on_maxp_btn.custom_minimum_size = Vector2(0.0, 30.0)
	_style_btn(_mp_on_maxp_btn, _sb_btn, _sb_btn_h, 10)
	_mp_on_maxp_btn.pressed.connect(func(): _cycle_mp_max_players())
	oh1b.add_child(_mp_on_maxp_btn)
	var b_loadout := Button.new(); b_loadout.text = "⚙  MY BIKE & RIDER (3D)"; b_loadout.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b_loadout.custom_minimum_size = Vector2(0.0, 30.0)
	_style_btn(b_loadout, _sb_btn, _sb_btn_h, 10)
	b_loadout.pressed.connect(func():
		_mp_garage_return = true
		_solo_wizard_active = false
		set_view("bike")
	)
	oh1b.add_child(b_loadout)

	var ocode_row := HBoxContainer.new(); ocode_row.add_theme_constant_override("separation", 8); ov1.add_child(ocode_row)
	_mp_on_code_lbl = _lbl("ROOM CODE:  ----  (Create room to share!)", 12, COL_VOLT)
	_mp_on_code_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ocode_row.add_child(_mp_on_code_lbl)
	_mp_on_copy_btn = Button.new(); _mp_on_copy_btn.text = "📋 COPY CODE"; _mp_on_copy_btn.disabled = true
	_mp_on_copy_btn.custom_minimum_size = Vector2(114.0, 26.0)
	_style_btn(_mp_on_copy_btn, _sb_btn_act, _sb_primary_h, 9)
	_mp_on_copy_btn.pressed.connect(func():
		if not _mp_room_code_live.is_empty():
			DisplayServer.clipboard_set(_mp_room_code_live)
			_mp_on_copy_btn.text = "✓ COPIED!"
			_mp_copy_reset_t = 1.8
			emit_signal("ui_sound_requested", "click")
	)
	ocode_row.add_child(_mp_on_copy_btn)

	var ob_sp := Control.new(); ob_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; ov1.add_child(ob_sp)
	var ob1 := HBoxContainer.new(); ob1.add_theme_constant_override("separation", 8); ov1.add_child(ob1)
	_mp_on_create_btn = Button.new(); _mp_on_create_btn.text = "◈  CREATE ONLINE LOBBY"
	_mp_on_create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_on_create_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_style_btn(_mp_on_create_btn, _sb_primary, _sb_primary_h, 12, HORIZONTAL_ALIGNMENT_CENTER, true)
	_mp_on_create_btn.pressed.connect(func():
		var hnm: String = _mp_host_name_ed.text.strip_edges() if _mp_host_name_ed != null else ""
		if hnm.is_empty():
			hnm = _saved_player_name.strip_edges()
		if hnm.length() < 2 or _is_character_name(hnm):
			_open_name_registration_modal("host_online", "HOST", "", 0)
			return
		_saved_player_name = hnm
		emit_signal("graphics_setting_changed", "player_name", hnm)
		emit_signal("multiplayer_create_online_requested", _mp_on_name_ed.text, _sel_map_idx, _sel_weather_id, false, _mp_max_players, hnm)
	)
	ob1.add_child(_mp_on_create_btn)
	_focus_mp_btn = _mp_on_create_btn
	_mp_on_start_btn = Button.new(); _mp_on_start_btn.text = "▶  START RACE"; _mp_on_start_btn.disabled = true; _mp_on_start_btn.visible = false
	_mp_on_start_btn.pressed.connect(func(): emit_signal("multiplayer_start_requested", _sel_map_idx, _sel_weather_id, false))
	ob1.add_child(_mp_on_start_btn)

	var oc2 := PanelContainer.new(); oc2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	oc2.add_theme_stylebox_override("panel", _sb_card); _mp_online_panel.add_child(oc2)
	var ov2 := VBoxContainer.new(); ov2.add_theme_constant_override("separation", 8); oc2.add_child(ov2)
	ov2.add_child(_lbl("2.  JOIN BY ROOM CODE  OR  PUBLIC LOBBIES", 12, COL_VOLT))
	var oh2 := HBoxContainer.new(); oh2.add_theme_constant_override("separation", 6); ov2.add_child(oh2)
	_mp_on_join_code_ed = LineEdit.new(); _mp_on_join_code_ed.placeholder_text = "Room Code (DH-XXXX)"
	_mp_on_join_code_ed.custom_minimum_size = Vector2(168.0, 32.0); _style_edit(_mp_on_join_code_ed)
	oh2.add_child(_mp_on_join_code_ed)
	_mp_on_join_name_ed = LineEdit.new(); _mp_on_join_name_ed.placeholder_text = "Your Racer Name"
	_mp_on_join_name_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_on_join_name_ed.custom_minimum_size = Vector2(0.0, 32.0); _style_edit(_mp_on_join_name_ed)
	oh2.add_child(_mp_on_join_name_ed)
	_mp_on_join_btn = Button.new(); _mp_on_join_btn.text = "JOIN"; _mp_on_join_btn.custom_minimum_size = Vector2(82.0, 32.0)
	_style_btn(_mp_on_join_btn, _sb_primary, _sb_primary_h, 11, HORIZONTAL_ALIGNMENT_CENTER, true)
	_mp_on_join_btn.pressed.connect(func():
		var norm_c: String = MultiplayerManager.normalize_room_code(_mp_on_join_code_ed.text)
		if norm_c.length() < 6:
			if _mp_status_lbl != null:
				_mp_status_lbl.text = "Enter a valid Room Code (e.g. DH-4K9P) first."
				_mp_status_lbl.add_theme_color_override("font_color", COL_ORANGE)
			return
		var typed_nm: String = _mp_on_join_name_ed.text.strip_edges()
		if typed_nm.is_empty():
			typed_nm = _saved_player_name.strip_edges()
		if typed_nm.length() >= 2 and not _is_character_name(typed_nm) and typed_nm != "Pro Rider":
			_saved_player_name = typed_nm.left(18)
			if _mp_host_name_ed != null: _mp_host_name_ed.text = _saved_player_name
			emit_signal("graphics_setting_changed", "player_name", _saved_player_name)
			emit_signal("multiplayer_join_online_requested", norm_c, _saved_player_name)
			return
		_open_name_registration_modal("online", norm_c, "", 0)
	)
	oh2.add_child(_mp_on_join_btn)
	_mp_on_leave_btn = Button.new(); _mp_on_leave_btn.text = "LEAVE"; _mp_on_leave_btn.disabled = true; _mp_on_leave_btn.visible = false
	_mp_on_leave_btn.pressed.connect(func(): emit_signal("multiplayer_leave_requested"))
	oh2.add_child(_mp_on_leave_btn)

	var ph_b := HBoxContainer.new(); ov2.add_child(ph_b)
	ph_b.add_child(_lbl("LIVE PUBLIC LOBBIES (ACTIVE ROOMS)", 10, COL_MUTED))
	var psp := Control.new(); psp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ph_b.add_child(psp)
	var b_ref := Button.new(); b_ref.text = "↻  REFRESH"; b_ref.custom_minimum_size = Vector2(96.0, 26.0)
	_style_btn(b_ref, _sb_btn, _sb_btn_h, 10)
	b_ref.pressed.connect(func(): emit_signal("multiplayer_refresh_lobbies_requested"))
	ph_b.add_child(b_ref)
	var pscr := ScrollContainer.new(); pscr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pscr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; ov2.add_child(pscr)
	_mp_pub_list_box = VBoxContainer.new(); _mp_pub_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_pub_list_box.add_theme_constant_override("separation", 6); pscr.add_child(_mp_pub_list_box)
	_mp_pub_list_box.add_child(_lbl("Click REFRESH to browse live worldwide rooms.", 10, COL_MUTED))

	# LAN PANEL (Hidden unless user switches tab)
	_mp_lan_panel = HBoxContainer.new()
	_mp_lan_panel.visible = false
	_mp_lan_panel.anchor_left = 0.0; _mp_lan_panel.anchor_right = 1.0
	_mp_lan_panel.anchor_top = 0.19; _mp_lan_panel.anchor_bottom = 0.78
	_mp_lan_panel.offset_left = 24.0; _mp_lan_panel.offset_right = -24.0
	(_mp_lan_panel as HBoxContainer).add_theme_constant_override("separation", 14)
	_view_mp.add_child(_mp_lan_panel)

	var c1 := PanelContainer.new(); c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL; c1.add_theme_stylebox_override("panel", _sb_card); _mp_lan_panel.add_child(c1)
	var v1 := VBoxContainer.new(); v1.add_theme_constant_override("separation", 8); c1.add_child(v1)
	v1.add_child(_lbl("1.  CREATE LAN LOBBY  (UDP HOST • ZERO AI)", 12, COL_CYAN))
	_mp_lobby_name_ed = LineEdit.new(); _mp_lobby_name_ed.text = "Downhill LAN Room"; _mp_lobby_name_ed.custom_minimum_size = Vector2(0.0, 30.0); _style_edit(_mp_lobby_name_ed); v1.add_child(_mp_lobby_name_ed)
	var r_pt := HBoxContainer.new(); r_pt.add_theme_constant_override("separation", 8); v1.add_child(r_pt)
	_mp_host_port_ed = LineEdit.new(); _mp_host_port_ed.text = "7777"; _mp_host_port_ed.custom_minimum_size = Vector2(96.0, 30.0); _style_edit(_mp_host_port_ed); r_pt.add_child(_mp_host_port_ed)
	_mp_aifill_btn = Button.new(); _mp_aifill_btn.text = "PVP ONLY"; _mp_aifill_btn.disabled = true; _mp_aifill_btn.visible = false
	_mp_lan_maxp_btn = Button.new(); _mp_lan_maxp_btn.text = "Max: 12 Riders"; _mp_lan_maxp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_lan_maxp_btn.custom_minimum_size = Vector2(0.0, 30.0); _style_btn(_mp_lan_maxp_btn, _sb_btn, _sb_btn_h, 10)
	_mp_lan_maxp_btn.pressed.connect(func(): _cycle_mp_max_players())
	r_pt.add_child(_mp_lan_maxp_btn)
	var r_tw := HBoxContainer.new(); r_tw.add_theme_constant_override("separation", 8); v1.add_child(r_tw)
	_mp_track_btn = Button.new(); _mp_track_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_track_btn.custom_minimum_size = Vector2(0.0, 30.0); _style_btn(_mp_track_btn, _sb_btn, _sb_btn_h, 10, HORIZONTAL_ALIGNMENT_LEFT)
	_mp_track_btn.pressed.connect(func(): _sel_map_idx = posmod(_sel_map_idx + 1, TRACK_DATA.size()); _refresh_all_labels(); _emit_mp_settings_if_host())
	r_tw.add_child(_mp_track_btn)
	_mp_lan_weather_btn = Button.new(); _mp_lan_weather_btn.custom_minimum_size = Vector2(130.0, 30.0); _style_btn(_mp_lan_weather_btn, _sb_btn, _sb_btn_h, 10)
	_mp_lan_weather_btn.pressed.connect(func(): _cycle_mp_weather())
	r_tw.add_child(_mp_lan_weather_btn)
	_mp_lan_ip_lbl = _lbl("LAN IP: Ready", 11, COL_VOLT); v1.add_child(_mp_lan_ip_lbl)
	var lan_sp := Control.new(); lan_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; v1.add_child(lan_sp)
	var h_act1 := HBoxContainer.new(); h_act1.add_theme_constant_override("separation", 8); v1.add_child(h_act1)
	_mp_create_btn = Button.new(); _mp_create_btn.text = "CREATE LAN LOBBY"; _mp_create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_create_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_style_btn(_mp_create_btn, _sb_primary, _sb_primary_h, 12, HORIZONTAL_ALIGNMENT_CENTER, true)
	_mp_create_btn.pressed.connect(func():
		var pt_i: int = int(_mp_host_port_ed.text.to_int()) if _mp_host_port_ed.text.is_valid_int() else 7777
		var hnm_l: String = _saved_player_name.strip_edges()
		if hnm_l.length() < 2 or _is_character_name(hnm_l):
			_open_name_registration_modal("host_lan", "LAN HOST", "", pt_i)
			return
		emit_signal("multiplayer_create_requested", _mp_lobby_name_ed.text, pt_i, _sel_map_idx, _sel_weather_id, false, _mp_max_players)
	)
	h_act1.add_child(_mp_create_btn)
	_mp_start_btn = Button.new(); _mp_start_btn.text = "▶ START"; _mp_start_btn.disabled = true; _mp_start_btn.visible = false
	_mp_start_btn.pressed.connect(func(): emit_signal("multiplayer_start_requested", _sel_map_idx, _sel_weather_id, false))
	h_act1.add_child(_mp_start_btn)

	var c2 := PanelContainer.new(); c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; c2.add_theme_stylebox_override("panel", _sb_card); _mp_lan_panel.add_child(c2)
	var v2 := VBoxContainer.new(); v2.add_theme_constant_override("separation", 8); c2.add_child(v2)
	v2.add_child(_lbl("2.  JOIN LAN BY IP & PORT", 12, COL_VOLT))
	_mp_join_ip_ed = LineEdit.new(); _mp_join_ip_ed.text = "127.0.0.1"; _mp_join_ip_ed.custom_minimum_size = Vector2(0.0, 32.0); _style_edit(_mp_join_ip_ed); v2.add_child(_mp_join_ip_ed)
	_mp_join_port_ed = LineEdit.new(); _mp_join_port_ed.text = "7777"; _mp_join_port_ed.custom_minimum_size = Vector2(0.0, 32.0); _style_edit(_mp_join_port_ed); v2.add_child(_mp_join_port_ed)
	_mp_join_name_ed = LineEdit.new(); _mp_join_name_ed.placeholder_text = "Your Racer Name"; _mp_join_name_ed.custom_minimum_size = Vector2(0.0, 32.0); _style_edit(_mp_join_name_ed); v2.add_child(_mp_join_name_ed)
	var lan_sp2 := Control.new(); lan_sp2.size_flags_vertical = Control.SIZE_EXPAND_FILL; v2.add_child(lan_sp2)
	var h_act2 := HBoxContainer.new(); h_act2.add_theme_constant_override("separation", 8); v2.add_child(h_act2)
	_mp_join_btn = Button.new(); _mp_join_btn.text = "JOIN LAN"; _mp_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_join_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_style_btn(_mp_join_btn, _sb_btn_act, _sb_primary_h, 12)
	_mp_join_btn.pressed.connect(func():
		var pt_j: int = int(_mp_join_port_ed.text.to_int()) if _mp_join_port_ed.text.is_valid_int() else 7777
		var jnm: String = _mp_join_name_ed.text.strip_edges()
		if jnm.is_empty(): jnm = _saved_player_name.strip_edges()
		if jnm.length() >= 2 and not _is_character_name(jnm):
			_saved_player_name = jnm.left(18)
			emit_signal("graphics_setting_changed", "player_name", _saved_player_name)
			emit_signal("multiplayer_join_requested", _mp_join_ip_ed.text.strip_edges(), pt_j, _saved_player_name)
			return
		_open_name_registration_modal("lan", "", _mp_join_ip_ed.text.strip_edges(), pt_j)
	)
	h_act2.add_child(_mp_join_btn)
	_mp_leave_btn = Button.new(); _mp_leave_btn.text = "LEAVE"; _mp_leave_btn.disabled = true; _mp_leave_btn.visible = false
	_mp_leave_btn.pressed.connect(func(): emit_signal("multiplayer_leave_requested"))
	h_act2.add_child(_mp_leave_btn)

	# Bottom Status Bar (Stage 1) -> Expands cleanly into Full-Screen Active Room Staging View (Stage 2)!
	_mp_roster_card = PanelContainer.new()
	_mp_roster_card.anchor_left = 0.0; _mp_roster_card.anchor_right = 1.0
	_mp_roster_card.anchor_top = 0.80; _mp_roster_card.anchor_bottom = 0.95
	_mp_roster_card.offset_left = 24.0; _mp_roster_card.offset_right = -24.0
	_mp_roster_card.add_theme_stylebox_override("panel", _sb_card)
	_view_mp.add_child(_mp_roster_card)
	var rv := VBoxContainer.new(); rv.add_theme_constant_override("separation", 8); _mp_roster_card.add_child(rv)
	var rh := HBoxContainer.new(); rh.add_theme_constant_override("separation", 10)
	_mp_stage_code_lbl = _lbl("MULTIPLAYER STATUS  •  HUMAN VS HUMAN (UP TO 12 RACERS)", 13, COL_VOLT)
	rh.add_child(_mp_stage_code_lbl)
	_mp_stage_copy_btn = Button.new(); _mp_stage_copy_btn.text = "📋 COPY CODE"; _mp_stage_copy_btn.visible = false; _mp_stage_copy_btn.custom_minimum_size = Vector2(124.0, 28.0)
	_style_btn(_mp_stage_copy_btn, _sb_btn_act, _sb_primary_h, 10)
	_mp_stage_copy_btn.pressed.connect(func():
		if not _mp_room_code_live.is_empty():
			DisplayServer.clipboard_set(_mp_room_code_live)
			_mp_stage_copy_btn.text = "✓ COPIED!"
			_mp_copy_reset_t = 1.8
			emit_signal("ui_sound_requested", "click")
	)
	rh.add_child(_mp_stage_copy_btn)
	var rsp := Control.new(); rsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; rh.add_child(rsp)
	_mp_status_lbl = _lbl("24/7 Worldwide Online Multiplayer Ready!", 11, COL_CYAN)
	rh.add_child(_mp_status_lbl)
	rv.add_child(rh)

	var mp_prev_row := HBoxContainer.new(); mp_prev_row.add_theme_constant_override("separation", 12); rv.add_child(mp_prev_row)
	_mp_track_preview_tex = TextureRect.new()
	_mp_track_preview_tex.custom_minimum_size = Vector2(176.0, 84.0)
	_mp_track_preview_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mp_track_preview_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mp_prev_row.add_child(_mp_track_preview_tex)
	var mp_info_col := VBoxContainer.new(); mp_info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; mp_info_col.add_theme_constant_override("separation", 6); mp_prev_row.add_child(mp_info_col)
	_mp_room_summary_lbl = _lbl("Create an Online Room or enter a friend's Room Code above — Pure PvP (Zero AI)!", 11, COL_MUTED)
	mp_info_col.add_child(_mp_room_summary_lbl)

	# Host-only live room controls (only shown in Stage 2 for Host!)
	_mp_stage_host_row = HBoxContainer.new(); (_mp_stage_host_row as HBoxContainer).add_theme_constant_override("separation", 8); _mp_stage_host_row.visible = false
	mp_info_col.add_child(_mp_stage_host_row)
	_mp_stage_track_btn = Button.new(); _mp_stage_track_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_stage_track_btn.custom_minimum_size = Vector2(0.0, 28.0)
	_style_btn(_mp_stage_track_btn, _sb_btn, _sb_btn_h, 10, HORIZONTAL_ALIGNMENT_LEFT)
	_mp_stage_track_btn.pressed.connect(func(): _sel_map_idx = posmod(_sel_map_idx + 1, TRACK_DATA.size()); _refresh_all_labels(); _emit_mp_settings_if_host())
	_mp_stage_host_row.add_child(_mp_stage_track_btn)
	_mp_stage_wx_btn = Button.new(); _mp_stage_wx_btn.custom_minimum_size = Vector2(138.0, 28.0); _style_btn(_mp_stage_wx_btn, _sb_btn, _sb_btn_h, 10)
	_mp_stage_wx_btn.pressed.connect(func(): _cycle_mp_weather())
	_mp_stage_host_row.add_child(_mp_stage_wx_btn)
	_mp_stage_maxp_btn = Button.new(); _mp_stage_maxp_btn.custom_minimum_size = Vector2(120.0, 28.0); _style_btn(_mp_stage_maxp_btn, _sb_btn, _sb_btn_h, 10)
	_mp_stage_maxp_btn.pressed.connect(func(): _cycle_mp_max_players())
	_mp_stage_host_row.add_child(_mp_stage_maxp_btn)

	# All-player Rider & Bike switcher row
	var my_pick_row := HBoxContainer.new(); my_pick_row.add_theme_constant_override("separation", 8); mp_info_col.add_child(my_pick_row)
	_mp_my_rider_btn = Button.new(); _mp_my_rider_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_my_rider_btn.custom_minimum_size = Vector2(0.0, 28.0)
	_style_btn(_mp_my_rider_btn, _sb_btn, _sb_btn_h, 10, HORIZONTAL_ALIGNMENT_LEFT)
	_mp_my_rider_btn.pressed.connect(func():
		_sel_char_idx = posmod(_sel_char_idx + 1, CHAR_DATA.size())
		_refresh_all_labels()
		emit_signal("character_preview_requested", _sel_char_idx)
	)
	my_pick_row.add_child(_mp_my_rider_btn)
	_mp_my_bike_btn = Button.new(); _mp_my_bike_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_my_bike_btn.custom_minimum_size = Vector2(0.0, 28.0)
	_style_btn(_mp_my_bike_btn, _sb_btn, _sb_btn_h, 10, HORIZONTAL_ALIGNMENT_LEFT)
	_mp_my_bike_btn.pressed.connect(func():
		_sel_bike_idx = posmod(_sel_bike_idx + 1, BIKE_DATA.size())
		_refresh_all_labels()
		emit_signal("bike_preview_requested", _sel_bike_idx)
	)
	my_pick_row.add_child(_mp_my_bike_btn)
	_mp_stage_garage_btn = Button.new(); _mp_stage_garage_btn.text = "⚙ 3D GARAGE"; _mp_stage_garage_btn.custom_minimum_size = Vector2(118.0, 28.0)
	_style_btn(_mp_stage_garage_btn, _sb_btn_act, _sb_btn_h, 10)
	_mp_stage_garage_btn.pressed.connect(func():
		_mp_garage_return = true
		_solo_wizard_active = false
		set_view("bike")
	)
	my_pick_row.add_child(_mp_stage_garage_btn)

	var rscr := ScrollContainer.new(); rscr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rscr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; rv.add_child(rscr)
	_mp_roster_box = VBoxContainer.new(); _mp_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_roster_box.add_theme_constant_override("separation", 5); rscr.add_child(_mp_roster_box)
	_mp_roster_box.add_child(_lbl("Waiting to host or join a room...", 10, COL_MUTED))

	# Stage 2 Bottom Action Bar (START RACE / WAITING FOR HOST + LEAVE)
	var st_foot := HBoxContainer.new(); st_foot.add_theme_constant_override("separation", 10); rv.add_child(st_foot)
	_mp_stage_wait_lbl = _lbl("Waiting for Host to start the race...", 12, COL_CYAN); _mp_stage_wait_lbl.visible = false; _mp_stage_wait_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_foot.add_child(_mp_stage_wait_lbl)
	_mp_stage_start_btn = Button.new(); _mp_stage_start_btn.text = "▶   START MULTIPLAYER RACE"; _mp_stage_start_btn.visible = false; _mp_stage_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _mp_stage_start_btn.custom_minimum_size = Vector2(0.0, 40.0)
	_style_btn(_mp_stage_start_btn, _sb_primary, _sb_primary_h, 13, HORIZONTAL_ALIGNMENT_CENTER, true)
	_mp_stage_start_btn.pressed.connect(func(): emit_signal("multiplayer_start_requested", _sel_map_idx, _sel_weather_id, false))
	st_foot.add_child(_mp_stage_start_btn)
	_mp_stage_leave_btn = Button.new(); _mp_stage_leave_btn.text = "LEAVE ROOM"; _mp_stage_leave_btn.visible = false; _mp_stage_leave_btn.custom_minimum_size = Vector2(150.0, 40.0)
	_style_btn(_mp_stage_leave_btn, _sb_btn, _sb_btn_h, 11)
	_mp_stage_leave_btn.pressed.connect(func(): emit_signal("multiplayer_leave_requested"))
	st_foot.add_child(_mp_stage_leave_btn)

	# Dedicated Name Registration Modal (pops up when joining ANY lobby by code / public room / LAN!)
	_mp_name_modal = Control.new()
	_mp_name_modal.name = "NameRegisterModal"
	_mp_name_modal.visible = false
	_mp_name_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mp_name_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_view_mp.add_child(_mp_name_modal)
	var m_dim := ColorRect.new(); m_dim.set_anchors_preset(Control.PRESET_FULL_RECT); m_dim.color = Color(0.02, 0.03, 0.05, 0.78)
	_mp_name_modal.add_child(m_dim)
	var m_card := PanelContainer.new()
	m_card.anchor_left = 0.5; m_card.anchor_right = 0.5; m_card.anchor_top = 0.5; m_card.anchor_bottom = 0.5
	m_card.offset_left = -220.0; m_card.offset_right = 220.0; m_card.offset_top = -108.0; m_card.offset_bottom = 108.0
	m_card.add_theme_stylebox_override("panel", _sb_card)
	_mp_name_modal.add_child(m_card)
	var mv := VBoxContainer.new(); mv.add_theme_constant_override("separation", 10); m_card.add_child(mv)
	_mp_reg_title_lbl = _lbl("REGISTER YOUR RACER NAME", 15, COL_VOLT); _mp_reg_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(_mp_reg_title_lbl)
	_mp_reg_sub_lbl = _lbl("Joining Lobby Code: DH-XXXX", 11, COL_CYAN); _mp_reg_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(_mp_reg_sub_lbl)
	mv.add_child(_lbl("Your registered name will appear on the live race leaderboard & standings.", 9, COL_MUTED))
	_mp_reg_name_ed = LineEdit.new()
	_mp_reg_name_ed.placeholder_text = "Type your racer name (2–18 chars)..."
	_mp_reg_name_ed.max_length = 18
	_mp_reg_name_ed.custom_minimum_size = Vector2(0.0, 34.0)
	_style_edit(_mp_reg_name_ed)
	_mp_reg_name_ed.text_submitted.connect(func(_t: String): _confirm_name_registration_and_join())
	mv.add_child(_mp_reg_name_ed)
	_mp_reg_err_lbl = _lbl("", 9, COL_ORANGE); _mp_reg_err_lbl.visible = false
	mv.add_child(_mp_reg_err_lbl)
	var mh_btns := HBoxContainer.new(); mh_btns.add_theme_constant_override("separation", 10); mv.add_child(mh_btns)
	var b_cancel := Button.new(); b_cancel.text = "CANCEL"; b_cancel.custom_minimum_size = Vector2(110.0, 32.0)
	_style_btn(b_cancel, _sb_btn, _sb_btn_h, 11)
	b_cancel.pressed.connect(func(): _mp_name_modal.visible = false)
	mh_btns.add_child(b_cancel)
	var b_ok := Button.new(); b_ok.text = "CONFIRM & JOIN"; b_ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b_ok.custom_minimum_size = Vector2(0.0, 32.0)
	_style_btn(b_ok, _sb_primary, _sb_primary_h, 11, HORIZONTAL_ALIGNMENT_CENTER, true)
	b_ok.pressed.connect(func(): _confirm_name_registration_and_join())
	mh_btns.add_child(b_ok)

func _is_character_name(nm: String) -> bool:
	var low: String = nm.strip_edges().to_lower()
	for cd in CHAR_DATA:
		if String((cd as Dictionary).get("name", "")).to_lower() == low:
			return true
	return false

func _open_name_registration_modal(mode: String, room_code: String, host_ip: String, port: int) -> void:
	_mp_pending_join_mode = mode
	_mp_pending_join_code = room_code
	_mp_pending_join_ip = host_ip
	_mp_pending_join_port = port
	if _mp_reg_sub_lbl != null:
		if mode == "host_online":
			_mp_reg_sub_lbl.text = "Register your name to Host Online Lobby"
		elif mode == "host_lan":
			_mp_reg_sub_lbl.text = "Register your name to Host LAN Lobby"
		else:
			_mp_reg_sub_lbl.text = ("Joining Lobby Code: %s" % room_code) if mode == "online" else ("Joining LAN Host: %s:%d" % [host_ip, port])
	if _mp_reg_name_ed != null:
		_mp_reg_name_ed.text = _saved_player_name
	if _mp_reg_err_lbl != null:
		_mp_reg_err_lbl.visible = false
	if _mp_name_modal != null:
		_mp_name_modal.visible = true
	if _mp_reg_name_ed != null:
		_mp_reg_name_ed.call_deferred("grab_focus")

func _confirm_name_registration_and_join() -> void:
	var clean_nm: String = _mp_reg_name_ed.text.strip_edges() if _mp_reg_name_ed != null else ""
	if clean_nm.length() < 2:
		if _mp_reg_err_lbl != null:
			_mp_reg_err_lbl.text = "Please enter at least 2 characters for your racer name."
			_mp_reg_err_lbl.visible = true
		return
	if clean_nm.length() > 18:
		clean_nm = clean_nm.substr(0, 18)
	_saved_player_name = clean_nm
	if _mp_on_join_name_ed != null: _mp_on_join_name_ed.text = clean_nm
	if _mp_join_name_ed != null: _mp_join_name_ed.text = clean_nm
	if _mp_host_name_ed != null: _mp_host_name_ed.text = clean_nm
	emit_signal("graphics_setting_changed", "player_name", clean_nm)
	if _mp_name_modal != null:
		_mp_name_modal.visible = false
	if _mp_pending_join_mode == "online":
		emit_signal("multiplayer_join_online_requested", _mp_pending_join_code, clean_nm)
	elif _mp_pending_join_mode == "host_online":
		emit_signal("multiplayer_create_online_requested", _mp_on_name_ed.text, _sel_map_idx, _sel_weather_id, _mp_ai_fill, _mp_max_players, clean_nm)
	elif _mp_pending_join_mode == "host_lan":
		emit_signal("multiplayer_create_requested", _mp_lobby_name_ed.text, _mp_pending_join_port, _sel_map_idx, _sel_weather_id, _mp_ai_fill, _mp_max_players)
	else:
		emit_signal("multiplayer_join_requested", _mp_pending_join_ip, _mp_pending_join_port, clean_nm)

func _process(delta: float) -> void:
	if _mp_copy_reset_t > 0.0:
		_mp_copy_reset_t -= delta
		if _mp_copy_reset_t <= 0.0:
			if _mp_on_copy_btn != null:
				_mp_on_copy_btn.text = "📋 COPY CODE"
			if _mp_stage_copy_btn != null:
				_mp_stage_copy_btn.text = "📋 COPY CODE"

func _weather_label_for_id(wid: String) -> String:
	for i in range(WEATHER_IDS.size()):
		if WEATHER_IDS[i] == wid:
			return WEATHER_LABELS[i]
	return "Auto"

func _cycle_mp_weather() -> void:
	var cur_i: int = maxi(0, WEATHER_IDS.find(_sel_weather_id))
	_sel_weather_id = WEATHER_IDS[(cur_i + 1) % WEATHER_IDS.size()]
	_refresh_all_labels()
	_emit_mp_settings_if_host()

func _cycle_mp_max_players() -> void:
	var opts := [2, 4, 6, 8, 10, 12]
	var cur_i: int = opts.find(_mp_max_players)
	_mp_max_players = opts[(cur_i + 1) % opts.size()] if cur_i >= 0 else 12
	_refresh_all_labels()
	_emit_mp_settings_if_host()

func _emit_mp_settings_if_host() -> void:
	if _mp_lobby_active and _mp_is_host:
		var nm: String = _mp_on_name_ed.text if _mp_online_mode else _mp_lobby_name_ed.text
		emit_signal("multiplayer_settings_changed", _sel_map_idx, _sel_weather_id, _mp_ai_fill, _mp_max_players, nm)

func _set_mp_mode(online: bool) -> void:
	_mp_online_mode = online
	_mp_online_panel.visible = online
	_mp_lan_panel.visible = not online
	_mp_mode_online_btn.add_theme_stylebox_override("normal", _sb_primary if online else _sb_btn)
	_mp_mode_online_btn.add_theme_color_override("font_color", COL_DARK if online else COL_WHITE)
	_mp_mode_lan_btn.add_theme_stylebox_override("normal", _sb_primary if not online else _sb_btn)
	_mp_mode_lan_btn.add_theme_color_override("font_color", COL_DARK if not online else COL_WHITE)

func update_public_lobbies(lobbies: Array) -> void:
	if _mp_pub_list_box == null:
		return
	for ch in _mp_pub_list_box.get_children():
		ch.queue_free()
	if lobbies.is_empty():
		_mp_pub_list_box.add_child(_lbl("No waiting public rooms right now — create one on the left!", 9, COL_MUTED))
		return
	for lv in lobbies:
		var ld: Dictionary = lv as Dictionary
		var code_s: String = String(ld.get("code", ""))
		var nm_s: String = String(ld.get("lobby_name", "Room"))
		var mi: int = clampi(int(ld.get("map_idx", 0)), 0, TRACK_DATA.size() - 1)
		var wx_s: String = _weather_label_for_id(String(ld.get("weather_id", "auto")))
		var b := Button.new()
		b.text = "%s  •  %s  •  %s  •  %s  (%d/%d)" % [code_s, nm_s, String(TRACK_DATA[mi]["country"]), wx_s, int(ld.get("player_count", 1)), int(ld.get("max_players", 12))]
		b.custom_minimum_size = Vector2(0.0, 26.0)
		_style_btn(b, _sb_btn, _sb_btn_h, 9, HORIZONTAL_ALIGNMENT_LEFT)
		b.pressed.connect(func():
			_mp_on_join_code_ed.text = code_s
			_open_name_registration_modal("online", code_s, "", 0)
		)
		_mp_pub_list_box.add_child(b)

func update_multiplayer_lobby(players: Dictionary, host_info: Dictionary, status_msg: String = "", is_err: bool = false) -> void:
	_mp_lobby_active = bool(host_info.get("is_active", false))
	_mp_is_host = bool(host_info.get("is_host", false))
	var rc: String = String(host_info.get("room_code", ""))
	_mp_room_code_live = rc
	var is_guest: bool = _mp_lobby_active and not _mp_is_host
	_mp_ai_fill = false
	if is_guest:
		_sel_map_idx = clampi(int(host_info.get("map_idx", _sel_map_idx)), 0, TRACK_DATA.size() - 1)
		_sel_weather_id = String(host_info.get("weather_id", _sel_weather_id))
		_mp_max_players = clampi(int(host_info.get("max_players", _mp_max_players)), 2, 12)
		_refresh_all_labels()

	# Clean 2-Stage Transition: Hide Create/Join clutter while inside an Active Room so roster & controls have full breathing room!
	if _mp_mode_bar != null:
		_mp_mode_bar.visible = not _mp_lobby_active
	if _mp_online_panel != null:
		_mp_online_panel.visible = (not _mp_lobby_active) and _mp_online_mode
	if _mp_lan_panel != null:
		_mp_lan_panel.visible = (not _mp_lobby_active) and (not _mp_online_mode)
	if _mp_roster_card != null:
		_mp_roster_card.anchor_top = 0.13 if _mp_lobby_active else 0.80
		_mp_roster_card.anchor_bottom = 0.96 if _mp_lobby_active else 0.95
	if _mp_stage_code_lbl != null:
		if _mp_lobby_active:
			var tr_tag: String = ("ONLINE ROOM  %s" % rc) if not rc.is_empty() else ("LAN ROOM  %s:%d" % [String(host_info.get("lan_ip", "127.0.0.1")), int(host_info.get("port", 7777))])
			_mp_stage_code_lbl.text = "%s   •   %d / %d RIDERS   •   PURE PVP" % [tr_tag, int(host_info.get("player_count", maxi(1, players.size()))), int(host_info.get("max_players", 12))]
			_mp_stage_code_lbl.add_theme_color_override("font_color", COL_VOLT)
		else:
			_mp_stage_code_lbl.text = "MULTIPLAYER STATUS  •  HUMAN VS HUMAN (UP TO 12 RACERS)"
			_mp_stage_code_lbl.add_theme_color_override("font_color", COL_CYAN)
	if _mp_stage_copy_btn != null:
		_mp_stage_copy_btn.visible = _mp_lobby_active and not rc.is_empty()
		if _mp_copy_reset_t <= 0.0:
			_mp_stage_copy_btn.text = "📋 COPY CODE"
	if _mp_stage_host_row != null:
		_mp_stage_host_row.visible = _mp_lobby_active and _mp_is_host
	if _mp_stage_start_btn != null:
		_mp_stage_start_btn.visible = _mp_lobby_active and _mp_is_host
		_mp_stage_start_btn.disabled = not (_mp_lobby_active and _mp_is_host)
	if _mp_stage_wait_lbl != null:
		_mp_stage_wait_lbl.visible = _mp_lobby_active and not _mp_is_host
	if _mp_stage_leave_btn != null:
		_mp_stage_leave_btn.visible = _mp_lobby_active
		_mp_stage_leave_btn.text = "END LOBBY" if (_mp_lobby_active and _mp_is_host) else "LEAVE ROOM"
	if _mp_track_preview_tex != null:
		_mp_track_preview_tex.visible = _mp_lobby_active
		var pv_i: int = clampi(int(host_info.get("map_idx", _sel_map_idx)), 0, TRACK_DATA.size() - 1)
		_mp_track_preview_tex.texture = _load_preview_tex(String(TRACK_DATA[pv_i]["shot"]))
	if _mp_my_rider_btn != null:
		_mp_my_rider_btn.get_parent().visible = _mp_lobby_active
	if _mp_roster_box != null and _mp_roster_box.get_parent() != null:
		_mp_roster_box.get_parent().visible = _mp_lobby_active
	if _mp_lan_ip_lbl != null:
		_mp_lan_ip_lbl.text = "LIVE LAN IP: %s:%d" % [String(host_info.get("lan_ip", "127.0.0.1")), int(host_info.get("port", 7777))]
	if _mp_room_summary_lbl != null:
		if _mp_lobby_active:
			var sm_i: int = clampi(int(host_info.get("map_idx", _sel_map_idx)), 0, TRACK_DATA.size() - 1)
			var sm_wx: String = _weather_label_for_id(String(host_info.get("weather_id", _sel_weather_id)))
			var my_rtt: int = int(host_info.get("host_rtt_ms", 0))
			var ping_s: String = ("   •   Host Ping: %d ms" % my_rtt) if my_rtt > 0 else ""
			_mp_room_summary_lbl.text = "%s   •   %s %s   •   Weather: %s   •   Zero AI%s" % [String(host_info.get("lobby_name", "Room")), String(TRACK_DATA[sm_i]["num"]), String(TRACK_DATA[sm_i]["name"]), sm_wx, ping_s]
			_mp_room_summary_lbl.add_theme_color_override("font_color", COL_CYAN)
		else:
			_mp_room_summary_lbl.text = "Create an Online Room or join a friend's Room Code above — Pure PvP (Zero AI)!"
			_mp_room_summary_lbl.add_theme_color_override("font_color", COL_MUTED)
	if not status_msg.is_empty() and _mp_status_lbl != null:
		_mp_status_lbl.text = status_msg
		_mp_status_lbl.add_theme_color_override("font_color", COL_RED if is_err else (COL_VOLT if _mp_lobby_active else COL_CYAN))
	if _mp_roster_box != null:
		for ch in _mp_roster_box.get_children():
			ch.queue_free()
		if players.is_empty():
			_mp_roster_box.add_child(_lbl("Connecting to room roster...", 11, COL_MUTED))
		else:
			var rtts_d: Dictionary = (host_info.get("peer_rtts", {}) as Dictionary) if host_info.get("peer_rtts", {}) is Dictionary else {}
			var slot_n: int = 1
			for pid in players.keys():
				var pd: Dictionary = players[pid] as Dictionary
				var ci: int = clampi(int(pd.get("char_idx", 0)), 0, CHAR_DATA.size() - 1)
				var bi: int = clampi(int(pd.get("bike_idx", 0)), 0, BIKE_DATA.size() - 1)
				var is_h: bool = bool(pd.get("is_host", false))
				var p_ms: int = int(rtts_d.get(str(pid), 0))
				var tag := " [HOST]" if is_h else ((" [READY • %d ms]" % p_ms) if p_ms > 0 else " [READY]")
				var row_col: Color = COL_VOLT if is_h else (COL_ORANGE if p_ms > 160 else (COL_CYAN if p_ms > 85 else COL_WHITE))
				_mp_roster_box.add_child(_lbl("%d.   %s%s    —    %s   •   %s" % [slot_n, String(pd.get("name", "Rider")), tag, String(CHAR_DATA[ci]["name"]), String(BIKE_DATA[bi]["name"])], 12, row_col))
				slot_n += 1

# ---------------------------------------------------------------------------
# 3. WORLD TOUR TRACK SELECT
# ---------------------------------------------------------------------------
func _build_track_view() -> void:
	_view_track = Control.new()
	_view_track.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_track.visible = false
	_root.add_child(_view_track)
	_add_keyart_backdrop(_view_track, 0.14)
	_add_sheet_header(_view_track, "WORLD TOUR MAP  //  SELECT TRACK")

	var lcard := PanelContainer.new()
	lcard.anchor_left = 0.0; lcard.anchor_right = 0.30
	lcard.anchor_top = 0.13; lcard.anchor_bottom = 0.72
	lcard.offset_left = 24.0; lcard.offset_right = -6.0
	lcard.add_theme_stylebox_override("panel", _sb_card)
	_view_track.add_child(lcard)
	var lv := VBoxContainer.new(); lv.add_theme_constant_override("separation", 5); lcard.add_child(lv)
	_trk_title = _lbl("01 // Condor Ridge Descent", 14, COL_WHITE); _trk_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; lv.add_child(_trk_title)
	_trk_region = _lbl("ARGENTINA // SOUTH AMERICA", 10, COL_CYAN); lv.add_child(_trk_region)
	_trk_preview_tex = TextureRect.new(); _trk_preview_tex.custom_minimum_size = Vector2(0.0, 112.0)
	_trk_preview_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _trk_preview_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; lv.add_child(_trk_preview_tex)
	_trk_stats = _lbl("", 11, COL_WHITE); lv.add_child(_trk_stats)
	_trk_diff = _lbl("", 11, COL_VOLT); lv.add_child(_trk_diff)
	_trk_terrain = _lbl("", 10, COL_MUTED); _trk_terrain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; lv.add_child(_trk_terrain)
	_trk_gold = _lbl("", 10, COL_CYAN); lv.add_child(_trk_gold)
	lv.add_child(_lbl("PRE-RACE WEATHER (AUTO OR CUSTOM • LOCKED IN RACE)", 9, COL_VOLT))
	var wg := GridContainer.new(); wg.columns = 4; wg.add_theme_constant_override("h_separation", 4); wg.add_theme_constant_override("v_separation", 4); lv.add_child(wg)
	_wx_btns.clear()
	for i in range(WEATHER_IDS.size()):
		var wb := Button.new(); wb.text = WEATHER_LABELS[i]; wb.custom_minimum_size = Vector2(0.0, 23.0); wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(wb, _sb_btn, _sb_btn_h, 9)
		var wid: String = WEATHER_IDS[i]
		wb.pressed.connect(func(): _sel_weather_id = wid; _refresh_all_labels(); emit_signal("weather_preview_requested", "clear" if wid == "auto" else wid, wid == "auto"))
		wg.add_child(wb); _wx_btns.append(wb)

	var map_card := PanelContainer.new()
	map_card.anchor_left = 0.30; map_card.anchor_right = 1.0
	map_card.anchor_top = 0.13; map_card.anchor_bottom = 0.72
	map_card.offset_left = 6.0; map_card.offset_right = -24.0
	map_card.add_theme_stylebox_override("panel", _make_sb(COL_DARK, COL_CYAN, 6, 1, 4, 4, 4, 4))
	_view_track.add_child(map_card)
	_world_map = WorldMapControl.new(); _world_map.tracks = TRACK_DATA
	_world_map.pin_clicked.connect(func(idx: int): _sel_map_idx = idx; _refresh_all_labels(); emit_signal("track_preview_requested", idx))
	map_card.add_child(_world_map)

	var strip := HBoxContainer.new()
	strip.anchor_left = 0.0; strip.anchor_right = 1.0
	strip.anchor_top = 0.74; strip.anchor_bottom = 0.89
	strip.offset_left = 24.0; strip.offset_right = -24.0; strip.add_theme_constant_override("separation", 8)
	_view_track.add_child(strip)
	_trk_btns.clear()
	for i in range(TRACK_DATA.size()):
		var td: Dictionary = TRACK_DATA[i]
		var tb := Button.new()
		tb.text = "%s. %s\n%s • %s" % [String(td["num"]), String(td["country"]), String(td["len"]), String(td["diff"])]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_btn(tb, _sb_btn, _sb_btn_h, 10)
		var idx_c := i
		tb.pressed.connect(func(): _sel_map_idx = idx_c; _refresh_all_labels(); emit_signal("track_preview_requested", idx_c))
		strip.add_child(tb); _trk_btns.append(tb)
	_focus_track_btn = _trk_btns[0]

	var foot := HBoxContainer.new()
	foot.anchor_left = 0.0; foot.anchor_right = 1.0; foot.anchor_top = 0.90; foot.anchor_bottom = 0.98
	foot.offset_left = 24.0; foot.offset_right = -24.0; foot.alignment = BoxContainer.ALIGNMENT_END; foot.add_theme_constant_override("separation", 10)
	_view_track.add_child(foot)
	_trk_setup_summary_lbl = _lbl("RIDER: Pessi Penlassino  •  BIKE: Carbon Pro", 10, COL_VOLT)
	_trk_setup_summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_trk_setup_summary_lbl)
	var b_gar := Button.new(); b_gar.text = "←  CHANGE RIDER / BIKE"; b_gar.custom_minimum_size = Vector2(180.0, 32.0); _style_btn(b_gar, _sb_btn, _sb_btn_h, 10); b_gar.pressed.connect(func(): set_view("bike")); foot.add_child(b_gar)
	var b_go := Button.new(); b_go.text = "▶  START SOLO RACE"; b_go.custom_minimum_size = Vector2(190.0, 32.0); _style_btn(b_go, _sb_primary, _sb_primary_h, 12, HORIZONTAL_ALIGNMENT_CENTER, true); b_go.pressed.connect(func(): _solo_wizard_active = false; emit_signal("solo_race_requested")); foot.add_child(b_go)

# ---------------------------------------------------------------------------
# 4. BIKE & GEAR CUSTOMIZATION GARAGE (Exact Match to Reference Sheet!)
# ---------------------------------------------------------------------------
func _build_bike_view() -> void:
	_view_bike = Control.new()
	_view_bike.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_bike.visible = false
	_view_bike.mouse_filter = Control.MOUSE_FILTER_PASS
	_root.add_child(_view_bike)
	_add_sheet_header(_view_bike, "BIKE & GEAR CUSTOMIZATION  (Drag 3D to Orbit)")

	# Left Compact Combined Bike & Rider List (keeps center open for live 3D Rider-on-Bike!)
	var lcard := PanelContainer.new()
	lcard.anchor_left = 0.0; lcard.anchor_right = 0.25
	lcard.anchor_top = 0.13; lcard.anchor_bottom = 0.74
	lcard.offset_left = 24.0; lcard.offset_right = 0.0
	lcard.add_theme_stylebox_override("panel", _sb_card)
	_view_bike.add_child(lcard)
	var lv := VBoxContainer.new(); lv.add_theme_constant_override("separation", 4); lcard.add_child(lv)
	_bk_header_lbl = _lbl("CHOOSE RIDER & BIKE  (LIVE 3D)", 9, COL_VOLT)
	lv.add_child(_bk_header_lbl)
	lv.add_child(_lbl("PRO RIDER", 9, COL_CYAN))
	var rgrid := GridContainer.new(); rgrid.columns = 2; rgrid.add_theme_constant_override("h_separation", 4); rgrid.add_theme_constant_override("v_separation", 4); lv.add_child(rgrid)
	_bk_rider_btns.clear()
	for i in range(CHAR_DATA.size()):
		var rb := Button.new()
		rb.text = String(CHAR_DATA[i]["name"]).split(" ")[0]
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rb.custom_minimum_size = Vector2(0.0, 24.0)
		_style_btn(rb, _sb_btn, _sb_btn_h, 9)
		var ridx := i
		rb.pressed.connect(func(): _sel_char_idx = ridx; _refresh_all_labels(); emit_signal("character_preview_requested", ridx))
		rgrid.add_child(rb); _bk_rider_btns.append(rb)
	lv.add_child(_lbl("FACTORY BIKES", 9, COL_CYAN))
	_bk_btns.clear()
	for i in range(BIKE_DATA.size()):
		var bb := Button.new()
		bb.text = String(BIKE_DATA[i]["name"]).replace("BIKE-00%d " % (i + 1), "")
		bb.custom_minimum_size = Vector2(0.0, 26.0)
		_style_btn(bb, _sb_btn, _sb_btn_h, 9, HORIZONTAL_ALIGNMENT_LEFT)
		var idx_b := i
		bb.pressed.connect(func(): _sel_bike_idx = idx_b; _refresh_all_labels(); emit_signal("bike_preview_requested", idx_b))
		lv.add_child(bb); _bk_btns.append(bb)
	_focus_bike_btn = _bk_btns[0]

	# Right UPGRADE / Performance Bars (Cyan -> Volt Yellow matching sheet!)
	var rcard := PanelContainer.new()
	rcard.anchor_left = 0.70; rcard.anchor_right = 1.0
	rcard.anchor_top = 0.14; rcard.anchor_bottom = 0.72
	rcard.offset_left = 0.0; rcard.offset_right = -24.0
	rcard.add_theme_stylebox_override("panel", _sb_card)
	_view_bike.add_child(rcard)
	var rv := VBoxContainer.new(); rv.add_theme_constant_override("separation", 9); rcard.add_child(rv)
	_bk_title = _lbl("BIKE-001 CARBON PRO", 14, COL_WHITE); rv.add_child(_bk_title)
	_bk_cls = _lbl("PRO CLASS // FACTORY DH", 10, COL_VOLT); rv.add_child(_bk_cls)
	rv.add_child(_lbl("PERFORMANCE", 10, COL_CYAN))
	_bk_bars.clear(); _bk_vals.clear()
	var stat_names := ["TOP SPEED", "ACCEL / CLIMB", "HANDLING", "BRAKING", "SUSPENSION"]
	for sn in stat_names:
		var r := VBoxContainer.new(); r.add_theme_constant_override("separation", 2); rv.add_child(r)
		var top_r := HBoxContainer.new()
		top_r.add_child(_lbl(sn, 9, COL_MUTED))
		var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top_r.add_child(sp)
		var vl := _lbl("88%", 9, COL_VOLT); top_r.add_child(vl)
		r.add_child(top_r)
		var pb := ProgressBar.new()
		pb.min_value = 0.0; pb.max_value = 100.0; pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0.0, 9.0)
		var f_sb := StyleBoxFlat.new(); f_sb.bg_color = COL_CYAN; f_sb.set_corner_radius_all(3); f_sb.border_width_right = 4; f_sb.border_color = COL_VOLT
		var b_sb := StyleBoxFlat.new(); b_sb.bg_color = COL_SLATE; b_sb.set_corner_radius_all(3)
		pb.add_theme_stylebox_override("fill", f_sb); pb.add_theme_stylebox_override("background", b_sb)
		r.add_child(pb)
		_bk_bars.append(pb); _bk_vals.append(vl)

	var b_go := Button.new(); b_go.text = "NEXT: SELECT TRACK  →"; b_go.custom_minimum_size = Vector2(0.0, 34.0)
	_style_btn(b_go, _sb_primary, _sb_primary_h, 11, HORIZONTAL_ALIGNMENT_CENTER, true)
	b_go.pressed.connect(func():
		if _mp_garage_return:
			_mp_garage_return = false
			set_view("multiplayer")
		else:
			set_view("track")
	)
	rv.add_child(b_go)
	_bk_cta_btn = b_go

	# Bottom 5-Card PART SELECTION Row (Exact Sheet: FORKS / TIRES / FRAME / DRIVETRAIN / GEAR!)
	var part_row := HBoxContainer.new()
	part_row.anchor_left = 0.0; part_row.anchor_right = 1.0
	part_row.anchor_top = 0.76; part_row.anchor_bottom = 0.96
	part_row.offset_left = 24.0; part_row.offset_right = -24.0; part_row.add_theme_constant_override("separation", 8)
	_view_bike.add_child(part_row)
	_bk_part_vals.clear(); _bk_part_cards.clear()
	var part_names := ["FORKS", "TIRES", "FRAME", "DRIVETRAIN", "GEAR / SHOCK"]
	for pi in range(part_names.size()):
		var pc := PanelContainer.new(); pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var psb := _make_sb(COL_GLASS_HEAVY, COL_CYAN if pi == 0 else COL_SLATE, 5, 2 if pi == 0 else 1, 10, 8, 10, 8)
		pc.add_theme_stylebox_override("panel", psb)
		part_row.add_child(pc)
		var pv := VBoxContainer.new(); pv.add_theme_constant_override("separation", 4); pc.add_child(pv)
		pv.add_child(_lbl(part_names[pi], 10, COL_CYAN if pi == 0 else COL_VOLT))
		var pl := _lbl("", 10, COL_WHITE); pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; pv.add_child(pl)
		_bk_part_vals.append(pl); _bk_part_cards.append(pc)

# ---------------------------------------------------------------------------
# 5. CHARACTER ROSTER
# ---------------------------------------------------------------------------
func _build_char_view() -> void:
	_view_char = Control.new()
	_view_char.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_char.visible = false
	_view_char.mouse_filter = Control.MOUSE_FILTER_PASS
	_root.add_child(_view_char)
	_add_sheet_header(_view_char, "CHARACTER ROSTER  //  PRO RIDERS  (Drag 3D to Orbit)")

	var card := PanelContainer.new()
	card.anchor_left = 0.0; card.anchor_right = 0.34
	card.anchor_top = 0.16; card.anchor_bottom = 0.68
	card.offset_left = 24.0; card.offset_right = 0.0
	card.add_theme_stylebox_override("panel", _sb_card)
	_view_char.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 8); card.add_child(v)
	_ch_title = _lbl("Pessi Penlassino", 20, COL_WHITE); v.add_child(_ch_title)
	_ch_div = _lbl("ARGENTINA // PRO DIVISION #01", 11, COL_CYAN); v.add_child(_ch_div)
	_ch_spec = _lbl("", 12, COL_VOLT); _ch_spec.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(_ch_spec)
	_ch_gear = _lbl("", 11, COL_MUTED); _ch_gear.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(_ch_gear)

	var strip := HBoxContainer.new()
	strip.anchor_left = 0.0; strip.anchor_right = 1.0
	strip.anchor_top = 0.77; strip.anchor_bottom = 0.89
	strip.offset_left = 24.0; strip.offset_right = -24.0; strip.add_theme_constant_override("separation", 8)
	_view_char.add_child(strip)
	_ch_btns.clear()
	for i in range(CHAR_DATA.size()):
		var cb := Button.new()
		cb.text = "%s\n%s" % [String(CHAR_DATA[i]["name"]), String(CHAR_DATA[i]["country"])]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _style_btn(cb, _sb_btn, _sb_btn_h, 10)
		var idx_c := i
		cb.pressed.connect(func(): _sel_char_idx = idx_c; _refresh_all_labels(); emit_signal("character_preview_requested", idx_c))
		strip.add_child(cb); _ch_btns.append(cb)
	_focus_char_btn = _ch_btns[0]

	var foot := HBoxContainer.new()
	foot.anchor_left = 0.0; foot.anchor_right = 1.0; foot.anchor_top = 0.90; foot.anchor_bottom = 0.98
	foot.offset_left = 24.0; foot.offset_right = -24.0; foot.alignment = BoxContainer.ALIGNMENT_END; foot.add_theme_constant_override("separation", 10)
	_view_char.add_child(foot)
	var b_bk := Button.new(); b_bk.text = "BIKE & GARAGE"; b_bk.custom_minimum_size = Vector2(140.0, 32.0); _style_btn(b_bk, _sb_btn, _sb_btn_h, 11); b_bk.pressed.connect(func(): set_view("bike")); foot.add_child(b_bk)
	var b_go := Button.new(); b_go.text = "▶  RACE / SOLO"; b_go.custom_minimum_size = Vector2(180.0, 32.0); _style_btn(b_go, _sb_primary, _sb_primary_h, 12, HORIZONTAL_ALIGNMENT_CENTER, true); b_go.pressed.connect(func(): emit_signal("solo_race_requested")); foot.add_child(b_go)

# ---------------------------------------------------------------------------
# 6. OPTIONS (RESOLUTION + DISPLAY MODE + GRAPHICS + AUDIO + HAPTICS + CONTROLS)
# ---------------------------------------------------------------------------
func _build_options_view() -> void:
	_view_options = Control.new()
	_view_options.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_options.visible = false
	_root.add_child(_view_options)
	_add_keyart_backdrop(_view_options, 0.18)
	_add_sheet_header(_view_options, "OPTIONS  //  DISPLAY, GRAPHICS, AUDIO & CONTROLS")

	var body := HBoxContainer.new()
	body.anchor_left = 0.0; body.anchor_right = 1.0
	body.anchor_top = 0.13; body.anchor_bottom = 0.95
	body.offset_left = 24.0; body.offset_right = -24.0; body.add_theme_constant_override("separation", 12)
	_view_options.add_child(body)

	var gcard := PanelContainer.new()
	gcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL; gcard.size_flags_stretch_ratio = 1.22
	gcard.add_theme_stylebox_override("panel", _sb_card); body.add_child(gcard)
	var gscroll := ScrollContainer.new(); gscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; gscroll.follow_focus = true; gcard.add_child(gscroll)
	var gv := VBoxContainer.new(); gv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; gv.add_theme_constant_override("separation", 5); gscroll.add_child(gv)
	gv.add_child(_lbl("DISPLAY, GRAPHICS, WHITE BALANCE, AUDIO & HAPTICS", 11, COL_CYAN))
	_active_grade_lbl = _lbl("Per-Map Film Grade: Auto (Patagonian Golden Alpine)", 9, COL_VOLT); gv.add_child(_active_grade_lbl)

	_opt_res_btns = _make_option_row(gv, "RESOLUTION", GraphicsQualityManager.RESOLUTION_LABELS, func(i: int):
		_sel_res_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "resolution_idx", i)
	)
	_focus_opt_btn = _opt_res_btns[0]
	_opt_dmode_btns = _make_option_row(gv, "DISPLAY MODE", GraphicsQualityManager.DISPLAY_MODE_NAMES, func(i: int):
		_sel_dmode_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "display_mode", i)
	)
	_opt_qual_btns = _make_option_row(gv, "QUALITY PRESET", QUALITY_NAMES, func(i: int):
		_sel_quality_idx = i; _refresh_all_labels(); emit_signal("quality_changed", i); emit_signal("graphics_setting_changed", "quality_tier", i)
	)
	_opt_rscale_btns = _make_option_row(gv, "3D RENDER SCALE (HIGHER FPS ON IRIS XE AT 85%)", RSCALE_NAMES, func(i: int):
		_sel_rscale_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "render_scale", RSCALE_VALS[i])
	)
	_opt_aniso_btns = _make_option_row(gv, "ANISOTROPIC FILTERING", ANISO_NAMES, func(i: int):
		_sel_aniso_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "anisotropic_level", i)
	)
	_opt_aa_btns = _make_option_row(gv, "ANTI-ALIASING", AA_NAMES, func(i: int):
		_sel_aa_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "aa_mode", i)
	)
	_opt_wb_btns = _make_option_row(gv, "WHITE BALANCE", WB_NAMES, func(i: int):
		_sel_wb_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "white_balance_mode", i)
	)
	_opt_cam_btns = _make_option_row(gv, "RACING CAMERA STYLE", CAM_STYLE_NAMES, func(i: int):
		_sel_cam_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "camera_style", i)
	)
	var ch_row := HBoxContainer.new(); ch_row.add_theme_constant_override("separation", 10); gv.add_child(ch_row)
	_opt_cam_h_lbl = _lbl("CAMERA HEIGHT: +0.45 m", 10, COL_VOLT); _opt_cam_h_lbl.custom_minimum_size = Vector2(180.0, 0.0); ch_row.add_child(_opt_cam_h_lbl)
	_opt_cam_h_slider = HSlider.new(); _opt_cam_h_slider.min_value = -0.30; _opt_cam_h_slider.max_value = 0.85; _opt_cam_h_slider.step = 0.05; _opt_cam_h_slider.value = _sel_cam_h
	_opt_cam_h_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _opt_cam_h_slider.custom_minimum_size = Vector2(0.0, 22.0)
	_opt_cam_h_slider.value_changed.connect(func(v: float):
		_sel_cam_h = v
		if _opt_cam_h_lbl != null: _opt_cam_h_lbl.text = "CAMERA HEIGHT: %+.2f m" % v
		emit_signal("graphics_setting_changed", "camera_height", v)
	)
	ch_row.add_child(_opt_cam_h_slider)
	_opt_shadow_btns = _make_option_row(gv, "SHADOW QUALITY", SHADOW_NAMES, func(i: int):
		_sel_shadow_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "shadow_quality", i)
	)
	_opt_veg_btns = _make_option_row(gv, "VEGETATION DENSITY", VEG_NAMES, func(i: int):
		_sel_veg_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "vegetation_density", VEG_VALS[i])
	)
	_opt_draw_btns = _make_option_row(gv, "DRAW DISTANCE", DRAW_NAMES, func(i: int):
		_sel_draw_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "draw_distance_scale", DRAW_VALS[i])
	)
	_opt_pom_btns = _make_option_row(gv, "PARALLAX OCCLUSION MAPPING (POM)", POM_NAMES, func(i: int):
		_sel_pom_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "pom_quality", i)
	)
	_opt_cloud_btns = _make_option_row(gv, "VOLUMETRIC CLOUDS", CLOUD_NAMES, func(i: int):
		_sel_cloud_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "cloud_quality", i)
	)
	_opt_bloom_btns = _make_option_row(gv, "BLOOM & HDR GLOW", BLOOM_NAMES, func(i: int):
		_sel_bloom_idx = i; _refresh_all_labels(); emit_signal("bloom_level_changed", i); emit_signal("graphics_setting_changed", "bloom_level", i)
	)
	_opt_mblur_btns = _make_option_row(gv, "SPEED MOTION BLUR", MBLUR_NAMES, func(i: int):
		_sel_mblur_idx = i; _refresh_all_labels(); emit_signal("motion_blur_toggled", i > 0); emit_signal("graphics_setting_changed", "motion_blur_level", i)
	)
	_opt_fov_btns = _make_option_row(gv, "BASE CAMERA FOV", ["58°", "64°", "72°"], func(i: int):
		_sel_fov_idx = i; _refresh_all_labels(); emit_signal("fov_changed", FOV_VALUES[i]); emit_signal("graphics_setting_changed", "camera_fov", FOV_VALUES[i])
	)
	_opt_vsync_btns = _make_option_row(gv, "V-SYNC MODE", VSYNC_NAMES, func(i: int):
		_sel_vsync_idx = i; _refresh_all_labels(); emit_signal("vsync_changed", i); emit_signal("graphics_setting_changed", "vsync_mode", i)
	)
	_opt_fpscap_btns = _make_option_row(gv, "FPS LIMIT (AUTO 15 FPS IN BACKGROUND)", ["60", "90", "120", "144", "Max"], func(i: int):
		_sel_fpscap_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "fps_cap_idx", i)
	)
	_opt_mus_btns = _make_option_row(gv, "BACKGROUND MUSIC VOLUME", MUS_NAMES, func(i: int):
		_sel_mus_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "music_volume", MUS_VALS[i])
	)
	_opt_sfx_btns = _make_option_row(gv, "SFX / BIKE AUDIO VOLUME", SFX_NAMES, func(i: int):
		_sel_sfx_idx = i; _refresh_all_labels(); emit_signal("graphics_setting_changed", "sfx_volume", SFX_VALS[i])
	)
	var tog_row := HBoxContainer.new(); tog_row.add_theme_constant_override("separation", 6); gv.add_child(tog_row)
	_opt_haptics_btn = Button.new(); _opt_haptics_btn.text = "Controller Haptics: ON"; _opt_haptics_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _opt_haptics_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_style_btn(_opt_haptics_btn, _sb_btn_act, _sb_btn_h, 10)
	_opt_haptics_btn.pressed.connect(func(): _haptics_on = not _haptics_on; _refresh_all_labels(); emit_signal("graphics_setting_changed", "haptics_enabled", _haptics_on))
	tog_row.add_child(_opt_haptics_btn)
	_opt_fps_btn = Button.new(); _opt_fps_btn.text = "Show Live FPS Counter: OFF"; _opt_fps_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _opt_fps_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_style_btn(_opt_fps_btn, _sb_btn, _sb_btn_h, 10)
	_opt_fps_btn.pressed.connect(func(): _show_fps = not _show_fps; _refresh_all_labels(); emit_signal("graphics_setting_changed", "show_fps", _show_fps))
	tog_row.add_child(_opt_fps_btn)
	_opt_drs_btn = Button.new(); _opt_drs_btn.text = "Dynamic Res: ON"; _opt_drs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _opt_drs_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_style_btn(_opt_drs_btn, _sb_btn_act, _sb_btn_h, 10)
	_opt_drs_btn.pressed.connect(func(): _drs_on = not _drs_on; _refresh_all_labels(); emit_signal("graphics_setting_changed", "dynamic_res_enabled", _drs_on))
	tog_row.add_child(_opt_drs_btn)
	_opt_admin_btn = Button.new(); _opt_admin_btn.text = "Practice / Admin Shortcuts: OFF (Locked in Races)"; _opt_admin_btn.custom_minimum_size = Vector2(0.0, 25.0)
	_style_btn(_opt_admin_btn, _sb_btn, _sb_btn_h, 9)
	_opt_admin_btn.pressed.connect(func(): _practice_admin_on = not _practice_admin_on; _refresh_all_labels(); emit_signal("graphics_setting_changed", "practice_admin_mode", _practice_admin_on))
	gv.add_child(_opt_admin_btn)
	_opt_hw_lbl = _lbl("HW: Detecting GPU & CPU...", 9, COL_MUTED); gv.add_child(_opt_hw_lbl)

	# Right Card: Controls Sheet
	var ccard := PanelContainer.new(); ccard.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ccard.add_theme_stylebox_override("panel", _sb_card); body.add_child(ccard)
	var cv := VBoxContainer.new(); cv.add_theme_constant_override("separation", 6); ccard.add_child(cv)
	cv.add_child(_lbl("CONTROLS  //  KEYBOARD  •  XBOX  •  PLAYSTATION", 11, COL_CYAN))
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
		var rh := HBoxContainer.new(); rh.add_theme_constant_override("separation", 6)
		var l1 := _lbl(String(rw[0]), 9, COL_WHITE); l1.custom_minimum_size = Vector2(158.0, 0.0)
		var l2 := _lbl(String(rw[1]), 9, COL_VOLT); l2.custom_minimum_size = Vector2(114.0, 0.0)
		var l3 := _lbl(String(rw[2]), 9, COL_CYAN); l3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(l1); rh.add_child(l2); rh.add_child(l3); cv.add_child(rh)

func _load_preview_tex(fn: String) -> Texture2D:
	if _preview_cache.has(fn):
		return _preview_cache[fn] as Texture2D
	var res_p: String = "res://assets/ui_art/track_previews/" + fn
	if ResourceLoader.exists(res_p):
		var rt := load(res_p) as Texture2D
		if rt != null:
			_preview_cache[fn] = rt
			return rt
	var full_p: String = ProjectSettings.globalize_path("res://qa_interaction/" + fn)
	if FileAccess.file_exists(full_p):
		var im := Image.load_from_file(full_p)
		if im != null and not im.is_empty():
			var tex := ImageTexture.create_from_image(im)
			_preview_cache[fn] = tex
			return tex
	return null

func _highlight_row(btns: Array[Button], active_idx: int) -> void:
	for i in range(btns.size()):
		btns[i].add_theme_stylebox_override("normal", _sb_btn_act if i == active_idx else _sb_btn)

func _refresh_all_labels() -> void:
	var td: Dictionary = TRACK_DATA[clampi(_sel_map_idx, 0, TRACK_DATA.size() - 1)]
	var bd: Dictionary = BIKE_DATA[clampi(_sel_bike_idx, 0, BIKE_DATA.size() - 1)]
	var cd: Dictionary = CHAR_DATA[clampi(_sel_char_idx, 0, CHAR_DATA.size() - 1)]

	if _home_profile_lbl != null:
		_home_profile_lbl.text = "LVL 34  |  %s" % String(cd["name"]).to_upper()
	if _home_season_lbl != null:
		_home_season_lbl.text = "SEASON 1: %s CHAMPIONSHIP  •  %s  •  %s" % [String(td["name"]).to_upper(), String(td["len"]), String(td["diff"])]
	if _home_hint_lbl != null:
		_home_hint_lbl.text = ControllerInputSetup.get_prompt_bar("menu")
	if _mp_track_btn != null:
		_mp_track_btn.text = "Track: %s %s (%s)" % [String(td["num"]), String(td["name"]), String(td["country"])]
	if _mp_on_track_btn != null:
		_mp_on_track_btn.text = "Track: %s %s (%s)" % [String(td["num"]), String(td["name"]), String(td["country"])]
	if _mp_stage_track_btn != null:
		_mp_stage_track_btn.text = "Track: %s %s (%s) ↻" % [String(td["num"]), String(td["name"]), String(td["country"])]
	var wx_lbl: String = _weather_label_for_id(_sel_weather_id)
	if _mp_on_weather_btn != null:
		_mp_on_weather_btn.text = "Wx: %s" % wx_lbl
	if _mp_lan_weather_btn != null:
		_mp_lan_weather_btn.text = "Wx: %s" % wx_lbl
	if _mp_stage_wx_btn != null:
		_mp_stage_wx_btn.text = "Wx: %s ↻" % wx_lbl
	if _mp_on_maxp_btn != null:
		_mp_on_maxp_btn.text = "Max: %d Riders" % _mp_max_players
	if _mp_lan_maxp_btn != null:
		_mp_lan_maxp_btn.text = "Max: %d Riders" % _mp_max_players
	if _mp_stage_maxp_btn != null:
		_mp_stage_maxp_btn.text = "Max: %d ↻" % _mp_max_players
	if _mp_my_rider_btn != null:
		_mp_my_rider_btn.text = "Rider: %s ↻" % String(cd["name"]).split(" ")[0]
	if _mp_my_bike_btn != null:
		_mp_my_bike_btn.text = "Bike: %s ↻" % String(bd["name"]).replace("BIKE-00%d " % (clampi(_sel_bike_idx, 0, 5) + 1), "")
	if _mp_track_preview_tex != null:
		_mp_track_preview_tex.texture = _load_preview_tex(String(td["shot"]))
	if _trk_setup_summary_lbl != null:
		_trk_setup_summary_lbl.text = "SETUP: %s  •  %s" % [String(cd["name"]), String(bd["name"])]
	if _bk_header_lbl != null:
		_bk_header_lbl.text = "SOLO SETUP  //  STEP 1: RIDER & BIKE" if _solo_wizard_active else ("MULTIPLAYER  //  MY RIDER & BIKE" if _mp_garage_return else "CHOOSE RIDER & BIKE  (LIVE 3D)")
	if _bk_cta_btn != null:
		_bk_cta_btn.text = "←  RETURN TO LOBBY" if _mp_garage_return else "NEXT: SELECT TRACK  →"
	_highlight_row(_bk_rider_btns, _sel_char_idx)
	if _opt_admin_btn != null:
		_opt_admin_btn.text = "Practice / Admin Shortcuts: ON (Solo Only)" if _practice_admin_on else "Practice / Admin Shortcuts: OFF (Locked in Races)"
		_opt_admin_btn.add_theme_stylebox_override("normal", _sb_btn_act if _practice_admin_on else _sb_btn)

	_trk_title.text = "%s // %s" % [String(td["num"]), String(td["name"])]
	_trk_region.text = "%s // %s" % [String(td["country"]).to_upper(), String(td["region"]).to_upper()]
	_trk_stats.text = "Length: %s  •  Drop: %s" % [String(td["len"]), String(td["drop"])]
	_trk_diff.text = "Difficulty: %s  %s" % [String(td["diff"]), String(td["stars"])]
	_trk_terrain.text = String(td["terrain"])
	_trk_gold.text = "Gold Target: %s  •  6 Racers" % String(td["gold"])
	_trk_preview_tex.texture = _load_preview_tex(String(td["shot"]))
	if _world_map != null:
		_world_map.selected_idx = _sel_map_idx
		_world_map.queue_redraw()
	_highlight_row(_trk_btns, _sel_map_idx)
	for i in range(_wx_btns.size()):
		_wx_btns[i].add_theme_stylebox_override("normal", _sb_btn_act if WEATHER_IDS[i] == _sel_weather_id else _sb_btn)

	_bk_title.text = "%s  [OVR %d]" % [String(bd["name"]), int(bd.get("ovr", 87))]
	_bk_cls.text = "%s  •  FLAT %d KM/H  •  TRACK: UNCAPPED\n%s  •  %.0f KG" % [
		String(bd["cls"]),
		int(bd.get("flat_top_kmh", 108)),
		String(bd.get("compound_badge", "Balanced Compound")),
		float(bd.get("mass_kg", 90.0)),
	]
	var keys := ["spd", "acc", "hand", "brk", "susp"]
	for i in range(mini(keys.size(), _bk_bars.size())):
		var v: int = int(bd[keys[i]])
		_bk_bars[i].value = float(v)
		_bk_vals[i].text = "%d%%" % v
	var pkeys := ["fork", "tires", "frame", "drive", "gear"]
	for pi in range(mini(pkeys.size(), _bk_part_vals.size())):
		_bk_part_vals[pi].text = String(bd[pkeys[pi]])
	_highlight_row(_bk_btns, _sel_bike_idx)

	_ch_title.text = String(cd["name"])
	_ch_div.text = "%s // %s" % [String(cd["country"]).to_upper(), String(cd["div"])]
	_ch_spec.text = "Specialty: %s" % String(cd["spec"])
	_ch_gear.text = "Helmet: %s\nJersey: %s\nBoots: %s" % [String(cd["helmet"]), String(cd["jersey"]), String(cd["boots"])]
	_highlight_row(_ch_btns, _sel_char_idx)

	_highlight_row(_opt_res_btns, _sel_res_idx)
	_highlight_row(_opt_dmode_btns, _sel_dmode_idx)
	_highlight_row(_opt_qual_btns, _sel_quality_idx)
	_highlight_row(_opt_rscale_btns, _sel_rscale_idx)
	_highlight_row(_opt_shadow_btns, _sel_shadow_idx)
	_highlight_row(_opt_veg_btns, _sel_veg_idx)
	_highlight_row(_opt_draw_btns, _sel_draw_idx)
	_highlight_row(_opt_pom_btns, _sel_pom_idx)
	_highlight_row(_opt_cloud_btns, _sel_cloud_idx)
	_highlight_row(_opt_bloom_btns, _sel_bloom_idx)
	_highlight_row(_opt_mblur_btns, _sel_mblur_idx)
	_highlight_row(_opt_aniso_btns, _sel_aniso_idx)
	_highlight_row(_opt_aa_btns, _sel_aa_idx)
	_highlight_row(_opt_wb_btns, _sel_wb_idx)
	_highlight_row(_opt_mus_btns, _sel_mus_idx)
	_highlight_row(_opt_sfx_btns, _sel_sfx_idx)
	_highlight_row(_opt_cam_btns, _sel_cam_idx)
	if _opt_cam_h_slider != null and absf(_opt_cam_h_slider.value - _sel_cam_h) > 0.005:
		_opt_cam_h_slider.set_value_no_signal(_sel_cam_h)
	if _opt_cam_h_lbl != null:
		_opt_cam_h_lbl.text = "CAMERA HEIGHT: %+.2f m" % _sel_cam_h
	_highlight_row(_opt_fov_btns, _sel_fov_idx)
	_highlight_row(_opt_vsync_btns, _sel_vsync_idx)
	_highlight_row(_opt_fpscap_btns, _sel_fpscap_idx)
	if _opt_haptics_btn != null:
		_opt_haptics_btn.text = "Controller Haptics: ON" if _haptics_on else "Controller Haptics: OFF"
		_opt_haptics_btn.add_theme_stylebox_override("normal", _sb_btn_act if _haptics_on else _sb_btn)
	if _opt_fps_btn != null:
		_opt_fps_btn.text = "Show Live FPS Counter: ON" if _show_fps else "Show Live FPS Counter: OFF"
		_opt_fps_btn.add_theme_stylebox_override("normal", _sb_btn_act if _show_fps else _sb_btn)
	if _opt_drs_btn != null:
		_opt_drs_btn.text = "Dynamic Res: ON" if _drs_on else "Dynamic Res: OFF"
		_opt_drs_btn.add_theme_stylebox_override("normal", _sb_btn_act if _drs_on else _sb_btn)

func _nearest_idx(val: float, arr: Array[float]) -> int:
	var best_i: int = 0; var best_d: float = 1e9
	for i in range(arr.size()):
		var d: float = absf(arr[i] - val)
		if d < best_d: best_d = d; best_i = i
	return best_i

func set_graphics_state(qm: GraphicsQualityManager) -> void:
	if qm == null:
		return
	_sel_res_idx = clampi(qm.resolution_idx, 0, GraphicsQualityManager.RESOLUTION_PRESETS.size() - 1)
	_sel_dmode_idx = clampi(qm.display_mode, 0, 2)
	_sel_quality_idx = clampi(qm.current_tier, 0, 3)
	_sel_vsync_idx = clampi(qm.current_vsync_mode, 0, 2)
	_sel_fpscap_idx = clampi(qm.fps_cap_idx, 0, 4)
	_sel_rscale_idx = _nearest_idx(qm.render_scale, RSCALE_VALS)
	_sel_shadow_idx = clampi(qm.shadow_quality, 0, 4)
	_sel_veg_idx = _nearest_idx(qm.vegetation_density, VEG_VALS)
	_sel_draw_idx = _nearest_idx(qm.draw_distance_scale, DRAW_VALS)
	_sel_pom_idx = clampi(qm.pom_quality, 0, 2)
	_sel_cloud_idx = clampi(qm.cloud_quality, 0, 3)
	_sel_bloom_idx = clampi(qm.bloom_level, 0, 3)
	_sel_mblur_idx = clampi(qm.motion_blur_level, 0, 2)
	_sel_aniso_idx = clampi(qm.anisotropic_level, 0, 4)
	_sel_aa_idx = clampi(qm.aa_mode, 0, 3)
	_sel_wb_idx = clampi(qm.white_balance_mode, 0, 3)
	_sel_mus_idx = _nearest_idx(qm.music_volume, MUS_VALS)
	_sel_sfx_idx = _nearest_idx(qm.sfx_volume, SFX_VALS)
	_haptics_on = qm.haptics_enabled
	_drs_on = qm.dynamic_res_enabled
	_practice_admin_on = qm.practice_admin_mode
	if _opt_hw_lbl != null:
		_opt_hw_lbl.text = "HW: " + qm.get_hardware_summary()
	_sel_cam_idx = clampi(qm.camera_style, 0, 3)
	_sel_cam_h = clampf(qm.camera_height, -0.30, 0.85)
	_saved_player_name = qm.player_name
	if not _saved_player_name.is_empty():
		if _mp_host_name_ed != null and _mp_host_name_ed.text.is_empty(): _mp_host_name_ed.text = _saved_player_name
		if _mp_on_join_name_ed != null: _mp_on_join_name_ed.text = _saved_player_name
		if _mp_join_name_ed != null: _mp_join_name_ed.text = _saved_player_name
	_sel_fov_idx = _nearest_idx(qm.camera_fov, FOV_VALUES)
	_show_fps = qm.show_fps
	_refresh_all_labels()

func set_active_grade_label(grade_name: String, wb_temp_k: float) -> void:
	if _active_grade_lbl != null:
		_active_grade_lbl.text = "Per-Map Film Grade: %s  (%dK WB)" % [grade_name, int(round(wb_temp_k))]

func set_view(view_name: String) -> void:
	_active_view = view_name
	_view_home.visible = (view_name == "home")
	_view_mp.visible = (view_name == "multiplayer")
	_view_track.visible = (view_name == "track")
	_view_bike.visible = (view_name == "bike")
	_view_char.visible = (view_name == "character")
	_view_options.visible = (view_name == "options")
	_refresh_all_labels()
	var focus_t: Button = null
	match view_name:
		"home": focus_t = _focus_home_btn
		"multiplayer":
			focus_t = _focus_mp_btn
			emit_signal("multiplayer_refresh_lobbies_requested")
		"track": focus_t = _focus_track_btn
		"bike": focus_t = _focus_bike_btn
		"character": focus_t = _focus_char_btn
		"options": focus_t = _focus_opt_btn
	if focus_t != null and visible and focus_t.is_visible_in_tree():
		focus_t.call_deferred("grab_focus")
	if view_name == "bike":
		emit_signal("bike_preview_requested", _sel_bike_idx)
	elif view_name == "character":
		emit_signal("character_preview_requested", _sel_char_idx)
	elif view_name == "home":
		emit_signal("track_preview_requested", _sel_map_idx)

func set_state(map_idx: int, char_idx: int, bike_idx: int, qual_idx: int, vsync_idx: int, mblur_on: bool, bloom_lvl: int, fov_deg: float) -> void:
	_sel_map_idx = clampi(map_idx, 0, TRACK_DATA.size() - 1)
	_sel_char_idx = clampi(char_idx, 0, CHAR_DATA.size() - 1)
	_sel_bike_idx = clampi(bike_idx, 0, BIKE_DATA.size() - 1)
	_sel_quality_idx = clampi(qual_idx, 0, 3)
	_sel_vsync_idx = clampi(vsync_idx, 0, 2)
	_sel_mblur_idx = 1 if mblur_on else 0
	_sel_bloom_idx = clampi(bloom_lvl, 0, 3)
	_sel_fov_idx = _nearest_idx(fov_deg, FOV_VALUES)
	_refresh_all_labels()
