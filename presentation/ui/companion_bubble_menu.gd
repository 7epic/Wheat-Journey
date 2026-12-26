class_name CompanionBubbleMenu
extends PanelContainer
## 点击 3D 旅伴后在其身旁弹出的轻盈气泡交互菜单（收纳旅伴信息/线索 + 对话 / 背包 / 动作 / 更多）

signal chat_picked(topic_idx: int, option_idx: int)
signal start_chat_requested(topic_idx: int)
signal gift_picked(uid: int)
signal take_item_picked(npc_item_uid: int)
signal action_picked(action_id: String)
signal farewell_confirmed()
signal confess_confirmed()
signal closed()

var _session: JourneySession
var _tab: String = "root" # "root" | "chat" | "bag" | "action" | "more" | "confirm_farewell" | "confirm_confess"
var _chat_topic_idx: int = 0
var _is_open: bool = false

var _vbox: VBoxContainer
var _lbl_name: Label
var _trait_tags_flow: HFlowContainer
var _lbl_meta: Label
var _lbl_wish: Label
var _lbl_clues: Label
var _body_box: VBoxContainer


var _hdr_pill: PanelContainer
var _sep: HSeparator
var _npc_bag_wrap: VBoxContainer
var _lbl_npc_bag_title: Label
var _npc_bag_view: PhysicalBagView
var _lbl_npc_bag_hint: Label
var _npc_bag_override_hint: String = ""
var _anchor_ready: bool = false
var _anchor_pos: Vector2 = Vector2.ZERO
var _anchor_on_left: bool = false
var _size_dirty: bool = true
var _last_render_stamp: int = -1


func _make_pill_btn(txt: String, is_primary: bool = false, is_disabled: bool = false, min_w: float = 84.0) -> Button:
	var b := Button.new()
	b.text = txt
	b.disabled = is_disabled
	b.custom_minimum_size = Vector2(round(min_w * 1.18), 40.0)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.add_theme_font_size_override("font_size", UiThemeHelper.scaled_font_size(13))
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.98, 0.94, 0.85, 0.95) if is_primary else Color(0.97, 0.95, 0.90, 0.92)
	st.border_color = Color(0.68, 0.45, 0.22, 0.88) if is_primary else Color(0.56, 0.44, 0.30, 0.72)
	st.set_border_width_all(2)
	st.set_corner_radius_all(17)
	st.shadow_color = Color(0.18, 0.12, 0.06, 0.20)
	st.shadow_size = 4
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 5
	st.content_margin_bottom = 5
	var st_h := st.duplicate() as StyleBoxFlat
	st_h.bg_color = Color(1.0, 0.94, 0.80, 0.98)
	st_h.border_color = Color(0.76, 0.48, 0.18, 1.0)
	var st_d := st.duplicate() as StyleBoxFlat
	st_d.bg_color = Color(0.88, 0.86, 0.82, 0.72)
	st_d.border_color = Color(0.62, 0.58, 0.52, 0.45)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", st_h)
	b.add_theme_stylebox_override("pressed", st_h)
	b.add_theme_stylebox_override("disabled", st_d)
	b.add_theme_color_override("font_color", UiThemeHelper.INK_DARK)
	b.add_theme_color_override("font_hover_color", UiThemeHelper.INK_DARK)
	b.add_theme_color_override("font_disabled_color", UiThemeHelper.INK_MUTED)
	return b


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


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	custom_minimum_size = Vector2(260, 0)
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	_vbox = VBoxContainer.new()
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_theme_constant_override("separation", 6)
	add_child(_vbox)

	_hdr_pill = PanelContainer.new()
	_hdr_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_hdr_pill.add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style(Color(0.98, 0.95, 0.89, 0.94), 14, 2))
	_vbox.add_child(_hdr_pill)

	var hdr_v := VBoxContainer.new()
	hdr_v.add_theme_constant_override("separation", 2)
	_hdr_pill.add_child(hdr_v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	hdr_v.add_child(hdr)

	_lbl_name = UiThemeHelper.style_label(Label.new(), 13, UiThemeHelper.INK_DARK)
	_lbl_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_lbl_name)

	var btn_close := UiThemeHelper.make_button("×", 26)
	btn_close.pressed.connect(close_menu)
	hdr.add_child(btn_close)

	_trait_tags_flow = HFlowContainer.new()
	_trait_tags_flow.add_theme_constant_override("h_separation", 4)
	_trait_tags_flow.add_theme_constant_override("v_separation", 4)
	_trait_tags_flow.visible = false
	hdr_v.add_child(_trait_tags_flow)

	_lbl_meta = UiThemeHelper.style_label(Label.new(), 11, UiThemeHelper.INK_MUTED)
	_lbl_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr_v.add_child(_lbl_meta)

	_lbl_wish = UiThemeHelper.style_label(Label.new(), 11, Color(0.68, 0.36, 0.08))
	_lbl_wish.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_wish.visible = false
	hdr_v.add_child(_lbl_wish)

	_lbl_clues = UiThemeHelper.style_label(Label.new(), 11, UiThemeHelper.INK_DARK)
	_lbl_clues.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_clues.visible = false
	hdr_v.add_child(_lbl_clues)

	_sep = HSeparator.new()
	_sep.visible = false
	_vbox.add_child(_sep)

	_body_box = VBoxContainer.new()
	_body_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_box.add_theme_constant_override("separation", 6)
	_vbox.add_child(_body_box)

	# 旅伴实体行囊视图（替代文字列表，支持与右侧玩家背包双向拖拽赠送/拿取，每次限1件）
	_npc_bag_wrap = VBoxContainer.new()
	_npc_bag_wrap.visible = false
	_npc_bag_wrap.mouse_filter = Control.MOUSE_FILTER_STOP
	_npc_bag_wrap.add_theme_constant_override("separation", 4)
	_vbox.add_child(_npc_bag_wrap)

	_lbl_npc_bag_title = UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_MUTED)
	_lbl_npc_bag_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_npc_bag_wrap.add_child(_lbl_npc_bag_title)

	_npc_bag_view = PhysicalBagView.new()
	_npc_bag_view.name = "NpcBagPhysics"
	_npc_bag_view.display_scale = 0.56
	_npc_bag_view.hover_changed.connect(_on_npc_bag_hover_changed)
	_npc_bag_wrap.add_child(_npc_bag_view)

	_lbl_npc_bag_hint = UiThemeHelper.style_label(Label.new(), 11, UiThemeHelper.INK_MUTED)
	_lbl_npc_bag_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_npc_bag_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_npc_bag_wrap.add_child(_lbl_npc_bag_hint)

	var btn_bag_back := UiThemeHelper.make_button("返回", 80)
	btn_bag_back.pressed.connect(func():
		_tab = "root"
		refresh(_session)
	)
	_npc_bag_wrap.add_child(btn_bag_back)


