class_name WheelSurfaceVFX
extends Node3D

## Soft-radial GPU particle roost emitters mounted at FrontAxleSocket & RearAxleSocket.
## Shares ONE material + QuadMesh + GradientTexture2D across both wheels (Intel Iris Xe friendly!)
## and aligns emitter rotation to bike heading so spray always shoots backward away from tires.

var _front_em: GPUParticles3D
var _rear_em: GPUParticles3D
var _clod_em: GPUParticles3D
var _smoke_em: GPUParticles3D
var _shared_mat: StandardMaterial3D
var _shared_quad: QuadMesh
var _smoke_mat: StandardMaterial3D
var _smoke_quad: QuadMesh
var _clod_mat: StandardMaterial3D
var _clod_mesh: BoxMesh
var _trail_mi: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trail_mat: StandardMaterial3D
var _trail_pts: Array[Vector3] = []
var _trail_rgt: Array[Vector3] = []
var _trail_timer: float = 0.0
const TRAIL_MAX_PTS: int = 44
var _bike_driver: BikeRigDriver
var _last_vfx_kind: String = ""

func _ready() -> void:
	_shared_mat = StandardMaterial3D.new()
	_shared_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shared_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 0.56), Color(1, 1, 1, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(0.5, 0.0)
	gtex.width = 64
	gtex.height = 64
	_shared_mat.albedo_texture = gtex

	_shared_quad = QuadMesh.new()
	_shared_quad.size = Vector2(0.18, 0.18)
	_shared_quad.material = _shared_mat

	_front_em = _make_emitter("FrontRoost")
	_rear_em = _make_emitter("RearRoost")
	add_child(_front_em)
	add_child(_rear_em)

	# Rear-wheel opaque dirt/mud clod burst (matches realistic roost kick-up behind knobby tire!)
	_clod_mat = StandardMaterial3D.new()
	_clod_mat.albedo_color = Color(0.26, 0.19, 0.13, 1.0)
	_clod_mat.roughness = 0.94
	_clod_mesh = BoxMesh.new()
	_clod_mesh.size = Vector3(0.036, 0.028, 0.042)
	_clod_mesh.material = _clod_mat
	_clod_em = GPUParticles3D.new()
	_clod_em.name = "RearClods"
	_clod_em.amount = 64
	_clod_em.lifetime = 0.44
	_clod_em.local_coords = false
	_clod_em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cpm := ParticleProcessMaterial.new()
	cpm.direction = Vector3(0.0, 0.58, -1.0).normalized()
	cpm.spread = 22.0
	cpm.initial_velocity_min = 2.6
	cpm.initial_velocity_max = 6.2
	cpm.gravity = Vector3(0.0, -14.5, 0.0)
	cpm.scale_min = 0.55
	cpm.scale_max = 1.45
	_clod_em.process_material = cpm
	_clod_em.draw_pass_1 = _clod_mesh
	_clod_em.emitting = false
	add_child(_clod_em)

	# Volumetric Tire Drift / Hard-Brake Smoke billowing puffs (shared radial gradient, Iris Xe friendly!)
	_smoke_mat = StandardMaterial3D.new()
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_smoke_mat.albedo_texture = gtex
	_smoke_mat.albedo_color = Color(0.84, 0.82, 0.78, 0.34)
	_smoke_quad = QuadMesh.new()
	_smoke_quad.size = Vector2(0.58, 0.58)
	_smoke_quad.material = _smoke_mat
	_smoke_em = GPUParticles3D.new()
	_smoke_em.name = "RearDriftSmoke"
	_smoke_em.amount = 48
	_smoke_em.lifetime = 0.88
	_smoke_em.local_coords = false
	_smoke_em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spm := ParticleProcessMaterial.new()
	spm.direction = Vector3(0.0, 0.35, -1.0).normalized()
	spm.spread = 32.0
	spm.initial_velocity_min = 0.8
	spm.initial_velocity_max = 2.4
	spm.gravity = Vector3(0.0, 1.2, 0.0) # gentle rising volumetric plume!
	spm.scale_min = 0.65
	spm.scale_max = 1.95
	_smoke_em.process_material = spm
	_smoke_em.draw_pass_1 = _smoke_quad
	_smoke_em.emitting = false
	add_child(_smoke_em)

	# 3D Rear Tire Ribbon Trail Renderer (zero per-frame heap allocation via reusable ImmediateMesh)
	_trail_mesh = ImmediateMesh.new()
	_trail_mat = StandardMaterial3D.new()
	_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail_mat.albedo_color = Color(0.20, 0.14, 0.09, 0.42)
	_trail_mi = MeshInstance3D.new()
	_trail_mi.name = "RearTireTrailRibbon"
	_trail_mi.mesh = _trail_mesh
	_trail_mi.material_override = _trail_mat
	_trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_mi.top_level = true
	_trail_mi.visible = false
	add_child(_trail_mi)

func set_quality_particle_budget(count: int) -> void:
	var c: int = maxi(48, count)
	if _front_em != null:
		_front_em.amount = c
	if _rear_em != null:
		_rear_em.amount = c
	if _clod_em != null:
		_clod_em.amount = maxi(28, int(c * 0.45))
	if _smoke_em != null:
		_smoke_em.amount = maxi(24, int(c * 0.35))

func bind_bike(driver: BikeRigDriver) -> void:
	_bike_driver = driver

func _make_emitter(nm: String) -> GPUParticles3D:
	var em := GPUParticles3D.new()
	em.name = nm
	em.amount = 140
	em.lifetime = 0.52
	em.local_coords = false
	em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 0.50, -1.0).normalized()
	pm.spread = 26.0
	pm.initial_velocity_min = 1.6
	pm.initial_velocity_max = 4.2
	pm.gravity = Vector3(0.0, -8.5, 0.0)
	em.process_material = pm
	em.draw_pass_1 = _shared_quad
	em.emitting = false
	return em

