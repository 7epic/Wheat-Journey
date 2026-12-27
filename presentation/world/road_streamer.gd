class_name RoadStreamer
extends Node3D
## 温暖手绘水粉绘本世界流式场景组件：四季水粉调色脚本 + 人生阶段天光渐变 + 吉卜力叶簇林木、清溪原木桥与五层水彩远山

signal lighting_applied(season: int, sun_direction: Vector3, twilight: float)

const CHUNK_COUNT: int = 10
const CHUNK_LENGTH: float = 14.0
const BIOME_COUNT: int = 6
const BIOME_LEN: float = 42.0
const BIOME_CYCLE_LEN: float = 252.0 # 6 生态 × 42m（清溪麦谷 -> 飞瀑红峡 -> 幽深秘林 -> 无垠草原 -> 起伏丘陵 -> 金黄麦田）

const BROADLEAF_PATHS: Array[String] = [
	"res://assets/3d/env/env_tree_broadleaf_01.glb",
	"res://assets/3d/env/env_tree_broadleaf_02.glb",
	"res://assets/3d/env/env_tree_broadleaf_03.glb",
]
const PINE_PATHS: Array[String] = [
	"res://assets/3d/env/env_tree_pine_01.glb",
	"res://assets/3d/env/env_tree_pine_02.glb",
	"res://assets/3d/env/env_tree_pine_03.glb",
]
const MAPLE_PATHS: Array[String] = [
	"res://assets/3d/env/env_tree_maple_01.glb",
	"res://assets/3d/env/env_tree_maple_02.glb",
	"res://assets/3d/env/env_tree_maple_03.glb",
]
const WINTER_BARE_PATHS: Array[String] = [
	"res://assets/3d/env/env_tree_winter_bare_01.glb",
	"res://assets/3d/env/env_tree_winter_bare_02.glb",
]
const BUSH_PATHS: Array[String] = [
	"res://assets/3d/env/env_bush_01.glb",
	"res://assets/3d/env/env_bush_02.glb",
	"res://assets/3d/env/env_bush_03.glb",
	"res://assets/3d/env/env_bush_04.glb",
]
const ROCK_PATHS: Array[String] = [
	"res://assets/3d/env/env_rock_01.glb",
	"res://assets/3d/env/env_rock_02.glb",
	"res://assets/3d/env/env_rock_03.glb",
	"res://assets/3d/env/env_rock_04.glb",
	"res://assets/3d/env/env_rock_05.glb",
	"res://assets/3d/env/env_rock_06.glb",
]
const GRASS_PATHS: Array[String] = [
	"res://assets/3d/env/env_grass_01.glb",
	"res://assets/3d/env/env_grass_02.glb",
	"res://assets/3d/env/env_grass_03.glb",
	"res://assets/3d/env/env_grass_04.glb",
]
const WHEAT_PATHS: Array[String] = [
	"res://assets/3d/env/env_wheat_01.glb",
	"res://assets/3d/env/env_wheat_02.glb",
]
const WILDFLOWER_PATHS: Array[String] = [
	"res://assets/3d/env/env_wildflower_01.glb",
	"res://assets/3d/env/env_wildflower_02.glb",
	"res://assets/3d/env/env_wildflower_03.glb",
	"res://assets/3d/env/env_wildflower_04.glb",
]

var registry: AssetRegistry
var sun: DirectionalLight3D
var world_env: WorldEnvironment

var chunks_root: Node3D
var horizon_root: Node3D
var near_clouds_root: Node3D
var cinema_atmosphere: CinemaAtmosphereBuilder
var creek_fish: CreekFishDirector
var distant_vista: DistantVistaDirector
var scenic_builder: ScenicPropsBuilder
var _last_travel_z: float = 0.0
var landmark_root: Node3D
var weather_particles: GPUParticles3D
var _weather_proc_mat: ParticleProcessMaterial
var _weather_draw_mat: StandardMaterial3D

var road_chunks: Array[Node3D] = []
var _spin_hubs: Array[Node3D] = []
var _town_npcs: Array[Dictionary] = []
var _pending_town_npc_jobs: Array[Dictionary] = []
var _pending_town_chunk_rebuilds: Array[Node3D] = []
var _preloaded_town_node: Node3D = null
var _preloaded_town_age: int = -1
var _preloaded_town_z: float = 0.0
var _town_clearing_reserved_age: int = -1
var candidate_rig: CharacterRigView = null
var roadside_campfire: Node3D = null
var _hidden_clearing_props: Array[Node3D] = []
var _hidden_clearing_mm: Array[Dictionary] = []
var _has_active_clearing: bool = false
var _active_clearing_center: Vector2 = Vector2.ZERO
var _active_clearing_radii: Vector2 = Vector2.ZERO
var _campfire_anim_t: float = 0.0

# 共享水粉绘本 Shader 材质（切季 / 人生天光推移均 O(1) 瞬时更新全场）
var terrain_mat: ShaderMaterial
var tree_foliage_mat: ShaderMaterial
var pine_foliage_mat: ShaderMaterial
var maple_foliage_mat: ShaderMaterial
var bush_foliage_mat: ShaderMaterial
var reed_foliage_mat: ShaderMaterial
var grass_foliage_mat: ShaderMaterial
var flower_foliage_mat: ShaderMaterial
var wheat_foliage_mat: ShaderMaterial
var rock_season_mat: ShaderMaterial
var terrain_block_mat: ShaderMaterial

# 手绘叶簇外轮廓片材质
var broadleaf_card_mat: ShaderMaterial
var maple_card_mat: ShaderMaterial
var pine_card_mat: ShaderMaterial
var bush_card_mat: ShaderMaterial

# 统一手绘木纹/树皮、水彩溪流、远山水彩与双层体积云材质
var bark_wood_mat: ShaderMaterial
var water_mat: ShaderMaterial
var cloud_mat: ShaderMaterial
var volumetric_sky_mat: ShaderMaterial
var brush_card_mat: ShaderMaterial
var pencil_post_mat: ShaderMaterial = null
var _near_cloud_mats: Array[ShaderMaterial] = []
var _near_cloud_entries: Array[Dictionary] = []
var _ridge_mats: Array[ShaderMaterial] = []
var _ridge_entries: Array[Dictionary] = []

var _grass_meshes: Array[Mesh] = []
var _wheat_meshes: Array[Mesh] = []
var _flower_meshes: Array[Mesh] = []
var _brush_card_mesh: Mesh = null
var _current_season: int = 0
var _current_age: int = 16
var _last_sh_tint: Color = Color(0.44, 0.50, 0.84)
var _last_lit_tint: Color = Color(1.12, 1.06, 0.92)


func setup(p_registry: AssetRegistry, p_sun: DirectionalLight3D, p_env: WorldEnvironment) -> void:
	registry = p_registry
	sun = p_sun
	world_env = p_env

	_init_shared_materials()
	_cache_groundcover_meshes()
	scenic_builder = ScenicPropsBuilder.new()
	scenic_builder.setup(registry, bark_wood_mat, rock_season_mat)
	scenic_builder.set_foliage_materials(
		tree_foliage_mat, pine_foliage_mat, maple_foliage_mat,
		bush_foliage_mat, flower_foliage_mat,
		broadleaf_card_mat, pine_card_mat, maple_card_mat, bush_card_mat,
		bark_wood_mat
	)

	chunks_root = Node3D.new()
	chunks_root.name = "RoadChunks"
	add_child(chunks_root)

	horizon_root = Node3D.new()
	horizon_root.name = "HorizonBackdrop"
	add_child(horizon_root)

	near_clouds_root = Node3D.new()
	near_clouds_root.name = "NearVolumetricClouds"
	add_child(near_clouds_root)

	cinema_atmosphere = CinemaAtmosphereBuilder.new()
	cinema_atmosphere.name = "CinemaAtmosphere"
	add_child(cinema_atmosphere)
	cinema_atmosphere.setup(registry)

	creek_fish = CreekFishDirector.new()
	creek_fish.name = "CreekFishEcosystem"
	add_child(creek_fish)
	creek_fish.setup(registry)

	distant_vista = DistantVistaDirector.new()
	distant_vista.name = "DistantVistaDirector"
	add_child(distant_vista)
	distant_vista.setup(registry)

	landmark_root = Node3D.new()
	landmark_root.name = "StationLandmarks"
	add_child(landmark_root)

	_setup_volumetric_sky()
	_build_horizon_and_clouds()
	_build_weather_particles()
	_rebuild_all_chunks(0.0)
	apply_season(0)


func _init_shared_materials() -> void:
	if registry.terrain_shader != null:
		terrain_mat = ShaderMaterial.new()
		terrain_mat.shader = registry.terrain_shader
		if registry.tex_gouache_detail != null:
			terrain_mat.set_shader_parameter("gouache_broad_tex", registry.tex_gouache_detail)
		if registry.tex_gouache_normal != null:
			terrain_mat.set_shader_parameter("gouache_normal_tex", registry.tex_gouache_normal)
		if registry.tex_impasto_brush != null:
			terrain_mat.set_shader_parameter("impasto_brush_tex", registry.tex_impasto_brush)
		elif registry.tex_gouache_detail != null:
			terrain_mat.set_shader_parameter("impasto_brush_tex", registry.tex_gouache_detail)
		if registry.tex_impasto_normal != null:
			terrain_mat.set_shader_parameter("impasto_normal_tex", registry.tex_impasto_normal)
		elif registry.tex_gouache_normal != null:
			terrain_mat.set_shader_parameter("impasto_normal_tex", registry.tex_gouache_normal)
		if registry.tex_earth_brush != null:
			terrain_mat.set_shader_parameter("earth_brush_tex", registry.tex_earth_brush)
		elif registry.tex_gouache_detail != null:
			terrain_mat.set_shader_parameter("earth_brush_tex", registry.tex_gouache_detail)

	if registry.foliage_shader != null:
		tree_foliage_mat = _make_foliage_mat(0.040, 5.4, 0.14, 0.30, 0.92, 0.20, 0.20)
		pine_foliage_mat = _make_foliage_mat(0.026, 5.8, 0.16, 0.24, 0.92, 0.22, 0.20)
		maple_foliage_mat = _make_foliage_mat(0.044, 5.2, 0.14, 0.34, 0.90, 0.20, 0.22)
		bush_foliage_mat = _make_foliage_mat(0.028, 0.85, 0.20, 0.28, 0.92, 0.35, 0.22)
		reed_foliage_mat = _make_foliage_mat(0.068, 1.15, 0.24, 0.30, 0.90, 0.40, 0.18)
		grass_foliage_mat = _make_foliage_mat(0.052, 0.60, 0.30, 0.26, 0.92, 0.32, 0.20)
		flower_foliage_mat = _make_foliage_mat(0.052, 0.58, 0.24, 0.30, 0.88, 0.40, 0.16)
		wheat_foliage_mat = _make_foliage_mat(0.082, 0.95, 0.30, 0.42, 0.88, 0.30, 0.18)
		wheat_foliage_mat.set_shader_parameter("wave_sheen_strength", 0.44)
		var slope_rock_sh := load("res://assets/shaders/stylized_slope_rock.gdshader") as Shader
		if slope_rock_sh != null:
			rock_season_mat = ShaderMaterial.new()
			rock_season_mat.shader = slope_rock_sh
			if registry.tex_gouache_detail != null:
				rock_season_mat.set_shader_parameter("gouache_detail_tex", registry.tex_gouache_detail)
			rock_season_mat.set_shader_parameter("roughness_val", 0.94)
			rock_season_mat.set_shader_parameter("brush_scale", 0.42)
			rock_season_mat.set_shader_parameter("brush_strength", 0.24)
		else:
			rock_season_mat = _make_foliage_mat(0.0, 1.0, 0.0, 0.0, 0.94, 0.36, 0.28)
		terrain_block_mat = _make_foliage_mat(0.0, 1.0, 0.0, 0.0, 0.95, 0.16, 0.24)

	if registry.leafcard_shader != null:
		broadleaf_card_mat = _make_card_mat(registry.tex_leaf_cluster, 0.042, 5.2, 0.52)
		maple_card_mat = _make_card_mat(registry.tex_leaf_cluster, 0.048, 5.0, 0.56)
		pine_card_mat = _make_card_mat(registry.tex_pine_cluster, 0.028, 5.6, 0.38)
		bush_card_mat = _make_card_mat(registry.tex_leaf_cluster, 0.030, 0.85, 0.44)

	if registry.solid_painterly_shader != null:
		bark_wood_mat = ShaderMaterial.new()
		bark_wood_mat.shader = registry.solid_painterly_shader
		if registry.tex_bark_wood != null:
			bark_wood_mat.set_shader_parameter("detail_tex", registry.tex_bark_wood)
		if registry.tex_gouache_normal != null:
			bark_wood_mat.set_shader_parameter("normal_tex", registry.tex_gouache_normal)
		bark_wood_mat.set_shader_parameter("triplanar_scale", 0.72)
		bark_wood_mat.set_shader_parameter("detail_strength", 0.34)
		bark_wood_mat.set_shader_parameter("normal_depth", 0.24)
		bark_wood_mat.set_shader_parameter("roughness_val", 0.93)

		cloud_mat = ShaderMaterial.new()
		cloud_mat.shader = registry.solid_painterly_shader
		if registry.tex_gouache_detail != null:
			cloud_mat.set_shader_parameter("detail_tex", registry.tex_gouache_detail)
		cloud_mat.set_shader_parameter("triplanar_scale", 0.08)
		cloud_mat.set_shader_parameter("detail_strength", 0.14)
		cloud_mat.set_shader_parameter("normal_depth", 0.0)
		cloud_mat.set_shader_parameter("is_cloud", 1.0)
		cloud_mat.set_shader_parameter("roughness_val", 0.98)

	if registry.water_shader != null:
		water_mat = ShaderMaterial.new()
		water_mat.shader = registry.water_shader
		if registry.tex_water_wash != null:
			water_mat.set_shader_parameter("water_horiz_tex", registry.tex_water_wash)
		water_mat.set_shader_parameter("flow_speed", 0.55)
		water_mat.set_shader_parameter("freeze_amount", 0.0)

	var bc_sh := load("res://assets/shaders/stylized_brush_card.gdshader") as Shader
	if bc_sh != null:
		brush_card_mat = ShaderMaterial.new()
		brush_card_mat.shader = bc_sh
		if registry.tex_gouache_detail != null:
			brush_card_mat.set_shader_parameter("gouache_tex", registry.tex_gouache_detail)
		brush_card_mat.set_shader_parameter("wind_strength", 0.042)
	_brush_card_mesh = _build_impasto_card_mesh()


func _build_impasto_card_mesh() -> Mesh:
	## 细长斜刷立体油画笔触簇（3 片纤细斜掠画笔条带，融入草坡与花野，打破光滑坡面轮廓而不成棉球团）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := [
		[0.0,  0.46,  0.00, 0.00, 0.085, 0.34],
		[2.15, 0.56,  0.07, 0.04, 0.075, 0.28],
		[4.25, 0.42, -0.06, 0.05, 0.080, 0.31],
	]
	for bl in blades:
		var yaw: float = float(bl[0])
		var tilt: float = float(bl[1])
		var ox: float = float(bl[2])
		var oz: float = float(bl[3])
		var hw: float = float(bl[4])
		var hh: float = float(bl[5])
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
		var off := Vector3(ox, 0.0, oz)
		var p0 := off + b * Vector3(-hw, 0.0, 0.0)
		var p1 := off + b * Vector3( hw, 0.0, 0.0)
		var p2 := off + b * Vector3( hw * 0.75, hh, 0.0)
		var p3 := off + b * Vector3(-hw * 0.75, hh, 0.0)
		var n_up := Vector3(0.0, 0.96, 0.28).normalized()
		st.set_normal(n_up); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
		st.set_normal(n_up); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p1)
		st.set_normal(n_up); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)
		st.set_normal(n_up); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
		st.set_normal(n_up); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)
		st.set_normal(n_up); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p3)
	return st.commit()


