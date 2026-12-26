class_name CampfireBuilder
extends RefCounted
## 《麦穗之旅》手绘水粉绘本风 · 高精度 3D 路边篝火营地构建器
## 纯 Godot 原生 SurfaceTool 有机雕塑网格 + 手绘水粉 Shader + 动态火焰/余烬 Shader + 4 层粒子氛围
## 保留 RoadsideCampfire / FlamePivot / FireLight 稳定节点契约，100% 兼容现有点击与摇曳动画。

const RUG_SHADER_PATH := "res://assets/shaders/stylized_woven_rug.gdshader"
const HEARTH_RUG_TEX  := "res://assets/textures/campfire_rug_hearth_v1.png"
const HEARTH_RUG_NRM  := "res://assets/textures/campfire_rug_hearth_normal_v1.png"
const KILIM_RUG_TEX   := "res://assets/textures/campfire_rug_kilim_v1.png"
const KILIM_RUG_NRM   := "res://assets/textures/campfire_rug_kilim_normal_v1.png"


static func build(registry: AssetRegistry) -> Node3D:
	var root := Node3D.new()
	root.name = "RoadsideCampfire"

	# 1. 手绘水粉材质体系（自动挂载工程水粉笔触/木纹/法线贴图，缺 Shader 时优雅回退）
	var dirt_mat := _make_painterly_mat(registry, Color(0.56, 0.47, 0.36), 0.96, 0.55, 0.26, 0.14, false, true)
	var stone_mat := _make_painterly_mat(registry, Color(0.62, 0.58, 0.53), 0.92, 0.90, 0.32, 0.22, false, true)
	var bark_mat := _make_painterly_mat(registry, Color(0.46, 0.32, 0.21), 0.93, 0.85, 0.36, 0.24, true, true)
	var split_wood_mat := _make_painterly_mat(registry, Color(0.76, 0.62, 0.44), 0.90, 0.80, 0.26, 0.14, true, false)
	var rope_mat := _make_painterly_mat(registry, Color(0.72, 0.60, 0.40), 0.94, 1.4, 0.28, 0.18, false, false)
	var cloth_mat := _make_painterly_mat(registry, Color(0.74, 0.44, 0.31), 0.92, 1.2, 0.24, 0.12, false, false)
	var blanket_mat := _make_painterly_mat(registry, Color(0.36, 0.49, 0.52), 0.92, 1.2, 0.24, 0.12, false, false)
	var ceramic_mat := _make_painterly_mat(registry, Color(0.78, 0.68, 0.54), 0.72, 1.1, 0.18, 0.08, false, false)
	var iron_mat := _make_iron_mat(Color(0.18, 0.18, 0.20), 0.52, 0.65)
	var brass_mat := _make_iron_mat(Color(0.68, 0.52, 0.26), 0.42, 0.72)
	var stew_mat := registry.make_flat_mat(Color(0.76, 0.44, 0.18), 0.28, 0.18)
	var lantern_glass_mat := registry.make_flat_mat(Color(1.0, 0.86, 0.48), 0.20, 2.8)

	var moss_mat := _make_painterly_mat(registry, Color(0.45, 0.58, 0.34), 0.94, 1.3, 0.28, 0.16, false, false)
	var canvas_mat := _make_canvas_mat(registry, Color(0.91, 0.86, 0.75))
	var ember_mat := _make_ember_mat(registry)
	var hearth_rug_mat := _make_rug_material(HEARTH_RUG_TEX, HEARTH_RUG_NRM, true, Color(1.0, 1.0, 1.0))
	var shelter_rug_mat := _make_rug_material(KILIM_RUG_TEX, KILIM_RUG_NRM, false, Color(0.98, 0.98, 1.0))
	var tea_rug_mat := _make_rug_material(KILIM_RUG_TEX, KILIM_RUG_NRM, false, Color(1.05, 1.00, 0.92))

	# 2. 旅人手织麦穗纹羊毛主环毯（中心精确留出火塘石圈孔位，落地时自动逐顶点随坡贴合地形绝不悬空！）
	var hearth_rug := MeshInstance3D.new()
	hearth_rug.name = "CampfireHearthRug"
	hearth_rug.mesh = _build_hearth_rug_mesh(0.86, 2.58, null, Callable())
	hearth_rug.material_override = hearth_rug_mat
	hearth_rug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(hearth_rug)

	var glow_disc := MeshInstance3D.new()
	glow_disc.name = "CampGroundGlow"
	var gq := QuadMesh.new()
	gq.size = Vector2(3.6, 3.6)
	glow_disc.mesh = gq
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	gmat.albedo_texture = _make_soft_circle_texture(48)
	gmat.albedo_color = Color(1.0, 0.50, 0.14, 0.26)
	glow_disc.material_override = gmat
	glow_disc.position = Vector3(0.0, 0.062, 0.0)
	glow_disc.rotation.x = -PI * 0.5
	glow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow_disc)

	var ember_bed := MeshInstance3D.new()
	ember_bed.name = "EmberCoalBed"
	ember_bed.mesh = _make_ember_bed_mesh(0.74, 0.16)
	ember_bed.material_override = ember_mat
	ember_bed.position = Vector3(0.0, 0.03, 0.0)
	root.add_child(ember_bed)

	# 3. 14 块有机雕刻河卵石火圈 + 外缘散落碎石与贴石青苔草簇
	var ring_root := Node3D.new()
	ring_root.name = "StoneRing"
	root.add_child(ring_root)
	var stone_count := 14
	for i in range(stone_count):
		var fi := float(i)
		var ang := fi * TAU / float(stone_count) + 0.08 * sin(fi * 2.7)
		var rad := 0.86 + 0.06 * cos(fi * 1.9 + 0.5)
		var rx := 0.19 + 0.055 * (0.5 + 0.5 * sin(fi * 3.1))
		var ry := 0.13 + 0.045 * (0.5 + 0.5 * cos(fi * 2.3))
		var rz := 0.17 + 0.05 * (0.5 + 0.5 * sin(fi * 1.7 + 1.1))
		var stone := MeshInstance3D.new()
		stone.mesh = _make_sculpted_rock_mesh(rx, ry, rz, i * 17 + 3)
		stone.material_override = stone_mat
		stone.position = Vector3(cos(ang) * rad, ry * 0.52, sin(ang) * rad)
		stone.rotation = Vector3(0.10 * sin(fi * 2.1), -ang + 0.25 * cos(fi * 1.4), 0.08 * cos(fi * 3.3))
		ring_root.add_child(stone)

		# 石缝外侧小碎卵石，自然压在主环毯内圈皮质包边上
		var peb_ang := ang + 0.22
		var peb_rad := rad + 0.16 + 0.05 * sin(fi * 4.3)
		var peb := MeshInstance3D.new()
		peb.mesh = _make_sculpted_rock_mesh(0.065, 0.042, 0.058, i * 29 + 11)
		peb.material_override = stone_mat
		peb.position = Vector3(cos(peb_ang) * peb_rad, 0.045, sin(peb_ang) * peb_rad)
		peb.rotation = Vector3(0.0, fi * 1.7, 0.0)
		ring_root.add_child(peb)

	# 4. 7 根有机交叉燃柴 + 8 块立体暗红裂纹炭块
	var logs_root := Node3D.new()
	logs_root.name = "BurningLogs"
	root.add_child(logs_root)
	for i in range(7):
		var fi := float(i)
		var ang := fi * TAU / 7.0 + 0.18 * sin(fi * 2.3)
		var len_m := 0.88 + 0.14 * (0.5 + 0.5 * cos(fi * 2.9))
		var r_base := 0.062 + 0.014 * float(i % 3)
		var log_mi := MeshInstance3D.new()
		log_mi.mesh = _make_organic_log_mesh(r_base, r_base * 0.78, len_m, i * 31 + 7, true)
		log_mi.material_override = bark_mat
		var base_dist := 0.52 + 0.07 * sin(fi * 1.7)
		var p_start := Vector3(cos(ang) * base_dist, 0.08, sin(ang) * base_dist)
		var p_tip := Vector3(-cos(ang) * 0.10, 0.36 + 0.05 * float(i % 2), -sin(ang) * 0.10)
		_place_between(log_mi, p_start, p_tip)
		logs_root.add_child(log_mi)

	for ci in range(8):
		var cf := float(ci)
		var cang := cf * TAU / 8.0 + 0.45
		var crad := 0.16 + 0.20 * (0.5 + 0.5 * sin(cf * 2.9))
		var coal := MeshInstance3D.new()
		coal.mesh = _make_sculpted_rock_mesh(0.085, 0.055, 0.070, 700 + ci * 13)
		coal.material_override = ember_mat
		coal.position = Vector3(cos(cang) * crad, 0.095 + 0.025 * float(ci % 2), sin(cang) * crad)
		coal.rotation = Vector3(0.2 * sin(cf), cf * 1.3, 0.2 * cos(cf))
		logs_root.add_child(coal)

	# 5. 多层手绘动态立体火焰（保留 FlamePivot 兼容 RoadStreamer.animate_campfires）
	var flame_pivot := Node3D.new()
	flame_pivot.name = "FlamePivot"
	flame_pivot.position = Vector3(0.0, 0.12, 0.0)
	root.add_child(flame_pivot)
	_build_stylized_flames(flame_pivot, registry)

	# 6. 原木三脚架 + 顶部麻绳捆扎 + 逐环铁链 + 旋转成型铸铁炖锅与浓汤食材+木勺
	_build_tripod_and_cauldron(root, bark_mat, split_wood_mat, rope_mat, iron_mat, stew_mat, registry)

	# 7. 旅人营地生活陈设（原木长凳+毛毯、劈柴堆+树桩、手织茶布垫与茶具、路边暖光提灯架、帆布避风棚+手织基里姆睡毯）
	_build_camp_furniture(root, bark_mat, split_wood_mat, stone_mat, tea_rug_mat, blanket_mat, ceramic_mat, iron_mat, brass_mat, lantern_glass_mat)
	_build_traveler_shelter(root, bark_mat, rope_mat, canvas_mat, blanket_mat, shelter_rug_mat)

	# 8. 多层 GPU 粒子氛围（上升火星、袅袅炊烟、炖锅热气）
	_build_campfire_particles(root)

	# 9. 主篝火摇曳暖光（保留 FireLight 兼容 RoadStreamer.animate_campfires）
	var fire_light := OmniLight3D.new()
	fire_light.name = "FireLight"
	fire_light.light_color = Color(1.0, 0.64, 0.28)
	fire_light.light_energy = 2.85
	fire_light.omni_range = 11.5
	fire_light.omni_attenuation = 1.45
	fire_light.position = Vector3(0.0, 1.15, 0.0)
	root.add_child(fire_light)

	return root


