class_name FieldBag
extends Node2D
## 一个袋内局部坐标系。放入成功才发出 committed。外部调用方保留来源直至收到回执。
signal committed(id: String)
signal reverted(id: String)
signal piece_spilled(uid: int, item_id: String)

signal settled()

const RULES := BagGeometry.RULES

var bag_id: String
var inner: Vector2
var bodies: Array[FieldPiece] = []
var held: FieldPiece
var pending: FieldPiece
var closed := false
var inspecting := false
var _lid: CollisionShape2D
var _lip: float
var _saved: Dictionary = {}
var _settling := false
var _target: Vector2
var _grab_offset: Vector2
var _angle: float
var _still := 0.0
var _duration := 0.0


func setup(id: String) -> bool:
	var is_wh: bool = ItemsCatalog.is_warehouse_bag(id)
	var texture_path := "" if is_wh else str(FieldArt.BOOK.get_entry(id).get("bag_path", ""))
	if (not ItemsCatalog.is_bag(id) and not is_wh) or bag_id != "":
		return false
	bag_id = id
	inner = FieldArt.bag_size(id)
	_lip = BagGeometry.lip(id)
	if not texture_path.is_empty() and ResourceLoader.exists(texture_path):
		var skin := Sprite2D.new()
		var tex := load(texture_path) as Texture2D
		skin.texture = tex
		skin.centered = false
		skin.position = Vector2(-72, -110)
		if tex != null:
			var tex_sz := tex.get_size()
			if tex_sz.x > 1.0 and tex_sz.y > 1.0:
				var target_outer := inner + Vector2(144.0, 200.0)
				skin.scale = Vector2(target_outer.x / tex_sz.x, target_outer.y / tex_sz.y)
		skin.z_index = -1
		add_child(skin)
	var walls := StaticBody2D.new()
	add_child(walls)
	for rect in BagGeometry.walls(id):
		_wall(walls, rect)
	_lid = _wall(walls, Rect2(0, -20, inner.x, 20))
	_lid.disabled = true
	queue_redraw()
	return true


func _wall(walls: StaticBody2D, rect: Rect2) -> CollisionShape2D:
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	collider.shape = shape
	collider.position = rect.get_center()
	walls.add_child(collider)
	return collider


func busy() -> bool:
	return held != null or _settling


func toggle_lid() -> void:
	if busy():
		return
	closed = not closed
	_lid.disabled = not closed
	queue_redraw()


func _draw() -> void:
	if ItemsCatalog.is_warehouse_bag(bag_id):
		_draw_wooden_crate()
	elif get_child_count() == 1:
		draw_rect(Rect2(Vector2.ZERO, inner), Color("5c382b"))
	if closed:
		draw_rect(Rect2(0, -17, inner.x, 17), Color("aa6237"))
		draw_dashed_line(Vector2(0, -8), Vector2(inner.x, -8), Color("ffe186"), 2.0)
	if inspecting:
		draw_rect(Rect2(Vector2.ZERO, inner), Color("acf5d2"), false, 2.0)


