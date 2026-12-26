extends Node
## Isolated fixture. Reuse the real trail and camera, without starting MainController or SaveManager.
const GROUPS := [
	["W01","W02","M01","M02","P09"],
	["P04","M09","M10","NODE_C"],
	["W08","W03","P03","P10","M12"],
	["P01","P02","P05","P06","P08"],
	["P07","M05","M03","W04","W09"],
	["M04","M11","B01","NODE_A","NODE_W"],
]
const TITLES := ["路边拾遗", "溪岸", "林下", "草甸", "秋收", "旅途材料"]
const BAGS := ["E09","E10","E11"]
# Stagger fixtures in the default camera. These are placements, never drop weights.
const OFFSETS := [
	[Vector2(0,2.8),Vector2(-1.37,0.1),Vector2(1.55,1),Vector2(0,4.7),Vector2(0,3.8)],
	[Vector2(-2.35,3.32),Vector2(-1.53,1.95),Vector2(-1.61,0.04),Vector2(-1.57,5.09)],
	[Vector2(1.78,0.28),Vector2(-1.69,0.4),Vector2(-1.53,2.66),Vector2(1.52,2.88),Vector2(-1.56,4.92)],
	[Vector2(1.59,0.11),Vector2(2.04,2.08),Vector2(1.47,3.5),Vector2(1.24,1.71),Vector2(2.07,5.25)],
	[Vector2(-1.44,0.14),Vector2(-1.65,1.85),Vector2(1.66,1.32),Vector2(1.68,3.72),Vector2(-1.5,4.63)],
	[Vector2(-1.37,0.42),Vector2(1.41,0.39),Vector2(-1.42,2.34),Vector2(1.62,3.67),Vector2(-1.7,5.0)],
]
const MAIN := preload("res://scenes/main.tscn")

var world := TrailWorld.new()
var session := JourneySession.new()
var layer := CanvasLayer.new()
var bag: FieldBag
var page := 0
var item_ids: Array = []
var index := 0
var label: Label
var hint: Label
var selected: Label
var art: TextureRect
var ghost: Sprite2D
var source: Node3D
var _at_x := 0.0
var _angle := 0.0
var _drop_rect: Rect2
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	var stage := MAIN.instantiate()
	stage.set_script(null)
	stage.get_node("Ground").free()
	add_child(stage)
	add_child(world)
	session.start_new_game(8754)
	session.clock.reset()
	session.phase = JourneySession.Phase.WALKING
	session.clock.set_paused("study", true)
	session.is_loaded_from_save = true # no initial roadside duplicates
	session.total_distance_m = 29.0
	world.setup(session, stage.get_node("Camera3D"), stage.get_node("Sun"), stage.get_node("WorldEnvironment"))
	world.pickup_requested.connect(_picked)
	add_child(layer)
	for key in ItemsCatalog.get_all_items():
		if FieldArt.BOOK.get_entry(key).has("body_path"):
			item_ids.append(key)
	_hud()
	set_bag("E10")
	change_page(0)
	world.pickup_hover_changed.connect(func(text: String):
		if not bag.busy():
			hint.text = text if text != "" else "左键拾取   ·   右键环绕   ·   滚轮缩放"
	)


func _panel(pos: Vector2, size: Vector2) -> Control:
	var panel := Panel.new()
	panel.position = pos
	panel.size = size
	var style := UiThemeHelper.make_panel_style(Color("33251ff2"), 18, 2)
	style.border_color = Color("b98b53")
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	return panel


func _text(host: Control, pos: Vector2, size: int, value: String, color: Color = Color("ffe9bc")) -> Label:
	var line := Label.new()
	line.text = value
	line.position = pos
	UiThemeHelper.style_label(line, size, color)
	host.add_child(line)
	return line


func _button(host: Control, pos: Vector2, text: String, action: Callable, width: float, accent := false) -> void:
	var button := UiThemeHelper.make_button(text, width, accent)
	button.add_theme_font_size_override("font_size", 19)
	button.position = pos
	button.custom_minimum_size.y = 43
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	host.add_child(button)


