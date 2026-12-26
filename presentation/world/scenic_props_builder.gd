class_name ScenicPropsBuilder
extends RefCounted
## 《麦穗之旅》彩铅绘本风 · 沿途田园与旅途景观小品构建器
## 全部使用程序化低模 + 统一手绘着色器（solid_painterly_shader），支持四季天光与后处理彩铅勾线，零额外外部依赖。

const WATERWHEEL_GLB_PATH := "res://assets/3d/env/env_waterwheel_mill_01.glb"
const COTTAGE_GLB_PATH := "res://assets/3d/env/env_cottage_pastoral_01.glb"
const WINDMILL_GLB_PATH := "res://assets/3d/env/env_windmill_pastoral_01.glb"
const BRIDGE_ARCHED_GLB_PATH := "res://assets/3d/env/env_bridge_arched_01.glb"
const WATERFALL_CLIFF_GLB_PATH := "res://assets/3d/env/env_waterfall_cliff_01.glb"
const WATERFALL_BLUFF_GLB_PATH := "res://assets/3d/env/env_waterfall_cliff_02.glb"

var _registry: AssetRegistry
var _glb_vc_mat: ShaderMaterial
var _wood_mat: Material
var _wood_dark_mat: Material
var _stone_mat: Material
var _plaster_mat: Material
var _roof_mat: Material
var _hay_mat: Material
var _sail_mat: Material
var _iron_mat: Material
var _glow_mat: StandardMaterial3D
var _mushroom_cap_mat: Material
var _twine_mat: Material
var _sandstone_mat: Material
var _flag_blue_mat: Material
var _flag_gold_mat: Material
var _moss_mat: Material
var _cliff_rock_mat: ShaderMaterial
var _waterfall_mat: ShaderMaterial
var _plunge_pool_mat: ShaderMaterial
var _season_mats: Array[ShaderMaterial] = []

# 共享四季水粉树叶卡/植被材质（由 RoadStreamer 注入，确保瀑布崖顶松树、阔叶树、红枫与灌木跟全图画风/四季 100% 统一！）
var _tree_fol_mat: Material
var _pine_fol_mat: Material
var _maple_fol_mat: Material
var _bush_fol_mat: Material
var _flower_fol_mat: Material
var _broadleaf_card_mat: Material
var _pine_card_mat: Material
var _maple_card_mat: Material
var _bush_card_mat: Material
var _bark_mat: Material


func setup(registry: AssetRegistry, _bark_wood_mat: Material, _rock_mat: Material) -> void:
	_registry = registry
	_season_mats.clear()
	# Blender 精雕顶点色地标共享材质（use_vertex_color = 1.0 + base_tint = WHITE，与四季天光/冬雪同步）
	if registry != null and registry.solid_painterly_shader != null:
		_glb_vc_mat = ShaderMaterial.new()
		_glb_vc_mat.shader = registry.solid_painterly_shader
		if registry.tex_gouache_detail != null:
			_glb_vc_mat.set_shader_parameter("detail_tex", registry.tex_gouache_detail)
		if registry.tex_gouache_normal != null:
			_glb_vc_mat.set_shader_parameter("normal_tex", registry.tex_gouache_normal)
		_glb_vc_mat.set_shader_parameter("use_vertex_color", 1.0)
		_glb_vc_mat.set_shader_parameter("base_tint", Color.WHITE)
		_glb_vc_mat.set_shader_parameter("triplanar_scale", 0.58)
		_glb_vc_mat.set_shader_parameter("detail_strength", 0.28)
		_glb_vc_mat.set_shader_parameter("normal_depth", 0.18)
		_glb_vc_mat.set_shader_parameter("roughness_val", 0.90)
		_season_mats.append(_glb_vc_mat)
	# 所有程序化 BoxMesh/CylinderMesh 均无顶点色，必须使用 use_vertex_color = 0.0 + 独立固有色 base_tint，
	# 绝不能复用面向 GLB 顶点色模型的 bark_wood_mat / rock_season_mat（否则会渲染为纯白未上色！）
	_wood_mat = _make_painterly_mat(registry, Color(0.56, 0.39, 0.25), 0.92, 0.34, 0.78, true)
	_wood_dark_mat = _make_painterly_mat(registry, Color(0.33, 0.22, 0.14), 0.94, 0.32, 0.85, true)
	_stone_mat = _make_painterly_mat(registry, Color(0.54, 0.52, 0.48), 0.94, 0.36, 0.68, false)
	_plaster_mat = _make_painterly_mat(registry, Color(0.88, 0.81, 0.69), 0.92, 0.28, 0.55, false)
	_roof_mat = _make_painterly_mat(registry, Color(0.72, 0.35, 0.24), 0.90, 0.34, 0.70, false)
	_hay_mat = _make_painterly_mat(registry, Color(0.83, 0.67, 0.30), 0.95, 0.38, 1.15, false)
	_sail_mat = _make_painterly_mat(registry, Color(0.90, 0.84, 0.72), 0.92, 0.26, 0.65, false)
	_iron_mat = _make_painterly_mat(registry, Color(0.24, 0.25, 0.27), 0.78, 0.20, 1.20, false)
	_mushroom_cap_mat = _make_painterly_mat(registry, Color(0.78, 0.28, 0.22), 0.86, 0.22, 1.40, false)
	_twine_mat = _make_painterly_mat(registry, Color(0.40, 0.29, 0.18), 0.95, 0.24, 1.20, false)
	_sandstone_mat = _make_painterly_mat(registry, Color(0.68, 0.49, 0.38), 0.95, 0.38, 0.52, false)
	_flag_blue_mat = _make_painterly_mat(registry, Color(0.20, 0.46, 0.82), 0.88, 0.22, 1.10, false)
	_flag_gold_mat = _make_painterly_mat(registry, Color(0.95, 0.78, 0.28), 0.88, 0.22, 1.10, false)
	_moss_mat = _make_painterly_mat(registry, Color(0.28, 0.40, 0.26), 0.96, 0.34, 0.72, false)

	var cliff_sh := load("res://assets/shaders/stylized_cliff_rock.gdshader") as Shader
	if cliff_sh != null:
		_cliff_rock_mat = ShaderMaterial.new()
		_cliff_rock_mat.shader = cliff_sh
		if registry != null and registry.tex_gouache_detail != null:
			_cliff_rock_mat.set_shader_parameter("detail_tex", registry.tex_gouache_detail)
		if registry != null and registry.tex_impasto_brush != null:
			_cliff_rock_mat.set_shader_parameter("impasto_tex", registry.tex_impasto_brush)
		elif registry != null and registry.tex_gouache_detail != null:
			_cliff_rock_mat.set_shader_parameter("impasto_tex", registry.tex_gouache_detail)
		if registry != null and registry.tex_gouache_normal != null:
			_cliff_rock_mat.set_shader_parameter("normal_tex", registry.tex_gouache_normal)
		_season_mats.append(_cliff_rock_mat)

	var wf_sh := load("res://assets/shaders/stylized_waterfall.gdshader") as Shader
	if wf_sh != null:
		_waterfall_mat = ShaderMaterial.new()
		_waterfall_mat.shader = wf_sh
		_waterfall_mat.set_shader_parameter("flow_speed", 1.65)
		_waterfall_mat.set_shader_parameter("freeze_amount", 0.0)

	var pp_sh := load("res://assets/shaders/stylized_plunge_pool.gdshader") as Shader
	if pp_sh != null:
		_plunge_pool_mat = ShaderMaterial.new()
		_plunge_pool_mat.shader = pp_sh
		_plunge_pool_mat.set_shader_parameter("flow_speed", 1.15)
		_plunge_pool_mat.set_shader_parameter("freeze_amount", 0.0)

	_glow_mat = StandardMaterial3D.new()
	_glow_mat.albedo_color = Color(1.0, 0.90, 0.64)
	_glow_mat.emission_enabled = true
	_glow_mat.emission = Color(1.0, 0.82, 0.44)
	_glow_mat.emission_energy_multiplier = 1.65
	_glow_mat.roughness = 0.65


func apply_season(sh_tint: Color, lit_tint: Color, snow_amt: float) -> void:
	for sm in _season_mats:
		if sm != null:
			sm.set_shader_parameter("shadow_tint", sh_tint)
			sm.set_shader_parameter("warm_lit_tint", lit_tint)
			sm.set_shader_parameter("snow_amount", snow_amt)
	if _waterfall_mat != null:
		_waterfall_mat.set_shader_parameter("freeze_amount", snow_amt * 0.92)
	if _plunge_pool_mat != null:
		_plunge_pool_mat.set_shader_parameter("freeze_amount", snow_amt * 0.92)


