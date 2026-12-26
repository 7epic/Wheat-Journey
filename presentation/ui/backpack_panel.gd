class_name BackpackPanel
extends PanelContainer
## 极简实体行囊面板：仅保留物理背包视图与单行提示，包内物品左键拖拽、滚轮旋转、右键呼出操作菜单。
signal use_instance_requested(uid: int)
signal equip_instance_requested(uid: int)
signal unequip_slot_requested(slot: String)
signal sell_instance_requested(uid: int)
signal dismantle_instance_requested(uid: int)
signal dismantle_equipped_requested(slot: String)
signal craft_requested(recipe_id: String)
signal rescue_requested(uid: int)

enum CtxAction {
	HEADER = 0,
	USE = 1,
	EQUIP = 2,
	SELL = 3,
	DISMANTLE = 4,
	RESCUE = 5,
}

var lbl_bag_header: Label
var lbl_plane_hint: Label
var plane_canvas: PhysicalBagView
var btn_equip_popover: Button
var _equip_popup: PopupPanel
var _equip_box: VBoxContainer
var _ctx_menu: PopupMenu
var _ctx_uid: int = -1
var _recovery_bar: HBoxContainer

var _cached_session: JourneySession
var _rendered := -1
var _notice := ""
var _notice_until := 0
var _last_hover := -1
var locked := false


static func _clear_children(container: Node) -> void:
	for c in container.get_children():
		container.remove_child(c)
		c.queue_free()


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var bag_st := UiThemeHelper.make_glass_panel_style(0.64, 14)
	bag_st.content_margin_left = 8
	bag_st.content_margin_right = 8
	bag_st.content_margin_top = 6
	bag_st.content_margin_bottom = 6
	add_theme_stylebox_override("panel", bag_st)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	root.add_child(header)
	lbl_bag_header = UiThemeHelper.style_label(Label.new(), 15)
	lbl_bag_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_bag_header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(lbl_bag_header)

	btn_equip_popover = UiThemeHelper.make_button("穿戴", 54)
	btn_equip_popover.tooltip_text = "查看或卸下当前穿戴的衣物与工具"
	btn_equip_popover.pressed.connect(_open_equip_popup)
	header.add_child(btn_equip_popover)

	plane_canvas = PhysicalBagView.new()
	plane_canvas.name = "BagPhysics"
	plane_canvas.base_display_scale = PhysicalBagView.SCALE
	plane_canvas.max_display_size = Vector2(400.0, 460.0)
	plane_canvas.selection_changed.connect(_select)
	plane_canvas.context_menu_requested.connect(_open_item_context_menu)
	root.add_child(plane_canvas)

	lbl_plane_hint = UiThemeHelper.style_label(Label.new(), 13, UiThemeHelper.INK_MUTED)
	lbl_plane_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_plane_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	root.add_child(lbl_plane_hint)

	# 仅在旧档存在待安放超量物品时才出现的极简回收提示条（平时隐藏）
	_recovery_bar = HBoxContainer.new()
	_recovery_bar.visible = false
	_recovery_bar.add_theme_constant_override("separation", 6)
	root.add_child(_recovery_bar)

	# 背包内右键操作菜单（使用 / 穿戴 / 出售 / 拆解）——统一暖色手绘羊皮纸风格
	_ctx_menu = PopupMenu.new()
	_ctx_menu.name = "BagItemContextMenu"
	_ctx_menu.add_theme_font_size_override("font_size", UiThemeHelper.scaled_font_size(14))
	_ctx_menu.add_theme_constant_override("v_separation", 6)
	_ctx_menu.add_theme_constant_override("item_start_padding", 8)
	_ctx_menu.add_theme_constant_override("item_end_padding", 10)
	var ctx_bg := StyleBoxFlat.new()
	ctx_bg.bg_color = Color(0.975, 0.945, 0.875, 0.98)
	ctx_bg.border_color = Color(0.56, 0.42, 0.26, 0.92)
	ctx_bg.set_border_width_all(2)
	ctx_bg.set_corner_radius_all(10)
	ctx_bg.content_margin_left = 10
	ctx_bg.content_margin_right = 10
	ctx_bg.content_margin_top = 8
	ctx_bg.content_margin_bottom = 8
	ctx_bg.shadow_color = Color(0.18, 0.12, 0.06, 0.28)
	ctx_bg.shadow_size = 6
	ctx_bg.shadow_offset = Vector2(0, 3)
	var ctx_hover := StyleBoxFlat.new()
	ctx_hover.bg_color = Color(0.92, 0.83, 0.64, 0.94)
	ctx_hover.border_color = Color(0.72, 0.54, 0.28, 0.85)
	ctx_hover.set_border_width_all(1)
	ctx_hover.set_corner_radius_all(6)
	ctx_hover.content_margin_left = 6
	ctx_hover.content_margin_right = 6
	ctx_hover.content_margin_top = 3
	ctx_hover.content_margin_bottom = 3
	var ctx_sep := StyleBoxLine.new()
	ctx_sep.color = Color(0.68, 0.56, 0.40, 0.48)
	ctx_sep.thickness = 1
	_ctx_menu.add_theme_stylebox_override("panel", ctx_bg)
	_ctx_menu.add_theme_stylebox_override("hover", ctx_hover)
	_ctx_menu.add_theme_stylebox_override("separator", ctx_sep)
	_ctx_menu.add_theme_color_override("font_color", UiThemeHelper.INK_DARK)
	_ctx_menu.add_theme_color_override("font_hover_color", Color(0.20, 0.12, 0.05))
	_ctx_menu.add_theme_color_override("font_disabled_color", Color(0.50, 0.34, 0.16))
	_ctx_menu.add_theme_color_override("font_separator_color", Color(0.54, 0.42, 0.28))
	_ctx_menu.id_pressed.connect(_on_ctx_action)
	add_child(_ctx_menu)

	# 轻量「穿戴」浮窗（点击顶栏「穿戴」按钮才弹出，不占主画面空间）
	_equip_popup = PopupPanel.new()
	_equip_popup.name = "EquipPopover"
	_equip_popup.add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style(UiThemeHelper.PAPER_BG, 8, 2))
	_equip_box = VBoxContainer.new()
	_equip_box.custom_minimum_size = Vector2(330, 0)
	_equip_box.add_theme_constant_override("separation", 6)
	_equip_popup.add_child(_equip_box)
	add_child(_equip_popup)


