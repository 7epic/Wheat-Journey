class_name CinemaAtmosphereBuilder
extends Node3D
## 《麦穗之旅》电影级手绘大气导演（丁达尔体积光束 + 高空滑翔飞鸟群 + 阳光浮尘金点）
## 零玩法耦合，完全跟随 RoadStreamer / 基准场景的四季与人生时光天光自动联动。

var _sunbeam_root: Node3D
var _sunbeam_mats: Array[ShaderMaterial] = []
var _sunbeam_base_intensities: Array[float] = []

var _bird_flock_root: Node3D
var _bird_nodes: Array[Node3D] = []
var _bird_offsets: Array[Vector3] = []
var _hero_flock_root: Node3D
var _hero_bird_nodes: Array[Node3D] = []
var _hero_bird_offsets: Array[Vector3] = []
var _flock_time: float = 0.0

var _motes_particles: GPUParticles3D
var _motes_draw_mat: StandardMaterial3D


func setup(registry: AssetRegistry) -> void:
	_build_sunbeams(registry)
	_build_bird_flock(registry)
	_build_sun_motes()


func _process(delta: float) -> void:
	_flock_time += delta
	# 1. 远景高空飞鸟群（天际山峦与远云前盘旋，营造空间纵深）
	if _bird_flock_root != null and not _bird_nodes.is_empty():
		var t := _flock_time * 0.13
		var cx := sin(t) * 32.0
		var cz := -64.0 + sin(t * 2.0) * 12.0
		var cy := 15.6 + sin(t * 1.4) * 1.8
		var next_t := t + 0.04
		var nx := sin(next_t) * 32.0
		var nz := -64.0 + sin(next_t * 2.0) * 12.0
		var ny := 15.6 + sin(next_t * 1.4) * 1.8
		var heading := Vector3(nx - cx, ny - cy, nz - cz).normalized()
		var yaw := atan2(heading.x, heading.z)
		var bank := clampf(-cos(t) * 0.24, -0.30, 0.30)
		_bird_flock_root.position = Vector3(cx, cy, cz)
		_bird_flock_root.rotation = Vector3(0.0, yaw, bank)
		for i in range(_bird_nodes.size()):
			var bn := _bird_nodes[i]
			var bo: Vector3 = _bird_offsets[i]
			var bob := sin(_flock_time * 1.3 + float(i) * 1.1) * 0.28
			bn.position = bo + Vector3(0.0, bob, 0.0)

	# 2. 中景主角飞鸟群（在镜头中上方蓝天白云间清晰掠过，Z: -24..-38m, Y: 8.8..12.4m）
	if _hero_flock_root != null and not _hero_bird_nodes.is_empty():
		var ht := _flock_time * 0.19 + 0.85
		var hx := sin(ht) * 21.0
		var hz := -31.0 + cos(ht * 1.5) * 7.0
		var hy := 10.6 + sin(ht * 1.2 + 0.6) * 1.8
		var h_next := ht + 0.04
		var hnx := sin(h_next) * 21.0
		var hnz := -31.0 + cos(h_next * 1.5) * 7.0
		var hny := 10.6 + sin(h_next * 1.2 + 0.6) * 1.8
		var h_head := Vector3(hnx - hx, hny - hy, hnz - hz).normalized()
		var h_yaw := atan2(h_head.x, h_head.z)
		var h_pitch := clampf(-h_head.y * 0.42, -0.25, 0.25)
		var h_bank := clampf(-cos(ht) * 0.30, -0.36, 0.36)
		_hero_flock_root.position = Vector3(hx, hy, hz)
		_hero_flock_root.rotation = Vector3(h_pitch, h_yaw, h_bank)
		for j in range(_hero_bird_nodes.size()):
			var hbn := _hero_bird_nodes[j]
			var hbo: Vector3 = _hero_bird_offsets[j]
			var h_bob := sin(_flock_time * 1.65 + float(j) * 1.35) * 0.24
			var h_sway := cos(_flock_time * 0.95 + float(j) * 1.7) * 0.22
			hbn.position = hbo + Vector3(h_sway, h_bob, 0.0)