func is_open() -> bool:
	return _is_open and visible


func toggle(session: JourneySession) -> void:
	if is_open():
		close_menu()
	else:
		open_menu(session, "root")


func open_menu(session: JourneySession, tab: String = "root") -> void:
	if session == null or session.companion == null:
		close_menu()
		return
	_session = session
	_tab = tab
	_is_open = true
	_anchor_ready = false
	_anchor_on_left = false
	_size_dirty = true
	_last_render_stamp = -1
	if tab == "chat":
		_chat_topic_idx = ContentLibrary.pick_chat_topic_index(session.companion.get_relation_stage_index(), session.rng, session.companion.used_chat_ids)
	visible = true
	refresh(session)


func close_menu() -> void:
	var was := _is_open
	_is_open = false
	_tab = "root"
	_anchor_ready = false
	_last_render_stamp = -1
	_npc_bag_override_hint = ""
	if _npc_bag_view != null:
		_npc_bag_view.preview({}, Vector2.ZERO)
	if _npc_bag_wrap != null:
		_npc_bag_wrap.visible = false
	visible = false
	if was:
		closed.emit()


func is_npc_bag_open() -> bool:
	return is_open() and _tab == "bag" and _npc_bag_wrap != null and _npc_bag_wrap.visible and _npc_bag_view != null


func get_npc_bag_global_rect() -> Rect2:
	if not is_npc_bag_open():
		return Rect2()
	return get_global_rect()


func get_npc_bag_view() -> PhysicalBagView:
	return _npc_bag_view


func set_npc_bag_drag_preview(preview: Dictionary, at: Vector2) -> void:
	if _npc_bag_view != null:
		_npc_bag_view.preview(preview, at)


func set_npc_bag_hint(text: String) -> void:
	_npc_bag_override_hint = text
	_update_npc_bag_hint(-1)


func rebind_npc_bag() -> void:
	if _npc_bag_view != null and _session != null and _session.companion != null:
		_npc_bag_view.bind(_session.companion.bag, true)


