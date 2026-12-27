class_name BikeRigDriver
extends Node3D

## Drives any upgraded V2 Downhill Race Bike (BIKE-001..BIKE-006) 11-bone rig with exact
## BoneAttachment3D rider contact sockets converted from asset_manifest.json.
## Shared glTF bike frame: +X = Left, -X = Right, +Y = Up, +Z = Forward.
## Mount inside a VisualPivot rotated PI around Y inside a standard Godot -Z-forward physics body!

const BIKE_SLUGS: PackedStringArray = [
	"BIKE-001_pessi_penlassino",
	"BIKE-002_shahi_padnan",
	"BIKE-003_tassi_junior",
	"BIKE-004_samira_samiri",
	"BIKE-005_anito_papareo",
	"BIKE-006_rijlo_puff",
]

static var _scene_cache: Dictionary = {}

var bike_slug: String = ""
var manifest: Dictionary = {}
var model_root: Node3D
var skeleton: Skeleton3D

# Bone indices
var _b_root: int = -1
var _b_frame: int = -1
var _b_fork_steer: int = -1
var _b_fork_lower: int = -1
var _b_wheel_front: int = -1
var _b_swingarm: int = -1
var _b_rocker: int = -1
var _b_wheel_rear: int = -1
var _b_crankset: int = -1
var _b_pedal_l: int = -1
var _b_pedal_r: int = -1

# Cached rest transforms
var _rest_fork_lower_pos: Vector3 = Vector3.ZERO
var _rest_quats: Dictionary = {}

# Live BoneAttachment3D rider contact sockets (move automatically with steer/suspension/pedaling!)
var grip_socket_l: Marker3D
var grip_socket_r: Marker3D
var pedal_socket_l: Marker3D
var pedal_socket_r: Marker3D
var saddle_socket: Marker3D
var front_axle_socket: Marker3D
var rear_axle_socket: Marker3D
var bb_socket: Marker3D

var _bone_attachments: Array[BoneAttachment3D] = []
var _blur_mat_f: ShaderMaterial
var _blur_mat_r: ShaderMaterial
var _last_wheel_rad_f: float = 0.0
var _spin_blur_01: float = 0.0
const SPIN_BLUR_SHADER := "res://shaders/wheel_spin_blur.gdshader"

# Current mechanical telemetry
var steer_rad: float = 0.0
var front_comp_m: float = 0.0
var rear_comp_ratio: float = 0.0
var front_wheel_rad: float = 0.0
var rear_wheel_rad: float = 0.0
var crank_rad: float = 0.0

static func _get_packed(res_path: String) -> PackedScene:
	if _scene_cache.has(res_path):
		return _scene_cache[res_path]
	if ResourceLoader.exists(res_path):
		var ps := load(res_path) as PackedScene
		if ps != null:
			_scene_cache[res_path] = ps
			return ps
	return null

static func _blender_to_bike_local(arr: Array) -> Vector3:
	return Vector3(float(arr[0]), float(arr[2]), -float(arr[1]))