func apply_lighting(sun_dir: Vector3, sun_col: Color, season_idx: int, twilight_t: float) -> void:
	# 1. 丁达尔光束方向与季节/人生暮光色温联动
	var beam_col := sun_col.lerp(Color(1.0, 0.90, 0.64), 0.38)
	var season_mult := 1.0
	match season_idx % 4:
		0: # 春：清柔晨光
			beam_col = beam_col.lerp(Color(1.0, 0.96, 0.82), 0.35)
			season_mult = 0.96
		1: # 夏：丰润蜜金阳光
			beam_col = beam_col.lerp(Color(1.0, 0.92, 0.66), 0.35)
			season_mult = 1.15
		2: # 秋：琥珀金斜阳
			beam_col = beam_col.lerp(Color(1.0, 0.84, 0.56), 0.42)
			season_mult = 1.22
		3: # 冬：冷暖交织银白微光
			beam_col = beam_col.lerp(Color(0.90, 0.94, 1.0), 0.45)
			season_mult = 0.72

	if twilight_t > 0.01:
		beam_col = beam_col.lerp(Color(1.0, 0.74, 0.44), twilight_t * 0.55)
		season_mult *= (1.0 + twilight_t * 0.25)

	for i in range(_sunbeam_mats.size()):
		var sm := _sunbeam_mats[i]
		sm.set_shader_parameter("beam_color", beam_col)
		sm.set_shader_parameter("beam_intensity", _sunbeam_base_intensities[i] * season_mult)

	# 沿太阳照射方向倾斜光束
	if _sunbeam_root != null:
		var tilt_x := clampf(-sun_dir.z * 0.38, -0.45, 0.45)
		var tilt_z := clampf(sun_dir.x * 0.42, -0.50, 0.50)
		for child in _sunbeam_root.get_children():
			if child is Node3D:
				(child as Node3D).rotation = Vector3(tilt_x, (child as Node3D).rotation.y, tilt_z)

	# 2. 阳光金尘粒子色温联动
	if _motes_draw_mat != null:
		var mote_col := beam_col
		mote_col.a = 0.68 if (season_idx % 4 != 3) else 0.42
		_motes_draw_mat.albedo_color = mote_col


func _build_sunbeams(registry: AssetRegistry) -> void:
	_sunbeam_root = Node3D.new()
	_sunbeam_root.name = "VolumetricSunbeams"
	add_child(_sunbeam_root)

	if registry.sunbeam_shader == null:
		return

	# [位置, 宽(m), 高(m), 基础强度, 种子]
	var beam_specs := [
		[Vector3(-9.5, 11.5, -24.0), 7.5, 26.0, 0.16, 1.2],
		[Vector3(8.5, 12.5, -32.0), 9.0, 28.0, 0.18, 4.7],
		[Vector3(-15.0, 14.0, -46.0), 11.5, 32.0, 0.20, 9.3],
		[Vector3(4.0, 15.0, -54.0), 12.0, 34.0, 0.19, 14.8],
		[Vector3(19.0, 14.5, -62.0), 11.0, 32.0, 0.17, 21.4],
		[Vector3(-6.0, 16.5, -76.0), 14.5, 36.0, 0.16, 28.6],
	]

	for idx in range(beam_specs.size()):
		var bs = beam_specs[idx]
		var pivot := Node3D.new()
		pivot.name = "Sunbeam_%02d" % idx
		pivot.position = bs[0]
		pivot.rotation.y = float(idx) * 0.42 - 0.5
		_sunbeam_root.add_child(pivot)

		var mat := ShaderMaterial.new()
		mat.shader = registry.sunbeam_shader
		mat.set_shader_parameter("beam_intensity", float(bs[3]))
		mat.set_shader_parameter("seed_offset", float(bs[4]))
		mat.set_shader_parameter("shimmer_speed", 0.24 + float(idx % 3) * 0.05)
		_sunbeam_mats.append(mat)
		_sunbeam_base_intensities.append(float(bs[3]))

		# 双交叉光片构成柔和体积光柱，任意视角都不露硬边
		for k in range(2):
			var q := QuadMesh.new()
			q.size = Vector2(float(bs[1]), float(bs[2]))
			var mi := MeshInstance3D.new()
			mi.mesh = q
			mi.material_override = mat
			mi.rotation.y = float(k) * (PI * 0.36)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 12.0
			pivot.add_child(mi)