func _make_foliage_mat(wind_str: float, sway_h: float, root_ao: float, backlight: float, rough: float, b_scale: float, b_str: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = registry.foliage_shader
	if registry.tex_gouache_detail != null:
		sm.set_shader_parameter("gouache_detail_tex", registry.tex_gouache_detail)
	sm.set_shader_parameter("wind_strength", wind_str)
	sm.set_shader_parameter("sway_height_ref", sway_h)
	sm.set_shader_parameter("root_ao_strength", root_ao)
	sm.set_shader_parameter("backlight_amount", backlight)
	sm.set_shader_parameter("roughness_val", rough)
	sm.set_shader_parameter("brush_scale", b_scale)
	sm.set_shader_parameter("brush_strength", b_str)
	return sm


func _make_card_mat(tex: Texture2D, wind_str: float, sway_h: float, backlight: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = registry.leafcard_shader
	if tex != null:
		sm.set_shader_parameter("leaf_card_tex", tex)
	sm.set_shader_parameter("wind_strength", wind_str)
	sm.set_shader_parameter("sway_height_ref", sway_h)
	sm.set_shader_parameter("backlight_amount", backlight)
	return sm


func _cache_groundcover_meshes() -> void:
	_grass_meshes.clear()
	for p in GRASS_PATHS:
		var m := registry.extract_first_mesh(p)
		if m != null:
			_grass_meshes.append(m)
	_wheat_meshes.clear()
	for p in WHEAT_PATHS:
		var m := registry.extract_first_mesh(p)
		if m != null:
			_wheat_meshes.append(m)
	_flower_meshes.clear()
	for p in WILDFLOWER_PATHS:
		var m := registry.extract_first_mesh(p)
		_flower_meshes.append(m)


static func get_biome_weights(z_pos: float) -> Array[float]:
	## 6 大生态平滑连续分区权重（每段 42m，18m 过渡带，总周期 252m，保证 C1 光滑无接缝）：
	## 0=清溪麦谷(有河), 1=飞瀑红峡(瀑潭断河+红岩崖壁), 2=幽深秘林(无河密林), 3=无垠草原(无河开阔高坡), 4=起伏丘陵(无河连绵小山丘), 5=无边金麦田(无河麦海->末端涌泉回河)
	if z_pos >= -14.0:
		return [1.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var dist := -z_pos + 12.0
	var u := fposmod(dist, BIOME_CYCLE_LEN) / BIOME_LEN # [0.0 .. 6.0)
	var weights: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var blend_w := 0.24 # 过渡半宽约 10m
	var w_sum := 0.0
	for k in range(BIOME_COUNT):
		var center := float(k) + 0.5
		var d := absf(u - center)
		d = minf(d, float(BIOME_COUNT) - d)
		var wk := 1.0 - smoothstep(0.5 - blend_w, 0.5 + blend_w, d)
		weights[k] = wk
		w_sum += wk
	if w_sum > 0.0001:
		for k in range(BIOME_COUNT):
			weights[k] /= w_sum
	else:
		weights[0] = 1.0
	return weights


static func get_dominant_biome(z_pos: float) -> int:
	var w := get_biome_weights(z_pos)
	var best_i := 0
	var best_v := w[0]
	for k in range(1, BIOME_COUNT):
		if w[k] > best_v:
			best_v = w[k]
			best_i = k
	return best_i


static func get_creek_presence(z_pos: float) -> float:
	## 河流连续存在权重：0 生态清溪谷全程为 1.0；进入 1 生态飞瀑红峡后汇入瀑布水潭并彻底断河(0.0)；
	## 穿行秘林/草原/小山丘/麦田全程无河；至 5 生态末端涌泉重新平缓流出！
	if z_pos >= -26.0:
		return 1.0
	var dist := -z_pos + 12.0
	var u := fposmod(dist, BIOME_CYCLE_LEN) / BIOME_LEN
	# u in [0.0 .. 1.24] 有河；[1.24 .. 1.48] 瀑布潭收束断河；[5.78 .. 6.0] 泉眼复涌
	if u <= 1.20:
		return 1.0
	elif u < 1.48:
		return 1.0 - smoothstep(1.20, 1.48, u)
	elif u > 5.76:
		return smoothstep(5.76, 5.98, u)
	return 0.0


static func get_road_x(z_pos: float) -> float:
	# 更舒展灵动的盘山蜿蜒曲线（小山丘与峡谷弯道立体感大幅增强）
	return sin(z_pos * 0.055) * 4.8 + cos(z_pos * 0.024) * 2.4 + sin(z_pos * 0.095) * 0.65


static func get_road_y(z_pos: float) -> float:
	# 真正有爬坡、岭脊、下坡入谷的立体起伏道路（最大坡度严格控在 11° 以内，行走顺滑镜头不眩晕）
	var w := get_biome_weights(z_pos)
	# 宏观生态海拔：清溪谷(0.3m) -> 飞瀑峡谷(1.5m) -> 秘林缓坡(3.8m) -> 无垠高草原(5.4m) -> 起伏丘陵(3.2m) -> 金黄麦原(1.8m)
	var macro_y := w[0] * 0.30 + w[1] * 1.45 + w[2] * 3.85 + w[3] * 5.40 + w[4] * 3.25 + w[5] * 1.85
	# 小山丘段(w[4])叠加更明显的多峰滚丘起伏，其余生态保持舒缓坡浪
	var hill_boost := 1.0 + w[4] * 0.72 + w[3] * 0.25
	var roll_y := (sin(z_pos * 0.072) * 1.25 + cos(z_pos * 0.039) * 0.78 + sin(z_pos * 0.145) * 0.22) * hill_boost
	return macro_y + roll_y


static func get_creek_lat(z_pos: float) -> float:
	# 河流在接近瀑布断河口时优雅向左侧岩壁弯折收束
	var base_lat := -5.5 + sin(z_pos * 0.088) * 1.15 + cos(z_pos * 0.195) * 0.42
	var cp := get_creek_presence(z_pos)
	return base_lat - (1.0 - cp) * 2.8


static func get_creek_half_w(z_pos: float) -> float:
	var raw_w := 1.68 + 0.52 * sin(z_pos * 0.145 + 0.7) + 0.25 * cos(z_pos * 0.29)
	return raw_w * lerpf(0.55, 1.0, get_creek_presence(z_pos))


static func get_road_ds_dz(z_pos: float) -> float:
	var dx := (get_road_x(z_pos - 0.15) - get_road_x(z_pos + 0.15)) / -0.30
	var dy := (get_road_y(z_pos - 0.15) - get_road_y(z_pos + 0.15)) / -0.30
	return sqrt(1.0 + dx * dx + dy * dy)


static func get_road_tangent(z_pos: float) -> Vector3:
	var p0 := Vector3(get_road_x(z_pos + 0.5), get_road_y(z_pos + 0.5), z_pos + 0.5)
	var p1 := Vector3(get_road_x(z_pos - 0.5), get_road_y(z_pos - 0.5), z_pos - 0.5)
	return (p1 - p0).normalized()


static var _has_town_clearing: bool = false
static var _town_clearing_rect: Rect2 = Rect2()
static var _town_clearing_y: float = 0.0
static var _has_campfire_clearing: bool = false
static var _campfire_clearing_center: Vector2 = Vector2.ZERO
static var _campfire_clearing_y: float = 0.0


static func get_side_openness(z_pos: float, side_sign: float) -> float:
	## 按 6 大生态精准驱动左右开合度（0=峭壁/密林紧夹，1=无垠草原/麦田大视野），平滑过渡不生硬
	var w := get_biome_weights(z_pos)
	var phase := 0.35 if side_sign < 0.0 else 2.05
	var wave := clampf(smoothstep(-0.35, 0.55, sin(z_pos * 0.044 + phase) * 0.72 + cos(z_pos * 0.023 - phase * 0.7) * 0.48), 0.0, 1.0)
	var open_creek := lerpf(0.35, 0.78, wave)
	var open_gorge := 0.06 # 飞瀑红峡：两侧高崖夹道
	var open_forest := 0.12 # 幽深秘林：古树遮天围合
	var open_prairie := 0.96 # 无垠草原：天高地阔大平视野
	var open_hills := lerpf(0.45, 0.78, wave) # 起伏丘陵：半开阔滚丘
	var open_wheat := 0.92 # 无边麦田：开阔金浪平原
	return clampf(
		w[0] * open_creek + w[1] * open_gorge + w[2] * open_forest +
		w[3] * open_prairie + w[4] * open_hills + w[5] * open_wheat,
		0.0, 1.0
	)


static func get_terrain_height(x: float, z: float) -> float:
	var rx := get_road_x(z)
	var ry := get_road_y(z)
	var lat := x - rx
	var alat := absf(lat)

	var crown := 0.045 * exp(-pow(alat / 0.85, 2.0))
	var rut := -0.032 * exp(-pow((alat - 0.68) / 0.24, 2.0))
	var road_profile := crown + rut

	var bank_blend := clampf((alat - 1.55) / 3.8, 0.0, 1.0)
	bank_blend = bank_blend * bank_blend * (3.0 - 2.0 * bank_blend)

	var side_sign := 1.0 if lat >= 0.0 else -1.0
	var w := get_biome_weights(z)
	var dist_t := clampf((alat - 1.6) / 14.5, 0.0, 1.0)
	var hill_wave := (
		sin(z * 0.075 + side_sign * 1.35) * 1.35
		+ cos(x * 0.095 - z * 0.042) * 1.15
		+ sin((x + z) * 0.16) * 0.38
	)

	# 1) 清溪麦谷 (w0)：缓和林坡 + 溪谷
	var h_creek := (0.65 * clampf((alat - 1.8) / 5.5, 0.0, 1.0) + hill_wave * 0.45 + pow(dist_t, 1.3) * 2.4)
	# 2) 飞瀑红峡 (w1)：两侧高耸层叠红岩峭壁（+7.5~10.5m），极具峡谷压迫纵深感！
	var gorge_wall := smoothstep(2.2, 11.5, alat) * (7.8 + 2.2 * sin(z * 0.11 + side_sign)) + sin(alat * 0.45) * 0.45
	var h_gorge := gorge_wall + hill_wave * 0.35
	# 3) 幽深秘林 (w2)：柔和丰润林坡护堤（+3.2~4.6m）
	var h_forest := clampf((alat - 1.8) / 5.0, 0.0, 1.0) * 1.45 + hill_wave * 0.62 + pow(dist_t, 1.25) * 3.6
	# 4) 无垠草原 (w3)：左侧辽阔俯瞰谷地缓降(-3.6m)，右侧舒缓宽广缓坡草甸(+1.4m)
	var prairie_slope := (-3.6 * smoothstep(2.6, 18.0, alat)) if side_sign < 0.0 else (1.45 * pow(dist_t, 1.25))
	var h_prairie := prairie_slope + hill_wave * 0.32
	# 5) 起伏丘陵 (w4)：流畅连绵的缓坡小山丘（自然起伏不陡峭，草坡/树/农舍自然融合）
	var mound_a := sin(z * 0.082 + side_sign * 0.8) * cos(x * 0.078) * 2.15
	var mound_b := sin(z * 0.052 - x * 0.064) * 1.25
	var h_hills := (mound_a + mound_b + pow(dist_t, 1.25) * 2.2 + 0.55)
	# 6) 无边金麦田 (w5)：宽阔柔和梯田式麦浪缓丘
	var h_wheat := hill_wave * 0.28 + pow(dist_t, 1.35) * 1.35 + sin(z * 0.06 + side_sign) * 0.45

	var side_h := (
		w[0] * h_creek + w[1] * h_gorge + w[2] * h_forest +
		w[3] * h_prairie + w[4] * h_hills + w[5] * h_wheat
	) * bank_blend

	# 仅在河流存在区段下切河槽，并在瀑布口 (u ≈ 1.28) 精准下切平滑圆形瀑潭凹盆，确保飞瀑水帘与涟漪水潭绝不被山坡吞没！
	var cp := get_creek_presence(z)
	var creek_trough := 0.0
	var wf_basin_w := 0.0
	if cp > 0.001:
		var creek_d := absf(lat - get_creek_lat(z))
		var chw := maxf(get_creek_half_w(z), 0.35)
		var pool_cove := sin(clampf(cp, 0.0, 1.0) * PI)
		var cove_w := chw * (1.95 + pool_cove * 1.45)
		var creek_valley := exp(-pow(creek_d / cove_w, 2.0)) * maxf(cp, pool_cove * 0.94)
		creek_trough = exp(-pow(creek_d / (chw * (1.22 + pool_cove * 0.60)), 2.0)) * maxf(cp, pool_cove * 0.82)
		side_h *= (1.0 - creek_valley)

	# 精准瀑潭与岩湾凹盆雕刻（与 _populate_chunk_creek 同一数据源 u_wf = 1.28，给瀑布暖岩凹湾留出自然山体空间而不吞没岩壁）
	if z < -14.0:
		var dist_wf := -z + 12.0
		var cycle_idx := floorf(dist_wf / BIOME_CYCLE_LEN)
		var wf_z_exact := -(cycle_idx * BIOME_CYCLE_LEN + 1.28 * BIOME_LEN - 12.0)
		var dz_pool := z - (wf_z_exact + 2.35)
		if absf(dz_pool) < 9.5:
			var wf_x_exact := get_road_x(wf_z_exact) + get_creek_lat(wf_z_exact) - 0.75
			var dx_pool := x - wf_x_exact
			var r_pool := sqrt(dx_pool * dx_pool * 0.86 + dz_pool * dz_pool * 0.70)
			wf_basin_w = 1.0 - smoothstep(2.8, 7.6, r_pool)
			side_h *= (1.0 - wf_basin_w * 0.98)

	var raw_h := ry + road_profile * (1.0 - bank_blend) + side_h - 0.88 * maxf(creek_trough, wf_basin_w * 0.95)
	if _has_campfire_clearing:
		var d_cf := Vector2(x - _campfire_clearing_center.x, z - _campfire_clearing_center.y).length()
		var flat_r := 3.85
		var outer_r := 9.60
		if d_cf < outer_r:
			var t_cf := clampf((d_cf - flat_r) / (outer_r - flat_r), 0.0, 1.0)
			var w_cf := 1.0 - t_cf * t_cf * (3.0 - 2.0 * t_cf)
			# 保护道路中线与左侧溪谷河道，右侧平滑衔接到与路面齐平的营地平地台地
			var road_guard := smoothstep(rx - 0.35, rx + 1.15, x)
			raw_h = lerpf(raw_h, _campfire_clearing_y, w_cf * road_guard)
	if _has_town_clearing:
		var dx := maxf(maxf(_town_clearing_rect.position.x - x, x - _town_clearing_rect.end.x), 0.0)
		var dz := maxf(maxf(_town_clearing_rect.position.y - z, z - _town_clearing_rect.end.y), 0.0)
		var dist := Vector2(dx, dz).length()
		if dist < 7.5:
			var t := clampf(dist / 7.5, 0.0, 1.0)
			var w_tc := 1.0 - t * t * (3.0 - 2.0 * t)
			return lerpf(raw_h, _town_clearing_y, w_tc)
	return raw_h


func reset(season_idx: int, travel_z: float) -> void:
	_has_town_clearing = false
	_has_campfire_clearing = false
	clear_landmark(true)
	_current_season = season_idx % 4
	_rebuild_all_chunks(travel_z)
	apply_season(season_idx)
	update_backdrop(travel_z)


func _rebuild_all_chunks(travel_z: float) -> void:
	for c in road_chunks.duplicate():
		if is_instance_valid(c):
			c.queue_free()
	road_chunks.clear()

	var base_z := floorf(travel_z / CHUNK_LENGTH) * CHUNK_LENGTH + CHUNK_LENGTH * 3.0
	for i in range(CHUNK_COUNT):
		var c := Node3D.new()
		var z_start := base_z - float(i) * CHUNK_LENGTH
		c.set_meta("z_start", z_start)
		chunks_root.add_child(c)
		road_chunks.append(c)
		_populate_chunk_geometry(c, z_start)


func recycle_for_z(travel_z: float) -> void:
	# 玩家离开城镇继续前行超过 34m 后，在视野后方自然回收旧城镇与平地预留，绝不突然凭空消失
	if _preloaded_town_node != null and is_instance_valid(_preloaded_town_node):
		if travel_z < _preloaded_town_z - 34.0:
			clear_landmark(true)
	if road_chunks.is_empty():
		return
	var min_z := float(road_chunks[0].get_meta("z_start"))
	for c in road_chunks:
		min_z = minf(min_z, float(c.get_meta("z_start")))
	for c in road_chunks:
		var z_s := float(c.get_meta("z_start"))
		if z_s - CHUNK_LENGTH > travel_z + CHUNK_LENGTH * 3.2:
			min_z -= CHUNK_LENGTH
			c.set_meta("z_start", min_z)
			_populate_chunk_geometry(c, min_z)
			if _has_campfire_clearing:
				_clear_chunk_around_circle(c, _campfire_clearing_center.x, _campfire_clearing_center.y, 5.4)


func update_backdrop(travel_z: float) -> void:
	_last_travel_z = travel_z
	var px := get_road_x(travel_z)
	var py := get_road_y(travel_z)
	if creek_fish != null:
		creek_fish.update_fish(0.0, travel_z)
	if distant_vista != null:
		distant_vista.update_vista(0.0, travel_z)
	if horizon_root != null:
		horizon_root.position = Vector3(px * 0.35, py * 0.35, travel_z)
	if near_clouds_root != null:
		near_clouds_root.position = Vector3(px * 0.45, py * 0.25, travel_z)
		# 近处体积云随行路产生柔和的真实视差循环，并在远端边界平滑淡入淡出避免跳变
		var z_span := 340.0
		var half_span := z_span * 0.5
		for i in range(_near_cloud_entries.size()):
			var entry := _near_cloud_entries[i]
			var n := entry["node"] as Node3D
			if n == null:
				continue
			var base_pos: Vector3 = entry["base_pos"]
			var parallax: float = float(entry["parallax"])
			var z_off := fposmod(base_pos.z - travel_z * parallax + half_span, z_span) - half_span
			n.position = Vector3(base_pos.x, base_pos.y, z_off)
			if i < _near_cloud_mats.size():
				var edge_fade := 1.0 - smoothstep(140.0, half_span, absf(z_off))
				_near_cloud_mats[i].set_shader_parameter("opacity", float(entry["base_opacity"]) * edge_fade)
	if cinema_atmosphere != null:
		cinema_atmosphere.position = Vector3(px * 0.65, py * 0.40, travel_z)
	if weather_particles != null:
		weather_particles.position = Vector3(px, py + 4.8, travel_z - 5.2)


func _populate_chunk_geometry(chunk: Node3D, z_start: float) -> void:
	for child in chunk.get_children().duplicate():
		chunk.remove_child(child)
		child.queue_free()

	var chunk_rng := RandomNumberGenerator.new()
	chunk_rng.seed = int(absf(z_start) * 131.0) + 202607
	var chunk_idx := int(roundf(absf(z_start) / CHUNK_LENGTH))
	var is_winter := (_current_season == 3)

	_build_chunk_terrain_mesh(chunk, z_start, z_start - CHUNK_LENGTH)
	_populate_chunk_creek(chunk, z_start, z_start - CHUNK_LENGTH, chunk_idx, chunk_rng)

	var z_mid := z_start - CHUNK_LENGTH * 0.5
	var biome := get_dominant_biome(z_mid)
	var left_open := get_side_openness(z_mid, -1.0)
	var right_open := get_side_openness(z_mid, 1.0)

	# 按 6 大生态差异化布局森林密林 / 无垠草原 / 峡谷崖松 / 丘陵疏林 / 麦田远林
	for side_idx in range(2):
		var side: float = -1.0 if side_idx == 0 else 1.0
		var open_t := left_open if side < 0.0 else right_open
		var tree_count := 4
		match biome:
			2: # 幽深秘林：两岸高大乔木紧密夹道（每侧 7~8 棵，真正走入大森林！）
				tree_count = 7
			3: # 无垠草原：零近景树，仅极远草坡偶见 1 棵孤树，留足开阔大天空大草原！
				tree_count = 1 if (side > 0.0 and chunk_idx % 2 == 0) else 0
			5: # 无边麦田：近景全让给金色麦浪，只在远界偶见 1~2 棵田边树
				tree_count = 1
			1: # 飞瀑红峡：崖顶松柏与红枫
				tree_count = 4
			4: # 起伏丘陵：错落疏林点缀山丘顶
				tree_count = 3
			_: # 清溪麦谷
				tree_count = 4 if open_t < 0.45 else 2
		for ti in range(tree_count):
			var tz := z_start - chunk_rng.randf_range(0.8, CHUNK_LENGTH - 0.8)
			var is_far := false
			var min_d := 4.4
			var max_d := 14.0
			match biome:
				2: # 秘林：前排树直接紧贴路旁 3.4m 形成树荫拱廊！
					is_far = (ti >= 4)
					min_d = 12.0 if is_far else 3.35
					max_d = 26.0 if is_far else 11.5
				3: # 草原：全部退到 22~34m 远景
					is_far = true
					min_d = 22.0
					max_d = 34.0
				5: # 麦田：退到麦田外缘 18~30m
					is_far = true
					min_d = 18.5
					max_d = 30.0
				1: # 峡谷：生在崖壁上方 7.5~20m 处
					is_far = (ti >= 2)
					min_d = 12.5 if is_far else 7.2
					max_d = 24.0 if is_far else 13.5
				4: # 起伏丘陵：错落在小山丘脊 6.5~24m
					is_far = (ti >= 1)
					min_d = 13.0 if is_far else 6.2
					max_d = 26.0 if is_far else 13.0
				_:
					is_far = (open_t >= 0.66) or (open_t >= 0.32 and ti >= 1) or (ti >= 2)
					min_d = 20.5 if open_t >= 0.66 else (9.5 if open_t >= 0.32 else 4.2)
					max_d = 33.0 if is_far else (16.0 if open_t >= 0.32 else 13.5)
			var dist := chunk_rng.randf_range(min_d, max_d)
			var lat := side * dist
			var cp_t := get_creek_presence(tz)
			if cp_t > 0.20 and side < 0.0 and absf(lat - get_creek_lat(tz)) < 2.95:
				lat = get_creek_lat(tz) - chunk_rng.randf_range(3.3, 6.2)
			var wx := get_road_x(tz) + lat
			var wy := get_terrain_height(wx, tz)
			var t_slope := 1.0 - _get_terrain_normal(wx, tz).y
			# 陡峭峡谷崖壁不悬空生树；斜坡树木加大深埋根部，彻底消除树干底缘悬空！
			if t_slope > 0.34:
				continue
			var sc := chunk_rng.randf_range(1.12, 1.58) if (is_far or biome == 2) else chunk_rng.randf_range(0.88, 1.28)
			var yaw := chunk_rng.randf_range(0.0, TAU)
			var sink_y := (0.86 if is_far else 0.52) + t_slope * 1.90

			var roll := chunk_rng.randf()
			var is_pine := (biome == 1 and roll < 0.72) or (biome == 2 and roll < 0.48) or (dist > 11.5 and roll < 0.54) or roll < 0.30
			var needs_cam_col := absf(lat) <= 16.5
			if is_pine:
				var ppath: String = PINE_PATHS[chunk_rng.randi() % PINE_PATHS.size()]
				var pine := registry.instantiate_glb(ppath, pine_foliage_mat, Color.WHITE, bark_wood_mat, pine_card_mat)
				if pine != null:
					pine.position = Vector3(wx, wy - sink_y, tz)
					pine.scale = Vector3.ONE * sc
					pine.rotation.y = yaw
					if needs_cam_col:
						registry.attach_camera_occluder(pine, "tree")
					if is_far:
						_disable_shadow_cast(pine)
					chunk.add_child(pine)
			else:
				var use_maple := (roll > 0.60)
				var lpath: String = MAPLE_PATHS[chunk_rng.randi() % MAPLE_PATHS.size()] if use_maple else BROADLEAF_PATHS[chunk_rng.randi() % BROADLEAF_PATHS.size()]
				var lmat: Material = maple_foliage_mat if use_maple else tree_foliage_mat
				var cmat: Material = maple_card_mat if use_maple else broadleaf_card_mat
				var leafy := registry.instantiate_glb(lpath, lmat, Color.WHITE, bark_wood_mat, cmat)
				if leafy != null:
					leafy.position = Vector3(wx, wy - sink_y, tz)
					leafy.scale = Vector3.ONE * sc
					leafy.rotation.y = yaw
					leafy.set_meta("season_vis", "deciduous_leafy")
					leafy.visible = not is_winter
					if needs_cam_col:
						registry.attach_camera_occluder(leafy, "tree")
						_set_occluder_enabled(leafy, leafy.visible)
					if is_far:
						_disable_shadow_cast(leafy)
					chunk.add_child(leafy)

				var bpath: String = WINTER_BARE_PATHS[chunk_rng.randi() % WINTER_BARE_PATHS.size()]
				var bare := registry.instantiate_glb(bpath, null, Color.WHITE, bark_wood_mat)
				if bare != null:
					bare.position = Vector3(wx, wy - sink_y, tz)
					bare.scale = Vector3.ONE * sc
					bare.rotation.y = yaw
					bare.set_meta("season_vis", "deciduous_winter_bare")
					bare.visible = is_winter
					if needs_cam_col:
						registry.attach_camera_occluder(bare, "tree")
						_set_occluder_enabled(bare, bare.visible)
					if is_far:
						_disable_shadow_cast(bare)
					chunk.add_child(bare)

	# 圆润风化绘本岩石 + 4 种水粉叶簇灌木（开阔侧收低尺度不挡远景）
	for r in range(3):
		var side: float = -1.0 if r % 2 == 0 else 1.0
		var s_open := left_open if side < 0.0 else right_open
		if s_open > 0.72 and r == 2:
			continue
		var rz := z_start - chunk_rng.randf_range(1.2, CHUNK_LENGTH - 1.2)
		var rlat := side * chunk_rng.randf_range(2.8, 11.2)
		if side < 0.0 and absf(rlat - get_creek_lat(rz)) < 2.85:
			rlat = get_creek_lat(rz) - chunk_rng.randf_range(2.8, 4.4)
		var rx := get_road_x(rz) + rlat
		var ry := get_terrain_height(rx, rz)
		var rk_slope := 1.0 - _get_terrain_normal(rx, rz).y
		if rk_slope <= 0.26:
			var rk := registry.instantiate_glb(ROCK_PATHS[chunk_rng.randi() % ROCK_PATHS.size()], null, Color.WHITE, rock_season_mat)
			if rk != null:
				var rsc := chunk_rng.randf_range(0.55, 0.92) if s_open > 0.6 else chunk_rng.randf_range(0.75, 1.32)
				rk.position = Vector3(rx, ry - 0.28 - rk_slope * 0.95, rz)
				rk.basis = _make_slope_aligned_basis(rx, rz, chunk_rng.randf_range(0.0, TAU), Vector3.ONE * rsc, 0.55)
				registry.attach_camera_occluder(rk, "aabb")
				chunk.add_child(rk)

		if r < 2:
			var blat := rlat + side * chunk_rng.randf_range(1.0, 2.0)
			if side < 0.0 and absf(blat - get_creek_lat(rz)) < 2.1:
				blat = get_creek_lat(rz) - 2.4
			var bz := rz + chunk_rng.randf_range(-1.1, 1.1)
			var bx := get_road_x(bz) + blat
			var b_slope := 1.0 - _get_terrain_normal(bx, bz).y
			if b_slope <= 0.30:
				var bpath: String = BUSH_PATHS[chunk_rng.randi() % BUSH_PATHS.size()]
				var bush := registry.instantiate_glb(bpath, bush_foliage_mat, Color.WHITE, bark_wood_mat, bush_card_mat)
				if bush != null:
					bush.position = Vector3(bx, get_terrain_height(bx, bz) - 0.24 - b_slope * 0.95, bz)
					bush.scale = Vector3.ONE * chunk_rng.randf_range(0.76, 1.16)
					bush.rotation.y = chunk_rng.randf_range(0.0, TAU)
					_disable_shadow_cast(bush)
					chunk.add_child(bush)

	# 仅在围合山坡与峡谷侧自然点缀圆润风化原岩（淘汰土坡上扁平肾形绿石盘，改用自然雕塑岩块贴坡嵌入）
	var tz_mod := z_start - chunk_rng.randf_range(3.5, CHUNK_LENGTH - 3.5)
	var mod_pick := chunk_idx % 3
	if (biome == 1 or (mod_pick == 0 and right_open < 0.48)):
		var mx := get_road_x(tz_mod) + chunk_rng.randf_range(5.4, 9.6)
		var rb_slope := 1.0 - _get_terrain_normal(mx, tz_mod).y
		if rb_slope <= 0.30:
			var natural_paths: Array[String] = [
				"res://assets/3d/env/env_rock_03.glb",
				"res://assets/3d/env/env_rock_05.glb",
				"res://assets/3d/env/env_rock_01.glb",
				"res://assets/3d/env/env_rock_02.glb",
			]
			var rb := registry.instantiate_glb(natural_paths[chunk_rng.randi() % natural_paths.size()], null, Color.WHITE, rock_season_mat)
			if rb != null:
				var rb_sc := Vector3(1.32, 1.08, 1.24) if biome == 1 else Vector3(1.16, 0.96, 1.10)
				rb.position = Vector3(mx, get_terrain_height(mx, tz_mod) - 0.36 - rb_slope * 1.15, tz_mod)
				rb.basis = _make_slope_aligned_basis(mx, tz_mod, chunk_rng.randf_range(0.0, TAU), rb_sc, 0.55)
				registry.attach_camera_occluder(rb, "aabb")
				_disable_shadow_cast(rb)
				chunk.add_child(rb)
	elif mod_pick == 1 and left_open < 0.48:
		var mx := get_road_x(tz_mod) + get_creek_lat(tz_mod) - chunk_rng.randf_range(6.2, 8.8)
		var hl_slope := 1.0 - _get_terrain_normal(mx, tz_mod).y
		if hl_slope <= 0.28:
			var hl := registry.instantiate_glb("res://assets/3d/env/env_rock_06.glb", null, Color.WHITE, rock_season_mat)
			if hl != null:
				hl.position = Vector3(mx, get_terrain_height(mx, tz_mod) - 0.48 - hl_slope * 1.45, tz_mod)
				hl.basis = _make_slope_aligned_basis(mx, tz_mod, chunk_rng.randf_range(0.0, TAU), Vector3(1.55, 1.05, 1.38), 0.55)
				registry.attach_camera_occluder(hl, "aabb")
				_disable_shadow_cast(hl)
				chunk.add_child(hl)
	elif right_open < 0.55 and biome != 3:
		var mx := get_road_x(tz_mod) + chunk_rng.randf_range(4.8, 7.6)
		var bk_slope := 1.0 - _get_terrain_normal(mx, tz_mod).y
		if bk_slope <= 0.28:
			var bk := registry.instantiate_glb("res://assets/3d/env/env_rock_04.glb", null, Color.WHITE, rock_season_mat)
			if bk != null:
				bk.position = Vector3(mx, get_terrain_height(mx, tz_mod) - 0.36 - bk_slope * 1.35, tz_mod)
				bk.basis = _make_slope_aligned_basis(mx, tz_mod, PI * 0.5 + chunk_rng.randf_range(-0.35, 0.35), Vector3(1.28, 0.88, 1.18), 0.55)
				registry.attach_camera_occluder(bk, "aabb")
				_disable_shadow_cast(bk)
				chunk.add_child(bk)

	# 仅极克制地在岔路/生态转折处点缀一只 Blender 原木路牌（避免每步都是人工摆件）
	if chunk_idx % 5 == 2:
		var sz := z_start - CHUNK_LENGTH * 0.55
		var sx := get_road_x(sz) + 2.65
		var sp := registry.instantiate_glb("res://assets/3d/env/env_signpost_01.glb", null, Color.WHITE, bark_wood_mat)
		if sp != null:
			sp.position = Vector3(sx, get_terrain_height(sx, sz), sz)
			sp.rotation.y = -0.35
			registry.attach_camera_occluder(sp, "aabb")
			chunk.add_child(sp)

	_populate_chunk_scenic_vignettes(chunk, z_start, chunk_idx, left_open, right_open, chunk_rng)
	_populate_chunk_multimesh(chunk, z_start, left_open, right_open, chunk_rng)


func _populate_chunk_creek(chunk: Node3D, z_start: float, z_end: float, chunk_idx: int, rng: RandomNumberGenerator) -> void:
	var z_mid := (z_start + z_end) * 0.5
	var cp_start := get_creek_presence(z_start)
	var cp_mid := get_creek_presence(z_mid)
	var cp_end := get_creek_presence(z_end)
	var cp_max := maxf(cp_start, maxf(cp_mid, cp_end))
	if cp_max < 0.14:
		return # 无河生态（秘林/草原/丘陵/麦田）彻底不生成水面与芦苇！

	# 与地形凹盆共享同一真相源 u_wf = 1.28：定位当前分块是否包含精确瀑布口坐标
	var is_waterfall_chunk := false
	var wf_z := z_mid
	if scenic_builder != null and z_end < -14.0:
		var cycle_idx := floorf((-z_mid + 12.0) / BIOME_CYCLE_LEN)
		var cand_wf_z := -(cycle_idx * BIOME_CYCLE_LEN + 1.28 * BIOME_LEN - 12.0)
		if cand_wf_z <= z_start and cand_wf_z > z_end:
			is_waterfall_chunk = true
			wf_z = cand_wf_z
	var water_z_end := minf(z_start - 1.5, wf_z + 1.8) if is_waterfall_chunk else z_end

	var p_start := Vector3(get_road_x(z_start) + get_creek_lat(z_start), get_road_y(z_start) - 0.18, z_start)
	var p_end := Vector3(get_road_x(water_z_end) + get_creek_lat(water_z_end), get_road_y(water_z_end) - 0.18, water_z_end)
	var seg_vec := p_end - p_start
	var seg_len := seg_vec.length()
	var fwd := seg_vec / maxf(seg_len, 0.001)
	var right := Vector3.UP.cross(-fwd).normalized()
	var up := (-fwd).cross(right).normalized()

	if (not is_waterfall_chunk) or seg_len > 0.6:
		var water := _build_chunk_creek_mesh(z_start, water_z_end, is_waterfall_chunk)
		if water != null:
			chunk.add_child(water)

	# 断河收束处放置 Blender 精雕三叠层岩飞瀑 + 无缝同心涟漪水潭（直接对接前方溪流同水面高度，零断层！）
	if is_waterfall_chunk:
		var road_x_wf := get_road_x(wf_z)
		var creek_x_wf := road_x_wf + get_creek_lat(wf_z)
		# 让缓阶瀑布山体自然向左侧谷坡嵌入，右侧草肩平滑收束在道路左侧安全距离外
		var wf_x := minf(creek_x_wf - 0.95, road_x_wf - 6.65)
		var wf_y := get_road_y(wf_z) - 0.18
		var wf := scenic_builder.build_cliff_waterfall(rng)
		wf.position = Vector3(wf_x, wf_y, wf_z)
		wf.basis = Basis(right, Vector3.UP, -fwd) * Basis(Vector3.UP, 0.20)
		registry.attach_camera_occluder(wf, "building")
		chunk.add_child(wf)
		var ja_wf := get_node_or_null("/root/JourneyAudio")
		if ja_wf != null and ja_wf.has_method("attach_world_loop"):
			ja_wf.call("attach_world_loop", "AMB02", wf)
	elif scenic_builder != null and cp_start < 0.45 and cp_end >= 0.45:
		var sp_z := lerpf(z_start, z_end, 0.50)
		var sp_x := get_road_x(sp_z) + get_creek_lat(sp_z) - 0.5
		var sp_y := get_road_y(sp_z) - 0.25
		var spring := scenic_builder.build_creek_spring_head(rng)
		spring.position = Vector3(sp_x, sp_y, sp_z)
		spring.rotation.y = atan2(-fwd.x, -fwd.z)
		chunk.add_child(spring)
		var ja_sp := get_node_or_null("/root/JourneyAudio")
		if ja_sp != null and ja_sp.has_method("attach_world_loop"):
			ja_sp.call("attach_world_loop", "AMB02", spring)

	# 精雕拱形橡木石基跨溪桥（深桥桩扎入河床、重苔石桥台锚固两岸、绝不悬空；距瀑布口 > 5.5m 即与飞瀑同框！）
	var br_z := z_start - CHUNK_LENGTH * 0.46
	var has_bridge := (cp_mid >= 0.72 and chunk_idx % 3 == 2 and (not is_waterfall_chunk or absf(br_z - wf_z) > 5.5))
	if has_bridge:
		var br_x := get_road_x(br_z) + get_creek_lat(br_z) + 0.42
		var br_y := get_road_y(br_z) - 0.10
		var bridge := scenic_builder.build_arched_creek_bridge(rng) if scenic_builder != null else registry.instantiate_glb("res://assets/3d/env/env_terrain_bridge_01.glb", null, Color.WHITE, bark_wood_mat)
		if bridge != null:
			var span_sc := clampf(get_creek_half_w(br_z) / 2.28, 0.72, 0.92)
			bridge.position = Vector3(br_x, br_y, br_z)
			bridge.basis = Basis(right, Vector3.UP, -fwd)
			bridge.scale = Vector3(span_sc, 1.0, 1.0)
			registry.attach_camera_occluder(bridge, "aabb")
			chunk.add_child(bridge)

	# 岸边嵌土苔石（避让桥梁与瀑布潭口，深埋贴地避免惨白浮石感）
	var has_bank := (cp_mid >= 0.55 and not is_waterfall_chunk)
	var bank_z := z_start - CHUNK_LENGTH * 0.26
	if has_bank and (not has_bridge or absf(bank_z - br_z) > 2.9):
		var bank_x := get_road_x(bank_z) + get_creek_lat(bank_z) + get_creek_half_w(bank_z) + 0.42
		var cbank := registry.instantiate_glb("res://assets/3d/env/env_terrain_creekbank_01.glb", null, Color.WHITE, rock_season_mat)
		if cbank != null:
			cbank.position = Vector3(bank_x, get_terrain_height(bank_x, bank_z) - 0.24, bank_z)
			cbank.rotation.y = PI * 0.5 + atan2(-fwd.x, -fwd.z) + rng.randf_range(-0.35, 0.35)
			cbank.scale = Vector3(1.05, 0.84, 1.08)
			registry.attach_camera_occluder(cbank, "aabb")
			_disable_shadow_cast(cbank)
			chunk.add_child(cbank)

	# 岸边自然错落香蒲与芦苇（严格避让木桥、石块与瀑布潭水，杜绝芦苇直接插进石头里！）
	for ri in range(5):
		var rz := lerpf(z_start - 1.0, z_end + 1.0, float(ri) / 4.0) + rng.randf_range(-0.85, 0.85)
		if get_creek_presence(rz) < 0.35:
			continue
		if is_waterfall_chunk and rz < wf_z + 2.8:
			continue
		if has_bridge and absf(rz - br_z) < 2.8:
			continue
		if has_bank and absf(rz - bank_z) < 1.85:
			continue
		var bank_s: float = 1.0 if ri % 2 == 0 else -1.0
		var chw := get_creek_half_w(rz)
		var rx := get_road_x(rz) + get_creek_lat(rz) + bank_s * (chw + rng.randf_range(0.28, 0.82))
		var ry := get_terrain_height(rx, rz)
		var reed := registry.instantiate_glb("res://assets/3d/env/env_water_reed_01.glb", reed_foliage_mat)
		if reed != null:
			reed.position = Vector3(rx, ry - 0.14, rz)
			reed.scale = Vector3.ONE * rng.randf_range(0.84, 1.22)
			reed.rotation.y = rng.randf_range(0.0, TAU)
			_disable_shadow_cast(reed)
			chunk.add_child(reed)

	if cp_mid >= 0.65 and chunk_idx % 2 == 0 and not is_waterfall_chunk:
		var st_z := z_start - CHUNK_LENGTH * 0.72
		if not has_bridge or absf(st_z - br_z) > 2.6:
			var st_x := get_road_x(st_z) + get_creek_lat(st_z) + rng.randf_range(-0.30, 0.30)
			var st_y := get_road_y(st_z) - 0.25
			var stones := registry.instantiate_glb("res://assets/3d/env/env_water_stones_01.glb", null, Color.WHITE, rock_season_mat)
			if stones != null:
				stones.position = Vector3(st_x, st_y, st_z)
				stones.rotation.y = rng.randf_range(0.0, TAU)
				stones.scale = Vector3.ONE * rng.randf_range(0.95, 1.22)
				chunk.add_child(stones)


func _build_chunk_creek_mesh(z_start: float, z_end: float, fade_end_into_pool: bool = false) -> MeshInstance3D:
	## 连续弯曲流式溪流网格（V5 流体动感升级）：
	## 1) 沿真实解析河道曲线 get_creek_lat(z) 与河宽 get_creek_half_w(z) 密集连续采样，彻底消灭跨分块矩形台阶与生硬折角！
	## 2) 浅岸贴坡裙边（max(water_y, h_bed + 0.016)）配合精准有符号水深 COLOR.r，让流体水缘随波浪真实沿坡呼吸拍岸、上涌与回退！
	## 3) 写入顺瀑布流向下游(+Z方向)的精确世界流向矢量 (COLOR.ba)，确保弯曲河道里水流、漩涡与浪花始终顺流而下！
	if absf(z_start - z_end) < 0.25:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 岸缘加密横向采样（覆盖 ±1.72 * half_w，网格外缘永不外露，全靠流体深度羽化与动态浪涌勾勒有机水岸！）
	var u_offsets: Array[float] = [
		-1.72, -1.46, -1.28, -1.14, -1.02, -0.90, -0.78, -0.62, -0.42, -0.20,
		0.0,
		0.20, 0.42, 0.62, 0.78, 0.90, 1.02, 1.14, 1.28, 1.46, 1.72
	]
	var nz := 24
	var cols := u_offsets.size()

	for iz in range(nz + 1):
		var z := lerpf(z_start, z_end, float(iz) / float(nz))
		var rx := get_road_x(z)
		var ry := get_road_y(z)
		var clat := get_creek_lat(z)
		var cx := rx + clat
		var chw := maxf(get_creek_half_w(z), 0.65)
		var cp := get_creek_presence(z)
		if fade_end_into_pool:
			cp *= smoothstep(0.0, 2.4, absf(z - z_end))
		var wy_water := ry - 0.18

		# 精确顺流方向：水流自上游飞瀑(-Z)流向下游(+Z)
		var cx_dn := get_road_x(z + 0.35) + get_creek_lat(z + 0.35)
		var cx_up := get_road_x(z - 0.35) + get_creek_lat(z - 0.35)
		var fdir := Vector2(cx_dn - cx_up, 0.70).normalized()

		for ix in range(cols):
			var u := u_offsets[ix]
			var wx := cx + u * chw
			var h_bed := get_terrain_height(wx, z)
			var signed_depth := wy_water - h_bed
			# 浅岸与拍岸润湿带紧贴坡面悬高 1.6cm，让液态水缘与蕾丝泡沫贴地爬坡绝不翘角、无死板硬切线！
			var wy_mesh := maxf(wy_water, h_bed + 0.016)

			var r_depth := clampf((signed_depth + 0.25) / 1.25, 0.0, 1.0)
			var g_pres := clampf(cp, 0.0, 1.0)
			var b_fx := clampf(fdir.x * 0.5 + 0.5, 0.0, 1.0)
			var a_fz := clampf(fdir.y * 0.5 + 0.5, 0.0, 1.0)

			st.set_normal(Vector3.UP)
			st.set_uv(Vector2((u / 1.72) * 0.5 + 0.5, -z))
			st.set_color(Color(r_depth, g_pres, b_fx, a_fz))
			st.add_vertex(Vector3(wx, wy_mesh, z))

	for iz in range(nz):
		var row0 := iz * cols
		var row1 := (iz + 1) * cols
		for ix in range(cols - 1):
			var i00 := row0 + ix
			var i10 := row0 + ix + 1
			var i01 := row1 + ix
			var i11 := row1 + ix + 1

			st.add_index(i00)
			st.add_index(i01)
			st.add_index(i11)

			st.add_index(i00)
			st.add_index(i11)
			st.add_index(i10)

	var mi := MeshInstance3D.new()
	mi.name = "ChunkCreekWater"
	mi.mesh = st.commit()
	if water_mat != null:
		mi.material_override = water_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build_chunk_terrain_mesh(chunk: Node3D, z_start: float, z_end: float) -> void:
	## 丝滑索引化地形网格：加密近中景坡面采样 + 精确解析连续法线（跨块零接缝、彻底消灭平直三角面块感）+ 真实世界UV与切线空间
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lat_offsets: Array[float] = [
		-62.0, -48.0, -36.0, -26.0, -19.0, -14.5, -11.2, -9.2, -7.8, -6.6, -5.6, -4.7, -3.9, -3.2, -2.55, -2.0, -1.48, -1.0, -0.52,
		0.0,
		0.52, 1.0, 1.48, 2.0, 2.6, 3.3, 4.1, 5.0, 6.2, 7.6, 9.4, 11.6, 14.5, 18.5, 24.0, 32.0, 42.0, 52.0, 62.0
	]
	var nz := 24
	var cols := lat_offsets.size()
	var eps := 0.16

	for iz in range(nz + 1):
		var z := lerpf(z_start, z_end, float(iz) / float(nz))
		var rx := get_road_x(z)
		var clat := get_creek_lat(z)
		var chw := get_creek_half_w(z)
		var cp := get_creek_presence(z)
		var bw := get_biome_weights(z)
		for ix in range(cols):
			var lat := lat_offsets[ix]
			var wx := rx + lat
			var wy := get_terrain_height(wx, z)
			var h_l := get_terrain_height(wx - eps, z)
			var h_r := get_terrain_height(wx + eps, z)
			var h_b := get_terrain_height(wx, z - eps)
			var h_f := get_terrain_height(wx, z + eps)
			var smooth_n := Vector3(h_l - h_r, eps * 2.0, h_b - h_f).normalized()

			var r_val := clampf(absf(lat) / 3.2, 0.0, 1.0)
			# G 通道仅在有河流段写入湿岸权重（无河生态自动彻底清零！）
			var d_shore := absf(lat - clat) - chw * 0.92
			var g_val := clampf(1.0 - d_shore / 2.1, 0.0, 1.0) * cp
			# B 通道：低洼阴影与森林树冠下微暗落叶林地感；A 通道：峡谷红砂岩权重
			var b_val := 0.88 if (cp > 0.25 and d_shore < 0.8) else (0.76 if bw[2] > 0.45 else (0.94 if (absf(lat) > 1.3 and absf(lat) < 2.6) else 1.0))
			var a_val := clampf(bw[1] * 0.96, 0.0, 1.0)

			st.set_normal(smooth_n)
			st.set_uv(Vector2(wx * 0.22, z * 0.22))
			st.set_color(Color(r_val, g_val, b_val, a_val))
			st.add_vertex(Vector3(wx, wy, z))

	for iz in range(nz):
		var row0 := iz * cols
		var row1 := (iz + 1) * cols
		for ix in range(cols - 1):
			var i00 := row0 + ix
			var i10 := row0 + ix + 1
			var i01 := row1 + ix
			var i11 := row1 + ix + 1

			st.add_index(i00)
			st.add_index(i01)
			st.add_index(i11)

			st.add_index(i00)
			st.add_index(i11)
			st.add_index(i10)

	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "ChunkTerrain"
	mi.set_meta("is_terrain", true)
	mi.mesh = st.commit()
	if terrain_mat != null:
		mi.material_override = terrain_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(mi)


func _register_spin_hubs(node: Node) -> void:
	if node is Node3D and node.has_meta("spin_axis"):
		_spin_hubs.append(node as Node3D)
	for ch in node.get_children():
		_register_spin_hubs(ch)


func _populate_chunk_scenic_vignettes(chunk: Node3D, z_start: float, chunk_idx: int, left_open: float, right_open: float, rng: RandomNumberGenerator) -> void:
	## 克制高级的自然风景画点缀原则：
	## 彻底摒弃密密麻麻的景区彩旗龙门、方块门坊、绿帽水泥碑与假石墙；
	## 只保留顺应自然地形的 Blender 精雕地标（溪畔水车、山丘农舍、麦田风车）与极稀疏克制的原木矮栏/草垛/木长椅，把画面呼吸感还给风景本身！
	if scenic_builder == null:
		return
	var z_mid := z_start - CHUNK_LENGTH * 0.5
	var biome := get_dominant_biome(z_mid)
	var cp_mid := get_creek_presence(z_mid)
	var tang := get_road_tangent(z_mid)
	var road_yaw := atan2(-tang.x, -tang.z)
	var road_pitch := atan2(tang.y, maxf(0.1, Vector2(tang.x, tang.z).length()))
	var local_slot := chunk_idx % 3

	# 1. 极克制的田园/草原边缘细节（绝不堆砌，大部分路段留白给自然草坡、野花与道路起伏）
	if biome == 3 and local_slot == 1:
		# 无垠草原高坡段：只在观景最高段点缀一小段极简原木矮栏 + 一张望远木长椅
		var gz := z_mid
		var gx := get_road_x(gz) - 2.65
		var rail := scenic_builder.build_cliff_guardrail(3, rng)
		rail.position = Vector3(gx, get_terrain_height(gx, gz) - 0.08, gz)
		rail.rotation = Vector3(-road_pitch, road_yaw, 0.0)
		chunk.add_child(rail)
		var bz := z_start - CHUNK_LENGTH * 0.52
		var bx := get_road_x(bz) + 3.10
		var bench := scenic_builder.build_trail_rest_bench(rng)
		bench.position = Vector3(bx, get_terrain_height(bx, bz), bz)
		bench.rotation.y = road_yaw - PI * 0.5
		registry.attach_camera_occluder(bench, "aabb")
		chunk.add_child(bench)
	elif biome == 5:
		# 无边金麦田：偶尔一段低矮田埂木栅栏 + 远中景金色草垛（不过密、不堵路）
		if local_slot == 0:
			var fz := z_mid
			var fx: float = get_road_x(fz) + 2.85
			var fence := scenic_builder.build_wooden_fence(3, rng)
			fence.position = Vector3(fx, get_terrain_height(fx, fz), fz)
			fence.rotation = Vector3(-road_pitch, road_yaw + rng.randf_range(-0.05, 0.05), 0.0)
			chunk.add_child(fence)
		if local_slot == 1:
			var hz := z_start - rng.randf_range(3.5, CHUNK_LENGTH - 3.5)
			var hx := get_road_x(hz) + 8.8
			var bales := scenic_builder.build_hay_bale_cluster(rng)
			bales.position = Vector3(hx, get_terrain_height(hx, hz) - 0.04, hz)
			bales.rotation.y = rng.randf_range(0.0, TAU)
			chunk.add_child(bales)

	# 2. 中远景精雕 Blender 地标（单生态最多 1 处点睛之笔，构图疏朗高级）
	if biome == 5 and local_slot == 1:
		var wz := z_start - CHUNK_LENGTH * 0.50
		var wx := get_road_x(wz) - 15.5
		var wm := scenic_builder.build_windmill(rng)
		wm.position = Vector3(wx, get_terrain_height(wx, wz) - 0.35, wz)
		wm.rotation.y = PI * 0.34 + rng.randf_range(-0.18, 0.18)
		registry.attach_camera_occluder(wm, "building")
		chunk.add_child(wm)
		_register_spin_hubs(wm)
	elif biome == 4 and local_slot == 1:
		# 起伏丘陵：一座安静坐落在右侧缓丘上的地中海精雕农舍
		var cz := z_start - CHUNK_LENGTH * 0.48
		var cx := get_road_x(cz) + 12.5
		var cot := scenic_builder.build_country_cottage(rng)
		cot.position = Vector3(cx, get_terrain_height(cx, cz) - 0.25, cz)
		cot.rotation.y = -PI * 0.40 + rng.randf_range(-0.20, 0.20)
		registry.attach_camera_occluder(cot, "building")
		chunk.add_child(cot)

	# 3. 溪畔 Blender 精雕旋转木水车（仅在河流段点缀，清溪麦谷的核心记忆点）
	if cp_mid >= 0.78 and chunk_idx % 4 == 0 and chunk_idx % 3 != 2:
		var wz2 := z_start - CHUNK_LENGTH * 0.44
		var clat2 := get_creek_lat(wz2)
		var chw2 := get_creek_half_w(wz2)
		var wx2 := get_road_x(wz2) + clat2 + chw2 * 0.82
		var wy2 := get_road_y(wz2) - 0.14
		var ww := scenic_builder.build_creek_waterwheel(rng)
		ww.position = Vector3(wx2, wy2, wz2)
		ww.rotation.y = road_yaw
		chunk.add_child(ww)
		_register_spin_hubs(ww)


func _populate_chunk_multimesh(chunk: Node3D, z_start: float, left_open: float, right_open: float, rng: RandomNumberGenerator) -> void:
	var is_winter := (_current_season == 3)
	var z_mid := z_start - CHUNK_LENGTH * 0.5
	var biome := get_dominant_biome(z_mid)
	var bw_mid := get_biome_weights(z_mid)
	var has_wheat_sea := (biome == 5 or bw_mid[5] > 0.32)
	var show_wheat := (has_wheat_sea and not is_winter) or (_current_season == 1 or _current_season == 2)
	var chunk_idx := int(roundf(absf(z_start) / CHUNK_LENGTH))
	var max_open := maxf(left_open, right_open)

	# 1) 丰沛分层草丛（草原铺展浓郁花草海洋；金麦田聚焦路肩田埂护坡；其余生态按开阔度自然饱满）
	if not _grass_meshes.is_empty():
		if biome == 3:
			# 无垠草原：双层高密草海（近中景浓密绿绒 + 远景草浪，绝不稀疏光秃！）
			for gi in range(2):
				var mesh_idx := (chunk_idx + gi) % _grass_meshes.size()
				var mmi_near := _build_stratified_grass_layer(_grass_meshes[mesh_idx], z_start, 1.55, 14.5, 1.15, 1.02, 1.58, rng, grass_foliage_mat)
				if mmi_near != null:
					mmi_near.set_meta("seasonal_groundcover", "grass")
					mmi_near.visible = not is_winter
					chunk.add_child(mmi_near)
			var mmi_far := _build_mm_layer(_grass_meshes[(chunk_idx + 2) % _grass_meshes.size()], 110, z_start, 14.0, 26.0, 1.25, 1.82, false, false, rng, grass_foliage_mat)
			if mmi_far != null:
				mmi_far.set_meta("seasonal_groundcover", "grass")
				mmi_far.visible = not is_winter
				chunk.add_child(mmi_far)
		elif has_wheat_sea:
			# 金麦田：沿路肩田埂点缀茂密护坡草带（让麦海与农道自然过渡不生硬）
			for gi in range(2):
				var mesh_idx := (chunk_idx + gi) % _grass_meshes.size()
				var mmi_edge := _build_mm_layer(_grass_meshes[mesh_idx], 48, z_start, 1.55, 3.6, 0.85, 1.32, false, false, rng, grass_foliage_mat)
				if mmi_edge != null:
					mmi_edge.set_meta("seasonal_groundcover", "grass")
					mmi_edge.visible = not is_winter
					chunk.add_child(mmi_edge)
		else:
			var g_mult := 1.85 if biome == 4 else (0.50 if biome == 1 else (1.25 if biome == 2 else 1.45))
			for gi in range(2):
				var mesh_idx := (chunk_idx + gi) % _grass_meshes.size()
				var g_lat_max := lerpf(13.5, 20.5, max_open)
				var g_count := int(lerpf(56.0, 78.0, max_open) * g_mult)
				var mmi := _build_mm_layer(_grass_meshes[mesh_idx], g_count, z_start, 1.60, g_lat_max, 0.92, 1.48, false, false, rng, grass_foliage_mat)
				if mmi != null:
					mmi.set_meta("seasonal_groundcover", "grass")
					mmi.visible = not is_winter
					chunk.add_child(mmi)

		# 冬日专属：沿路肩与雪坡破雪而出的霜打枯草与干枯麦秸丛（仅冬季显现，彻底消除光秃白塑料雪坡！）
		var w_grass_cnt := 22 if biome == 1 else (58 if biome == 3 else 42)
		var w_lat_max := 18.0 if (biome == 3 or has_wheat_sea) else 12.5
		var wm_grass := _build_mm_layer(_grass_meshes[chunk_idx % _grass_meshes.size()], w_grass_cnt, z_start, 1.42, w_lat_max, 0.72, 1.24, false, false, rng, grass_foliage_mat)
		if wm_grass != null:
			wm_grass.set_meta("seasonal_groundcover", "grass_winter")
			wm_grass.visible = is_winter
			chunk.add_child(wm_grass)

	# 2) 成带流动的莫奈繁花花海（草原/丘陵成片飘带繁花；金麦田沿田埂及麦浪间点缀虞美人/矢车菊打破单调）
	var flower_tags: Array[String] = ["flower_all", "flower_summer", "flower_spring", "flower_autumn"]
	var flower_counts: Array[int] = [18, 26, 28, 22]
	var f_mult := 2.85 if biome == 3 else (1.85 if biome == 4 else (1.35 if has_wheat_sea else (0.38 if biome == 1 else 1.25)))
	var f_lat_max := 23.0 if biome == 3 else (9.5 if has_wheat_sea else lerpf(10.0, 18.5, max_open))
	for fi in range(mini(_flower_meshes.size(), flower_tags.size())):
		var fmesh := _flower_meshes[fi]
		if fmesh == null:
			continue
		var cnt := int(float(flower_counts[fi]) * lerpf(1.0, 1.45, max_open) * f_mult)
		var use_drift := (biome == 3 or biome == 4)
		var fmmi := _build_flower_drift_layer(fmesh, cnt, z_start, 1.75, f_lat_max, 0.92, 1.42, fi, use_drift, rng, flower_foliage_mat)
		if fmmi != null:
			var tag := flower_tags[fi]
			fmmi.set_meta("seasonal_groundcover", tag)
			fmmi.visible = _is_groundcover_visible(tag, _current_season)
			chunk.add_child(fmmi)

	# 3) 真正无边成海的金黄麦浪（杜绝稀疏秃斑！）
	#    - 生态 5（无边金麦田）：采用分层错位垄植算法，近中景 ~620 簇 + 远景 ~180 簇无缝交叠成海，并随生态边界自然羽化
	#    - 生态 0/4（清溪谷/起伏丘陵）：仅在单侧生成紧凑浓密的整块田园小麦畦（绝不散落几根显得像杂草）
	#    - 生态 1/2/3（红峡/秘林/草原）：彻底不混杂零星麦穗，保持草原繁花纯粹性
	if not _wheat_meshes.is_empty():
		if has_wheat_sea:
			var sea_layers := _build_wheat_sea_layers(z_start, chunk_idx, rng)
			for smmi in sea_layers:
				smmi.set_meta("seasonal_groundcover", "wheat_sea")
				smmi.visible = not is_winter
				chunk.add_child(smmi)
		elif biome == 0 or biome == 4:
			var wmesh := _wheat_meshes[chunk_idx % _wheat_meshes.size()]
			var pmmi := _build_dense_wheat_plot(wmesh, z_start, chunk_idx, rng)
			if pmmi != null:
				pmmi.set_meta("seasonal_groundcover", "wheat")
				pmmi.visible = show_wheat
				chunk.add_child(pmmi)

	# 4) 平衡印象派 3D 厚涂笔触壳层（草原/丘陵尤为饱满，红峡与浓密麦海内部减淡不穿插）
	if biome != 1 and not has_wheat_sea:
		var bmmi := _build_brush_shell_layer(z_start, max_open, rng)
		if bmmi != null:
			bmmi.set_meta("seasonal_groundcover", "brush_shell")
			bmmi.visible = not is_winter
			chunk.add_child(bmmi)


func _is_inside_any_clearing(fx: float, fz: float, pad: float = 0.0) -> bool:
	if _has_town_clearing and _town_clearing_rect.grow(1.5 + pad).has_point(Vector2(fx, fz)):
		return true
	if _has_campfire_clearing:
		if Vector2(fx - _campfire_clearing_center.x, fz - _campfire_clearing_center.y).length() <= 5.4 + pad:
			return true
	if _has_active_clearing:
		var mm_rx := maxf(2.4, _active_clearing_radii.x * 0.72) + pad
		var mm_rz := maxf(2.4, _active_clearing_radii.y * 0.72) + pad
		var dx := (fx - _active_clearing_center.x) / mm_rx
		var dz := (fz - _active_clearing_center.y) / mm_rz
		if dx * dx + dz * dz <= 1.0:
			return true
	return false


func _build_wheat_sea_layers(z_start: float, chunk_idx: int, rng: RandomNumberGenerator) -> Array[MultiMeshInstance3D]:
	## 无边金麦田专用浓密错位垄植生成器：双变体麦穗交替交叠成绵延麦海，零裸露秃斑，自动绕让风车/草垛/营火空地
	var out: Array[MultiMeshInstance3D] = []
	if _wheat_meshes.is_empty():
		return out
	var buckets: Array = []
	for _k in range(_wheat_meshes.size()):
		buckets.append([])

	var local_slot := chunk_idx % 3
	var has_windmill := (local_slot == 1)
	var wm_z := z_start - CHUNK_LENGTH * 0.50
	var wm_x := get_road_x(wm_z) - 15.5
	var hay_z := z_start - CHUNK_LENGTH * 0.50
	var hay_x := get_road_x(hay_z) + 8.8

	# A) 近中景浓密无缝麦海（左右 1.95m ~ 15.6m，每 0.78m × 0.80m 错位垄植 + 宽体饱满缩放，彻底连片成海！）
	var step_z := 0.78
	var step_x := 0.80
	var rows := int(ceilf(CHUNK_LENGTH / step_z))
	var cols_per_side := int(ceilf((15.6 - 1.95) / step_x))
	for ri in range(rows):
		var base_z := z_start - (float(ri) + 0.5) * (CHUNK_LENGTH / float(rows))
		for side_i in range(2):
			var side := -1.0 if side_i == 0 else 1.0
			for ci in range(cols_per_side):
				var fz := clampf(base_z + rng.randf_range(-0.34, 0.34), z_start - CHUNK_LENGTH + 0.15, z_start - 0.15)
				var w5 := get_biome_weights(fz)[5]
				# 生态边缘自然羽化过渡（杜绝一条死板截断线！）
				var edge_prob := smoothstep(0.08, 0.62, w5)
				if edge_prob < 0.99 and rng.randf() > edge_prob:
					continue
				# 柔和弧形田垄微摆 + 错位扰动，既像真实农田又无机械死板网格
				var furrow_wave := sin(fz * 0.24) * 0.28
				var lat := side * (1.95 + (float(ci) + 0.5) * step_x + rng.randf_range(-0.34, 0.34) + furrow_wave)
				if absf(lat) < 1.80:
					continue
				var cp_mm := get_creek_presence(fz)
				if cp_mm > 0.12 and side < 0.0:
					var clat := get_creek_lat(fz)
					var chw := get_creek_half_w(fz) + 0.85
					if absf(lat - clat) < chw:
						continue
				var fx := get_road_x(fz) + lat
				if _is_inside_any_clearing(fx, fz, 0.15):
					continue
				if has_windmill:
					if Vector2(fx - wm_x, fz - wm_z).length() < 4.2:
						continue
					if Vector2(fx - hay_x, fz - hay_z).length() < 2.8:
						continue
				var fy := get_terrain_height(fx, fz) - 0.06
				var sx := rng.randf_range(1.26, 1.74)
				var sy := rng.randf_range(1.04, 1.44)
				var yaw := rng.randf_range(-0.48, 0.48) + sin(fx * 0.18 + fz * 0.14) * 0.22
				var b := Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sx * rng.randf_range(0.92, 1.08)))
				var bucket_idx := (ri + ci + side_i) % _wheat_meshes.size()
				(buckets[bucket_idx] as Array).append(Transform3D(b, Vector3(fx, fy, fz)))

	# B) 远景连绵金麦地毯（15.6m ~ 28.5m，宽阔放大铺满山丘至地平线与风车脚下）
	var far_rows := 10
	var far_cols := 9
	for ri in range(far_rows):
		var base_z := z_start - (float(ri) + 0.5) * (CHUNK_LENGTH / float(far_rows))
		for side_i in range(2):
			var side := -1.0 if side_i == 0 else 1.0
			for ci in range(far_cols):
				var fz := clampf(base_z + rng.randf_range(-0.55, 0.55), z_start - CHUNK_LENGTH + 0.2, z_start - 0.2)
				var w5 := get_biome_weights(fz)[5]
				if w5 < 0.55 and rng.randf() > smoothstep(0.10, 0.65, w5):
					continue
				var lat := side * (15.6 + (float(ci) + 0.5) * 1.42 + rng.randf_range(-0.55, 0.55))
				var fx := get_road_x(fz) + lat
				if _is_inside_any_clearing(fx, fz, 0.2):
					continue
				if has_windmill and Vector2(fx - wm_x, fz - wm_z).length() < 4.5:
					continue
				var fy := get_terrain_height(fx, fz) - 0.08
				var sx := rng.randf_range(1.70, 2.35)
				var sy := rng.randf_range(1.20, 1.62)
				var yaw := rng.randf_range(-0.52, 0.52)
				var b := Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sx))
				var bucket_idx := (ri + ci) % _wheat_meshes.size()
				(buckets[bucket_idx] as Array).append(Transform3D(b, Vector3(fx, fy, fz)))

	for bi in range(_wheat_meshes.size()):
		var xforms: Array = buckets[bi]
		if xforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _wheat_meshes[bi]
		mm.instance_count = xforms.size()
		for i in range(xforms.size()):
			mm.set_instance_transform(i, xforms[i] as Transform3D)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = wheat_foliage_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mmi)
	return out


