class_name TownBuilder
extends RefCounted
## 《麦穗之旅》彩铅绘本风 · 大型田园山坡集镇与路边篝火精细 3D 建筑生成器
## 建筑全部采用统一手绘材质（solid_painterly_shader）与协调的吉卜力/欧式绘本低饱和暖色调，
## 含石砌拱廊、二层挑出木骨斜撑、阁楼老虎窗、钟楼大钟面、双层石喷泉、暖灯串、真实林木花坛与 NPC 活动锚点。


static func _box(size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, cast_sh: bool = true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	if not cast_sh:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


static func _cyl(top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs := 10, rot := Vector3.ZERO, cast_sh: bool = true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	m.mesh = cm
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	if not cast_sh:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


static func _prism(size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, cast_sh: bool = true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = size
	m.mesh = pm
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	if not cast_sh:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


static func _sphere(radius: float, height: float, pos: Vector3, mat: Material, segs := 8, cast_sh: bool = false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = height
	sm.radial_segments = segs
	sm.rings = 5
	m.mesh = sm
	m.material_override = mat
	m.position = pos
	if not cast_sh:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


static func build_campfire(registry: AssetRegistry) -> Node3D:
	## 委托高精度手绘水粉 3D 篝火营地构建器（保留稳定节点名与玩法交互）
	return CampfireBuilder.build(registry)


static func _town_mat(
	registry: AssetRegistry,
	base_col: Color,
	rough: float,
	tri_scale: float,
	detail_str: float,
	use_wood: bool
) -> Material:
	if registry != null and registry.solid_painterly_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = registry.solid_painterly_shader
		sm.set_shader_parameter("base_tint", base_col)
		sm.set_shader_parameter("use_vertex_color", 0.0)
		var dtex := registry.tex_bark_wood if (use_wood and registry.tex_bark_wood != null) else registry.tex_gouache_detail
		if dtex != null:
			sm.set_shader_parameter("detail_tex", dtex)
		if registry.tex_gouache_normal != null:
			sm.set_shader_parameter("normal_tex", registry.tex_gouache_normal)
		sm.set_shader_parameter("triplanar_scale", tri_scale)
		sm.set_shader_parameter("detail_strength", detail_str)
		sm.set_shader_parameter("normal_depth", 0.24 if use_wood else 0.18)
		sm.set_shader_parameter("roughness_val", rough)
		return sm
	return registry.make_flat_mat(base_col, rough)


static var _cobble_tex_cache: ImageTexture = null


static func _get_cobble_texture() -> ImageTexture:
	## 生成手绘彩铅鹅卵石/青石板广场无缝贴图（暖棕灰泥勾缝 + 柔和石色冷暖变化 + 缝隙微苔）
	if _cobble_tex_cache != null:
		return _cobble_tex_cache
	var sz: int = 256
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var mortar_c := Color(0.41, 0.33, 0.26, 1.0)
	var moss_c := Color(0.43, 0.52, 0.30, 1.0)
	var rows: int = 6
	var row_h: float = float(sz) / float(rows)
	for py in range(sz):
		var fy: float = float(py)
		var row_i: int = int(floor(fy / row_h))
		var local_y: float = fmod(fy, row_h) / row_h
		var cols: int = 4 if (row_i % 2 == 0) else 5
		var col_w: float = float(sz) / float(cols)
		var x_shift: float = float(row_i % 2) * (col_w * 0.42)
		for px in range(sz):
			var fx: float = fmod(float(px) + x_shift, float(sz))
			var col_i: int = int(floor(fx / col_w))
			var local_x: float = fmod(fx, col_w) / col_w
			var wob_x: float = sin(fy * 0.21 + float(col_i) * 1.9) * 0.028
			var wob_y: float = cos(fx * 0.19 + float(row_i) * 2.3) * 0.036
			var dx: float = minf(local_x, 1.0 - local_x) + wob_x
			var dy: float = minf(local_y, 1.0 - local_y) + wob_y
			var edge_d: float = minf(dx * col_w, dy * row_h)
			var h_val: float = fmod(absf(sin(float(row_i * 19 + col_i * 37) * 12.9898) * 43758.5453), 1.0)
			var grain: float = sin(fx * 0.85 + fy * 0.65) * 0.5 + 0.5
			var grain2: float = cos(fx * 1.7 - fy * 1.3) * 0.5 + 0.5
			var paper: float = (grain * 0.6 + grain2 * 0.4) - 0.5
			if edge_d < 1.9:
				var moss_t: float = clampf((h_val - 0.68) * 2.2, 0.0, 0.55) * (0.5 + 0.5 * grain)
				var seam_c: Color = mortar_c.lerp(moss_c, moss_t)
				img.set_pixel(px, py, seam_c)
			else:
				var tone: float = lerpf(0.70, 0.84, h_val)
				var warm_sh: float = (h_val - 0.5) * 0.07
				var stone_c := Color(clampf(tone + warm_sh + paper * 0.06, 0.0, 1.0), clampf(tone - 0.04 + warm_sh * 0.5 + paper * 0.05, 0.0, 1.0), clampf(tone - 0.11 - warm_sh * 0.4 + paper * 0.04, 0.0, 1.0), 1.0)
				var bevel: float = clampf((edge_d - 1.9) / 3.8, 0.0, 1.0)
				stone_c = mortar_c.lerp(stone_c, lerpf(0.62, 1.0, bevel))
				img.set_pixel(px, py, stone_c)
	_cobble_tex_cache = ImageTexture.create_from_image(img)
	return _cobble_tex_cache


static func _make_cobble_mat(registry: AssetRegistry, tint: Color, uv_tile: Vector3) -> Material:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = _get_cobble_texture()
	m.uv1_scale = uv_tile
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.roughness = 0.94
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if registry != null and registry.tex_gouache_normal != null:
		m.normal_enabled = true
		m.normal_texture = registry.tex_gouache_normal
		m.normal_scale = 0.25
	return m


static func _make_glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.45
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


static func _add_detailed_window(
	parent: Node3D,
	pos: Vector3,
	w: float,
	h: float,
	facing_yaw: float,
	timber: Material,
	wood_light: Material,
	shutter_mat: Material,
	win_recess: Material,
	win_glow: Material,
	leaf_mat: Material,
	flower_a: Material,
	flower_b: Material,
	with_flowerbox: bool = true
) -> void:
	## 精细绘本花格窗：深窗框 + 十字木窗棂 + 微微敞开的双开百叶窗 + 窗台花箱与彩铅花簇
	var win := Node3D.new()
	win.position = pos
	win.rotation.y = facing_yaw
	parent.add_child(win)

	# 深色窗洞底 + 暖光玻璃
	win.add_child(_box(Vector3(w, h, 0.12), Vector3(0.0, 0.0, 0.02), win_recess, Vector3.ZERO, false))
	win.add_child(_box(Vector3(w - 0.16, h - 0.16, 0.08), Vector3(0.0, 0.0, 0.06), win_glow, Vector3.ZERO, false))
	# 十字木窗棂（+ 外窗框）
	win.add_child(_box(Vector3(0.06, h - 0.10, 0.11), Vector3(0.0, 0.0, 0.075), timber, Vector3.ZERO, false))
	win.add_child(_box(Vector3(w - 0.10, 0.06, 0.11), Vector3(0.0, 0.06, 0.075), timber, Vector3.ZERO, false))
	win.add_child(_box(Vector3(w + 0.18, 0.12, 0.22), Vector3(0.0, -h * 0.5 - 0.05, 0.09), timber, Vector3.ZERO, false))
	win.add_child(_box(Vector3(w + 0.16, 0.10, 0.18), Vector3(0.0, h * 0.5 + 0.04, 0.08), timber, Vector3.ZERO, false))
	# 左右百叶窗（自然微开角度 + 上下横木条细节）
	var sw := clampf(w * 0.34, 0.28, 0.42)
	for side in [-1.0, 1.0]:
		var sh := Node3D.new()
		sh.position = Vector3(side * (w * 0.5 + sw * 0.52), 0.0, 0.09)
		sh.rotation.y = side * 0.18
		sh.add_child(_box(Vector3(sw, h - 0.02, 0.07), Vector3.ZERO, shutter_mat, Vector3.ZERO, false))
		sh.add_child(_box(Vector3(sw + 0.02, 0.07, 0.09), Vector3(0.0, h * 0.32, 0.0), timber, Vector3.ZERO, false))
		sh.add_child(_box(Vector3(sw + 0.02, 0.07, 0.09), Vector3(0.0, -h * 0.32, 0.0), timber, Vector3.ZERO, false))
		win.add_child(sh)
	# 窗台木花箱与多簇鲜花
	if with_flowerbox:
		var fb_y := -h * 0.5 - 0.22
		win.add_child(_box(Vector3(w + 0.04, 0.22, 0.26), Vector3(0.0, fb_y, 0.16), wood_light, Vector3.ZERO, false))
		win.add_child(_box(Vector3(w - 0.06, 0.16, 0.20), Vector3(0.0, fb_y + 0.13, 0.16), leaf_mat, Vector3.ZERO, false))
		for fi in range(3):
			var fx := -w * 0.30 + float(fi) * (w * 0.30)
			var fmat := flower_a if (fi % 2 == 0) else flower_b
			win.add_child(_sphere(0.11, 0.10, Vector3(fx, fb_y + 0.22, 0.18), fmat, 6, false))


static func _add_pitched_roof(
	parent: Node3D,
	w: float,
	d: float,
	ridge_h: float,
	eave_y: float,
	roof_mat: Material,
	timber: Material,
	wall_mat: Material,
	overhang: float = 0.55
) -> void:
	## 精细双坡屋顶：山墙三角墙面 + 深挑檐双坡瓦面 + 屋脊木梁 + 檐口封板 + 屋檐木椽
	# 山墙填充三角（前后两端）
	parent.add_child(_prism(Vector3(w, ridge_h, d - 0.06), Vector3(0.0, eave_y + ridge_h * 0.5, 0.0), wall_mat, Vector3.ZERO, true))
	# 左右双坡厚瓦板（带出挑檐口）
	var half_w := w * 0.5 + overhang
	var slope_len := sqrt(half_w * half_w + ridge_h * ridge_h) + 0.18
	var pitch := atan2(ridge_h, half_w)
	var mid_x := half_w * 0.5
	var mid_y := eave_y + ridge_h * 0.5 + 0.08
	var roof_d := d + overhang * 2.0
	parent.add_child(_box(Vector3(slope_len, 0.22, roof_d), Vector3(-mid_x, mid_y, 0.0), roof_mat, Vector3(0.0, 0.0, pitch), true))
	parent.add_child(_box(Vector3(slope_len, 0.22, roof_d), Vector3(mid_x, mid_y, 0.0), roof_mat, Vector3(0.0, 0.0, -pitch), true))
	# 屋脊木梁 + 两侧檐口挑梁
	parent.add_child(_box(Vector3(0.28, 0.26, roof_d + 0.24), Vector3(0.0, eave_y + ridge_h + 0.16, 0.0), timber, Vector3.ZERO, false))
	for sx in [-1.0, 1.0]:
		parent.add_child(_box(Vector3(0.16, 0.22, roof_d + 0.08), Vector3(sx * (half_w - 0.04), eave_y + 0.02, 0.0), timber, Vector3.ZERO, false))
	# 山墙屋檐斜封木条（营造精致的木骨屋檐轮廓）
	for gz in [-roof_d * 0.5 + 0.05, roof_d * 0.5 - 0.05]:
		parent.add_child(_box(Vector3(slope_len + 0.06, 0.18, 0.12), Vector3(-mid_x, mid_y - 0.04, gz), timber, Vector3(0.0, 0.0, pitch), false))
		parent.add_child(_box(Vector3(slope_len + 0.06, 0.18, 0.12), Vector3(mid_x, mid_y - 0.04, gz), timber, Vector3(0.0, 0.0, -pitch), false))


static func _add_dormer(parent: Node3D, pos: Vector3, facing_yaw: float, wall_mat: Material, roof_mat: Material, timber: Material, win_recess: Material, win_glow: Material) -> void:
	## 屋顶阁楼老虎窗（瞬间提升欧式/吉卜力城镇建筑细节度）
	var dm := Node3D.new()
	dm.position = pos
	dm.rotation.y = facing_yaw
	parent.add_child(dm)
	dm.add_child(_box(Vector3(1.45, 1.25, 1.35), Vector3(0.0, 0.62, 0.0), wall_mat, Vector3.ZERO, false))
	dm.add_child(_prism(Vector3(1.80, 0.85, 1.65), Vector3(0.0, 1.62, 0.04), roof_mat, Vector3.ZERO, false))
	dm.add_child(_box(Vector3(0.14, 0.14, 1.72), Vector3(0.0, 2.02, 0.04), timber, Vector3.ZERO, false))
	dm.add_child(_box(Vector3(0.84, 0.82, 0.10), Vector3(0.0, 0.68, 0.66), win_recess, Vector3.ZERO, false))
	dm.add_child(_box(Vector3(0.68, 0.66, 0.08), Vector3(0.0, 0.68, 0.69), win_glow, Vector3.ZERO, false))
	dm.add_child(_box(Vector3(0.05, 0.68, 0.10), Vector3(0.0, 0.68, 0.70), timber, Vector3.ZERO, false))
	dm.add_child(_box(Vector3(0.70, 0.05, 0.10), Vector3(0.0, 0.68, 0.70), timber, Vector3.ZERO, false))


static func build_town(registry: AssetRegistry) -> Node3D:
	## 大型彩铅绘本风山坡集镇（34×30m 鹅卵石广场、石拱镇门、二层木骨旅店、12.5m 大钟楼、
	## 手工面包房、草药铺、木工铁匠廊、高台错落远景民居、双层石喷泉、4 座集市摊、露天咖啡座、暖灯串与真实绿植）
	var root := Node3D.new()
	root.name = "PastoralMarketTown"

	# 统一低饱和暖意吉卜力/彩铅绘本调色板（手绘石板缝纹理 + 暖棕描边）
	var plaza_cobble := _make_cobble_mat(registry, Color(0.96, 0.93, 0.88), Vector3(0.42, 0.42, 0.42))
	var plaza_dark := _make_cobble_mat(registry, Color(0.78, 0.75, 0.70), Vector3(0.52, 0.52, 0.52))
	var plaza_warm := _make_cobble_mat(registry, Color(1.00, 0.96, 0.88), Vector3(0.46, 0.46, 0.46))
	var earth_skirt := _town_mat(registry, Color(0.56, 0.49, 0.39), 0.98, 0.55, 0.30, false)

	var wall_cream := _town_mat(registry, Color(0.93, 0.89, 0.80), 0.92, 0.48, 0.32, false)
	var wall_ochre := _town_mat(registry, Color(0.88, 0.79, 0.64), 0.92, 0.48, 0.32, false)
	var wall_sage := _town_mat(registry, Color(0.82, 0.84, 0.75), 0.93, 0.48, 0.32, false)
	var wall_rose := _town_mat(registry, Color(0.89, 0.81, 0.75), 0.92, 0.48, 0.30, false)

	var roof_terra := _town_mat(registry, Color(0.66, 0.35, 0.25), 0.90, 0.85, 0.40, false)
	var roof_slate := _town_mat(registry, Color(0.32, 0.38, 0.46), 0.90, 0.85, 0.38, false)
	var roof_cedar := _town_mat(registry, Color(0.52, 0.38, 0.27), 0.92, 0.88, 0.38, true)

	var timber := _town_mat(registry, Color(0.30, 0.21, 0.15), 0.93, 0.85, 0.36, true)
	var wood_warm := _town_mat(registry, Color(0.56, 0.41, 0.27), 0.90, 0.78, 0.34, true)
	var stone_wall := _town_mat(registry, Color(0.56, 0.53, 0.48), 0.95, 0.76, 0.38, false)
	var stone_light := _town_mat(registry, Color(0.70, 0.67, 0.60), 0.94, 0.72, 0.34, false)
	var iron_dark := _town_mat(registry, Color(0.20, 0.21, 0.24), 0.78, 0.90, 0.20, false)

	var shutter_slate := _town_mat(registry, Color(0.31, 0.43, 0.52), 0.90, 0.85, 0.28, true)
	var shutter_olive := _town_mat(registry, Color(0.35, 0.46, 0.34), 0.90, 0.85, 0.28, true)
	var win_recess := _town_mat(registry, Color(0.16, 0.18, 0.25), 0.92, 0.90, 0.20, false)
	var win_glow := _make_glow_mat(Color(1.0, 0.86, 0.54), 1.35)
	var lantern_glow := _make_glow_mat(Color(1.0, 0.84, 0.48), 2.35)
	var clock_face := _town_mat(registry, Color(0.95, 0.92, 0.84), 0.88, 0.50, 0.16, false)
	var gold_trim := _town_mat(registry, Color(0.78, 0.62, 0.28), 0.62, 0.80, 0.20, false)

	var linen_cream := _town_mat(registry, Color(0.92, 0.88, 0.78), 0.92, 0.80, 0.26, false)
	var linen_crimson := _town_mat(registry, Color(0.68, 0.30, 0.25), 0.91, 0.80, 0.28, false)
	var linen_ochre := _town_mat(registry, Color(0.80, 0.63, 0.30), 0.91, 0.80, 0.28, false)
	var linen_sage := _town_mat(registry, Color(0.36, 0.50, 0.39), 0.91, 0.80, 0.28, false)
	var leaf_box := _town_mat(registry, Color(0.28, 0.46, 0.24), 0.92, 0.90, 0.30, false)
	var flower_coral := _town_mat(registry, Color(0.86, 0.42, 0.36), 0.88, 0.90, 0.20, false)
	var flower_gold := _town_mat(registry, Color(0.92, 0.76, 0.34), 0.88, 0.90, 0.20, false)

	var fountain_water: Material = null
	if registry != null and registry.water_shader != null:
		var wm := ShaderMaterial.new()
		wm.shader = registry.water_shader
		if registry.tex_water_wash != null:
			wm.set_shader_parameter("water_horiz_tex", registry.tex_water_wash)
		wm.set_shader_parameter("flow_speed", 0.38)
		fountain_water = wm
	else:
		fountain_water = registry.make_flat_mat(Color(0.28, 0.56, 0.64), 0.25)

	# =========================================================================
	# 1. 大尺度鹅卵石集镇广场地基（34×30m，带有机石板路径、双环喷泉广场与后景高台）
	# =========================================================================
	root.add_child(_box(Vector3(36.0, 2.8, 32.0), Vector3(7.0, -1.35, -1.0), earth_skirt, Vector3.ZERO, false))
	root.add_child(_box(Vector3(33.5, 0.24, 29.5), Vector3(7.0, 0.08, -1.0), plaza_cobble, Vector3.ZERO, false))
	# 中心喷泉放射石板圆环
	var plaza_c := Vector3(4.2, 0.20, -0.4)
	root.add_child(_cyl(5.2, 5.3, 0.06, plaza_c, plaza_dark, 24, Vector3.ZERO, false))
	root.add_child(_cyl(4.55, 4.55, 0.07, plaza_c + Vector3(0.0, 0.006, 0.0), plaza_warm, 24, Vector3.ZERO, false))
	root.add_child(_cyl(3.2, 3.2, 0.08, plaza_c + Vector3(0.0, 0.012, 0.0), plaza_dark, 24, Vector3.ZERO, false))
	# 十字石板主干道（镇门→喷泉→面包房 / 旅店→喷泉→工坊）
	root.add_child(_box(Vector3(16.5, 0.06, 2.8), Vector3(-0.2, 0.21, 0.8), plaza_warm, Vector3(0.0, 0.14, 0.0), false))
	root.add_child(_box(Vector3(2.9, 0.06, 17.0), Vector3(4.8, 0.21, -0.8), plaza_warm, Vector3.ZERO, false))
	# 入口外侧整齐缓坡迎宾石阶与圆润踏步石（自然过渡土路，不再穿插边条）
	root.add_child(_box(Vector3(1.5, 0.16, 4.4), Vector3(-9.75, 0.08, 2.0), plaza_warm, Vector3.ZERO, false))
	root.add_child(_box(Vector3(1.2, 0.10, 3.8), Vector3(-10.85, 0.04, 2.0), plaza_dark, Vector3.ZERO, false))
	for pi in range(4):
		var px := -11.9 - float(pi) * 0.95
		var pz := 2.0 + sin(float(pi) * 1.1) * 0.45
		var step_sz := Vector3(0.85, 0.07, 1.25 - float(pi) * 0.08)
		root.add_child(_box(step_sz, Vector3(px, 0.025, pz), plaza_warm if pi % 2 == 0 else plaza_dark, Vector3(0.0, float(pi) * 0.12 - 0.18, 0.0), false))
	# 北侧与东北侧高台石砌挡土墙（让后排建筑居高临下，形成真正山坡小镇天际线）
	root.add_child(_box(Vector3(26.0, 2.1, 8.5), Vector3(8.5, 0.95, -14.8), stone_wall, Vector3.ZERO, true))
	root.add_child(_box(Vector3(26.4, 0.20, 8.8), Vector3(8.5, 2.02, -14.8), stone_light, Vector3.ZERO, false))

	# =========================================================================
	# 2. 石木拱门镇门牌坊（-X 入口，气派石柱 + 拱形木梁 + 瓦檐 + 双暖灯）
	# =========================================================================
	var gate := Node3D.new()
	gate.position = Vector3(-8.8, 0.18, 2.0)
	gate.rotation.y = PI * 0.5
	for sx: float in [-2.65, 2.65]:
		gate.add_child(_box(Vector3(0.95, 1.55, 0.95), Vector3(sx, 0.78, 0.0), stone_wall))
		gate.add_child(_box(Vector3(1.08, 0.18, 1.08), Vector3(sx, 1.58, 0.0), stone_light, Vector3.ZERO, false))
		gate.add_child(_box(Vector3(0.38, 3.25, 0.38), Vector3(sx, 3.10, 0.0), timber))
		# 门柱斜撑木托架
		gate.add_child(_box(Vector3(0.22, 1.15, 0.22), Vector3(sx + (-0.42 if sx > 0.0 else 0.42), 3.95, 0.0), timber, Vector3(0.0, 0.0, 0.65 if sx > 0.0 else -0.65), false))
		# 铁艺挑臂暖灯
		var arm_x: float = sx + (-0.42 if sx > 0.0 else 0.42)
		gate.add_child(_box(Vector3(0.68, 0.07, 0.07), Vector3(arm_x, 3.35, 0.0), iron_dark, Vector3.ZERO, false))
		gate.add_child(_box(Vector3(0.24, 0.34, 0.24), Vector3(sx + (-0.64 if sx > 0.0 else 0.64), 3.08, 0.0), lantern_glow, Vector3.ZERO, false))
	gate.add_child(_box(Vector3(6.4, 0.34, 0.46), Vector3(0.0, 4.55, 0.0), timber))
	gate.add_child(_box(Vector3(3.1, 0.76, 0.16), Vector3(0.0, 4.02, 0.18), wood_warm, Vector3.ZERO, false))
	gate.add_child(_box(Vector3(3.26, 0.10, 0.20), Vector3(0.0, 4.40, 0.18), timber, Vector3.ZERO, false))
	gate.add_child(_box(Vector3(3.26, 0.10, 0.20), Vector3(0.0, 3.64, 0.18), timber, Vector3.ZERO, false))
	_add_pitched_roof(gate, 6.2, 1.4, 1.05, 4.72, roof_terra, timber, wall_cream, 0.45)
	root.add_child(gate)

	# =========================================================================
	# 3. 核心主角建筑：二层半木骨旅店《麦穗与炉火》（带斜撑木骨、双老虎窗、木阳台、挑檐门廊与石烟囱）
	# =========================================================================
	var inn := _build_grand_inn(
		wall_cream, roof_terra, timber, wood_warm, stone_wall, stone_light,
		win_glow, lantern_glow, shutter_slate, win_recess, iron_dark, leaf_box, flower_coral, flower_gold
	)
	inn.position = Vector3(5.8, 0.18, -10.8)
	inn.rotation.y = 0.06
	root.add_child(inn)

	# =========================================================================
	# 4. 地标建筑：12.5m 绘本大钟楼与公会石厅（带大钟面、指针、开放钟亭、青灰尖顶与风向标）
	# =========================================================================
	var tower := _build_clocktower(
		wall_cream, roof_slate, timber, wood_warm, stone_wall, stone_light,
		clock_face, gold_trim, win_recess, win_glow, shutter_slate, iron_dark
	)
	tower.position = Vector3(-3.4, 0.18, -10.2)
	tower.rotation.y = 0.24
	root.add_child(tower)

	# =========================================================================
	# 5. 东侧手工面包房与阁楼商铺（暖赭灰泥 + 杉木瓦顶 + 老虎窗 + 红白条纹遮阳棚 + 门前烤炉烟囱）
	# =========================================================================
	var bakery := _build_detailed_cottage(
		Vector3(6.4, 3.3, 5.0), wall_ochre, roof_cedar, timber, wood_warm, stone_wall, stone_light,
		win_glow, shutter_olive, win_recess, leaf_box, flower_coral, flower_gold, true
	)
	bakery.position = Vector3(15.6, 0.18, -4.4)
	bakery.rotation.y = -PI * 0.46
	# 门前条纹遮阳棚 + 面包陈列台
	for ai in range(6):
		var amat := linen_crimson if (ai % 2 == 0) else linen_cream
		bakery.add_child(_box(Vector3(0.84, 0.10, 1.85), Vector3(-2.10 + float(ai) * 0.84, 2.48, 3.25), amat, Vector3(0.24, 0.0, 0.0), false))
	for sx in [-2.3, 2.3]:
		bakery.add_child(_cyl(0.08, 0.09, 2.28, Vector3(sx, 1.14, 3.95), timber, 6))
	bakery.add_child(_box(Vector3(0.95, 2.4, 0.95), Vector3(2.2, 4.9, -1.2), stone_wall))
	bakery.add_child(_box(Vector3(1.12, 0.18, 1.12), Vector3(2.2, 6.15, -1.2), stone_light, Vector3.ZERO, false))
	root.add_child(bakery)

	# =========================================================================
	# 6. 东南侧草药花艺铺（鼠尾草灰泥 + 青灰坡顶 + 四面花窗彻底告别空白墙面）
	# =========================================================================
	var herbal := _build_detailed_cottage(
		Vector3(5.8, 3.1, 4.6), wall_sage, roof_slate, timber, wood_warm, stone_wall, stone_light,
		win_glow, shutter_slate, win_recess, leaf_box, flower_gold, flower_coral, true
	)
	herbal.position = Vector3(14.8, 0.18, 5.4)
	herbal.rotation.y = -PI * 0.68
	for ai in range(5):
		var amat := linen_sage if (ai % 2 == 0) else linen_cream
		herbal.add_child(_box(Vector3(0.82, 0.10, 1.55), Vector3(-1.64 + float(ai) * 0.82, 2.38, 2.95), amat, Vector3(0.22, 0.0, 0.0), false))
	root.add_child(herbal)

	# =========================================================================
	# 7. 南侧木工/杂货敞廊工坊（木柱敞廊 + 瓦顶 + 货箱木桶 + 铁砧微光）
	# =========================================================================
	var workshop := _build_detailed_cottage(
		Vector3(6.2, 3.0, 4.6), wall_rose, roof_terra, timber, wood_warm, stone_wall, stone_light,
		win_glow, shutter_olive, win_recess, leaf_box, flower_coral, flower_gold, false
	)
	workshop.position = Vector3(5.4, 0.18, 10.6)
	workshop.rotation.y = PI * 0.96
	# 面向广场的敞廊檐棚
	workshop.add_child(_box(Vector3(5.6, 0.16, 2.1), Vector3(0.0, 2.55, 3.2), roof_cedar, Vector3(0.22, 0.0, 0.0), true))
	for px in [-2.4, 0.0, 2.4]:
		workshop.add_child(_cyl(0.09, 0.11, 2.35, Vector3(px, 1.18, 4.05), timber, 7))
	workshop.add_child(_box(Vector3(1.15, 0.55, 0.72), Vector3(-1.3, 0.28, 3.25), wood_warm, Vector3.ZERO, false))
	workshop.add_child(_cyl(0.28, 0.26, 0.74, Vector3(1.4, 0.37, 3.20), timber, 8, Vector3.ZERO, false))
	root.add_child(workshop)

	# =========================================================================
	# 8. 后排高台错落山坡民居（形成多层起伏天际线，让集镇真正“大而深”）
	# =========================================================================
	var upper_r := _build_detailed_cottage(
		Vector3(5.6, 3.0, 4.4), wall_cream, roof_terra, timber, wood_warm, stone_wall, stone_light,
		win_glow, shutter_slate, win_recess, leaf_box, flower_gold, flower_coral, false
	)
	upper_r.position = Vector3(14.6, 2.12, -14.4)
	upper_r.rotation.y = -0.24
	root.add_child(upper_r)

	var upper_l := _build_detailed_cottage(
		Vector3(5.2, 2.9, 4.2), wall_ochre, roof_cedar, timber, wood_warm, stone_wall, stone_light,
		win_glow, shutter_olive, win_recess, leaf_box, flower_coral, flower_gold, false
	)
	upper_l.position = Vector3(-5.8, 2.12, -15.0)
	upper_l.rotation.y = 0.32
	root.add_child(upper_l)

	# =========================================================================
	# 9. 广场视觉核心：双层雕石流水喷泉（替代粗糙小水井，带坐沿与手绘水纹）
	# =========================================================================
	var fountain := Node3D.new()
	fountain.name = "PlazaFountain"
	fountain.position = plaza_c + Vector3(0.0, 0.04, 0.0)
	# 八角/多边大水池外缘 + 坐台檐口 + 水面
	fountain.add_child(_cyl(2.15, 2.28, 0.68, Vector3(0.0, 0.34, 0.0), stone_wall, 12))
	fountain.add_child(_cyl(2.28, 2.22, 0.14, Vector3(0.0, 0.70, 0.0), stone_light, 12, Vector3.ZERO, false))
	fountain.add_child(_cyl(1.82, 1.82, 0.56, Vector3(0.0, 0.36, 0.0), fountain_water, 12, Vector3.ZERO, false))
	# 中央石柱 + 上层小水盘 + 顶部喷水石饰
	fountain.add_child(_cyl(0.36, 0.52, 1.45, Vector3(0.0, 0.95, 0.0), stone_wall, 10))
	fountain.add_child(_cyl(0.95, 0.42, 0.34, Vector3(0.0, 1.62, 0.0), stone_light, 12))
	fountain.add_child(_cyl(0.82, 0.82, 0.14, Vector3(0.0, 1.76, 0.0), fountain_water, 12, Vector3.ZERO, false))
	fountain.add_child(_cyl(0.18, 0.28, 0.72, Vector3(0.0, 2.08, 0.0), stone_light, 8))
	fountain.add_child(_sphere(0.22, 0.26, Vector3(0.0, 2.48, 0.0), gold_trim, 8, false))
	root.add_child(fountain)

	# =========================================================================
	# 10. 四座精致集市帆布摊位 + 露天咖啡木桌椅（满满市集烟火气）
	# =========================================================================
	var stall_configs: Array = [
		{"pos": Vector3(-2.4, 0.18, -3.2), "rot": 0.42, "col": linen_ochre},
		{"pos": Vector3(-2.2, 0.18, 6.2), "rot": 2.38, "col": linen_sage},
		{"pos": Vector3(9.4, 0.18, -3.4), "rot": -1.18, "col": linen_crimson},
		{"pos": Vector3(9.2, 0.18, 4.6), "rot": -2.18, "col": linen_ochre},
	]
	for cfg_v in stall_configs:
		var cfg: Dictionary = cfg_v
		var st := _build_market_stall(timber, wood_warm, cfg["col"] as Material, linen_cream, flower_coral, flower_gold, leaf_box, shutter_slate)
		st.position = cfg["pos"] as Vector3
		st.rotation.y = float(cfg["rot"])
		root.add_child(st)

	# 喷泉旁两组露天咖啡圆桌与木椅（桌心摆暖光小蜡烛）
	for tpos in [Vector3(1.2, 0.18, 3.8), Vector3(7.4, 0.18, 0.6)]:
		var tbl := Node3D.new()
		tbl.position = tpos
		tbl.add_child(_cyl(0.58, 0.58, 0.08, Vector3(0.0, 0.74, 0.0), wood_warm, 10))
		tbl.add_child(_cyl(0.08, 0.14, 0.72, Vector3(0.0, 0.36, 0.0), timber, 8, Vector3.ZERO, false))
		tbl.add_child(_cyl(0.06, 0.06, 0.14, Vector3(0.0, 0.84, 0.0), lantern_glow, 6, Vector3.ZERO, false))
		for ci in range(3):
			var cang := float(ci) * (TAU / 3.0) + 0.4
			var cx := cos(cang) * 0.92
			var cz := sin(cang) * 0.92
			var chair := Node3D.new()
			chair.position = Vector3(cx, 0.0, cz)
			chair.rotation.y = -cang - PI * 0.5
			chair.add_child(_box(Vector3(0.42, 0.06, 0.42), Vector3(0.0, 0.44, 0.0), wood_warm, Vector3.ZERO, false))
			chair.add_child(_box(Vector3(0.42, 0.42, 0.06), Vector3(0.0, 0.66, -0.18), timber, Vector3.ZERO, false))
			chair.add_child(_cyl(0.04, 0.05, 0.44, Vector3(-0.16, 0.22, -0.16), timber, 5, Vector3.ZERO, false))
			chair.add_child(_cyl(0.04, 0.05, 0.44, Vector3(0.16, 0.22, 0.16), timber, 5, Vector3.ZERO, false))
			tbl.add_child(chair)
		root.add_child(tbl)

	# 精致手绘木质市集板车（辐条木轮 + 铁箍轮毂 + 格栅护栏 + 车把 + 麻袋货箱与鲜果）
	var cart := _build_detailed_cart(timber, wood_warm, iron_dark, linen_cream, linen_ochre, linen_crimson, flower_coral, flower_gold)
	cart.position = Vector3(-4.8, 0.18, 7.6)
	cart.rotation.y = 0.55
	root.add_child(cart)

	# =========================================================================
	# 11. 氛围核心：悬链暖黄灯串 + 4 盏铁艺路灯与暖光 OmniLight3D
	# =========================================================================
	var garland_spans: Array = [
		[Vector3(-8.4, 4.4, 2.0), Vector3(2.2, 4.6, -7.2)],
		[Vector3(-2.6, 5.2, -7.6), Vector3(12.2, 4.2, -3.2)],
		[Vector3(-8.4, 4.2, 2.0), Vector3(4.6, 3.9, 8.2)],
		[Vector3(12.2, 4.0, -3.2), Vector3(11.8, 3.8, 4.6)],
	]
	for gs_v in garland_spans:
		var gs: Array = gs_v
		var p_a: Vector3 = gs[0]
		var p_b: Vector3 = gs[1]
		var segs := 10
		var prev_pt := p_a
		for si in range(segs):
			var t_end := float(si + 1) / float(segs)
			var next_pt := p_a.lerp(p_b, t_end) + Vector3(0.0, -sin(t_end * PI) * 0.85, 0.0)
			var cord_mid := (prev_pt + next_pt) * 0.5
			var cord_vec := next_pt - prev_pt
			var cord_len := cord_vec.length()
			if cord_len > 0.01:
				var cord := _cyl(0.020, 0.020, cord_len + 0.03, cord_mid, iron_dark, 5, Vector3.ZERO, false)
				var up_dir := cord_vec.normalized()
				var ref_v := Vector3.RIGHT if absf(up_dir.dot(Vector3.UP)) > 0.95 else Vector3.UP
				var right_v := ref_v.cross(up_dir).normalized()
				var fwd_v := up_dir.cross(right_v).normalized()
				cord.basis = Basis(right_v, up_dir, fwd_v)
				root.add_child(cord)
			# 交替挂暖光灯泡与柔和米白/暖赭小布旗
			if si % 2 == 0:
				root.add_child(_sphere(0.11, 0.14, cord_mid + Vector3(0.0, -0.14, 0.0), lantern_glow, 6, false))
			else:
				var dir := (p_b - p_a).normalized()
				var fyaw := atan2(dir.x, dir.z)
				var fmat := linen_cream if (si % 4 == 1) else linen_ochre
				root.add_child(_prism(Vector3(0.28, 0.34, 0.04), cord_mid + Vector3(0.0, -0.20, 0.0), fmat, Vector3(PI, fyaw + PI * 0.5, 0.0), false))
			prev_pt = next_pt

	# 4 盏铁艺曲臂路灯 + 真实暖色照明池（赋予整座小镇电影级温暖氛围感）
	var lamp_spots: Array[Vector3] = [
		Vector3(-5.2, 0.18, -2.0),
		Vector3(0.8, 0.18, -5.8),
		Vector3(9.6, 0.18, 0.8),
		Vector3(1.2, 0.18, 7.6),
	]
	for lpos in lamp_spots:
		var lamp := Node3D.new()
		lamp.position = lpos
		lamp.add_child(_cyl(0.14, 0.22, 0.45, Vector3(0.0, 0.22, 0.0), stone_wall, 8, Vector3.ZERO, false))
		lamp.add_child(_cyl(0.06, 0.09, 3.65, Vector3(0.0, 2.05, 0.0), iron_dark, 6))
		lamp.add_child(_box(Vector3(0.68, 0.07, 0.07), Vector3(0.28, 3.80, 0.0), iron_dark, Vector3.ZERO, false))
		lamp.add_child(_box(Vector3(0.26, 0.36, 0.26), Vector3(0.56, 3.55, 0.0), lantern_glow, Vector3.ZERO, false))
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.79, 0.46)
		light.light_energy = 2.15
		light.omni_range = 15.5
		light.position = Vector3(0.56, 3.50, 0.0)
		lamp.add_child(light)
		root.add_child(lamp)

	# =========================================================================
	# 12. 广场低矮错落石墙 + 真实手绘庭院树、灌木与花坛（彻底替代丑陋绿色塑料球！）
	# =========================================================================
	for wseg in [
		[Vector3(0.48, 0.68, 7.4), Vector3(-8.8, 0.52, -4.6)],
		[Vector3(0.48, 0.68, 6.2), Vector3(-8.8, 0.52, 8.2)],
		[Vector3(12.2, 0.68, 0.48), Vector3(-2.6, 0.52, 11.4)],
	]:
		var ws: Array = wseg
		root.add_child(_box(ws[0] as Vector3, ws[1] as Vector3, stone_wall, Vector3.ZERO, false))
		var cap_sz: Vector3 = (ws[0] as Vector3) + Vector3(0.12, -0.54, 0.12)
		var cap_pos: Vector3 = (ws[1] as Vector3) + Vector3(0.0, 0.36, 0.0)
		root.add_child(_box(cap_sz, cap_pos, stone_light, Vector3.ZERO, false))

	# 2 座石砌庭院大花坛 + 真实手绘阔叶树（如果 GLB 存在则直接加载真实手绘树与灌木野花）
	var tree_planter_spots: Array[Vector3] = [
		Vector3(-6.2, 0.18, -5.8),
		Vector3(12.8, 0.18, 9.8),
	]
	for tp_idx in range(tree_planter_spots.size()):
		var tp := tree_planter_spots[tp_idx]
		var pl := Node3D.new()
		pl.position = tp
		pl.add_child(_cyl(1.38, 1.48, 0.52, Vector3(0.0, 0.26, 0.0), stone_wall, 10, Vector3.ZERO, false))
		pl.add_child(_cyl(1.48, 1.44, 0.12, Vector3(0.0, 0.54, 0.0), stone_light, 10, Vector3.ZERO, false))
		pl.add_child(_cyl(1.18, 1.18, 0.48, Vector3(0.0, 0.28, 0.0), earth_skirt, 10, Vector3.ZERO, false))
		var t_glb := registry.instantiate_glb("res://assets/3d/env/env_tree_broadleaf_0%d.glb" % ((tp_idx % 3) + 1))
		if t_glb != null:
			t_glb.position = Vector3(0.0, 0.42, 0.0)
			t_glb.scale = Vector3.ONE * 0.78
			t_glb.rotation.y = float(tp_idx) * 1.9
			pl.add_child(t_glb)
		root.add_child(pl)

	# 广场边角点缀真实手绘灌木、野花丛与木酒桶
	var greenery_spots: Array[Vector3] = [
		Vector3(-9.2, 0.18, -1.6),
		Vector3(-9.2, 0.18, 5.4),
		Vector3(0.6, 0.18, -7.2),
		Vector3(11.4, 0.18, -7.6),
		Vector3(11.8, 0.18, 1.6),
		Vector3(-1.2, 0.18, 9.8),
	]
	for gi in range(greenery_spots.size()):
		var gp := greenery_spots[gi]
		var bush := registry.instantiate_glb("res://assets/3d/env/env_bush_0%d.glb" % ((gi % 4) + 1))
		if bush != null:
			bush.position = gp
			bush.scale = Vector3.ONE * 0.72
			bush.rotation.y = float(gi) * 1.35
			root.add_child(bush)
		var flw := registry.instantiate_glb("res://assets/3d/env/env_wildflower_0%d.glb" % ((gi % 4) + 1))
		if flw != null:
			flw.position = gp + Vector3(0.55, 0.0, 0.35)
			flw.scale = Vector3.ONE * 0.95
			root.add_child(flw)
		if gi % 2 == 0:
			root.add_child(_cyl(0.28, 0.25, 0.72, gp + Vector3(-0.48, 0.36, -0.35), wood_warm, 8, Vector3.ZERO, false))

	# =========================================================================
	# 13. 写入城镇随机 NPC 活动锚点元数据（供 RoadStreamer 自动生成 8~10 位鲜活镇民）
	# =========================================================================
	var npc_slots: Array = [
		# 3 位集市摊主（稳稳站在摊位后方面朝广场，CharacterRigView 朝向为 -Z）
		{"role": "vendor", "pos": Vector3(-3.1, 0.20, -3.9), "yaw": -2.01},
		{"role": "vendor", "pos": Vector3(-1.25, 0.20, 7.45), "yaw": -0.66},
		{"role": "vendor", "pos": Vector3(10.3, 0.20, -3.0), "yaw": 1.97},
		# 2 位在喷泉/咖啡座旁面对面闲聊的镇民
		{"role": "chat", "pos": Vector3(0.6, 0.20, 2.3), "yaw": -1.65},
		{"role": "chat", "pos": Vector3(1.8, 0.20, 2.4), "yaw": 1.49},
		# 2 位在旅店门廊前面对面闲聊的旅人/镇民
		{"role": "chat", "pos": Vector3(4.2, 0.20, -6.4), "yaw": -1.72},
		{"role": "chat", "pos": Vector3(5.5, 0.20, -6.2), "yaw": 1.42},
	]
	var walk_waypoints: Array[Vector3] = [
		Vector3(-6.4, 0.20, 2.0),
		Vector3(-1.4, 0.20, 1.2),
		Vector3(0.4, 0.20, -2.6),
		Vector3(4.2, 0.20, -5.0),
		Vector3(8.4, 0.20, -1.8),
		Vector3(8.6, 0.20, 2.6),
		Vector3(4.4, 0.20, 5.8),
		Vector3(-0.8, 0.20, 4.4),
	]
	root.set_meta("town_npc_slots", npc_slots)
	root.set_meta("town_walk_waypoints", walk_waypoints)

	return root


static func _build_grand_inn(
	wall_mat: Material,
	roof_mat: Material,
	timber: Material,
	wood_warm: Material,
	stone: Material,
	stone_light: Material,
	win_glow: Material,
	lantern_glow: Material,
	shutter_mat: Material,
	win_recess: Material,
	iron_dark: Material,
	leaf_mat: Material,
	flower_a: Material,
	flower_b: Material
) -> Node3D:
	var inn := Node3D.new()
	inn.name = "GrandTimberInn"
	# 1. 石砌基座 + 一层 + 二层悬挑木骨主体
	inn.add_child(_box(Vector3(10.6, 0.95, 7.2), Vector3(0.0, 0.48, 0.0), stone))
	inn.add_child(_box(Vector3(10.8, 0.14, 7.4), Vector3(0.0, 0.98, 0.0), stone_light, Vector3.ZERO, false))
	inn.add_child(_box(Vector3(10.0, 2.8, 6.6), Vector3(0.0, 2.38, 0.0), wall_mat))
	inn.add_child(_box(Vector3(10.8, 2.8, 7.3), Vector3(0.0, 5.18, 0.0), wall_mat))

	# 2. 半木骨框架（立柱 + 横梁 + 标志性斜撑木骨！）
	for sx in [-5.32, -2.65, 0.0, 2.65, 5.32]:
		inn.add_child(_box(Vector3(0.24, 5.6, 0.24), Vector3(sx, 3.78, 3.60), timber))
		inn.add_child(_box(Vector3(0.24, 5.6, 0.24), Vector3(sx, 3.78, -3.60), timber))
	inn.add_child(_box(Vector3(11.0, 0.28, 7.55), Vector3(0.0, 3.78, 0.0), timber))
	inn.add_child(_box(Vector3(11.0, 0.28, 7.55), Vector3(0.0, 6.56, 0.0), timber))
	# 二层左右斜撑木骨
	for sx in [-4.0, 4.0]:
		inn.add_child(_box(Vector3(0.18, 2.9, 0.18), Vector3(sx, 5.18, 3.64), timber, Vector3(0.0, 0.0, 0.58 if sx < 0 else -0.58), false))

	# 3. 精细双坡大屋顶 + 双阁楼老虎窗 + 阶梯石烟囱
	_add_pitched_roof(inn, 10.8, 7.3, 3.2, 6.62, roof_mat, timber, wall_mat, 0.65)
	_add_dormer(inn, Vector3(-2.6, 7.35, 2.35), 0.0, wall_mat, roof_mat, timber, win_recess, win_glow)
	_add_dormer(inn, Vector3(2.6, 7.35, 2.35), 0.0, wall_mat, roof_mat, timber, win_recess, win_glow)
	inn.add_child(_box(Vector3(1.10, 3.0, 1.10), Vector3(3.4, 8.6, -1.6), stone))
	inn.add_child(_box(Vector3(1.28, 0.22, 1.28), Vector3(3.4, 10.12, -1.6), stone_light, Vector3.ZERO, false))

	# 4. 正门门廊台阶 + 拱梁挑檐 + 悬挑铁艺旅店招牌灯
	inn.add_child(_box(Vector3(3.0, 0.44, 1.85), Vector3(0.0, 0.22, 4.15), stone_light))
	inn.add_child(_box(Vector3(1.55, 2.35, 0.16), Vector3(0.0, 1.75, 3.36), timber))
	inn.add_child(_box(Vector3(3.9, 0.16, 2.05), Vector3(0.0, 3.38, 4.25), roof_mat, Vector3(0.22, 0.0, 0.0)))
	for px in [-1.65, 1.65]:
		inn.add_child(_cyl(0.10, 0.11, 2.95, Vector3(px, 1.85, 5.05), timber, 7))
	inn.add_child(_box(Vector3(1.35, 0.07, 0.07), Vector3(2.45, 3.55, 4.15), iron_dark, Vector3.ZERO, false))
	inn.add_child(_box(Vector3(1.15, 0.68, 0.10), Vector3(2.65, 3.12, 4.15), wood_warm, Vector3.ZERO, false))
	inn.add_child(_box(Vector3(0.24, 0.34, 0.24), Vector3(-1.65, 2.75, 5.05), lantern_glow, Vector3.ZERO, false))

	# 5. 一二层精细花格窗 + 百叶窗 + 鲜花箱 + 二层木阳台
	for wx in [-3.4, 3.4]:
		_add_detailed_window(inn, Vector3(wx, 2.38, 3.32), 1.32, 1.32, 0.0, timber, wood_warm, shutter_mat, win_recess, win_glow, leaf_mat, flower_a, flower_b, true)
	for wx in [-3.4, 0.0, 3.4]:
		_add_detailed_window(inn, Vector3(wx, 5.18, 3.66), 1.32, 1.42, 0.0, timber, wood_warm, shutter_mat, win_recess, win_glow, leaf_mat, flower_a, flower_b, true)
	# 侧面补窗（消除侧墙单调感）
	for sx in [-5.42, 5.42]:
		var syaw := -PI * 0.5 if sx < 0.0 else PI * 0.5
		_add_detailed_window(inn, Vector3(sx, 5.18, 0.0), 1.24, 1.34, syaw, timber, wood_warm, shutter_mat, win_recess, win_glow, leaf_mat, flower_a, flower_b, true)

	# 二层木阳台
	inn.add_child(_box(Vector3(3.8, 0.16, 1.15), Vector3(0.0, 3.92, 4.18), wood_warm))
	inn.add_child(_box(Vector3(3.8, 0.12, 0.12), Vector3(0.0, 4.78, 4.68), timber, Vector3.ZERO, false))
	for bx in [-1.8, -1.2, -0.6, 0.0, 0.6, 1.2, 1.8]:
		inn.add_child(_box(Vector3(0.08, 0.82, 0.08), Vector3(bx, 4.35, 4.68), timber, Vector3.ZERO, false))
	return inn


static func _build_clocktower(
	wall_mat: Material,
	roof_mat: Material,
	timber: Material,
	wood_warm: Material,
	stone: Material,
	stone_light: Material,
	clock_face: Material,
	gold_trim: Material,
	win_recess: Material,
	win_glow: Material,
	shutter_mat: Material,
	iron_dark: Material
) -> Node3D:
	var tower := Node3D.new()
	tower.name = "TownClockTower"
	# 厚重石砌底座 + 半木骨塔身
	tower.add_child(_box(Vector3(4.2, 2.2, 4.2), Vector3(0.0, 1.1, 0.0), stone))
	tower.add_child(_box(Vector3(4.45, 0.22, 4.45), Vector3(0.0, 2.22, 0.0), stone_light, Vector3.ZERO, false))
	tower.add_child(_box(Vector3(3.6, 5.6, 3.6), Vector3(0.0, 5.05, 0.0), wall_mat))
	for cx in [-1.76, 1.76]:
		for cz in [-1.76, 1.76]:
			tower.add_child(_box(Vector3(0.24, 5.7, 0.24), Vector3(cx, 5.05, cz), timber))
	tower.add_child(_box(Vector3(4.0, 0.24, 4.0), Vector3(0.0, 5.10, 0.0), timber))
	tower.add_child(_box(Vector3(4.2, 0.26, 4.2), Vector3(0.0, 7.86, 0.0), timber))

	# 开放式钟亭（四角木柱 + 中央古铜大钟）
	for cx in [-1.42, 1.42]:
		for cz in [-1.42, 1.42]:
			tower.add_child(_box(Vector3(0.24, 1.75, 0.24), Vector3(cx, 8.75, cz), timber))
	tower.add_child(_cyl(0.30, 0.56, 0.72, Vector3(0.0, 8.85, 0.0), gold_trim, 10, Vector3.ZERO, false))
	# 高耸青灰四角尖顶 + 金色风向标顶饰
	tower.add_child(_cyl(0.10, 3.15, 3.25, Vector3(0.0, 11.20, 0.0), roof_mat, 4, Vector3(0.0, PI * 0.25, 0.0)))
	tower.add_child(_cyl(0.04, 0.05, 1.15, Vector3(0.0, 13.25, 0.0), iron_dark, 6, Vector3.ZERO, false))
	tower.add_child(_sphere(0.18, 0.18, Vector3(0.0, 13.0, 0.0), gold_trim, 8, false))

	# 正面与右侧精致大钟面（厚铜外圈 + 12 整点刻度 + 米白表盘 + 中心铜轴 + 雕花指针）
	for face_cfg in [[Vector3(0.0, 6.45, 1.84), 0.0], [Vector3(1.84, 6.45, 0.0), PI * 0.5]]:
		var fc: Array = face_cfg
		var clk := Node3D.new()
		clk.position = fc[0] as Vector3
		clk.rotation.y = float(fc[1])
		clk.add_child(_cyl(1.04, 1.06, 0.16, Vector3.ZERO, gold_trim, 20, Vector3(PI * 0.5, 0.0, 0.0), false))
		clk.add_child(_cyl(0.90, 0.90, 0.18, Vector3(0.0, 0.0, 0.02), clock_face, 20, Vector3(PI * 0.5, 0.0, 0.0), false))
		clk.add_child(_cyl(0.76, 0.76, 0.19, Vector3(0.0, 0.0, 0.025), gold_trim, 20, Vector3(PI * 0.5, 0.0, 0.0), false))
		clk.add_child(_cyl(0.72, 0.72, 0.20, Vector3(0.0, 0.0, 0.028), clock_face, 20, Vector3(PI * 0.5, 0.0, 0.0), false))
		for hi in range(12):
			var hang: float = float(hi) * (TAU / 12.0)
			var is_qtr: bool = (hi % 3 == 0)
			var tick_len: float = 0.16 if is_qtr else 0.09
			var tick_w: float = 0.065 if is_qtr else 0.04
			var tx: float = sin(hang) * 0.61
			var ty: float = cos(hang) * 0.61
			clk.add_child(_box(Vector3(tick_w, tick_len, 0.04), Vector3(tx, ty, 0.135), iron_dark if is_qtr else gold_trim, Vector3(0.0, 0.0, -hang), false))
		clk.add_child(_box(Vector3(0.065, 0.54, 0.05), Vector3(-0.06, 0.21, 0.155), iron_dark, Vector3(0.0, 0.0, 0.25), false))
		clk.add_child(_box(Vector3(0.075, 0.38, 0.05), Vector3(0.15, 0.04, 0.160), iron_dark, Vector3(0.0, 0.0, -1.25), false))
		clk.add_child(_sphere(0.085, 0.085, Vector3(0.0, 0.0, 0.165), gold_trim, 8, false))
		tower.add_child(clk)

	# 中层暖光窗
	tower.add_child(_box(Vector3(1.06, 1.32, 0.14), Vector3(0.0, 3.70, 1.82), win_recess, Vector3.ZERO, false))
	tower.add_child(_box(Vector3(0.88, 1.12, 0.10), Vector3(0.0, 3.70, 1.86), win_glow, Vector3.ZERO, false))
	tower.add_child(_box(Vector3(0.36, 1.28, 0.09), Vector3(-0.72, 3.70, 1.88), shutter_mat, Vector3(0.0, -0.18, 0.0), false))
	tower.add_child(_box(Vector3(0.36, 1.28, 0.09), Vector3(0.72, 3.70, 1.88), shutter_mat, Vector3(0.0, 0.18, 0.0), false))
	tower.add_child(_box(Vector3(1.25, 1.85, 0.16), Vector3(0.0, 1.10, 2.12), wood_warm, Vector3.ZERO, false))
	return tower


static func _build_detailed_cottage(
	body_size: Vector3,
	wall_mat: Material,
	roof_mat: Material,
	timber: Material,
	wood_warm: Material,
	stone: Material,
	stone_light: Material,
	win_glow: Material,
	shutter_mat: Material,
	win_recess: Material,
	leaf_mat: Material,
	flower_a: Material,
	flower_b: Material,
	add_dormer: bool
) -> Node3D:
	var h := Node3D.new()
	var w := body_size.x
	var hh := body_size.y
	var d := body_size.z
	h.add_child(_box(Vector3(w + 0.40, 0.72, d + 0.40), Vector3(0.0, 0.36, 0.0), stone))
	h.add_child(_box(Vector3(w + 0.48, 0.12, d + 0.48), Vector3(0.0, 0.74, 0.0), stone_light, Vector3.ZERO, false))
	h.add_child(_box(Vector3(w, hh, d), Vector3(0.0, 0.74 + hh * 0.5, 0.0), wall_mat))
	# 四角立柱 + 顶部木梁 + 侧壁木骨竖柱
	for cx in [-w * 0.49, w * 0.49]:
		for cz in [-d * 0.49, d * 0.49]:
			h.add_child(_box(Vector3(0.22, hh + 0.12, 0.22), Vector3(cx, 0.74 + hh * 0.5, cz), timber))
	h.add_child(_box(Vector3(w + 0.22, 0.22, d + 0.22), Vector3(0.0, 0.74 + hh, 0.0), timber))
	# 精细挑檐双坡屋顶
	_add_pitched_roof(h, w, d, 2.25, 0.74 + hh, roof_mat, timber, wall_mat, 0.55)
	if add_dormer:
		_add_dormer(h, Vector3(0.0, 0.74 + hh + 0.55, d * 0.30), 0.0, wall_mat, roof_mat, timber, win_recess, win_glow)

	# 正门 + 正面双花窗
	h.add_child(_box(Vector3(1.15, 2.05, 0.16), Vector3(0.0, 1.75, d * 0.5 + 0.05), wood_warm, Vector3.ZERO, false))
	h.add_child(_box(Vector3(1.32, 0.14, 0.24), Vector3(0.0, 2.82, d * 0.5 + 0.08), timber, Vector3.ZERO, false))
	for wx in [-w * 0.32, w * 0.32]:
		_add_detailed_window(h, Vector3(wx, 2.25, d * 0.5 + 0.02), 1.04, 1.08, 0.0, timber, wood_warm, shutter_mat, win_recess, win_glow, leaf_mat, flower_a, flower_b, true)
	# 背面与左右侧墙同步开花窗，任意镜头角度都没有死板白墙
	for wx in [-w * 0.28, w * 0.28]:
		_add_detailed_window(h, Vector3(wx, 2.25, -d * 0.5 - 0.02), 0.98, 1.02, PI, timber, wood_warm, shutter_mat, win_recess, win_glow, leaf_mat, flower_a, flower_b, true)
	for sx in [-w * 0.5 - 0.02, w * 0.5 + 0.02]:
		var syaw := -PI * 0.5 if sx < 0.0 else PI * 0.5
		_add_detailed_window(h, Vector3(sx, 2.25, 0.0), 0.98, 1.02, syaw, timber, wood_warm, shutter_mat, win_recess, win_glow, leaf_mat, flower_a, flower_b, true)
	return h


static func _build_market_stall(
	timber: Material,
	wood_warm: Material,
	awning_a: Material,
	awning_b: Material,
	fruit_red: Material,
	fruit_gold: Material,
	leaf_green: Material,
	pot_blue: Material
) -> Node3D:
	var st := Node3D.new()
	# 摊台主体 + 深色上下压条与竖木板分格（告别纯色光面木箱）
	st.add_child(_box(Vector3(3.1, 0.96, 1.24), Vector3(0.0, 0.48, 0.0), wood_warm))
	st.add_child(_box(Vector3(3.26, 0.10, 1.42), Vector3(0.0, 1.00, 0.0), timber, Vector3.ZERO, false))
	st.add_child(_box(Vector3(3.18, 0.12, 1.32), Vector3(0.0, 0.08, 0.0), timber, Vector3.ZERO, false))
	for fx in [-1.02, -0.34, 0.34, 1.02]:
		st.add_child(_box(Vector3(0.08, 0.88, 1.29), Vector3(fx, 0.48, 0.0), timber, Vector3.ZERO, false))
	for sx in [-1.46, 1.46]:
		st.add_child(_cyl(0.065, 0.075, 2.55, Vector3(sx, 1.28, -0.54), timber, 6))
		st.add_child(_cyl(0.065, 0.075, 2.22, Vector3(sx, 1.11, 0.56), timber, 6))
		st.add_child(_box(Vector3(0.09, 0.09, 1.22), Vector3(sx, 2.22, 0.02), timber, Vector3(0.20, 0.0, 0.0), false))
	st.add_child(_box(Vector3(3.12, 0.09, 0.09), Vector3(0.0, 2.18, 0.56), timber, Vector3.ZERO, false))
	# 条纹帆布棚顶 + 层次前垂檐
	for i in range(6):
		var col := awning_a if (i % 2 == 0) else awning_b
		var x := -1.35 + float(i) * 0.54
		st.add_child(_box(Vector3(0.54, 0.08, 1.82), Vector3(x, 2.42, 0.06), col, Vector3(0.20, 0.0, 0.0), false))
		st.add_child(_box(Vector3(0.52, 0.25, 0.05), Vector3(x, 2.13, 0.92), col, Vector3.ZERO, false))
	# 丰富货品：鲜果斜木箱、金黄面包篮、陶罐花束、旁侧木桶
	st.add_child(_box(Vector3(0.68, 0.24, 0.54), Vector3(-0.92, 1.14, 0.05), timber, Vector3(0.10, 0.0, 0.0), false))
	for fi in range(4):
		st.add_child(_sphere(0.11, 0.11, Vector3(-1.06 + float(fi % 2) * 0.26, 1.31, -0.06 + float(fi / 2) * 0.20), fruit_red, 6, false))
	st.add_child(_box(Vector3(0.68, 0.22, 0.54), Vector3(-0.04, 1.13, 0.08), timber, Vector3.ZERO, false))
	for bi in range(3):
		st.add_child(_sphere(0.14, 0.11, Vector3(-0.20 + float(bi) * 0.20, 1.28, 0.08), fruit_gold, 6, false))
	st.add_child(_cyl(0.14, 0.18, 0.38, Vector3(0.86, 1.20, -0.05), pot_blue, 8, Vector3.ZERO, false))
	st.add_child(_sphere(0.20, 0.22, Vector3(0.80, 1.46, -0.06), leaf_green, 7, false))
	st.add_child(_sphere(0.17, 0.19, Vector3(0.95, 1.44, -0.02), leaf_green, 7, false))
	st.add_child(_sphere(0.09, 0.09, Vector3(0.95, 1.56, 0.02), fruit_gold, 6, false))
	st.add_child(_cyl(0.28, 0.25, 0.72, Vector3(1.86, 0.36, 0.15), timber, 8, Vector3.ZERO, false))
	st.add_child(_cyl(0.295, 0.295, 0.06, Vector3(1.86, 0.56, 0.15), pot_blue, 8, Vector3.ZERO, false))
	st.add_child(_cyl(0.275, 0.275, 0.06, Vector3(1.86, 0.18, 0.15), pot_blue, 8, Vector3.ZERO, false))
	return st


static func _build_detailed_cart(
	timber: Material,
	wood_warm: Material,
	iron_dark: Material,
	linen_cream: Material,
	linen_ochre: Material,
	linen_crimson: Material,
	fruit_red: Material,
	fruit_gold: Material
) -> Node3D:
	## 精细手绘木质市集板车：铁箍辐条轮、木板护栏、车辕拉手、麻袋粮箱与鲜果帆布
	var cart := Node3D.new()
	cart.name = "MarketCart"
	cart.add_child(_box(Vector3(2.38, 0.12, 1.38), Vector3(0.0, 0.56, 0.0), wood_warm))
	for ax_x in [-0.74, 0.74]:
		cart.add_child(_cyl(0.06, 0.06, 1.62, Vector3(ax_x, 0.44, 0.0), timber, 8, Vector3(PI * 0.5, 0.0, 0.0), false))
		for side_z in [-0.78, 0.78]:
			var wh := Node3D.new()
			wh.position = Vector3(ax_x, 0.44, side_z)
			wh.add_child(_cyl(0.11, 0.11, 0.16, Vector3.ZERO, iron_dark, 8, Vector3(PI * 0.5, 0.0, 0.0), false))
			var rim_segs: int = 12
			for ri in range(rim_segs):
				var a: float = float(ri) * (TAU / float(rim_segs))
				wh.add_child(_box(Vector3(0.09, 0.24, 0.10), Vector3(cos(a) * 0.40, sin(a) * 0.40, 0.0), timber, Vector3(0.0, 0.0, a), false))
				wh.add_child(_box(Vector3(0.035, 0.25, 0.11), Vector3(cos(a) * 0.44, sin(a) * 0.44, 0.0), iron_dark, Vector3(0.0, 0.0, a), false))
			for si in range(3):
				var sa: float = float(si) * (PI / 3.0)
				wh.add_child(_box(Vector3(0.055, 0.78, 0.06), Vector3.ZERO, wood_warm, Vector3(0.0, 0.0, sa), false))
			cart.add_child(wh)
	for cx in [-1.14, 0.0, 1.14]:
		for cz in [-0.66, 0.66]:
			cart.add_child(_box(Vector3(0.09, 0.64, 0.09), Vector3(cx, 0.88, cz), timber, Vector3.ZERO, false))
	for side_z in [-0.66, 0.66]:
		cart.add_child(_box(Vector3(2.38, 0.14, 0.06), Vector3(0.0, 0.74, side_z), wood_warm, Vector3.ZERO, false))
		cart.add_child(_box(Vector3(2.38, 0.14, 0.06), Vector3(0.0, 1.02, side_z), wood_warm, Vector3.ZERO, false))
	for end_x in [-1.14, 1.14]:
		cart.add_child(_box(Vector3(0.06, 0.46, 1.38), Vector3(end_x, 0.85, 0.0), timber, Vector3.ZERO, false))
	for hz in [-0.46, 0.46]:
		cart.add_child(_box(Vector3(1.15, 0.08, 0.08), Vector3(-1.62, 0.66, hz), timber, Vector3(0.0, 0.0, 0.14), false))
	cart.add_child(_box(Vector3(0.86, 0.56, 0.66), Vector3(0.46, 0.90, -0.22), timber, Vector3(0.0, 0.08, 0.0)))
	cart.add_child(_box(Vector3(0.88, 0.08, 0.68), Vector3(0.46, 1.18, -0.22), wood_warm, Vector3(0.0, 0.08, 0.0), false))
	cart.add_child(_sphere(0.34, 0.52, Vector3(-0.46, 0.92, -0.24), linen_cream, 8, false))
	cart.add_child(_sphere(0.30, 0.46, Vector3(-0.56, 0.88, 0.28), linen_ochre, 8, false))
	cart.add_child(_box(Vector3(0.76, 0.22, 0.54), Vector3(0.34, 0.74, 0.34), timber, Vector3(0.0, -0.06, 0.0), false))
	for ai in range(4):
		cart.add_child(_sphere(0.11, 0.11, Vector3(0.16 + float(ai % 2) * 0.26, 0.88, 0.26 + float(ai / 2) * 0.18), fruit_red if ai % 2 == 0 else fruit_gold, 6, false))
	cart.add_child(_cyl(0.18, 0.18, 0.96, Vector3(0.46, 1.32, -0.22), linen_crimson, 8, Vector3(PI * 0.5, 0.08, 0.0), false))
	return cart