func _build_bird_flock(registry: AssetRegistry) -> void:
	_bird_flock_root = Node3D.new()
	_bird_flock_root.name = "SoaringBirdFlock"
	_bird_flock_root.position = Vector3(-8.0, 15.5, -68.0)
	add_child(_bird_flock_root)

	var bird_mesh := _make_stylized_bird_mesh()
	# 自然错落的高空散群飞鸟（高低疏密不对称，彻底消除等距排队纸飞机感）
	_bird_offsets = [
		Vector3(0.0, 0.8, 0.0),
		Vector3(-3.2, 1.5, -2.4),
		Vector3(2.9, -0.4, -3.1),
		Vector3(-6.1, 0.3, -5.8),
		Vector3(5.4, 1.8, -6.2),
		Vector3(-1.8, -1.1, -7.4),
	]

	for i in range(_bird_offsets.size()):
		var mi := MeshInstance3D.new()
		mi.name = "SoaringBird_%02d" % i
		mi.mesh = bird_mesh
		mi.position = _bird_offsets[i]
		var sc := 0.58 + 0.18 * (1.0 - float(i) / 6.0)
		mi.scale = Vector3(sc, sc, sc)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if registry.bird_flock_shader != null:
			var bm := ShaderMaterial.new()
			bm.shader = registry.bird_flock_shader
			bm.set_shader_parameter("flap_speed", 5.2 + float(i % 3) * 0.65)
			bm.set_shader_parameter("flap_amp", 0.38)
			bm.set_shader_parameter("phase_offset", float(i) * 2.15)
			bm.set_shader_parameter("bird_body_color", Color(0.98, 0.96, 0.92))
			bm.set_shader_parameter("bird_wingtip_color", Color(0.18, 0.22, 0.38))
			mi.material_override = bm
		else:
			mi.material_override = registry.make_flat_mat(Color(0.95, 0.94, 0.90), 0.85, 0.25)
		_bird_flock_root.add_child(mi)
		_bird_nodes.append(mi)

	# 中景悠然滑翔白鹭/飞燕群（5 只轻盈舒展错落分布，大小克制优雅不抢镜）
	_hero_flock_root = Node3D.new()
	_hero_flock_root.name = "HeroBirdFlock"
	_hero_flock_root.position = Vector3(6.0, 11.4, -34.0)
	add_child(_hero_flock_root)
	_hero_bird_offsets = [
		Vector3(0.0, 0.9, 0.0),
		Vector3(-3.4, 0.1, -2.5),
		Vector3(2.8, 1.6, -3.2),
		Vector3(-5.8, -0.8, -5.6),
		Vector3(1.6, -0.6, -6.9),
	]
	for j in range(_hero_bird_offsets.size()):
		var hmi := MeshInstance3D.new()
		hmi.name = "HeroBird_%02d" % j
		hmi.mesh = bird_mesh
		hmi.position = _hero_bird_offsets[j]
		var hsc := 0.56 + 0.20 * (1.0 - float(j) / 5.0)
		hmi.scale = Vector3(hsc, hsc, hsc)
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if registry.bird_flock_shader != null:
			var hbm := ShaderMaterial.new()
			hbm.shader = registry.bird_flock_shader
			hbm.set_shader_parameter("flap_speed", 5.6 + float(j % 4) * 0.55)
			hbm.set_shader_parameter("flap_amp", 0.40)
			hbm.set_shader_parameter("phase_offset", float(j) * 2.37 + 0.9)
			hbm.set_shader_parameter("bird_body_color", Color(0.98, 0.96, 0.92))
			hbm.set_shader_parameter("bird_wingtip_color", Color(0.16, 0.20, 0.36))
			hmi.material_override = hbm
		else:
			hmi.material_override = registry.make_flat_mat(Color(0.96, 0.94, 0.88), 0.85, 0.20)
		_hero_flock_root.add_child(hmi)
		_hero_bird_nodes.append(hmi)


