class_name CreekFishDirector
extends Node3D
## 《麦穗与爱情》溪流生态游鱼导演（零玩法耦合）
## 沿蜿蜒溪流中心线流式托管 3 种 Blender 精雕手绘鱼群（赤金溪鲤 / 胭脂花鲤 / 银白溪鲦）与水面涟漪圈，
## 随主角旅途无缝循环前移并自动适配四季流速与冬季冰下慢游状态。

const FISH_GOLD_PATH := "res://assets/3d/env/env_fish_koi_gold.glb"
const FISH_CALICO_PATH := "res://assets/3d/env/env_fish_koi_calico.glb"
const FISH_DACE_PATH := "res://assets/3d/env/env_fish_dace_silver.glb"
const FISH_SHADER_PATH := "res://assets/shaders/stylized_creek_fish.gdshader"

const STREAM_AHEAD := 52.0
const STREAM_BEHIND := 12.0

var _fish_shader: Shader
var _fish_meshes: Array[Mesh] = []
var _fish_entries: Array[Dictionary] = []
var _fish_mats: Array[ShaderMaterial] = []
var _ripples: Array[Dictionary] = []
var _ripple_tex: ImageTexture
var _time: float = 0.0
var _season_speed_mult: float = 1.0
var _winter_depth_extra: float = 0.0
var _is_winter: bool = false
var _last_travel_z: float = 0.0


func setup(registry: AssetRegistry) -> void:
	_fish_shader = load(FISH_SHADER_PATH) as Shader
	_fish_meshes.clear()
	for p in [FISH_GOLD_PATH, FISH_CALICO_PATH, FISH_DACE_PATH]:
		var m := registry.extract_first_mesh(p) if registry != null else null
		_fish_meshes.append(m)

	_ripple_tex = _make_watercolor_ripple_texture(64)
	_spawn_fish_schools()
	_spawn_surface_ripples()


func apply_season(season_idx: int) -> void:
	var s := season_idx % 4
	_is_winter = (s == 3)
	var wt := Color(0.28, 0.66, 0.84)
	var glow := 0.46
	match s:
		0: # 春：活泼巡游
			_season_speed_mult = 1.05
			_winter_depth_extra = 0.0
			wt = Color(0.24, 0.68, 0.86)
			glow = 0.48
		1: # 夏：轻快戏水
			_season_speed_mult = 1.15
			_winter_depth_extra = 0.0
			wt = Color(0.22, 0.64, 0.86)
			glow = 0.50
		2: # 秋：温润缓游
			_season_speed_mult = 0.85
			_winter_depth_extra = 0.02
			wt = Color(0.28, 0.56, 0.78)
			glow = 0.48
		3: # 冬：冰下静谧慢游
			_season_speed_mult = 0.30
			_winter_depth_extra = 0.08
			wt = Color(0.60, 0.78, 0.94)
			glow = 0.36

	for fm in _fish_mats:
		if fm != null:
			fm.set_shader_parameter("water_tint", wt)
			fm.set_shader_parameter("underwater_glow", glow + 0.14)
			fm.set_shader_parameter("water_depth_mix", 0.24 if _is_winter else 0.0)
	for rp in _ripples:
		var node: MeshInstance3D = rp["node"]
		if node != null:
			node.visible = not _is_winter


