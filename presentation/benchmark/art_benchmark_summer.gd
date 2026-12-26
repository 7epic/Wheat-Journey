extends Node3D
## 《麦穗与爱情》P0 独立夏季旅途标杆场景（可回退独立入口，不修改任何玩法、数值与存档）
## 特性：96m 连续起伏蜿蜒土路与草路羽化过渡、2 树种×3 造型变体、岩石/草簇/野花/金黄麦浪 MultiMesh、
## 三层远山与积云、两名带骨骼与 Idle/Walk 动画的风格化旅人、8 件代表道具（路边可读表现 vs 入包精确尺寸分离）。
## 交互快捷键：Space 切换行走/待机 | C 切换标杆相机与旧主相机位 | V 切换旅人近景特写 | I 切换 E09 物理背包与 8 件道具台特写 | H 开关只读 HUD 叠加预览

const TRAIL_START_Z: float = 12.0
const TRAIL_END_Z: float = -88.0
const TERRAIN_HALF_W: float = 42.0
const WALK_SPEED: float = 1.1625 # 与 Blender V5 2-Bone IK 步态 (1.24m / 1.0667s) 精确 1:1 锁步，零滑步

@export var auto_walk: bool = true
@export var use_legacy_camera: bool = false
@export var inspect_item_table: bool = false
@export var closeup_travelers: bool = false

var camera: Camera3D
var sun: DirectionalLight3D
var world_env: WorldEnvironment

var player_root: Node3D
var companion_root: Node3D
var player_anim: AnimationPlayer
var companion_anim: AnimationPlayer
var horizon_root: Node3D
var hud_layer: CanvasLayer
var hud_info_label: Label
var hud_preview_root: Control

var travel_z: float = 0.0
var is_walking: bool = true
var table_pos: Vector3 = Vector3.ZERO
var loaded_assets_log: Array[String] = []

var _foliage_shader: Shader
var _terrain_shader: Shader
var _char_shader: Shader


static func get_road_x(z_pos: float) -> float:
	return sin(z_pos * 0.052) * 3.8 + cos(z_pos * 0.023) * 1.9


static func get_road_y(z_pos: float) -> float:
	# 温柔起伏的夏季山丘路纵断面（60-100m 间呈现缓坡抬升与浅谷变化）
	return sin(z_pos * 0.048) * 0.85 + cos(z_pos * 0.021) * 0.55 + 0.35


static func get_road_tangent(z_pos: float) -> Vector3:
	var p0 := Vector3(get_road_x(z_pos + 0.5), get_road_y(z_pos + 0.5), z_pos + 0.5)
	var p1 := Vector3(get_road_x(z_pos - 0.5), get_road_y(z_pos - 0.5), z_pos - 0.5)
	return (p1 - p0).normalized()


static func get_terrain_height(x: float, z: float) -> float:
	var rx := get_road_x(z)
	var ry := get_road_y(z)
	var lat := x - rx
	var alat := absf(lat)

	# 道路横断面：微微路拱 + 两侧浅车辙凹痕
	var crown := 0.045 * exp(-pow(alat / 0.85, 2.0))
	var rut := -0.032 * exp(-pow((alat - 0.68) / 0.24, 2.0))
	var road_profile := crown + rut

	# 路外两侧自然抬升的起伏草坡与林丘（离路越远起伏越丰富，形成《边境之旅》框景山谷感）
	var bank_blend := clampf((alat - 1.55) / 4.2, 0.0, 1.0)
	bank_blend = bank_blend * bank_blend * (3.0 - 2.0 * bank_blend)

	var side_sign := 1.0 if lat >= 0.0 else -1.0
	var hill_wave := (
		sin(z * 0.075 + side_sign * 1.35) * 1.35
		+ cos(x * 0.095 - z * 0.042) * 1.15
		+ sin((x + z) * 0.16) * 0.38
	)
	var gentle_rise := pow(clampf((alat - 1.6) / 14.0, 0.0, 1.0), 1.35) * 3.8
	# 近路左侧与右侧交替做温和土坡岸，增强画面纵深
	var embankment := clampf((alat - 1.8) / 5.5, 0.0, 1.0) * (0.65 + 0.55 * sin(z * 0.095 + side_sign * 0.9))

	return ry + road_profile * (1.0 - bank_blend) + (embankment + hill_wave * 0.55 + gentle_rise) * bank_blend


func _ready() -> void:
	is_walking = auto_walk
	_terrain_shader = load("res://assets/shaders/stylized_summer_terrain.gdshader") as Shader
	_foliage_shader = load("res://assets/shaders/stylized_summer_foliage.gdshader") as Shader
	_char_shader = load("res://assets/shaders/stylized_character_painterly.gdshader") as Shader

	camera = get_node("Camera3D") as Camera3D
	sun = get_node("Sun") as DirectionalLight3D
	world_env = get_node("WorldEnvironment") as WorldEnvironment

	_build_terrain_mesh()
	_build_horizon_and_sky_props()
	_build_forest_and_rocks()
	_build_multimesh_foliage()
	_build_roadside_pickups_and_showcase()
	_build_travelers()
	_build_summer_motes()

	# 挂载电影级手绘大气导演（丁达尔体积光束 + 高空飞鸟群 + 阳光金尘）
	var reg := AssetRegistry.new()
	var cinema := CinemaAtmosphereBuilder.new()
	cinema.name = "CinemaAtmosphere"
	add_child(cinema)
	cinema.setup(reg)
	var sun_dir := sun.transform.basis.z.normalized() if sun != null else Vector3(0.45, 0.52, -0.72).normalized()
	cinema.apply_lighting(sun_dir, Color(1.0, 0.94, 0.82), 1, 0.15)

	_build_overlay_hud()

	travel_z = -2.0
	_update_travelers_and_camera(0.0)