func _build_dense_wheat_plot(mesh: Mesh, z_start: float, chunk_idx: int, rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	## 清溪谷/起伏丘陵专用的紧凑浓密田园麦畦（整片饱满有边界，彻底杜绝零星几根像秃草！）
	if mesh == null:
		return null
	var side := 1.0 if (chunk_idx % 2 == 0) else -1.0
	var z_len := 9.2
	var z_off := rng.randf_range(1.2, CHUNK_LENGTH - z_len - 1.0)
	var lat_start := 2.45
	var lat_end := 10.6
	var xforms: Array[Transform3D] = []
	var rows := 11
	var cols := 10
	for ri in range(rows):
		var base_z := z_start - z_off - (float(ri) + 0.5) * (z_len / float(rows))
		for ci in range(cols):
			# 柔和圆润田块角部裁切，像真实山坡小农田而非硬直矩形
			var u := (float(ri) + 0.5) / float(rows) * 2.0 - 1.0
			var v := (float(ci) + 0.5) / float(cols) * 2.0 - 1.0
			if u * u * 0.85 + v * v * 0.85 > 1.15:
				continue
			var fz := base_z + rng.randf_range(-0.35, 0.35)
			var lat := side * (lerpf(lat_start, lat_end, (float(ci) + 0.5) / float(cols)) + rng.randf_range(-0.34, 0.34))
			var cp_mm := get_creek_presence(fz)
			if cp_mm > 0.15 and side < 0.0:
				var clat := get_creek_lat(fz)
				var chw := get_creek_half_w(fz) + 0.85
				if absf(lat - clat) < chw:
					continue
			var fx := get_road_x(fz) + lat
			if _is_inside_any_clearing(fx, fz, 0.15):
				continue
			var fy := get_terrain_height(fx, fz) - 0.05
			var sx := rng.randf_range(1.18, 1.56)
			var sy := rng.randf_range(1.00, 1.34)
			var yaw := rng.randf_range(-0.42, 0.42)
			xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sx)), Vector3(fx, fy, fz)))
	if xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = wheat_foliage_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


