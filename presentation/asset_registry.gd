class_name AssetRegistry
extends RefCounted
## 弱耦合 3D 资产注册表：按稳定 asset_id 绑定手绘水粉风格化 GLB、水粉笔触贴图与 Shader，缺资产自动降级

const P2_BODY_IDS: Array[String] = [
	"char_body_m_slim", "char_body_m_med", "char_body_m_full",
	"char_body_f_slim", "char_body_f_med", "char_body_f_full",
]

var manifest: AssetManifest
var _scene_cache: Dictionary = {}
var _mesh_cache: Dictionary = {}

var terrain_shader: Shader
var foliage_shader: Shader
var leafcard_shader: Shader
var solid_painterly_shader: Shader
var character_shader: Shader
var traveler_shader: Shader
var water_shader: Shader
var volumetric_sky_shader: Shader
var volumetric_cloud_near_shader: Shader
var campfire_flame_shader: Shader
var campfire_embers_shader: Shader
var sunbeam_shader: Shader
var bird_flock_shader: Shader
var pencil_postprocess_shader: Shader

var tex_gouache_detail: Texture2D
var tex_gouache_normal: Texture2D
var tex_impasto_brush: Texture2D
var tex_impasto_normal: Texture2D
var tex_earth_brush: Texture2D
var tex_leaf_cluster: Texture2D
var tex_pine_cluster: Texture2D
var tex_bark_wood: Texture2D
var tex_water_wash: Texture2D
var tex_fabric_brush: Texture2D

var _pickup_painterly_mat: ShaderMaterial


func _init(p_manifest: AssetManifest = null) -> void:
	manifest = p_manifest if p_manifest != null else load("res://data/asset_manifest.tres") as AssetManifest
	terrain_shader = _load_shader("res://assets/shaders/stylized_summer_terrain.gdshader")
	foliage_shader = _load_shader("res://assets/shaders/stylized_summer_foliage.gdshader")
	leafcard_shader = _load_shader("res://assets/shaders/stylized_painterly_leafcard.gdshader")
	solid_painterly_shader = _load_shader("res://assets/shaders/stylized_painterly_solid.gdshader")
	character_shader = _load_shader("res://assets/shaders/stylized_character_painterly.gdshader")
	traveler_shader = _load_shader("res://assets/travelers/gouache.gdshader")
	water_shader = _load_shader("res://assets/shaders/stylized_creek_water.gdshader")
	volumetric_sky_shader = _load_shader("res://assets/shaders/stylized_volumetric_sky.gdshader")
	volumetric_cloud_near_shader = _load_shader("res://assets/shaders/stylized_volumetric_cloud_near.gdshader")
	campfire_flame_shader = _load_shader("res://assets/shaders/stylized_campfire_flame.gdshader")
	campfire_embers_shader = _load_shader("res://assets/shaders/stylized_campfire_embers.gdshader")
	sunbeam_shader = _load_shader("res://assets/shaders/stylized_sunbeam.gdshader")
	bird_flock_shader = _load_shader("res://assets/shaders/stylized_bird_flock.gdshader")
	pencil_postprocess_shader = _load_shader("res://assets/shaders/stylized_pencil_postprocess.gdshader")

	tex_gouache_detail = _load_tex("res://assets/textures/painterly/gouache_landscape_broad_v2.png")
	tex_gouache_normal = _load_tex("res://assets/textures/painterly/gouache_stroke_normal.png")
	tex_impasto_brush = _load_tex("res://assets/textures/painterly/impasto_brush_v3.png")
	tex_impasto_normal = _load_tex("res://assets/textures/painterly/impasto_brush_normal_v3.png")
	tex_earth_brush = _load_tex("res://assets/textures/painterly/gouache_earth_v3.png")
	tex_leaf_cluster = _load_tex("res://assets/textures/painterly/gouache_foliage_broad_v2.png")
	tex_pine_cluster = _load_tex("res://assets/textures/painterly/gouache_pine_bough_v2.png")
	tex_bark_wood = _load_tex("res://assets/textures/painterly/gouache_bark_wood.png")
	tex_water_wash = _load_tex("res://assets/textures/painterly/gouache_water_horiz_v2.png")
	tex_fabric_brush = _load_tex("res://assets/textures/painterly/gouache_fabric_v2.png")

	if solid_painterly_shader != null:
		_pickup_painterly_mat = ShaderMaterial.new()
		_pickup_painterly_mat.shader = solid_painterly_shader
		if tex_gouache_detail != null:
			_pickup_painterly_mat.set_shader_parameter("detail_tex", tex_gouache_detail)
		if tex_gouache_normal != null:
			_pickup_painterly_mat.set_shader_parameter("normal_tex", tex_gouache_normal)
		_pickup_painterly_mat.set_shader_parameter("triplanar_scale", 1.8)
		_pickup_painterly_mat.set_shader_parameter("detail_strength", 0.20)
		_pickup_painterly_mat.set_shader_parameter("normal_depth", 0.14)
		_pickup_painterly_mat.set_shader_parameter("roughness_val", 0.84)


