class_name SaveLoadPanel
extends Control
## 多槽位存档与读档面板（自动存档 + 6 个手动存档位，支持局内随时存/读/覆盖/删除及主菜单读档）

signal slot_save_requested(slot_id: int)
signal slot_load_requested(slot_id: int)
signal slot_delete_requested(slot_id: int)
signal closed()

var _save_manager: SaveManager
var _mode: String = "save" # "save" | "load"
var _allow_save: bool = true
var _confirm_delete_slot: int = -1

var _btn_tab_save: Button
var _btn_tab_load: Button
var _lbl_title: Label
var _lbl_feedback: Label
var _slot_list: VBoxContainer


func build(p_save_manager: SaveManager) -> void:
	_save_manager = p_save_manager
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.10, 0.08, 0.06, 0.56)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			close_panel()
	)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(640, 520)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var st := UiThemeHelper.make_panel_style(Color(0.98, 0.95, 0.89, 0.98), 16, 2)
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 16
	st.content_margin_bottom = 16
	card.add_theme_stylebox_override("panel", st)
	center.add_child(card)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	card.add_child(root)

	# 顶栏：标题 + 存档/读档切换 + 关闭
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	root.add_child(hdr)

	_lbl_title = UiThemeHelper.style_label(Label.new(), 18, UiThemeHelper.INK_DARK)
	_lbl_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_lbl_title)

	_btn_tab_save = UiThemeHelper.make_button("存档", 72, true)
	_btn_tab_save.pressed.connect(func():
		_mode = "save"
		_confirm_delete_slot = -1
		refresh_slots()
	)
	hdr.add_child(_btn_tab_save)

	_btn_tab_load = UiThemeHelper.make_button("读档", 72, false)
	_btn_tab_load.pressed.connect(func():
		_mode = "load"
		_confirm_delete_slot = -1
		refresh_slots()
	)
	hdr.add_child(_btn_tab_load)

	var btn_close := UiThemeHelper.make_button("关闭", 64)
	btn_close.pressed.connect(close_panel)
	hdr.add_child(btn_close)

	_lbl_feedback = UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.ACCENT_SAGE)
	_lbl_feedback.visible = false
	root.add_child(_lbl_feedback)

	var sep := HSeparator.new()
	root.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_slot_list = VBoxContainer.new()
	_slot_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_slot_list)


func open_panel(mode: String = "save", allow_save: bool = true) -> void:
	_allow_save = allow_save
	_mode = "load" if (not allow_save or mode == "load") else "save"
	_confirm_delete_slot = -1
	if _lbl_feedback != null:
		_lbl_feedback.visible = false
		_lbl_feedback.text = ""
	visible = true
	move_to_front()
	refresh_slots()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	_confirm_delete_slot = -1
	closed.emit()


func show_feedback(msg: String, is_error: bool = false) -> void:
	if _lbl_feedback == null:
		return
	_lbl_feedback.text = msg
	_lbl_feedback.visible = (msg != "")
	_lbl_feedback.add_theme_color_override("font_color", Color(0.76, 0.20, 0.16) if is_error else UiThemeHelper.ACCENT_SAGE)