func set_foliage_materials(
	tree_fol: Material,
	pine_fol: Material,
	maple_fol: Material,
	bush_fol: Material,
	flower_fol: Material,
	broadleaf_card: Material,
	pine_card: Material,
	maple_card: Material,
	bush_card: Material,
	bark_mat: Material
) -> void:
	_tree_fol_mat = tree_fol
	_pine_fol_mat = pine_fol
	_maple_fol_mat = maple_fol
	_bush_fol_mat = bush_fol
	_flower_fol_mat = flower_fol
	_broadleaf_card_mat = broadleaf_card
	_pine_card_mat = pine_card
	_maple_card_mat = maple_card
	_bush_card_mat = bush_card
	_bark_mat = bark_mat


func apply_terrain_grass_season(grass_sun: Color, grass_shade: Color, grass_crest: Color, rock_col: Color) -> void:
	## 同步瀑布山体草坡/岩肩配色与道路地形完全一致，彻底告别突兀色差！
	if _cliff_rock_mat == null:
		return
	_cliff_rock_mat.set_shader_parameter("grass_sun_col", grass_sun)
	_cliff_rock_mat.set_shader_parameter("grass_shade_col", grass_shade)
	_cliff_rock_mat.set_shader_parameter("grass_crest_col", grass_crest)
	_cliff_rock_mat.set_shader_parameter("rock_sun_col", rock_col.lerp(Color(0.84, 0.78, 0.66), 0.42))
	_cliff_rock_mat.set_shader_parameter("rock_mid_col", rock_col.lerp(Color(0.56, 0.52, 0.46), 0.45))


func apply_water_season(deep_col: Color, shallow_col: Color, freeze_amt: float) -> void:
	if _plunge_pool_mat != null:
		_plunge_pool_mat.set_shader_parameter("deep_slate_col", deep_col)
		_plunge_pool_mat.set_shader_parameter("teal_wash_col", shallow_col)
		_plunge_pool_mat.set_shader_parameter("freeze_amount", freeze_amt)
	if _waterfall_mat != null:
		_waterfall_mat.set_shader_parameter("water_deep_col", deep_col)
		_waterfall_mat.set_shader_parameter("water_mid_col", shallow_col)
		_waterfall_mat.set_shader_parameter("freeze_amount", freeze_amt)


func _make_painterly_mat(registry: AssetRegistry, tint: Color, rough: float, detail_str: float, tri_scale: float, use_wood_tex: bool = false) -> Material:
	if registry != null and registry.solid_painterly_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = registry.solid_painterly_shader
		var dtex: Texture2D = registry.tex_bark_wood if (use_wood_tex and registry.tex_bark_wood != null) else registry.tex_gouache_detail
		if dtex != null:
			sm.set_shader_parameter("detail_tex", dtex)
		if registry.tex_gouache_normal != null:
			sm.set_shader_parameter("normal_tex", registry.tex_gouache_normal)
		sm.set_shader_parameter("use_vertex_color", 0.0)
		sm.set_shader_parameter("base_tint", tint)
		sm.set_shader_parameter("triplanar_scale", tri_scale)
		sm.set_shader_parameter("detail_strength", detail_str)
		sm.set_shader_parameter("normal_depth", 0.22 if use_wood_tex else 0.18)
		sm.set_shader_parameter("roughness_val", rough)
		_season_mats.append(sm)
		return sm
	return registry.make_flat_mat(tint, rough)


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, cast_sh: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	if not cast_sh:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, segs: int = 10, cast_sh: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	if not cast_sh:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func build_wooden_fence(sections: int, rng: RandomNumberGenerator) -> Node3D:
	## 田园原木栅栏（沿开阔草甸/麦田边缘铺设，略带自然手工歪斜）
	var root := Node3D.new()
	root.name = "ScenicWoodenFence"
	var span := 2.15
	var total_len := float(sections) * span
	var start_z := -total_len * 0.5
	for i in range(sections + 1):
		var pz := start_z + float(i) * span
		var tilt_x := rng.randf_range(-0.055, 0.055)
		var tilt_z := rng.randf_range(-0.045, 0.045)
		var post_h := rng.randf_range(0.92, 1.08)
		_add_cyl(root, 0.055, 0.072, post_h, Vector3(0.0, post_h * 0.5 - 0.06, pz), _wood_mat, Vector3(tilt_x, 0.0, tilt_z), 7, false)
		if i < sections:
			var mid_z := pz + span * 0.5
			_add_box(root, Vector3(0.065, 0.085, span + 0.10), Vector3(0.03, 0.72 + rng.randf_range(-0.03, 0.03), mid_z), _wood_mat, Vector3(rng.randf_range(-0.02, 0.02), 0.0, 0.0), false)
			_add_box(root, Vector3(0.060, 0.080, span + 0.10), Vector3(0.03, 0.38 + rng.randf_range(-0.03, 0.03), mid_z), _wood_mat, Vector3(rng.randf_range(-0.02, 0.02), 0.0, 0.0), false)
	return root


func build_hay_bale_cluster(rng: RandomNumberGenerator) -> Node3D:
	## 阳光麦田草垛组（卷状干草捆 + 麻绳箍 + 散落木箱/车轮）
	var root := Node3D.new()
	root.name = "ScenicHayBales"
	var specs: Array = [
		[Vector3(0.0, 0.56, 0.0), 0.58, 1.18, rng.randf_range(0.0, TAU)],
		[Vector3(1.18, 0.54, 0.42), 0.55, 1.12, rng.randf_range(0.0, TAU)],
		[Vector3(0.56, 1.48, 0.18), 0.52, 1.08, rng.randf_range(0.0, TAU)],
	]
	var count := 3 if rng.randf() < 0.65 else 2
	for i in range(count):
		var sp: Array = specs[i]
		var pos: Vector3 = sp[0]
		var r: float = float(sp[1])
		var l: float = float(sp[2])
		var yaw: float = float(sp[3])
		var bale := Node3D.new()
		bale.position = pos
		bale.rotation.y = yaw
		_add_cyl(bale, r, r, l, Vector3.ZERO, _hay_mat, Vector3(0.0, 0.0, PI * 0.5), 12, true)
		_add_cyl(bale, r + 0.015, r + 0.015, 0.055, Vector3(-l * 0.28, 0.0, 0.0), _twine_mat, Vector3(0.0, 0.0, PI * 0.5), 12, false)
		_add_cyl(bale, r + 0.015, r + 0.015, 0.055, Vector3(l * 0.28, 0.0, 0.0), _twine_mat, Vector3(0.0, 0.0, PI * 0.5), 12, false)
		root.add_child(bale)
	# 旁侧小木箱点缀
	_add_box(root, Vector3(0.56, 0.44, 0.42), Vector3(-0.92, 0.20, 0.55), _wood_mat, Vector3(0.0, 0.35, 0.0), false)
	return root