func _build_stratified_grass_layer(mesh: Mesh, z_start: float, lat_min: float, lat_max: float, spacing: float, sc_min: float, sc_max: float, rng: RandomNumberGenerator, mat: Material) -> MultiMeshInstance3D:
	## 无垠草原专用错位茂密绿绒草海（拒绝大块裸秃草皮）
	if mesh == null:
		return null
	var rows := int(ceilf(CHUNK_LENGTH / spacing))
	var cols := int(ceilf((lat_max - lat_min) / spacing))
	var xforms: Array[Transform3D] = []
	for ri in range(rows):
		var base_z := z_start - (float(ri) + 0.5) * (CHUNK_LENGTH / float(rows))
		for side_i in range(2):
			var side := -1.0 if side_i == 0 else 1.0
			for ci in range(cols):
				var fz := clampf(base_z + rng.randf_range(-spacing * 0.45, spacing * 0.45), z_start - CHUNK_LENGTH + 0.2, z_start - 0.2)
				var lat := side * (lat_min + (float(ci) + 0.5) * spacing + rng.randf_range(-spacing * 0.45, spacing * 0.45))
				var fx := get_road_x(fz) + lat
				if _is_inside_any_clearing(fx, fz, 0.1):
					continue
				# 自然留出微小呼吸缝隙让油画地面与野花丛透出
				if rng.randf() < 0.16:
					continue
				var fy := get_terrain_height(fx, fz) - 0.06
				var sx := rng.randf_range(sc_min, sc_max)
				var sy := rng.randf_range(sc_min * 0.90, sc_max * 1.05)
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sx))
				xforms.append(Transform3D(b, Vector3(fx, fy, fz)))
	if xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