func _draw_wooden_crate() -> void:
	var w: float = inner.x
	var h: float = inner.y
	var beam: float = 22.0
	# 外圈暖木框投影与厚实木壁（左、右、底，上方敞口便于投掷物品）
	draw_rect(Rect2(-beam - 4.0, -8.0, w + (beam + 4.0) * 2.0, h + beam + 14.0), Color(0.18, 0.11, 0.06, 0.28))
	# 内部深暖橡木背板 + 横向木板拼缝
	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.36, 0.25, 0.16, 0.96))
	var plank_h: float = 56.0
	var y_pos: float = plank_h
	while y_pos < h:
		draw_line(Vector2(0.0, y_pos), Vector2(w, y_pos), Color(0.24, 0.16, 0.10, 0.55), 2.0)
		draw_line(Vector2(0.0, y_pos + 2.0), Vector2(w, y_pos + 2.0), Color(0.46, 0.34, 0.23, 0.35), 1.5)
		y_pos += plank_h
	# 内腔顶部柔和阴影，增强立体纵深感
	draw_rect(Rect2(0.0, 0.0, w, 18.0), Color(0.14, 0.09, 0.05, 0.28))
	# 左右侧厚木柱与底板横梁
	var wood_col := Color(0.62, 0.44, 0.27, 1.0)
	var wood_hi := Color(0.76, 0.58, 0.38, 1.0)
	var wood_edge := Color(0.32, 0.21, 0.12, 1.0)
	var left_beam := Rect2(-beam, -10.0, beam, h + beam + 10.0)
	var right_beam := Rect2(w, -10.0, beam, h + beam + 10.0)
	var bot_beam := Rect2(-beam, h, w + beam * 2.0, beam)
	draw_rect(left_beam, wood_col)
	draw_rect(right_beam, wood_col)
	draw_rect(bot_beam, wood_col)
	# 木框高光与描边
	draw_rect(Rect2(-beam + 2.0, -8.0, 4.0, h + beam + 4.0), wood_hi)
	draw_rect(Rect2(w + 2.0, -8.0, 4.0, h + beam + 4.0), wood_hi)
	draw_rect(Rect2(-beam + 2.0, h + 2.0, w + beam * 2.0 - 4.0, 4.0), wood_hi)
	draw_rect(left_beam, wood_edge, false, 2.0)
	draw_rect(right_beam, wood_edge, false, 2.0)
	draw_rect(bot_beam, wood_edge, false, 2.0)
	# 四角锻铁包角与黄铜铆钉
	var iron := Color(0.28, 0.25, 0.22, 0.95)
	var rivet := Color(0.84, 0.68, 0.38, 1.0)
	for pt: Vector2 in [Vector2(-beam * 0.5, 4.0), Vector2(w + beam * 0.5, 4.0), Vector2(-beam * 0.5, h + beam * 0.5), Vector2(w + beam * 0.5, h + beam * 0.5)]:
		draw_rect(Rect2(pt - Vector2(8.0, 8.0), Vector2(16.0, 16.0)), iron)
		draw_circle(pt, 3.0, rivet)


func debug_shapes(enabled: bool) -> void:
	inspecting = enabled
	queue_redraw()
	for body in bodies:
		body.show_shapes = enabled
		body.queue_redraw()


func _snapshot() -> void:
	_saved.clear()
	for body in bodies:
		_saved[body] = body.transform
		_reset_body_damping(body)
		# 静止凸包重新激活时不对接触点做零长度 CCD 扫掠。
		body.continuous_cd = RigidBody2D.CCD_MODE_DISABLED
		body.freeze = false
		body.sleeping = false


func _reset_body_damping(body: FieldPiece) -> void:
	body.linear_damp = RULES.linear_damping
	body.angular_damp = RULES.angular_damping


func offer(id: String, at_x: float, angle: float = 0.0, uid: int = 0) -> bool:
	if busy() or closed:
		return false
	var spec := FieldArt.footprint(id)
	if spec == null or spec.parts.is_empty():
		return false
	var box := spec.bounds_at(Transform2D(angle, Vector2.ZERO))
	if box.size.x + 2 * (_lip + 1) > inner.x:
		return false
	var piece := FieldPiece.new()
	if not piece.build(spec):
		piece.free()
		return false
	_snapshot()
	piece.position = Vector2(clampf(at_x, _lip + 1 - box.position.x, inner.x - _lip - 1 - box.end.x), -box.end.y - 6)
	piece.uid = uid
	piece.rotation = angle
	piece.show_shapes = inspecting
	add_child(piece)
	bodies.append(piece)
	pending = piece
	_begin_settle()
	return true


func drop_freefall(id: String, uid: int, angle: float = 0.0) -> bool:
	## 边境之旅自由落体投放：不阻塞、不等落稳，直接从袋口正中落下，塞满溢出自然滑落
	if uid > 0:
		for existing in bodies:
			if is_instance_valid(existing) and existing.uid == uid:
				return false
	var spec := FieldArt.footprint(id)
	if spec == null or spec.parts.is_empty():
		return false
	var box := spec.bounds_at(Transform2D(angle, Vector2.ZERO))
	var piece := FieldPiece.new()
	if not piece.build(spec):
		piece.free()
		return false
	var top_y := 0.0
	for b in bodies:
		_reset_body_damping(b)
		b.continuous_cd = RigidBody2D.CCD_MODE_DISABLED
		b.freeze = false
		b.sleeping = false
		var bb := b.spec.bounds_at(b.transform)
		top_y = minf(top_y, bb.position.y)
	var drop_x := clampf(inner.x * 0.5, _lip + 1.0 - box.position.x, inner.x - _lip - 1.0 - box.end.x)
	# 敞口背包允许向上堆叠：新物品始终从当前堆顶正上方自由落体，由物理引擎决定稳住还是滚落
	var drop_y := maxf(top_y - box.end.y - 10.0, -inner.y * 0.65)
	piece.position = Vector2(drop_x, drop_y)
	piece.uid = uid
	piece.rotation = angle
	piece.show_shapes = inspecting
	add_child(piece)
	bodies.append(piece)
	_begin_settle()
	return true