func _apply_glb_landmark_mats(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.name.to_lower().contains("glow") or mi.name.to_lower().contains("window"):
			mi.material_override = _glow_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif _glb_vc_mat != null:
			mi.material_override = _glb_vc_mat
	for c in node.get_children():
		_apply_glb_landmark_mats(c)


func _find_node_by_name(node: Node, target_name: String) -> Node:
	if node.name == target_name:
		return node
	for c in node.get_children():
		var found := _find_node_by_name(c, target_name)
		if found != null:
			return found
	return null


func build_windmill(rng: RandomNumberGenerator) -> Node3D:
	## 开阔山坡上的田园风车（优先加载 Blender 精雕木格帆布风车 GLB，缺资产自动降级程序版）
	var root := Node3D.new()
	root.name = "ScenicWindmill"
	if _registry != null and ResourceLoader.exists(WINDMILL_GLB_PATH):
		var packed := load(WINDMILL_GLB_PATH) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			_apply_glb_landmark_mats(inst)
			var hub := _find_node_by_name(inst, "SpinHub") as Node3D
			if hub != null:
				hub.set_meta("spin_axis", "z")
				hub.set_meta("spin_speed", rng.randf_range(0.32, 0.48))
			root.add_child(inst)
			return root
	# 降级程序版：底座石台 + 深木腰线 + 暖灰泥塔身 + 红瓦圆锥顶
	_add_cyl(root, 2.05, 2.38, 1.5, Vector3(0.0, 0.65, 0.0), _stone_mat, Vector3.ZERO, 12, true)
	_add_cyl(root, 2.12, 2.12, 0.18, Vector3(0.0, 1.42, 0.0), _wood_dark_mat, Vector3.ZERO, 12, false)
	_add_cyl(root, 1.38, 2.02, 5.8, Vector3(0.0, 4.2, 0.0), _plaster_mat, Vector3.ZERO, 12, true)
	_add_cyl(root, 1.48, 1.48, 0.20, Vector3(0.0, 7.02, 0.0), _wood_dark_mat, Vector3.ZERO, 12, false)
	_add_cyl(root, 0.14, 1.72, 2.4, Vector3(0.0, 8.2, 0.0), _roof_mat, Vector3.ZERO, 12, true)
	# 木门与暖光小窗（贴合锥形塔身外表面，避免半埋穿模）
	_add_box(root, Vector3(0.95, 1.65, 0.36), Vector3(0.0, 0.85, 2.08), _wood_dark_mat, Vector3.ZERO, false)
	_add_box(root, Vector3(0.56, 0.66, 0.24), Vector3(0.0, 4.4, 1.80), _glow_mat, Vector3.ZERO, false)
	_add_box(root, Vector3(0.72, 0.82, 0.22), Vector3(0.0, 4.4, 1.75), _wood_dark_mat, Vector3.ZERO, false)

	# 旋转风翼轮毂
	var hub := Node3D.new()
	hub.name = "SpinHub"
	hub.position = Vector3(0.0, 6.75, 1.68)
	hub.set_meta("spin_axis", "z")
	hub.set_meta("spin_speed", rng.randf_range(0.32, 0.48))
	root.add_child(hub)

	_add_cyl(hub, 0.24, 0.28, 0.95, Vector3(0.0, 0.0, -0.25), _wood_dark_mat, Vector3(PI * 0.5, 0.0, 0.0), 8, false)
	for i in range(4):
		var arm := Node3D.new()
		arm.rotation.z = float(i) * (PI * 0.5)
		_add_box(arm, Vector3(0.14, 4.35, 0.12), Vector3(0.0, 2.2, 0.0), _wood_dark_mat, Vector3.ZERO, true)
		_add_box(arm, Vector3(0.92, 3.35, 0.05), Vector3(0.46, 2.55, 0.06), _sail_mat, Vector3(0.0, 0.16, 0.0), false)
		hub.add_child(arm)
	return root


func build_country_cottage(rng: RandomNumberGenerator) -> Node3D:
	## 温暖田园农舍小屋（优先加载 Blender 精雕闭合山墙+钴蓝百叶窗+花箱 GLB，缺资产自动降级程序版）
	var root := Node3D.new()
	root.name = "ScenicCottage"
	if _registry != null and ResourceLoader.exists(COTTAGE_GLB_PATH):
		var packed := load(COTTAGE_GLB_PATH) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			_apply_glb_landmark_mats(inst)
			var sc := rng.randf_range(0.94, 1.08)
			inst.scale = Vector3(sc, sc, sc)
			root.add_child(inst)
			return root
	var w := rng.randf_range(4.2, 5.2)
	var d := rng.randf_range(3.4, 4.0)
	var h := 2.45
	# 石地基 + 主体墙面
	_add_box(root, Vector3(w + 0.3, 0.65, d + 0.3), Vector3(0.0, 0.22, 0.0), _stone_mat, Vector3.ZERO, true)
	_add_box(root, Vector3(w, h, d), Vector3(0.0, 0.50 + h * 0.5, 0.0), _plaster_mat, Vector3.ZERO, true)
	# 双坡屋顶（两块倾斜屋面 + 脊梁）
	var roof_len := d * 0.68
	var roof_pitch := 0.58
	_add_box(root, Vector3(w + 0.65, 0.22, roof_len), Vector3(0.0, h + 1.05, d * 0.27), _roof_mat, Vector3(roof_pitch, 0.0, 0.0), true)
	_add_box(root, Vector3(w + 0.65, 0.22, roof_len), Vector3(0.0, h + 1.05, -d * 0.27), _roof_mat, Vector3(-roof_pitch, 0.0, 0.0), true)
	_add_box(root, Vector3(w + 0.72, 0.24, 0.28), Vector3(0.0, h + 1.62, 0.0), _wood_dark_mat, Vector3.ZERO, false)
	# 烟囱
	_add_box(root, Vector3(0.62, 1.85, 0.62), Vector3(w * 0.28, h + 1.55, -d * 0.16), _stone_mat, Vector3.ZERO, true)
	# 木门 + 暖光窗户
	_add_box(root, Vector3(0.88, 1.55, 0.18), Vector3(-w * 0.18, 1.28, d * 0.5 + 0.04), _wood_dark_mat, Vector3.ZERO, false)
	_add_box(root, Vector3(0.76, 0.72, 0.14), Vector3(w * 0.22, 1.62, d * 0.5 + 0.05), _glow_mat, Vector3.ZERO, false)
	_add_box(root, Vector3(0.88, 0.84, 0.10), Vector3(w * 0.22, 1.62, d * 0.5 + 0.02), _wood_dark_mat, Vector3.ZERO, false)
	_add_box(root, Vector3(0.14, 0.72, 0.76), Vector3(-w * 0.5 - 0.05, 1.62, 0.0), _glow_mat, Vector3.ZERO, false)
	return root


func build_wayside_shrine(rng: RandomNumberGenerator) -> Node3D:
	## 林间路边石灯笼/旅人小龛（青苔石座 + 木檐 + 暖光纸灯 + 祈愿叠石）
	var root := Node3D.new()
	root.name = "ScenicWaysideShrine"
	_add_box(root, Vector3(0.92, 0.26, 0.92), Vector3(0.0, 0.10, 0.0), _stone_mat, Vector3.ZERO, false)
	_add_cyl(root, 0.17, 0.24, 1.05, Vector3(0.0, 0.72, 0.0), _stone_mat, Vector3.ZERO, 6, true)
	_add_box(root, Vector3(0.66, 0.14, 0.66), Vector3(0.0, 1.30, 0.0), _stone_mat, Vector3.ZERO, false)
	# 暖光灯芯 + 四角木柱 + 小飞檐顶
	_add_box(root, Vector3(0.34, 0.42, 0.34), Vector3(0.0, 1.58, 0.0), _glow_mat, Vector3.ZERO, false)
	for sx in [-0.22, 0.22]:
		for sz in [-0.22, 0.22]:
			_add_box(root, Vector3(0.06, 0.48, 0.06), Vector3(sx, 1.58, sz), _wood_dark_mat, Vector3.ZERO, false)
	_add_cyl(root, 0.08, 0.64, 0.38, Vector3(0.0, 2.00, 0.0), _roof_mat, Vector3(0.0, PI * 0.25, 0.0), 4, true)
	# 旁侧旅人祈愿叠石（Cairn）
	var cx := rng.randf_range(0.68, 0.92)
	_add_cyl(root, 0.18, 0.22, 0.14, Vector3(cx, 0.07, 0.25), _stone_mat, Vector3.ZERO, 7, false)
	_add_cyl(root, 0.13, 0.16, 0.11, Vector3(cx + 0.02, 0.19, 0.24), _stone_mat, Vector3.ZERO, 7, false)
	_add_cyl(root, 0.08, 0.11, 0.09, Vector3(cx, 0.29, 0.26), _stone_mat, Vector3.ZERO, 7, false)
	return root


func build_stone_arch_ruin(rng: RandomNumberGenerator) -> Node3D:
	## 古旧苔石矮墙与残柱门坊（为林间弯道增加历史故事感）
	var root := Node3D.new()
	root.name = "ScenicStoneRuin"
	var h_l := rng.randf_range(2.3, 2.9)
	var h_r := rng.randf_range(2.0, 2.6)
	_add_box(root, Vector3(0.64, h_l, 0.64), Vector3(-1.35, h_l * 0.5 - 0.12, 0.0), _stone_mat, Vector3(0.02, 0.0, -0.03), true)
	_add_box(root, Vector3(0.62, h_r, 0.62), Vector3(1.35, h_r * 0.5 - 0.12, 0.0), _stone_mat, Vector3(-0.02, 0.0, 0.04), true)
	_add_box(root, Vector3(3.45, 0.44, 0.72), Vector3(0.0, minf(h_l, h_r) - 0.05, 0.0), _stone_mat, Vector3(0.0, 0.0, 0.02), true)
	# 侧翼矮石墙
	_add_box(root, Vector3(1.65, 0.88, 0.48), Vector3(-2.45, 0.36, 0.14), _stone_mat, Vector3(0.0, 0.22, 0.0), false)
	_add_box(root, Vector3(1.25, 0.68, 0.45), Vector3(2.25, 0.28, -0.18), _stone_mat, Vector3(0.0, -0.26, 0.0), false)
	return root


func build_trail_rest_bench(rng: RandomNumberGenerator) -> Node3D:
	## 观景路边木长椅与小灯柱（带实体靠背立柱与下横撑，绝不悬空）
	var root := Node3D.new()
	root.name = "ScenicTrailBench"
	# 椅面（双拼暖木板）与靠背双板
	_add_box(root, Vector3(1.65, 0.09, 0.21), Vector3(0.0, 0.48, 0.11), _wood_mat, Vector3.ZERO, true)
	_add_box(root, Vector3(1.65, 0.09, 0.21), Vector3(0.0, 0.48, -0.12), _wood_mat, Vector3.ZERO, true)
	_add_box(root, Vector3(1.65, 0.12, 0.07), Vector3(0.0, 0.88, -0.24), _wood_mat, Vector3(-0.18, 0.0, 0.0), false)
	_add_box(root, Vector3(1.65, 0.10, 0.07), Vector3(0.0, 0.72, -0.21), _wood_mat, Vector3(-0.18, 0.0, 0.0), false)
	# 椅腿、底部横撑与斜撑靠背立柱（与椅背实体咬合）
	_add_box(root, Vector3(0.11, 0.50, 0.44), Vector3(-0.62, 0.24, 0.0), _wood_dark_mat, Vector3.ZERO, false)
	_add_box(root, Vector3(0.11, 0.50, 0.44), Vector3(0.62, 0.24, 0.0), _wood_dark_mat, Vector3.ZERO, false)
	_add_box(root, Vector3(1.26, 0.07, 0.08), Vector3(0.0, 0.28, 0.0), _wood_dark_mat, Vector3.ZERO, false)
	_add_box(root, Vector3(0.08, 0.52, 0.08), Vector3(-0.62, 0.70, -0.21), _wood_dark_mat, Vector3(-0.18, 0.0, 0.0), false)
	_add_box(root, Vector3(0.08, 0.52, 0.08), Vector3(0.62, 0.70, -0.21), _wood_dark_mat, Vector3(-0.18, 0.0, 0.0), false)
	# 旁侧纤细木灯柱 + 铁艺灯帽底座
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	_add_cyl(root, 0.055, 0.075, 2.35, Vector3(side * 1.15, 1.12, -0.15), _wood_dark_mat, Vector3.ZERO, 8, true)
	_add_box(root, Vector3(0.55, 0.07, 0.07), Vector3(side * 0.92, 2.18, -0.15), _wood_dark_mat, Vector3.ZERO, false)
	_add_box(root, Vector3(0.24, 0.05, 0.24), Vector3(side * 0.72, 2.11, -0.15), _iron_mat, Vector3.ZERO, false)
	_add_box(root, Vector3(0.18, 0.24, 0.18), Vector3(side * 0.72, 1.98, -0.15), _glow_mat, Vector3.ZERO, false)
	_add_box(root, Vector3(0.22, 0.04, 0.22), Vector3(side * 0.72, 1.85, -0.15), _iron_mat, Vector3.ZERO, false)
	return root


func build_creek_waterwheel(rng: RandomNumberGenerator) -> Node3D:
	## 溪畔木水车与小栈桥（优先加载 Blender 精雕双轮辋12水斗+苔石墩+栈桥陶罐木桶 GLB，缺资产自动降级程序版）
	var root := Node3D.new()
	root.name = "ScenicCreekWaterwheel"
	if _registry != null and ResourceLoader.exists(WATERWHEEL_GLB_PATH):
		var packed := load(WATERWHEEL_GLB_PATH) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			_apply_glb_landmark_mats(inst)
			var hub := _find_node_by_name(inst, "SpinHub") as Node3D
			if hub != null:
				hub.set_meta("spin_axis", "x")
				hub.set_meta("spin_speed", rng.randf_range(0.58, 0.84))
			root.add_child(inst)
			return root
	# 降级程序版：小木栈台
	_add_box(root, Vector3(1.85, 0.12, 1.45), Vector3(0.75, 0.42, 0.0), _wood_mat, Vector3.ZERO, false)
	for px in [0.10, 1.42]:
		for pz in [-0.55, 0.55]:
			_add_cyl(root, 0.06, 0.07, 1.05, Vector3(px, -0.05, pz), _wood_dark_mat, Vector3.ZERO, 6, false)
	# 旋转木水轮
	var hub := Node3D.new()
	hub.name = "SpinHub"
	hub.position = Vector3(-0.28, 0.78, 0.0)
	hub.set_meta("spin_axis", "x")
	hub.set_meta("spin_speed", rng.randf_range(0.55, 0.80))
	root.add_child(hub)

	_add_cyl(hub, 0.14, 0.14, 0.86, Vector3(0.16, 0.0, 0.0), _wood_dark_mat, Vector3(0.0, 0.0, PI * 0.5), 8, false)
	for i in range(8):
		var ang := float(i) * (TAU / 8.0)
		var spoke := Node3D.new()
		spoke.rotation.x = ang
		_add_box(spoke, Vector3(0.08, 1.15, 0.08), Vector3(0.0, 0.58, 0.0), _wood_dark_mat, Vector3.ZERO, false)
		_add_box(spoke, Vector3(0.52, 0.10, 0.26), Vector3(0.0, 1.12, 0.0), _wood_mat, Vector3.ZERO, true)
		hub.add_child(spoke)
	return root


func build_stump_vignette(rng: RandomNumberGenerator) -> Node3D:
	## 伐木旧树桩 + 红伞小蘑菇 + 柴火小堆（近景细节层次）
	var root := Node3D.new()
	root.name = "ScenicStumpVignette"
	_add_cyl(root, 0.34, 0.46, 0.52, Vector3(0.0, 0.22, 0.0), _wood_mat, Vector3(rng.randf_range(-0.05, 0.05), 0.0, rng.randf_range(-0.05, 0.05)), 9, true)
	# 3 朵可爱红伞小蘑菇
	for i in range(3):
		var ang := float(i) * 2.1 + rng.randf_range(-0.3, 0.3)
		var dist := 0.44 + float(i) * 0.08
		var mx := cos(ang) * dist
		var mz := sin(ang) * dist
		var mh := rng.randf_range(0.11, 0.18)
		_add_cyl(root, 0.025, 0.032, mh, Vector3(mx, mh * 0.5, mz), _sail_mat, Vector3.ZERO, 6, false)
		_add_cyl(root, 0.02, 0.11, 0.07, Vector3(mx, mh + 0.03, mz), _mushroom_cap_mat, Vector3.ZERO, 7, false)
		_add_cyl(root, 0.02, 0.095, 0.065, Vector3(mx, mh + 0.02, mz), _mushroom_cap_mat, Vector3.ZERO, 7, false)
	# 旁侧两根斜靠原木
	_add_cyl(root, 0.10, 0.11, 0.95, Vector3(-0.56, 0.12, 0.22), _wood_dark_mat, Vector3(0.25, 0.65, PI * 0.5), 7, false)
	_add_cyl(root, 0.09, 0.10, 0.85, Vector3(-0.48, 0.26, 0.30), _wood_mat, Vector3(-0.15, 0.42, PI * 0.5), 7, false)
	return root


func build_road_lantern_arch(rng: RandomNumberGenerator) -> Node3D:
	## 跨路高净空木构灯串彩旗门架（呼应参考图1悬崖公路悬灯氛围，4.2m 净空绝不挡人挡镜头）
	var root := Node3D.new()
	root.name = "ScenicRoadLanternArch"
	var half_w := 2.35
	var post_h := 4.35
	for side in [-1.0, 1.0]:
		# 石座 + 粗木立柱 + 斜撑挑臂
		_add_box(root, Vector3(0.46, 0.52, 0.46), Vector3(side * half_w, 0.22, 0.0), _stone_mat, Vector3.ZERO, true)
		_add_cyl(root, 0.10, 0.13, post_h, Vector3(side * half_w, post_h * 0.5, 0.0), _wood_dark_mat, Vector3(0.0, 0.0, side * 0.03), 8, true)
		_add_box(root, Vector3(0.85, 0.10, 0.10), Vector3(side * (half_w - 0.36), post_h - 0.55, 0.0), _wood_dark_mat, Vector3(0.0, 0.0, -side * 0.62), false)
		# 柱顶挑挂暖灯
		_add_box(root, Vector3(0.55, 0.08, 0.08), Vector3(side * (half_w - 0.22), post_h - 0.18, 0.0), _wood_dark_mat, Vector3.ZERO, false)
		_add_box(root, Vector3(0.22, 0.28, 0.22), Vector3(side * (half_w - 0.42), post_h - 0.38, 0.0), _glow_mat, Vector3.ZERO, false)
		_add_box(root, Vector3(0.28, 0.06, 0.28), Vector3(side * (half_w - 0.42), post_h - 0.22, 0.0), _iron_mat, Vector3.ZERO, false)
	# 跨路弧形悬绳 + 3 盏中央垂坠暖纸灯 + 彩色三角旗
	var flag_mats: Array[Material] = [_flag_gold_mat, _roof_mat, _flag_blue_mat, _sail_mat]
	var segs := 8
	var prev_pt := Vector3(-half_w, post_h - 0.18, 0.0)
	for si in range(segs):
		var t_end := float(si + 1) / float(segs)
		var next_pt := Vector3(lerpf(-half_w, half_w, t_end), post_h - 0.18 - sin(t_end * PI) * 0.52, 0.0)
		var mid := (prev_pt + next_pt) * 0.5
		var seg_v := next_pt - prev_pt
		var cord := _add_cyl(root, 0.022, 0.022, seg_v.length() + 0.03, mid, _twine_mat, Vector3.ZERO, 5, false)
		var up_d := seg_v.normalized()
		var rv := Vector3.FORWARD.cross(up_d).normalized()
		cord.basis = Basis(rv, up_d, up_d.cross(rv).normalized())
		if si == 2 or si == 4 or si == 6:
			_add_box(root, Vector3(0.24, 0.30, 0.24), mid + Vector3(0.0, -0.22, 0.0), _glow_mat, Vector3.ZERO, false)
			_add_box(root, Vector3(0.28, 0.05, 0.28), mid + Vector3(0.0, -0.06, 0.0), _iron_mat, Vector3.ZERO, false)
		else:
			var fmi := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(0.32, 0.38, 0.04)
			fmi.mesh = pm
			fmi.material_override = flag_mats[(si + int(rng.randi() % 4)) % flag_mats.size()]
			fmi.position = mid + Vector3(0.0, -0.20, 0.0)
			fmi.rotation = Vector3(PI, 0.0, 0.0)
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(fmi)
		prev_pt = next_pt
	return root


func build_canyon_stone_arch(rng: RandomNumberGenerator) -> Node3D:
	## 赤岩林峡跨路古石门坊（高净空风化砂岩柱 + 苔藓顶梁，行至峡谷极具仪式感与纵深框景）
	var root := Node3D.new()
	root.name = "ScenicCanyonStoneArch"
	var half_w := 2.45
	var arch_h := 4.45
	for side in [-1.0, 1.0]:
		_add_box(root, Vector3(1.15, 1.45, 1.15), Vector3(side * half_w, 0.62, 0.0), _sandstone_mat, Vector3(0.0, side * 0.12, 0.0), true)
		_add_box(root, Vector3(0.88, 1.95, 0.92), Vector3(side * (half_w - 0.06), 2.15, 0.0), _sandstone_mat, Vector3(0.02, -side * 0.08, -side * 0.03), true)
		_add_box(root, Vector3(0.96, 1.25, 0.96), Vector3(side * (half_w - 0.12), 3.65, 0.0), _stone_mat, Vector3(0.0, side * 0.06, 0.0), true)
		# 柱侧叠石灯龛
		_add_box(root, Vector3(0.24, 0.30, 0.24), Vector3(side * (half_w - 0.56), 2.35, 0.22), _glow_mat, Vector3.ZERO, false)
	# 厚重风化巨石横梁 + 青苔顶盖
	_add_box(root, Vector3(half_w * 2.0 + 1.55, 0.68, 1.05), Vector3(0.0, arch_h, 0.0), _sandstone_mat, Vector3(0.0, 0.0, rng.randf_range(-0.02, 0.02)), true)
	_add_box(root, Vector3(half_w * 1.85, 0.22, 0.96), Vector3(0.0, arch_h + 0.38, 0.0), _moss_mat, Vector3.ZERO, false)
	return root


func build_cliff_guardrail(sections: int, rng: RandomNumberGenerator) -> Node3D:
	## 草原高坡极简自然原木矮栏（纯风化原木细桩+单道横杆，克制通透不土不抢镜）
	var root := Node3D.new()
	root.name = "ScenicCliffGuardrail"
	var span := 2.45
	var start_z := -float(sections) * span * 0.5
	for i in range(sections + 1):
		var pz := start_z + float(i) * span
		var tilt_x := rng.randf_range(-0.045, 0.045)
		var tilt_z := rng.randf_range(-0.04, 0.04)
		_add_cyl(root, 0.052, 0.068, 0.88, Vector3(0.0, 0.38, pz), _wood_dark_mat, Vector3(tilt_x, 0.0, tilt_z), 7, false)
		if i < sections:
			var mid_z := pz + span * 0.5
			_add_box(root, Vector3(0.055, 0.072, span + 0.06), Vector3(0.0, 0.68 + rng.randf_range(-0.02, 0.02), mid_z), _wood_mat, Vector3(0.0, 0.0, rng.randf_range(-0.02, 0.02)), false)
	return root


func build_dry_stone_wall(sections: int, rng: RandomNumberGenerator) -> Node3D:
	## 田园古道低矮干砌苔石矮墙（金原高台与花岭经典路边装饰）
	var root := Node3D.new()
	root.name = "ScenicDryStoneWall"
	var seg_len := 1.65
	var start_z := -float(sections) * seg_len * 0.5
	for i in range(sections):
		var pz := start_z + (float(i) + 0.5) * seg_len
		var h := rng.randf_range(0.68, 0.92)
		var ox := rng.randf_range(-0.05, 0.05)
		_add_box(root, Vector3(0.48, h, seg_len + 0.08), Vector3(ox, h * 0.45, pz), _stone_mat, Vector3(0.0, rng.randf_range(-0.04, 0.04), rng.randf_range(-0.03, 0.03)), true)
		if i % 2 == 0:
			_add_box(root, Vector3(0.52, 0.12, seg_len * 0.65), Vector3(ox, h * 0.92, pz), _moss_mat, Vector3.ZERO, false)
	return root


func build_road_milestone(rng: RandomNumberGenerator) -> Node3D:
	## 路边里程界碑 + 祈愿叠石 + 小木灯桩（打破单调土路边缘）
	var root := Node3D.new()
	root.name = "ScenicRoadMilestone"
	_add_box(root, Vector3(0.42, 0.96, 0.28), Vector3(0.0, 0.44, 0.0), _stone_mat, Vector3(rng.randf_range(-0.04, 0.04), rng.randf_range(-0.18, 0.18), 0.0), true)
	_add_box(root, Vector3(0.46, 0.14, 0.32), Vector3(0.0, 0.94, 0.0), _moss_mat, Vector3.ZERO, false)
	# 旁侧小叠石
	_add_cyl(root, 0.15, 0.19, 0.12, Vector3(0.38, 0.06, 0.14), _sandstone_mat, Vector3.ZERO, 7, false)
	_add_cyl(root, 0.10, 0.13, 0.10, Vector3(0.39, 0.16, 0.13), _stone_mat, Vector3.ZERO, 7, false)
	_add_cyl(root, 0.06, 0.08, 0.08, Vector3(0.38, 0.24, 0.14), _sandstone_mat, Vector3.ZERO, 7, false)
	return root


func build_creek_spring_head(rng: RandomNumberGenerator) -> Node3D:
	## 河流起止处的苔石泉眼礁石群（自然收束/涌出溪流，彻底告别生硬切断）
	var root := Node3D.new()
	root.name = "ScenicCreekSpringHead"
	var specs := [
		[Vector3(0.0, 0.42, 0.0), Vector3(1.85, 1.05, 1.55), _stone_mat],
		[Vector3(-1.35, 0.28, 0.55), Vector3(1.25, 0.78, 1.15), _sandstone_mat],
		[Vector3(1.25, 0.24, 0.45), Vector3(1.15, 0.72, 1.05), _stone_mat],
		[Vector3(0.15, 0.92, -0.15), Vector3(1.30, 0.28, 1.10), _moss_mat],
	]
	for sp in specs:
		_add_box(root, sp[1], sp[0], sp[2], Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(0.0, TAU), rng.randf_range(-0.08, 0.08)), true)
	return root