func _build_flower_drift_layer(mesh: Mesh, count: int, z_start: float, lat_min: float, lat_max: float, sc_min: float, sc_max: float, drift_idx: int, use_drift: bool, rng: RandomNumberGenerator, mat: Material) -> MultiMeshInstance3D:
	## 流动花带分布：让各色野花在草原/丘陵汇成印象派莫奈花海飘带，在金麦田沿路肩与麦浪间浪漫点缀
	if mesh == null or count <= 0:
		return null
	var xforms: Array[Transform3D] = []
	var phase := float(drift_idx) * 1.57
	var attempts := count * 3 if use_drift else count
	for _a in range(attempts):
		if xforms.size() >= count:
			break
		var fz := z_start - rng.randf_range(0.35, CHUNK_LENGTH - 0.35)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var lat := side * rng.randf_range(lat_min, lat_max)
		var fx := get_road_x(fz) + lat
		if use_drift:
			var drift_wave := sin(fx * 0.22 + fz * 0.18 + phase) * 0.5 + 0.5
			if drift_wave < 0.42:
				continue
		var cp_mm := get_creek_presence(fz)
		if cp_mm > 0.20 and side < 0.0:
			var clat := get_creek_lat(fz)
			var chw := get_creek_half_w(fz) + 0.70
			if absf(lat - clat) < chw:
				continue
		if _is_inside_any_clearing(fx, fz, 0.1):
			continue
		var n_fl := _get_terrain_normal(fx, fz)
		var fl_slope := 1.0 - n_fl.y
		if fl_slope > 0.28:
			continue
		var fy := get_terrain_height(fx, fz) - 0.06 - fl_slope * 0.35
		var sc := rng.randf_range(sc_min, sc_max)
		var b := _make_slope_aligned_basis(fx, fz, rng.randf_range(0.0, TAU), Vector3.ONE * sc, 0.45)
		xforms.append(Transform3D(b, Vector3(fx, fy, fz)))
	if xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


func _build_brush_shell_layer(z_start: float, max_open: float, rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	if _brush_card_mesh == null or brush_card_mat == null:
		return null
	var count := int(lerpf(68.0, 108.0, max_open))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _brush_card_mesh
	mm.instance_count = count

	# 与草坡/麦野高度和谐的印象派分色笔触库（避开突兀刺眼白球，突出柔和黄绿/鼠尾草/莫奈青/少量暖金花点）
	var dab_palette: Array[Color] = [
		Color(0.62, 0.78, 0.36), # 向阳嫩黄绿
		Color(0.46, 0.68, 0.36), # 鼠尾草绿
		Color(0.88, 0.80, 0.34), # 阳光金穗黄
		Color(0.30, 0.56, 0.44), # 莫奈青绿
		Color(0.92, 0.72, 0.46), # 暖杏花点
		Color(0.90, 0.56, 0.48), # 珊瑚野花点彩
	]
	var lat_max := lerpf(15.0, 24.0, max_open)
	for i in range(count):
		var fz := z_start - rng.randf_range(0.3, CHUNK_LENGTH - 0.3)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		# 留出紧贴路肩的 3.2m 呼吸带，笔触壳主要铺展在中景草坡与坡脊线上
		var lat := side * rng.randf_range(3.2, lat_max)
		var clat := get_creek_lat(fz)
		var chw := get_creek_half_w(fz) + 1.05
		if side < 0.0 and absf(lat - clat) < chw:
			lat = clat + (chw + 0.45 if lat > clat else -(chw + 0.45))
		var fx := get_road_x(fz) + lat
		if _is_inside_any_clearing(fx, fz, 0.2):
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(fx, -100.0, fz)))
			mm.set_instance_color(i, Color.WHITE)
			continue
		var fy := get_terrain_height(fx, fz) - 0.05
		var sc := rng.randf_range(0.58, 0.96)
		var yaw := rng.randf_range(0.0, TAU)
		var tilt := rng.randf_range(-0.18, 0.18)
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
		basis = basis.scaled(Vector3(sc * rng.randf_range(0.88, 1.22), sc, sc))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(fx, fy, fz)))
		# 84% 绿/青/金自然草坡笔触 + 16% 暖杏/珊瑚野花印象派分色点彩
		var roll := rng.randf()
		var col: Color
		if roll < 0.36:
			col = dab_palette[0]
		elif roll < 0.66:
			col = dab_palette[1]
		elif roll < 0.80:
			col = dab_palette[3]
		elif roll < 0.90:
			col = dab_palette[2]
		elif roll < 0.96:
			col = dab_palette[4]
		else:
			col = dab_palette[5]
		mm.set_instance_color(i, col)

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = brush_card_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


func _is_groundcover_visible(tag: String, season_idx: int) -> bool:
	match tag:
		"grass_winter":
			return season_idx == 3
		"brush_shell":
			return season_idx != 3
		"wheat_sea":
			return season_idx != 3
		"wheat":
			return season_idx == 1 or season_idx == 2
		"flower_spring":
			return season_idx == 0
		"flower_summer":
			return season_idx == 1
		"flower_autumn":
			return season_idx == 2
		_:
			return season_idx != 3


static func _get_terrain_normal(x: float, z: float) -> Vector3:
	var eps := 0.28
	var hl := get_terrain_height(x - eps, z)
	var hr := get_terrain_height(x + eps, z)
	var hb := get_terrain_height(x, z - eps)
	var hf := get_terrain_height(x, z + eps)
	return Vector3(hl - hr, eps * 2.0, hb - hf).normalized()


static func _make_slope_aligned_basis(x: float, z: float, yaw: float, scale_v: Vector3, align_weight: float = 0.55) -> Basis:
	var n := _get_terrain_normal(x, z)
	var up_v := Vector3.UP.lerp(n, align_weight).normalized()
	var fwd_v := Vector3(sin(yaw), 0.0, cos(yaw))
	var right_v := up_v.cross(fwd_v).normalized()
	if right_v.length_squared() < 0.001:
		right_v = Vector3.RIGHT
	fwd_v = right_v.cross(up_v).normalized()
	return Basis(right_v, up_v, fwd_v).scaled(scale_v)


func _build_mm_layer(mesh: Mesh, count: int, z_start: float, lat_min: float, lat_max: float, sc_min: float, sc_max: float, cluster_patch: bool, align_wind: bool, rng: RandomNumberGenerator, mat: Material) -> MultiMeshInstance3D:
	if mesh == null or count <= 0:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count

	var patch_side := 1.0 if (int(absf(z_start) / CHUNK_LENGTH) % 2 == 0) else -1.0
	var drift_center_z := z_start - rng.randf_range(3.0, CHUNK_LENGTH - 3.0)
	for i in range(count):
		var fz := clampf(drift_center_z + rng.randf_range(-5.8, 5.8), z_start - CHUNK_LENGTH + 0.4, z_start - 0.4) if cluster_patch else (z_start - rng.randf_range(0.4, CHUNK_LENGTH - 0.4))
		var side := patch_side if (cluster_patch and rng.randf() < 0.84) else (-1.0 if rng.randf() < 0.5 else 1.0)
		var lat := side * rng.randf_range(lat_min, lat_max)
		var cp_mm := get_creek_presence(fz)
		if cp_mm > 0.20 and side < 0.0:
			var clat := get_creek_lat(fz)
			var chw := get_creek_half_w(fz) + 0.65
			if absf(lat - clat) < chw:
				lat = clat + (chw + 0.25 if lat > clat else -(chw + 0.25))
		var fx := get_road_x(fz) + lat
		if _is_inside_any_clearing(fx, fz, 0.0):
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(fx, -100.0, fz)))
			continue
		var n_slope := _get_terrain_normal(fx, fz)
		var slope_val := 1.0 - n_slope.y
		# 陡峭岩壁不浮插直立草丛，中缓坡加厚埋根并顺坡倾贴，彻底消灭斜坡浮草！
		if slope_val > 0.30:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(fx, -100.0, fz)))
			continue
		var fy := get_terrain_height(fx, fz) - 0.08 - slope_val * 0.45
		var sc := rng.randf_range(sc_min, sc_max)
		var yaw := rng.randf_range(-0.42, 0.42) if align_wind else rng.randf_range(0.0, TAU)
		var basis := _make_slope_aligned_basis(fx, fz, yaw, Vector3.ONE * sc, 0.52)
		mm.set_instance_transform(i, Transform3D(basis, Vector3(fx, fy, fz)))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


func _build_horizon_and_clouds() -> void:
	## 旧版 14 座灰白叠雾远山已整体升级由 DistantVistaDirector 四层清晰水粉山脉 + 蔚蓝海湾全景统一接管，
	## 此处仅保留体积云团构建（抬高至雪峰顶线之上晴空层，绝不拦腰遮糊远山轮廓！）
	_ridge_mats.clear()
	_ridge_entries.clear()
	_build_near_volumetric_clouds()


func _setup_volumetric_sky() -> void:
	if world_env == null or world_env.environment == null or registry.volumetric_sky_shader == null:
		return
	var env := world_env.environment
	if env.sky == null:
		env.sky = Sky.new()
	volumetric_sky_mat = ShaderMaterial.new()
	volumetric_sky_mat.shader = registry.volumetric_sky_shader
	volumetric_sky_mat.set_shader_parameter("sky_curve", 0.16)
	volumetric_sky_mat.set_shader_parameter("cloud_coverage", 0.56)
	volumetric_sky_mat.set_shader_parameter("cloud_density", 2.35)
	volumetric_sky_mat.set_shader_parameter("cloud_softness", 0.30)
	volumetric_sky_mat.set_shader_parameter("cirrus_amount", 0.38)
	volumetric_sky_mat.set_shader_parameter("cloud_scale", 1.0)
	volumetric_sky_mat.set_shader_parameter("wind_velocity", Vector2(0.0075, 0.0035))
	env.sky.sky_material = volumetric_sky_mat
	env.fog_sky_affect = 0.0


func _build_near_volumetric_clouds() -> void:
	_near_cloud_mats.clear()
	_near_cloud_entries.clear()
	if near_clouds_root == null:
		return
	for c in near_clouds_root.get_children().duplicate():
		c.queue_free()

	if registry.volumetric_cloud_near_shader == null:
		# 缺体积云 Shader 时优雅回退原有低模积云
		var fallback_spots := [
			["res://assets/3d/env/env_cloud_01.glb", Vector3(-34, 31, -124), Vector3(2.5, 2.1, 2.2), 0.15],
			["res://assets/3d/env/env_cloud_04.glb", Vector3(26, 33, -138), Vector3(2.8, 2.2, 2.3), -0.18],
			["res://assets/3d/env/env_cloud_03.glb", Vector3(-6, 40, -160), Vector3(3.4, 2.2, 2.4), 0.06],
		]
		for cs in fallback_spots:
			var cl := registry.instantiate_glb(cs[0], null, Color.WHITE, cloud_mat)
			if cl != null:
				cl.position = cs[1]
				cl.scale = cs[2]
				cl.rotation.y = float(cs[3])
				_disable_shadow_cast(cl)
				horizon_root.add_child(cl)
		return

	# 近处与中景 3D 空间体积云团（抬高至四层远山与雪冠主峰上方的晴空带，绝不拦腰遮糊山脊轮廓！）
	# [位置, 盒子尺寸(m), Y旋转, 种子, 视差系数, 局部覆盖度, 透明度]
	var near_specs := [
		[Vector3(-14.0, 32.5, -82.0),  Vector3(40.0, 14.0, 22.0), 0.12,  1.3, 0.20, 0.72, 0.96],
		[Vector3( 20.0, 35.0, -96.0),  Vector3(46.0, 15.5, 24.0), -0.16, 4.7, 0.18, 0.74, 0.96],
		[Vector3( -2.0, 41.0, -118.0), Vector3(60.0, 18.0, 28.0), 0.06,  9.2, 0.14, 0.74, 0.94],
		[Vector3(-52.0, 34.0, -96.0),  Vector3(46.0, 15.0, 24.0), -0.26, 13.5, 0.16, 0.70, 0.93],
		[Vector3( 52.0, 34.0, -100.0), Vector3(48.0, 15.5, 26.0), 0.22, 18.1, 0.16, 0.70, 0.93],
		# 头顶偏两侧低空浮云
		[Vector3(-30.0, 33.5, -36.0), Vector3(38.0, 12.0, 22.0), 0.42, 23.4, 0.24, 0.64, 0.90],
		[Vector3( 34.0, 35.0, -32.0), Vector3(40.0, 12.5, 22.0), -0.36, 27.8, 0.24, 0.64, 0.90],
		# 后景 180° 环绕体积云
		[Vector3( 18.0, 32.0,  86.0), Vector3(48.0, 15.0, 26.0), 2.90, 33.1, 0.18, 0.72, 0.94],
		[Vector3(-22.0, 35.5, 108.0), Vector3(56.0, 17.0, 30.0), -2.80, 39.6, 0.15, 0.74, 0.94],
		[Vector3(  4.0, 34.0,  52.0), Vector3(42.0, 13.0, 22.0), 3.08, 45.2, 0.22, 0.64, 0.88],
	]

	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE

	for idx in range(near_specs.size()):
		var sp = near_specs[idx]
		var mat := ShaderMaterial.new()
		mat.shader = registry.volumetric_cloud_near_shader
		mat.set_shader_parameter("cloud_seed", float(sp[3]))
		mat.set_shader_parameter("coverage", float(sp[5]))
		mat.set_shader_parameter("opacity", float(sp[6]))
		mat.set_shader_parameter("density_mult", 2.45)
		mat.set_shader_parameter("noise_scale", 3.1 + float(idx % 3) * 0.35)
		mat.set_shader_parameter("drift_speed", 0.036 + float(idx % 4) * 0.006)
		mat.set_shader_parameter("fog_fade_start", 135.0)
		mat.set_shader_parameter("fog_fade_end", 310.0)
		_near_cloud_mats.append(mat)

		var mi := MeshInstance3D.new()
		mi.name = "NearVolumetricCloud_%02d" % idx
		mi.mesh = unit_box
		mi.material_override = mat
		mi.position = sp[0]
		mi.scale = sp[1]
		mi.rotation.y = float(sp[2])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16.0
		near_clouds_root.add_child(mi)
		_near_cloud_entries.append({
			"node": mi,
			"base_pos": sp[0],
			"parallax": float(sp[4]),
			"base_cov": float(sp[5]),
			"base_opacity": float(sp[6]),
		})