func load_bike(slug: String, use_lod1: bool = false, lod_level: int = -1) -> bool:
	bike_slug = slug
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	skeleton = null
	_rest_quats.clear()
	_bone_attachments.clear()
	manifest.clear()

	var base_dir := "res://assets/bikes/%s/" % slug
	var man_path := base_dir + "asset_manifest.json"
	if FileAccess.file_exists(man_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(man_path))
		if parsed is Dictionary:
			manifest = parsed

	var eff_lod: int = lod_level if lod_level >= 0 else (1 if use_lod1 else 0)
	var glb_path: String = base_dir + slug + (".glb" if eff_lod == 0 else ("_lod2.glb" if eff_lod == 2 else "_lod1.glb"))
	if not ResourceLoader.exists(glb_path) and eff_lod == 2:
		glb_path = base_dir + slug + "_lod1.glb"
	if not ResourceLoader.exists(glb_path):
		glb_path = base_dir + slug + ".glb"
	var ps := _get_packed(glb_path)
	if ps == null:
		push_error("BikeRigDriver: missing GLB for %s" % slug)
		return false
	model_root = ps.instantiate() as Node3D
	model_root.name = "BikeModel"
	add_child(model_root)
	var upg_b := RacerMaterialUpgrader.upgrade_bike_materials(model_root)
	set_meta("materials_upgraded", upg_b)
	set_meta("lod_level", eff_lod)
	if eff_lod == 0:
		const NO_SH := ["caliper", "chainguide", "cockpitcnc", "lockring", "hardware", "pivothw", "swingarmhw", "shockdials", "saddleaccent", "derailleur", "cassette", "mudguard", "hub", "rotor", "grips"]
		var s_stack: Array[Node] = [model_root]
		while not s_stack.is_empty():
			var sn: Node = s_stack.pop_back()
			if sn is MeshInstance3D:
				var low_nm: String = sn.name.to_lower()
				for tok in NO_SH:
					if low_nm.contains(tok):
						(sn as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						break
			for ch in sn.get_children():
				s_stack.append(ch)

	skeleton = _find_skeleton(model_root)
	if skeleton == null:
		push_error("BikeRigDriver: no Skeleton3D found inside %s" % slug)
		return false

	_b_root = skeleton.find_bone("root")
	_b_frame = skeleton.find_bone("frame")
	_b_fork_steer = skeleton.find_bone("fork_steer")
	_b_fork_lower = skeleton.find_bone("fork_lower")
	_b_wheel_front = skeleton.find_bone("wheel_front")
	_b_swingarm = skeleton.find_bone("swingarm")
	_b_rocker = skeleton.find_bone("rocker_link")
	_b_wheel_rear = skeleton.find_bone("wheel_rear")
	_b_crankset = skeleton.find_bone("crankset")
	_b_pedal_l = skeleton.find_bone("pedal_l")
	_b_pedal_r = skeleton.find_bone("pedal_r")

	for bi in [_b_root, _b_frame, _b_fork_steer, _b_fork_lower, _b_wheel_front, _b_swingarm, _b_rocker, _b_wheel_rear, _b_crankset, _b_pedal_l, _b_pedal_r]:
		var idx: int = int(bi)
		if idx >= 0:
			_rest_quats[idx] = skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
	if _b_fork_lower >= 0:
		_rest_fork_lower_pos = skeleton.get_bone_rest(_b_fork_lower).origin

	_build_bone_sockets()
	apply_mechanical_state(0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	return true

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch in node.get_children():
		var f := _find_skeleton(ch)
		if f != null:
			return f
	return null

func _attach_socket_on_bone(bone_name: String, sock_name: String, bike_local_pos: Vector3) -> Marker3D:
	var b_idx: int = skeleton.find_bone(bone_name)
	var ba := BoneAttachment3D.new()
	ba.name = "BA_" + sock_name
	ba.bone_name = bone_name
	skeleton.add_child(ba)
	ba.on_skeleton_update()
	_bone_attachments.append(ba)
	var m := Marker3D.new()
	m.name = sock_name
	ba.add_child(m)
	# Convert bike-local position (at rest) into bone-attachment local space!
	var bone_g: Transform3D = skeleton.get_bone_global_rest(b_idx) if b_idx >= 0 else Transform3D.IDENTITY
	m.transform = Transform3D(Basis.IDENTITY, bone_g.affine_inverse() * bike_local_pos)
	return m

func _build_bone_sockets() -> void:
	var socks: Dictionary = manifest.get("stage3_rider_sockets_blender", {})
	var gl := _blender_to_bike_local(socks.get("grip_l", [0.3333, -0.2686, 1.0641]))
	var gr := _blender_to_bike_local(socks.get("grip_r", [-0.3333, -0.2686, 1.0641]))
	var pl := _blender_to_bike_local(socks.get("pedal_l", [0.124, 0.35, 0.3494]))
	var pr := _blender_to_bike_local(socks.get("pedal_r", [-0.124, 0.02, 0.3494]))
	var st := _blender_to_bike_local(socks.get("saddle_top", [0.0, 0.34, 0.9214]))
	var bb := _blender_to_bike_local(socks.get("bb_center", [0.0, 0.185, 0.3494]))
	var fa := _blender_to_bike_local(socks.get("front_axle", [0.0, -0.64, 0.3594]))
	var ra := _blender_to_bike_local(socks.get("rear_axle", [0.0, 0.64, 0.3594]))

	grip_socket_l = _attach_socket_on_bone("fork_steer", "GripSocket_L", gl)
	grip_socket_r = _attach_socket_on_bone("fork_steer", "GripSocket_R", gr)
	pedal_socket_l = _attach_socket_on_bone("pedal_l", "PedalSocket_L", pl)
	pedal_socket_r = _attach_socket_on_bone("pedal_r", "PedalSocket_R", pr)
	saddle_socket = _attach_socket_on_bone("frame", "SaddleSocket", st)
	bb_socket = _attach_socket_on_bone("frame", "BBSocket", bb)
	front_axle_socket = _attach_socket_on_bone("fork_lower", "FrontAxleSocket", fa)
	rear_axle_socket = _attach_socket_on_bone("swingarm", "RearAxleSocket", ra)
	_attach_wheel_blur_disc(front_axle_socket, "FrontBlurDisc", true)
	_attach_wheel_blur_disc(rear_axle_socket, "RearBlurDisc", false)
	_attach_contact_shadow_blob()

func _attach_contact_shadow_blob() -> void:
	if get_node_or_null("ContactShadowBlob") != null:
		return
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.0, 0.0, 0.0, 0.42), Color(0.0, 0.0, 0.0, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(0.5, 0.0)
	gtex.width = 64
	gtex.height = 64
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = gtex
	sm.render_priority = -1
	var qm := QuadMesh.new()
	qm.size = Vector2(0.95, 2.05)
	var blob := MeshInstance3D.new()
	blob.name = "ContactShadowBlob"
	blob.mesh = qm
	blob.material_override = sm
	blob.position = Vector3(0.0, 0.025, 0.0)
	blob.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blob)

func _attach_wheel_blur_disc(sock: Marker3D, nm: String, is_front: bool) -> void:
	if sock == null or not ResourceLoader.exists(SPIN_BLUR_SHADER):
		return
	var mi := MeshInstance3D.new()
	mi.name = nm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.70, 0.70)
	mi.mesh = qm
	mi.rotation = Vector3(0.0, PI * 0.5, 0.0) # YZ wheel plane!
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = load(SPIN_BLUR_SHADER) as Shader
	sm.set_shader_parameter("spin_intensity", 0.0)
	mi.material_override = sm
	sock.add_child(mi)
	if is_front:
		_blur_mat_f = sm
	else:
		_blur_mat_r = sm