func build_arched_creek_bridge(rng: RandomNumberGenerator) -> Node3D:
	## 精雕拱形橡木石基跨溪桥（深扎河床 -1.72m 桥桩 + 埋入两岸的苔石桥墩 + 弧形手工木板 + 麻绳绑扎扶手 + 暖光提灯，绝不悬空！）
	var root := Node3D.new()
	root.name = "ScenicArchedBridge"
	if _registry != null and ResourceLoader.exists(BRIDGE_ARCHED_GLB_PATH):
		var packed := load(BRIDGE_ARCHED_GLB_PATH) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			_apply_glb_landmark_mats(inst)
			root.add_child(inst)
			return root
	# 缺资产自动回退：带深桩的简版木桥
	_add_box(root, Vector3(5.6, 0.14, 1.9), Vector3(0.0, 0.25, 0.0), _wood_mat, Vector3.ZERO, true)
	for sx in [-1.5, 1.5]:
		for sz in [-0.85, 0.85]:
			_add_cyl(root, 0.11, 0.13, 1.85, Vector3(sx, -0.62, sz), _wood_dark_mat, Vector3.ZERO, 8, true)
	return root


func _apply_mat_all_meshes(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for c in node.get_children():
		_apply_mat_all_meshes(c, mat)


func build_cliff_waterfall(rng: RandomNumberGenerator) -> Node3D:
	## V2 山坡自然融合型层岩飞瀑台地：
	## 1) 使用 Blender 精雕一体成型缓阶瀑布山体（env_waterfall_cliff_02.glb），左侧自然融入峡坡、右侧阶梯草坡柔和滑落地面，
	##    彻底告别 14.8m 孤立棕色石柱与中段悬空飞石！
	## 2) 崖顶与侧坡全部换装全图统一的四季手绘叶卡松树、红枫、阔叶树与野花灌丛，告别低模塑料球树！
	## 3) 两叠飞瀑紧贴实心层岩跌水台自然越唇下坠，无缝汇入水彩涟漪深潭。
	var root := Node3D.new()
	root.name = "ScenicCliffWaterfall"
	var cliff_mat: Material = _cliff_rock_mat if _cliff_rock_mat != null else _stone_mat

	# 1. 加载与谷坡浑然一体的缓阶瀑布山体（缺资产时自动降级回退低矮程序层岩）
	var loaded_bluff := false
	if ResourceLoader.exists(WATERFALL_BLUFF_GLB_PATH):
		var packed := load(WATERFALL_BLUFF_GLB_PATH) as PackedScene
		if packed != null:
			var bluff := packed.instantiate() as Node3D
			if bluff != null:
				bluff.name = "HillsideWaterfallBluff"
				_apply_mat_all_meshes(bluff, cliff_mat)
				root.add_child(bluff)
				loaded_bluff = true

	if not loaded_bluff:
		var fallback_crags: Array = [
			[Vector3(-3.2, -1.6, -3.2), 5.2, 3.6, 8.6, 11.3, 0.25, 0.78, 0.64],
			[Vector3(-0.2, -1.5, -1.6), 3.0, 2.2, 7.2, 41.2, 0.90, 0.35, 0.78],
			[Vector3( 1.9, -1.5, -0.8), 1.8, 1.8, 5.0, 91.5, 0.35, 0.85, 0.72],
		]
		for spec_v in fallback_crags:
			var sp: Array = spec_v as Array
			var mi := MeshInstance3D.new()
			mi.mesh = _build_faceted_cliff_crag(
				float(sp[1]), float(sp[2]), float(sp[3]),
				float(sp[4]), float(sp[5]), float(sp[6]), float(sp[7])
			)
			mi.material_override = cliff_mat
			mi.position = sp[0] as Vector3
			root.add_child(mi)

	# 2. 上层苔石来水溪槽（精准嵌于顶部天然石槽 y=5.28m 内，令飞瀑有源可溯）
	var upper_stream := MeshInstance3D.new()
	upper_stream.mesh = _build_plunge_pool_mesh(2.6, 2.6)
	if _plunge_pool_mat != null:
		upper_stream.material_override = _plunge_pool_mat
	upper_stream.position = Vector3(-0.05, 5.30, -1.10)
	upper_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(upper_stream)

	# 3. 紧贴实心跌水石台的两叠折落丝瀑（严格对齐 lip_center=(0,5.28,0.10) 与 shelf_center=(0,2.64,1.20)，零穿模！）
	# [p_top, p_bot, width, crest_push]
	var falls: Array = [
		# 上叠主瀑：自 y=5.32m 石唇越唇滑落至 y=2.62m 实心苔石台
		[Vector3(-0.04, 5.34,  0.02), Vector3(-0.02, 2.60, 1.38), 2.15, 0.44],
		# 下叠主瀑：自实心石台前缘 (z=1.54) 舒展倾泻入潭（完全在实心岩台前方，绝无悬空飞石！）
		[Vector3(-0.02, 2.68,  1.56), Vector3(-0.04, -0.26, 3.12), 2.82, 0.46],
		# 两侧苔石岩缝轻柔细流
		[Vector3( 1.26, 3.62,  1.05), Vector3( 1.34, -0.22, 2.82), 0.70, 0.34],
		[Vector3(-1.36, 3.75,  1.08), Vector3(-1.46, -0.22, 2.86), 0.74, 0.34],
	]
	for fl_v in falls:
		var fl: Array = fl_v as Array
		var p_top: Vector3 = fl[0] as Vector3
		var p_bot: Vector3 = fl[1] as Vector3
		var w_fall: float = float(fl[2])
		var crest_push: float = float(fl[3])
		var mi := MeshInstance3D.new()
		mi.mesh = _build_waterfall_ribbon_mesh(p_top, p_bot, w_fall, crest_push)
		if _waterfall_mat != null:
			mi.material_override = _waterfall_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

	# 4. 潭周低矮圆润湿滑苔石（自然贴水嵌入岸底，不阻挡道路与视线）
	var pool_boulders: Array = [
		[Vector3(-2.85, -0.38, 2.95), 1.15, 0.92, 1.05, 201.4, 0.85, 0.65],
		[Vector3(-3.90, -0.36, 4.15), 1.05, 0.88, 0.88, 214.8, 0.60, 0.78],
		[Vector3( 2.05, -0.38, 2.55), 0.88, 0.78, 0.82, 241.7, 0.78, 0.72],
		[Vector3( 2.25, -0.34, 3.85), 0.74, 0.66, 0.64, 255.2, 0.55, 0.82],
		[Vector3(-1.25, -0.34, 2.48), 0.68, 0.58, 0.68, 281.3, 0.95, 0.42],
		[Vector3( 1.22, -0.34, 2.52), 0.65, 0.56, 0.66, 294.6, 0.95, 0.42],
	]
	for pb_v in pool_boulders:
		var pb: Array = pb_v as Array
		var bm := MeshInstance3D.new()
		bm.mesh = _build_faceted_cliff_crag(
			float(pb[1]), float(pb[2]), float(pb[3]),
			float(pb[4]), float(pb[5]), float(pb[6]), 0.74, 10, 6
		)
		bm.material_override = cliff_mat
		bm.position = pb[0] as Vector3
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bm)

	# 5. 崖顶与草坡肩台手绘林木灌丛（全部锚定在精确地表高度并深扎根部 -0.28m，零悬空 + 全四季叶卡统一！）
	if _registry != null:
		# [glb_path, pos, scale, yaw, tilt_z, kind ("pine"|"broadleaf"|"maple")]
		var cliff_trees: Array = [
			["res://assets/3d/env/env_tree_pine_01.glb",      Vector3(-5.4, 7.42, -1.6), 0.92, 0.5,  0.04, "pine"],
			["res://assets/3d/env/env_tree_broadleaf_01.glb", Vector3(-2.8, 7.08, -2.6), 0.94, 1.7, -0.04, "maple"],
			["res://assets/3d/env/env_tree_pine_02.glb",      Vector3( 1.0, 4.78, -2.6), 0.84, 2.4, -0.05, "pine"],
			["res://assets/3d/env/env_tree_broadleaf_02.glb", Vector3(-6.8, 5.95,  0.4), 0.82, 4.1,  0.06, "broadleaf"],
			["res://assets/3d/env/env_tree_pine_03.glb",      Vector3(-3.4, 7.06,  0.2), 0.76, 3.2,  0.05, "pine"],
		]
		for ct_v in cliff_trees:
			var ct: Array = ct_v as Array
			var kind := String(ct[5])
			var fmat: Material = _pine_fol_mat if kind == "pine" else (_maple_fol_mat if kind == "maple" else _tree_fol_mat)
			var cmat: Material = _pine_card_mat if kind == "pine" else (_maple_card_mat if kind == "maple" else _broadleaf_card_mat)
			var t_node := _registry.instantiate_glb(String(ct[0]), fmat, Color.WHITE, _bark_mat, cmat)
			if t_node != null:
				t_node.position = ct[1] as Vector3
				t_node.scale = Vector3.ONE * float(ct[2])
				t_node.rotation = Vector3(0.0, float(ct[3]), float(ct[4]))
				root.add_child(t_node)

		var cliff_bushes: Array = [
			[Vector3(-2.5, 6.88,  0.1), 0.92],
			[Vector3( 1.8, 3.85, -0.3), 0.84],
			[Vector3(-3.6, 7.36,  1.2), 0.88],
			[Vector3( 2.3, 1.88,  0.9), 0.82],
			[Vector3( 2.7, 0.66,  1.8), 0.78],
			[Vector3(-3.1, 0.30,  3.1), 0.80],
			[Vector3( 2.0, 0.28,  2.8), 0.74],
		]
		for bi in range(cliff_bushes.size()):
			var cb: Array = cliff_bushes[bi] as Array
			var b_node := _registry.instantiate_glb("res://assets/3d/env/env_bush_0%d.glb" % ((bi % 4) + 1), _bush_fol_mat, Color.WHITE, _bark_mat, _bush_card_mat)
			if b_node != null:
				b_node.position = cb[0] as Vector3
				b_node.scale = Vector3.ONE * float(cb[1])
				b_node.rotation.y = float(bi) * 1.45
				root.add_child(b_node)
			if bi % 2 == 0 and bi >= 3:
				var f_node := _registry.instantiate_glb("res://assets/3d/env/env_wildflower_0%d.glb" % ((bi % 4) + 1), _flower_fol_mat)
				if f_node != null:
					f_node.position = (cb[0] as Vector3) + Vector3(0.45, -0.05, 0.42)
					f_node.scale = Vector3.ONE * 0.90
					root.add_child(f_node)

	# 6. 真正无缝羽化的水彩涟漪瀑布潭（与前方溪水同一水面高度和色调）
	var pool_mi := MeshInstance3D.new()
	pool_mi.name = "SeamlessPlungePool"
	pool_mi.mesh = _build_plunge_pool_mesh(9.6, 11.4)
	if _plunge_pool_mat != null:
		pool_mi.material_override = _plunge_pool_mat
	pool_mi.position = Vector3(0.0, 0.015, 4.55)
	pool_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pool_mi)

	# 7. 中段跌水岩台溅雾 + 潭底轻柔翻涌的水彩水汽薄霭
	var mist_tex := _make_wispy_mist_texture(64)
	var mid_mist := GPUParticles3D.new()
	mid_mist.name = "MidLedgeMist"
	mid_mist.position = Vector3(0.0, 2.72, 1.68)
	mid_mist.amount = 14
	mid_mist.lifetime = 1.6
	mid_mist.preprocess = 1.0
	mid_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mpm := ParticleProcessMaterial.new()
	mpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mpm.emission_box_extents = Vector3(1.45, 0.18, 0.38)
	mpm.direction = Vector3(0.0, 0.45, 0.90)
	mpm.spread = 42.0
	mpm.initial_velocity_min = 0.28
	mpm.initial_velocity_max = 0.65
	mpm.gravity = Vector3(0.0, -0.22, 0.0)
	mpm.scale_min = 0.55
	mpm.scale_max = 1.05
	mid_mist.process_material = mpm
	var mmq := QuadMesh.new()
	mmq.size = Vector2(0.92, 0.62)
	var mmmat := StandardMaterial3D.new()
	mmmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mmmat.albedo_texture = mist_tex
	mmmat.albedo_color = Color(0.98, 0.99, 1.0, 0.34)
	mmq.material = mmmat
	mid_mist.draw_pass_1 = mmq
	root.add_child(mid_mist)

	var mist := GPUParticles3D.new()
	mist.name = "WaterfallMist"
	mist.position = Vector3(0.0, 0.28, 3.35)
	mist.amount = 24
	mist.lifetime = 2.1
	mist.preprocess = 1.5
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.95, 0.22, 0.65)
	pm.direction = Vector3(0.0, 0.55, 0.85)
	pm.spread = 46.0
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 0.82
	pm.gravity = Vector3(0.0, -0.18, 0.0)
	pm.scale_min = 0.65
	pm.scale_max = 1.25
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.72, 1.0])
	grad.colors = PackedColorArray([
		Color(0.97, 0.99, 1.0, 0.0),
		Color(0.96, 0.99, 1.0, 0.24),
		Color(0.94, 0.98, 1.0, 0.14),
		Color(0.94, 0.98, 1.0, 0.0),
	])
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	pm.color_ramp = gtex
	mist.process_material = pm
	var mq := QuadMesh.new()
	mq.size = Vector2(1.10, 0.72)
	var mmat := StandardMaterial3D.new()
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mmat.vertex_color_use_as_albedo = true
	mmat.albedo_texture = mist_tex
	mmat.albedo_color = Color(0.98, 0.99, 1.0, 0.52)
	mq.material = mmat
	mist.draw_pass_1 = mq
	root.add_child(mist)

	# 5. 晶莹细小的潭面飞溅水珠（增添动态灵气而不糊画面）
	var spray := GPUParticles3D.new()
	spray.name = "WaterfallDroplets"
	spray.position = Vector3(0.0, 0.15, 3.05)
	spray.amount = 36
	spray.lifetime = 0.95
	spray.preprocess = 0.8
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	spm.emission_box_extents = Vector3(1.85, 0.12, 0.45)
	spm.direction = Vector3(0.0, 1.0, 0.55)
	spm.spread = 52.0
	spm.initial_velocity_min = 1.4
	spm.initial_velocity_max = 2.8
	spm.gravity = Vector3(0.0, -5.2, 0.0)
	spm.scale_min = 0.55
	spm.scale_max = 1.15
	spray.process_material = spm
	var sq := QuadMesh.new()
	sq.size = Vector2(0.075, 0.075)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.albedo_color = Color(0.98, 0.99, 1.0, 0.72)
	sq.material = smat
	spray.draw_pass_1 = sq
	root.add_child(spray)
	return root