func _build_weather_particles() -> void:
	weather_particles = GPUParticles3D.new()
	weather_particles.name = "SeasonAtmosphereParticles"
	weather_particles.amount = 48
	weather_particles.lifetime = 5.5
	weather_particles.preprocess = 3.5
	weather_particles.visibility_aabb = AABB(Vector3(-18, -10, -18), Vector3(36, 20, 36))
	weather_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_weather_proc_mat = ParticleProcessMaterial.new()
	_weather_proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_weather_proc_mat.emission_box_extents = Vector3(11.0, 3.2, 11.0)
	_weather_proc_mat.direction = Vector3(0.45, -1.0, 0.20)
	_weather_proc_mat.spread = 32.0
	_weather_proc_mat.initial_velocity_min = 0.55
	_weather_proc_mat.initial_velocity_max = 1.15
	_weather_proc_mat.gravity = Vector3(0.18, -0.35, 0.06)
	_weather_proc_mat.scale_min = 0.72
	_weather_proc_mat.scale_max = 1.28
	_weather_proc_mat.angular_velocity_min = -45.0
	_weather_proc_mat.angular_velocity_max = 45.0
	weather_particles.process_material = _weather_proc_mat

	var pimg := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for py in range(16):
		for px in range(16):
			var u := (float(px) + 0.5) / 8.0 - 1.0
			var v := (float(py) + 0.5) / 8.0 - 1.0
			var r := sqrt(u * u + v * v)
			var a := clampf(1.0 - smoothstep(0.35, 0.96, r), 0.0, 1.0)
			pimg.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	var ptex := ImageTexture.create_from_image(pimg)

	var qm := QuadMesh.new()
	qm.size = Vector2(0.11, 0.08)
	_weather_draw_mat = StandardMaterial3D.new()
	_weather_draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_weather_draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_weather_draw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_weather_draw_mat.albedo_texture = ptex
	_weather_draw_mat.albedo_color = Color(1.0, 0.88, 0.90, 0.82)
	qm.material = _weather_draw_mat
	weather_particles.draw_pass_1 = qm

	add_child(weather_particles)