func _hud() -> void:
	var title := _panel(Vector2(36, 38), Vector2(460, 113))
	label = _text(title, Vector2(23, 14), 25, "")
	hint = _text(title, Vector2(24, 65), 17, "", Color("eac68a"))
	_button(title, Vector2(334, 16), "上一组", func(): change_page(-1), 106)
	_button(title, Vector2(334, 63), "下一组", func(): change_page(1), 106)
	var controls := _panel(Vector2(1392, 888), Vector2(492, 150))
	_text(controls, Vector2(24, 16), 20, "试装背包    ·    切换尺寸将清空样件")
	for i in BAGS.size():
		_button(controls, Vector2(24 + i * 69, 57), ["小","中","大"][i], set_bag.bind(BAGS[i]), 58, true)
	_button(controls, Vector2(239, 57), "开合", func(): bag.toggle_lid(), 88)
	_button(controls, Vector2(338, 57), "碰撞轮廓", func(): bag.debug_shapes(not bag.inspecting), 130)
	_text(controls, Vector2(23, 109), 18, "按住拖动    ·    滚轮旋转    ·    Esc 取消", Color("eac68a"))
	var dock := _panel(Vector2(36, 892), Vector2(570, 146))
	art = TextureRect.new()
	art.size = Vector2(112,112)
	art.position = Vector2(15,15)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dock.add_child(art)
	selected = _text(dock, Vector2(141, 23), 23, "")
	_button(dock, Vector2(141, 77), "上一件", _select.bind(-1), 105)
	_button(dock, Vector2(256, 77), "下一件", _select.bind(1), 105)
	_button(dock, Vector2(372, 77), "从袋口投放", _add_selected, 166, true)
	_select(0)


func _select(step: int) -> void:
	if item_ids.is_empty():
		selected.text = "缺少物品图稿"
		return
	index = posmod(index + step, item_ids.size())
	var id: String = item_ids[index]
	var spec := FieldArt.footprint(id)
	selected.text = "%s    %s     %02d / %02d" % [id, ItemsCatalog.get_item_name(id), index+1, item_ids.size()]
	art.texture = load(spec.image_path) if spec != null and ResourceLoader.exists(spec.image_path) else null


func _add_selected() -> void:
	if item_ids.is_empty() or world.is_dragging_pickup():
		return
	if bag.offer(item_ids[index], bag.inner.x * 0.5):
		hint.text = "正在落下…"
	else:
		hint.text = "请先打开背包并等待物件落稳"


func set_bag(id: String) -> void:
	if world.is_dragging_pickup():
		return
	if bag != null:
		bag.cancel()
		layer.remove_child(bag)
		bag.queue_free()
	bag = FieldBag.new()
	layer.add_child(bag)
	bag.setup(id)
	bag.position = Vector2(1638 - bag.inner.x * 0.5, 794 - bag.inner.y)
	_drop_rect = Rect2(bag.position - Vector2(0, 105), bag.inner + Vector2(0, 105))
	bag.committed.connect(_accepted)
	bag.reverted.connect(_rejected)
	hint.text = ItemsCatalog.get_item_name(id)


func change_page(step: int) -> void:
	_cancel_drag()
	page = posmod(page + step, GROUPS.size())
	world.visual_z = [29.0, 0.6, 11.0, 30.0, 33.0, 2.0][page] * -1.0
	world.camera_rig.reset()
	world.road_streamer.reset([2,1,2,0,2,1][page], world.visual_z)
	world.pickup_ctrl.reset(884 + page, world.visual_z, false)
	_rng.seed = 5135
	var slot := 0
	for key: String in GROUPS[page]:
		var offset: Vector2 = OFFSETS[page][slot]
		var z := world.visual_z - offset.y
		world.pickup_ctrl.spawn_pickup(key, z, true)
		var entry := world.pickup_ctrl.active_pickups.back() as Dictionary
		var node := entry.node as Node3D
		if offset.x != 0.0:
			var x := RoadStreamer.get_road_x(z) + offset.x
			node.position = Vector3(x, RoadStreamer.get_terrain_height(x, z), z)
		entry.origin = node.position
		slot += 1
	world._sync_transforms(0.0)
	label.text = "麦穗与爱情   /   " + TITLES[page]
	hint.text = "左键拾取   ·   右键环绕   ·   滚轮缩放"


