class_name RacerMaterialUpgrader
extends RefCounted

## 2026 Forward+ PBR Material Upgrader for all 6 V2 Riders & 6 V2 Downhill Bikes.
## - Rider jerseys, trousers, gloves & shoes: fabric micro-normal shader, matte 0.76-0.92 roughness,
##   and height-masked dirt/mud splatter near boots & lower legs.
## - Rider helmet shell & goggles: clearcoat lacquer + reflective tinted polarized visor.
## - Bike frame: brushed aluminum/clearcoat livery; Matte carbon weave; metallic steel rotors &
##   stanchions; matte rubber tires & grips (roughness >= 0.85).

const FABRIC_SHADER_PATH := "res://shaders/rider_fabric_pbr.gdshader"
const BIKE_FLAKE_SHADER_PATH := "res://shaders/bike_clearcoat_flake.gdshader"
const FABRIC_NRM_PATH := "res://assets/textures/pbr/Fabric051/Fabric051_1K_NormalGL.png"
const FABRIC_RGH_PATH := "res://assets/textures/pbr/Fabric051/Fabric051_1K_Roughness.png"
const METAL_NRM_PATH := "res://assets/textures/pbr/Metal038/Metal038_1K_NormalGL.png"
const METAL_RGH_PATH := "res://assets/textures/pbr/Metal038/Metal038_1K_Roughness.png"
const MUD_ALB_PATH := "res://assets/textures/pbr/Ground054/Ground054_1K_Color.png"

static var _loaded: bool = false
static var _fabric_shader: Shader
static var _flake_shader: Shader
static var _fabric_nrm: Texture2D
static var _fabric_rgh: Texture2D
static var _metal_nrm: Texture2D
static var _metal_rgh: Texture2D
static var _mud_alb: Texture2D
static var _white_tex: ImageTexture

static func _ensure_assets() -> void:
	if _loaded:
		return
	_loaded = true
	if ResourceLoader.exists(FABRIC_SHADER_PATH):
		_fabric_shader = load(FABRIC_SHADER_PATH) as Shader
	if ResourceLoader.exists(BIKE_FLAKE_SHADER_PATH):
		_flake_shader = load(BIKE_FLAKE_SHADER_PATH) as Shader
	if ResourceLoader.exists(FABRIC_NRM_PATH):
		_fabric_nrm = load(FABRIC_NRM_PATH) as Texture2D
	if ResourceLoader.exists(FABRIC_RGH_PATH):
		_fabric_rgh = load(FABRIC_RGH_PATH) as Texture2D
	if ResourceLoader.exists(METAL_NRM_PATH):
		_metal_nrm = load(METAL_NRM_PATH) as Texture2D
	if ResourceLoader.exists(METAL_RGH_PATH):
		_metal_rgh = load(METAL_RGH_PATH) as Texture2D
	if ResourceLoader.exists(MUD_ALB_PATH):
		_mud_alb = load(MUD_ALB_PATH) as Texture2D
	var iw := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	iw.fill(Color.WHITE)
	_white_tex = ImageTexture.create_from_image(iw)

static func upgrade_rider_materials(root: Node) -> int:
	_ensure_assets()
	if root == null:
		return 0
	return _walk_rider(root)