func _disable_shadow_cast(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_disable_shadow_cast(c)


func _set_terrain_palette(rc: Color, rr: Color, re: Color, gs: Color, gsh: Color, gcr: Color, pb: Color) -> void:
	if terrain_mat == null:
		return
	terrain_mat.set_shader_parameter("road_center_col", rc)
	terrain_mat.set_shader_parameter("road_rut_col", rr)
	terrain_mat.set_shader_parameter("road_edge_col", re)
	terrain_mat.set_shader_parameter("grass_sun_col", gs)
	terrain_mat.set_shader_parameter("grass_shade_col", gsh)
	terrain_mat.set_shader_parameter("grass_crest_col", gcr)
	terrain_mat.set_shader_parameter("pebble_col", pb)
	if scenic_builder != null:
		scenic_builder.apply_terrain_grass_season(gs, gsh, gcr, pb)


func apply_life_stage(age: int) -> void:
	## 纯视觉人生时光天光层：10岁晨光初启 -> 30岁温暖午后 -> 55+岁黄金暮色余晖（让旅途画卷随人生缓缓流转）
	_current_age = maxi(10, age)
	apply_season(_current_season)


func set_pencil_post_material(mat: ShaderMaterial) -> void:
	pencil_post_mat = mat
	if pencil_post_mat != null:
		apply_season(_current_season)


func apply_season(season_idx: int) -> void:
	_current_season = season_idx % 4
	var env: Environment = world_env.environment if world_env != null else null
	var sky_mat: ProceduralSkyMaterial = null
	if env != null and env.sky != null:
		sky_mat = env.sky.sky_material as ProceduralSkyMaterial

	# 人生岁月光影推移权重：0.0（少年晨光）-> 0.5（成年暖阳）-> 1.0（晚年温柔金色余晖）
	var life_t := clampf((float(_current_age) - 10.0) / 52.0, 0.0, 1.0)
	var twilight_t := smoothstep(0.45, 1.0, life_t)

	var ridge_tint := Color.WHITE
	var sh_tint := Color(0.44, 0.58, 0.68)
	var lit_tint := Color(1.06, 1.01, 0.90)
	var haze_col := Color(0.76, 0.86, 0.95)
	var sun_col := Color(1.0, 0.95, 0.85)
	var sun_eng := 1.40
	var sky_top := Color(0.12, 0.42, 0.86)
	var sky_hor := Color(0.68, 0.85, 0.96)
	var gnd_hor := Color(0.78, 0.86, 0.84)

	var pp_ink_warm := Color(0.20, 0.15, 0.13)
	var pp_ink_cool := Color(0.14, 0.19, 0.28)
	var pp_hatch_tint := Color(0.24, 0.34, 0.46)
	var pp_paper_tint := Color(0.99, 0.97, 0.93)
	var pp_vibrance := 0.18
	var pp_hatch_str := 0.28

	match _current_season:
		0: # 春 · 平衡印象派水粉春日：柔和暖鼠尾草绿坡 + 钴蓝薰衣草冷影 + 纸白日光土路 + 群青天青清溪
			_set_terrain_palette(
				Color(0.88, 0.79, 0.64), Color(0.62, 0.50, 0.38), Color(0.60, 0.56, 0.40),
				Color(0.58, 0.72, 0.36), Color(0.24, 0.48, 0.38), Color(0.84, 0.86, 0.46),
				Color(0.68, 0.64, 0.59)
			)
			sh_tint = Color(0.46, 0.52, 0.84)
			lit_tint = Color(1.12, 1.07, 0.94)
			_set_foliage_season(
				Color(1.06, 1.08, 0.92), Color(0.92, 1.02, 0.98), Color(1.08, 1.08, 0.90),
				Color(1.04, 1.05, 0.92), Color(1.10, 1.02, 1.04), Color(0.92, 1.06, 0.68),
				Color(1.02, 1.05, 0.96), sh_tint, lit_tint, 0.0
			)
			_set_water_season(Color(0.14, 0.40, 0.76), Color(0.26, 0.68, 0.84), Color(0.88, 0.94, 0.99), 0.74, 0.0)
			_set_weather_season(Color(1.0, 0.82, 0.89, 0.84), Vector3(0.48, -0.32, 0.14), 0.65, Vector2(0.095, 0.065))
			ridge_tint = Color(0.90, 0.96, 1.04)
			sun_col = Color(1.0, 0.96, 0.86)
			sun_eng = 1.44
			sky_top = Color(0.14, 0.48, 0.88)
			sky_hor = Color(0.76, 0.90, 0.98)
			gnd_hor = Color(0.82, 0.89, 0.88)
			haze_col = Color(0.80, 0.88, 0.97)
			pp_ink_warm = Color(0.24, 0.17, 0.14)
			pp_ink_cool = Color(0.18, 0.24, 0.44)
			pp_hatch_tint = Color(0.32, 0.40, 0.70)
			pp_paper_tint = Color(1.00, 0.98, 0.94)
			pp_vibrance = 0.24
		1: # 夏 · 盛夏炽阳油画：浓郁深翠盛夏草坡 + 热烈暖金麦浪 + 深蔚蓝晴空 + 明亮金阳与暖赭土路（与春日嫩绿明确区分）
			_set_terrain_palette(
				Color(0.92, 0.77, 0.54), Color(0.64, 0.47, 0.30), Color(0.56, 0.50, 0.32),
				Color(0.32, 0.58, 0.24), Color(0.14, 0.38, 0.26), Color(0.96, 0.80, 0.28),
				Color(0.64, 0.58, 0.50)
			)
			sh_tint = Color(0.34, 0.46, 0.86)
			lit_tint = Color(1.18, 1.06, 0.84)
			_set_foliage_season(
				Color(0.86, 1.00, 0.78), Color(0.76, 0.94, 0.86), Color(0.90, 1.02, 0.74),
				Color(0.88, 0.98, 0.78), Color(1.14, 1.00, 0.86), Color(1.22, 0.96, 0.56),
				Color(0.92, 1.00, 0.86), sh_tint, lit_tint, 0.0
			)
			_set_water_season(Color(0.08, 0.34, 0.78), Color(0.16, 0.66, 0.88), Color(0.92, 0.96, 1.00), 0.78, 0.0)
			_set_weather_season(Color(1.0, 0.92, 0.54, 0.76), Vector3(0.24, 0.16, 0.08), 0.42, Vector2(0.075, 0.075))
			ridge_tint = Color(0.86, 0.94, 1.06)
			sun_col = Color(1.0, 0.92, 0.74)
			sun_eng = 1.56
			sky_top = Color(0.06, 0.36, 0.86)
			sky_hor = Color(0.64, 0.86, 0.98)
			gnd_hor = Color(0.76, 0.86, 0.84)
			haze_col = Color(0.74, 0.85, 0.96)
			pp_ink_warm = Color(0.26, 0.16, 0.12)
			pp_ink_cool = Color(0.14, 0.22, 0.48)
			pp_hatch_tint = Color(0.28, 0.38, 0.76)
			pp_paper_tint = Color(1.00, 0.96, 0.89)
			pp_vibrance = 0.30
		2: # 秋 · 印象派暖金秋原：琥珀金麦坡 + 薰衣草紫蓝影 + 炽热红枫 + 柔杏晨霞地平线
			_set_terrain_palette(
				Color(0.86, 0.74, 0.57), Color(0.58, 0.45, 0.33), Color(0.56, 0.48, 0.34),
				Color(0.74, 0.62, 0.30), Color(0.34, 0.42, 0.36), Color(0.92, 0.74, 0.34),
				Color(0.64, 0.60, 0.56)
			)
			sh_tint = Color(0.48, 0.48, 0.82)
			lit_tint = Color(1.13, 1.04, 0.88)
			_set_foliage_season(
				Color(1.22, 0.88, 0.48), Color(0.84, 0.94, 0.95), Color(1.32, 0.52, 0.32),
				Color(1.10, 0.92, 0.64), Color(1.08, 0.95, 0.80), Color(1.08, 0.96, 0.74),
				Color(1.20, 0.90, 0.54), sh_tint, lit_tint, 0.0
			)
			_set_water_season(Color(0.16, 0.36, 0.68), Color(0.28, 0.58, 0.74), Color(0.84, 0.88, 0.96), 0.55, 0.0)
			_set_weather_season(Color(0.94, 0.44, 0.24, 0.84), Vector3(0.50, -0.42, 0.16), 0.78, Vector2(0.12, 0.08))
			ridge_tint = Color(0.82, 0.86, 0.98)
			sun_col = Color(1.0, 0.92, 0.78)
			sun_eng = 1.46
			sky_top = Color(0.18, 0.42, 0.82)
			sky_hor = Color(0.84, 0.86, 0.95)
			gnd_hor = Color(0.82, 0.84, 0.92)
			haze_col = Color(0.80, 0.85, 0.95)
			pp_ink_warm = Color(0.26, 0.15, 0.14)
			pp_ink_cool = Color(0.18, 0.18, 0.42)
			pp_hatch_tint = Color(0.36, 0.34, 0.68)
			pp_paper_tint = Color(1.00, 0.97, 0.91)
			pp_vibrance = 0.26
		3: # 冬 · 纸白雪国水彩：清透纸白风纹雪坡 + 深褐冻土/泥雪/冰斑路面 + 暖赭霜草枯苇 + 亮薰衣草钴蓝雪影
			_set_terrain_palette(
				Color(0.56, 0.49, 0.44), Color(0.35, 0.31, 0.30), Color(0.68, 0.74, 0.86),
				Color(0.94, 0.96, 1.00), Color(0.64, 0.70, 0.90), Color(0.99, 0.99, 1.00),
				Color(0.52, 0.56, 0.64)
			)
			sh_tint = Color(0.52, 0.58, 0.88)
			lit_tint = Color(1.06, 1.04, 0.98)
			_set_foliage_season(
				Color(0.78, 0.84, 0.94), Color(0.80, 0.88, 0.96), Color(0.80, 0.86, 0.94),
				Color(0.94, 0.76, 0.46), Color(0.90, 0.92, 0.98), Color(0.92, 0.93, 0.98),
				Color(0.94, 0.96, 1.00), sh_tint, lit_tint, 0.88
			)
			_set_water_season(Color(0.38, 0.58, 0.82), Color(0.66, 0.82, 0.96), Color(0.90, 0.94, 1.00), 0.0, 0.92)
			_set_weather_season(Color(0.97, 0.98, 1.0, 0.84), Vector3(0.24, -0.62, 0.10), 0.88, Vector2(0.09, 0.09))
			ridge_tint = Color(0.98, 1.02, 1.12)
			sun_col = Color(1.00, 0.97, 0.94)
			sun_eng = 1.34
			sky_top = Color(0.24, 0.48, 0.84)
			sky_hor = Color(0.82, 0.88, 0.98)
			gnd_hor = Color(0.86, 0.89, 0.97)
			haze_col = Color(0.84, 0.89, 0.97)
			pp_ink_warm = Color(0.20, 0.20, 0.30)
			pp_ink_cool = Color(0.18, 0.22, 0.44)
			pp_hatch_tint = Color(0.38, 0.44, 0.72)
			pp_paper_tint = Color(0.99, 0.99, 1.00)
			pp_vibrance = 0.18
			pp_hatch_str = 0.28

	# 融入人生阶段天光温度（中年以后渐入温暖杏金余晖，太阳仰角缓降，长影流光）
	if twilight_t > 0.01:
		sun_col = sun_col.lerp(Color(1.0, 0.86, 0.66), twilight_t * 0.48)
		sky_hor = sky_hor.lerp(Color(0.94, 0.82, 0.70), twilight_t * 0.42)
		haze_col = haze_col.lerp(Color(0.92, 0.82, 0.72), twilight_t * 0.38)
		lit_tint = lit_tint.lerp(Color(1.08, 0.95, 0.78), twilight_t * 0.35)
		sh_tint = sh_tint.lerp(Color(0.42, 0.38, 0.64), twilight_t * 0.35)
		pp_hatch_tint = pp_hatch_tint.lerp(Color(0.28, 0.20, 0.50), twilight_t * 0.38)
		pp_paper_tint = pp_paper_tint.lerp(Color(1.00, 0.95, 0.88), twilight_t * 0.40)

	if pencil_post_mat != null:
		pencil_post_mat.set_shader_parameter("ink_warm_col", pp_ink_warm)
		pencil_post_mat.set_shader_parameter("ink_cool_col", pp_ink_cool)
		pencil_post_mat.set_shader_parameter("hatch_shadow_tint", pp_hatch_tint)
		pencil_post_mat.set_shader_parameter("paper_tint", pp_paper_tint)
		pencil_post_mat.set_shader_parameter("vibrance", pp_vibrance)
		pencil_post_mat.set_shader_parameter("hatch_strength", pp_hatch_str)

	if terrain_mat != null:
		terrain_mat.set_shader_parameter("shadow_tint", sh_tint)
		terrain_mat.set_shader_parameter("warm_lit_tint", lit_tint)

	if bark_wood_mat != null:
		bark_wood_mat.set_shader_parameter("shadow_tint", sh_tint)
		bark_wood_mat.set_shader_parameter("warm_lit_tint", lit_tint)
		bark_wood_mat.set_shader_parameter("snow_amount", 0.68 if _current_season == 3 else 0.0)

	if scenic_builder != null:
		scenic_builder.apply_season(sh_tint, lit_tint, 0.65 if _current_season == 3 else 0.0)

	if brush_card_mat != null:
		var bc_tint := Color(1.02, 1.02, 0.94)
		match _current_season:
			0:
				bc_tint = Color(1.04, 1.06, 0.94)
			1:
				bc_tint = Color(1.05, 1.02, 0.90)
			2:
				bc_tint = Color(1.18, 0.90, 0.64)
			3:
				bc_tint = Color(0.92, 0.95, 1.02)
		brush_card_mat.set_shader_parameter("season_tint", bc_tint)
		brush_card_mat.set_shader_parameter("shadow_tint", sh_tint)
		brush_card_mat.set_shader_parameter("warm_lit_tint", lit_tint)
		brush_card_mat.set_shader_parameter("snow_amount", 0.92 if _current_season == 3 else 0.0)

	if cloud_mat != null:
		cloud_mat.set_shader_parameter("shadow_tint", sh_tint)
		cloud_mat.set_shader_parameter("warm_lit_tint", lit_tint)

	var sun_dir_vec := Vector3(0.45, 0.52, -0.72).normalized()
	if sun != null:
		sun.light_color = sun_col
		sun.light_energy = sun_eng
		# 少年清亮晨阳(-36°) -> 壮年丰润午后(-30°) -> 暮年温柔黄金低阳(-22°)，斜侧光拉出修长紫蓝投影
		var sun_pitch := lerpf(-36.0, -22.0, life_t)
		var sun_yaw := lerpf(-50.0, -64.0, life_t)
		sun.rotation_degrees = Vector3(sun_pitch, sun_yaw, 0.0)
		# DirectionalLight3D 指向 -Z，光源方向为 +Z（面向太阳的向量）
		sun_dir_vec = sun.transform.basis.z.normalized()

	# 四季体积云覆盖度与层次参数（春柔云、夏大积云、秋高爽疏云、冬静谧厚云）
	var far_cov := 0.58
	var far_cirrus := 0.42
	var near_cov_mult := 1.04
	var near_dens := 2.45
	match _current_season:
		0: # 春
			far_cov = 0.54
			far_cirrus = 0.46
			near_cov_mult = 0.98
			near_dens = 2.25
		1: # 夏
			far_cov = 0.62
			far_cirrus = 0.36
			near_cov_mult = 1.08
			near_dens = 2.65
		2: # 秋
			far_cov = 0.52
			far_cirrus = 0.52
			near_cov_mult = 0.96
			near_dens = 2.35
		3: # 冬
			far_cov = 0.66
			far_cirrus = 0.28
			near_cov_mult = 1.10
			near_dens = 2.70

	# 控曝云层受光色（奶油纸白而非刺眼过曝白）+ 鲜活钴蓝云腹阴影
	var cloud_lit := Color(1.12, 1.09, 1.03).lerp(sun_col * 1.10, 0.35)
	var cloud_sh := Color(0.32, 0.48, 0.78).lerp(sh_tint, 0.40)
	if twilight_t > 0.01:
		cloud_lit = cloud_lit.lerp(Color(1.14, 0.92, 0.72), twilight_t * 0.52)
		cloud_sh = cloud_sh.lerp(Color(0.48, 0.42, 0.66), twilight_t * 0.42)

	if volumetric_sky_mat != null:
		volumetric_sky_mat.set_shader_parameter("sky_top_color", sky_top)
		volumetric_sky_mat.set_shader_parameter("sky_horizon_color", sky_hor)
		volumetric_sky_mat.set_shader_parameter("ground_horizon_color", gnd_hor)
		volumetric_sky_mat.set_shader_parameter("cloud_lit_color", cloud_lit)
		volumetric_sky_mat.set_shader_parameter("cloud_shadow_color", cloud_sh)
		volumetric_sky_mat.set_shader_parameter("sun_glow_color", sun_col)
		volumetric_sky_mat.set_shader_parameter("cloud_coverage", far_cov)
		volumetric_sky_mat.set_shader_parameter("cirrus_amount", far_cirrus)
	elif sky_mat != null:
		sky_mat.sky_top_color = sky_top
		sky_mat.sky_horizon_color = sky_hor
		sky_mat.ground_horizon_color = gnd_hor

	for i in range(_near_cloud_mats.size()):
		var nmat := _near_cloud_mats[i]
		var base_c := float(_near_cloud_entries[i]["base_cov"]) if i < _near_cloud_entries.size() else 0.68
		nmat.set_shader_parameter("sun_dir", sun_dir_vec)
		nmat.set_shader_parameter("cloud_lit_color", cloud_lit)
		nmat.set_shader_parameter("cloud_shadow_color", cloud_sh)
		nmat.set_shader_parameter("sun_glow_color", sun_col)
		nmat.set_shader_parameter("haze_color", haze_col)
		nmat.set_shader_parameter("coverage", clampf(base_c * near_cov_mult, 0.35, 0.90))
		nmat.set_shader_parameter("density_mult", near_dens)

	if cinema_atmosphere != null:
		cinema_atmosphere.apply_lighting(sun_dir_vec, sun_col, _current_season, twilight_t)
	lighting_applied.emit(_current_season, sun_dir_vec, twilight_t)

	if creek_fish != null:
		creek_fish.apply_season(_current_season)

	if distant_vista != null:
		distant_vista.apply_atmosphere(sh_tint, lit_tint, haze_col, sun_dir_vec, _current_season, twilight_t)

	_last_sh_tint = sh_tint
	_last_lit_tint = lit_tint
	if is_instance_valid(roadside_campfire):
		CampfireBuilder.apply_rug_season(roadside_campfire, sh_tint, lit_tint, 0.85 if _current_season == 3 else 0.0)

	if env != null:
		env.fog_light_color = haze_col
		env.fog_sky_affect = 0.0
		env.fog_sun_scatter = lerpf(0.32, 0.48, twilight_t)

	var is_winter := (_current_season == 3)
	for i in range(_ridge_mats.size()):
		var rm := _ridge_mats[i]
		rm.set_shader_parameter("shadow_tint", sh_tint)
		rm.set_shader_parameter("warm_lit_tint", lit_tint)
		rm.set_shader_parameter("horizon_haze_col", haze_col)
		if is_winter:
			rm.set_shader_parameter("use_vertex_color", 0.0)
			rm.set_shader_parameter("base_tint", Color(0.88, 0.91, 0.97) if i % 2 == 0 else Color(0.83, 0.88, 0.95))
		else:
			rm.set_shader_parameter("use_vertex_color", 1.0)
			rm.set_shader_parameter("base_tint", ridge_tint)

	for chunk in road_chunks:
		for child in chunk.get_children():
			if child.has_meta("season_vis"):
				var sv := String(child.get_meta("season_vis"))
				if sv == "deciduous_leafy":
					child.visible = not is_winter
					_set_occluder_enabled(child, child.visible)
				elif sv == "deciduous_winter_bare":
					child.visible = is_winter
					_set_occluder_enabled(child, child.visible)
			elif child.has_meta("seasonal_groundcover"):
				var tag := String(child.get_meta("seasonal_groundcover"))
				child.visible = _is_groundcover_visible(tag, _current_season)


func _set_occluder_enabled(node: Node, enabled: bool) -> void:
	var body := node.get_node_or_null("CameraOccluderBody") as StaticBody3D
	if body == null:
		return
	for c in body.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = not enabled


func _set_foliage_season(tree_tint: Color, pine_tint: Color, maple_tint: Color, grass_tint: Color, flower_tint: Color, wheat_tint: Color, block_tint: Color, sh_tint: Color, lit_tint: Color, snow_amt: float) -> void:
	_apply_fol_params(tree_foliage_mat, tree_tint, sh_tint, lit_tint, snow_amt)
	_apply_fol_params(broadleaf_card_mat, tree_tint, sh_tint, lit_tint, snow_amt)
	_apply_fol_params(pine_foliage_mat, pine_tint, sh_tint, lit_tint, snow_amt)
	_apply_fol_params(pine_card_mat, pine_tint, sh_tint, lit_tint, snow_amt)
	_apply_fol_params(maple_foliage_mat, maple_tint, sh_tint, lit_tint, snow_amt)
	_apply_fol_params(maple_card_mat, maple_tint, sh_tint, lit_tint, snow_amt)
	_apply_fol_params(bush_foliage_mat, tree_tint, sh_tint, lit_tint, snow_amt * 0.94)
	_apply_fol_params(bush_card_mat, tree_tint, sh_tint, lit_tint, snow_amt * 0.94)
	_apply_fol_params(reed_foliage_mat, grass_tint, sh_tint, lit_tint, snow_amt * 0.48)
	_apply_fol_params(grass_foliage_mat, grass_tint, sh_tint, lit_tint, snow_amt * 0.42)
	_apply_fol_params(flower_foliage_mat, flower_tint, sh_tint, lit_tint, 0.0)
	_apply_fol_params(wheat_foliage_mat, wheat_tint, sh_tint, lit_tint, 0.0)
	_apply_fol_params(rock_season_mat, Color.WHITE, sh_tint, lit_tint, snow_amt * 0.82)
	if rock_season_mat != null:
		match _current_season:
			0: # 春：温润浅暖灰砂岩，微尘淡草土
				rock_season_mat.set_shader_parameter("rock_base_col", Color(0.56, 0.53, 0.47))
				rock_season_mat.set_shader_parameter("rock_light_col", Color(0.75, 0.71, 0.63))
				rock_season_mat.set_shader_parameter("earth_dust_col", Color(0.68, 0.62, 0.46))
				rock_season_mat.set_shader_parameter("lichen_col", Color(0.54, 0.58, 0.44))
				rock_season_mat.set_shader_parameter("lichen_strength", 0.06)
			1: # 夏：阳光暖米砂岩，融入旱土草坡
				rock_season_mat.set_shader_parameter("rock_base_col", Color(0.58, 0.53, 0.46))
				rock_season_mat.set_shader_parameter("rock_light_col", Color(0.77, 0.71, 0.60))
				rock_season_mat.set_shader_parameter("earth_dust_col", Color(0.76, 0.65, 0.47))
				rock_season_mat.set_shader_parameter("lichen_col", Color(0.57, 0.58, 0.44))
				rock_season_mat.set_shader_parameter("lichen_strength", 0.04)
			2: # 秋：暖赭风化砂岩，与金秋土坡和谐相融
				rock_season_mat.set_shader_parameter("rock_base_col", Color(0.58, 0.51, 0.43))
				rock_season_mat.set_shader_parameter("rock_light_col", Color(0.78, 0.68, 0.56))
				rock_season_mat.set_shader_parameter("earth_dust_col", Color(0.80, 0.65, 0.46))
				rock_season_mat.set_shader_parameter("lichen_col", Color(0.66, 0.58, 0.42))
				rock_season_mat.set_shader_parameter("lichen_strength", 0.03)
			3: # 冬：冷调清灰岩配顶面雪霜
				rock_season_mat.set_shader_parameter("rock_base_col", Color(0.52, 0.54, 0.59))
				rock_season_mat.set_shader_parameter("rock_light_col", Color(0.72, 0.75, 0.81))
				rock_season_mat.set_shader_parameter("earth_dust_col", Color(0.82, 0.86, 0.92))
				rock_season_mat.set_shader_parameter("lichen_col", Color(0.58, 0.61, 0.66))
				rock_season_mat.set_shader_parameter("lichen_strength", 0.0)
	_apply_fol_params(terrain_block_mat, block_tint, sh_tint, lit_tint, snow_amt * 0.92)


func _apply_fol_params(mat: ShaderMaterial, tint: Color, sh: Color, lit: Color, snow: float) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("season_tint", tint)
	mat.set_shader_parameter("shadow_tint", sh)
	mat.set_shader_parameter("warm_lit_tint", lit)
	mat.set_shader_parameter("snow_amount", snow)


func _set_water_season(deep_col: Color, shallow_col: Color, sky_ref: Color, flow_spd: float, freeze_amt: float) -> void:
	if water_mat != null:
		water_mat.set_shader_parameter("deep_slate_col", deep_col)
		water_mat.set_shader_parameter("teal_wash_col", shallow_col)
		water_mat.set_shader_parameter("sky_reflect_col", sky_ref)
		water_mat.set_shader_parameter("flow_speed", flow_spd)
		water_mat.set_shader_parameter("freeze_amount", freeze_amt)
	if scenic_builder != null:
		scenic_builder.apply_water_season(deep_col, shallow_col, freeze_amt)


func _set_weather_season(col: Color, grav: Vector3, spd: float, quad_sz: Vector2) -> void:
	if _weather_draw_mat != null:
		_weather_draw_mat.albedo_color = col
	if _weather_proc_mat != null:
		_weather_proc_mat.gravity = grav
		_weather_proc_mat.initial_velocity_min = spd * 0.65
		_weather_proc_mat.initial_velocity_max = spd * 1.25
	if weather_particles != null and weather_particles.draw_pass_1 is QuadMesh:
		(weather_particles.draw_pass_1 as QuadMesh).size = quad_sz


const TOWN_LANDMARK_Z_OFFSET: float = 4.2

static func _compute_safe_town_x(lz: float) -> float:
	## 沿城镇近路一侧覆盖范围采样道路最右侧弯道极值，既紧贴主路方便交互，又确保大集镇在弯道处不挡道
	var max_road_x: float = get_road_x(lz)
	for step_i in range(-7, 7):
		var rx: float = get_road_x(lz + float(step_i) * 2.0)
		if rx > max_road_x:
			max_road_x = rx
	# 城镇底座最左缘位于 lx - 11.0，加 14.2 保证即便在最右弯道也距路心至少 3.2m，踏步石直接衔接土路边
	return max_road_x + 14.2


func prepare_upcoming_town(town_age: int, trigger_z: float, current_z: float) -> void:
	## 远景流式预生成城镇：距触发点 128m 时先锁平地（后续流式 Chunk 天生平整零重建），距 86m 时建镇并分帧生成镇民
	if town_age <= 0 or registry == null or landmark_root == null:
		return
	var rem_z: float = current_z - trigger_z
	if rem_z > 128.0 or rem_z < -12.0:
		return
	var lz: float = trigger_z - TOWN_LANDMARK_Z_OFFSET
	var road_x: float = get_road_x(lz)
	var lx: float = _compute_safe_town_x(lz)

	# 阶段 1：在道路分块尚未流式到达前先预留平地，彻底消除临时重算 4~5 个地形块造成的卡顿
	if _town_clearing_reserved_age != town_age:
		_town_clearing_reserved_age = town_age
		_has_town_clearing = false
		var base_y_res: float = get_terrain_height(road_x, lz) + 0.05
		_town_clearing_rect = Rect2(lx - 11.2, lz - 19.5, 40.0, 38.0)
		_town_clearing_y = base_y_res - 0.06
		_has_town_clearing = true
		_pending_town_chunk_rebuilds.clear()
		for c in road_chunks:
			if not is_instance_valid(c):
				continue
			var z_s: float = float(c.get_meta("z_start"))
			if z_s >= lz - 34.0 and (z_s - CHUNK_LENGTH) <= lz + 34.0:
				_pending_town_chunk_rebuilds.append(c)

	# 阶段 2：距离触发点 <= 86m 时，在远景地平线提前立起整座城镇，并把 10 位镇民加入分帧队列
	if rem_z <= 86.0 and (_preloaded_town_age != town_age or _preloaded_town_node == null or not is_instance_valid(_preloaded_town_node)):
		if _preloaded_town_node != null and is_instance_valid(_preloaded_town_node):
			_preloaded_town_node.queue_free()
		_town_npcs.clear()
		_pending_town_npc_jobs.clear()
		var landmark: Node3D = registry.instantiate_landmark(2)
		var base_y: float = _town_clearing_y + 0.06
		landmark.position = Vector3(lx, base_y, lz)
		landmark_root.add_child(landmark)
		_clear_foliage_in_rect(lx - 11.5, lx + 29.0, lz - 20.0, lz + 19.5)
		_preloaded_town_node = landmark
		_preloaded_town_age = town_age
		_preloaded_town_z = lz
		_spawn_town_npcs(landmark)


func show_station_landmark(station_type: String, travel_z: float, candidate: NpcModel = null) -> void:
	clear_roadside_campfire()
	if station_type == "":
		clear_landmark(true)
		return
	if station_type == "town":
		# 若前方远景已提前预生成好城镇，抵达时直接 0ms 无缝复用，零卡顿零凭空闪现！
		if _preloaded_town_node != null and is_instance_valid(_preloaded_town_node) and absf(_preloaded_town_z - (travel_z - TOWN_LANDMARK_Z_OFFSET)) <= 36.0:
			clear_candidate_rig()
			if candidate != null:
				spawn_candidate_rig(candidate, travel_z)
			return
		clear_landmark(true)
		var landmark: Node3D = registry.instantiate_landmark(2)
		var lz: float = travel_z - TOWN_LANDMARK_Z_OFFSET
		var road_x: float = get_road_x(lz)
		var lx: float = _compute_safe_town_x(lz)
		_has_town_clearing = false
		var base_y: float = get_terrain_height(road_x, lz) + 0.05
		_town_clearing_rect = Rect2(lx - 11.2, lz - 19.5, 40.0, 38.0)
		_town_clearing_y = base_y - 0.06
		_has_town_clearing = true
		for c in road_chunks:
			if not is_instance_valid(c):
				continue
			var z_s: float = float(c.get_meta("z_start"))
			if z_s >= lz - 34.0 and (z_s - CHUNK_LENGTH) <= lz + 34.0:
				_populate_chunk_geometry(c, z_s)
		landmark.position = Vector3(lx, base_y, lz)
		_clear_foliage_in_rect(lx - 12.0, lx + 29.0, lz - 20.0, lz + 19.5)
		landmark_root.add_child(landmark)
		_preloaded_town_node = landmark
		_preloaded_town_z = lz
		_spawn_town_npcs(landmark)
		if candidate != null:
			spawn_candidate_rig(candidate, travel_z)
		return

	clear_landmark(false)
	var lz_cf: float = travel_z - 5.6
	var lx_cf: float = get_road_x(lz_cf) + 3.85
	_activate_campfire_clearing(lx_cf, lz_cf)
	var landmark_cf: Node3D = registry.instantiate_landmark(1)
	landmark_cf.position = Vector3(lx_cf, get_terrain_height(lx_cf, lz_cf), lz_cf)
	landmark_cf.set_meta("roadside_campfire", true)
	roadside_campfire = landmark_cf
	landmark_root.add_child(landmark_cf)
	_ground_campfire_to_terrain(landmark_cf)
	var ja_cf := get_node_or_null("/root/JourneyAudio")
	if ja_cf != null and ja_cf.has_method("attach_world_loop"):
		ja_cf.call("attach_world_loop", "AMB03", landmark_cf)
	if candidate != null:
		spawn_candidate_rig(candidate, travel_z)


func spawn_roadside_campfire(z_pos: float) -> Node3D:
	clear_roadside_campfire()
	# 溪流位于道路左侧（-X），路边篝火放在道路右侧（+3.85m）并自动平整出与路面齐平的 3.85m 营地空地台地，绝不让陡坡或红峡岩壁穿进地毯！
	var lx := get_road_x(z_pos) + 3.85
	_activate_campfire_clearing(lx, z_pos)
	var ly := get_terrain_height(lx, z_pos)
	roadside_campfire = registry.instantiate_landmark(1)
	roadside_campfire.position = Vector3(lx, ly, z_pos)
	roadside_campfire.set_meta("roadside_campfire", true)
	landmark_root.add_child(roadside_campfire)
	_ground_campfire_to_terrain(roadside_campfire)
	var ja_rcf := get_node_or_null("/root/JourneyAudio")
	if ja_rcf != null and ja_rcf.has_method("attach_world_loop"):
		ja_rcf.call("attach_world_loop", "AMB03", roadside_campfire)
	return roadside_campfire


func _activate_campfire_clearing(lx: float, lz: float) -> void:
	## 零卡顿腾出篝火专属平整营地空地：锁定圆形平地台地 -> 仅重建覆盖范围内的 ChunkTerrain 网格 -> 清障并贴合外缘过渡坡树石
	_has_campfire_clearing = false
	var target_y := get_road_y(lz) + 0.05
	_campfire_clearing_center = Vector2(lx, lz)
	_campfire_clearing_y = target_y
	_has_campfire_clearing = true

	_clear_foliage_in_rect(lx - 5.4, lx + 5.4, lz - 5.4, lz + 5.4)
	_clear_foliage_around_campfire(lx, lz, 5.4)

	for ch in road_chunks:
		if not is_instance_valid(ch):
			continue
		var z_s := float(ch.get_meta("z_start"))
		var z_e := z_s - CHUNK_LENGTH
		if z_s >= lz - 11.5 and z_e <= lz + 11.5:
			_rebuild_chunk_terrain_only(ch, z_s, z_e)
			# 重新贴合过渡坡外环 (4.2m..10.8m) 上保留的树木、巨石与 MultiMesh 草花，杜绝地形压平后周边植被悬空！
			for child in ch.get_children():
				if child is MultiMeshInstance3D:
					var mm := (child as MultiMeshInstance3D).multimesh
					if mm == null:
						continue
					for mi_idx in range(mm.instance_count):
						var xf := mm.get_instance_transform(mi_idx)
						if xf.basis.get_scale().length_squared() < 0.0001:
							continue
						var p := xf.origin
						var d_mm := Vector2(p.x - lx, p.z - lz).length()
						if d_mm > 4.2 and d_mm < 10.6:
							var new_gy := get_terrain_height(p.x, p.z)
							if p.y > new_gy + 0.06:
								xf.origin.y = new_gy - 0.12
								mm.set_instance_transform(mi_idx, xf)
					continue
				if not (child is Node3D):
					continue
				if child.has_meta("is_terrain") or String(child.name).begins_with("Chunk"):
					continue
				var c3 := child as Node3D
				var gp := c3.global_position
				var d_cf := Vector2(gp.x - lx, gp.z - lz).length()
				var nm_lo := String(c3.name).to_lower()
				var sp_lo := String(c3.scene_file_path).to_lower()
				# 距离营地平地 9.4m 内的峡谷巨岩与坡石直接隐去（兼容 Godot 重名节点 @Node3D@...，彻底避免削崖后巨石悬挑！）
				if d_cf < 9.4 and (nm_lo.contains("rock") or nm_lo.contains("bank") or sp_lo.contains("rock") or sp_lo.contains("bank")):
					if c3.visible:
						c3.visible = false
						_hidden_clearing_props.append(c3)
					continue
				if d_cf > 4.2 and d_cf < 10.8:
					var old_h := get_terrain_height(gp.x, gp.z)
					var slope_v := 1.0 - _get_terrain_normal(gp.x, gp.z).y
					var target_sink := 0.72 + slope_v * 1.65
					if gp.y > old_h - target_sink + 0.08:
						c3.position.y = old_h - target_sink


func _rebuild_chunk_terrain_only(chunk: Node3D, z_start: float, z_end: float) -> void:
	for child in chunk.get_children().duplicate():
		if child.has_meta("is_terrain") or String(child.name) == "ChunkTerrain":
			chunk.remove_child(child)
			child.queue_free()
	_build_chunk_terrain_mesh(chunk, z_start, z_end)


func _ground_campfire_to_terrain(campfire: Node3D) -> void:
	## 将篝火周围各独立陈设（长凳/避风棚/柴堆/茶垫/提灯/石圈）及手织营地地毯组逐一严密贴合真实地形高度，彻底消除斜坡悬空
	if campfire == null or not is_instance_valid(campfire):
		return
	var base_y := campfire.position.y
	for prop_name in ["LogBench", "FirewoodStack", "TravelerTeaCorner", "CampLanternPost", "TravelerShelter"]:
		var node := campfire.get_node_or_null(prop_name) as Node3D
		if node != null:
			var gp := campfire.to_global(node.position)
			node.position.y = get_terrain_height(gp.x, gp.z) - base_y
			if prop_name == "TravelerTeaCorner":
				node.basis = _make_slope_aligned_basis(gp.x, gp.z, node.rotation.y, Vector3.ONE, 0.85)
				node.position.y += 0.014
	var ring := campfire.get_node_or_null("StoneRing") as Node3D
	if ring != null:
		for ch in ring.get_children():
			if ch is Node3D:
				var c3 := ch as Node3D
				var gp := ring.to_global(c3.position)
				c3.position.y += (get_terrain_height(gp.x, gp.z) - base_y) + 0.015
	# 逐顶点随坡铺展三件套手织地毯（主环毯 / 避风棚睡毯 / 茶具织垫）并同步当前四季冷暖与冬霜
	CampfireBuilder.conform_rugs_to_terrain(campfire, Callable(RoadStreamer, "get_terrain_height"))
	CampfireBuilder.apply_rug_season(campfire, _last_sh_tint, _last_lit_tint, 0.85 if _current_season == 3 else 0.0)


func clear_roadside_campfire() -> void:
	if is_instance_valid(roadside_campfire):
		roadside_campfire.queue_free()
	roadside_campfire = null
	_has_campfire_clearing = false
	_restore_cleared_foliage()


func animate_campfires(delta: float) -> void:
	_campfire_anim_t += delta
	if creek_fish != null:
		creek_fish.update_fish(delta, _last_travel_z)
	if distant_vista != null:
		distant_vista.update_vista(delta, _last_travel_z)
	for c in landmark_root.get_children():
		if not is_instance_valid(c):
			continue
		var fp := c.get_node_or_null("FlamePivot") as Node3D
		if fp != null:
			var s := 1.0 + 0.08 * sin(_campfire_anim_t * 9.5) + 0.04 * cos(_campfire_anim_t * 15.0)
			fp.scale = Vector3(1.0 + 0.04 * sin(_campfire_anim_t * 7.0), s, 1.0 + 0.04 * cos(_campfire_anim_t * 8.0))
		var fl := c.get_node_or_null("FireLight") as OmniLight3D
		if fl != null:
			fl.light_energy = 2.6 + 0.38 * sin(_campfire_anim_t * 10.5) + 0.16 * cos(_campfire_anim_t * 17.0)
	# 联动驱动田园风车风翼与溪畔木水车缓慢旋转，自动清理回收的旧分段节点
	for idx in range(_spin_hubs.size() - 1, -1, -1):
		var hub := _spin_hubs[idx]
		if not is_instance_valid(hub):
			_spin_hubs.remove_at(idx)
			continue
		var spd := float(hub.get_meta("spin_speed", 0.45))
		var axis := String(hub.get_meta("spin_axis", "z"))
		if axis == "x":
			hub.rotation.x += spd * delta
		else:
			hub.rotation.z -= spd * delta
	# 分帧重算预留平地内已存在的极少数地形块（每帧最多 1 块，彻底消除单帧卡顿）
	if not _pending_town_chunk_rebuilds.is_empty():
		var c_reb: Node3D = _pending_town_chunk_rebuilds.pop_front() as Node3D
		if c_reb != null and is_instance_valid(c_reb):
			_populate_chunk_geometry(c_reb, float(c_reb.get_meta("z_start")))
	_update_town_npcs(delta)


func _clear_foliage_in_rect(min_x: float, max_x: float, min_z: float, max_z: float) -> void:
	_restore_cleared_foliage()
	_has_active_clearing = true
	_active_clearing_center = Vector2((min_x + max_x) * 0.5, (min_z + max_z) * 0.5)
	_active_clearing_radii = Vector2(maxf(1.0, (max_x - min_x) * 0.5), maxf(1.0, (max_z - min_z) * 0.5))
	for ch in road_chunks:
		if not is_instance_valid(ch):
			continue
		for child in ch.get_children():
			if not (child is Node3D):
				continue
			# 精准清除营火/站点空地范围内的 MultiMesh 麦穗/草丛/野花（绝不让麦子长进茶垫与火堆里！）
			if child is MultiMeshInstance3D:
				var mmi := child as MultiMeshInstance3D
				var mm := mmi.multimesh
				if mm == null:
					continue
				var mm_rx := maxf(2.4, _active_clearing_radii.x * 0.72)
				var mm_rz := maxf(2.4, _active_clearing_radii.y * 0.72)
				for i in range(mm.instance_count):
					var xf := mm.get_instance_transform(i)
					if xf.basis.get_scale().length_squared() < 0.0001:
						continue
					var p := xf.origin
					var dx := (p.x - _active_clearing_center.x) / mm_rx
					var dz := (p.z - _active_clearing_center.y) / mm_rz
					if dx * dx + dz * dz <= 1.0:
						_hidden_clearing_mm.append({"mm": mm, "idx": i, "xform": xf})
						mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(p.x, -100.0, p.z)))
				continue
			if child.visible:
				var nm := String(child.name)
				if child.has_meta("is_terrain") or nm.begins_with("ChunkTerrain") or nm.begins_with("Terrain") or nm.begins_with("Road") or nm.begins_with("Bridge") or nm.contains("water_bank"):
					continue
				var gp := (child as Node3D).global_position
				if gp.x >= min_x and gp.x <= max_x and gp.z >= min_z and gp.z <= max_z:
					(child as Node3D).visible = false
					_hidden_clearing_props.append(child as Node3D)