func _instantiate_glb(res_path: String, foliage_wind: bool = false, wind_strength: float = 0.05, sway_h: float = 1.0) -> Node3D:
	var packed := load(res_path) as PackedScene
	if packed == null:
		push_error("P0_BENCHMARK | Failed to load GLB: " + res_path)
		return null
	loaded_assets_log.append(res_path)
	var inst := packed.instantiate() as Node3D
	_patch_materials(inst, foliage_wind, wind_strength, sway_h)
	return inst


func _patch_materials(node: Node, foliage_wind: bool, wind_strength: float, sway_h: float) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var arr := mi.mesh.surface_get_arrays(si)
				var has_vc := arr.size() > Mesh.ARRAY_COLOR and arr[Mesh.ARRAY_COLOR] != null
				if not has_vc:
					continue
				if foliage_wind and _foliage_shader != null and (mi.name.contains("Crown") or mi.name.contains("Needles") or mi.name.contains("Grass") or mi.name.contains("Wheat") or mi.name.contains("Wildflower") or mi.name.contains("Bush")):
					var sm := ShaderMaterial.new()
					sm.shader = _foliage_shader
					sm.set_shader_parameter("wind_strength", wind_strength)
					sm.set_shader_parameter("sway_height_ref", sway_h)
					sm.set_shader_parameter("root_ao_strength", 0.14 if mi.name.contains("Crown") or mi.name.contains("Needles") else 0.24)
					sm.set_shader_parameter("backlight_amount", 0.34)
					mi.set_surface_override_material(si, sm)
				else:
					var base_mat := mi.mesh.surface_get_material(si)
					var dup := (base_mat.duplicate() if base_mat is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
					dup.vertex_color_use_as_albedo = true
					dup.vertex_color_is_srgb = false
					dup.roughness = maxf(dup.roughness, 0.80)
					mi.set_surface_override_material(si, dup)
	for c in node.get_children():
		_patch_materials(c, foliage_wind, wind_strength, sway_h)


func _extract_first_mesh(res_path: String) -> Mesh:
	var packed := load(res_path) as PackedScene
	if packed == null:
		return null
	loaded_assets_log.append(res_path)
	var inst := packed.instantiate()
	var found := _find_mesh_recursive(inst)
	inst.queue_free()
	return found


func _find_mesh_recursive(node: Node) -> Mesh:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for c in node.get_children():
		var m := _find_mesh_recursive(c)
		if m != null:
			return m
	return null


func _build_terrain_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 非均匀横向采样：道路及路肩加密（0.35m 步距精确刻画车辙与路肩过渡），远草坡放宽步距省面数
	var lat_offsets: Array[float] = [
		-42.0, -32.0, -23.0, -16.0, -11.0, -7.2, -4.8, -3.2, -2.2, -1.65, -1.25, -0.88, -0.55, -0.25,
		0.0,
		0.25, 0.55, 0.88, 1.25, 1.65, 2.2, 3.2, 4.8, 7.2, 11.0, 16.0, 23.0, 32.0, 42.0
	]
	var nz := 110
	var cols := lat_offsets.size()

	var grid_pos: Array = []
	var grid_col: Array = []
	for iz in range(nz + 1):
		var z := lerpf(TRAIL_START_Z, TRAIL_END_Z, float(iz) / float(nz))
		var rx := get_road_x(z)
		var row_p: Array[Vector3] = []
		var row_c: Array[Color] = []
		for ix in range(cols):
			var lat := lat_offsets[ix]
			var wx := rx + lat
			var wy := get_terrain_height(wx, z)
			row_p.append(Vector3(wx, wy, z))
			var r_val := clampf(absf(lat) / 3.2, 0.0, 1.0)
			var g_val := clampf(lat / 6.4 + 0.5, 0.0, 1.0)
			# 路肩略微凹阴 AO，坡脊明亮
			var b_val := 0.90 if (absf(lat) > 1.3 and absf(lat) < 2.6) else 1.0
			row_c.append(Color(r_val, g_val, b_val, 1.0))
		grid_pos.append(row_p)
		grid_col.append(row_c)

	for iz in range(nz):
		for ix in range(cols - 1):
			var p00: Vector3 = grid_pos[iz][ix]
			var p10: Vector3 = grid_pos[iz][ix + 1]
			var p11: Vector3 = grid_pos[iz + 1][ix + 1]
			var p01: Vector3 = grid_pos[iz + 1][ix]

			var c00: Color = grid_col[iz][ix]
			var c10: Color = grid_col[iz][ix + 1]
			var c11: Color = grid_col[iz + 1][ix + 1]
			var c01: Color = grid_col[iz + 1][ix]

			# Godot 4 正面朝上（+Y）采用顺时针绕序 (CW)
			st.set_color(c00); st.add_vertex(p00)
			st.set_color(c01); st.add_vertex(p01)
			st.set_color(c11); st.add_vertex(p11)

			st.set_color(c00); st.add_vertex(p00)
			st.set_color(c11); st.add_vertex(p11)
			st.set_color(c10); st.add_vertex(p10)

	st.generate_normals()
	var terrain_mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "SummerTerrain"
	mi.mesh = terrain_mesh
	var mat := ShaderMaterial.new()
	mat.shader = _terrain_shader
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_horizon_and_sky_props() -> void:
	horizon_root = Node3D.new()
	horizon_root.name = "HorizonBackdrop"
	add_child(horizon_root)

	# 三层空间纵深远山（近山青绿丘陵 -> 中山雾青岭 -> 远山淡蓝山脉，错落呈现完整层次）
	var near_r := _instantiate_glb("res://assets/3d/env/env_ridge_near.glb")
	if near_r != null:
		near_r.position = Vector3(-8.0, 1.2, -84.0)
		near_r.scale = Vector3(1.18, 1.15, 1.15)
		horizon_root.add_child(near_r)

	var mid_r := _instantiate_glb("res://assets/3d/env/env_ridge_mid.glb")
	if mid_r != null:
		mid_r.position = Vector3(10.0, 2.2, -114.0)
		mid_r.scale = Vector3(1.22, 1.18, 1.18)
		horizon_root.add_child(mid_r)

	var far_r := _instantiate_glb("res://assets/3d/env/env_ridge_far.glb")
	if far_r != null:
		far_r.position = Vector3(-14.0, 3.8, -148.0)
		far_r.scale = Vector3(1.28, 1.15, 1.22)
		horizon_root.add_child(far_r)

	# 远处高空体积云天空 Shader
	var sky_sh := load("res://assets/shaders/stylized_volumetric_sky.gdshader") as Shader
	if sky_sh != null and world_env != null and world_env.environment != null:
		var sky_mat := ShaderMaterial.new()
		sky_mat.shader = sky_sh
		sky_mat.set_shader_parameter("sky_top_color", Color(0.24, 0.52, 0.80))
		sky_mat.set_shader_parameter("sky_horizon_color", Color(0.84, 0.91, 0.95))
		sky_mat.set_shader_parameter("ground_horizon_color", Color(0.78, 0.86, 0.84))
		sky_mat.set_shader_parameter("cloud_lit_color", Color(1.05, 1.01, 0.93))
		sky_mat.set_shader_parameter("cloud_shadow_color", Color(0.56, 0.67, 0.81))
		sky_mat.set_shader_parameter("sun_glow_color", Color(1.0, 0.94, 0.82))
		sky_mat.set_shader_parameter("cloud_coverage", 0.62)
		sky_mat.set_shader_parameter("cloud_density", 1.95)
		sky_mat.set_shader_parameter("cirrus_amount", 0.38)
		if world_env.environment.sky == null:
			world_env.environment.sky = Sky.new()
		world_env.environment.sky.sky_material = sky_mat
		world_env.environment.fog_sky_affect = 0.06

	# 近处 3D 空间体积云团（落在默认视口远山山脊正上方，一眼可见）
	var near_sh := load("res://assets/shaders/stylized_volumetric_cloud_near.gdshader") as Shader
	if near_sh != null:
		var sun_dir_vec := sun.transform.basis.z.normalized() if sun != null else Vector3(0.45, 0.52, -0.72).normalized()
		var unit_box := BoxMesh.new()
		unit_box.size = Vector3.ONE
		var near_spots := [
			[Vector3(-22.0, 14.5, -92.0), Vector3(46.0, 13.5, 26.0), 0.15, 1.4, 0.72],
			[Vector3(24.0, 16.5, -104.0), Vector3(54.0, 15.5, 30.0), -0.22, 4.9, 0.74],
			[Vector3(-4.0, 20.5, -132.0), Vector3(68.0, 19.0, 36.0), 0.08, 9.5, 0.76],
			[Vector3(56.0, 16.0, -106.0), Vector3(48.0, 14.5, 28.0), 0.32, 15.2, 0.70],
			[Vector3(-56.0, 15.0, -108.0), Vector3(48.0, 14.5, 28.0), -0.28, 20.6, 0.68],
		]
		for i in range(near_spots.size()):
			var ns = near_spots[i]
			var nm := ShaderMaterial.new()
			nm.shader = near_sh
			nm.set_shader_parameter("sun_dir", sun_dir_vec)
			nm.set_shader_parameter("cloud_lit_color", Color(1.06, 1.02, 0.94))
			nm.set_shader_parameter("cloud_shadow_color", Color(0.50, 0.62, 0.79))
			nm.set_shader_parameter("sun_glow_color", Color(1.0, 0.94, 0.82))
			nm.set_shader_parameter("haze_color", Color(0.82, 0.89, 0.94))
			nm.set_shader_parameter("cloud_seed", float(ns[3]))
			nm.set_shader_parameter("coverage", float(ns[4]))
			nm.set_shader_parameter("density_mult", 2.55)
			var mi := MeshInstance3D.new()
			mi.name = "BenchNearCloud_%02d" % i
			mi.mesh = unit_box
			mi.material_override = nm
			mi.position = ns[0]
			mi.scale = ns[1]
			mi.rotation.y = float(ns[2])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 16.0
			horizon_root.add_child(mi)


func _disable_shadow_cast(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_disable_shadow_cast(c)


func _build_forest_and_rocks() -> void:
	var props_root := Node3D.new()
	props_root.name = "EnvProps"
	add_child(props_root)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260718

	var broad_paths: Array[String] = [
		"res://assets/3d/env/env_tree_broadleaf_01.glb",
		"res://assets/3d/env/env_tree_broadleaf_02.glb",
		"res://assets/3d/env/env_tree_broadleaf_03.glb",
	]
	var pine_paths: Array[String] = [
		"res://assets/3d/env/env_tree_pine_01.glb",
		"res://assets/3d/env/env_tree_pine_02.glb",
		"res://assets/3d/env/env_tree_pine_03.glb",
	]
	var rock_paths: Array[String] = [
		"res://assets/3d/env/env_rock_01.glb",
		"res://assets/3d/env/env_rock_02.glb",
		"res://assets/3d/env/env_rock_03.glb",
	]

	# 1) 精选前景框景林木（左右形成自然拱廊框住明亮道路，绝不遮挡人物与路面）
	var hero_trees := [
		[broad_paths[1], -6.5, -5.2, 1.15, 0.35],
		[broad_paths[0], 5.8, -8.8, 1.08, -0.90],
		[pine_paths[1], -7.8, -14.5, 1.12, 0.80],
		[broad_paths[2], 6.4, -18.2, 1.05, 1.40],
		[broad_paths[1], -6.2, -24.0, 1.18, -0.45],
		[pine_paths[0], 7.4, -27.5, 1.16, 2.10],
		[broad_paths[0], -6.8, -34.0, 1.12, 0.50],
		[pine_paths[2], 5.6, -38.5, 1.08, -1.20],
	]
	for ht in hero_trees:
		var z: float = ht[2]
		var wx: float = get_road_x(z) + float(ht[1])
		var wy: float = get_terrain_height(wx, z)
		var tree := _instantiate_glb(ht[0], true, 0.045, 5.2)
		if tree != null:
			tree.position = Vector3(wx, wy - 0.18, z)
			tree.scale = Vector3.ONE * float(ht[3])
			tree.rotation.y = float(ht[4])
			props_root.add_child(tree)

	# 2) 中远景成片错落林带（松树与阔叶混交，近稀远密形成开阔草原->林缘->山麓层次）
	var z_cur := 6.0
	while z_cur > -82.0:
		for side: float in [-1.0, 1.0]:
			# 中距树（留出开阔草原窗口，不死板成排）
			if rng.randf() < 0.72:
				var dist := rng.randf_range(5.8, 14.5)
				var zj := z_cur + rng.randf_range(-2.2, 2.2)
				var wx: float = get_road_x(zj) + side * dist
				var wy := get_terrain_height(wx, zj)
				var use_pine := (dist > 10.0 and rng.randf() < 0.65) or rng.randf() < 0.42
				var p: String = pine_paths[rng.randi() % pine_paths.size()] if use_pine else broad_paths[rng.randi() % broad_paths.size()]
				var t := _instantiate_glb(p, true, 0.04, 5.4)
				if t != null:
					t.position = Vector3(wx, wy - 0.18, zj)
					t.scale = Vector3.ONE * rng.randf_range(0.88, 1.32)
					t.rotation.y = rng.randf_range(0.0, TAU)
					props_root.add_child(t)
			# 远侧林带（丰富左右山坡天际线）
			if rng.randf() < 0.85:
				var dist2 := rng.randf_range(16.0, 31.0)
				var zj2 := z_cur + rng.randf_range(-2.6, 2.6)
				var wx2: float = get_road_x(zj2) + side * dist2
				var wy2 := get_terrain_height(wx2, zj2)
				var p2: String = pine_paths[rng.randi() % pine_paths.size()] if rng.randf() < 0.68 else broad_paths[rng.randi() % broad_paths.size()]
				var t2 := _instantiate_glb(p2, false)
				if t2 != null:
					t2.position = Vector3(wx2, wy2 - 0.22, zj2)
					t2.scale = Vector3.ONE * rng.randf_range(1.05, 1.55)
					t2.rotation.y = rng.randf_range(0.0, TAU)
					props_root.add_child(t2)
		z_cur -= 5.2

	# 3) 路肩与坡岸削面岩石群 + 灌木 + 旅途路标桩
	var sign_z := -11.5
	var sign_x := get_road_x(sign_z) + 2.45
	var sign_p := _instantiate_glb("res://assets/3d/env/env_signpost_01.glb")
	if sign_p != null:
		sign_p.position = Vector3(sign_x, get_terrain_height(sign_x, sign_z), sign_z)
		sign_p.rotation.y = -0.35
		props_root.add_child(sign_p)

	for i in range(28):
		var rz := rng.randf_range(4.0, -78.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		var rdist := rng.randf_range(2.6, 13.5)
		var rx := get_road_x(rz) + side * rdist
		var ry := get_terrain_height(rx, rz)
		var rk := _instantiate_glb(rock_paths[i % rock_paths.size()])
		if rk != null:
			rk.position = Vector3(rx, ry, rz)
			rk.scale = Vector3.ONE * rng.randf_range(0.72, 1.48)
			rk.rotation.y = rng.randf_range(0.0, TAU)
			props_root.add_child(rk)
		if i % 2 == 0:
			var bx := rx + side * rng.randf_range(0.9, 1.9)
			var bz := rz + rng.randf_range(-1.2, 1.2)
			var bush := _instantiate_glb("res://assets/3d/env/env_bush_01.glb", true, 0.03, 0.8)
			if bush != null:
				bush.position = Vector3(bx, get_terrain_height(bx, bz), bz)
				bush.scale = Vector3.ONE * rng.randf_range(0.75, 1.25)
				bush.rotation.y = rng.randf_range(0.0, TAU)
				props_root.add_child(bush)


func _build_multimesh_foliage() -> void:
	var fol_root := Node3D.new()
	fol_root.name = "MultiMeshFoliage"
	add_child(fol_root)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20260822

	var specs := [
		["Grass01", "res://assets/3d/env/env_grass_01.glb", 170, 0.055, 0.65, 2.0, 14.5, 0.82, 1.32],
		["Grass02", "res://assets/3d/env/env_grass_02.glb", 170, 0.048, 0.50, 1.85, 13.0, 0.85, 1.38],
		["Grass03", "res://assets/3d/env/env_grass_03.glb", 110, 0.068, 0.80, 2.5, 16.0, 0.85, 1.25],
		["Wildflowers", "res://assets/3d/env/env_wildflower_01.glb", 95, 0.055, 0.62, 2.1, 10.5, 0.85, 1.22],
		["Wheat01", "res://assets/3d/env/env_wheat_01.glb", 125, 0.088, 1.05, 2.4, 12.0, 0.90, 1.28],
		["Wheat02", "res://assets/3d/env/env_wheat_02.glb", 95, 0.078, 0.90, 2.2, 11.5, 0.88, 1.25],
	]

	for sp in specs:
		var mesh := _extract_first_mesh(sp[1])
		if mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		var count: int = sp[2]
		mm.instance_count = count

		var is_wheat := String(sp[0]).begins_with("Wheat")
		for i in range(count):
			var fz := rng.randf_range(6.0, -78.0)
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			# 麦穗成片自然聚集成簇，呈现标志性金黄麦浪带！
			var lat_min: float = sp[5]
			var lat_max: float = sp[6]
			if is_wheat:
				var patch_idx := i % 9
				var patch_z := -4.0 - float(patch_idx) * 8.2 + rng.randf_range(-2.6, 2.6)
				fz = clampf(patch_z, -76.0, 4.0)
				side = -1.0 if patch_idx % 2 == 0 else 1.0
				lat_min = 2.35
				lat_max = 8.4
			var fx := get_road_x(fz) + side * rng.randf_range(lat_min, lat_max)
			# 避开路旁道具展示台区域，防止麦穗/草丛穿插穿过木桌
			var tbl_x := get_road_x(-13.0) + 2.85
			if Vector2(fx - tbl_x, fz - (-13.0)).length() < 2.35:
				fx = get_road_x(fz) - side * rng.randf_range(lat_min, lat_max)
			var fy := get_terrain_height(fx, fz) - 0.04
			var sc := rng.randf_range(float(sp[7]), float(sp[8]))
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * sc)
			mm.set_instance_transform(i, Transform3D(basis, Vector3(fx, fy, fz)))

		var mmi := MultiMeshInstance3D.new()
		mmi.name = sp[0]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sm := ShaderMaterial.new()
		sm.shader = _foliage_shader
		sm.set_shader_parameter("wind_strength", float(sp[3]))
		sm.set_shader_parameter("sway_height_ref", float(sp[4]))
		sm.set_shader_parameter("root_ao_strength", 0.28)
		sm.set_shader_parameter("backlight_amount", 0.36 if is_wheat else 0.28)
		mmi.material_override = sm
		fol_root.add_child(mmi)


func _build_roadside_pickups_and_showcase() -> void:
	var items_root := Node3D.new()
	items_root.name = "P0RepresentativeItems"
	add_child(items_root)

	# 1) 路边可拾取表现（视觉尺度与入包精确尺寸分离，5m 相机一眼可辨，不靠刺眼白盘）
	var world_pickups := [
		["W01", "res://assets/3d/items/pickup_W01_world.glb", -6.2, -1.25, 0.4],
		["W02", "res://assets/3d/items/pickup_W02_world.glb", -8.4, 1.48, 0.8],
		["P09", "res://assets/3d/items/pickup_P09_world.glb", -11.0, -1.35, -0.4],
		["M01", "res://assets/3d/items/pickup_M01_world.glb", -14.2, 1.32, 0.6],
		["M02", "res://assets/3d/items/pickup_M02_world.glb", -17.5, -1.38, 1.1],
		["M03", "res://assets/3d/items/pickup_M03_world.glb", -20.8, 1.42, -0.5],
		# 后段再点缀一组保持 15s 行走全程可辨认
		["P09_b", "res://assets/3d/items/pickup_P09_world.glb", -26.5, -1.40, 0.2],
		["W01_b", "res://assets/3d/items/pickup_W01_world.glb", -31.0, 1.30, -0.7],
		["W02_b", "res://assets/3d/items/pickup_W02_world.glb", -35.5, -1.45, 0.9],
	]
	for wp in world_pickups:
		var pz: float = wp[2]
		var px: float = get_road_x(pz) + float(wp[3])
		var py: float = get_terrain_height(px, pz)
		var nd := _instantiate_glb(wp[1])
		if nd != null:
			nd.name = "RoadPickup_" + str(wp[0])
			nd.position = Vector3(px, py, pz)
			nd.rotation.y = float(wp[4])
			items_root.add_child(nd)

	# 2) 路旁木桌展示台：并排展示真实展开空心 E09 小包 (内净 30×19×29cm) + 全部 8 件精确厘米入包实体！
	var tz := -13.0
	var tx := get_road_x(tz) + 2.85
	var ty := get_terrain_height(tx, tz)
	table_pos = Vector3(tx, ty + 0.72, tz)

	var table_root := Node3D.new()
	table_root.name = "PackedItemVerificationTable"
	table_root.position = Vector3(tx, ty, tz)
	table_root.rotation.y = -0.35
	items_root.add_child(table_root)

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#7A5C42")
	wood_mat.roughness = 0.90
	var top := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(1.55, 0.08, 0.72)
	top.mesh = tm
	top.material_override = wood_mat
	top.position = Vector3(0, 0.68, 0)
	table_root.add_child(top)
	for lx: float in [-0.66, 0.66]:
		for lz: float in [-0.26, 0.26]:
			var leg := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.08, 0.78, 0.08)
			leg.mesh = lm
			leg.material_override = wood_mat
			leg.position = Vector3(lx, 0.30, lz)
			table_root.add_child(leg)

	var packed_row := [
		["E09_open", "res://assets/3d/items/item_E09_open.glb", Vector3(-0.48, 0.72, -0.04)],
		["E09_folded", "res://assets/3d/items/item_E09_folded.glb", Vector3(-0.08, 0.755, -0.14)],
		["E07_folded", "res://assets/3d/items/item_E07_folded.glb", Vector3(0.22, 0.765, -0.14)],
		["W01", "res://assets/3d/items/item_W01.glb", Vector3(0.50, 0.795, -0.12)],
		["W02", "res://assets/3d/items/item_W02.glb", Vector3(-0.08, 0.755, 0.14)],
		["P09", "res://assets/3d/items/item_P09.glb", Vector3(0.12, 0.745, 0.14)],
		["M01", "res://assets/3d/items/item_M01.glb", Vector3(0.38, 0.738, 0.14)],
		["M02", "res://assets/3d/items/item_M02.glb", Vector3(0.58, 0.750, 0.08)],
		["M03", "res://assets/3d/items/item_M03.glb", Vector3(0.58, 0.745, 0.22)],
	]
	for pr in packed_row:
		var item_nd := _instantiate_glb(pr[1])
		if item_nd != null:
			item_nd.name = "Packed_" + str(pr[0])
			item_nd.position = pr[2]
			if str(pr[0]) == "E09_open":
				item_nd.rotation.y = PI
			table_root.add_child(item_nd)


func _apply_painterly_character_shader(node: Node) -> void:
	if _char_shader == null:
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var base_mat := mi.mesh.surface_get_material(si)
				var sm := ShaderMaterial.new()
				sm.shader = _char_shader
				var tint := Color.WHITE
				var rough := 0.86
				var metal := 0.0
				if base_mat is StandardMaterial3D:
					var std := base_mat as StandardMaterial3D
					tint = std.albedo_color
					rough = std.roughness
					metal = std.metallic
				sm.set_shader_parameter("albedo_tint", tint)
				sm.set_shader_parameter("base_roughness", rough)
				sm.set_shader_parameter("base_metallic", metal)
				# Skin/eyes get very subtle grain; cloth/straw/leather get rich hand-painted linen weave
				var is_skin_or_eye := (rough < 0.73 and metal < 0.1)
				sm.set_shader_parameter("fabric_grain_strength", 0.012 if is_skin_or_eye else 0.052)
				sm.set_shader_parameter("rim_strength", 0.22 if is_skin_or_eye else 0.36)
				mi.set_surface_override_material(si, sm)
	for c in node.get_children():
		_apply_painterly_character_shader(c)


func _build_travelers() -> void:
	player_root = _instantiate_glb("res://assets/3d/characters/char_traveler_player.glb")
	if player_root != null:
		player_root.name = "TravelerPlayer"
		_apply_painterly_character_shader(player_root)
		add_child(player_root)
		player_anim = _find_anim_player(player_root)
		_configure_loop_anims(player_anim)

	companion_root = _instantiate_glb("res://assets/3d/characters/char_traveler_companion.glb")
	if companion_root != null:
		companion_root.name = "TravelerCompanion"
		_apply_painterly_character_shader(companion_root)
		add_child(companion_root)
		companion_anim = _find_anim_player(companion_root)
		_configure_loop_anims(companion_anim)

	_apply_walk_state()


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var r := _find_anim_player(c)
		if r != null:
			return r
	return null


func _configure_loop_anims(ap: AnimationPlayer) -> void:
	if ap == null:
		return
	for aname in ap.get_animation_list():
		var anim := ap.get_animation(aname)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR


func _apply_walk_state() -> void:
	var target := "Walk" if is_walking else "Idle"
	if player_anim != null and player_anim.has_animation(target):
		player_anim.speed_scale = 1.00
		if player_anim.current_animation != target:
			player_anim.play(target, 0.28)
	if companion_anim != null and companion_anim.has_animation(target):
		# 同伴身高缩放 0.96 -> 步速 1.1160 m/s，以 1.0417x 严格锁步 1.1625 m/s，同时自然形成异频错拍！
		companion_anim.speed_scale = (1.1625 / 1.1160) if is_walking else 0.94
		if companion_anim.current_animation != target:
			companion_anim.play(target, 0.28)
			if target == "Walk":
				companion_anim.seek(0.42, true)


func _build_summer_motes() -> void:
	# 极轻开销夏季暖光微絮（24 粒，增加空气感不遮挡）
	var p := GPUParticles3D.new()
	p.name = "SummerPollenMotes"
	p.amount = 24
	p.lifetime = 6.0
	p.preprocess = 3.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(8.0, 3.0, 12.0)
	pm.direction = Vector3(0.6, 0.12, 0.25)
	pm.spread = 28.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.65
	pm.gravity = Vector3(0, -0.02, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.055, 0.055)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.albedo_color = Color(1.0, 0.96, 0.80, 0.52)
	quad.material = qmat
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)