static func _walk_rider(node: Node) -> int:
	var count: int = 0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(si)
				if not (mat is BaseMaterial3D):
					continue
				var bm := mat as BaseMaterial3D
				var mnm: String = bm.resource_name.to_lower()
				if _fabric_shader != null and (mnm.contains("jersey") or mnm.contains("trousers") or mnm.contains("gloves") or mnm.contains("shoes")):
					var sm := ShaderMaterial.new()
					sm.shader = _fabric_shader
					sm.set_shader_parameter("albedo_tex", bm.albedo_texture if bm.albedo_texture != null else _white_tex)
					sm.set_shader_parameter("albedo_tint", bm.albedo_color)
					if _fabric_nrm != null:
						sm.set_shader_parameter("fabric_normal", _fabric_nrm)
					if _fabric_rgh != null:
						sm.set_shader_parameter("fabric_roughness", _fabric_rgh)
					if _mud_alb != null:
						sm.set_shader_parameter("mud_albedo", _mud_alb)
					if mnm.contains("shoes"):
						sm.set_shader_parameter("mud_base_amount", 0.58)
						sm.set_shader_parameter("mud_height_max", 0.32)
						sm.set_shader_parameter("roughness_min", 0.78)
						sm.set_shader_parameter("roughness_max", 0.92)
						sm.set_shader_parameter("sheen_amount", 0.04)
					elif mnm.contains("trousers"):
						sm.set_shader_parameter("mud_base_amount", 0.42)
						sm.set_shader_parameter("mud_height_max", 0.78)
						sm.set_shader_parameter("fabric_uv_scale", 16.0)
					elif mnm.contains("gloves"):
						sm.set_shader_parameter("mud_base_amount", 0.14)
						sm.set_shader_parameter("mud_height_max", 0.0)
						sm.set_shader_parameter("roughness_min", 0.78)
						sm.set_shader_parameter("roughness_max", 0.90)
					else: # jersey
						sm.set_shader_parameter("mud_base_amount", 0.18)
						sm.set_shader_parameter("mud_height_max", 0.95)
						sm.set_shader_parameter("fabric_uv_scale", 18.0)
						sm.set_shader_parameter("sheen_amount", 0.16)
					mi.set_surface_override_material(si, sm)
					count += 1
				elif mnm.contains("gogglelens"):
					var dup := bm.duplicate() as BaseMaterial3D
					dup.metallic = 0.85
					dup.roughness = 0.04
					dup.clearcoat_enabled = true
					dup.clearcoat = 1.0
					dup.clearcoat_roughness = 0.02
					mi.set_surface_override_material(si, dup)
					count += 1
				elif mnm.contains("helmet") and not mnm.contains("hardware"):
					var dup := bm.duplicate() as BaseMaterial3D
					dup.metallic = 0.08
					dup.roughness = 0.16
					dup.clearcoat_enabled = true
					dup.clearcoat = 0.95
					dup.clearcoat_roughness = 0.06
					mi.set_surface_override_material(si, dup)
					count += 1
				elif mnm.contains("armorknee") or mnm.contains("armorupper"):
					var dup := bm.duplicate() as BaseMaterial3D
					dup.metallic = 0.06
					dup.roughness = 0.42
					dup.clearcoat_enabled = true
					dup.clearcoat = 0.25
					dup.clearcoat_roughness = 0.28
					mi.set_surface_override_material(si, dup)
					count += 1
				elif mnm.contains("goggles") or mnm.contains("straps"):
					var dup := bm.duplicate() as BaseMaterial3D
					dup.metallic = 0.0
					dup.roughness = 0.72
					mi.set_surface_override_material(si, dup)
					count += 1
				elif mnm.contains("helmethardware"):
					var dup := bm.duplicate() as BaseMaterial3D
					dup.metallic = 0.88
					dup.roughness = 0.24
					mi.set_surface_override_material(si, dup)
					count += 1
	for ch in node.get_children():
		count += _walk_rider(ch)
	return count

static func upgrade_bike_materials(root: Node) -> int:
	_ensure_assets()
	if root == null:
		return 0
	return _walk_bike(root)