func _clear_foliage_around_campfire(lx: float, lz: float, radius: float = 5.4) -> void:
	for ch in road_chunks:
		if is_instance_valid(ch):
			_clear_chunk_around_circle(ch, lx, lz, radius)


func _clear_chunk_around_circle(ch: Node3D, cx: float, cz: float, radius: float) -> void:
	var r2: float = radius * radius
	var stack: Array[Node] = []
	for c in ch.get_children():
		stack.append(c)
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not (cur is Node3D):
			continue
		var n3 := cur as Node3D
		var nm: String = String(n3.name)
		if n3.has_meta("is_terrain") or nm.begins_with("ChunkTerrain") or nm.begins_with("Terrain") or nm.begins_with("Road") or nm.begins_with("Bridge") or nm.contains("water_bank"):
			continue
		if n3 is MultiMeshInstance3D:
			var mmi := n3 as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			if mm != null:
				for i in range(mm.instance_count):
					var xf: Transform3D = mm.get_instance_transform(i)
					if xf.basis.get_scale().length_squared() < 0.0001:
						continue
					var wp: Vector3 = mmi.to_global(xf.origin)
					var dx: float = wp.x - cx
					var dz: float = wp.z - cz
					if dx * dx + dz * dz <= r2:
						_hidden_clearing_mm.append({"mm": mm, "idx": i, "xform": xf})
						mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(xf.origin.x, -100.0, xf.origin.z)))
			continue
		if n3.visible:
			var gp: Vector3 = n3.global_position
			var pdx: float = gp.x - cx
			var pdz: float = gp.z - cz
			if pdx * pdx + pdz * pdz <= r2:
				n3.visible = false
				_hidden_clearing_props.append(n3)
				continue
		for sub in n3.get_children():
			stack.append(sub)


func _restore_cleared_foliage() -> void:
	_has_active_clearing = false
	for n in _hidden_clearing_props:
		if is_instance_valid(n):
			n.visible = true
	_hidden_clearing_props.clear()
	for entry in _hidden_clearing_mm:
		var mm := entry.get("mm") as MultiMesh
		if mm != null:
			var idx := int(entry.get("idx", -1))
			if idx >= 0 and idx < mm.instance_count:
				mm.set_instance_transform(idx, entry.get("xform") as Transform3D)
	_hidden_clearing_mm.clear()


func spawn_candidate_rig(candidate: NpcModel, travel_z: float) -> void:
	clear_candidate_rig()
	if candidate == null:
		return
	var lz := travel_z - 5.8
	var lx := get_road_x(lz) + 3.2
	candidate_rig = CharacterRigView.new()
	candidate_rig.build_from_appearance(registry, candidate.appearance, candidate.age, true, 1)
	candidate_rig.position = Vector3(lx - 1.35, get_terrain_height(lx - 1.35, lz + 0.85), lz + 0.85)
	candidate_rig.rotation.y = PI * 0.25
	candidate_rig.animate_walk_locked(false, 0.0)
	landmark_root.add_child(candidate_rig)


func clear_candidate_rig() -> void:
	if is_instance_valid(candidate_rig):
		candidate_rig.queue_free()
	candidate_rig = null


func clear_landmark(force_clear_town: bool = false) -> void:
	clear_candidate_rig()
	if force_clear_town:
		_town_npcs.clear()
		_pending_town_npc_jobs.clear()
		_pending_town_chunk_rebuilds.clear()
		_preloaded_town_node = null
		_preloaded_town_age = -1
		_town_clearing_reserved_age = -1
		_has_town_clearing = false
		_restore_cleared_foliage()
		if _has_campfire_clearing:
			_clear_foliage_around_campfire(_campfire_clearing_center.x, _campfire_clearing_center.y, 5.4)
	for c in landmark_root.get_children().duplicate():
		if c == roadside_campfire:
			continue
		if not force_clear_town and c == _preloaded_town_node:
			continue
		c.queue_free()


func _create_random_town_npc(rng: RandomNumberGenerator, show_bag: bool) -> CharacterRigView:
	var gender: int = rng.randi_range(0, 1)
	var body_type: int = rng.randi_range(0, 2) if gender == 0 else rng.randi_range(3, 5)
	var age: int = rng.randi_range(16, 62)
	var app: Dictionary = {
		"body_type": body_type,
		"gender": gender,
		"face_id": rng.randi_range(0, 19),
		"hair_id": rng.randi_range(0, 9),
		"outfit_id": rng.randi_range(0, 19),
	}
	var rig := CharacterRigView.new()
	rig.build_from_appearance(registry, app, age, show_bag)
	return rig


func _spawn_town_npcs(town_root: Node3D) -> void:
	## 将 10 位随机镇民写入分帧生成队列（每帧实例化 1 位，10 帧无感铺完，彻底告别单帧掉帧！）
	_town_npcs.clear()
	_pending_town_npc_jobs.clear()
	if town_root == null or not is_instance_valid(town_root):
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var npcs_root := Node3D.new()
	npcs_root.name = "TownNPCs"
	town_root.add_child(npcs_root)

	var slots_v: Variant = town_root.get_meta("town_npc_slots", [])
	var waypoints_v: Variant = town_root.get_meta("town_walk_waypoints", [])
	var waypoints: Array[Vector3] = []
	if waypoints_v is Array:
		for wp_v in (waypoints_v as Array):
			if wp_v is Vector3:
				waypoints.append(wp_v as Vector3)

	# 1. 入队静止/社交镇民（摊主与闲聊对）
	if slots_v is Array:
		for slot_v in (slots_v as Array):
			if not (slot_v is Dictionary):
				continue
			var slot: Dictionary = slot_v as Dictionary
			var role: String = String(slot.get("role", "chat"))
			var pos: Vector3 = slot.get("pos", Vector3.ZERO) as Vector3
			var yaw: float = float(slot.get("yaw", 0.0))
			_pending_town_npc_jobs.append({
				"parent": npcs_root,
				"role": role,
				"pos": pos,
				"yaw": yaw,
				"show_bag": (role == "chat" and rng.randf() < 0.25),
				"phase": rng.randf_range(0.0, TAU),
				"action_timer": rng.randf_range(0.8, 4.5),
				"waypoints": waypoints,
				"wp_idx": 0,
				"wp_dir": 1,
				"pause_timer": 0.0,
				"walk_speed": 0.0,
			})

	# 2. 入队 3 位广场漫步路人
	if waypoints.size() >= 3:
		var walker_starts: Array[int] = [0, 3, 5]
		for wi in range(walker_starts.size()):
			var start_idx: int = (walker_starts[wi] + rng.randi_range(0, 1)) % waypoints.size()
			var wp_dir: int = 1 if (wi % 2 == 0) else -1
			var next_idx: int = (start_idx + wp_dir + waypoints.size()) % waypoints.size()
			var start_pos: Vector3 = waypoints[start_idx]
			var next_pos: Vector3 = waypoints[next_idx]
			var init_dir: Vector3 = next_pos - start_pos
			init_dir.y = 0.0
			var init_yaw: float = atan2(-init_dir.x, -init_dir.z) if init_dir.length_squared() > 0.001 else 0.0
			_pending_town_npc_jobs.append({
				"parent": npcs_root,
				"role": "stroll",
				"pos": start_pos,
				"yaw": init_yaw,
				"show_bag": (wi == 0),
				"phase": rng.randf_range(0.0, TAU),
				"action_timer": rng.randf_range(2.5, 6.0),
				"waypoints": waypoints,
				"wp_idx": next_idx,
				"wp_dir": wp_dir,
				"pause_timer": rng.randf_range(0.0, 1.5),
				"walk_speed": rng.randf_range(1.15, 1.55),
			})


func _step_pending_town_npc_spawn() -> void:
	if _pending_town_npc_jobs.is_empty():
		return
	var job: Dictionary = _pending_town_npc_jobs.pop_front() as Dictionary
	var parent_v: Variant = job.get("parent", null)
	if not (parent_v is Node3D) or not is_instance_valid(parent_v):
		_pending_town_npc_jobs.clear()
		return
	var npcs_root: Node3D = parent_v as Node3D
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var role: String = String(job.get("role", "chat"))
	var rig: CharacterRigView = _create_random_town_npc(rng, bool(job.get("show_bag", false)))
	var yaw: float = float(job.get("yaw", 0.0))
	var phase: float = float(job.get("phase", 0.0))
	var walk_speed: float = float(job.get("walk_speed", 0.0))
	rig.position = job.get("pos", Vector3.ZERO) as Vector3
	rig.rotation.y = yaw
	rig.animate_walk_locked(role == "stroll", walk_speed, phase)
	npcs_root.add_child(rig)
	_town_npcs.append({
		"rig": rig,
		"role": role,
		"base_yaw": yaw,
		"phase": phase,
		"action_timer": float(job.get("action_timer", 2.0)),
		"waypoints": job.get("waypoints", []),
		"wp_idx": int(job.get("wp_idx", 0)),
		"wp_dir": int(job.get("wp_dir", 1)),
		"pause_timer": float(job.get("pause_timer", 0.0)),
		"walk_speed": walk_speed,
	})


func _update_town_npcs(delta: float) -> void:
	_step_pending_town_npc_spawn()
	if _town_npcs.is_empty():
		return
	for idx in range(_town_npcs.size() - 1, -1, -1):
		var info: Dictionary = _town_npcs[idx]
		var rig_v: Variant = info.get("rig", null)
		if not (rig_v is CharacterRigView) or not is_instance_valid(rig_v):
			_town_npcs.remove_at(idx)
			continue
		var rig: CharacterRigView = rig_v as CharacterRigView
		var role: String = String(info.get("role", "chat"))
		var phase: float = float(info.get("phase", 0.0))
		var action_timer: float = float(info.get("action_timer", 3.0)) - delta

		if role == "stroll":
			var pause_timer: float = float(info.get("pause_timer", 0.0))
			var waypoints_v: Variant = info.get("waypoints", [])
			var wp_list: Array = waypoints_v as Array if waypoints_v is Array else []
			if wp_list.is_empty():
				rig.animate_walk_locked(false, 0.0, phase)
				continue
			if pause_timer > 0.0:
				info["pause_timer"] = pause_timer - delta
				rig.animate_walk_locked(false, 0.0, phase)
			else:
				var wp_idx: int = int(info.get("wp_idx", 0)) % wp_list.size()
				var target_pos: Vector3 = wp_list[wp_idx] as Vector3
				var to_target: Vector3 = target_pos - rig.position
				to_target.y = 0.0
				var dist: float = to_target.length()
				var walk_speed: float = float(info.get("walk_speed", 1.3))
				if dist < 0.35:
					var wp_dir: int = int(info.get("wp_dir", 1))
					info["wp_idx"] = (wp_idx + wp_dir + wp_list.size()) % wp_list.size()
					info["pause_timer"] = 1.4 + fmod(absf(sin(_campfire_anim_t * 3.1 + phase)), 1.0) * 2.6
					rig.animate_walk_locked(false, 0.0, phase)
					if action_timer <= 0.0:
						rig.play_one_shot("Wave_Greet", 0.25, 0.65, 1.0)
						var roll_stroll: float = fmod(absf(sin(_campfire_anim_t * 2.7 + phase * 3.1)), 1.0)
						# 约 42% 概率顺带冒小表情，避免 10 位镇民同时刷屏
						if roll_stroll < 0.34:
							var stroll_goods: Array[String] = ["good_music", "good_sun", "good_flower", "good_happy", "good_wheat"]
							var sg_idx: int = int(floor(roll_stroll / 0.34 * float(stroll_goods.size()))) % stroll_goods.size()
							rig.show_good_emote(stroll_goods[sg_idx], 2.3)
						elif roll_stroll < 0.42:
							rig.show_bad_emote("bad_sigh" if roll_stroll < 0.38 else "bad_sweat", 2.2)
						action_timer = 7.5 + fmod(absf(cos(phase * 2.3)), 1.0) * 5.5
				else:
					var step_dir: Vector3 = to_target / dist
					var step_len: float = minf(dist, walk_speed * delta)
					rig.position += step_dir * step_len
					var target_yaw: float = atan2(-step_dir.x, -step_dir.z)
					rig.rotation.y = lerp_angle(rig.rotation.y, target_yaw, clampf(delta * 5.0, 0.0, 1.0))
					rig.animate_walk_locked(true, walk_speed, phase)
			info["action_timer"] = action_timer
		else:
			var base_yaw: float = float(info.get("base_yaw", 0.0))
			rig.rotation.y = base_yaw + sin(_campfire_anim_t * 0.75 + phase) * 0.14
			rig.animate_walk_locked(false, 0.0, phase)
			if action_timer <= 0.0:
				var clip: String = "Wave_Greet" if (role == "vendor" and sin(_campfire_anim_t + phase) > 0.2) else "Chat_Talk"
				rig.play_one_shot(clip, 0.28, 0.6, 0.95)
				var roll_npc: float = fmod(absf(sin(_campfire_anim_t * 2.1 + phase * 4.3)), 1.0)
				# 仅约 40% 的动作伴随表情气泡，全镇同屏同时维持 1~2 个气泡最自然
				if roll_npc < 0.40:
					var sub: float = roll_npc / 0.40
					if role == "vendor":
						if sub < 0.24:
							rig.show_good_emote("good_wheat", 2.3)
						elif sub < 0.48:
							rig.show_good_emote("good_sparkle", 2.3)
						elif sub < 0.68:
							rig.show_good_emote("good_clap", 2.3)
						elif sub < 0.84:
							rig.show_good_emote("good_tea", 2.3)
						else:
							rig.show_bad_emote("bad_sweat" if sub < 0.92 else "bad_sigh", 2.2)
					else:
						if sub < 0.16:
							rig.show_good_emote("good_happy", 2.4)
						elif sub < 0.30:
							rig.show_good_emote("good_heart", 2.4)
						elif sub < 0.44:
							rig.show_good_emote("good_music", 2.3)
						elif sub < 0.56:
							rig.show_good_emote("good_flower", 2.3)
						elif sub < 0.68:
							rig.show_good_emote("good_tea", 2.3)
						elif sub < 0.76:
							rig.show_bad_emote("bad_question", 2.3)
						elif sub < 0.84:
							rig.show_bad_emote("bad_shock", 2.3)
						elif sub < 0.92:
							rig.show_bad_emote("bad_sigh", 2.3)
						else:
							rig.show_bad_emote("bad_cloud" if sub < 0.96 else "bad_angry", 2.3)
				action_timer = 6.5 + fmod(absf(sin(_campfire_anim_t * 1.7 + phase)), 1.0) * 6.0
			info["action_timer"] = action_timer