func _select(uid: int) -> void:
	plane_canvas.selected_uid = uid
	_hint()


func _open_item_context_menu(uid: int, screen_pos: Vector2) -> void:
	if locked or _cached_session == null:
		return
	var inst := _cached_session.bag.find_instance_by_uid(uid)
	if inst.is_empty():
		return
	_ctx_uid = uid
	var iid := String(inst.get("item_id", ""))
	var spec := ItemsCatalog.get_item(iid)
	var item_name := ItemsCatalog.get_item_name(iid)
	var dur := int(inst.get("durability", 0))
	var mdur := int(spec.get("dur", 0))
	var title := "%s（耐久 %d/%d）" % [item_name, dur, mdur] if mdur > 0 else item_name

	_ctx_menu.clear()
	_ctx_menu.add_item(title, CtxAction.HEADER)
	_ctx_menu.set_item_disabled(0, true)
	_ctx_menu.add_separator()

	var action_count := 0
	if ItemsCatalog.is_consumable(iid):
		var chk := Validators.can_use_consumable(_cached_session, uid)
		_ctx_menu.add_item("使用 / 食用", CtxAction.USE)
		var idx := _ctx_menu.get_item_index(CtxAction.USE)
		_ctx_menu.set_item_disabled(idx, not bool(chk["ok"]))
		action_count += 1

	if ItemsCatalog.is_equipment(iid) or ItemsCatalog.is_bag(iid):
		var chk_e := Validators.can_equip_instance(_cached_session, uid)
		var lbl_e := "替换为当前背包" if ItemsCatalog.is_bag(iid) else "穿戴"
		_ctx_menu.add_item(lbl_e, CtxAction.EQUIP)
		var idx_e := _ctx_menu.get_item_index(CtxAction.EQUIP)
		_ctx_menu.set_item_disabled(idx_e, not bool(chk_e["ok"]))
		action_count += 1

	if _cached_session.is_at_station():
		var chk_s := Validators.can_sell_instance(_cached_session, uid)
		if bool(chk_s["ok"]):
			_ctx_menu.add_item("出售（+%d 金）" % int(chk_s.get("price", 0)), CtxAction.SELL)
			action_count += 1
		var chk_d := Validators.can_dismantle_instance(_cached_session, uid)
		if bool(chk_d["ok"]):
			_ctx_menu.add_item("拆解回收素材", CtxAction.DISMANTLE)
			action_count += 1

	if action_count == 0:
		_ctx_menu.add_item("当前仅支持左键拖拽整理（篝火/城镇可制作，城镇可出售）", 99)
		_ctx_menu.set_item_disabled(_ctx_menu.get_item_index(99), true)

	_ctx_menu.position = Vector2i(screen_pos)
	_ctx_menu.reset_size()
	_ctx_menu.popup()


