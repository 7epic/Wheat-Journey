class_name DistantVistaDirector
extends Node3D
## 《麦穗与爱情》V6 “近明远朦”真实地质四层水粉山川与海湾全景导演
## 彻底告别假三角雪帽、黑紫橡皮泥山包与硬边贴纸：
##   Tier 1 近景田园林丘 (85..115m, haze=0.04, clarity=1.0)：清晰油画笔触、暖橄榄草坡、翠绿松林与阳光岩石，与近景无缝融为一体！
##   Tier 2 中景侵蚀山脉 (145..185m, haze=0.28, clarity=0.62)：真实地质锯齿脊线与分支溪谷，清朗青黛松林过渡到阳光层岩，山脚浮轻雾。
##   Tier 3 远景蓝紫山链 (210..250m, haze=0.58, clarity=0.22)：真实瑞利大气散射抬亮暗部，呈现清透柔和的矢车菊蓝淡紫远山层。
##   Tier 4 极远水彩雪峰 (272..320m, haze=0.76, clarity=0.08)：宽阔锯齿阿尔卑斯天际线，积雪沿真实肩台与冲刷冰槽自然攀附，空灵融于晴空！
##   + 蔚蓝海湾与绿金海岛（草原/丘陵/麦田开阔谷口波光粼粼展开，冬日平顺结冰）

const FOOTHILL_PATH := "res://assets/3d/env/env_vista_foothills_01.glb"
const MIDRANGE_PATH := "res://assets/3d/env/env_vista_midrange_01.glb"
const ALPINE_PATH   := "res://assets/3d/env/env_vista_alpine_01.glb"
const MOUNTAIN_SHADER_PATH := "res://assets/shaders/stylized_mountain_layer.gdshader"
const SEA_SHADER_PATH      := "res://assets/shaders/stylized_distant_lake.gdshader"

var _registry: AssetRegistry
var _mtn_shader: Shader
var _layer_mats: Array[Dictionary] = [] # {mat, tier (1..4)}
var _tier_entries: Array[Dictionary] = [] # {node, base_pos, sea_sink, parallax_x}

var _tier1_root: Node3D
var _tier2_root: Node3D
var _tier3_root: Node3D
var _tier4_root: Node3D
var _sea_group: Node3D
var _sea_mat: ShaderMaterial

var _is_winter: bool = false
var _twilight_t: float = 0.0
var _last_travel_z: float = 0.0


func setup(registry: AssetRegistry) -> void:
	_registry = registry
	_mtn_shader = load(MOUNTAIN_SHADER_PATH) as Shader
	_layer_mats.clear()
	_tier_entries.clear()

	_tier1_root = Node3D.new(); _tier1_root.name = "Tier1Foothills";   add_child(_tier1_root)
	_tier2_root = Node3D.new(); _tier2_root.name = "Tier2MidRange";    add_child(_tier2_root)
	_tier3_root = Node3D.new(); _tier3_root.name = "Tier3FarRange";    add_child(_tier3_root)
	_tier4_root = Node3D.new(); _tier4_root.name = "Tier4AlpinePeaks"; add_child(_tier4_root)

	_build_mountain_tiers()
	_build_coastal_sea_bay()


func _make_tier_mat(
	tier: int,
	haze_factor: float,
	detail_clarity: float,
	mist_top_y: float,
	mist_bot_y: float,
	mist_str: float,
	contrast: float,
	tri_scale: float,
	treeline_h: float,
	alpine_snow_gain: float
) -> ShaderMaterial:
	if _mtn_shader == null:
		return null
	var sm := ShaderMaterial.new()
	sm.shader = _mtn_shader
	if _registry != null:
		if _registry.tex_gouache_detail != null:
			sm.set_shader_parameter("detail_tex", _registry.tex_gouache_detail)
		var imp := _registry.tex_impasto_brush if _registry.tex_impasto_brush != null else _registry.tex_gouache_detail
		if imp != null:
			sm.set_shader_parameter("impasto_tex", imp)
	sm.set_shader_parameter("haze_factor", haze_factor)
	sm.set_shader_parameter("detail_clarity", detail_clarity)
	sm.set_shader_parameter("mist_top_y", mist_top_y)
	sm.set_shader_parameter("mist_bot_y", mist_bot_y)
	sm.set_shader_parameter("valley_mist_strength", mist_str)
	sm.set_shader_parameter("ridge_contrast", contrast)
	sm.set_shader_parameter("triplanar_scale", tri_scale)
	sm.set_shader_parameter("treeline_h", treeline_h)
	sm.set_shader_parameter("alpine_snow_gain", alpine_snow_gain)
	sm.set_shader_parameter("snow_boost", 0.0)
	_layer_mats.append({
		"mat": sm,
		"tier": tier,
	})
	return sm