func update_fish(delta: float, travel_z: float) -> void:
	_last_travel_z = travel_z
	_time += delta
	var z_front := travel_z - STREAM_AHEAD
	var z_back := travel_z + STREAM_BEHIND
	var span := STREAM_AHEAD + STREAM_BEHIND

	for f in _fish_entries:
		var node: MeshInstance3D = f["node"]
		if node == null:
			continue
		var dir_sign: float = float(f["dir_sign"]) # -1 逆流向前，+1 顺流缓游
		var spd: float = float(f["speed"]) * _season_speed_mult
		var fz: float = float(f["z"]) + dir_sign * spd * delta

		# 随主角行进无缝流式循环回收
		while fz > z_back:
			fz -= span
		while fz < z_front:
			fz += span

		# 严格联动多生态断河规则：仅在有溪流的河段显现；游至断河潭口自动优雅掉头，无河生态彻底隐去！
		var creek_p := RoadStreamer.get_creek_presence(fz)
		if creek_p < 0.42:
			# 若游到河口边界，柔和折返；若整片视野已离开河流生态，则干净隐藏绝不游上旱地！
			var test_rev_z := fz - dir_sign * 1.2
			if RoadStreamer.get_creek_presence(test_rev_z) >= 0.46:
				f["dir_sign"] = -dir_sign
				fz = test_rev_z
				creek_p = RoadStreamer.get_creek_presence(fz)
			else:
				f["z"] = fz
				node.visible = false
				continue
		f["z"] = fz
		node.visible = true

		var t_meander := _time * float(f["meander_freq"]) + float(f["phase"])
		var lat_norm := clampf(float(f["base_lat"]) + sin(t_meander) * float(f["meander_amp"]), -0.58, 0.58)
		var pos := _eval_creek_pos(fz, lat_norm, float(f["depth"]) + _winter_depth_extra)

		# 前向预测一点计算顺滑游向朝向（+Z 鱼头精确对准前进切线）
		var dt_ahead := 0.14
		var fz2 := fz + dir_sign * spd * dt_ahead
		var t_m2 := (_time + dt_ahead) * float(f["meander_freq"]) + float(f["phase"])
		var lat2 := clampf(float(f["base_lat"]) + sin(t_m2) * float(f["meander_amp"]), -0.58, 0.58)
		var pos2 := _eval_creek_pos(fz2, lat2, float(f["depth"]) + _winter_depth_extra)
		var vel := pos2 - pos
		var yaw := atan2(vel.x, vel.z) if vel.length_squared() > 1e-6 else (PI if dir_sign < 0.0 else 0.0)
		var bob := sin(_time * 1.8 + float(f["phase"])) * 0.018

		node.position = Vector3(pos.x, pos.y + bob, pos.z)
		node.rotation = Vector3(0.0, yaw, sin(t_meander) * 0.08)

	# 更新水面柔和扩散的绘本水纹圈（跟随锦鲤周期性浮现）
	if not _is_winter and not _fish_entries.is_empty():
		for rp in _ripples:
			var rnode: MeshInstance3D = rp["node"]
			var rmat: StandardMaterial3D = rp["mat"]
			if rnode == null or rmat == null:
				continue
			var life: float = float(rp["life"]) + delta * float(rp["rate"])
			if life >= 1.0:
				life -= 1.0
				var host: Dictionary = _fish_entries[int(rp["host_idx"]) % _fish_entries.size()]
				var hnode: MeshInstance3D = host["node"]
				if hnode != null and hnode.visible:
					var rz := hnode.position.z
					rp["pos"] = Vector3(hnode.position.x, RoadStreamer.get_road_y(rz) - 0.165, rz)
					rp["active"] = true
				else:
					rp["active"] = false
			rp["life"] = life
			var rp_pos: Vector3 = rp["pos"]
			var active_water: bool = bool(rp.get("active", true)) and RoadStreamer.get_creek_presence(rp_pos.z) >= 0.42
			rnode.visible = active_water
			if not active_water:
				continue
			var sc := lerpf(0.24, 1.38, life)
			var alpha := sin(life * PI) * 0.52
			rnode.position = rp_pos
			rnode.scale = Vector3(sc, sc, sc)
			rmat.albedo_color = Color(0.99, 0.97, 0.90, alpha)


func _eval_creek_pos(z_pos: float, lat_norm: float, depth_below_surface: float) -> Vector3:
	var rx := RoadStreamer.get_road_x(z_pos)
	var ry := RoadStreamer.get_road_y(z_pos)
	var clat := RoadStreamer.get_creek_lat(z_pos)
	var chw := RoadStreamer.get_creek_half_w(z_pos)
	var wx := rx + clat + lat_norm * chw
	var water_y := ry - 0.18
	return Vector3(wx, water_y - depth_below_surface, z_pos)