func _on_npc_bag_hover_changed(uid: int) -> void:
	_update_npc_bag_hint(uid)


func _update_npc_bag_hint(uid: int) -> void:
	if _lbl_npc_bag_hint == null:
		return
	if _npc_bag_override_hint != "":
		_lbl_npc_bag_hint.text = _npc_bag_override_hint
		return
	if _session == null or _session.companion == null:
		_lbl_npc_bag_hint.text = ""
		return
	var can_act := (not _session.companion_action_used_this_year) and (_session.phase != JourneySession.Phase.ENDED)
	if uid >= 0:
		var inst := _session.companion.bag.find_instance_by_uid(uid)
		if not inst.is_empty():
			var iname := ItemsCatalog.get_item_name(String(inst.get("item_id", "")))
			if bool(inst.get("is_gift", false)) or not bool(inst.get("is_personal_shareable", false)):
				_lbl_npc_bag_hint.text = "「%s」· 对方收到的礼物（不可拿回）" % iname
			elif not can_act:
				_lbl_npc_bag_hint.text = "「%s」· 本年已用完主动互动" % iname
			else:
				_lbl_npc_bag_hint.text = "「%s」· 左键拖入右侧背包即可拿取" % iname
			return
	if not can_act:
		_lbl_npc_bag_hint.text = "本年已用完主动互动（每次最多赠送或拿取 1 件）"
	else:
		_lbl_npc_bag_hint.text = "从右侧拖入物品赠送 · 拖出物品到右侧拿取（每次限 1 件）"


func update_anchor(screen_pos: Vector2, vp_size: Vector2, right_limit_x: float) -> void:
	if not is_open():
		return
	# 仅在内容/标签变化时重置一次容器尺寸，禁止每帧强改 size 引发 autowrap 高度上下震荡！
	var base_w := 260.0 if _tab == "root" else 340.0
	if _size_dirty:
		custom_minimum_size = Vector2(base_w, 0.0)
		reset_size()
		_size_dirty = false
	var sz := Vector2(maxf(size.x, base_w), maxf(size.y, get_combined_minimum_size().y))
	# 左右翻转增加 28px 迟滞带，避免靠近背包边缘时左右来回跳动
	var right_tx := screen_pos.x + 36.0
	if _anchor_on_left:
		if right_tx + sz.x < right_limit_x - 42.0:
			_anchor_on_left = false
	else:
		if right_tx + sz.x > right_limit_x - 14.0:
			_anchor_on_left = true
	var tx := (screen_pos.x - sz.x - 36.0) if _anchor_on_left else right_tx
	var ty := screen_pos.y - sz.y * 0.48
	tx = clampf(tx, 14.0, maxf(14.0, right_limit_x - sz.x - 14.0))
	ty = clampf(ty, 114.0, maxf(114.0, vp_size.y - sz.y - 16.0))
	var target_pos := Vector2(tx, ty)
	if not _anchor_ready:
		_anchor_pos = target_pos
		_anchor_ready = true
	else:
		# 2.5px 防抖死区 + 阻尼平滑，过滤角色呼吸/步伐/镜头微抖
		if _anchor_pos.distance_to(target_pos) > 2.5:
			_anchor_pos = _anchor_pos.lerp(target_pos, 0.22)
	position = _anchor_pos.round()


