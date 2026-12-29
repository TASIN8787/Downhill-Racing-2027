class_name LoadingOverlayUI
extends CanvasLayer

## Full-Screen Branded Loading & Shader Prewarm Overlay (layer = 30).
## Hides GPU shader compilation, terrain generation, and audience placement behind
## a smooth Carbon-Dark / Neon-Cyan / Volt progress screen.

const COL_DARK := Color("#0C0F14")
const COL_SLATE := Color("#1A222D")
const COL_CYAN := Color("#00E5FF")
const COL_VOLT := Color("#DFFF00")
const COL_WHITE := Color("#FFFFFF")
const COL_MUTED := Color(0.72, 0.80, 0.88, 0.90)

const TIPS: Array[String] = [
	"TIP: Ride INSIDE every checkpoint gate — missing one triggers a 5-second return timer!",
	"TIP: Watch the overhead Start Traffic Lights: Red → Yellow → Green to launch cleanly.",
	"TIP: Flowing mountain rivers drag your tires hard — hold sprint or bunny-hop the banks!",
	"TIP: Use potholes for speed boosts — pull up as you exit the lip for a mini-jump pop.",
	"TIP: Cloud cover clings closer to the summit — clear skies open up in the lower valley.",
]

var _root: Control
var _backdrop: TextureRect
var _title_lbl: Label
var _stage_lbl: Label
var _pct_lbl: Label
var _bar: ProgressBar
var _tip_lbl: Label
var _tip_idx: int = 0

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = COL_DARK
	_root.add_child(bg)

	_backdrop = TextureRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.modulate = Color(1.0, 1.0, 1.0, 0.28)
	if ResourceLoader.exists("res://assets/ui_art/keyart_hero_banner.png"):
		_backdrop.texture = load("res://assets/ui_art/keyart_hero_banner.png") as Texture2D
	_root.add_child(_backdrop)

	var v := VBoxContainer.new()
	v.anchor_left = 0.5; v.anchor_right = 0.5; v.anchor_top = 0.5; v.anchor_bottom = 0.5
	v.offset_left = -280.0; v.offset_right = 280.0; v.offset_top = -125.0; v.offset_bottom = 125.0
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 12)
	_root.add_child(v)

	if ResourceLoader.exists("res://assets/ui_art/logo_downhill_2027.png"):
		var lr := TextureRect.new()
		lr.texture = load("res://assets/ui_art/logo_downhill_2027.png") as Texture2D
		lr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lr.custom_minimum_size = Vector2(260.0, 74.0)
		lr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(lr)

	_title_lbl = Label.new()
	_title_lbl.text = "LOADING TRACK..."
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", COL_WHITE)
	v.add_child(_title_lbl)

	var h_st := HBoxContainer.new()
	v.add_child(h_st)
	_stage_lbl = Label.new()
	_stage_lbl.text = "Preloading shaders & materials..."
	_stage_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_lbl.add_theme_font_size_override("font_size", 12)
	_stage_lbl.add_theme_color_override("font_color", COL_CYAN)
	h_st.add_child(_stage_lbl)
	_pct_lbl = Label.new()
	_pct_lbl.text = "0%"
	_pct_lbl.add_theme_font_size_override("font_size", 12)
	_pct_lbl.add_theme_color_override("font_color", COL_VOLT)
	h_st.add_child(_pct_lbl)

	_bar = ProgressBar.new()
	_bar.min_value = 0.0; _bar.max_value = 100.0; _bar.value = 0.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0.0, 12.0)
	var fb := StyleBoxFlat.new(); fb.bg_color = COL_CYAN; fb.set_corner_radius_all(5); fb.border_width_right = 6; fb.border_color = COL_VOLT
	var bb := StyleBoxFlat.new(); bb.bg_color = COL_SLATE; bb.set_corner_radius_all(5)
	_bar.add_theme_stylebox_override("fill", fb)
	_bar.add_theme_stylebox_override("background", bb)
	v.add_child(_bar)

	_tip_lbl = Label.new()
	_tip_lbl.text = TIPS[0]
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.add_theme_font_size_override("font_size", 11)
	_tip_lbl.add_theme_color_override("font_color", COL_MUTED)
	v.add_child(_tip_lbl)

func show_loading(title: String, stage: String, progress_01: float, rotate_tip: bool = false) -> void:
	if rotate_tip:
		_tip_idx = (_tip_idx + 1) % TIPS.size()
		_tip_lbl.text = TIPS[_tip_idx]
	_title_lbl.text = title
	_stage_lbl.text = stage
	var pct: float = clampf(progress_01, 0.0, 1.0) * 100.0
	_bar.value = pct
	_pct_lbl.text = "%d%%" % int(round(pct))
	visible = true

func hide_loading() -> void:
	visible = false
