class_name CompanionPanel
extends PanelContainer
## V1.2 左下角旅伴互动面板（严格隐藏精确好感与五维、遍历全部可拿取物、支持告别与无硬锁表白）

signal open_chat_requested()
signal open_gift_requested()
signal open_action_requested()
signal open_take_item_requested()
signal open_farewell_confirm_requested()
signal open_confess_confirm_requested()

var lbl_header: Label
var _trait_tags_flow: HFlowContainer
var _last_trait_stamp: int = -1
var lbl_status: Label
var lbl_request: Label
var lbl_clues: Label
var btn_chat: Button
var btn_gift: Button
var btn_action: Button
var btn_take: Button
var btn_farewell: Button
var btn_confess: Button


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style())
	custom_minimum_size = Vector2(310, 0)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 5)
	add_child(root)

	lbl_header = UiThemeHelper.style_label(Label.new(), 14)
	root.add_child(lbl_header)

	_trait_tags_flow = HFlowContainer.new()
	_trait_tags_flow.add_theme_constant_override("h_separation", 4)
	_trait_tags_flow.add_theme_constant_override("v_separation", 4)
	_trait_tags_flow.visible = false
	root.add_child(_trait_tags_flow)

	lbl_status = UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_MUTED)
	lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(lbl_status)

	lbl_request = UiThemeHelper.style_label(Label.new(), 12, Color(0.68, 0.36, 0.08))
	lbl_request.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_request.visible = false
	root.add_child(lbl_request)

	lbl_clues = UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_DARK)
	lbl_clues.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(lbl_clues)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 5)
	root.add_child(row1)

	btn_chat = UiThemeHelper.make_button("聊天", 66, true)
	btn_chat.pressed.connect(func(): open_chat_requested.emit())
	row1.add_child(btn_chat)

	btn_gift = UiThemeHelper.make_button("送礼", 66, true)
	btn_gift.pressed.connect(func(): open_gift_requested.emit())
	row1.add_child(btn_gift)

	btn_action = UiThemeHelper.make_button("动作", 66, true)
	btn_action.pressed.connect(func(): open_action_requested.emit())
	row1.add_child(btn_action)

	btn_take = UiThemeHelper.make_button("拿取", 66)
	btn_take.pressed.connect(func(): open_take_item_requested.emit())
	row1.add_child(btn_take)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	root.add_child(row2)

	btn_farewell = UiThemeHelper.make_button("道别", 136)
	btn_farewell.pressed.connect(func(): open_farewell_confirm_requested.emit())
	row2.add_child(btn_farewell)

	btn_confess = UiThemeHelper.make_button("郑重表白", 136, true)
	btn_confess.pressed.connect(func(): open_confess_confirm_requested.emit())
	row2.add_child(btn_confess)


func refresh(session: JourneySession) -> void:
	if session == null or lbl_header == null:
		return
	var comp := session.companion
	if comp == null:
		lbl_header.text = "旅伴：独行中"
		_trait_tags_flow.visible = false
		_last_trait_stamp = -1
		lbl_status.text = "当前孤身赶路，可在篝火营地或城镇闲逛中结识同行旅伴。"
		lbl_request.visible = false
		lbl_clues.visible = false
		lbl_clues.text = ""
		for b in [btn_chat, btn_gift, btn_action, btn_take, btn_farewell, btn_confess]:
			b.disabled = true
		return

	var act_txt := "本年已互动" if session.companion_action_used_this_year else "本年可互动 1 次"
	lbl_header.text = "旅伴：%s" % comp.npc_name
	_rebuild_trait_tags(comp)
	lbl_status.text = act_txt

	if not comp.active_request.is_empty():
		var req_name := ItemsCatalog.get_item_name(String(comp.active_request.get("item_id", "")))
		lbl_request.text = "心愿：想要一份「%s」" % req_name
		lbl_request.visible = true
	else:
		lbl_request.visible = false

	lbl_clues.visible = false
	lbl_clues.text = ""

	var can_act := (not session.companion_action_used_this_year) and (session.phase != JourneySession.Phase.ENDED)
	btn_chat.disabled = not can_act
	btn_gift.disabled = not can_act or session.bag.is_empty()
	btn_action.disabled = not can_act
	# 修复 P1 误锁：使用 Validators.can_take_any_npc_item 遍历全部可分享物品
	btn_take.disabled = not can_act or not Validators.can_take_any_npc_item(session)
	btn_farewell.disabled = not can_act
	btn_confess.disabled = not can_act


func _make_trait_chip(txt: String, unlocked: bool, tip: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.tooltip_text = tip
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.94, 0.87, 0.72, 0.96) if unlocked else Color(0.92, 0.89, 0.83, 0.82)
	st.border_color = Color(0.70, 0.56, 0.34, 0.88) if unlocked else Color(0.74, 0.69, 0.61, 0.68)
	st.set_border_width_all(1)
	st.set_corner_radius_all(8)
	st.content_margin_left = 6
	st.content_margin_right = 6
	st.content_margin_top = 2
	st.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", st)
	var lbl := UiThemeHelper.style_label(Label.new(), 11, UiThemeHelper.INK_DARK if unlocked else UiThemeHelper.INK_MUTED)
	lbl.text = txt
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(lbl)
	return chip


func _rebuild_trait_tags(comp: NpcModel) -> void:
	if _trait_tags_flow == null:
		return
	var stamp: int = hash([comp.id, comp.traits.size(), comp.revealed_traits.hash()])
	if stamp == _last_trait_stamp:
		return
	_last_trait_stamp = stamp
	for c in _trait_tags_flow.get_children().duplicate():
		_trait_tags_flow.remove_child(c)
		c.queue_free()
	var total_slots: int = comp.traits.size() if not comp.traits.is_empty() else 10
	var revealed_entries: Array[Dictionary] = comp.get_revealed_trait_entries()
	for entry in revealed_entries:
		var t_name: String = String(entry.get("name", ""))
		var t_desc: String = String(entry.get("desc", ""))
		var tip: String = "%s\n%s" % [t_name, t_desc] if not t_desc.is_empty() else t_name
		_trait_tags_flow.add_child(_make_trait_chip(t_name, true, tip))
	var locked_count: int = maxi(0, total_slots - revealed_entries.size())
	for _i in range(locked_count):
		_trait_tags_flow.add_child(_make_trait_chip("?", false, "尚未了解的性格特征"))
	_trait_tags_flow.visible = true