static func _make_wispy_mist_texture(sz: int) -> ImageTexture:
	## 扭曲丝缕云雾纹理（绝非光滑白圆球！）
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var u := (float(x) + 0.5 - half) / half
			var v := (float(y) + 0.5 - half) / half
			var wisp := 0.5 + 0.28 * sin(u * 4.5 + v * 2.2) * cos(v * 5.2 - u * 1.8) + 0.22 * sin((u - v) * 8.4)
			var r := sqrt(u * u * 0.85 + v * v * 1.25)
			var env := clampf(1.0 - smoothstep(0.10, 0.96, r), 0.0, 1.0)
			var a := clampf(env * env * clampf(wisp * 1.25, 0.15, 1.0), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func _build_plunge_pool_mesh(width: float, depth: float) -> ArrayMesh:
	## 细腻细分的水潭水平面（支撑水波顶点轻晃与同心白沫涟漪无缝融合）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 16
	var nz := 18
	for iz in range(nz + 1):
		var v := float(iz) / float(nz)
		var pz := lerpf(-depth * 0.5, depth * 0.5, v)
		for ix in range(nx + 1):
			var u := float(ix) / float(nx)
			var px := lerpf(-width * 0.5, width * 0.5, u)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(px, 0.0, pz))
	var cols := nx + 1
	for iz in range(nz):
		for ix in range(nx):
			var i00 := iz * cols + ix
			var i10 := i00 + 1
			var i01 := (iz + 1) * cols + ix
			var i11 := i01 + 1
			st.add_index(i00); st.add_index(i10); st.add_index(i11)
			st.add_index(i00); st.add_index(i11); st.add_index(i01)
	return st.commit()