func _set_local_rot(bone_idx: int, axis: Vector3, angle: float) -> void:
	if bone_idx < 0 or not _rest_quats.has(bone_idx):
		return
	var rest_q: Quaternion = _rest_quats[bone_idx]
	skeleton.set_bone_pose_rotation(bone_idx, rest_q * Quaternion(axis, angle))

func apply_mechanical_state(
	p_steer_rad: float,
	p_front_comp_m: float,
	p_rear_comp_ratio: float,
	p_front_wheel_rad: float,
	p_rear_wheel_rad: float,
	p_crank_rad: float
) -> void:
	if skeleton == null:
		return
	steer_rad = clampf(p_steer_rad, -0.58, 0.58)
	front_comp_m = clampf(p_front_comp_m, 0.0, 0.20)
	rear_comp_ratio = clampf(p_rear_comp_ratio, 0.0, 1.0)
	front_wheel_rad = p_front_wheel_rad
	rear_wheel_rad = p_rear_wheel_rad
	crank_rad = p_crank_rad

	# Authoritative verified local bone axes from BIKE-001 GLB inspection:
	_set_local_rot(_b_fork_steer, Vector3.UP, steer_rad)
	if _b_fork_lower >= 0:
		skeleton.set_bone_pose_position(_b_fork_lower, _rest_fork_lower_pos + Vector3(0.0, front_comp_m, 0.0))
	_set_local_rot(_b_wheel_front, Vector3.RIGHT, -front_wheel_rad)
	_set_local_rot(_b_swingarm, Vector3.RIGHT, -rear_comp_ratio * 0.34)
	_set_local_rot(_b_rocker, Vector3.RIGHT, rear_comp_ratio * 0.36)
	_set_local_rot(_b_wheel_rear, Vector3.RIGHT, rear_wheel_rad)
	_set_local_rot(_b_crankset, Vector3.UP, -crank_rad)
	_set_local_rot(_b_pedal_l, Vector3.UP, -crank_rad)
	_set_local_rot(_b_pedal_r, Vector3.UP, crank_rad)
	for ba in _bone_attachments:
		if is_instance_valid(ba):
			ba.on_skeleton_update()
	var dw: float = absf(p_front_wheel_rad - _last_wheel_rad_f)
	_last_wheel_rad_f = p_front_wheel_rad
	var est_kmh: float = (dw / 0.0166) * 0.36 * 3.6
	_spin_blur_01 = lerpf(_spin_blur_01, clampf((est_kmh - 24.0) / 48.0, 0.0, 1.0), 0.25)
	if _blur_mat_f != null:
		_blur_mat_f.set_shader_parameter("spin_intensity", _spin_blur_01)
		_blur_mat_f.set_shader_parameter("wheel_phase", p_front_wheel_rad)
	if _blur_mat_r != null:
		_blur_mat_r.set_shader_parameter("spin_intensity", _spin_blur_01)
		_blur_mat_r.set_shader_parameter("wheel_phase", p_rear_wheel_rad)

func get_socket_world_pos(sock: Marker3D) -> Vector3:
	return sock.global_position if sock != null else global_position