func _on_ctx_action(id: int) -> void:
	if _ctx_uid <= 0:
		return
	match id:
		CtxAction.USE:
			use_instance_requested.emit(_ctx_uid)
		CtxAction.EQUIP:
			equip_instance_requested.emit(_ctx_uid)
		CtxAction.SELL:
			sell_instance_requested.emit(_ctx_uid)
		CtxAction.DISMANTLE:
			dismantle_instance_requested.emit(_ctx_uid)
		CtxAction.RESCUE:
			rescue_requested.emit(_ctx_uid)


func _open_equip_popup() -> void:
	if _cached_session == null:
		return
	_rebuild_equip_popup(_cached_session)
	var r := btn_equip_popover.get_global_rect()
	_equip_popup.position = Vector2i(int(r.position.x - 250), int(r.end.y + 6))
	_equip_popup.reset_size()
	_equip_popup.popup()


func _rebuild_equip_popup(session: JourneySession) -> void:
	_clear_children(_equip_box)
	var title := UiThemeHelper.style_label(Label.new(), 14, UiThemeHelper.INK_DARK)
	title.text = "当前穿戴"
	_equip_box.add_child(title)
	var slot_labels := {
		"hat": "帽子", "coat": "外套", "pants": "裤子", "shoes": "鞋子", "tool": "工具"
	}
	for slot in InventoryCraftSystem.ALL_EQUIP_SLOTS:
		var eq: Dictionary = session.equipment.get(slot, {})
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl := UiThemeHelper.style_label(Label.new(), 13)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if eq.is_empty():
			lbl.text = "%s：空" % String(slot_labels[slot])
			lbl.add_theme_color_override("font_color", UiThemeHelper.INK_MUTED)
			row.add_child(lbl)
		else:
			var iid := String(eq.get("item_id", ""))
			var dur := int(eq.get("durability", 0))
			var mdur := int(eq.get("max_durability", 0))
			lbl.text = "%s：%s (%d/%d)" % [String(slot_labels[slot]), ItemsCatalog.get_item_name(iid), dur, mdur]
			row.add_child(lbl)
			if dur <= 0 and session.is_at_station():
				var btn_dis := UiThemeHelper.make_button("拆解", 46, true)
				btn_dis.disabled = not bool(Validators.can_dismantle_equipped(session, slot)["ok"])
				var s_cap := slot
				btn_dis.pressed.connect(func():
					_equip_popup.hide()
					dismantle_equipped_requested.emit(s_cap)
				)
				row.add_child(btn_dis)
			var btn_un := UiThemeHelper.make_button("卸下", 46)
			btn_un.disabled = not bool(Validators.can_unequip_slot(session, slot)["ok"])
			var s_cap2 := slot
			btn_un.pressed.connect(func():
				_equip_popup.hide()
				unequip_slot_requested.emit(s_cap2)
			)
			row.add_child(btn_un)
		_equip_box.add_child(row)


func set_item_drag_preview(preview: Dictionary, at := Vector2.ZERO) -> void:
	plane_canvas.preview(preview, at)
	_hint()


func get_plane_canvas_global_rect() -> Rect2:
	return plane_canvas.drop_zone()


func get_list_scroll_global_rect() -> Rect2:
	return Rect2()