func refresh(session: JourneySession) -> void:
	_session = session
	if not _is_open or session == null or session.companion == null:
		if _is_open:
			close_menu()
		return
	visible = true
	var comp := session.companion
	var rem := comp.get_remaining_years(session.age, session.rules)
	var req_id := String(comp.active_request.get("item_id", "")) if not comp.active_request.is_empty() else ""
	var stamp := hash([
		_tab, _chat_topic_idx, comp.id, comp.age, comp.get_relation_stage_index(),
		comp.is_holding_hands, rem, session.companion_action_used_this_year, session.phase,
		req_id, session.bag.instances.size(), comp.bag.instances.size(), comp.action_gain_counts.hash(),
		comp.traits.size(), comp.revealed_traits.hash()
	])
	if stamp == _last_render_stamp:
		return
	_last_render_stamp = stamp
	_size_dirty = true
	var hold_tag := " · 牵手中" if comp.is_holding_hands else ""
	_lbl_name.text = "%s%s" % [comp.npc_name, hold_tag]
	_rebuild_trait_tags(comp)
	var act_txt := "本年已用主动互动" if session.companion_action_used_this_year else "本年可主动互动 1 次"
	_lbl_meta.text = act_txt

	if not comp.active_request.is_empty():
		var req_name := ItemsCatalog.get_item_name(req_id)
		_lbl_wish.text = "心愿：想要「%s」" % req_name
		_lbl_wish.visible = true
	else:
		_lbl_wish.visible = false

	_lbl_clues.visible = false
	_lbl_clues.text = ""

	for c in _body_box.get_children().duplicate():
		_body_box.remove_child(c)
		c.queue_free()

	var is_root := (_tab == "root")
	var is_bag := (_tab == "bag")
	mouse_filter = Control.MOUSE_FILTER_IGNORE if is_root else Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", StyleBoxEmpty.new() if is_root else UiThemeHelper.make_panel_style(Color(0.98, 0.95, 0.89, 0.95), 16, 2))
	if _hdr_pill != null:
		_hdr_pill.add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style(Color(0.98, 0.95, 0.89, 0.94), 14, 2) if is_root else StyleBoxEmpty.new())
	if _sep != null:
		_sep.visible = not is_root
	_body_box.visible = not is_bag
	if _npc_bag_wrap != null:
		_npc_bag_wrap.visible = is_bag
	if not is_bag and _npc_bag_view != null:
		_npc_bag_view.preview({}, Vector2.ZERO)
		_npc_bag_override_hint = ""

	match _tab:
		"root":
			_render_root(session)
		"chat":
			_render_chat(session)
		"bag":
			_render_bag(session)
		"action":
			_render_action(session)
		"more":
			_render_more(session)
		"confirm_confess":
			_render_confirm("向 %s 说出心意？\n消耗：%s\n成功即携手终局；若被拒对方可能离去或疏远。" % [comp.npc_name, CompanionSystem.format_interaction_cost("confess")], func():
				close_menu()
				confess_confirmed.emit()
			)
		"confirm_farewell":
			_render_confirm("与 %s 主动道别？\n消耗：%s\n道别后对方将走远离去，本局无法再同行。" % [comp.npc_name, CompanionSystem.format_interaction_cost("farewell")], func():
				close_menu()
				farewell_confirmed.emit()
			)
	size = Vector2(214.0 if is_root else (316.0 if is_bag else 276.0), 0.0)
	call_deferred("reset_size")


func _render_root(session: JourneySession) -> void:
	var comp := session.companion
	var can_act := (not session.companion_action_used_this_year) and (session.phase != JourneySession.Phase.ENDED)

	var row1 := HBoxContainer.new()
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row1.add_theme_constant_override("separation", 6)
	_body_box.add_child(row1)

	var btn_chat := _make_pill_btn("对话", can_act, not can_act, 66.0)
	btn_chat.pressed.connect(func():
		var tidx := ContentLibrary.pick_chat_topic_index(session.companion.get_relation_stage_index(), session.rng, session.companion.used_chat_ids)
		close_menu()
		start_chat_requested.emit(tidx)
	)
	row1.add_child(btn_chat)

	var can_bag := session.phase != JourneySession.Phase.ENDED
	var btn_bag := _make_pill_btn("背包", can_act, not can_bag, 66.0)
	btn_bag.pressed.connect(func():
		_tab = "bag"
		refresh(session)
	)
	row1.add_child(btn_bag)

	# 动作入口：只要本年未用互动，或者处于牵手态/有已满次动作，即可随时打开播放真实交互动画！
	var has_free_act := comp.is_holding_hands or comp.is_action_gain_capped("hold_hands") or comp.is_action_gain_capped("hug") or comp.is_action_gain_capped("pat_head") or comp.is_action_gain_capped("sit_back")
	var act_enabled := (can_act or has_free_act) and session.phase != JourneySession.Phase.ENDED
	var btn_act := _make_pill_btn("动作", act_enabled, not act_enabled, 66.0)
	btn_act.pressed.connect(func():
		_tab = "action"
		refresh(session)
	)
	row1.add_child(btn_act)