func _spawn_fish_schools() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261226
	_fish_entries.clear()
	_fish_mats.clear()

	# 规划 9 组生态鱼群（共 42 条）：略增溪流装饰游鱼密度，与浅滩带金银微光的可拾取 W13 鲜鱼形成层次区分
	var school_specs := [
		# [z_init, count, species_idx (0=金鲤, 1=花鲤, 2=银鲦), base_scale, speed, dir_sign]
		[-2.4,  4, 0, 1.24, 0.72, -1.0],  # 紧邻主角起步左侧溪潭的赤金锦鲤群
		[-6.2,  6, 2, 0.95, 1.05, -1.0],  # 银白溪鲦小鱼群
		[-11.5, 4, 1, 1.18, 0.66,  1.0],  # 胭脂花鲤群（顺流悠游）
		[-16.5, 5, 2, 0.90, 1.10, -1.0],  # 浅滩弯道银鲦群
		[-21.5, 5, 0, 1.16, 0.76, -1.0],  # 中段木桥下金鲤群
		[-27.5, 4, 1, 1.14, 0.70,  1.0],  # 中远段花鲤与金鲤混群
		[-34.0, 6, 2, 0.96, 1.04, -1.0],  # 远段溪流银鲦群
		[-41.0, 4, 0, 1.18, 0.74, -1.0],  # 远景赤金锦鲤群
		[-48.0, 4, 1, 1.12, 0.68,  1.0],  # 远景花鲤群
	]

	var fish_id := 0
	for sp in school_specs:
		var z0: float = float(sp[0])
		var cnt: int = int(sp[1])
		var kind: int = int(sp[2])
		var sc_base: float = float(sp[3])
		var spd_base: float = float(sp[4])
		var dsign: float = float(sp[5])
		var school_lat := rng.randf_range(-0.28, 0.28)
		var school_phase := rng.randf_range(0.0, TAU)

		for k in range(cnt):
			var sp_idx := kind
			if kind == 1 and k % 2 == 1:
				sp_idx = 0 # 混入赤金锦鲤丰富色彩
			var mesh: Mesh = _fish_meshes[sp_idx] if sp_idx < _fish_meshes.size() else null
			if mesh == null:
				mesh = _build_fallback_fish_mesh()

			var mi := MeshInstance3D.new()
			mi.name = "CreekFish_%02d" % fish_id
			mi.mesh = mesh
			var sc := sc_base * rng.randf_range(0.86, 1.16)
			mi.scale = Vector3.ONE * sc
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

			if _fish_shader != null:
				var fm := ShaderMaterial.new()
				fm.shader = _fish_shader
				fm.set_shader_parameter("swim_speed", (5.4 if sp_idx < 2 else 8.2) * rng.randf_range(0.88, 1.15))
				fm.set_shader_parameter("sway_amp", 0.052 if sp_idx < 2 else 0.040)
				fm.set_shader_parameter("phase_offset", rng.randf_range(0.0, TAU))
				fm.set_shader_parameter("underwater_glow", 0.48)
				mi.material_override = fm
				_fish_mats.append(fm)

			add_child(mi)
			_fish_entries.append({
				"node": mi,
				"z": z0 + rng.randf_range(-2.6, 2.6),
				"base_lat": clampf(school_lat + rng.randf_range(-0.22, 0.22), -0.45, 0.45),
				"meander_amp": rng.randf_range(0.10, 0.24),
				"meander_freq": rng.randf_range(0.45, 0.85),
				"phase": school_phase + float(k) * 0.72 + rng.randf_range(-0.3, 0.3),
				"depth": rng.randf_range(0.10, 0.19) if sp_idx < 2 else rng.randf_range(0.13, 0.23),
				"speed": spd_base * rng.randf_range(0.90, 1.12),
				"dir_sign": dsign,
			})
			fish_id += 1


func _spawn_surface_ripples() -> void:
	_ripples.clear()
	if _fish_entries.is_empty():
		return
	var qm := QuadMesh.new()
	qm.size = Vector2(0.82, 0.82)
	for i in range(8):
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		rmat.albedo_texture = _ripple_tex
		rmat.albedo_color = Color(0.99, 0.97, 0.90, 0.42)

		var mi := MeshInstance3D.new()
		mi.name = "FishRipple_%02d" % i
		mi.mesh = qm
		mi.material_override = rmat
		mi.rotation.x = -PI * 0.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

		var host_idx := (i * 4) % _fish_entries.size()
		var h_z := float(_fish_entries[host_idx]["z"])
		var p0 := _eval_creek_pos(h_z, float(_fish_entries[host_idx]["base_lat"]), -0.015)
		_ripples.append({
			"node": mi,
			"mat": rmat,
			"host_idx": host_idx,
			"life": float(i) / 8.0,
			"rate": 0.28 + float(i % 3) * 0.06,
			"pos": p0,
		})


static func _make_watercolor_ripple_texture(sz: int) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var u := (float(x) + 0.5 - half) / half
			var v := (float(y) + 0.5 - half) / half
			var r := sqrt(u * u + v * v)
			var ang := atan2(v, u)
			var wobble := sin(ang * 5.0) * 0.025 + cos(ang * 3.0) * 0.02
			var rr := r + wobble
			# 双层手绘水彩涟漪环（外环清亮、内环纤细）
			var ring1 := exp(-pow((rr - 0.78) / 0.065, 2.0))
			var ring2 := exp(-pow((rr - 0.50) / 0.055, 2.0)) * 0.65
			var a := clampf(ring1 + ring2, 0.0, 1.0) * (1.0 - smoothstep(0.90, 1.0, r))
			img.set_pixel(x, y, Color(1.0, 0.99, 0.94, a))
	return ImageTexture.create_from_image(img)


static func _build_fallback_fish_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(0.96, 0.48, 0.16)
	var nose := Vector3(0.0, 0.0, 0.22)
	var tail := Vector3(0.0, 0.0, -0.24)
	var l := Vector3(-0.05, 0.0, 0.04)
	var r := Vector3(0.05, 0.0, 0.04)
	var top := Vector3(0.0, 0.06, 0.03)
	st.set_color(c); st.add_vertex(nose); st.add_vertex(top); st.add_vertex(l)
	st.set_color(c); st.add_vertex(nose); st.add_vertex(r); st.add_vertex(top)
	st.set_color(c); st.add_vertex(tail); st.add_vertex(l); st.add_vertex(top)
	st.set_color(c); st.add_vertex(tail); st.add_vertex(top); st.add_vertex(r)
	st.generate_normals()
	return st.commit()