static func _walk_bike(node: Node) -> int:
	var count: int = 0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(si)
				if not (mat is BaseMaterial3D):
					continue
				var bm := mat as BaseMaterial3D
				var mnm: String = bm.resource_name.to_lower()
				var dup := bm.duplicate() as BaseMaterial3D
				var touched: bool = false
				if mnm.contains("framelivery"):
					if _flake_shader != null:
						var sm_f := ShaderMaterial.new()
						sm_f.shader = _flake_shader
						sm_f.set_shader_parameter("albedo_tex", bm.albedo_texture if bm.albedo_texture != null else _white_tex)
						sm_f.set_shader_parameter("albedo_tint", bm.albedo_color)
						if _metal_nrm != null:
							sm_f.set_shader_parameter("micro_normal", _metal_nrm)
						if _mud_alb != null:
							sm_f.set_shader_parameter("mud_albedo", _mud_alb)
						sm_f.set_shader_parameter("metallic_base", 0.50)
						sm_f.set_shader_parameter("roughness_base", 0.22)
						sm_f.set_shader_parameter("flake_strength", 0.30)
						mi.set_surface_override_material(si, sm_f)
						count += 1
						continue
					dup.metallic = 0.42
					dup.roughness = 0.28
					dup.clearcoat_enabled = true
					dup.clearcoat = 0.82
					dup.clearcoat_roughness = 0.12
					if _metal_nrm != null:
						dup.normal_enabled = true
						dup.normal_texture = _metal_nrm
						dup.normal_scale = 0.14
					touched = true
				elif mnm.contains("mattecarbon"):
					dup.metallic = 0.16
					dup.roughness = 0.38
					dup.clearcoat_enabled = true
					dup.clearcoat = 0.42
					dup.clearcoat_roughness = 0.22
					if _fabric_nrm != null:
						dup.normal_enabled = true
						dup.normal_texture = _fabric_nrm
						dup.normal_scale = 0.32
						dup.uv1_scale = Vector3(18.0, 18.0, 1.0)
					touched = true
				elif mnm.contains("rotorsteel") or mnm.contains("cncsilver"):
					dup.metallic = 0.96
					dup.roughness = 0.20
					if _metal_nrm != null:
						dup.normal_enabled = true
						dup.normal_texture = _metal_nrm
						dup.normal_scale = 0.24
						dup.uv1_scale = Vector3(8.0, 8.0, 1.0)
					if _metal_rgh != null:
						dup.roughness_texture = _metal_rgh
					touched = true
				elif mnm.contains("dlcstanchion"):
					dup.albedo_color = Color(0.84, 0.66, 0.30)
					dup.metallic = 0.96
					dup.roughness = 0.09
					dup.clearcoat_enabled = true
					dup.clearcoat = 0.72
					dup.clearcoat_roughness = 0.04
					touched = true
				elif mnm.contains("coilanodized") or mnm.contains("dialanodized") or mnm.contains("darkanodized") or mnm.contains("lockring"):
					dup.metallic = 0.88
					dup.roughness = 0.24
					if mnm.contains("dialanodized"):
						dup.emission_enabled = true
						dup.emission = Color("#38BDF8")
						dup.emission_energy_multiplier = 2.1
					touched = true
				elif mnm.contains("tireknobby") or mnm.contains("wheelsidewall") or mnm.contains("rubbergrip"):
					dup.metallic = 0.0
					dup.roughness = 0.88
					if dup is StandardMaterial3D:
						(dup as StandardMaterial3D).metallic_specular = 0.22
					if _fabric_nrm != null:
						dup.normal_enabled = true
						dup.normal_texture = _fabric_nrm
						dup.normal_scale = 0.18
						dup.uv1_scale = Vector3(10.0, 10.0, 1.0)
					touched = true
				elif mnm.contains("saddleaccent"):
					dup.metallic = 0.0
					dup.roughness = 0.78
					if _fabric_nrm != null:
						dup.normal_enabled = true
						dup.normal_texture = _fabric_nrm
						dup.normal_scale = 0.26
						dup.uv1_scale = Vector3(12.0, 12.0, 1.0)
					touched = true
				if touched:
					mi.set_surface_override_material(si, dup)
					count += 1
	for ch in node.get_children():
		count += _walk_bike(ch)
	return count