func _spill_piece(piece: FieldPiece) -> void:
	if piece == null or not is_instance_valid(piece):
		return
	var uid := piece.uid
	var item_id := piece.spec.item_id if piece.spec != null else ""
	if held == piece:
		held = null
	if pending == piece:
		pending = null
	bodies.erase(piece)
	_saved.erase(piece)
	if piece.get_parent() == self:
		remove_child(piece)
	piece.queue_free()
	piece_spilled.emit(uid, item_id)


func grab(point: Vector2) -> bool:
	# 边境之旅手感：背包内外随时可抓取整理，即使其他物品仍在自由落体中也不阻塞
	if held != null:
		return false
	for i in range(bodies.size() - 1, -1, -1):
		var body := bodies[i]
		if body.contains_point(point):
			for b in bodies:
				_reset_body_damping(b)
				b.freeze = false
				b.sleeping = false
			held = body
			held.sleeping = false
			held.gravity_scale = 0
			held.linear_damp = 0.0
			held.angular_damp = 0.5
			held.z_index = 1
			_grab_offset = (point - held.position).rotated(-held.rotation)
			_angle = held.rotation
			_target = point
			return true
	return false


func drag(point: Vector2) -> void:
	_target = point


func turn(radians: float) -> void:
	if held != null:
		_angle += radians


func _let_go() -> void:
	_reset_body_damping(held)
	held.z_index = 0
	held.gravity_scale = 1
	held.linear_velocity = Vector2.ZERO
	held.angular_velocity = 0
	held = null


func release() -> void:
	if held == null:
		return
	var dropped := held
	_let_go()
	# 仅拖到背包左右两侧外或底部外松手才丢弃；在袋口正上方任意高度松手都交给重力向上堆叠
	if dropped.position.x < -28.0 or dropped.position.x > inner.x + 28.0 or dropped.position.y > inner.y + 32.0:
		_spill_piece(dropped)
	_begin_settle()


func _begin_settle() -> void:
	_settling = true
	_still = 0.0
	_duration = 0.0
	for body in bodies:
		_reset_body_damping(body)


func _freeze_and_commit() -> void:
	for body in bodies:
		_reset_body_damping(body)
		body.continuous_cd = RigidBody2D.CCD_MODE_DISABLED
		body.linear_velocity = Vector2.ZERO
		body.angular_velocity = 0.0
		body.sleeping = true
		body.freeze = true
	_settling = false
	_saved.clear()
	if pending != null:
		var accepted := pending.spec.item_id
		pending = null
		committed.emit(accepted)
	settled.emit()


func cancel() -> void:
	if not busy():
		return
	if held != null:
		_let_go()
	var id := ""
	if pending != null:
		id = pending.spec.item_id
		bodies.erase(pending)
		remove_child(pending)
		pending.queue_free()
		pending = null
	for piece: FieldPiece in _saved:
		_reset_body_damping(piece)
		piece.continuous_cd = RigidBody2D.CCD_MODE_DISABLED
		piece.freeze = true
		piece.transform = _saved[piece]
		piece.linear_velocity = Vector2.ZERO
		piece.angular_velocity = 0.0
		piece.sleeping = true
	_saved.clear()
	_settling = false
	reverted.emit(id)