static func _build_faceted_cliff_crag(
	rx: float,
	rz: float,
	height: float,
	seed_val: float,
	wet_bias: float,
	moss_bias: float,
	taper_top: float = 0.65,
	rad_segs: int = 14,
	h_segs: int = 10
) -> ArrayMesh:
	## 刀削棱面沉积岩峭壁块（带阶梯岩台、锐利硬面法线与顶点湿岩/苔藓/AO遮罩，彻底告别光滑土豆球）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var ring_cols: Array = []
	for iy in range(h_segs + 1):
		var t: float = float(iy) / float(h_segs)
		# 沉积岩阶梯收束曲线（每隔 2~3 层出现微小水平岩台折面）
		var terrace_step: float = sin(t * PI * 5.0 + seed_val * 0.4) * 0.055 * (1.0 - t * 0.35)
		var base_scale: float = lerpf(1.06, taper_top, pow(t, 0.85)) + terrace_step
		if iy == h_segs:
			base_scale *= 0.86
		var y_pos: float = t * height
		var row: Array[Vector3] = []
		var col_row: Array[Color] = []
		var ring_twist: float = float(iy % 2) * (TAU / float(rad_segs)) * 0.45 + sin(t * 4.0 + seed_val) * 0.08
		for ix in range(rad_segs):
			var ang: float = (float(ix) / float(rad_segs)) * TAU + ring_twist
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			# 多频棱角岩脊起伏（隔层交错扭转，形成自然斜向凿岩菱面，彻底消除横竖方格感！）
			var ridge1: float = sin(ang * 3.0 + seed_val + t * 2.1) * 0.15
			var ridge2: float = cos(ang * 5.0 - seed_val * 1.3 + t * 4.2) * 0.095
			var crag_fold: float = absf(sin(ang * 4.0 + seed_val * 0.7)) * 0.08 - 0.04
			var r_mul: float = maxf(0.45, base_scale + ridge1 + ridge2 + crag_fold)
			var px: float = ca * rx * r_mul
			var pz: float = sa * rz * r_mul
			# 隔层自然高差抖动，打破横平竖直网格感
			var mid_jit: float = sin(ang * 3.0 + float(iy) * 1.7 + seed_val) * 0.14 * sin(t * PI) * minf(height * 0.08, 0.55)
			var top_jit: float = (sin(ang * 2.0 + seed_val) * 0.16 + cos(ang * 3.0 - seed_val) * 0.10) * smoothstep(0.55, 1.0, t) * minf(height * 0.16, 1.2)
			row.append(Vector3(px, y_pos + mid_jit + top_jit, pz))
			# 顶点色：R=瀑布前向水汽打湿、G=顶部与岩台苔藓增益、B=岩脚AO
			var front_wet: float = clampf(wet_bias * (0.45 + 0.55 * maxf(0.0, sa)) * (1.0 - smoothstep(0.75, 1.0, t) * 0.45), 0.0, 1.0)
			var top_moss: float = clampf(moss_bias * smoothstep(0.48, 0.92, t), 0.0, 1.0)
			var base_ao: float = lerpf(0.58, 1.0, smoothstep(0.0, 0.32, t))
			col_row.append(Color(front_wet, top_moss, base_ao, 1.0))
		rings.append(row)
		ring_cols.append(col_row)

	# 侧面使用柔润混合法线（平滑顶点法线 80% + 岩面棱面 20%），消除方格低模折痕并保留自然雕塑感
	var smooth_norms: Array = []
	for iy in range(h_segs + 1):
		var srow: Array[Vector3] = []
		var r_cur: Array = rings[iy] as Array
		var r_dn: Array = rings[maxi(0, iy - 1)] as Array
		var r_up: Array = rings[mini(h_segs, iy + 1)] as Array
		for ix in range(rad_segs):
			var pl: Vector3 = r_cur[(ix - 1 + rad_segs) % rad_segs] as Vector3
			var pr: Vector3 = r_cur[(ix + 1) % rad_segs] as Vector3
			var pd: Vector3 = r_dn[ix] as Vector3
			var pu: Vector3 = r_up[ix] as Vector3
			var tang_x: Vector3 = pr - pl
			var tang_y: Vector3 = pu - pd
			var sn: Vector3 = tang_y.cross(tang_x).normalized()
			if sn.length_squared() < 0.0001:
				sn = Vector3(r_cur[ix].x, 0.25, r_cur[ix].z).normalized()
			srow.append(sn)
		smooth_norms.append(srow)

	for iy in range(h_segs):
		var r0: Array = rings[iy] as Array
		var r1: Array = rings[iy + 1] as Array
		var c0: Array = ring_cols[iy] as Array
		var c1: Array = ring_cols[iy + 1] as Array
		var sn0: Array = smooth_norms[iy] as Array
		var sn1: Array = smooth_norms[iy + 1] as Array
		for ix in range(rad_segs):
			var nx: int = (ix + 1) % rad_segs
			var a: Vector3 = r0[ix] as Vector3
			var b: Vector3 = r0[nx] as Vector3
			var c: Vector3 = r1[nx] as Vector3
			var d: Vector3 = r1[ix] as Vector3
			var ca_col: Color = c0[ix] as Color
			var cb_col: Color = c0[nx] as Color
			var cc_col: Color = c1[nx] as Color
			var cd_col: Color = c1[ix] as Color
			var n1: Vector3 = (c - a).cross(b - a).normalized()
			if n1.length_squared() < 0.0001:
				n1 = Vector3.UP
			var na: Vector3 = (sn0[ix] as Vector3).lerp(n1, 0.20).normalized()
			var nb: Vector3 = (sn0[nx] as Vector3).lerp(n1, 0.20).normalized()
			var nc1: Vector3 = (sn1[nx] as Vector3).lerp(n1, 0.20).normalized()
			st.set_normal(na); st.set_color(ca_col); st.add_vertex(a)
			st.set_normal(nb); st.set_color(cb_col); st.add_vertex(b)
			st.set_normal(nc1); st.set_color(cc_col); st.add_vertex(c)
			var n2: Vector3 = (d - a).cross(c - a).normalized()
			if n2.length_squared() < 0.0001:
				n2 = Vector3.UP
			var na2: Vector3 = (sn0[ix] as Vector3).lerp(n2, 0.20).normalized()
			var nc2: Vector3 = (sn1[nx] as Vector3).lerp(n2, 0.20).normalized()
			var nd2: Vector3 = (sn1[ix] as Vector3).lerp(n2, 0.20).normalized()
			st.set_normal(na2); st.set_color(ca_col); st.add_vertex(a)
			st.set_normal(nc2); st.set_color(cc_col); st.add_vertex(c)
			st.set_normal(nd2); st.set_color(cd_col); st.add_vertex(d)

	# 顶面微拱岩顶封盖
	var top_r: Array = rings[h_segs] as Array
	var top_c: Array = ring_cols[h_segs] as Array
	var top_center := Vector3(0.0, height + minf(height * 0.055, 0.42), 0.0)
	var center_col := Color(wet_bias * 0.25, clampf(moss_bias + 0.35, 0.0, 1.0), 1.0, 1.0)
	for ix in range(rad_segs):
		var nx: int = (ix + 1) % rad_segs
		var p0: Vector3 = top_r[ix] as Vector3
		var p1: Vector3 = top_r[nx] as Vector3
		var nt: Vector3 = (p1 - top_center).cross(p0 - top_center).normalized()
		if nt.y < 0.0:
			nt = -nt
		var ntp0: Vector3 = nt.lerp(Vector3.UP, 0.45).normalized()
		var ntp1: Vector3 = nt.lerp(Vector3.UP, 0.45).normalized()
		st.set_normal(Vector3.UP); st.set_color(center_col); st.add_vertex(top_center)
		st.set_normal(ntp0); st.set_color(top_c[ix] as Color); st.add_vertex(p0)
		st.set_normal(ntp1); st.set_color(top_c[nx] as Color); st.add_vertex(p1)

	return st.commit()


