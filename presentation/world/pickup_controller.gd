class_name PickupController
extends Node3D
## V1.2 路边可拾取物品与工具节点控制器（修复 SL 刷物资、保底静默吞掉、隔空拾取、拖拽暂停与路边表现/入包尺寸解耦）

signal pickup_requested(item_id: String, node: Node3D, direct_consume: bool, planar_angle_deg: int)
signal hover_changed(item_name: String)
signal drag_state_changed(is_dragging: bool)
signal pickup_sighted(item_id: String)
signal pickup_passed(item_id: String)

const MAX_ACTIVE_PICKUPS: int = 8
const MAX_INTERACT_DIST_M: float = INF # 已取消拾取距离限制：镜头前所有可见可拾取物均可直接点击/拖入背包
const ROADSIDE_DISPLAY_SCALE: float = 1.0 # 路边拾取表现尺寸与入包物理 cm 尺寸完全分离
const CLICK_TOLERANCE_PX: float = 64.0
const QUICK_CLICK_MAX_MS: int = 280
const QUICK_CLICK_TOLERANCE_PX: float = 128.0
const DRAG_DETACH_PX: float = 12.0
const BAG_DROP_EXPAND_PX: float = 28.0

var registry: AssetRegistry
var camera: Camera3D

var active_pickups: Array[Dictionary] = []
var hovered_pickup: Dictionary = {}
var dragged_pickup: Dictionary = {}
var drag_start_mouse: Vector2 = Vector2.ZERO
var drag_start_msec: int = 0
var release_position: Vector2 = Vector2.INF
var drag_planar_angle_deg: int = 0
var _placement_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _outline_anim_t: float = 0.0
var is_winter: bool = false
var _carrier_nodes: Array[Node3D] = []


func setup(p_registry: AssetRegistry, p_camera: Camera3D) -> void:
	registry = p_registry
	camera = p_camera


func is_dragging() -> bool:
	return not dragged_pickup.is_empty()


func reset(seed_val: int, travel_z: float, spawn_starters: bool = true) -> void:
	cancel_drag()
	hovered_pickup = {}
	hover_changed.emit("")
	for p in active_pickups.duplicate():
		var n: Node3D = p.get("node", null)
		if is_instance_valid(n):
			n.queue_free()
	active_pickups.clear()
	for c in _carrier_nodes:
		if is_instance_valid(c):
			c.queue_free()
	_carrier_nodes.clear()

	_placement_rng.seed = seed_val ^ 0x5A17
	# 修复 P1 SL 刷物资：仅新开局放置开局 4 件可见物（覆盖河里/树上/路边生态），读档时绝不强刷
	if spawn_starters:
		var starter: Array[String] = ["W01", "W02", "W13", "M01"]
		for i in range(starter.size()):
			spawn_pickup(starter[i], travel_z - 4.8 - float(i) * 4.2, true)


func _get_item_display_color(item_id: String) -> Color:
	if ItemsCatalog.is_tool_node(item_id):
		match item_id:
			"NODE_W":
				return Color(0.55, 0.36, 0.20)
			"NODE_A":
				return Color(0.72, 0.45, 0.30)
			_:
				return Color(0.64, 0.56, 0.48)
	var spec := ItemsCatalog.get_item(item_id)
	var cat := String(spec.get("cat", "material"))
	match cat:
		"food_drink":
			return Color(0.32, 0.72, 0.92) if item_id == "W01" else Color(0.86, 0.38, 0.28)
		"plant":
			return Color(0.34, 0.76, 0.38)
		"craft":
			return Color(0.88, 0.72, 0.32)
		"equipment":
			return Color(0.52, 0.56, 0.78)
		_:
			return Color(0.74, 0.64, 0.46)