func _physics_process(delta: float) -> void:
	if busy():
		var spilled_list: Array[FieldPiece] = []
		for piece in bodies:
			if piece == held:
				continue
			# 敞口背包：允许在袋口上方（y < 0）正常物理堆叠；仅真正从左右滚落或跌出底部时才滑落丢出，绝不回滚
			if not piece.transform.is_finite() or piece.position.x < -38.0 or piece.position.x > inner.x + 38.0 or piece.position.y > inner.y + 42.0 or piece.position.y < -inner.y * 1.25:
				spilled_list.append(piece)
		for sp in spilled_list:
			_spill_piece(sp)
	if held != null:
		var dest := _target - _grab_offset.rotated(held.rotation)
		var extent := held.spec.bounds_at(Transform2D(held.rotation, Vector2.ZERO))
		# 袋口开放，允许向上拖出袋外丢弃；在袋内时贴合底壁与侧壁
		if dest.y + extent.end.y > 0.0 and dest.x > -24.0 and dest.x < inner.x + 24.0:
			dest.x = clampf(dest.x, -extent.position.x, inner.x - extent.end.x)
			dest.y = minf(dest.y, inner.y - extent.end.y)
		held.linear_velocity = ((dest - held.position) * 17.0).limit_length(RULES.drag_speed)
		held.angular_velocity = clampf(angle_difference(held.rotation, _angle) * 14.0, -4.2, 4.2)
		return
	if not _settling:
		return
	_duration += delta
	var damp_t := clampf((_duration - 0.45) / 0.95, 0.0, 1.0)
	var quiet := true
	var inside := true
	var inner_rect := Rect2(Vector2.ZERO, inner).grow(RULES.contact_tolerance)
	for body in bodies:
		if damp_t > 0.0:
			body.linear_damp = lerpf(RULES.linear_damping, 14.0, damp_t)
			body.angular_damp = lerpf(RULES.angular_damping, 20.0, damp_t)
			if body.linear_velocity.length() < 24.0 and absf(body.angular_velocity) < 0.8:
				body.linear_velocity *= maxf(0.50, 1.0 - damp_t * 0.40)
				body.angular_velocity *= maxf(0.45, 1.0 - damp_t * 0.45)
		var lin_v := body.linear_velocity.length()
		var ang_v := absf(body.angular_velocity)
		quiet = quiet and (body.sleeping or (lin_v < 7.0 and ang_v < 0.16))
		inside = inside and inner_rect.encloses(body.spec.bounds_at(body.transform))
	if quiet:
		_still += delta
	else:
		_still = maxf(0.0, _still - delta * 0.5)
	# 敞口自由堆叠：不再做边界落稳拦截或回滚，物理稳定或超时后直接自然定格
	if _still >= RULES.quiet_seconds or _duration > 1.45:
		_freeze_and_commit()


func has_penetration() -> bool:
	var tested: Array[Dictionary] = []
	for body in bodies:
		var entry := BagLayout.record(body.spec.item_id, body.transform)
		for other in tested:
			if BagLayout.overlaps(entry, other):
				return true
		tested.append(entry)
	return false


func load_pieces(items: Array[Dictionary], force := false) -> bool:
	if busy():
		if not force:
			return false
		if held != null:
			_let_go()
		if pending != null:
			bodies.erase(pending)
			if is_instance_valid(pending):
				if pending.get_parent() == self:
					remove_child(pending)
				pending.queue_free()
			pending = null
		_saved.clear()
		_settling = false
		_still = 0.0
		_duration = 0.0
	for piece in bodies:
		if is_instance_valid(piece):
			if piece.get_parent() == self:
				remove_child(piece)
			piece.queue_free()
	bodies.clear()
	for item in items:
		if not item.has("position_px"):
			continue
		var piece := FieldPiece.new()
		if not piece.build(BagGeometry.footprint(item.item_id)):
			piece.free()
			return false
		piece.uid = int(item.uid)
		piece.transform = BagLayout.pose(item)
		piece.continuous_cd = RigidBody2D.CCD_MODE_DISABLED
		piece.freeze = true
		add_child(piece)
		bodies.append(piece)
	return true


func remove_piece(uid: int) -> void:
	## 立即移除单个刚体（如喝水/食用/出售/穿戴后），唤醒其余物品自然受重力下落并触发视图刷新
	for i in range(bodies.size() - 1, -1, -1):
		var piece := bodies[i]
		if is_instance_valid(piece) and piece.uid == uid:
			if held == piece:
				held = null
			bodies.remove_at(i)
			remove_child(piece)
			piece.queue_free()
	for body in bodies:
		if is_instance_valid(body):
			body.freeze = false
			body.sleeping = false
	if not bodies.is_empty():
		_begin_settle()
	else:
		_settling = false
		settled.emit()


func poses() -> Dictionary:
	var result := {}
	for piece in bodies:
		result[piece.uid] = piece.transform
	return result


func settle_layout() -> void:
	## 已移除强制落稳检测：敞口背包完全交由自由物理下落，不再触发冻结回滚
	if not bodies.is_empty():
		for body in bodies:
			if is_instance_valid(body):
				body.freeze = false
				body.sleeping = false
		settled.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel()