static func _build_waterfall_ribbon_mesh(p_top: Vector3, p_bot: Vector3, width: float, crest_push: float = 0.55) -> ArrayMesh:
	## 弧线翻越石唇 + 重力加速抛物下坠飞瀑曲面（顶端平滑深入岩槽，绝无僵直矩形上切边）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs_y: int = 16
	var segs_x: int = 8
	var hw: float = width * 0.5
	var grid: Array = []
	var drop_h: float = p_top.y - p_bot.y
	for iy in range(segs_y + 1):
		var v: float = float(iy) / float(segs_y)
		# 顶端 v=0..0.14 近似平缓越过石唇，随后按重力抛物曲线加速跌落
		var fall_y: float = p_top.y - pow(v, 1.48) * drop_h
		var base_x: float = lerpf(p_top.x, p_bot.x, v)
		var base_z: float = lerpf(p_top.z - 0.52, p_bot.z, pow(v, 0.72)) + sin(v * PI) * crest_push
		var pos_c := Vector3(base_x, fall_y, base_z)
		var w_cur: float = lerpf(hw * 0.76, hw * 1.18, pow(v, 0.82))
		var row: Array[Vector3] = []
		for ix in range(segs_x + 1):
			var u: float = float(ix) / float(segs_x)
			var x_off: float = lerpf(-w_cur, w_cur, u)
			var z_curve: float = cos((u - 0.5) * PI) * 0.24 * (0.4 + 0.6 * sin(v * PI))
			row.append(pos_c + Vector3(x_off, 0.0, z_curve))
		grid.append(row)
	for iy in range(segs_y):
		var v0: float = float(iy) / float(segs_y)
		var v1: float = float(iy + 1) / float(segs_y)
		for ix in range(segs_x):
			var u0: float = float(ix) / float(segs_x)
			var u1: float = float(ix + 1) / float(segs_x)
			var a: Vector3 = (grid[iy] as Array)[ix] as Vector3
			var b: Vector3 = (grid[iy] as Array)[ix + 1] as Vector3
			var c: Vector3 = (grid[iy + 1] as Array)[ix + 1] as Vector3
			var d: Vector3 = (grid[iy + 1] as Array)[ix] as Vector3
			st.set_uv(Vector2(u0, v0)); st.add_vertex(a)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(c)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(b)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(a)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(d)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(c)
	st.generate_normals()
	return st.commit()