func refresh_slots() -> void:
	if _save_manager == null or _slot_list == null:
		return
	_lbl_title.text = "保存旅程" if _mode == "save" else "读取存档"
	_btn_tab_save.visible = _allow_save
	_btn_tab_load.visible = true
	_btn_tab_save.disabled = (_mode == "save")
	_btn_tab_load.disabled = (_mode == "load")

	for c in _slot_list.get_children().duplicate():
		_slot_list.remove_child(c)
		c.queue_free()

	var slots := _save_manager.list_all_slots()
	for info in slots:
		var sid := int(info.get("slot_id", 0))
		var is_auto := bool(info.get("is_autosave", false))
		var exists := bool(info.get("exists", false))
		var valid := bool(info.get("valid", false))
		var ended := bool(info.get("ended", false))

		var row_card := PanelContainer.new()
		row_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bg := Color(0.99, 0.96, 0.90, 0.95) if (exists and valid) else Color(0.94, 0.92, 0.87, 0.78)
		var cst := UiThemeHelper.make_panel_style(bg, 10, 1)
		cst.border_color = Color(0.68, 0.48, 0.26, 0.72) if is_auto else Color(0.58, 0.50, 0.38, 0.48)
		cst.content_margin_left = 12
		cst.content_margin_right = 12
		cst.content_margin_top = 10
		cst.content_margin_bottom = 10
		row_card.add_theme_stylebox_override("panel", cst)
		_slot_list.add_child(row_card)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		row_card.add_child(hbox)

		var left_v := VBoxContainer.new()
		left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left_v.add_theme_constant_override("separation", 3)
		hbox.add_child(left_v)

		var slot_title := "自动存档" if is_auto else ("存档 %d" % sid)
		var l_top := UiThemeHelper.style_label(Label.new(), 14, UiThemeHelper.INK_DARK)
		var l_sub := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_MUTED)

		if not exists:
			l_top.text = "%s · 空存档位" % slot_title
			l_sub.text = "点击右侧「保存」写入当前旅程进度" if _mode == "save" else "暂无存档记录"
		elif not valid:
			l_top.text = "%s · 存档不可用" % slot_title
			l_sub.text = String(info.get("reason", "存档已损坏"))
		else:
			var pname := String(info.get("player_name", ""))
			if pname == "":
				pname = "旅人"
			var cname := String(info.get("companion_name", ""))
			var comp_txt := ("旅伴：%s" % cname) if cname != "" else "独行中"
			var loc := String(info.get("location", "旅途中"))
			var gold := int(info.get("gold", 0))
			l_top.text = "%s · %s（%s）" % [slot_title, pname, comp_txt]
			var ts := _format_timestamp(String(info.get("saved_at", "")))
			l_sub.text = "%s · 金币 %d%s" % [loc, gold, (" · " + ts) if ts != "" else ""]
		left_v.add_child(l_top)
		left_v.add_child(l_sub)

		var btn_box := HBoxContainer.new()
		btn_box.add_theme_constant_override("separation", 6)
		hbox.add_child(btn_box)

		if _mode == "save":
			var save_label := "快速保存" if is_auto else ("覆盖" if exists else "保存")
			var b_save := UiThemeHelper.make_button(save_label, 78, true)
			var cap_sid := sid
			b_save.pressed.connect(func():
				_confirm_delete_slot = -1
				slot_save_requested.emit(cap_sid)
			)
			btn_box.add_child(b_save)
		else:
			var can_load := exists and valid and not ended
			var b_load := UiThemeHelper.make_button("已终局" if ended else "读取", 78, can_load)
			b_load.disabled = not can_load
			var cap_sid := sid
			b_load.pressed.connect(func():
				_confirm_delete_slot = -1
				slot_load_requested.emit(cap_sid)
			)
			btn_box.add_child(b_load)

		if exists:
			var is_confirm := (_confirm_delete_slot == sid)
			var b_del := UiThemeHelper.make_button("确认删除" if is_confirm else "删除", 72 if is_confirm else 56, false)
			if is_confirm:
				b_del.add_theme_color_override("font_color", Color(0.76, 0.18, 0.14))
			var cap_sid := sid
			b_del.pressed.connect(func():
				if _confirm_delete_slot == cap_sid:
					_confirm_delete_slot = -1
					slot_delete_requested.emit(cap_sid)
				else:
					_confirm_delete_slot = cap_sid
					refresh_slots()
			)
			btn_box.add_child(b_del)


static func _format_timestamp(raw: String) -> String:
	var s := raw.strip_edges()
	if s == "":
		return ""
	s = s.replace("T", " ")
	if s.length() > 16:
		s = s.substr(0, 16)
	return s
