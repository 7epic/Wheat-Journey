class_name PhysicalBagView
extends Control
## 独立二维世界，容器和刚体始终保持原比例。只缩放视口纹理，不缩放物理节点。
signal selection_changed(uid: int)
signal hover_changed(uid: int)
signal context_menu_requested(uid: int, screen_pos: Vector2)
signal piece_spilled(uid: int, item_id: String)
signal drag_started()
signal finished()
signal rolled_back()

const SCALE := 0.72
const MARGIN := Vector2(72, 168)
const RULES := BagGeometry.RULES
var display_scale: float = SCALE
var base_display_scale: float = SCALE
var max_display_size: Vector2 = Vector2.ZERO
var bag: FieldBag
var selected_uid := -1
var hover_uid := -1
var preview_id := ""
var _screen: TextureRect
var _viewport: SubViewport
var _ghost: Sprite2D
var _signature := -1
var _loaded := true
var defer_bind := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func(): _highlight(-1))
	_viewport = SubViewport.new()
	_viewport.world_2d = World2D.new()
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)
	_screen = TextureRect.new()
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_screen.texture = _viewport.get_texture()
	add_child(_screen)
	resized.connect(_center)


func _center() -> void:
	_screen.position = (size - _screen.size) * 0.5


func _install(id: String) -> void:
	if bag != null:
		_viewport.remove_child(bag)
		bag.queue_free()
	bag = FieldBag.new()
	bag.position = MARGIN
	_viewport.add_child(bag)
	bag.setup(id)
	bag.settled.connect(func():
		show_motion(false)
		finished.emit()
	)
	bag.reverted.connect(func(_id: String): rolled_back.emit())
	bag.piece_spilled.connect(func(uid: int, item_id: String): piece_spilled.emit(uid, item_id))
	_viewport.size = Vector2i(bag.inner + Vector2(144, 258))
	if max_display_size.x > 0.0 and max_display_size.y > 0.0:
		var fit_x: float = max_display_size.x / maxf(1.0, float(_viewport.size.x))
		var fit_y: float = max_display_size.y / maxf(1.0, float(_viewport.size.y))
		display_scale = minf(base_display_scale, minf(fit_x, fit_y))
	_screen.size = Vector2(_viewport.size) * display_scale
	custom_minimum_size = Vector2(_screen.size.x, _screen.size.y)
	_center()
	_ghost = null
	preview_id = ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree() and _viewport != null:
		show_motion(bag != null and bag.busy())


func bind(model: PhysicalBagContainer, force := false) -> bool:
	if defer_bind and not force:
		return _loaded
	if bag != null and bag.busy() and not force:
		return _loaded
	var stamp := hash([model.bag_id, model.instances])
	if force or stamp != _signature:
		if bag == null or model.bag_id != bag.bag_id:
			_install(model.bag_id)
		if force:
			preview({}, Vector2.ZERO)
		_loaded = bag.load_pieces(model.instances, force)
		_signature = stamp if _loaded else -1
		if model.find_instance_by_uid(selected_uid).is_empty():
			selected_uid = int(model.instances.back().uid) if not model.is_empty() else -1
		_highlight(-1)
		show_motion(false)
	return _loaded


func sync_signature(model: PhysicalBagContainer) -> void:
	## 自由落体定格回写坐标后同步签名，避免下一帧整包销毁重建刚体与贴图
	if model != null:
		_signature = hash([model.bag_id, model.instances])


func show_motion(moving: bool) -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if moving else SubViewport.UPDATE_ONCE


func screen_point(local: Vector2) -> Vector2:
	return _screen.global_position + (MARGIN + local) * display_scale


func bag_point(at: Vector2) -> Vector2:
	return (at - _screen.global_position) / display_scale - MARGIN


func drop_zone() -> Rect2:
	return Rect2(screen_point(Vector2(0, -120)), (bag.inner + Vector2(0, 120)) * display_scale)


func preview(data: Dictionary, at: Vector2) -> void:
	var id := str(data.get("item_id", ""))
	if preview_id != id:
		preview_id = id
		if _ghost != null:
			_ghost.queue_free()
			_ghost = null
		if id != "":
			_ghost = FieldPiece.picture(BagGeometry.footprint(id))
			if _ghost != null:
				bag.add_child(_ghost)
				_ghost.modulate.a = 0.85
				_ghost.z_index = 3
	if _ghost != null:
		_ghost.position = bag_point(at)
		_ghost.rotation = deg_to_rad(float(data.get("planar_angle_deg", 0)))
	if bag != null:
		show_motion(bag.busy() or _ghost != null)


func _at(point: Vector2) -> FieldPiece:
	for i in range(bag.bodies.size() - 1, -1, -1):
		var body := bag.bodies[i]
		if body.contains_point(point):
			return body
	return null


func _highlight(uid: int) -> void:
	hover_uid = uid
	hover_changed.emit(uid)
	if bag == null:
		return
	for piece in bag.bodies:
		piece.modulate = Color(1.25, 1.17, 1.04) if piece.uid == uid else Color.WHITE
	if not bag.busy():
		show_motion(false)


func drop_freefall(id: String, uid: int, angle: float = 0.0) -> bool:
	if bag == null:
		return false
	var ok := bag.drop_freefall(id, uid, angle)
	if ok:
		show_motion(true)
	return ok


func _gui_input(event: InputEvent) -> void:
	if bag == null or not _loaded:
		return
	if bag.held != null:
		return
	if event is InputEventMouse:
		var point := bag_point(global_position + event.position)
		var piece := _at(point)
		var uid := piece.uid if piece != null else -1
		if hover_uid != uid:
			_highlight(uid)
		if event is InputEventMouseButton:
			accept_event()
			if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and bag.grab(point):
				show_motion(true)
				selected_uid = bag.held.uid
				selection_changed.emit(selected_uid)
				drag_started.emit()
			elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and piece != null:
				selected_uid = piece.uid
				selection_changed.emit(selected_uid)
				context_menu_requested.emit(piece.uid, global_position + event.position)


func steer(event: InputEvent) -> void:
	if bag.held == null:
		# 整理落稳期间（无外部新物 pending）允许玩家直接再次伸手抓起包内物品继续摆
		if bag.pending == null and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var local_pt := bag_point(event.position)
			if bag.grab(local_pt):
				show_motion(true)
				selected_uid = bag.held.uid
				selection_changed.emit(selected_uid)
		return
	if event is InputEventMouseMotion:
		bag.drag(bag_point(event.position))
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			bag.release()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var direction := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			bag.turn(deg_to_rad(RULES.turn_degrees * direction * (event.factor if event.factor > 0 else 1.0)))