func _render_chat(session: JourneySession) -> void:
	var topics := ContentLibrary.get_chat_topics()
	var t: Dictionary = topics[clampi(_chat_topic_idx, 0, topics.size() - 1)]
	var lbl := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_DARK)
	lbl.text = "【%s】%s" % [String(t.get("title", "")), String(t.get("prompt", ""))]
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(lbl)
	var cost_l := UiThemeHelper.style_label(Label.new(), 11, Color(0.62, 0.36, 0.14))
	cost_l.text = "消耗：%s" % CompanionSystem.format_interaction_cost("chat")
	_body_box.add_child(cost_l)

	var opts := [t.get("opt_a", {}), t.get("opt_b", {}), t.get("opt_c", {})]
	for i in range(3):
		var o: Dictionary = opts[i]
		var txt := String(o.get("label", ""))
		if o.has("stat"):
			txt += "（%s）" % ContentLibrary.get_stat_label(String(o["stat"]))
		else:
			txt += "（倾听）"
		var btn := UiThemeHelper.make_button(txt, 256, true)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var idx := i
		btn.pressed.connect(func():
			close_menu()
			chat_picked.emit(_chat_topic_idx, idx)
		)
		_body_box.add_child(btn)
	_add_back_btn(session)


func _render_bag(session: JourneySession) -> void:
	var comp := session.companion
	if _lbl_npc_bag_title != null:
		_lbl_npc_bag_title.text = "%s 的行囊（%d 件）" % [comp.npc_name, comp.bag.instances.size()]
	if _npc_bag_view != null:
		_npc_bag_view.bind(comp.bag, true)
	_npc_bag_override_hint = ""
	_update_npc_bag_hint(-1)


func _render_action(session: JourneySession) -> void:
	var comp := session.companion
	var tip := UiThemeHelper.style_label(Label.new(), 11, UiThemeHelper.INK_MUTED)
	tip.text = "牵手最多加1次好感（牵手后可持续同行），其余动作最多加2次；达上限后可随时免费互动。"
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(tip)

	if comp.is_holding_hands:
		var btn_rel := UiThemeHelper.make_button("松开手（随时免费 · 取消牵手）", 256, true)
		btn_rel.pressed.connect(func():
			close_menu()
			action_picked.emit("release_hands")
		)
		_body_box.add_child(btn_rel)

	for aid in ["hold_hands", "hug", "pat_head", "sit_back"]:
		if aid == "hold_hands" and comp.is_holding_hands:
			continue
		var cap_id := String(aid)
		var chk := Validators.can_perform_companion_action(session, cap_id)
		var ok := bool(chk["ok"])
		var cnt := comp.get_action_gain_count(cap_id)
		var cap := comp.get_action_gain_cap(cap_id)
		var cost_txt := CompanionSystem.format_interaction_cost(cap_id)
		var suffix := "（%s · 自由互动）" % cost_txt if cnt >= cap else "（%s · %d/%d）" % [cost_txt, cnt, cap]
		var btn := UiThemeHelper.make_button(String(CompanionSystem.ACTION_LABELS[cap_id]) + " " + suffix, 256, ok)
		btn.disabled = not ok
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func():
			close_menu()
			action_picked.emit(cap_id)
		)
		_body_box.add_child(btn)

	var sep_act := HSeparator.new()
	_body_box.add_child(sep_act)

	var can_act := (not session.companion_action_used_this_year) and (session.phase != JourneySession.Phase.ENDED)
	var row_rel := HBoxContainer.new()
	row_rel.add_theme_constant_override("separation", 6)
	_body_box.add_child(row_rel)

	var btn_cf := UiThemeHelper.make_button("郑重表白", 125, can_act)
	btn_cf.disabled = not can_act
	btn_cf.pressed.connect(func():
		_tab = "confirm_confess"
		refresh(session)
	)
	row_rel.add_child(btn_cf)

	var btn_fw := UiThemeHelper.make_button("道别", 125, false)
	btn_fw.disabled = not can_act
	btn_fw.pressed.connect(func():
		_tab = "confirm_farewell"
		refresh(session)
	)
	row_rel.add_child(btn_fw)

	_add_back_btn(session)


func _render_more(session: JourneySession) -> void:
	_render_action(session)


func _render_confirm(msg: String, on_yes: Callable) -> void:
	var lbl := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_DARK)
	lbl.text = msg
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_body_box.add_child(row)
	var b_no := UiThemeHelper.make_button("再想想", 118)
	b_no.pressed.connect(func():
		_tab = "action"
		refresh(_session)
	)
	row.add_child(b_no)
	var b_yes := UiThemeHelper.make_button("确认", 118, true)
	b_yes.pressed.connect(on_yes)
	row.add_child(b_yes)


func _add_back_btn(session: JourneySession) -> void:
	var b := UiThemeHelper.make_button("返回", 80)
	b.pressed.connect(func():
		_tab = "root"
		refresh(session)
	)
	_body_box.add_child(b)