func _apply_mat_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mat != null:
			mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_apply_mat_recursive(c, mat)


func _spawn_range(parent: Node3D, glb_path: String, mat: Material, base_pos: Vector3, sc: Vector3, yaw: float, sea_sink: float, parallax_x: float) -> Node3D:
	if not ResourceLoader.exists(glb_path):
		return null
	var ps := load(glb_path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	_apply_mat_recursive(inst, mat)
	inst.position = base_pos
	inst.scale = sc
	inst.rotation.y = yaw
	parent.add_child(inst)
	_tier_entries.append({
		"node": inst,
		"base_pos": base_pos,
		"sea_sink": sea_sink,
		"parallax_x": parallax_x,
	})
	return inst


func _build_mountain_tiers() -> void:
	# =========================================================================
	# 黄金“近明远朦”物理空气透视四阶梯：
	#   Tier 1: haze=0.04, clarity=1.00 -> 近山暖绿笔触鲜明、林草岩面历历在目！
	#   Tier 2: haze=0.28, clarity=0.62 -> 中山青黛明朗、沟壑脊线立体、山脚轻雾托起前山
	#   Tier 3: haze=0.58, clarity=0.22 -> 远山清透淡蓝紫朦胧层、暗部抬亮无闷重黑块
	#   Tier 4: haze=0.76, clarity=0.08 -> 极远锯齿雪峰空灵水彩、自然雪脉与晴空温柔相融！
	# =========================================================================
	var mat_t1 := _make_tier_mat(1, 0.02, 1.00, -1.0, -12.0, 0.10, 0.84, 0.056, 1.08, 0.0)
	var mat_t2 := _make_tier_mat(2, 0.24, 0.70,  9.5,  -6.0, 0.38, 0.80, 0.040, 0.78, 0.0)
	var mat_t3 := _make_tier_mat(3, 0.62, 0.18, 22.0,   1.0, 0.62, 0.66, 0.026, 0.48, 0.0)
	var mat_t4 := _make_tier_mat(4, 0.82, 0.05, 32.0,   6.0, 0.72, 0.58, 0.020, 0.30, 1.15)

	# Tier 1：近中景真实田园林丘（紧接前景麦田/草坡，清晰鲜绿油画笔触托起两翼山肩，中央低鞍自然框出蔚蓝海湾！）
	_spawn_range(_tier1_root, FOOTHILL_PATH, mat_t1, Vector3(  8.0,  1.2,  -94.0), Vector3(1.08, 1.24, 1.02),  0.03,  1.8, 12.0)
	_spawn_range(_tier1_root, FOOTHILL_PATH, mat_t1, Vector3(122.0,  0.4,  -22.0), Vector3(1.18, 1.20, 1.06), -1.32,  0.0,  9.0)
	_spawn_range(_tier1_root, FOOTHILL_PATH, mat_t1, Vector3(-122.0, 0.2,   14.0), Vector3(1.18, 1.16, 1.06),  1.38,  3.5,  9.0)
	_spawn_range(_tier1_root, FOOTHILL_PATH, mat_t1, Vector3(  8.0,  0.4,  106.0), Vector3(1.18, 1.18, 1.05),  PI,    0.0, 10.0)

	# Tier 2：中远景侵蚀断层与沟谷山脉（清晰青绿松林+暖阳层岩，高于近山自然错峰展开）
	_spawn_range(_tier2_root, MIDRANGE_PATH, mat_t2, Vector3(-20.0, -2.5, -148.0), Vector3(1.14, 1.00, 1.04),  0.05,  3.5,  8.5)
	_spawn_range(_tier2_root, MIDRANGE_PATH, mat_t2, Vector3(150.0, -2.2, -100.0), Vector3(1.14, 1.02, 1.04), -0.66,  0.0,  8.5)
	_spawn_range(_tier2_root, MIDRANGE_PATH, mat_t2, Vector3(-156.0, -2.6, -88.0), Vector3(1.12, 0.96, 1.02),  0.70,  6.5,  8.5)
	_spawn_range(_tier2_root, MIDRANGE_PATH, mat_t2, Vector3(166.0, -2.4,   48.0), Vector3(1.22, 1.04, 1.08), -1.80,  0.0,  6.5)
	_spawn_range(_tier2_root, MIDRANGE_PATH, mat_t2, Vector3(-166.0, -2.6,  62.0), Vector3(1.22, 1.00, 1.08),  1.86,  4.0,  6.5)
	_spawn_range(_tier2_root, MIDRANGE_PATH, mat_t2, Vector3(-14.0, -2.2,  154.0), Vector3(1.24, 1.04, 1.10),  PI - 0.08, 0.0, 7.5)

	# Tier 3：远景朦胧矢车菊蓝山脉（柔和空气感，自然锯齿山脊高出中脉）
	_spawn_range(_tier3_root, MIDRANGE_PATH, mat_t3, Vector3( 42.0,  2.8, -206.0), Vector3(1.28, 1.24, 1.12), -0.06,  1.5,  5.5)
	_spawn_range(_tier3_root, MIDRANGE_PATH, mat_t3, Vector3(-120.0, 2.2, -184.0), Vector3(1.24, 1.18, 1.10),  0.32,  3.0,  5.5)
	_spawn_range(_tier3_root, MIDRANGE_PATH, mat_t3, Vector3( 24.0,  2.4,  208.0), Vector3(1.30, 1.24, 1.14),  PI + 0.10, 0.0, 5.0)

	# Tier 4：极远空灵水彩锯齿阿尔卑斯雪峰（宽广连绵天际线 + 柔和瑞利空气透视，仿佛远在三十公里晴空彼端！）
	_spawn_range(_tier4_root, ALPINE_PATH, mat_t4, Vector3(-14.0,  1.0, -268.0), Vector3(1.26, 1.12, 1.12),  0.04,  0.0,  3.0)
	_spawn_range(_tier4_root, ALPINE_PATH, mat_t4, Vector3(190.0, -1.5, -202.0), Vector3(1.16, 1.06, 1.08), -0.60,  0.0,  3.0)
	_spawn_range(_tier4_root, ALPINE_PATH, mat_t4, Vector3(-200.0, -1.5, -190.0), Vector3(1.16, 1.04, 1.08),  0.64,  0.0,  3.0)
	_spawn_range(_tier4_root, ALPINE_PATH, mat_t4, Vector3(  8.0,  0.8,  264.0), Vector3(1.26, 1.12, 1.12),  PI,    0.0,  3.0)


func _build_coastal_sea_bay() -> void:
	_sea_group = Node3D.new()
	_sea_group.name = "DistantSeaBay"
	add_child(_sea_group)

	var sh := load(SEA_SHADER_PATH) as Shader
	if sh != null:
		_sea_mat = ShaderMaterial.new()
		_sea_mat.shader = sh
		_sea_mat.set_shader_parameter("freeze_amount", 0.0)
		_sea_mat.set_shader_parameter("visibility_alpha", 1.0)

	var plane := PlaneMesh.new()
	plane.size = Vector2(460.0, 220.0)
	plane.subdivide_width = 12
	plane.subdivide_depth = 12
	var sea_mi := MeshInstance3D.new()
	sea_mi.name = "DistantCobaltSea"
	sea_mi.mesh = plane
	if _sea_mat != null:
		sea_mi.material_override = _sea_mat
	sea_mi.position = Vector3(-18.0, 0.0, -136.0)
	sea_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea_group.add_child(sea_mi)

	# 3 座充满参考图2笔触生机的海湾绿金小岛（近景清晰度，点缀湛蓝海面）
	var mat_isl := _make_tier_mat(1, 0.12, 0.92, 0.0, -9.0, 0.12, 0.80, 0.058, 0.94, 0.0)
	_spawn_range(_sea_group, FOOTHILL_PATH, mat_isl, Vector3(-54.0, -1.4, -124.0), Vector3(0.24, 0.56, 0.34),  0.42, 0.0, 10.0)
	_spawn_range(_sea_group, FOOTHILL_PATH, mat_isl, Vector3( 44.0, -1.6, -142.0), Vector3(0.28, 0.62, 0.38), -0.52, 0.0,  9.0)
	_spawn_range(_sea_group, FOOTHILL_PATH, mat_isl, Vector3(-116.0, -1.6, -160.0), Vector3(0.36, 0.70, 0.42), -0.28, 0.0,  8.0)


func apply_atmosphere(sh_tint: Color, lit_tint: Color, haze_col: Color, sun_dir: Vector3, season_idx: int, twilight_t: float) -> void:
	var s := season_idx % 4
	_is_winter = (s == 3)
	_twilight_t = twilight_t

	# =========================================================================
	# 四季“近明远朦”水粉调色盘：
	#   近山色彩饱满温暖与近景草木浑然一体；中远山逐层递进至明朗清透的天际淡蓝/暮紫空气雾！
	# =========================================================================
	var f_lit_t1 := Color(0.56, 0.80, 0.34)
	var f_dep_t1 := Color(0.22, 0.56, 0.42)
	var med_acc  := Color(0.84, 0.86, 0.36)

	var f_lit_t2 := Color(0.38, 0.64, 0.52)
	var f_dep_t2 := Color(0.24, 0.48, 0.58)
	var f_lit_t3 := Color(0.46, 0.62, 0.80)
	var f_dep_t3 := Color(0.36, 0.52, 0.76)
	var f_lit_t4 := Color(0.52, 0.62, 0.82)
	var f_dep_t4 := Color(0.42, 0.54, 0.78)

	var r_lit    := Color(0.74, 0.70, 0.66)
	var r_sh     := Color(0.42, 0.52, 0.70)
	var sn_lit   := Color(0.98, 0.97, 0.94)
	var sn_sh    := Color(0.68, 0.80, 0.95)

	var sky_haze := Color(0.72, 0.86, 0.97)
	var val_mist := Color(0.84, 0.92, 0.99)
	var mtn_sh   := Color(0.28, 0.50, 0.72)

	match s:
		0: # 春：清新翠绿嫩黄近丘 -> 碧青松黛中山 -> 淡晴蓝远山 -> 淡天蓝空灵雪峰
			f_lit_t1 = Color(0.54, 0.82, 0.38)
			f_dep_t1 = Color(0.22, 0.58, 0.46)
			med_acc  = Color(0.82, 0.90, 0.42)
			f_lit_t2 = Color(0.38, 0.66, 0.56)
			f_dep_t2 = Color(0.26, 0.50, 0.62)
			f_lit_t3 = Color(0.48, 0.66, 0.84)
			f_dep_t3 = Color(0.38, 0.56, 0.80)
			f_lit_t4 = Color(0.54, 0.66, 0.86)
			f_dep_t4 = Color(0.44, 0.58, 0.82)
			r_lit    = Color(0.74, 0.72, 0.72)
			r_sh     = Color(0.44, 0.54, 0.74)
			sky_haze = Color(0.74, 0.88, 0.98)
			val_mist = Color(0.86, 0.94, 1.00)
			mtn_sh   = Color(0.28, 0.52, 0.74)
		1: # 夏：阳光鲜翠绿金近丘(清晰笔触无缝接前景!) -> 饱和翠松青黛中山 -> 空灵淡晴蓝远山 -> 柔雾银蓝水彩雪峰
			f_lit_t1 = Color(0.54, 0.82, 0.28)
			f_dep_t1 = Color(0.18, 0.54, 0.36)
			med_acc  = Color(0.90, 0.88, 0.32)
			f_lit_t2 = Color(0.32, 0.66, 0.48)
			f_dep_t2 = Color(0.20, 0.48, 0.58)
			f_lit_t3 = Color(0.48, 0.68, 0.88)
			f_dep_t3 = Color(0.38, 0.58, 0.84)
			f_lit_t4 = Color(0.58, 0.72, 0.90)
			f_dep_t4 = Color(0.48, 0.64, 0.88)
			r_lit    = Color(0.70, 0.72, 0.78)
			r_sh     = Color(0.42, 0.54, 0.78)
			sky_haze = Color(0.76, 0.88, 0.99)
			val_mist = Color(0.86, 0.94, 1.00)
			mtn_sh   = Color(0.24, 0.48, 0.74)
		2: # 秋：红枫金麦暖阳近丘 -> 赭橙紫青中山 -> 温柔暮紫远山 -> 夕阳金粉空灵雪峰（呼应参考图1暖光山谷！）
			f_lit_t1 = Color(0.88, 0.58, 0.24)
			f_dep_t1 = Color(0.48, 0.36, 0.44)
			med_acc  = Color(0.96, 0.74, 0.30)
			f_lit_t2 = Color(0.70, 0.54, 0.48)
			f_dep_t2 = Color(0.44, 0.42, 0.62)
			f_lit_t3 = Color(0.60, 0.58, 0.78)
			f_dep_t3 = Color(0.48, 0.48, 0.72)
			f_lit_t4 = Color(0.66, 0.60, 0.78)
			f_dep_t4 = Color(0.52, 0.50, 0.74)
			r_lit    = Color(0.84, 0.68, 0.62)
			r_sh     = Color(0.50, 0.48, 0.70)
			sn_lit   = Color(0.99, 0.88, 0.76)
			sn_sh    = Color(0.72, 0.70, 0.88)
			sky_haze = Color(0.86, 0.76, 0.84)
			val_mist = Color(0.94, 0.84, 0.82)
			mtn_sh   = Color(0.42, 0.42, 0.68)
		3: # 冬：苍松配厚雪近丘 -> 蓝青雪岩中山 -> 淡冰蓝远山 -> 清透银蓝空灵雪峰
			f_lit_t1 = Color(0.44, 0.60, 0.66)
			f_dep_t1 = Color(0.26, 0.44, 0.62)
			med_acc  = Color(0.86, 0.90, 0.96)
			f_lit_t2 = Color(0.44, 0.58, 0.74)
			f_dep_t2 = Color(0.32, 0.48, 0.70)
			f_lit_t3 = Color(0.56, 0.68, 0.86)
			f_dep_t3 = Color(0.44, 0.58, 0.80)
			f_lit_t4 = Color(0.62, 0.72, 0.88)
			f_dep_t4 = Color(0.50, 0.62, 0.84)
			r_lit    = Color(0.72, 0.78, 0.88)
			r_sh     = Color(0.46, 0.58, 0.80)
			sn_lit   = Color(0.97, 0.98, 1.00)
			sn_sh    = Color(0.72, 0.82, 0.96)
			sky_haze = Color(0.80, 0.88, 0.97)
			val_mist = Color(0.88, 0.93, 0.99)
			mtn_sh   = Color(0.36, 0.52, 0.78)

	for entry in _layer_mats:
		var sm := entry["mat"] as ShaderMaterial
		var tier := int(entry["tier"])
		if sm == null:
			continue

		var f_lit := f_lit_t1 if tier == 1 else (f_lit_t2 if tier == 2 else (f_lit_t3 if tier == 3 else f_lit_t4))
		var f_dep := f_dep_t1 if tier == 1 else (f_dep_t2 if tier == 2 else (f_dep_t3 if tier == 3 else f_dep_t4))
		sm.set_shader_parameter("forest_lit_col", f_lit)
		sm.set_shader_parameter("forest_deep_col", f_dep)
		sm.set_shader_parameter("meadow_accent_col", med_acc)
		sm.set_shader_parameter("rock_lit_col", r_lit)
		sm.set_shader_parameter("rock_shadow_col", r_sh)
		sm.set_shader_parameter("snow_lit_col", sn_lit)
		sm.set_shader_parameter("snow_shadow_col", sn_sh)
		sm.set_shader_parameter("shadow_tint", mtn_sh.lerp(sh_tint * 0.78, 0.18))
		sm.set_shader_parameter("warm_lit_tint", lit_tint)
		sm.set_shader_parameter("sky_haze_col", sky_haze.lerp(haze_col, 0.25))
		sm.set_shader_parameter("valley_mist_col", val_mist.lerp(haze_col, 0.22))
		sm.set_shader_parameter("twilight_warmth", twilight_t)
		var sn_b := (0.76 if tier == 1 else (0.58 if tier == 2 else (0.45 if tier == 3 else 0.34))) if _is_winter else 0.0
		sm.set_shader_parameter("snow_boost", sn_b)
		if tier == 4:
			sm.set_shader_parameter("alpine_snow_gain", 1.24 if _is_winter else 1.05)

	if _sea_mat != null:
		var deep_c := Color(0.06, 0.30, 0.78)
		var teal_c := Color(0.14, 0.62, 0.88)
		var glint_c := Color(1.00, 0.95, 0.76)
		match s:
			0:
				deep_c = Color(0.08, 0.38, 0.80)
				teal_c = Color(0.18, 0.68, 0.88)
			2:
				deep_c = Color(0.12, 0.28, 0.68)
				teal_c = Color(0.24, 0.54, 0.78)
				glint_c = Color(1.00, 0.82, 0.50)
		if twilight_t > 0.01:
			glint_c = glint_c.lerp(Color(1.0, 0.68, 0.34), twilight_t * 0.65)
		_sea_mat.set_shader_parameter("deep_cobalt_col", deep_c)
		_sea_mat.set_shader_parameter("teal_mid_col", teal_c)
		_sea_mat.set_shader_parameter("sky_glint_col", glint_c)
		_sea_mat.set_shader_parameter("horizon_haze_col", haze_col)
		_sea_mat.set_shader_parameter("sun_dir", sun_dir)
		_sea_mat.set_shader_parameter("freeze_amount", 0.90 if _is_winter else 0.0)


func update_vista(_delta: float, travel_z: float) -> void:
	_last_travel_z = travel_z

	var px := RoadStreamer.get_road_x(travel_z)
	var py := RoadStreamer.get_road_y(travel_z)
	var bw := RoadStreamer.get_biome_weights(travel_z)

	position = Vector3(px * 0.30, py * 0.30, travel_z)

	var sea_open_raw := clampf(bw[3] * 1.0 + bw[5] * 0.92 + bw[4] * 0.62 + bw[0] * 0.25, 0.0, 1.0)
	var sea_open_t := smoothstep(0.05, 0.58, sea_open_raw)

	for entry in _tier_entries:
		var rn := entry["node"] as Node3D
		if rn == null:
			continue
		var bp: Vector3 = entry["base_pos"]
		var sink: float = float(entry["sea_sink"]) * sea_open_t
		var par_x: float = sin(travel_z * 0.0072) * float(entry["parallax_x"])
		rn.position = Vector3(bp.x + par_x, bp.y - sink, bp.z)

	if _sea_group != null:
		_sea_group.visible = sea_open_t > 0.02
		var sea_y := lerpf(-16.0, py * 0.58 - 1.5, sea_open_t)
		_sea_group.position.y = sea_y
		if _sea_mat != null:
			_sea_mat.set_shader_parameter("visibility_alpha", sea_open_t)