static func _build_stylized_flames(flame_pivot: Node3D, registry: AssetRegistry) -> void:
	# [偏移, 底半径, 高度, Y旋转, 倾斜X, 倾斜Z, 种子, 速度, 摆幅, 亮度, 透明度]
	var tongues := [
		# 核心主焰（亮奶油黄芯）
		[Vector3(0.0, 0.0, 0.0), 0.24, 0.72, 0.0, 0.0, 0.0, 1.2, 3.1, 0.08, 2.35, 0.96],
		# 中层包裹焰
		[Vector3(0.02, -0.02, -0.01), 0.34, 0.96, 1.1, 0.04, -0.03, 5.7, 2.6, 0.12, 1.95, 0.90],
		# 3 簇错落跳动外火舌
		[Vector3(-0.14, -0.03, 0.09), 0.20, 0.68, 2.3, 0.14, 0.16, 11.4, 3.3, 0.15, 1.80, 0.84],
		[Vector3(0.15, -0.02, 0.07), 0.19, 0.64, 4.1, 0.12, -0.15, 17.8, 3.0, 0.14, 1.78, 0.82],
		[Vector3(-0.04, -0.02, -0.14), 0.21, 0.74, 5.2, -0.15, 0.06, 23.5, 2.8, 0.15, 1.82, 0.84],
	]

	for idx in range(tongues.size()):
		var t = tongues[idx]
		var mi := MeshInstance3D.new()
		mi.name = "FlameTongue_%02d" % idx
		mi.mesh = _make_flame_tongue_mesh(float(t[1]), float(t[2]), idx * 13 + 5)
		mi.position = t[0]
		mi.rotation = Vector3(float(t[4]), float(t[3]), float(t[5]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		if registry.campfire_flame_shader != null:
			var sm := ShaderMaterial.new()
			sm.shader = registry.campfire_flame_shader
			sm.set_shader_parameter("seed_offset", float(t[6]))
			sm.set_shader_parameter("flame_speed", float(t[7]))
			sm.set_shader_parameter("sway_strength", float(t[8]))
			sm.set_shader_parameter("emission_boost", float(t[9]))
			sm.set_shader_parameter("layer_alpha", float(t[10]))
			if idx == 0:
				sm.set_shader_parameter("core_color", Color(1.0, 0.99, 0.84))
				sm.set_shader_parameter("mid_color", Color(1.0, 0.76, 0.26))
				sm.set_shader_parameter("outer_color", Color(1.0, 0.44, 0.10))
			mi.material_override = sm
		else:
			mi.material_override = registry.make_flat_mat(Color(1.0, 0.62, 0.16), 0.25, 2.4)

		flame_pivot.add_child(mi)

	# 焰心叠加高亮暖白光核，提升暗处火焰通透感
	var core_glow := MeshInstance3D.new()
	core_glow.name = "FlameCoreGlow"
	var cgq := QuadMesh.new()
	cgq.size = Vector2(0.58, 0.72)
	core_glow.mesh = cgq
	var cg_mat := StandardMaterial3D.new()
	cg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cg_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	cg_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	cg_mat.albedo_texture = _make_soft_circle_texture(32)
	cg_mat.albedo_color = Color(1.0, 0.82, 0.36, 0.42)
	core_glow.material_override = cg_mat
	core_glow.position = Vector3(0.0, 0.34, 0.0)
	core_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame_pivot.add_child(core_glow)


static func _build_tripod_and_cauldron(root: Node3D, bark_mat: Material, split_wood_mat: Material, rope_mat: Material, iron_mat: Material, stew_mat: Material, registry: AssetRegistry) -> void:
	var tripod := Node3D.new()
	tripod.name = "CookingTripod"
	root.add_child(tripod)

	var apex := Vector3(0.0, 1.72, 0.0)
	for i in range(3):
		var ang := float(i) * TAU / 3.0 + 0.35
		var foot := Vector3(cos(ang) * 0.98, -0.04, sin(ang) * 0.98)
		var over_top := apex + (apex - foot).normalized() * 0.22
		var pole := MeshInstance3D.new()
		pole.mesh = _make_organic_log_mesh(0.044, 0.030, foot.distance_to(over_top), 101 + i * 19, false)
		pole.material_override = bark_mat
		_place_between(pole, foot, over_top)
		tripod.add_child(pole)

	# 顶部麻绳捆扎结（3 圈交叉厚绳环）
	for r_i in range(3):
		var tie := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.048
		tm.outer_radius = 0.088
		tm.rings = 14
		tm.ring_segments = 8
		tie.mesh = tm
		tie.material_override = rope_mat
		tie.position = apex + Vector3(0.0, -0.05 + float(r_i) * 0.035, 0.0)
		tie.rotation = Vector3(0.22 * float(r_i - 1), float(r_i) * 1.1, 0.18 * float(1 - r_i))
		tripod.add_child(tie)

	# 垂挂逐环锻铁链条
	var chain_top_y := 1.62
	var link_count := 8
	for l_i in range(link_count):
		var link := MeshInstance3D.new()
		var lm := TorusMesh.new()
		lm.inner_radius = 0.016
		lm.outer_radius = 0.029
		lm.rings = 10
		lm.ring_segments = 6
		link.mesh = lm
		link.material_override = iron_mat
		link.position = Vector3(0.0, chain_top_y - float(l_i) * 0.058, 0.0)
		link.scale = Vector3(0.75, 1.35, 0.75)
		link.rotation = Vector3(PI * 0.5, float(l_i % 2) * PI * 0.5, 0.0)
		tripod.add_child(link)

	# 铸铁炖锅（旋转成型圆润鼓腹 + 卷边锅沿 + 双耳 + 弧形提梁 + 浓汤）
	var pot_y := 0.82
	var pot := MeshInstance3D.new()
	pot.name = "CastIronCauldron"
	pot.mesh = _make_cauldron_mesh(0.29, 0.30)
	pot.material_override = iron_mat
	pot.position = Vector3(0.0, pot_y, 0.0)
	tripod.add_child(pot)

	# 锅内温暖炖汤表面 + 浮汤食材（胡萝卜块、土豆块、蘑菇）与斜插木汤勺
	var stew := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.215
	sm.bottom_radius = 0.215
	sm.height = 0.02
	sm.radial_segments = 18
	stew.mesh = sm
	stew.material_override = stew_mat
	stew.position = Vector3(0.0, pot_y + 0.22, 0.0)
	tripod.add_child(stew)

	var carrot_mat := registry.make_flat_mat(Color(0.92, 0.44, 0.16), 0.38)
	var potato_mat := registry.make_flat_mat(Color(0.92, 0.84, 0.62), 0.45)
	var herb_mat := registry.make_flat_mat(Color(0.32, 0.56, 0.26), 0.50)
	var chunk_specs := [
		[Vector3(-0.08, pot_y + 0.232, 0.05), Vector3(0.042, 0.022, 0.038), carrot_mat],
		[Vector3(0.09, pot_y + 0.232, -0.04), Vector3(0.048, 0.024, 0.042), potato_mat],
		[Vector3(-0.02, pot_y + 0.232, -0.10), Vector3(0.040, 0.020, 0.036), carrot_mat],
		[Vector3(0.05, pot_y + 0.232, 0.09), Vector3(0.046, 0.022, 0.040), potato_mat],
		[Vector3(-0.11, pot_y + 0.233, -0.05), Vector3(0.034, 0.012, 0.028), herb_mat],
		[Vector3(0.01, pot_y + 0.233, 0.01), Vector3(0.030, 0.012, 0.026), herb_mat],
	]
	for cs in chunk_specs:
		var bit := MeshInstance3D.new()
		var bm := SphereMesh.new()
		bm.radius = 0.5
		bm.height = 1.0
		bm.radial_segments = 8
		bm.rings = 4
		bit.mesh = bm
		bit.scale = cs[1]
		bit.position = cs[0]
		bit.material_override = cs[2]
		tripod.add_child(bit)

	var ladle_handle := MeshInstance3D.new()
	var lhm := CylinderMesh.new()
	lhm.top_radius = 0.011
	lhm.bottom_radius = 0.009
	lhm.height = 0.34
	lhm.radial_segments = 6
	ladle_handle.mesh = lhm
	ladle_handle.material_override = split_wood_mat
	_place_between(ladle_handle, Vector3(0.02, pot_y + 0.16, -0.02), Vector3(0.24, pot_y + 0.42, 0.14))
	tripod.add_child(ladle_handle)

	# 双侧锅耳与弧形铁提梁
	for sx in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		var em := TorusMesh.new()
		em.inner_radius = 0.020
		em.outer_radius = 0.036
		em.rings = 10
		em.ring_segments = 6
		ear.mesh = em
		ear.material_override = iron_mat
		ear.position = Vector3(sx * 0.245, pot_y + 0.245, 0.0)
		ear.rotation = Vector3(0.0, PI * 0.5, 0.0)
		tripod.add_child(ear)

	var handle := MeshInstance3D.new()
	handle.mesh = _make_arc_tube_mesh(0.25, 0.014, 14)
	handle.material_override = iron_mat
	handle.position = Vector3(0.0, pot_y + 0.245, 0.0)
	tripod.add_child(handle)


static func _build_camp_furniture(
	root: Node3D,
	bark_mat: Material,
	split_wood_mat: Material,
	stone_mat: Material,
	cloth_mat: Material,
	blanket_mat: Material,
	ceramic_mat: Material,
	iron_mat: Material,
	brass_mat: Material,
	lantern_glass_mat: Material
) -> void:
	# A. 左侧原木长凳（两块垫石 + 粗糙原木横梁 + 搭挂折叠毛毯；长边正对篝火便于坐下）
	var bench_root := Node3D.new()
	bench_root.name = "LogBench"
	bench_root.position = Vector3(-1.62, 0.0, 0.62)
	bench_root.rotation.y = -1.20
	root.add_child(bench_root)

	for sx in [-0.66, 0.66]:
		var prop_stone := MeshInstance3D.new()
		prop_stone.mesh = _make_sculpted_rock_mesh(0.18, 0.14, 0.20, 300 + int(sx * 10.0))
		prop_stone.material_override = stone_mat
		prop_stone.position = Vector3(sx, 0.09, 0.0)
		bench_root.add_child(prop_stone)

	var bench_log := MeshInstance3D.new()
	bench_log.mesh = _make_organic_log_mesh(0.20, 0.18, 1.85, 311, false)
	bench_log.material_override = bark_mat
	_place_between(bench_log, Vector3(-0.92, 0.28, 0.0), Vector3(0.92, 0.28, 0.0))
	bench_root.add_child(bench_log)

	# 搭在长凳外端的柔和折叠毛毯（留出中段座位供主角与旅伴并肩而坐）
	var folded := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(0.42, 0.09, 0.34)
	folded.mesh = fb
	folded.material_override = blanket_mat
	folded.position = Vector3(0.72, 0.45, 0.0)
	folded.rotation = Vector3(0.04, 0.08, -0.03)
	bench_root.add_child(folded)

	# B. 右侧备用劈柴堆 + 砍柴矮树桩
	var stack_root := Node3D.new()
	stack_root.name = "FirewoodStack"
	stack_root.position = Vector3(0.32, 0.0, 2.18)
	stack_root.rotation.y = -0.32
	root.add_child(stack_root)

	var stack_offsets := [
		Vector3(-0.18, 0.07, 0.0), Vector3(0.0, 0.07, 0.02), Vector3(0.18, 0.07, -0.01),
		Vector3(-0.09, 0.19, 0.01), Vector3(0.10, 0.19, -0.01),
		Vector3(0.01, 0.30, 0.0),
	]
	for si in range(stack_offsets.size()):
		var piece := MeshInstance3D.new()
		piece.mesh = _make_organic_log_mesh(0.068, 0.062, 0.72, 400 + si * 11, false)
		piece.material_override = split_wood_mat if (si % 2 == 1) else bark_mat
		var off: Vector3 = stack_offsets[si]
		_place_between(piece, off + Vector3(0.0, 0.0, -0.36), off + Vector3(0.0, 0.0, 0.36))
		stack_root.add_child(piece)

	# 旁侧砍柴树桩
	var stump := MeshInstance3D.new()
	stump.mesh = _make_organic_log_mesh(0.24, 0.21, 0.44, 488, false)
	stump.material_override = bark_mat
	stump.position = Vector3(-0.48, 0.20, 0.14)
	stack_root.add_child(stump)
	var stump_top := MeshInstance3D.new()
	var stm := CylinderMesh.new()
	stm.top_radius = 0.20
	stm.bottom_radius = 0.205
	stm.height = 0.025
	stm.radial_segments = 14
	stump_top.mesh = stm
	stump_top.material_override = split_wood_mat
	stump_top.position = Vector3(-0.48, 0.42, 0.14)
	stack_root.add_child(stump_top)

	# C. 旅人歇脚手作橡木茶盘 + 陶土茶壶与两只小陶杯（稳坐于主环毯之上，与手织麦穗主毯和谐叠搭零视觉打架）
	var tea_root := Node3D.new()
	tea_root.name = "TravelerTeaCorner"
	tea_root.position = Vector3(-0.42, 0.03, 1.44)
	tea_root.rotation.y = 0.22
	root.add_child(tea_root)

	var tea_tray := Node3D.new()
	tea_tray.name = "TeaWoodTray"
	tea_tray.position = Vector3(0.0, 0.042, 0.0)
	tea_root.add_child(tea_tray)

	var tray_base := MeshInstance3D.new()
	var tbm := CylinderMesh.new()
	tbm.top_radius = 0.34
	tbm.bottom_radius = 0.31
	tbm.height = 0.026
	tbm.radial_segments = 18
	tray_base.mesh = tbm
	tray_base.scale = Vector3(1.16, 1.0, 0.84)
	tray_base.material_override = split_wood_mat
	tea_tray.add_child(tray_base)

	var tray_rim := MeshInstance3D.new()
	var trm := TorusMesh.new()
	trm.inner_radius = 0.315
	trm.outer_radius = 0.348
	trm.rings = 20
	trm.ring_segments = 8
	tray_rim.mesh = trm
	tray_rim.scale = Vector3(1.16, 0.72, 0.84)
	tray_rim.position = Vector3(0.0, 0.018, 0.0)
	tray_rim.material_override = bark_mat
	tea_tray.add_child(tray_rim)

	# 陶土茶壶（球腹 + 壶盖 + 盖钮 + 壶嘴 + 弧形壶把，稳立于橡木茶盘表面）
	var pot_pos := Vector3(-0.12, 0.056, -0.04)
	var pot_body := MeshInstance3D.new()
	pot_body.mesh = _make_cauldron_mesh(0.11, 0.14)
	pot_body.material_override = ceramic_mat
	pot_body.position = pot_pos
	tea_root.add_child(pot_body)
	var pot_lid := MeshInstance3D.new()
	var lidm := SphereMesh.new()
	lidm.radius = 0.075
	lidm.height = 0.06
	lidm.radial_segments = 12
	lidm.rings = 6
	pot_lid.mesh = lidm
	pot_lid.material_override = ceramic_mat
	pot_lid.position = pot_pos + Vector3(0.0, 0.140, 0.0)
	tea_root.add_child(pot_lid)
	var lid_knob := MeshInstance3D.new()
	var knm := SphereMesh.new()
	knm.radius = 0.018
	knm.height = 0.032
	knm.radial_segments = 8
	knm.rings = 4
	lid_knob.mesh = knm
	lid_knob.material_override = ceramic_mat
	lid_knob.position = pot_pos + Vector3(0.0, 0.178, 0.0)
	tea_root.add_child(lid_knob)
	var spout := MeshInstance3D.new()
	var spm := CylinderMesh.new()
	spm.top_radius = 0.012
	spm.bottom_radius = 0.024
	spm.height = 0.11
	spm.radial_segments = 8
	spout.mesh = spm
	spout.material_override = ceramic_mat
	_place_between(spout, pot_pos + Vector3(0.08, 0.065, 0.0), pot_pos + Vector3(0.165, 0.125, 0.0))
	tea_root.add_child(spout)
	var tea_handle := MeshInstance3D.new()
	tea_handle.mesh = _make_arc_tube_mesh(0.056, 0.010, 10)
	tea_handle.material_override = ceramic_mat
	tea_handle.position = pot_pos + Vector3(-0.095, 0.078, 0.0)
	tea_handle.rotation = Vector3(0.0, 0.0, PI * 0.5)
	tea_root.add_child(tea_handle)

	# 两只小陶杯
	for ci in range(2):
		var cup := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.044
		cm.bottom_radius = 0.034
		cm.height = 0.072
		cm.radial_segments = 10
		cup.mesh = cm
		cup.material_override = ceramic_mat
		cup.position = Vector3(0.11 + float(ci) * 0.13, 0.092, 0.04 - float(ci) * 0.10)
		tea_root.add_child(cup)

	# D. 营地入口木桩挂灯（提升远景辨识度与绘本温馨氛围）
	var post_root := Node3D.new()
	post_root.name = "CampLanternPost"
	post_root.position = Vector3(-1.38, 0.0, -1.05)
	post_root.rotation.y = 0.48
	root.add_child(post_root)

	var main_post := MeshInstance3D.new()
	main_post.mesh = _make_organic_log_mesh(0.062, 0.050, 1.78, 520, false)
	main_post.material_override = bark_mat
	_place_between(main_post, Vector3(0.0, -0.05, 0.0), Vector3(0.02, 1.72, 0.0))
	post_root.add_child(main_post)

	var cross_arm := MeshInstance3D.new()
	cross_arm.mesh = _make_organic_log_mesh(0.034, 0.028, 0.62, 533, false)
	cross_arm.material_override = bark_mat
	_place_between(cross_arm, Vector3(-0.08, 1.56, 0.0), Vector3(0.52, 1.62, 0.0))
	post_root.add_child(cross_arm)

	# 铜框暖光马灯
	var lantern := Node3D.new()
	lantern.position = Vector3(0.45, 1.36, 0.0)
	post_root.add_child(lantern)

	var l_top := MeshInstance3D.new()
	var ltm := CylinderMesh.new()
	ltm.top_radius = 0.035
	ltm.bottom_radius = 0.12
	ltm.height = 0.09
	ltm.radial_segments = 8
	l_top.mesh = ltm
	l_top.material_override = brass_mat
	l_top.position = Vector3(0.0, 0.15, 0.0)
	lantern.add_child(l_top)

	var l_glass := MeshInstance3D.new()
	var lgm := CylinderMesh.new()
	lgm.top_radius = 0.085
	lgm.bottom_radius = 0.075
	lgm.height = 0.19
	lgm.radial_segments = 8
	l_glass.mesh = lgm
	l_glass.material_override = lantern_glass_mat
	l_glass.position = Vector3(0.0, 0.02, 0.0)
	lantern.add_child(l_glass)

	var l_bot := MeshInstance3D.new()
	var lbm := CylinderMesh.new()
	lbm.top_radius = 0.105
	lbm.bottom_radius = 0.095
	lbm.height = 0.05
	lbm.radial_segments = 8
	l_bot.mesh = lbm
	l_bot.material_override = iron_mat
	l_bot.position = Vector3(0.0, -0.09, 0.0)
	lantern.add_child(l_bot)

	# 马灯 4 根黄铜护栏与吊环 + 局部暖黄灯晕
	for si in range(4):
		var sa := float(si) * PI * 0.5 + PI * 0.25
		var strut := MeshInstance3D.new()
		var stm_bar := CylinderMesh.new()
		stm_bar.top_radius = 0.007
		stm_bar.bottom_radius = 0.007
		stm_bar.height = 0.22
		stm_bar.radial_segments = 6
		strut.mesh = stm_bar
		strut.material_override = brass_mat
		strut.position = Vector3(cos(sa) * 0.095, 0.02, sin(sa) * 0.095)
		lantern.add_child(strut)

	var hook_ring := MeshInstance3D.new()
	var hrm := TorusMesh.new()
	hrm.inner_radius = 0.022
	hrm.outer_radius = 0.032
	hrm.rings = 10
	hrm.ring_segments = 6
	hook_ring.mesh = hrm
	hook_ring.material_override = iron_mat
	hook_ring.position = Vector3(0.0, 0.225, 0.0)
	hook_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	lantern.add_child(hook_ring)

	var lantern_light := OmniLight3D.new()
	lantern_light.name = "LanternLight"
	lantern_light.light_color = Color(1.0, 0.80, 0.44)
	lantern_light.light_energy = 1.15
	lantern_light.omni_range = 4.2
	lantern_light.omni_attenuation = 1.6
	lantern_light.position = Vector3(0.0, 0.02, 0.0)
	lantern.add_child(lantern_light)


static func _build_traveler_shelter(
	root: Node3D,
	bark_mat: Material,
	rope_mat: Material,
	canvas_mat: Material,
	blanket_mat: Material,
	cloth_mat: Material
) -> void:
	# E. 旅人帆布避风棚（坐落火塘后方，敞口面向篝火，形成温暖半围合营地轮廓）
	var shelter := Node3D.new()
	shelter.name = "TravelerShelter"
	shelter.position = Vector3(-0.35, 0.0, -2.18)
	shelter.rotation.y = 0.14
	root.add_child(shelter)

	var half_w := 0.92
	var front_z := 0.25
	var back_z := -0.78
	var ridge_y := 1.24
	var back_y := 0.22

	# 前方两根立柱 + 顶部横梁 + 后方矮木桩
	for sx in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		post.mesh = _make_organic_log_mesh(0.038, 0.032, ridge_y + 0.18, 610 + int(sx * 10.0), false)
		post.material_override = bark_mat
		_place_between(post, Vector3(sx * half_w, -0.06, front_z), Vector3(sx * half_w, ridge_y + 0.10, front_z))
		shelter.add_child(post)

		var rear_peg := MeshInstance3D.new()
		rear_peg.mesh = _make_organic_log_mesh(0.024, 0.018, 0.36, 630 + int(sx * 10.0), false)
		rear_peg.material_override = bark_mat
		_place_between(rear_peg, Vector3(sx * half_w, -0.06, back_z - 0.06), Vector3(sx * half_w, back_y + 0.06, back_z))
		shelter.add_child(rear_peg)

		# 前侧斜拉风绳与地钉
		var guy_peg_pos := Vector3(sx * (half_w + 0.36), 0.02, front_z + 0.42)
		var guy_line := MeshInstance3D.new()
		var glm := CylinderMesh.new()
		glm.top_radius = 0.006
		glm.bottom_radius = 0.006
		glm.height = Vector3(sx * half_w, ridge_y, front_z).distance_to(guy_peg_pos)
		glm.radial_segments = 5
		guy_line.mesh = glm
		guy_line.material_override = rope_mat
		_place_between(guy_line, Vector3(sx * half_w, ridge_y, front_z), guy_peg_pos)
		shelter.add_child(guy_line)

		var f_peg := MeshInstance3D.new()
		var fpm := CylinderMesh.new()
		fpm.top_radius = 0.014
		fpm.bottom_radius = 0.010
		fpm.height = 0.16
		fpm.radial_segments = 6
		f_peg.mesh = fpm
		f_peg.material_override = bark_mat
		_place_between(f_peg, guy_peg_pos + Vector3(0.0, -0.05, 0.0), guy_peg_pos + Vector3(sx * 0.04, 0.08, 0.04))
		shelter.add_child(f_peg)

	var ridge := MeshInstance3D.new()
	ridge.mesh = _make_organic_log_mesh(0.032, 0.030, half_w * 2.0 + 0.28, 655, false)
	ridge.material_override = bark_mat
	_place_between(ridge, Vector3(-half_w - 0.14, ridge_y, front_z), Vector3(half_w + 0.14, ridge_y, front_z))
	shelter.add_child(ridge)

	# 自然悬垂帆布棚顶（带悬链线弧度与双面可见织布质感）
	var tarp := MeshInstance3D.new()
	tarp.name = "CanvasTarp"
	tarp.mesh = _make_draped_canvas_mesh(half_w + 0.04, front_z, ridge_y + 0.015, back_z, back_y)
	tarp.material_override = canvas_mat
	shelter.add_child(tarp)

	# 棚下手织流苏基里姆睡毯 + 卷起的旅人睡袋（带两道捆绳）
	var ground_mat := MeshInstance3D.new()
	ground_mat.name = "ShelterWovenRug"
	ground_mat.mesh = _build_rect_rug_mesh(1.56, 0.96, 0.034, null, Callable())
	ground_mat.material_override = cloth_mat
	ground_mat.position = Vector3(0.0, 0.0, -0.22)
	ground_mat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shelter.add_child(ground_mat)

	var bedroll := MeshInstance3D.new()
	var brm := CylinderMesh.new()
	brm.top_radius = 0.125
	brm.bottom_radius = 0.130
	brm.height = 0.78
	brm.radial_segments = 14
	bedroll.mesh = brm
	bedroll.material_override = blanket_mat
	_place_between(bedroll, Vector3(-0.39, 0.155, -0.34), Vector3(0.39, 0.155, -0.34))
	shelter.add_child(bedroll)

	for rx in [-0.22, 0.22]:
		var strap := MeshInstance3D.new()
		var sm := TorusMesh.new()
		sm.inner_radius = 0.118
		sm.outer_radius = 0.136
		sm.rings = 14
		sm.ring_segments = 6
		strap.mesh = sm
		strap.material_override = rope_mat
		strap.position = Vector3(rx, 0.155, -0.34)
		strap.rotation = Vector3(0.0, 0.0, PI * 0.5)
		shelter.add_child(strap)


static func _build_campfire_particles(root: Node3D) -> void:
	var soft_dot_tex := _make_soft_circle_texture(24)

	# 1. 上升火星粒子（暖金橘色螺旋飘升）
	var sparks := GPUParticles3D.new()
	sparks.name = "EmberSparks"
	sparks.position = Vector3(0.0, 0.32, 0.0)
	sparks.amount = 36
	sparks.lifetime = 2.4
	sparks.preprocess = 1.2
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.visibility_aabb = AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3.0, 4.5, 3.0))

	var sp_proc := ParticleProcessMaterial.new()
	sp_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sp_proc.emission_sphere_radius = 0.28
	sp_proc.direction = Vector3(0.0, 1.0, 0.0)
	sp_proc.spread = 26.0
	sp_proc.initial_velocity_min = 0.65
	sp_proc.initial_velocity_max = 1.45
	sp_proc.gravity = Vector3(0.16, 0.28, 0.08)
	sp_proc.turbulence_enabled = true
	sp_proc.turbulence_noise_strength = 0.45
	sp_proc.turbulence_noise_scale = 2.2
	sp_proc.scale_min = 0.45
	sp_proc.scale_max = 1.15
	sp_proc.color = Color(1.0, 0.72, 0.24, 0.95)
	sparks.process_material = sp_proc

	var sp_quad := QuadMesh.new()
	sp_quad.size = Vector2(0.055, 0.055)
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sp_mat.albedo_texture = soft_dot_tex
	sp_mat.albedo_color = Color(1.0, 0.74, 0.28, 0.95)
	sp_mat.emission_enabled = true
	sp_mat.emission = Color(1.0, 0.62, 0.16)
	sp_mat.emission_energy_multiplier = 2.4
	sp_quad.material = sp_mat
	sparks.draw_pass_1 = sp_quad
	root.add_child(sparks)

	# 2. 袅袅手绘炊烟（柔白半透明烟团缓缓升散）
	var smoke := GPUParticles3D.new()
	smoke.name = "CampSmokePlume"
	smoke.position = Vector3(0.0, 1.05, 0.0)
	smoke.amount = 18
	smoke.lifetime = 4.6
	smoke.preprocess = 2.5
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.visibility_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5.0, 7.0, 5.0))

	var sm_proc := ParticleProcessMaterial.new()
	sm_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sm_proc.emission_sphere_radius = 0.22
	sm_proc.direction = Vector3(0.18, 1.0, 0.08)
	sm_proc.spread = 16.0
	sm_proc.initial_velocity_min = 0.55
	sm_proc.initial_velocity_max = 0.95
	sm_proc.gravity = Vector3(0.12, 0.08, 0.05)
	sm_proc.scale_min = 0.65
	sm_proc.scale_max = 1.65
	sm_proc.angular_velocity_min = -18.0
	sm_proc.angular_velocity_max = 18.0
	var sm_grad := Gradient.new()
	sm_grad.offsets = PackedFloat32Array([0.0, 0.22, 0.72, 1.0])
	sm_grad.colors = PackedColorArray([
		Color(0.86, 0.84, 0.80, 0.0),
		Color(0.88, 0.86, 0.84, 0.24),
		Color(0.90, 0.90, 0.92, 0.14),
		Color(0.92, 0.92, 0.94, 0.0),
	])
	var sm_grad_tex := GradientTexture1D.new()
	sm_grad_tex.gradient = sm_grad
	sm_proc.color_ramp = sm_grad_tex
	smoke.process_material = sm_proc

	var sm_quad := QuadMesh.new()
	sm_quad.size = Vector2(0.82, 0.82)
	var sm_mat := StandardMaterial3D.new()
	sm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm_mat.vertex_color_use_as_albedo = true
	sm_mat.albedo_texture = soft_dot_tex
	sm_quad.material = sm_mat
	smoke.draw_pass_1 = sm_quad
	root.add_child(smoke)

	# 3. 炖锅热气（轻柔白色水汽）
	var steam := GPUParticles3D.new()
	steam.name = "PotSteam"
	steam.position = Vector3(0.0, 1.08, 0.0)
	steam.amount = 10
	steam.lifetime = 1.9
	steam.preprocess = 1.0
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steam.visibility_aabb = AABB(Vector3(-0.8, -0.2, -0.8), Vector3(1.6, 2.2, 1.6))

	var st_proc := ParticleProcessMaterial.new()
	st_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	st_proc.emission_ring_radius = 0.14
	st_proc.emission_ring_inner_radius = 0.02
	st_proc.emission_ring_height = 0.03
	st_proc.direction = Vector3(0.05, 1.0, 0.02)
	st_proc.spread = 14.0
	st_proc.initial_velocity_min = 0.28
	st_proc.initial_velocity_max = 0.50
	st_proc.gravity = Vector3(0.04, 0.06, 0.02)
	st_proc.scale_min = 0.55
	st_proc.scale_max = 1.15
	var st_grad := Gradient.new()
	st_grad.offsets = PackedFloat32Array([0.0, 0.25, 0.80, 1.0])
	st_grad.colors = PackedColorArray([
		Color(1.0, 0.98, 0.94, 0.0),
		Color(1.0, 0.98, 0.95, 0.22),
		Color(1.0, 0.99, 0.96, 0.10),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var st_grad_tex := GradientTexture1D.new()
	st_grad_tex.gradient = st_grad
	st_proc.color_ramp = st_grad_tex
	steam.process_material = st_proc

	var st_quad := QuadMesh.new()
	st_quad.size = Vector2(0.28, 0.28)
	var st_mat := StandardMaterial3D.new()
	st_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	st_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	st_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	st_mat.vertex_color_use_as_albedo = true
	st_mat.albedo_texture = soft_dot_tex
	st_quad.material = st_mat
	steam.draw_pass_1 = st_quad
	root.add_child(steam)


# ======================== 材质辅助 ========================

static func _make_painterly_mat(registry: AssetRegistry, tint: Color, rough: float, scale: float, detail_str: float, nrm_depth: float, use_bark: bool, use_vc: bool = true) -> Material:
	if registry.solid_painterly_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = registry.solid_painterly_shader
		var dtex: Texture2D = registry.tex_bark_wood if (use_bark and registry.tex_bark_wood != null) else registry.tex_gouache_detail
		if dtex != null:
			sm.set_shader_parameter("detail_tex", dtex)
		if registry.tex_gouache_normal != null:
			sm.set_shader_parameter("normal_tex", registry.tex_gouache_normal)
		sm.set_shader_parameter("base_tint", tint)
		sm.set_shader_parameter("triplanar_scale", scale)
		sm.set_shader_parameter("detail_strength", detail_str)
		sm.set_shader_parameter("normal_depth", nrm_depth)
		sm.set_shader_parameter("roughness_val", rough)
		sm.set_shader_parameter("use_vertex_color", 1.0 if use_vc else 0.0)
		return sm
	return registry.make_flat_mat(tint, rough)


static func _make_iron_mat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	return m


static func _make_ember_mat(registry: AssetRegistry) -> Material:
	if registry.campfire_embers_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = registry.campfire_embers_shader
		sm.set_shader_parameter("ember_radius", 0.68)
		sm.set_shader_parameter("pulse_speed", 1.75)
		sm.set_shader_parameter("glow_strength", 2.85)
		return sm
	return registry.make_flat_mat(Color(1.0, 0.38, 0.08), 0.35, 2.2)


static func _make_canvas_mat(_registry: AssetRegistry, tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.94
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	return m


static func _make_rug_material(albedo_path: String, normal_path: String, is_circular: bool, tint: Color) -> Material:
	var tex_alb: Texture2D = load(albedo_path) as Texture2D if ResourceLoader.exists(albedo_path) else null
	var tex_nrm: Texture2D = load(normal_path) as Texture2D if ResourceLoader.exists(normal_path) else null
	var sh: Shader = load(RUG_SHADER_PATH) as Shader if ResourceLoader.exists(RUG_SHADER_PATH) else null
	if sh != null and tex_alb != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("rug_albedo_tex", tex_alb)
		if tex_nrm != null:
			sm.set_shader_parameter("rug_normal_tex", tex_nrm)
		sm.set_shader_parameter("tint_color", tint)
		sm.set_shader_parameter("is_circular_hearth", 1.0 if is_circular else 0.0)
		sm.set_shader_parameter("normal_depth", 0.48)
		sm.set_shader_parameter("snow_amount", 0.0)
		return sm
	var fb := StandardMaterial3D.new()
	fb.albedo_color = Color(0.74, 0.34, 0.22) * tint
	if tex_alb != null:
		fb.albedo_texture = tex_alb
		fb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		fb.alpha_scissor_threshold = 0.44
	fb.roughness = 0.95
	fb.cull_mode = BaseMaterial3D.CULL_DISABLED
	return fb


static func conform_rugs_to_terrain(campfire: Node3D, height_fn: Callable) -> void:
	## 逐顶点将篝火主环毯与避风棚基里姆睡毯严密贴合至真实斜坡地形（含精确解析法线与切线），零悬空零穿插！
	if campfire == null or not is_instance_valid(campfire) or not height_fn.is_valid():
		return
	var hearth := campfire.get_node_or_null("CampfireHearthRug") as MeshInstance3D
	if hearth != null:
		hearth.mesh = _build_hearth_rug_mesh(0.86, 2.58, hearth, height_fn)
	var shelter_rug := campfire.get_node_or_null("TravelerShelter/ShelterWovenRug") as MeshInstance3D
	if shelter_rug != null:
		shelter_rug.mesh = _build_rect_rug_mesh(1.56, 0.96, 0.034, shelter_rug, height_fn)


static func apply_rug_season(campfire: Node3D, sh_tint: Color, lit_tint: Color, snow_amt: float) -> void:
	if campfire == null or not is_instance_valid(campfire):
		return
	for rel_path in ["CampfireHearthRug", "TravelerShelter/ShelterWovenRug"]:
		var mi := campfire.get_node_or_null(rel_path) as MeshInstance3D
		if mi != null and mi.material_override is ShaderMaterial:
			var sm := mi.material_override as ShaderMaterial
			sm.set_shader_parameter("shadow_tint", sh_tint)
			sm.set_shader_parameter("warm_lit_tint", lit_tint)
			sm.set_shader_parameter("snow_amount", snow_amt)


static func _sample_local_ground(ref_node: Node3D, local_xz: Vector2, lift_y: float, height_fn: Callable) -> Array:
	if ref_node == null or not height_fn.is_valid():
		return [Vector3(local_xz.x, lift_y, local_xz.y), Vector3.UP]
	var gp := ref_node.to_global(Vector3(local_xz.x, 0.0, local_xz.y))
	var gy := float(height_fn.call(gp.x, gp.z))
	var eps := 0.14
	var hl := float(height_fn.call(gp.x - eps, gp.z))
	var hr := float(height_fn.call(gp.x + eps, gp.z))
	var hb := float(height_fn.call(gp.x, gp.z - eps))
	var hf := float(height_fn.call(gp.x, gp.z + eps))
	var wn := Vector3(hl - hr, eps * 2.0, hb - hf).normalized()
	var local_p := ref_node.to_local(Vector3(gp.x, gy + lift_y, gp.z))
	var inv_b := ref_node.global_transform.basis.inverse()
	var local_n := (inv_b * wn).normalized()
	return [local_p, local_n]


static func _build_hearth_rug_mesh(r_inner: float, r_outer: float, ref_node: Node3D, height_fn: Callable) -> ArrayMesh:
	## 圆形手织篝火环毯网格（20 径向环 × 72 角度细分，内圈压入石圈、中段饱满厚羊毛、外缘流苏轻柔服帖草地！）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 20
	var segs := 72
	var cols := segs + 1
	var uv_r_in := 0.352
	var uv_r_out := 0.995

	for ri in range(rings + 1):
		var rt := float(ri) / float(rings)
		var rad := lerpf(r_inner, r_outer, rt)
		var uv_r := lerpf(uv_r_in, uv_r_out, rt)
		# 厚织地毯柔软立体拱度：内缘塞入石圈下(+0.016m)，主毯面厚实(+0.038m)，外缘流苏顺服垂贴草坡(+0.014m)
		var edge_in := smoothstep(0.0, 0.08, rt)
		var edge_out := 1.0 - smoothstep(0.84, 1.0, rt)
		var base_thick := lerpf(0.015, 0.038, edge_in * edge_out)
		for si in range(cols):
			var ang := float(si) * TAU / float(segs)
			var ca := cos(ang)
			var sa := sin(ang)
			var ripple := (sin(ang * 5.0 + rt * 4.5) * 0.0032 + cos(ang * 9.0 - rt * 3.0) * 0.0018) * edge_in * edge_out
			var sample := _sample_local_ground(ref_node, Vector2(ca * rad, sa * rad), base_thick + ripple, height_fn)
			var pos: Vector3 = sample[0]
			var nrm: Vector3 = sample[1]
			var uv := Vector2(0.5 + ca * uv_r * 0.5, 0.5 + sa * uv_r * 0.5)
			st.set_normal(nrm)
			st.set_uv(uv)
			st.add_vertex(pos)

	for ri in range(rings):
		var row0 := ri * cols
		var row1 := (ri + 1) * cols
		for si in range(segs):
			var i00 := row0 + si
			var i10 := row0 + si + 1
			var i01 := row1 + si
			var i11 := row1 + si + 1
			st.add_index(i00); st.add_index(i10); st.add_index(i11)
			st.add_index(i00); st.add_index(i11); st.add_index(i01)

	st.generate_tangents()
	return st.commit()


static func _build_rect_rug_mesh(width_x: float, depth_z: float, center_lift: float, ref_node: Node3D, height_fn: Callable) -> ArrayMesh:
	## 随坡贴合矩形基里姆流苏地毯网格（16×10 密集细分，带轻微手织布面皱褶与顺坡贴地流苏边缘）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 16
	var nz := 10
	var cols := nx + 1

	for iz in range(nz + 1):
		var vt := float(iz) / float(nz)
		var lz := (vt - 0.5) * depth_z
		var side_t := 1.0 - smoothstep(0.84, 1.0, absf(vt - 0.5) * 2.0)
		for ix in range(cols):
			var ut := float(ix) / float(nx)
			var lx := (ut - 0.5) * width_x
			var end_t := 1.0 - smoothstep(0.82, 1.0, absf(ut - 0.5) * 2.0)
			var body_t := side_t * end_t
			var lift := lerpf(center_lift * 0.42, center_lift, body_t)
			var fold := (sin(ut * 11.0 + vt * 5.0) * 0.0028 + cos(vt * 9.0) * 0.0018) * body_t
			var sample := _sample_local_ground(ref_node, Vector2(lx, lz), lift + fold, height_fn)
			st.set_normal(sample[1] as Vector3)
			st.set_uv(Vector2(ut, vt))
			st.add_vertex(sample[0] as Vector3)

	for iz in range(nz):
		var row0 := iz * cols
		var row1 := (iz + 1) * cols
		for ix in range(nx):
			var i00 := row0 + ix
			var i10 := row0 + ix + 1
			var i01 := row1 + ix
			var i11 := row1 + ix + 1
			st.add_index(i00); st.add_index(i10); st.add_index(i11)
			st.add_index(i00); st.add_index(i11); st.add_index(i01)

	st.generate_tangents()
	return st.commit()


# ======================== 有机雕塑网格生成器 ========================

static func _make_draped_canvas_mesh(half_w: float, front_z: float, front_y: float, back_z: float, back_y: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u_segs := 10
	var v_segs := 6
	var grid: Array = []
	for vi in range(v_segs + 1):
		var vt := float(vi) / float(v_segs)
		var row: Array = []
		for ui in range(u_segs + 1):
			var ut := float(ui) / float(u_segs)
			var x := lerpf(-half_w, half_w, ut)
			var z := lerpf(front_z, back_z, vt)
			var sag := -0.085 * sin(ut * PI) * sin(vt * PI)
			var fold := 0.016 * sin(ut * TAU * 3.0) * sin(vt * PI)
			var y := lerpf(front_y, back_y, vt) + sag + fold
			var col := Color(1.0, 0.97, 0.91).lerp(Color(0.84, 0.80, 0.74), vt * 0.55)
			row.append([Vector3(x, y, z), Vector2(ut, vt), col])
		grid.append(row)

	for vi in range(v_segs):
		for ui in range(u_segs):
			var a = grid[vi][ui]
			var b = grid[vi][ui + 1]
			var c = grid[vi + 1][ui + 1]
			var d = grid[vi + 1][ui]
			st.set_color(a[2]); st.set_uv(a[1]); st.add_vertex(a[0])
			st.set_color(c[2]); st.set_uv(c[1]); st.add_vertex(c[0])
			st.set_color(b[2]); st.set_uv(b[1]); st.add_vertex(b[0])
			st.set_color(a[2]); st.set_uv(a[1]); st.add_vertex(a[0])
			st.set_color(d[2]); st.set_uv(d[1]); st.add_vertex(d[0])
			st.set_color(c[2]); st.set_uv(c[1]); st.add_vertex(c[0])

	st.generate_normals()
	return st.commit()

static func _make_camp_ground_mesh(radius: float, skirt_depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 4
	var segs := 20
	var radii := [0.0, radius * 0.45, radius * 0.84, radius, radius * 1.12]
	var heights := [-0.04, 0.02, 0.03, -0.02, -skirt_depth]
	var colors := [
		Color(0.32, 0.27, 0.23),
		Color(0.55, 0.48, 0.40),
		Color(0.86, 0.80, 0.70),
		Color(0.80, 0.78, 0.66),
		Color(0.68, 0.66, 0.56),
	]

	var grid: Array = []
	for r_i in range(rings + 1):
		var ring_pts: Array[Vector3] = []
		var rr: float = radii[r_i]
		var hh: float = heights[r_i]
		for s_i in range(segs):
			var ang := float(s_i) * TAU / float(segs)
			var wobble := 1.0 + (0.07 * sin(ang * 3.0 + 0.5) + 0.05 * cos(ang * 5.0)) * (1.0 if r_i >= 2 else 0.0)
			var x := cos(ang) * rr * wobble
			var z := sin(ang) * rr * wobble
			var y := hh + (0.025 * sin(ang * 4.0 + float(r_i)) if r_i > 0 and r_i < rings else 0.0)
			ring_pts.append(Vector3(x, y, z))
		grid.append(ring_pts)

	for r_i in range(rings):
		var c0: Color = colors[r_i]
		var c1: Color = colors[r_i + 1]
		for s_i in range(segs):
			var ns := (s_i + 1) % segs
			var p00: Vector3 = grid[r_i][s_i]
			var p01: Vector3 = grid[r_i][ns]
			var p10: Vector3 = grid[r_i + 1][s_i]
			var p11: Vector3 = grid[r_i + 1][ns]
			st.set_color(c0); st.add_vertex(p00)
			st.set_color(c1); st.add_vertex(p11)
			st.set_color(c0); st.add_vertex(p01)
			st.set_color(c0); st.add_vertex(p00)
			st.set_color(c1); st.add_vertex(p10)
			st.set_color(c1); st.add_vertex(p11)

	st.generate_normals()
	return st.commit()


static func _make_ember_bed_mesh(radius: float, peak_h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 5
	var segs := 18
	var grid: Array = []
	for r_i in range(rings + 1):
		var t := float(r_i) / float(rings)
		var rr := radius * t
		var ring_pts: Array[Vector3] = []
		for s_i in range(segs):
			var ang := float(s_i) * TAU / float(segs)
			var mound := (1.0 - t * t) * peak_h
			var lump := 0.032 * sin(ang * 5.0 + t * 9.0) * (1.0 - t * 0.6) + 0.018 * cos(ang * 8.0 - t * 6.0)
			ring_pts.append(Vector3(cos(ang) * rr, maxf(0.0, mound + lump), sin(ang) * rr))
		grid.append(ring_pts)

	for r_i in range(rings):
		for s_i in range(segs):
			var ns := (s_i + 1) % segs
			var p00: Vector3 = grid[r_i][s_i]
			var p01: Vector3 = grid[r_i][ns]
			var p10: Vector3 = grid[r_i + 1][s_i]
			var p11: Vector3 = grid[r_i + 1][ns]
			st.set_color(Color.WHITE); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.add_vertex(p01)
			st.set_color(Color.WHITE); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.add_vertex(p10)
			st.set_color(Color.WHITE); st.add_vertex(p11)

	st.generate_normals()
	return st.commit()


static func _make_sculpted_rock_mesh(rx: float, ry: float, rz: float, seed_val: int) -> ArrayMesh:
	# 有机切面河卵石：高细分球体经 3D 伪随机噪声削面 + 内侧烟熏炭黑顶点色
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lat_segs := 7
	var lon_segs := 10
	var s := float(seed_val)

	var grid: Array = []
	for la in range(lat_segs + 1):
		var v := float(la) / float(lat_segs)
		var phi := v * PI
		var ring: Array = []
		for lo in range(lon_segs):
			var u := float(lo) / float(lon_segs)
			var theta := u * TAU
			var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			# 多频有机岩面起伏（削出自然棱角）
			var n := (
				0.14 * sin(dir.x * 3.4 + s) * cos(dir.z * 2.9 - s * 0.7)
				+ 0.09 * cos(dir.y * 4.2 + dir.x * 2.7 + s * 1.3)
				+ 0.06 * sin((dir.x + dir.y + dir.z) * 5.8 + s * 2.1)
			)
			var rad_mult := 1.0 + n
			var pos := Vector3(dir.x * rx, dir.y * ry, dir.z * rz) * rad_mult
			if pos.y < -ry * 0.55:
				pos.y = -ry * 0.55 # 底部压平稳妥坐地
			# 局部 -X 朝向火心（因为外层按 -ang 旋转），染烟熏炭黑；外侧带暖灰/点点青苔色
			var soot := clampf((-dir.x) * 0.5 + 0.5, 0.0, 1.0)
			var moss := clampf(dir.y * 0.6 + 0.4, 0.0, 1.0) * (1.0 - soot)
			var col := Color(0.92, 0.90, 0.86).lerp(Color(0.32, 0.30, 0.29), soot * 0.55)
			col = col.lerp(Color(0.76, 0.82, 0.68), moss * 0.25)
			ring.append([pos, col])
		grid.append(ring)

	for la in range(lat_segs):
		for lo in range(lon_segs):
			var nlo := (lo + 1) % lon_segs
			var a = grid[la][lo]
			var b = grid[la][nlo]
			var c = grid[la + 1][nlo]
			var d = grid[la + 1][lo]
			st.set_color(a[1]); st.add_vertex(a[0])
			st.set_color(c[1]); st.add_vertex(c[0])
			st.set_color(b[1]); st.add_vertex(b[0])
			st.set_color(a[1]); st.add_vertex(a[0])
			st.set_color(d[1]); st.add_vertex(d[0])
			st.set_color(c[1]); st.add_vertex(c[0])

	st.generate_normals()
	return st.commit()


static func _make_organic_log_mesh(r_bot: float, r_top: float, length_m: float, seed_val: int, charred_tip: bool) -> ArrayMesh:
	# 沿局部 +Y 轴的有机弯曲树干/原木（带树皮纵纹与端面封口）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 10
	var rings := 6
	var s := float(seed_val)
	var half_l := length_m * 0.5

	var grid: Array = []
	for r_i in range(rings + 1):
		var t := float(r_i) / float(rings)
		var y := lerpf(-half_l, half_l, t)
		var bend_x := sin(t * PI) * 0.025 * sin(s * 1.7)
		var bend_z := sin(t * PI) * 0.025 * cos(s * 2.3)
		var r_base := lerpf(r_bot, r_top, t)
		var ring: Array = []
		for s_i in range(segs):
			var ang := float(s_i) * TAU / float(segs)
			var bark_ridge := 1.0 + 0.08 * sin(ang * 4.0 + s) + 0.05 * cos(t * 7.0 + ang * 2.0 + s)
			var pos := Vector3(bend_x + cos(ang) * r_base * bark_ridge, y, bend_z + sin(ang) * r_base * bark_ridge)
			var col := Color(0.95, 0.92, 0.88)
			if charred_tip:
				# 顶部（伸入火心一端）焦黑碳化
				var char_t := smoothstep(0.42, 0.96, t)
				col = col.lerp(Color(0.18, 0.15, 0.14), char_t)
			ring.append([pos, col])
		grid.append(ring)

	for r_i in range(rings):
		for s_i in range(segs):
			var ns := (s_i + 1) % segs
			var a = grid[r_i][s_i]
			var b = grid[r_i][ns]
			var c = grid[r_i + 1][ns]
			var d = grid[r_i + 1][s_i]
			st.set_color(a[1]); st.add_vertex(a[0])
			st.set_color(b[1]); st.add_vertex(b[0])
			st.set_color(c[1]); st.add_vertex(c[0])
			st.set_color(a[1]); st.add_vertex(a[0])
			st.set_color(c[1]); st.add_vertex(c[0])
			st.set_color(d[1]); st.add_vertex(d[0])

	# 两端木芯封口
	var cap_col_bot := Color(1.18, 1.04, 0.82)
	var cap_col_top := Color(0.20, 0.16, 0.14) if charred_tip else Color(1.18, 1.04, 0.82)
	var bot_center := Vector3(0.0, -half_l, 0.0)
	var top_center := Vector3(0.0, half_l, 0.0)
	for s_i in range(segs):
		var ns := (s_i + 1) % segs
		st.set_color(cap_col_bot); st.add_vertex(bot_center)
		st.set_color(cap_col_bot); st.add_vertex(grid[0][s_i][0])
		st.set_color(cap_col_bot); st.add_vertex(grid[0][ns][0])
		st.set_color(cap_col_top); st.add_vertex(top_center)
		st.set_color(cap_col_top); st.add_vertex(grid[rings][ns][0])
		st.set_color(cap_col_top); st.add_vertex(grid[rings][s_i][0])

	st.generate_normals()
	return st.commit()


static func _make_flame_tongue_mesh(base_r: float, height: float, seed_val: int) -> ArrayMesh:
	# 有机饱满泪滴状火焰立体曲面（UV.y = 0 底 -> 1 尖，供 stylized_campfire_flame.gdshader 驱动）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 10
	var segs := 12
	var s := float(seed_val)
	var grid: Array = []

	for r_i in range(rings + 1):
		var v := float(r_i) / float(rings)
		var y := v * height
		# 泪滴轮廓：下部微鼓，中上部自然收尖
		var profile := sin(pow(v, 0.72) * PI)
		if v < 0.15:
			profile = lerpf(0.45, profile, v / 0.15)
		var rr := base_r * maxf(profile, 0.008)
		var twist := v * 1.15 * sin(s)
		var lean_x := pow(v, 1.8) * 0.06 * cos(s * 1.3)
		var ring: Array = []
		for s_i in range(segs + 1):
			var u := float(s_i) / float(segs)
			var ang := u * TAU + twist
			var lobe := 1.0 + 0.18 * sin(ang * 3.0 + s) * (1.0 - v * 0.5)
			var pos := Vector3(lean_x + cos(ang) * rr * lobe, y, sin(ang) * rr * lobe)
			ring.append([pos, Vector2(u, v)])
		grid.append(ring)

	for r_i in range(rings):
		for s_i in range(segs):
			var a = grid[r_i][s_i]
			var b = grid[r_i][s_i + 1]
			var c = grid[r_i + 1][s_i + 1]
			var d = grid[r_i + 1][s_i]
			st.set_uv(a[1]); st.add_vertex(a[0])
			st.set_uv(c[1]); st.add_vertex(c[0])
			st.set_uv(b[1]); st.add_vertex(b[0])
			st.set_uv(a[1]); st.add_vertex(a[0])
			st.set_uv(d[1]); st.add_vertex(d[0])
			st.set_uv(c[1]); st.add_vertex(c[0])

	st.generate_normals()
	return st.commit()


static func _make_cauldron_mesh(max_r: float, height: float) -> ArrayMesh:
	# 旋转成型铸铁炖锅（圆底 -> 鼓腹 -> 微微收口 -> 外卷锅沿）
	var profile := [
		Vector2(0.0, 0.0),
		Vector2(0.48, 0.03),
		Vector2(0.84, 0.18),
		Vector2(1.00, 0.44),
		Vector2(0.95, 0.70),
		Vector2(0.80, 0.88),
		Vector2(0.92, 0.96),
		Vector2(0.88, 1.00),
		Vector2(0.76, 0.94),
		Vector2(0.74, 0.74),
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 18
	var grid: Array = []
	for p in profile:
		var rr: float = p.x * max_r
		var yy: float = p.y * height
		var ring: Array[Vector3] = []
		for s_i in range(segs):
			var ang := float(s_i) * TAU / float(segs)
			ring.append(Vector3(cos(ang) * rr, yy, sin(ang) * rr))
		grid.append(ring)

	for r_i in range(profile.size() - 1):
		for s_i in range(segs):
			var ns := (s_i + 1) % segs
			var p00: Vector3 = grid[r_i][s_i]
			var p01: Vector3 = grid[r_i][ns]
			var p10: Vector3 = grid[r_i + 1][s_i]
			var p11: Vector3 = grid[r_i + 1][ns]
			st.add_vertex(p00); st.add_vertex(p01); st.add_vertex(p11)
			st.add_vertex(p00); st.add_vertex(p11); st.add_vertex(p10)

	st.generate_normals()
	return st.commit()


static func _make_arc_tube_mesh(arc_r: float, tube_r: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 6
	var rings: Array = []
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var ang := t * PI
		var center := Vector3(cos(ang) * arc_r, sin(ang) * arc_r * 0.92, 0.0)
		var rad_dir := Vector3(cos(ang), sin(ang), 0.0).normalized()
		var side_dir := Vector3(0.0, 0.0, 1.0)
		var ring: Array[Vector3] = []
		for j in range(sides):
			var a := float(j) * TAU / float(sides)
			ring.append(center + (rad_dir * cos(a) + side_dir * sin(a)) * tube_r)
		rings.append(ring)

	for i in range(segs):
		for j in range(sides):
			var nj := (j + 1) % sides
			var p00: Vector3 = rings[i][j]
			var p01: Vector3 = rings[i][nj]
			var p10: Vector3 = rings[i + 1][j]
			var p11: Vector3 = rings[i + 1][nj]
			st.add_vertex(p00); st.add_vertex(p01); st.add_vertex(p11)
			st.add_vertex(p00); st.add_vertex(p11); st.add_vertex(p10)

	st.generate_normals()
	return st.commit()


static func _place_between(node: Node3D, p_from: Vector3, p_to: Vector3) -> void:
	var mid := (p_from + p_to) * 0.5
	var dir := (p_to - p_from).normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x_axis := up.cross(dir).normalized()
	var z_axis := dir.cross(x_axis).normalized()
	node.transform = Transform3D(Basis(x_axis, dir, z_axis), mid)


static func _make_soft_circle_texture(size_px: int) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var half := float(size_px) * 0.5
	for y in range(size_px):
		for x in range(size_px):
			var u := (float(x) + 0.5 - half) / half
			var v := (float(y) + 0.5 - half) / half
			var r := sqrt(u * u + v * v)
			var a := clampf(1.0 - smoothstep(0.18, 1.0, r), 0.0, 1.0)
			a = a * a
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)