func _build_sun_motes() -> void:
	_motes_particles = GPUParticles3D.new()
	_motes_particles.name = "GoldenSunMotes"
	_motes_particles.position = Vector3(0.0, 2.8, -9.0)
	_motes_particles.amount = 44
	_motes_particles.lifetime = 6.2
	_motes_particles.preprocess = 3.5
	_motes_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes_particles.visibility_aabb = AABB(Vector3(-18, -5, -24), Vector3(36, 14, 36))

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(13.0, 3.6, 16.0)
	proc.direction = Vector3(0.25, 0.15, 0.10)
	proc.spread = 55.0
	proc.initial_velocity_min = 0.08
	proc.initial_velocity_max = 0.26
	proc.gravity = Vector3(0.04, 0.03, 0.02)
	proc.turbulence_enabled = true
	proc.turbulence_noise_strength = 0.22
	proc.turbulence_noise_scale = 1.8
	proc.scale_min = 0.45
	proc.scale_max = 1.35

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.95, 0.78, 0.0),
		Color(1.0, 0.94, 0.74, 0.72),
		Color(1.0, 0.92, 0.70, 0.58),
		Color(1.0, 0.95, 0.80, 0.0),
	])
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	proc.color_ramp = grad_tex
	_motes_particles.process_material = proc

	var qm := QuadMesh.new()
	qm.size = Vector2(0.085, 0.085)
	_motes_draw_mat = StandardMaterial3D.new()
	_motes_draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_motes_draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_motes_draw_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_motes_draw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_motes_draw_mat.vertex_color_use_as_albedo = true
	_motes_draw_mat.albedo_texture = _make_soft_dot_texture(20)
	_motes_draw_mat.albedo_color = Color(1.0, 0.92, 0.68, 0.68)
	qm.material = _motes_draw_mat
	_motes_particles.draw_pass_1 = qm
	add_child(_motes_particles)


static func _make_stylized_bird_mesh() -> ArrayMesh:
	# 舒展优雅的剪影海鸥/白鹭双翼（沿 +Z 飞行，双翼沿 ±X 展宽约 1.6m）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var nose := Vector3(0.0, 0.02, 0.42)
	var neck := Vector3(0.0, 0.04, 0.14)
	var tail_l := Vector3(-0.14, 0.0, -0.44)
	var tail_r := Vector3(0.14, 0.0, -0.44)

	var w_mid_l := Vector3(-0.46, 0.09, 0.04)
	var w_mid_r := Vector3(0.46, 0.09, 0.04)
	var w_tip_l := Vector3(-0.92, 0.02, -0.18)
	var w_tip_r := Vector3(0.92, 0.02, -0.18)
	var w_back_l := Vector3(-0.38, 0.02, -0.18)
	var w_back_r := Vector3(0.38, 0.02, -0.18)

	# 躯干与尾羽
	st.add_vertex(nose); st.add_vertex(w_back_r); st.add_vertex(w_back_l)
	st.add_vertex(w_back_l); st.add_vertex(w_back_r); st.add_vertex(tail_r)
	st.add_vertex(w_back_l); st.add_vertex(tail_r); st.add_vertex(tail_l)

	# 左翼（内翼 + 翼尖）
	st.add_vertex(neck); st.add_vertex(w_back_l); st.add_vertex(w_mid_l)
	st.add_vertex(w_mid_l); st.add_vertex(w_back_l); st.add_vertex(w_tip_l)

	# 右翼（内翼 + 翼尖）
	st.add_vertex(neck); st.add_vertex(w_mid_r); st.add_vertex(w_back_r)
	st.add_vertex(w_mid_r); st.add_vertex(w_tip_r); st.add_vertex(w_back_r)

	st.generate_normals()
	return st.commit()


static func _make_soft_dot_texture(size_px: int) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var half := float(size_px) * 0.5
	for y in range(size_px):
		for x in range(size_px):
			var u := (float(x) + 0.5 - half) / half
			var v := (float(y) + 0.5 - half) / half
			var r := sqrt(u * u + v * v)
			var a := clampf(1.0 - smoothstep(0.15, 1.0, r), 0.0, 1.0)
			a = a * a
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)