func _make_hud_panel_style(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.45, 0.33, 0.25, 0.90)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _make_hud_label(txt: String, fsize: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	return l


func _build_overlay_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.name = "BenchmarkHudLayer"
	add_child(hud_layer)

	# 仅用于 P0 验收的只读主界面构图叠加预览（按 H 键切换，完全自包含不依赖其他脚本）
	hud_preview_root = Control.new()
	hud_preview_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_preview_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_preview_root.visible = false
	hud_layer.add_child(hud_preview_root)

	var ink_dark := Color(0.22, 0.16, 0.12, 1.0)
	var ink_muted := Color(0.42, 0.34, 0.26, 1.0)
	var paper_bg := Color(0.95, 0.91, 0.84, 0.88)

	var top_bar := PanelContainer.new()
	top_bar.add_theme_stylebox_override("panel", _make_hud_panel_style(paper_bg))
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.offset_left = 20
	top_bar.offset_right = -20
	top_bar.offset_top = 14
	top_bar.offset_bottom = 64
	hud_preview_root.add_child(top_bar)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 24)
	top_bar.add_child(hrow)
	hrow.add_child(_make_hud_label("14 岁 · 少年 · 夏", 18, ink_dark))
	var l2 := _make_hud_label("金币 18   |   水 92   食 88   体 90   神 94   |   背包：小布皮背包（E09）", 16, ink_muted)
	l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(l2)

	var comp_card := PanelContainer.new()
	comp_card.add_theme_stylebox_override("panel", _make_hud_panel_style(paper_bg))
	comp_card.anchor_top = 1.0
	comp_card.anchor_bottom = 1.0
	comp_card.offset_left = 20
	comp_card.offset_right = 340
	comp_card.offset_top = -124
	comp_card.offset_bottom = -20
	hud_preview_root.add_child(comp_card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	comp_card.add_child(cv)
	cv.add_child(_make_hud_label("苏知夏 · 同行旅伴（熟悉）", 17, ink_dark))
	cv.add_child(_make_hud_label("同行第 2/15 年 · 本年可互动 1 次\n[聊天]  [赠礼]  [互动]  [表白]", 15, ink_muted))

	var bag_btn := PanelContainer.new()
	bag_btn.add_theme_stylebox_override("panel", _make_hud_panel_style(Color(0.95, 0.91, 0.84, 0.90)))
	bag_btn.anchor_left = 1.0
	bag_btn.anchor_right = 1.0
	bag_btn.anchor_top = 1.0
	bag_btn.anchor_bottom = 1.0
	bag_btn.offset_left = -210
	bag_btn.offset_right = -20
	bag_btn.offset_top = -70
	bag_btn.offset_bottom = -20
	hud_preview_root.add_child(bag_btn)
	var bl := _make_hud_label("展开行囊 (E09)", 17, ink_dark)
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bag_btn.add_child(bl)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_SPACE:
			is_walking = not is_walking
			_apply_walk_state()
		elif k == KEY_C:
			use_legacy_camera = not use_legacy_camera
		elif k == KEY_V:
			closeup_travelers = not closeup_travelers
		elif k == KEY_I:
			inspect_item_table = not inspect_item_table
		elif k == KEY_H:
			hud_preview_root.visible = not hud_preview_root.visible
		elif k == KEY_F11:
			var win := get_window()
			win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


static func get_road_ds_dz(z_pos: float) -> float:
	var dx := (get_road_x(z_pos - 0.15) - get_road_x(z_pos + 0.15)) / -0.30
	var dy := (get_road_y(z_pos - 0.15) - get_road_y(z_pos + 0.15)) / -0.30
	return sqrt(1.0 + dx * dx + dy * dy)


func _process(delta: float) -> void:
	if is_walking:
		# 严格按弯曲起伏道路的真实 3D 弧长推进，避免弯道/坡道上步速超前导致滑步！
		var ds_dz := get_road_ds_dz(travel_z)
		travel_z -= (WALK_SPEED * delta) / ds_dz
		if travel_z < -62.0:
			travel_z = -2.0
	_update_travelers_and_camera(delta)


func set_travel_z(z: float, anim_time: float = -1.0) -> void:
	travel_z = z
	if anim_time >= 0.0:
		if player_anim != null and player_anim.has_animation("Walk"):
			player_anim.play("Walk")
			player_anim.seek(fposmod(anim_time, player_anim.current_animation_length), true)
		if companion_anim != null and companion_anim.has_animation("Walk"):
			companion_anim.play("Walk")
			companion_anim.seek(fposmod(anim_time + 0.48, companion_anim.current_animation_length), true)
	_update_travelers_and_camera(0.0)


func set_hud_preview_visible(vis: bool) -> void:
	if hud_preview_root != null:
		hud_preview_root.visible = vis


func _update_travelers_and_camera(_delta: float) -> void:
	var rx := get_road_x(travel_z)
	var tang := get_road_tangent(travel_z)
	var tang_ahead := get_road_tangent(travel_z - 2.0)
	var yaw := atan2(-tang.x, -tang.z)
	var yaw_ahead := atan2(-tang_ahead.x, -tang_ahead.z)
	# 道路坡度前倾与弯道柔和侧倾（仅在行走时微弱响应地形起伏，待机恢复自然站姿）
	var slope_pitch := clampf(-tang.y * 0.24, -0.055, 0.065) if is_walking else 0.0
	var curve_bank := clampf(wrapf(yaw_ahead - yaw, -PI, PI) * 0.16, -0.045, 0.045) if is_walking else 0.0

	# 两位旅人并肩略微错位，脚底精确贴合起伏路面高度 get_terrain_height()
	if player_root != null:
		var px := rx - 0.46
		var pz := travel_z
		player_root.position = Vector3(px, get_terrain_height(px, pz), pz)
		player_root.rotation = Vector3(slope_pitch, yaw, curve_bank)

	if companion_root != null:
		var cx := rx + 0.48
		var cz := travel_z + 0.34
		var ctang := get_road_tangent(cz)
		var cyaw := atan2(-ctang.x, -ctang.z)
		var cslope := clampf(-ctang.y * 0.22, -0.05, 0.06) if is_walking else 0.0
		companion_root.position = Vector3(cx, get_terrain_height(cx, cz), cz)
		companion_root.rotation = Vector3(cslope, cyaw, curve_bank * 0.9)

	# 远山与云随道路轻微视差移动，保证 60-100m 行进中远景始终完整饱满
	if horizon_root != null:
		horizon_root.position = Vector3(rx * 0.25, 0.0, travel_z * 0.55)

	var motes := get_node_or_null("SummerPollenMotes") as Node3D
	if motes != null:
		motes.position = Vector3(rx, get_road_y(travel_z) + 2.4, travel_z - 6.0)

	if camera == null:
		return
	if inspect_item_table:
		camera.fov = 38.0
		camera.position = table_pos + Vector3(-0.35, 0.85, 1.55)
		camera.look_at(table_pos + Vector3(0.05, 0.08, -0.02), Vector3.UP)
		return

	var base_y := get_road_y(travel_z)
	if closeup_travelers:
		camera.fov = 40.0
		camera.position = Vector3(rx + 0.85, base_y + 1.58, travel_z + 2.95)
		camera.look_at(Vector3(rx, base_y + 1.05, travel_z + 0.10), Vector3.UP)
		return
	if use_legacy_camera:
		# 严格对齐旧 main.tscn CameraRig 参数（用于 1:1 同机位改前/改后对比）
		camera.fov = 52.0
		var side_angle := 0.24
		var cam_dist := 6.6
		var cam_height := 3.4
		camera.position = Vector3(rx + sin(side_angle) * cam_dist, base_y + cam_height, travel_z + cos(side_angle) * cam_dist)
		var look_z := travel_z - 5.0
		camera.look_at(Vector3(get_road_x(look_z), get_road_y(look_z) + 1.35, look_z), Vector3.UP)
	else:
		# P0 清单建议真实 PC 游戏相机：FOV 48°, 距人物 5.3m, 离地 2.75m, 俯角 ~13°, 人物占画高 ~30%
		camera.fov = 48.0
		var side_angle := 0.16
		var cam_dist := 5.35
		var cam_height := 2.75
		camera.position = Vector3(rx + sin(side_angle) * cam_dist, base_y + cam_height, travel_z + cos(side_angle) * cam_dist)
		var look_z := travel_z - 6.2
		camera.look_at(Vector3(get_road_x(look_z), get_road_y(look_z) + 1.48, look_z), Vector3.UP)