func get_list_scroll_vertical() -> int:
	return 0


func feedback(message: String) -> void:
	_notice = message
	_notice_until = Time.get_ticks_msec() + 3200
	_hint()


func reset_for_new_session() -> void:
	_rendered = -1
	_notice = ""
	_notice_until = 0
	_last_hover = -1
	locked = false
	if _ctx_menu != null and _ctx_menu.visible:
		_ctx_menu.hide()
	if _equip_popup != null and _equip_popup.visible:
		_equip_popup.hide()
	_hint()


func set_busy(value: bool) -> void:
	locked = value
	if value:
		_notice = ""
		if _ctx_menu != null and _ctx_menu.visible:
			_ctx_menu.hide()
	plane_canvas.show_motion(value)
	_hint()


func _process(_dt: float) -> void:
	if _notice != "" and Time.get_ticks_msec() > _notice_until:
		_notice = ""
		_hint()
	if not locked and plane_canvas.hover_uid != _last_hover:
		_last_hover = plane_canvas.hover_uid
		_hint()


func _hint() -> void:
	var view := plane_canvas
	if view.bag == null:
		return
	lbl_plane_hint.add_theme_color_override("font_color", UiThemeHelper.INK_MUTED)
	var text := "左键拖拽整理 · 右键操作物品 · 滚轮旋转"
	if _notice != "":
		text = _notice
		lbl_plane_hint.add_theme_color_override("font_color", Color("a54922"))
	elif view.bag.held != null:
		text = ItemsCatalog.get_item_name(view.bag.held.spec.item_id) + " · 滚轮旋转 · 松手放下"
	elif view.preview_id != "":
		text = ItemsCatalog.get_item_name(view.preview_id) + " · 滚轮旋转 · 松手放入"
	elif _cached_session != null and _cached_session.bag.needs_recovery():
		text = "有旧档待安放物品，请点击下方按钮安放。"
	elif view.hover_uid > 0 and _cached_session != null:
		var item := _cached_session.bag.find_instance_by_uid(view.hover_uid)
		if not item.is_empty():
			var iid := String(item.item_id)
			var spec := ItemsCatalog.get_item(iid)
			var mdur := int(spec.get("dur", 0))
			var dur_txt := " (%d/%d)" % [int(item.get("durability", 0)), mdur] if mdur > 0 else ""
			text = "%s%s · 左键拖拽 · 右键操作" % [ItemsCatalog.get_item_name(iid), dur_txt]
	lbl_plane_hint.text = text
	lbl_plane_hint.tooltip_text = text


func refresh(session: JourneySession) -> void:
	_cached_session = session
	if session == null or locked:
		return
	var bag := session.bag
	var stamp := hash([session.phase, session.station_type, session.equipment, session.player_stats,
		bag.bag_id, bag.bag_durability, bag.instances, plane_canvas.selected_uid])
	if _rendered == stamp:
		return
	_rendered = stamp
	var inner := bag.get_inner_cm()
	var broken_tag := " 已坏" if bag.is_broken() else ""
	lbl_bag_header.text = "%s %d×%d  耐久 %d/%d%s" % [
		ItemsCatalog.get_item_name(bag.bag_id), int(inner.x), int(inner.y),
		bag.bag_durability, bag.bag_max_durability, broken_tag
	]
	if not plane_canvas.bind(bag):
		feedback("部分素材缺失，物品仍保留在背包中。")
	_hint()

	# 仅当旧档有未安放物品时才显示回收快捷按钮
	_clear_children(_recovery_bar)
	var pending_uids: Array[int] = []
	for inst in bag.instances:
		if bool(inst.get("needs_recovery", false)):
			pending_uids.append(int(inst.get("uid", -1)))
	_recovery_bar.visible = not pending_uids.is_empty()
	if not pending_uids.is_empty():
		var uid_first := pending_uids[0]
		var btn_rec := UiThemeHelper.make_button("安放旧档物品（剩余 %d 件）" % pending_uids.size(), 220, true)
		btn_rec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_rec.pressed.connect(func(): rescue_requested.emit(uid_first))
		_recovery_bar.add_child(btn_rec)
