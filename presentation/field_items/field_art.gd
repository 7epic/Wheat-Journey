class_name FieldArt
extends BagGeometry
## 三维地图表现。物品与行囊共用 BagGeometry 的 ID 索引。


static func habitat_for(id: String) -> String:
	var cat_hab := ItemsCatalog.get_item_habitat(id)
	if not cat_hab.is_empty():
		return cat_hab
	return str(BOOK.get_entry(id).get("habitat", ""))


static func roadside_x(id: String, z: float, offset: float) -> float:
	# 只调整路侧/河溪/树冠生态表现，不调用随机数、不改刷新纵坐标与交互距离。
	var road := RoadStreamer.get_road_x(z)
	match habitat_for(id):
		"river":
			if RoadStreamer.get_creek_presence(z) < 0.42:
				return road - clampf(1.55 + absf(offset) * 0.18, 1.45, 2.25)
			var clat := RoadStreamer.get_creek_lat(z)
			var chw := RoadStreamer.get_creek_half_w(z)
			# 贴近靠路一侧浅滩（+lat_norm），在镜头左侧视野中清晰可见且不远离道路
			var lat_norm := clampf(0.32 + absf(offset) * 0.12, 0.26, 0.56)
			return road + clat + lat_norm * chw
		"tree":
			# 树上采集物靠林缘低枝/树干一侧（避开溪流中央，优先道路右侧或远离溪流侧）
			var tree_side := 1.0 if offset >= 0.0 else -1.0
			if tree_side < 0.0 and RoadStreamer.get_creek_lat(z) + RoadStreamer.get_creek_half_w(z) * 1.6 > -2.4:
				tree_side = 1.0
			return road + tree_side * (2.05 + absf(offset) * 0.20)
		"bank":
			var shore := RoadStreamer.get_creek_lat(z) + RoadStreamer.get_creek_half_w(z) * 1.67
			return road + clampf(shore + absf(offset) * 0.16, -3.4, -1.45)
		"field":
			var patch := 1.0 if int(absf(z) / RoadStreamer.CHUNK_LENGTH) % 2 == 0 else -1.0
			if patch < 0.0 and RoadStreamer.get_creek_lat(z) + RoadStreamer.get_creek_half_w(z) * 1.7 > -2.0:
				patch = 1.0
			return road + patch * (1.67 + absf(offset) * 0.18)
		"wood":
			return road + signf(offset) * (1.41 + absf(offset) * 0.25)
	return road + offset


static func habitat_position(id: String, z: float, offset: float, is_winter: bool, uses_glb: bool) -> Vector3:
	var hab := habitat_for(id)
	var x_pos := roadside_x(id, z, offset)
	var ry := RoadStreamer.get_road_y(z)
	if hab == "river":
		if RoadStreamer.get_creek_presence(z) >= 0.42:
			# 溪流水面约在 ry - 0.18，鲜鱼略微破水贴面游动，避免沉入水底看不见
			return Vector3(x_pos, ry - 0.13, z)
		var bank_y := RoadStreamer.get_terrain_height(x_pos, z)
		return Vector3(x_pos, bank_y + 0.12, z)
	var ground_y := RoadStreamer.get_terrain_height(x_pos, z)
	if hab == "tree":
		if id == "M12":
			return Vector3(x_pos, ground_y + 0.94, z)
		if not is_winter:
			var branch_h := 1.36 if id == "W09" else 0.58
			return Vector3(x_pos, ground_y + branch_h, z)
		# 冬季 W02/W09 仅生成道路补给（落回地面）
		var road := RoadStreamer.get_road_x(z)
		x_pos = road + offset
		ground_y = RoadStreamer.get_terrain_height(x_pos, z)
	var y_off := 0.0 if uses_glb else 0.34
	return Vector3(x_pos, ground_y + y_off, z)


static func prepare_world(model: Node3D) -> void:
	model.set_meta("uses_glb", true)
	# Each exported scene has one painted mesh. The BVH is shared with the Mesh.
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var visual := node as MeshInstance3D
		if visual.mesh != null:
			for surface in visual.mesh.get_surface_count():
				var source := visual.mesh.surface_get_material(surface) as StandardMaterial3D
				if source != null:
					source.vertex_color_use_as_albedo = true
					source.vertex_color_is_srgb = false
			model.set_meta("field_visual", visual)
			model.set_meta("field_surface", visual.mesh.generate_triangle_mesh())
			break


static func hit_distance(model: Node3D, camera: Camera3D, mouse: Vector2) -> float:
	var visual := model.get_meta("field_visual") as MeshInstance3D
	var surface := model.get_meta("field_surface") as TriangleMesh
	var inverse := visual.global_transform.affine_inverse()
	var origin := inverse * camera.project_ray_origin(mouse)
	# First sample the actual silhouette. Nearby rays allow picking slender stems.
	for offset in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var ray := camera.project_ray_normal(mouse + offset * 6.0)
		var hit := surface.intersect_ray(origin, inverse.basis * ray)
		if not hit.is_empty():
			var world_hit: Vector3 = visual.global_transform * (hit.position as Vector3)
			return camera.global_position.distance_to(world_hit) + (0.0 if offset == Vector2.ZERO else 100.0)
	# The ground contact point is also a useful aim point for low, irregular items.
	var dist := camera.unproject_position(model.global_position).distance_to(mouse)
	return 200.0 + dist if dist < 12.0 else INF