func _load_shader(path: String) -> Shader:
	if ResourceLoader.exists(path):
		return load(path) as Shader
	return null


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func make_flat_mat(col: Color, roughness: float = 0.88, emission_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission_energy
	return m


func instantiate_glb(res_path: String, foliage_mat: Material = null, vc_tint: Color = Color.WHITE, solid_mat: Material = null, card_mat: Material = null) -> Node3D:
	if res_path.is_empty() or not ResourceLoader.exists(res_path):
		return null
	var packed := _load_packed(res_path)
	if packed == null:
		return null
	var inst := packed.instantiate()
	if not (inst is Node3D):
		inst.queue_free()
		return null
	patch_env_materials(inst as Node3D, foliage_mat, vc_tint, solid_mat, card_mat)
	return inst as Node3D


func patch_env_materials(node: Node, foliage_mat: Material = null, vc_tint: Color = Color.WHITE, solid_mat: Material = null, card_mat: Material = null) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var is_card := mi.name.contains("LeafCards") or mi.name.contains("NeedleCards")
			var is_bark := mi.name.contains("Trunk") or mi.name.contains("Bark")
			var is_water := mi.name.contains("WaterRibbon")
			var is_foliage := (not is_bark) and (not is_card) and (
				mi.name.contains("Crown")
				or mi.name.contains("Needles")
				or mi.name.contains("Grass")
				or mi.name.contains("Wheat")
				or mi.name.contains("Wildflower")
				or mi.name.contains("Bush")
				or mi.name.contains("Reed")
			)
			for si in range(mi.mesh.get_surface_count()):
				var arr := mi.mesh.surface_get_arrays(si)
				var has_vc := arr.size() > Mesh.ARRAY_COLOR and arr[Mesh.ARRAY_COLOR] != null
				if not has_vc and not is_card:
					continue
				if is_card and card_mat != null:
					mi.set_surface_override_material(si, card_mat)
				elif is_water and solid_mat != null:
					mi.set_surface_override_material(si, solid_mat)
				elif is_foliage and foliage_mat != null:
					mi.set_surface_override_material(si, foliage_mat)
				elif solid_mat != null:
					mi.set_surface_override_material(si, solid_mat)
				else:
					var base_mat := mi.mesh.surface_get_material(si)
					var dup := (base_mat.duplicate() if base_mat is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
					dup.vertex_color_use_as_albedo = true
					dup.vertex_color_is_srgb = false
					dup.albedo_color = vc_tint
					dup.roughness = maxf(dup.roughness, 0.88)
					mi.set_surface_override_material(si, dup)
	for c in node.get_children():
		patch_env_materials(c, foliage_mat, vc_tint, solid_mat, card_mat)


func apply_painterly_character_shader(node: Node) -> Dictionary:
	## 给角色 GLB 挂载手绘水粉绘本 Shader（含真实亚麻笔触贴图与柔和面部暖阴影），返回材质字典供换装/外貌同步
	var mat_map: Dictionary = {}
	_apply_painterly_recursive(node, mat_map)
	return mat_map


func _apply_painterly_recursive(node: Node, mat_map: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var base_mat := mi.mesh.surface_get_material(si)
				var mname := base_mat.resource_name if base_mat != null else ("Surface_%d" % si)
				var atelier := mname.begins_with("Atelier_")
				mname = mname.trim_prefix("Atelier_")
				var mlow := mname.to_lower()
				var tint := Color.WHITE
				var rough := 0.88
				var metal := 0.0
				var alb_tex: Texture2D = null
				if base_mat is StandardMaterial3D:
					var std := base_mat as StandardMaterial3D
					tint = std.albedo_color
					rough = std.roughness
					metal = std.metallic
					alb_tex = std.albedo_texture
				if character_shader != null:
					var sm := ShaderMaterial.new()
					sm.shader = traveler_shader if atelier and traveler_shader != null else character_shader
					if tex_fabric_brush != null:
						sm.set_shader_parameter("fabric_brush_tex", tex_fabric_brush)
					if alb_tex != null:
						sm.set_shader_parameter("albedo_tex", alb_tex)
						sm.set_shader_parameter("use_albedo_tex", 1.0)
					else:
						sm.set_shader_parameter("use_albedo_tex", 0.0)
					sm.set_shader_parameter("albedo_tint", tint)
					sm.set_shader_parameter("base_roughness", maxf(rough, 0.72) if metal < 0.2 else rough)
					sm.set_shader_parameter("base_metallic", metal)
					var is_eye_white := mlow.contains("eyewhite")
					var is_iris := mlow.contains("iris")
					var is_eye := mlow.contains("eye") or is_iris
					var is_skin_mat := mlow.contains("skin") or mlow.contains("face") or mlow.contains("cheek") or mlow.contains("lip") or mlow.contains("freckle") or (rough < 0.73 and metal < 0.1 and not is_eye)
					sm.set_shader_parameter("is_skin", 1.0 if is_skin_mat else 0.0)
					sm.set_shader_parameter("fabric_grain_strength", 0.012 if is_eye else (0.040 if is_skin_mat else 0.20))
					sm.set_shader_parameter("rim_strength", 0.06 if is_eye_white else (0.10 if is_eye else (0.12 if is_skin_mat else 0.16)))
					sm.set_shader_parameter("rim_power", 3.4)
					sm.set_shader_parameter("rim_color", Vector3(0.95, 0.89, 0.76))
					sm.set_shader_parameter("warm_lit_tint", Vector3(0.84, 0.80, 0.73))
					sm.set_shader_parameter("shadow_tint", Vector3(0.42, 0.50, 0.66))
					sm.set_shader_parameter("skin_shadow_tint", Vector3(0.72, 0.55, 0.50))
					mi.set_surface_override_material(si, sm)
					if not mat_map.has(mname):
						mat_map[mname] = []
					(mat_map[mname] as Array).append(sm)
				elif base_mat is StandardMaterial3D:
					var dup := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.vertex_color_use_as_albedo = true
					dup.vertex_color_is_srgb = false
					mi.set_surface_override_material(si, dup)
	for c in node.get_children():
		_apply_painterly_recursive(c, mat_map)


func extract_first_mesh(res_path: String) -> Mesh:
	if _mesh_cache.has(res_path):
		return _mesh_cache[res_path] as Mesh
	if res_path.is_empty() or not ResourceLoader.exists(res_path):
		return null
	var packed := _load_packed(res_path)
	if packed == null:
		return null
	var inst := packed.instantiate()
	var found := _find_mesh_recursive(inst)
	inst.queue_free()
	if found != null:
		_mesh_cache[res_path] = found
	return found


func _find_mesh_recursive(node: Node) -> Mesh:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for c in node.get_children():
		var m := _find_mesh_recursive(c)
		if m != null:
			return m
	return null


func _traveler_path(relative: String) -> String:
	var current := "res://assets/travelers/models/" + relative
	if traveler_shader != null and ResourceLoader.exists(current):
		return current
	return "res://assets/3d/characters/" + relative


func has_p2_modular_body(body_type: int) -> bool:
	var idx := clampi(body_type, 0, P2_BODY_IDS.size() - 1)
	return ResourceLoader.exists(_traveler_path("bodies/%s.glb" % P2_BODY_IDS[idx]))


func instantiate_p2_body(body_type: int) -> Node3D:
	var idx := clampi(body_type, 0, P2_BODY_IDS.size() - 1)
	var path := _traveler_path("bodies/%s.glb" % P2_BODY_IDS[idx])
	if not ResourceLoader.exists(path):
		# 回退至同性别中体型或男中体型
		var fallback_idx := 4 if idx >= 3 else 1
		path = _traveler_path("bodies/%s.glb" % P2_BODY_IDS[fallback_idx])
		if not ResourceLoader.exists(path):
			return null
	var packed := _load_packed(path)
	if packed == null:
		return null
	var inst := packed.instantiate()
	return inst as Node3D if inst is Node3D else null


func instantiate_p2_face(face_id: int) -> Node3D:
	var fid := clampi(face_id, 0, 19)
	var path := _traveler_path("faces/char_face_%02d.glb" % fid)
	if not ResourceLoader.exists(path):
		path = "res://assets/3d/characters/faces/char_face_00.glb"
		if not ResourceLoader.exists(path):
			return null
	var packed := _load_packed(path)
	if packed == null:
		return null
	var inst := packed.instantiate()
	return inst as Node3D if inst is Node3D else null


func instantiate_p2_hair(gender: int, hair_id: int) -> Node3D:
	var gtag := "f" if gender == 1 else "m"
	var hid := clampi(hair_id, 0, 9)
	var path := _traveler_path("hair/char_hair_%s_%02d.glb" % [gtag, hid])
	if not ResourceLoader.exists(path):
		path = "res://assets/3d/characters/hair/char_hair_%s_00.glb" % gtag
		if not ResourceLoader.exists(path):
			return null
	var packed := _load_packed(path)
	if packed == null:
		return null
	var inst := packed.instantiate()
	return inst as Node3D if inst is Node3D else null


func instantiate_p2_outfit(outfit_id: int) -> Node3D:
	var oid := clampi(outfit_id, 0, 19)
	var path := _traveler_path("outfits/char_outfit_%02d.glb" % oid)
	if not ResourceLoader.exists(path):
		path = "res://assets/3d/characters/outfits/char_outfit_00.glb"
		if not ResourceLoader.exists(path):
			return null
	var packed := _load_packed(path)
	if packed == null:
		return null
	var inst := packed.instantiate()
	return inst as Node3D if inst is Node3D else null


func instantiate_p2_equip(equip_key: String) -> Node3D:
	var path := "res://assets/3d/characters/equip/%s.glb" % equip_key
	if not ResourceLoader.exists(path):
		return null
	var packed := _load_packed(path)
	if packed == null:
		return null
	var inst := packed.instantiate()
	return inst as Node3D if inst is Node3D else null


func instantiate_character(is_female: bool) -> Node3D:
	var key := "char_traveler_companion" if is_female else "char_traveler_player"
	var entry := manifest.get_entry(key) if manifest != null else {}
	var scene_path := str(entry.get("scene_path", ""))
	if scene_path.is_empty():
		scene_path = "res://assets/3d/characters/char_traveler_companion.glb" if is_female else "res://assets/3d/characters/char_traveler_player.glb"
	if ResourceLoader.exists(scene_path):
		var packed := _load_packed(scene_path)
		if packed != null:
			var inst := packed.instantiate()
			if inst is Node3D:
				return inst as Node3D
	return null


func instantiate_pickup(asset_id: String, tint_override: Color = Color(-1, -1, -1)) -> Node3D:
	# 保留 GLB 自带的干笔纹理和顶点釉色。旧清单只作缺件回退。
	var painted := str(FieldArt.BOOK.get_entry(asset_id).get("scene_path", ""))
	if not painted.is_empty() and ResourceLoader.exists(painted):
		var packed := _load_packed(painted)
		if packed != null:
			var model := packed.instantiate() as Node3D
			if model != null:
				FieldArt.prepare_world(model)
				return model
	var entry := manifest.get_entry(asset_id) if manifest != null else {}
	var scene_path := str(entry.get("scene_path", ""))
	if not scene_path.is_empty() and ResourceLoader.exists(scene_path):
		var inst := instantiate_glb(scene_path, null, Color.WHITE, _pickup_painterly_mat)
		if inst != null:
			inst.set_meta("uses_glb", true)
			return inst

	if asset_id == "W13":
		return _build_collectible_fish_3d()
	if asset_id in ["W14", "W15", "W16", "T03", "T05"]:
		return _build_v112_procedural_item(asset_id)

	# 缺资产自动降级回退为简洁低模
	var shape := str(entry.get("fallback_shape", "sphere"))
	var col: Color = tint_override if tint_override.r >= 0.0 else entry.get("color", Color(0.88, 0.74, 0.34))
	var root := Node3D.new()
	var mesh_inst := MeshInstance3D.new()
	var mat := make_flat_mat(col, 0.72)

	match shape:
		"flask":
			var cm := CylinderMesh.new()
			cm.top_radius = 0.09
			cm.bottom_radius = 0.20
			cm.height = 0.44
			cm.radial_segments = 8
			mesh_inst.mesh = cm
		"branch":
			var bm := BoxMesh.new()
			bm.size = Vector3(0.55, 0.12, 0.14)
			mesh_inst.mesh = bm
		"scroll":
			var sm := CylinderMesh.new()
			sm.top_radius = 0.10
			sm.bottom_radius = 0.10
			sm.height = 0.42
			sm.radial_segments = 8
			mesh_inst.mesh = sm
			mesh_inst.rotation.z = PI * 0.4
		"box":
			var bx := BoxMesh.new()
			bx.size = Vector3(0.36, 0.22, 0.28)
			mesh_inst.mesh = bx
		_:
			var sp := SphereMesh.new()
			sp.radius = 0.22
			sp.height = 0.42
			sp.radial_segments = 10
			sp.rings = 6
			mesh_inst.mesh = sp

	mesh_inst.material_override = mat
	root.add_child(mesh_inst)

	var ring := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.34
	rm.bottom_radius = 0.36
	rm.height = 0.02
	rm.radial_segments = 12
	ring.mesh = rm
	ring.material_override = make_flat_mat(Color(1.0, 0.92, 0.64), 0.4, 0.55)
	ring.position.y = -0.28
	root.add_child(ring)
	root.set_meta("uses_glb", false)
	return root


func _build_collectible_fish_3d() -> Node3D:
	## V1.12 W13 鲜鱼：复用现有溪流银鲦/金鲤 glb，附加水面波纹环与柔和金银微光，便于与装饰游鱼区分
	var root := Node3D.new()
	root.name = "PickupFish_W13"
	var fish_glb := "res://assets/3d/env/env_fish_dace_silver.glb"
	var body_node: Node3D = null
	if ResourceLoader.exists(fish_glb):
		var packed := _load_packed(fish_glb)
		if packed != null:
			body_node = packed.instantiate() as Node3D
	if body_node != null:
		body_node.scale = Vector3.ONE * 2.15
		root.add_child(body_node)
		# 给可拾取鲜鱼加醒目金银波光高光，一眼区别于普通装饰游鱼
		for ch in body_node.find_children("*", "MeshInstance3D", true, false):
			var mi := ch as MeshInstance3D
			if mi != null:
				var m := StandardMaterial3D.new()
				m.albedo_color = Color(0.96, 0.95, 0.82, 1.0)
				m.roughness = 0.24
				m.metallic = 0.28
				m.emission_enabled = true
				m.emission = Color(1.0, 0.90, 0.52)
				m.emission_energy_multiplier = 0.55
				mi.material_override = m
		root.set_meta("uses_glb", true)
	else:
		var body_mi := MeshInstance3D.new()
		var body_mesh := CapsuleMesh.new()
		body_mesh.radius = 0.08
		body_mesh.height = 0.36
		body_mi.mesh = body_mesh
		body_mi.rotation.x = PI * 0.5
		body_mi.scale = Vector3(0.75, 1.0, 1.15)
		body_mi.material_override = make_flat_mat(Color(0.76, 0.89, 0.96), 0.35)
		root.add_child(body_mi)
		root.set_meta("uses_glb", false)

	# 浅水微光涟漪环（提示可点击/拖拽拾取）
	var ripple := MeshInstance3D.new()
	ripple.name = "CollectibleRipple"
	var tor := TorusMesh.new()
	tor.inner_radius = 0.30
	tor.outer_radius = 0.38
	tor.rings = 18
	tor.ring_segments = 8
	ripple.mesh = tor
	ripple.position.y = -0.02
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(1.0, 0.95, 0.70, 0.78)
	ripple.material_override = rmat
	root.add_child(ripple)
	root.set_meta("is_river_fish", true)
	return root


func _build_v112_procedural_item(asset_id: String) -> Node3D:
	## V1.12 新增料理与精简工具的程序化手绘风 3D 模型
	var root := Node3D.new()
	root.set_meta("uses_glb", false)
	match asset_id:
		"W14", "W16":
			# 烤鱼 / 熏鱼干
			var body_col := Color(0.84, 0.52, 0.22) if asset_id == "W14" else Color(0.72, 0.44, 0.20)
			var body := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.065 if asset_id == "W14" else 0.045
			cap.height = 0.34 if asset_id == "W14" else 0.28
			body.mesh = cap
			body.rotation.z = PI * 0.5
			body.scale = Vector3(1.0, 0.75, 1.25)
			body.material_override = make_flat_mat(body_col, 0.65)
			root.add_child(body)
			var tail := MeshInstance3D.new()
			var prism := PrismMesh.new()
			prism.size = Vector3(0.11, 0.13, 0.03)
			tail.mesh = prism
			tail.position = Vector3(-0.19, 0.0, 0.0)
			tail.rotation.z = -PI * 0.5
			tail.material_override = make_flat_mat(body_col.darkened(0.22), 0.72)
			root.add_child(tail)
		"W15":
			# 鱼汤：暖陶碗 + 奶白鱼汤面
			var bowl := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.14
			cyl.bottom_radius = 0.09
			cyl.height = 0.11
			cyl.radial_segments = 12
			bowl.mesh = cyl
			bowl.material_override = make_flat_mat(Color(0.74, 0.54, 0.38), 0.78)
			root.add_child(bowl)
			var soup := MeshInstance3D.new()
			var scyl := CylinderMesh.new()
			scyl.top_radius = 0.125
			scyl.bottom_radius = 0.12
			scyl.height = 0.02
			scyl.radial_segments = 12
			soup.mesh = scyl
			soup.position.y = 0.048
			soup.material_override = make_flat_mat(Color(0.96, 0.92, 0.78), 0.35)
			root.add_child(soup)
		"T03":
			# 多用采集刀：木柄 + 扁平刀身 + 纤维缠绳
			var handle := MeshInstance3D.new()
			var hcyl := CylinderMesh.new()
			hcyl.top_radius = 0.026
			hcyl.bottom_radius = 0.028
			hcyl.height = 0.18
			handle.mesh = hcyl
			handle.rotation.z = PI * 0.5
			handle.position.x = -0.10
			handle.material_override = make_flat_mat(Color(0.56, 0.37, 0.22), 0.80)
			root.add_child(handle)
			var blade := MeshInstance3D.new()
			var bbx := BoxMesh.new()
			bbx.size = Vector3(0.22, 0.018, 0.065)
			blade.mesh = bbx
			blade.position.x = 0.09
			blade.material_override = make_flat_mat(Color(0.70, 0.73, 0.76), 0.38)
			root.add_child(blade)
		"T05":
			# 采土小铲：木柄 + 宽石/铁铲头
			var shaft := MeshInstance3D.new()
			var scyl := CylinderMesh.new()
			scyl.top_radius = 0.024
			scyl.bottom_radius = 0.024
			scyl.height = 0.24
			shaft.mesh = scyl
			shaft.rotation.z = PI * 0.5
			shaft.position.x = -0.10
			shaft.material_override = make_flat_mat(Color(0.58, 0.40, 0.24), 0.82)
			root.add_child(shaft)
			var head := MeshInstance3D.new()
			var hbx := BoxMesh.new()
			hbx.size = Vector3(0.16, 0.022, 0.12)
			head.mesh = hbx
			head.position.x = 0.09
			head.material_override = make_flat_mat(Color(0.62, 0.64, 0.66), 0.46)
			root.add_child(head)
	return root


func instantiate_landmark(station_type: int) -> Node3D:
	var asset_id := "landmark_town" if station_type == 2 else "landmark_campfire"
	var entry := manifest.get_entry(asset_id) if manifest != null else {}
	var scene_path := str(entry.get("scene_path", ""))
	if not scene_path.is_empty() and ResourceLoader.exists(scene_path):
		var packed := _load_packed(scene_path)
		if packed != null:
			var inst := packed.instantiate()
			if inst is Node3D:
				attach_camera_occluder(inst as Node3D, "building")
				return inst

	var root: Node3D = null
	if station_type == 1:
		root = TownBuilder.build_campfire(self)
	elif station_type == 2:
		root = TownBuilder.build_town(self)
	else:
		root = Node3D.new()
	attach_camera_occluder(root, "building")
	return root


func attach_camera_occluder(root: Node3D, mode: String = "aabb") -> void:
	## 挂载专用于镜头的独立 Layer 16 静态碰撞体（不参与任何玩法碰撞，防止树木/岩石/坡坎/建筑遮挡穿模）
	if root == null or root.get_node_or_null("CameraOccluderBody") != null:
		return
	var meshes: Array[Dictionary] = []
	_collect_mesh_aabbs(root, Transform3D.IDENTITY, meshes)
	if meshes.is_empty():
		return

	var body := StaticBody3D.new()
	body.name = "CameraOccluderBody"
	body.collision_layer = CameraRig.CAMERA_OCCLUDER_LAYER_BIT
	body.collision_mask = 0

	if mode == "building":
		for entry in meshes:
			var aabb: AABB = entry["aabb"]
			# 跳过扁平地台/矮墙/石阶/装饰小物，避免城镇地面或矮墙盒体误把相机挤贴地面
			if aabb.size.length() < 0.25 or aabb.size.y < 1.20:
				continue
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(maxf(aabb.size.x, 0.25), maxf(aabb.size.y, 0.25), maxf(aabb.size.z, 0.25))
			cs.shape = bx
			cs.position = aabb.get_center()
			body.add_child(cs)
	elif mode == "tree":
		var has_trunk := false
		var trunk_aabb := AABB()
		var has_canopy := false
		var canopy_aabb := AABB()
		var full_aabb: AABB = meshes[0]["aabb"]
		for entry in meshes:
			var aabb: AABB = entry["aabb"]
			full_aabb = full_aabb.merge(aabb)
			var nm := String(entry["name"]).to_lower()
			if nm.contains("trunk") or nm.contains("bark") or nm.contains("bare"):
				trunk_aabb = aabb if not has_trunk else trunk_aabb.merge(aabb)
				has_trunk = true
			elif nm.contains("crown") or nm.contains("needle") or nm.contains("leaf") or nm.contains("canopy"):
				canopy_aabb = aabb if not has_canopy else canopy_aabb.merge(aabb)
				has_canopy = true

		# 1. 树干实体柱体碰撞
		var t_box := trunk_aabb if has_trunk else AABB(
			Vector3(full_aabb.get_center().x - 0.35, full_aabb.position.y, full_aabb.get_center().z - 0.35),
			Vector3(0.70, maxf(full_aabb.size.y * 0.65, 2.4), 0.70)
		)
		var cs_trunk := CollisionShape3D.new()
		var cyl_t := CylinderShape3D.new()
		cyl_t.radius = clampf(maxf(t_box.size.x, t_box.size.z) * 0.28, 0.28, 0.68)
		cyl_t.height = maxf(t_box.size.y, 1.8)
		cs_trunk.shape = cyl_t
		cs_trunk.position = t_box.get_center()
		body.add_child(cs_trunk)

		# 2. 树冠核心密叶防穿模圆柱（防止低垂枝叶糊住镜头）
		if has_canopy and canopy_aabb.size.length() > 0.6:
			var cs_can := CollisionShape3D.new()
			var cyl_c := CylinderShape3D.new()
			cyl_c.radius = clampf(minf(canopy_aabb.size.x, canopy_aabb.size.z) * 0.36, 0.75, 2.15)
			cyl_c.height = maxf(canopy_aabb.size.y * 0.78, 1.1)
			cs_can.shape = cyl_c
			cs_can.position = canopy_aabb.get_center()
			body.add_child(cs_can)
	else:
		var merged: AABB = meshes[0]["aabb"]
		for i in range(1, meshes.size()):
			merged = merged.merge(meshes[i]["aabb"])
		if merged.size.length() > 0.25:
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(maxf(merged.size.x * 0.92, 0.25), maxf(merged.size.y * 0.94, 0.25), maxf(merged.size.z * 0.92, 0.25))
			cs.shape = bx
			cs.position = merged.get_center()
			body.add_child(cs)

	if body.get_child_count() > 0:
		root.add_child(body)


func _collect_mesh_aabbs(node: Node, rel_xform: Transform3D, out: Array[Dictionary]) -> void:
	for c in node.get_children():
		if c is Node3D:
			var n3 := c as Node3D
			var child_xf := rel_xform * n3.transform
			if n3 is MeshInstance3D:
				var mi := n3 as MeshInstance3D
				if mi.mesh != null:
					var local_aabb := mi.mesh.get_aabb()
					var xf_aabb := child_xf * local_aabb
					out.append({"name": mi.name, "aabb": xf_aabb})
			_collect_mesh_aabbs(n3, child_xf, out)


func _load_packed(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path] as PackedScene
	var res := load(path)
	if res is PackedScene:
		_scene_cache[path] = res
		return res
	return null