func update_vfx(speed_mps: float, grounded_f: bool, grounded_r: bool, slip_norm: float, vfx_kind: String) -> void:
	if _bike_driver == null:
		return
	if vfx_kind != _last_vfx_kind:
		_last_vfx_kind = vfx_kind
		var col := Color(0.68, 0.58, 0.44, 0.44) # dry_dust
		var c_col := Color(0.32, 0.25, 0.18, 1.0)
		if vfx_kind == "wet_mud":
			col = Color(0.24, 0.17, 0.11, 0.68)
			c_col = Color(0.18, 0.12, 0.08, 1.0)
		elif vfx_kind == "water_puddle":
			col = Color(0.76, 0.84, 0.94, 0.56)
			c_col = Color(0.55, 0.66, 0.78, 1.0)
		elif vfx_kind == "snow":
			col = Color(0.95, 0.97, 1.0, 0.72)
			c_col = Color(0.90, 0.94, 0.98, 1.0)
		_shared_mat.albedo_color = col
		if _clod_mat != null:
			_clod_mat.albedo_color = c_col

	var emit_ok: bool = speed_mps > 4.5 or slip_norm > 0.30
	var b_rot: Basis = _bike_driver.global_transform.basis.orthonormalized()
	var rear_p: Vector3 = _bike_driver.get_socket_world_pos(_bike_driver.rear_axle_socket) + Vector3(0.0, -0.32, 0.0)
	_front_em.global_transform = Transform3D(b_rot, _bike_driver.get_socket_world_pos(_bike_driver.front_axle_socket) + Vector3(0.0, -0.32, 0.0))
	_rear_em.global_transform = Transform3D(b_rot, rear_p)
	_front_em.emitting = emit_ok and grounded_f
	_rear_em.emitting = emit_ok and grounded_r
	if _clod_em != null:
		_clod_em.global_transform = Transform3D(b_rot, rear_p)
		_clod_em.emitting = (speed_mps > 6.5 or slip_norm > 0.25) and grounded_r
	if _smoke_em != null:
		_smoke_em.global_transform = Transform3D(b_rot, rear_p + Vector3(0.0, 0.12, 0.0))
		_smoke_em.emitting = grounded_r and ((slip_norm > 0.42 and speed_mps > 3.5) or (vfx_kind == "dry_dust" and speed_mps > 12.5))
		if vfx_kind == "snow":
			_smoke_mat.albedo_color = Color(0.95, 0.97, 1.0, 0.44)
		elif vfx_kind == "wet_mud":
			_smoke_mat.albedo_color = Color(0.36, 0.28, 0.22, 0.36)
		else:
			_smoke_mat.albedo_color = Color(0.76, 0.68, 0.56, 0.34)
	_update_trail_ribbon(rear_p, b_rot.x, grounded_r and (speed_mps > 4.0 or slip_norm > 0.35), vfx_kind, slip_norm)

func _update_trail_ribbon(rear_p: Vector3, right_v: Vector3, active: bool, vfx_kind: String, slip_norm: float) -> void:
	if _trail_mesh == null:
		return
	_trail_timer += get_process_delta_time()
	if _trail_timer < 0.045:
		return # Rebuild ImmediateMesh strictly at 22 Hz (3x lower CPU/GPU upload cost!)
	_trail_timer = 0.0
	if active:
		_trail_pts.append(rear_p + Vector3(0.0, 0.03, 0.0))
		_trail_rgt.append(right_v.normalized() * (0.09 + slip_norm * 0.08))
		if _trail_pts.size() > TRAIL_MAX_PTS:
			_trail_pts.pop_front()
			_trail_rgt.pop_front()
	elif not _trail_pts.is_empty():
		_trail_pts.pop_front()
		_trail_rgt.pop_front()
	else:
		return
	_trail_mesh.clear_surfaces()
	var n: int = _trail_pts.size()
	if n < 2:
		if _trail_mi != null:
			_trail_mi.visible = false
		return
	var base_c := Color(0.24, 0.17, 0.11, 0.42)
	if vfx_kind == "snow":
		base_c = Color(0.68, 0.76, 0.86, 0.45)
	elif vfx_kind == "wet_mud":
		base_c = Color(0.14, 0.09, 0.06, 0.52)
	_trail_mat.albedo_color = base_c
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _trail_mat)
	for i in range(n):
		var u: float = float(i) / float(n - 1)
		_trail_mesh.surface_set_color(Color(1.0, 1.0, 1.0, u))
		_trail_mesh.surface_add_vertex(_trail_pts[i] - _trail_rgt[i])
		_trail_mesh.surface_add_vertex(_trail_pts[i] + _trail_rgt[i])
	_trail_mesh.surface_end()
	if _trail_mi != null:
		_trail_mi.visible = true