func spawn_pickup(item_id: String, z_pos: float, is_guaranteed: bool = false) -> void:
	var is_node := ItemsCatalog.is_tool_node(item_id)
	if not is_node and not ItemsCatalog.has_item(item_id):
		return

	# 修复 P1：2年保底水/食与开荒保底绝不被 MAX_ACTIVE_PICKUPS 静默吞掉
	if active_pickups.size() >= MAX_ACTIVE_PICKUPS:
		if not is_guaranteed:
			return
		var evict_idx := -1
		for i in range(active_pickups.size()):
			if not bool(active_pickups[i].get("guaranteed", false)):
				evict_idx = i
				break
		if evict_idx == -1:
			evict_idx = 0
		var old_n: Node3D = active_pickups[evict_idx].get("node", null)
		if is_instance_valid(old_n):
			old_n.queue_free()
		active_pickups.remove_at(evict_idx)

	var side := -1.0 if _placement_rng.randf() < 0.5 else 1.0
	var lat_off := side * _placement_rng.randf_range(1.15, 1.85)
	var hab := FieldArt.habitat_for(item_id)
	var disp_name := String(ItemsCatalog.get_tool_node(item_id).get("name", item_id)) if is_node else ItemsCatalog.get_item_name(item_id)
	if item_id == "W13":
		disp_name = "鲜鱼（浅水可拾取）"
	var col := _get_item_display_color(item_id)
	var node := registry.instantiate_pickup(item_id, col)
	var uses_glb := bool(node.get_meta("uses_glb", false))
	var pos := FieldArt.habitat_position(item_id, z_pos, lat_off, is_winter, uses_glb)
	node.position = pos
	node.scale = Vector3.ONE * ROADSIDE_DISPLAY_SCALE
	if hab == "tree" and (item_id == "M12" or not is_winter):
		_spawn_tree_carrier(item_id, pos)
	add_child(node)

	var outline_mats := _apply_pickup_outline(node)

	active_pickups.append({
		"id": item_id,
		"name": disp_name,
		"habitat": hab,
		"node": node,
		"outline_mats": outline_mats,
		"outline_phase": _placement_rng.randf_range(0.0, TAU),
		"origin": node.position,
		"guaranteed": is_guaranteed,
	})


