class_name WarehousePanel
extends PanelContainer
## 城镇共享 2D 物理仓库面板（停靠在玩家背包左侧，与背包共用同一套 2D 物理容器与拖拽手感）

signal upgrade_requested()
signal close_requested()

var plane_canvas: PhysicalBagView
var _title_lbl: Label
var _upgrade_btn: Button
var _hint_lbl: Label
var _hover_lbl: Label
var _session_ref: JourneySession = null
var _last_bag_id: String = ""
var _drag_hint: String = ""


func build() -> void:
	name = "WarehousePanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style(Color(0.955, 0.925, 0.855, 0.95), 12, 2))

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 6)
	add_child(root_box)

	# 顶部栏：标题 + 扩容按钮 + 关闭按钮
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	root_box.add_child(top)

	_title_lbl = UiThemeHelper.style_label(Label.new(), 14, UiThemeHelper.INK_DARK)
	_title_lbl.text = "城镇共享仓库 · 20×20"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(_title_lbl)

	_upgrade_btn = UiThemeHelper.make_button("扩容 25×25 (20金)", 122, true)
	_upgrade_btn.pressed.connect(func(): upgrade_requested.emit())
	top.add_child(_upgrade_btn)

	var btn_close := UiThemeHelper.make_button("×", 30, false)
	btn_close.pressed.connect(func(): close_requested.emit())
	top.add_child(btn_close)

	# 2D 物理木箱视口（与玩家背包完全同原理）
	plane_canvas = PhysicalBagView.new()
	plane_canvas.display_scale = 0.56
	plane_canvas.base_display_scale = 0.56
	plane_canvas.max_display_size = Vector2(328.0, 360.0)
	plane_canvas.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plane_canvas.hover_changed.connect(_on_hover_changed)
	plane_canvas.context_menu_requested.connect(_on_context_menu_requested)
	plane_canvas.finished.connect(sync_poses_to_model)
	plane_canvas.piece_spilled.connect(_on_piece_spilled)
	root_box.add_child(plane_canvas)

	# 悬停物品名提示 + 拖拽指引
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	root_box.add_child(foot)

	_hover_lbl = UiThemeHelper.style_label(Label.new(), 12, Color(0.45, 0.28, 0.14, 1.0))
	_hover_lbl.text = ""
	foot.add_child(_hover_lbl)

	_hint_lbl = UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_MUTED)
	_hint_lbl.text = "左键轻点物品即可自然落入对方容器，按住拖拽可整理摆位"
	_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_hint_lbl)

	visible = false


func _scale_for_bag_id(bid: String) -> float:
	if bid == "WH_30":
		return 0.44
	if bid == "WH_25":
		return 0.50
	return 0.56


func refresh(session: JourneySession, force_rebind: bool = false) -> void:
	_session_ref = session
	if session == null or session.warehouse == null:
		visible = false
		return
	var wh: TownWarehouse = session.warehouse
	var dim: int = wh.get_grid_dim()
	var cnt: int = wh.container.instances.size()
	_title_lbl.text = "城镇共享仓库 · %d×%d（%d件）" % [dim, dim, cnt]

	if wh.can_upgrade():
		var next_dim: int = wh.get_next_grid_dim()
		var cost: int = wh.get_next_upgrade_cost()
		_upgrade_btn.text = "扩容 %d×%d (%d金)" % [next_dim, next_dim, cost]
		_upgrade_btn.disabled = (session.gold < cost)
		_upgrade_btn.visible = true
	else:
		_upgrade_btn.text = "已满级 30×30"
		_upgrade_btn.disabled = true
		_upgrade_btn.visible = true

	var bid: String = wh.get_bag_id()
	wh.container.bag_id = bid
	if bid != _last_bag_id:
		_last_bag_id = bid
		var target_scale: float = _scale_for_bag_id(bid)
		plane_canvas.display_scale = target_scale
		plane_canvas.base_display_scale = target_scale
		force_rebind = true
	plane_canvas.bind(wh.container, force_rebind)


func set_item_drag_preview(preview: Dictionary, at: Vector2) -> void:
	if plane_canvas != null:
		plane_canvas.preview(preview, at)


func set_drag_hint(txt: String) -> void:
	_drag_hint = txt
	if _hint_lbl != null:
		_hint_lbl.text = txt if txt != "" else "左键轻点物品即可自然落入对方容器，按住拖拽可整理摆位"


func get_canvas_global_rect() -> Rect2:
	if plane_canvas != null and plane_canvas.visible:
		return plane_canvas.get_global_rect()
	return get_global_rect()


func sync_poses_to_model() -> void:
	if _session_ref == null or _session_ref.warehouse == null or plane_canvas == null or plane_canvas.bag == null:
		return
	var poses: Dictionary = plane_canvas.bag.poses()
	for inst: Dictionary in _session_ref.warehouse.container.instances:
		var uid: int = int(inst.get("uid", -1))
		if poses.has(uid):
			var t: Transform2D = poses[uid]
			inst["position_px"] = [t.origin.x, t.origin.y]
			inst["rotation_rad"] = t.get_rotation()
			inst.erase("needs_recovery")
	plane_canvas.sync_signature(_session_ref.warehouse.container)


func _on_hover_changed(uid: int) -> void:
	if _hover_lbl == null:
		return
	if uid < 0 or _session_ref == null or _session_ref.warehouse == null:
		_hover_lbl.text = ""
		return
	var entry: Dictionary = _session_ref.warehouse.find_by_uid(uid)
	if entry.is_empty():
		_hover_lbl.text = ""
		return
	var iid: String = String(entry.get("item_id", ""))
	_hover_lbl.text = "「%s」" % ItemsCatalog.get_item_name(iid)


func _on_context_menu_requested(uid: int, _screen_pos: Vector2) -> void:
	if uid < 0 or _session_ref == null or _session_ref.warehouse == null:
		return
	var entry: Dictionary = _session_ref.warehouse.find_by_uid(uid)
	if entry.is_empty():
		return
	var iid: String = String(entry.get("item_id", ""))
	set_drag_hint("「%s」在仓库中，左键取出到背包后即可右键穿戴或使用" % ItemsCatalog.get_item_name(iid))


var _spill_recover_counts: Dictionary = {}


func _on_piece_spilled(uid: int, _item_id: String) -> void:
	# 仓库内物品不因误滑出箱口而被销毁：用 BagLayout.find_drop 计算稳态坐标单次放回，杜绝无限空投死循环
	if _session_ref == null or _session_ref.warehouse == null:
		return
	var wh: TownWarehouse = _session_ref.warehouse
	var entry: Dictionary = wh.find_by_uid(uid)
	if entry.is_empty():
		return
	var cnt: int = int(_spill_recover_counts.get(uid, 0))
	if cnt >= 2:
		return
	_spill_recover_counts[uid] = cnt + 1
	var others: Array[Dictionary] = []
	for it in wh.container.placed():
		if int(it.get("uid", -1)) != uid:
			others.append(it)
	var iid := String(entry.get("item_id", ""))
	var drop := BagLayout.find_drop(wh.get_bag_id(), others, iid, 0.0)
	if not drop.is_empty():
		BagLayout.write_pose(entry, drop.at)
		entry.erase("needs_recovery")
	else:
		var bsz := BagGeometry.bag_size(wh.get_bag_id())
		entry["position_px"] = [bsz.x * 0.5, bsz.y * 0.5]
		entry["rotation_rad"] = 0.0
		entry.erase("needs_recovery")
	call_deferred("refresh", _session_ref, true)