func _harvest(key: String, node: Node3D) -> void:
	var rule := ItemsCatalog.get_tool_node(key)
	var tool := str(rule.adv_tool) if rule.adv_tool != "" else str(rule.basic_tool)
	var drops := ItemsCatalog.roll_tool_node_yield(tool, key, _rng)
	var at := node.position
	var side := signf(at.x - RoadStreamer.get_road_x(at.z))
	world.consume_pickup_node(node)
	var offset := 0
	for row in drops:
		for i in int(row.qty):
			var z := at.z + offset * 0.87
			var lateral: float = [1.93, 1.04, 1.68][offset]
			var x := RoadStreamer.get_road_x(z) + side * lateral
			world.pickup_ctrl.spawn_pickup(row.item_id, z)
			var entry := world.pickup_ctrl.active_pickups.back() as Dictionary
			entry.node.position = Vector3(x, RoadStreamer.get_terrain_height(x, z), z)
			entry.origin = entry.node.position
			offset += 1
	hint.text = "试用 " + ItemsCatalog.get_item_name(tool) + "，可拾取产物"


func _picked(id: String, node: Node3D, _direct: bool, _degrees: int) -> void:
	node.visible = true
	if ItemsCatalog.is_tool_node(id):
		_harvest(id, node)
	elif bag.offer(id, _at_x, _angle):
		source = node
		source.hide()
		session.clock.set_paused("await_bag", true)
		hint.text = "正在放入 " + ItemsCatalog.get_item_name(id)
	else:
		hint.text = "无法放入，请检查袋口"


func _accepted(id: String) -> void:
	session.clock.set_paused("await_bag", false)
	if is_instance_valid(source):
		world.consume_pickup_node(source)
		source = null
	hint.text = ItemsCatalog.get_item_name(id) + " 已落稳"


func _rejected(_id: String) -> void:
	session.clock.set_paused("await_bag", false)
	if is_instance_valid(source):
		source.show()
		source = null
	hint.text = "已恢复原位"


func _clear_ghost() -> void:
	if is_instance_valid(ghost):
		ghost.queue_free()
		ghost = null


func _cancel_drag() -> void:
	_clear_ghost()
	if world.is_dragging_pickup():
		world.pickup_ctrl.dragged_pickup.node.show()
	world.on_focus_lost()
	if bag != null:
		bag.cancel()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		_cancel_drag()


func _input(event: InputEvent) -> void:
	if bag == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE: _cancel_drag()
			KEY_R: change_page(0)
			KEY_SPACE: session.clock.set_paused("study", not session.clock.has_pause_reason("study"))
			KEY_LEFT: _select(-1)
			KEY_RIGHT: _select(1)
			KEY_ENTER: _add_selected()
			KEY_F3: bag.debug_shapes(not bag.inspecting)
			KEY_1: set_bag("E09")
			KEY_2: set_bag("E10")
			KEY_3: set_bag("E11")
		return
	if not event is InputEventMouse:
		return
	var mouse := event as InputEventMouse
	var p := mouse.position
	var button := event as InputEventMouseButton
	var turn := 0.0
	if button and button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		turn = (1.0 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0) * 0.175 * maxf(0.1, button.factor)
	if bag.held != null:
		if mouse is InputEventMouseMotion:
			bag.drag(p - bag.position)
		bag.turn(turn)
		if button and not button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			bag.release()
	elif world.is_dragging_pickup():
		var node := world.pickup_ctrl.dragged_pickup.node as Node3D
		_angle += turn
		var over := _drop_rect.has_point(p)
		_at_x = p.x - bag.position.x if over else bag.inner.x * 0.5
		if ghost != null:
			ghost.visible = over
			ghost.position = p
			ghost.rotation = _angle
			node.visible = not over
		world.handle_active_drag_input(event, _drop_rect)
		if not world.is_dragging_pickup():
			if is_instance_valid(node) and source != node:
				node.show()
			_clear_ghost()
	elif world.is_camera_orbiting():
		world.handle_active_orbit_input(event)
	elif _drop_rect.grow(35).has_point(p):
		if button and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			bag.grab(p - bag.position)
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if bag.busy() or not event is InputEventMouse:
		return
	world.handle_world_input(event, _drop_rect)
	if world.is_dragging_pickup():
		var record := world.pickup_ctrl.dragged_pickup
		_angle = 0.0
		ghost = FieldPiece.picture(FieldArt.footprint(record.id))
		if ghost != null:
			hint.text = "拖入背包    ·    滚轮旋转"
			ghost.hide()
			layer.add_child(ghost)