func _apply_pickup_outline(item_node: Node3D) -> Array[StandardMaterial3D]:
	## 3D 模型轮廓高亮描边（反面外扩材质叠层，不铺地面圆圈）
	var mats: Array[StandardMaterial3D] = []
	if item_node == null:
		return mats
	var stack: Array[Node] = [item_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		if cur.name == "TreeBranchPerch" or cur.name == "CollectibleRipple":
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var local_len := mi.mesh.get_aabb().size.length()
				var world_scale := maxf(mi.global_transform.basis.get_scale().length() / sqrt(3.0), 0.0001)
				var world_len := local_len * world_scale
				var world_thick := clampf(world_len * 0.026, 0.011, 0.024)
				var mat := StandardMaterial3D.new()
				mat.cull_mode = BaseMaterial3D.CULL_FRONT
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
				mat.grow = true
				mat.grow_amount = world_thick / world_scale
				mat.albedo_color = Color(1.0, 0.95, 0.76, 0.40)
				mat.render_priority = 1
				mi.material_overlay = mat
				mats.append(mat)
		for ch in cur.get_children():
			stack.append(ch)
	return mats


func _spawn_tree_carrier(item_id: String, item_pos: Vector3) -> void:
	## 为树上采集物生成真实扎根地面的灌木/阔叶树/松树载体（采走物品后树木仍留在场景中）
	if registry == null:
		return
	var road_x: float = RoadStreamer.get_road_x(item_pos.z)
	var away_sign: float = 1.0 if item_pos.x >= road_x else -1.0
	var glb_path: String = "res://assets/3d/env/env_bush_01.glb"
	var carrier_x: float = item_pos.x
	var carrier_scale: float = 1.25
	var sink_y: float = 0.10
	if item_id == "W02":
		var bushes: Array[String] = [
			"res://assets/3d/env/env_bush_01.glb",
			"res://assets/3d/env/env_bush_02.glb",
			"res://assets/3d/env/env_bush_03.glb",
		]
		glb_path = bushes[_placement_rng.randi_range(0, bushes.size() - 1)]
		carrier_x = item_pos.x + away_sign * 0.08
		carrier_scale = _placement_rng.randf_range(1.18, 1.38)
		sink_y = 0.10
	elif item_id == "M12":
		var pines: Array[String] = [
			"res://assets/3d/env/env_tree_pine_01.glb",
			"res://assets/3d/env/env_tree_pine_02.glb",
		]
		glb_path = pines[_placement_rng.randi_range(0, pines.size() - 1)]
		carrier_x = item_pos.x + away_sign * 0.30
		carrier_scale = _placement_rng.randf_range(0.76, 0.88)
		sink_y = 0.18
	else:
		var trees: Array[String] = [
			"res://assets/3d/env/env_tree_broadleaf_01.glb",
			"res://assets/3d/env/env_tree_broadleaf_02.glb",
		]
		glb_path = trees[_placement_rng.randi_range(0, trees.size() - 1)]
		carrier_x = item_pos.x + away_sign * 0.48
		carrier_scale = _placement_rng.randf_range(0.78, 0.90)
		sink_y = 0.18
	if not ResourceLoader.exists(glb_path):
		return
	var carrier: Node3D = registry.instantiate_glb(glb_path, null, Color.WHITE)
	if carrier == null:
		return
	var gy: float = RoadStreamer.get_terrain_height(carrier_x, item_pos.z)
	carrier.position = Vector3(carrier_x, gy - sink_y, item_pos.z)
	carrier.rotation.y = _placement_rng.randf_range(0.0, TAU)
	carrier.scale = Vector3.ONE * carrier_scale
	add_child(carrier)
	_carrier_nodes.append(carrier)


func update_pickups(delta: float, travel_z: float) -> void:
	_outline_anim_t += delta
	for ci in range(_carrier_nodes.size() - 1, -1, -1):
		var c: Node3D = _carrier_nodes[ci]
		if not is_instance_valid(c) or c.position.z > travel_z + 10.0:
			if is_instance_valid(c):
				c.queue_free()
			_carrier_nodes.remove_at(ci)
	var hov_node: Node3D = hovered_pickup.get("node", null)
	var drag_node: Node3D = dragged_pickup.get("node", null)
	for i in range(active_pickups.size() - 1, -1, -1):
		var p: Dictionary = active_pickups[i]
		var n: Node3D = p.get("node", null)
		if not is_instance_valid(n):
			if drag_node == n:
				dragged_pickup = {}
				drag_state_changed.emit(false)
			if hov_node == n:
				hovered_pickup = {}
				hover_changed.emit("")
			active_pickups.remove_at(i)
			continue
		var omats: Array = p.get("outline_mats", [])
		if drag_node == n:
			for m in omats:
				if m is StandardMaterial3D:
					(m as StandardMaterial3D).albedo_color.a = 0.0
			continue
		if n.position.z > travel_z + 6.5:
			var passed_id: String = String(p.get("id", ""))
			if hov_node == n:
				hovered_pickup = {}
				hover_changed.emit("")
			n.queue_free()
			active_pickups.remove_at(i)
			if passed_id != "":
				pickup_passed.emit(passed_id)
			continue
		if not bool(p.get("sighted", false)) and n.position.z >= travel_z - 16.0 and n.position.z <= travel_z - 1.5:
			p["sighted"] = true
			var sighted_id: String = String(p.get("id", ""))
			if sighted_id != "":
				pickup_sighted.emit(sighted_id)
		var phase := float(p.get("outline_phase", 0.0))
		var hab := String(p.get("habitat", ""))
		var orig: Vector3 = p.get("origin", n.position)
		if hab == "river":
			# 浅水鲜鱼轻游摆尾 + 水面波光脉冲
			var swim_t := _outline_anim_t * 1.65 + phase
			n.position = orig + Vector3(sin(swim_t) * 0.22, sin(swim_t * 1.4) * 0.025, cos(swim_t * 0.8) * 0.14)
			n.rotation.y = sin(swim_t * 1.1) * 0.42
			var rip := n.get_node_or_null("CollectibleRipple") as MeshInstance3D
			if rip != null:
				var rp := 0.85 + 0.28 * (0.5 + 0.5 * sin(_outline_anim_t * 2.8 + phase))
				rip.scale = Vector3(rp, 1.0, rp)
		elif hab == "tree":
			# 树枝低挂轻晃
			n.rotation.z = sin(_outline_anim_t * 1.4 + phase) * 0.06
		elif not bool(n.get_meta("uses_glb", false)):
			n.rotation.y += delta * 0.9
		if not omats.is_empty():
			var pulse := 0.5 + 0.5 * sin(_outline_anim_t * 2.2 + phase)
			var is_hov := (hov_node == n)
			var base_a := 0.44 if hab == "river" else 0.30
			var alpha := 0.82 if is_hov else (base_a + 0.16 * pulse)
			for m in omats:
				if m is StandardMaterial3D:
					(m as StandardMaterial3D).albedo_color.a = alpha


func cancel_drag() -> void:
	if not dragged_pickup.is_empty():
		var n: Node3D = dragged_pickup.get("node", null)
		if is_instance_valid(n):
			n.position = dragged_pickup.get("origin", n.position)
			n.show()
		dragged_pickup = {}
		drag_planar_angle_deg = 0
		drag_state_changed.emit(false)


func rotate_dragged_planar(step_dir: int = 1) -> Dictionary:
	if dragged_pickup.is_empty():
		return {}
	drag_planar_angle_deg = posmod(drag_planar_angle_deg + signi(step_dir) * BagGeometry.RULES.turn_degrees, 360)
	return get_dragged_preview()


func get_dragged_preview() -> Dictionary:
	if dragged_pickup.is_empty():
		return {}
	return {
		"item_id": String(dragged_pickup.get("id", "")),
		"planar_angle_deg": drag_planar_angle_deg,
	}


func handle_input(event: InputEvent, bag_rect: Rect2, allow_interact: bool, player_pos: Vector3) -> bool:
	## 严格左键负责拾取与拖入背包（Shift+左键可直接食用），右键留给世界镜头 360° 环绕，互不抢占
	if not allow_interact or camera == null:
		if not dragged_pickup.is_empty():
			cancel_drag()
		return false

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var hit := _pick_under_mouse(mb.position, player_pos)
				if not hit.is_empty():
					dragged_pickup = hit
					drag_start_mouse = mb.position
					drag_start_msec = Time.get_ticks_msec()
					drag_planar_angle_deg = 0
					drag_state_changed.emit(true)
					return true
			else:
				if not dragged_pickup.is_empty():
					var p := dragged_pickup
					var planar_deg := drag_planar_angle_deg
					var elapsed_ms := Time.get_ticks_msec() - drag_start_msec
					dragged_pickup = {}
					drag_planar_angle_deg = 0
					drag_state_changed.emit(false)
					var dist := mb.position.distance_to(drag_start_mouse)
					var n: Node3D = p.get("node", null)
					var drop_rect := bag_rect.grow(BAG_DROP_EXPAND_PX) if bag_rect.has_area() else Rect2()
					var in_bag := drop_rect.has_point(mb.position)
					release_position = mb.position if in_bag else Vector2.INF
					if is_instance_valid(n):
						n.show()
					var is_click := (dist <= CLICK_TOLERANCE_PX) or (elapsed_ms <= QUICK_CLICK_MAX_MS and dist <= QUICK_CLICK_TOLERANCE_PX)
					if is_instance_valid(n) and (in_bag or is_click):
						# 拒收时仍在原先的地面落点。成功的请求由调用方移除。
						n.position = p["origin"]
						var direct_eat := mb.shift_pressed and ItemsCatalog.is_consumable(String(p["id"]))
						pickup_requested.emit(String(p["id"]), n, direct_eat, planar_deg)
					elif is_instance_valid(n):
						n.position = p["origin"]
					return true

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if not dragged_pickup.is_empty():
			var n: Node3D = dragged_pickup.get("node", null)
			if is_instance_valid(n) and mm.position.distance_to(drag_start_mouse) >= DRAG_DETACH_PX:
				var ray_origin := camera.project_ray_origin(mm.position)
				var ray_dir := camera.project_ray_normal(mm.position)
				n.position = ray_origin + ray_dir * 4.5
				n.visible = not bag_rect.has_point(mm.position) or ItemsCatalog.is_tool_node(dragged_pickup.id)
			return true
		else:
			var hit := _pick_under_mouse(mm.position, player_pos)
			var prev_node: Node3D = hovered_pickup.get("node", null)
			var next_node: Node3D = hit.get("node", null)
			if prev_node != next_node:
				if is_instance_valid(prev_node):
					prev_node.scale = Vector3.ONE * ROADSIDE_DISPLAY_SCALE
				hovered_pickup = hit
				if is_instance_valid(next_node):
					next_node.scale = Vector3.ONE * (ROADSIDE_DISPLAY_SCALE * 1.25)
					hover_changed.emit(String(hit.get("name", "")))
				else:
					hover_changed.emit("")
	return false


func consume_pickup_node(node: Node3D) -> void:
	for i in range(active_pickups.size() - 1, -1, -1):
		if active_pickups[i].get("node", null) == node:
			active_pickups.remove_at(i)
			break
	if dragged_pickup.get("node", null) == node:
		dragged_pickup = {}
		drag_state_changed.emit(false)
	if hovered_pickup.get("node", null) == node:
		hovered_pickup = {}
		hover_changed.emit("")
	if is_instance_valid(node):
		node.queue_free()


func _pick_under_mouse(mouse_pos: Vector2, _player_pos: Vector3) -> Dictionary:
	## 取消拾取距离上限：镜头前方所有可见实物按网格命中，旧资产保留原有屏幕半径。
	var best: Dictionary = {}
	var best_dist := INF
	for p in active_pickups:
		var n: Node3D = p.get("node", null)
		if not is_instance_valid(n) or not n.is_visible_in_tree() or n.is_queued_for_deletion():
			continue
		if camera.is_position_behind(n.global_position):
			continue
		var d := camera.unproject_position(n.global_position).distance_to(mouse_pos)
		if n.has_meta("field_visual"):
			d = FieldArt.hit_distance(n, camera, mouse_pos)
		elif d >= 44.0:
			continue
		else:
			d += 200.0
		if d < best_dist:
			best_dist = d
			best = p
	return best
