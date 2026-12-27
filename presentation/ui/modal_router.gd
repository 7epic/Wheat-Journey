class_name ModalRouter
extends Control
## V1.2 弹窗路由器（站点非阻塞侧栏HUD、年末全动作含表白拿取、二次确认、remove_child零帧抖动）

const _StatHexRadar := preload("res://presentation/ui/stat_hex_radar.gd")

signal childhood_picked(idx: int)
signal station_rest_clicked()
signal station_hangout_clicked(hangout_id: String)
signal station_buy_clicked(item_id: String)
signal station_invite_clicked()
signal station_decline_clicked()
signal station_leave_clicked()
signal chat_picked(topic_idx: int, option_idx: int)
signal gift_picked(uid: int)
signal action_picked(action_id: String)
signal take_item_picked(npc_item_uid: int)
signal farewell_confirmed()
signal confess_confirmed()
signal life_event_option_picked(option_idx: int)
signal life_event_claim_reward(idx: int, direct_consume: bool)
signal life_event_discard_reward(idx: int)
signal life_event_closed()
signal year_end_skip_clicked()
signal companion_retain_decided(try_retain: bool)
signal rescuer_invite_decided(accept: bool)
signal restart_clicked()
signal return_to_menu_clicked()

var backdrop: ColorRect
var card_panel: PanelContainer
var body_scroll: ScrollContainer
var title_lbl: Label
var body_box: VBoxContainer
var footer_box: HBoxContainer
var _card_vbox: VBoxContainer
var _ending_frame_decor: Control
var _is_ending_chrome: bool = false

var active_modal: String = ""
var active_payload: Dictionary = {}
var active_sub_modal: String = ""
var _chat_topic_idx: int = 0
var _last_event_result: Dictionary = {}
var _last_town_event_result: Dictionary = {}


static func _clear_children(container: Node) -> void:
	## 修复 P2 1帧高度闪烁：先 remove_child 再 queue_free
	for c in container.get_children().duplicate():
		container.remove_child(c)
		c.queue_free()


class _EndingFrameDecor extends Control:
	## 精装纪念信笺内圈鎏金细框与四角花饰（纯绘制不拦截鼠标）
	func _draw() -> void:
		if size.x < 80.0 or size.y < 80.0:
			return
		var pad := Vector2(-20.0, -14.0)
		var r := Rect2(pad, size - pad * 2.0)
		var gold_soft := Color(0.76, 0.59, 0.30, 0.44)
		var gold_hi := Color(0.74, 0.54, 0.22, 0.78)
		# 内嵌鎏金细框
		draw_rect(r, gold_soft, false, 1.2)
		draw_rect(r.grow(-5.0), Color(0.76, 0.59, 0.30, 0.20), false, 1.0)
		# 四角折角装饰与菱形微缀
		var corner_len := 24.0
		var corners := [
			[r.position, Vector2(1, 0), Vector2(0, 1)],
			[Vector2(r.end.x, r.position.y), Vector2(-1, 0), Vector2(0, 1)],
			[Vector2(r.position.x, r.end.y), Vector2(1, 0), Vector2(0, -1)],
			[r.end, Vector2(-1, 0), Vector2(0, -1)],
		]
		for c in corners:
			var p: Vector2 = c[0]
			var dx: Vector2 = c[1]
			var dy: Vector2 = c[2]
			draw_line(p, p + dx * corner_len, gold_hi, 2.2, true)
			draw_line(p, p + dy * corner_len, gold_hi, 2.2, true)
			var d_c := p + (dx + dy) * 7.5
			var dia := PackedVector2Array([
				d_c + Vector2(0, -3.5),
				d_c + Vector2(3.5, 0),
				d_c + Vector2(0, 3.5),
				d_c + Vector2(-3.5, 0),
			])
			draw_colored_polygon(dia, gold_hi)


class _WheatEmblemDivider extends Control:
	## 居中鎏金麦穗徽记分隔线（用于结局眉题与尾句收束）
	var compact: bool = false

	func _init(p_compact: bool = false) -> void:
		compact = p_compact
		custom_minimum_size = Vector2(220.0, 22.0 if p_compact else 30.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cx := size.x * 0.5
		var cy := size.y * 0.5
		var line_col := Color(0.76, 0.58, 0.28, 0.55)
		var gold := Color(0.78, 0.57, 0.22, 0.92)
		var gold_light := Color(0.92, 0.77, 0.44, 0.95)
		var half_gap := 24.0 if compact else 42.0
		var side_w := minf(size.x * 0.44 - half_gap, 160.0 if compact else 280.0)
		if side_w > 12.0:
			draw_line(Vector2(cx - half_gap - side_w, cy), Vector2(cx - half_gap, cy), line_col, 1.3, true)
			draw_line(Vector2(cx + half_gap, cy), Vector2(cx + half_gap + side_w, cy), line_col, 1.3, true)
			draw_circle(Vector2(cx - half_gap - 4.0, cy), 2.0, gold)
			draw_circle(Vector2(cx + half_gap + 4.0, cy), 2.0, gold)
		if compact:
			var d := PackedVector2Array([
				Vector2(cx, cy - 5.0),
				Vector2(cx + 6.0, cy),
				Vector2(cx, cy + 5.0),
				Vector2(cx - 6.0, cy),
			])
			draw_colored_polygon(d, gold)
			return
		# 手绘风格双支麦穗徽记
		for s in [-1.0, 1.0]:
			var stem0 := Vector2(cx, cy + 9.0)
			var stem1 := Vector2(cx + s * 22.0, cy - 7.0)
			draw_line(stem0, stem1, gold, 1.8, true)
			for k in range(3):
				var t := 0.34 + float(k) * 0.24
				var gp := stem0.lerp(stem1, t)
				var grain := PackedVector2Array([
					gp,
					gp + Vector2(s * 6.5, -5.5),
					gp + Vector2(s * 9.5, -1.5),
					gp + Vector2(s * 3.5, 2.5),
				])
				draw_colored_polygon(grain, gold_light)
				draw_polyline(PackedVector2Array([grain[0], grain[1], grain[2], grain[3], grain[0]]), gold, 1.0, true)
		var center_dia := PackedVector2Array([
			Vector2(cx, cy - 6.0),
			Vector2(cx + 5.0, cy),
			Vector2(cx, cy + 6.0),
			Vector2(cx - 5.0, cy),
		])
		draw_colored_polygon(center_dia, gold)


func build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	resized.connect(_on_modal_resized)

	backdrop = ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.12, 0.10, 0.08, 0.42)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	card_panel = PanelContainer.new()
	card_panel.custom_minimum_size = Vector2(640, 430)
	card_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	card_panel.add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style(UiThemeHelper.PAPER_BG, 10, 2))
	center.add_child(card_panel)

	_ending_frame_decor = _EndingFrameDecor.new()
	_ending_frame_decor.name = "EndingFrameDecor"
	_ending_frame_decor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ending_frame_decor.visible = false
	_ending_frame_decor.z_index = 2
	card_panel.add_child(_ending_frame_decor)

	_card_vbox = VBoxContainer.new()
	_card_vbox.add_theme_constant_override("separation", 8)
	card_panel.add_child(_card_vbox)

	title_lbl = UiThemeHelper.style_label(Label.new(), 18)
	_card_vbox.add_child(title_lbl)

	body_scroll = ScrollContainer.new()
	body_scroll.name = "ModalBodyScroll"
	body_scroll.custom_minimum_size = Vector2(600, 330)
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_vbox.add_child(body_scroll)

	body_box = VBoxContainer.new()
	body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_box.add_theme_constant_override("separation", 6)
	body_scroll.add_child(body_box)

	footer_box = HBoxContainer.new()
	footer_box.add_theme_constant_override("separation", 8)
	footer_box.alignment = BoxContainer.ALIGNMENT_END
	_card_vbox.add_child(footer_box)


func _on_modal_resized() -> void:
	if visible and _is_ending_chrome:
		_apply_ending_dimensions()


func _apply_ending_dimensions() -> void:
	var vp := get_viewport_rect().size
	if vp.x < 200.0 or vp.y < 200.0:
		vp = Vector2(1920.0, 1080.0)
	# 严格确保通关纪念面板占全屏面积 >= 75%（0.88 × 0.88 = 77.4%）
	var target_w := maxf(vp.x * 0.88, minf(vp.x - 32.0, 960.0))
	var target_h := maxf(vp.y * 0.88, minf(vp.y - 32.0, 620.0))
	card_panel.custom_minimum_size = Vector2(roundf(target_w), roundf(target_h))
	body_scroll.custom_minimum_size = Vector2(roundf(target_w - 84.0), roundf(target_h - 156.0))


func _apply_modal_chrome(is_ending: bool) -> void:
	_is_ending_chrome = is_ending
	if card_panel == null or body_scroll == null or _card_vbox == null:
		return
	if is_ending:
		backdrop.color = Color(0.08, 0.06, 0.04, 0.66)
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.976, 0.950, 0.892, 0.98)
		st.border_color = Color(0.75, 0.58, 0.30, 0.90)
		st.set_border_width_all(2)
		st.set_corner_radius_all(18)
		st.shadow_color = Color(0.07, 0.04, 0.02, 0.44)
		st.shadow_size = 30
		st.shadow_offset = Vector2(0, 10)
		st.content_margin_left = 38
		st.content_margin_right = 38
		st.content_margin_top = 26
		st.content_margin_bottom = 24
		card_panel.add_theme_stylebox_override("panel", st)
		_ending_frame_decor.visible = true
		_card_vbox.add_theme_constant_override("separation", 12)
		title_lbl.visible = false
		body_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body_box.add_theme_constant_override("separation", 14)
		footer_box.alignment = BoxContainer.ALIGNMENT_CENTER
		footer_box.add_theme_constant_override("separation", 20)
		_apply_ending_dimensions()
	else:
		card_panel.custom_minimum_size = Vector2(640, 430)
		card_panel.add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style(UiThemeHelper.PAPER_BG, 10, 2))
		_ending_frame_decor.visible = false
		_card_vbox.add_theme_constant_override("separation", 8)
		title_lbl.visible = true
		body_scroll.custom_minimum_size = Vector2(600, 330)
		body_box.size_flags_vertical = Control.SIZE_FILL
		body_box.add_theme_constant_override("separation", 6)
		footer_box.alignment = BoxContainer.ALIGNMENT_END
		footer_box.add_theme_constant_override("separation", 8)


func show_modal(kind: String, payload: Dictionary, session: JourneySession) -> void:
	active_modal = kind
	active_payload = payload.duplicate(true)
	active_sub_modal = ""
	_last_event_result = session.active_event_result.duplicate(true) if kind == "life_event" else {}
	_last_town_event_result = {}
	refresh(session)


func close_all() -> void:
	active_modal = ""
	active_sub_modal = ""
	active_payload.clear()
	_last_event_result.clear()
	_last_town_event_result.clear()
	visible = false
	_apply_modal_chrome(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE


func open_sub_modal(sub: String, session: JourneySession) -> void:
	active_sub_modal = sub
	if sub == "chat" and session != null:
		if session.companion != null:
			_chat_topic_idx = ContentLibrary.pick_chat_topic_index(session.companion.get_relation_stage_index(), session.rng, session.companion.used_chat_ids)
		else:
			var topics := ContentLibrary.get_chat_topics()
			_chat_topic_idx = session.rng.randi_range(0, maxi(0, topics.size() - 1))
	refresh(session)


func close_sub_modal(session: JourneySession) -> void:
	active_sub_modal = ""
	refresh(session)


func set_life_event_result(res: Dictionary, session: JourneySession) -> void:
	_last_event_result = res.duplicate(true)
	refresh(session)


func is_blocking_modal() -> bool:
	var target := active_sub_modal if active_sub_modal != "" else active_modal
	return visible and (target in ["childhood", "intro", "ending"])


func is_point_in_modal(screen_pos: Vector2) -> bool:
	if not visible:
		return false
	if is_blocking_modal():
		return true
	if card_panel != null and card_panel.visible and card_panel.get_global_rect().has_point(screen_pos):
		return true
	return false


func refresh(session: JourneySession) -> void:
	if session == null or body_box == null:
		return
	var target := active_sub_modal if active_sub_modal != "" else active_modal
	if target == "":
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return

	visible = true
	# 修复 P1 站点锁死底层 HUD：站点、年末与互动子菜单期间背景层不阻挡侧栏背包/旅伴/顶栏点击
	var block_bg := target in ["childhood", "intro", "ending", "companion_retain", "rescue_invite"]
	mouse_filter = Control.MOUSE_FILTER_STOP if block_bg else Control.MOUSE_FILTER_IGNORE
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP if block_bg else Control.MOUSE_FILTER_IGNORE
	backdrop.color = Color(0.12, 0.10, 0.08, 0.45) if block_bg else Color(0.12, 0.10, 0.08, 0.16)
	_apply_modal_chrome(target == "ending")

	_clear_children(body_box)
	_clear_children(footer_box)
	body_scroll.scroll_vertical = 0

	match target:
		"childhood":
			_render_childhood(session)
		"intro":
			_render_intro(session)
		"town_event":
			_render_town_event(session)
		"campfire", "town":
			_render_station(session, target == "town")
		"life_event":
			_render_life_event(session)
		"year_end":
			_render_year_end(session)
		"companion_retain":
			_render_companion_retain(session)
		"rescue_invite":
			_render_rescue_invite(session)
		"ending":
			_render_ending(session)
		"chat":
			_render_chat(session)
		"gift":
			_render_gift(session)
		"action":
			_render_action(session)
		"take_item":
			_render_take_item(session)
		"confirm_confess":
			_render_confirm("郑重表白", "确定要向 %s 表明心意吗？\n若成功将直接定情结算结局；若被拒，对方可能离去或关系明显疏远。" % (session.companion.npc_name if session.companion != null else ""), func():
				active_sub_modal = ""
				confess_confirmed.emit()
			, session)
		"confirm_farewell":
			_render_confirm("主动道别", "确定要与 %s 道别吗？道别后本局将无法再次结伴同行。" % (session.companion.npc_name if session.companion != null else ""), func():
				active_sub_modal = ""
				farewell_confirmed.emit()
			, session)
		"confirm_switch":
			var cur_nm := session.companion.npc_name if session.companion != null else ""
			var new_nm := session.station_candidate.npc_name if session.station_candidate != null else ""
			_render_confirm("更换旅伴确认", "你当前正与 %s 同行。若向 %s 发起邀请并成功，将与 %s 永久道别；即便被拒也会消耗本年互动次数。确定邀请吗？" % [cur_nm, new_nm, cur_nm], func():
				active_sub_modal = ""
				station_invite_clicked.emit()
			, session)


func _render_companion_retain(_session: JourneySession) -> void:
	var nm := String(active_payload.get("npc_name", "旅伴"))
	var aff := clampf(float(active_payload.get("affection", 0.0)), 0.0, 100.0)
	var pct := int(round(aff))
	var line := String(active_payload.get("line", "%s停下脚步，向你轻声道别，准备独自踏上新的路途。" % nm))
	title_lbl.text = "离别之际 · %s" % nm
	_add_para(line, UiThemeHelper.INK_DARK, 15)
	_add_para("是否开口挽留对方？\n挽留成功率为当前好感度（%d%%）；若挽留成功，对方将再陪你同行 5 年（每位旅伴最多延长 5 年）。" % pct, UiThemeHelper.INK_MUTED, 13)

	var btn_retain := UiThemeHelper.make_button("挽留对方（%d%%）" % pct, 140, true)
	btn_retain.pressed.connect(func(): companion_retain_decided.emit(true))
	footer_box.add_child(btn_retain)

	var btn_bye := UiThemeHelper.make_button("目送道别", 110, false)
	btn_bye.pressed.connect(func(): companion_retain_decided.emit(false))
	footer_box.add_child(btn_bye)


func _render_rescue_invite(_session: JourneySession) -> void:
	var is_comp_rescue := bool(active_payload.get("is_companion_rescue", false))
	var nm := String(active_payload.get("npc_name", "旅人"))
	var restore_desc := String(active_payload.get("restore_desc", "状态已稳住"))
	title_lbl.text = "绝处逢生 · %s" % nm
	if is_comp_rescue:
		_add_para("视线再次清晰时，温暖的阳光洒在麦穗间。与你同行的「%s」一直守在身旁，满眼关切地照料着虚弱的你，将你从鬼门关拉了回来。" % nm, UiThemeHelper.INK_DARK, 15)
		_add_para("在对方的悉心照拂下，你缓过了最危险的一关（已补充：%s）。" % restore_desc, Color(0.20, 0.45, 0.24), 13)
		var btn_ok := UiThemeHelper.make_button("继续前行", 120, true)
		btn_ok.pressed.connect(func(): rescuer_invite_decided.emit(false))
		footer_box.add_child(btn_ok)
		return

	_add_para("视线再次清晰时，温暖的阳光洒在麦穗间。一位面容和善、品行端正的旅人「%s」正守在你身旁，细心照料着虚弱的你。" % nm, UiThemeHelper.INK_DARK, 15)
	_add_para("在对方及时的照拂下，你缓过了最危险的一关（已补充：%s）。" % restore_desc, Color(0.20, 0.45, 0.24), 13)
	_add_para("是否趁此机会邀请「%s」与你结伴同行？" % nm, UiThemeHelper.INK_MUTED, 13)

	var btn_inv := UiThemeHelper.make_button("邀请同行", 120, true)
	btn_inv.pressed.connect(func(): rescuer_invite_decided.emit(true))
	footer_box.add_child(btn_inv)

	var btn_thx := UiThemeHelper.make_button("道谢告别", 120, false)
	btn_thx.pressed.connect(func(): rescuer_invite_decided.emit(false))
	footer_box.add_child(btn_thx)


func _add_para(text: String, col: Color = UiThemeHelper.INK_DARK, size: int = 13) -> Label:
	var lbl := UiThemeHelper.style_label(Label.new(), size, col)
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_box.add_child(lbl)
	return lbl


func _render_childhood(session: JourneySession) -> void:
	var rnd := int(active_payload.get("round", session.childhood_round + 1))
	var tot := int(active_payload.get("total_rounds", session.rules.childhood_rounds))
	title_lbl.text = "童年成长（第 %d / %d 轮）" % [rnd, tot]
	_add_para("十岁启程前的这段日子，你会把时间花在哪件事上？", UiThemeHelper.INK_MUTED)

	var choices: Array = active_payload.get("choices", session.childhood_current_choices)
	for i in range(choices.size()):
		var ch: Dictionary = choices[i]
		var btn := UiThemeHelper.make_button(String(ch.get("text", "")), 490, true)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var idx := i
		btn.pressed.connect(func(): childhood_picked.emit(idx))
		body_box.add_child(btn)


func _render_station(session: JourneySession, is_town: bool) -> void:
	title_lbl.text = "沿途城镇（%d岁 · %s）" % [session.age, session.get_season_name()] if is_town else "篝火营地（%d岁 · %s）" % [session.age, session.get_season_name()]
	_add_para("提示：站点期间可直接操作右侧背包（服用/穿戴/出售/拆解）与左下角旅伴面板。", UiThemeHelper.INK_MUTED, 12)

	# 1. 休息
	var rest_row := HBoxContainer.new()
	rest_row.add_theme_constant_override("separation", 8)
	var rest_text := "旅店休息（%d金 · 补满体力/口渴/饥饿）" % session.rules.town_rest_cost if is_town else "篝火休整（免费 · 恢复80%已损体力与50%已损精神）"
	var btn_rest := UiThemeHelper.make_button(rest_text, 400, not session.station_rest_used)
	btn_rest.disabled = session.station_rest_used or (is_town and session.gold < session.rules.town_rest_cost)
	btn_rest.pressed.connect(func(): station_rest_clicked.emit())
	rest_row.add_child(btn_rest)
	body_box.add_child(rest_row)

	# 2. 城镇 5 处闲逛
	if is_town and not session.station_hangout_used:
		_add_para("城镇闲逛（花费 %d 金，每城限 1 次，选择一处去处）：" % session.rules.town_hangout_cost, UiThemeHelper.INK_DARK, 13)
		var h_grid := GridContainer.new()
		h_grid.columns = 3
		h_grid.add_theme_constant_override("h_separation", 6)
		h_grid.add_theme_constant_override("v_separation", 6)
		for h in ContentLibrary.get_town_hangouts():
			var hid := String(h["id"])
			var btn_h := UiThemeHelper.make_button(String(h["name"]), 150, session.gold >= session.rules.town_hangout_cost)
			btn_h.disabled = session.gold < session.rules.town_hangout_cost
			btn_h.pressed.connect(func(): station_hangout_clicked.emit(hid))
			h_grid.add_child(btn_h)
		body_box.add_child(h_grid)

	# 3. 候选旅伴卡片（绝不泄露精确属性或好感数值）
	if session.station_candidate != null:
		var cand := session.station_candidate
		var c_panel := PanelContainer.new()
		c_panel.add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style(UiThemeHelper.PAPER_ALT, 6, 1))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		c_panel.add_child(cv)

		var ch_lbl := UiThemeHelper.style_label(Label.new(), 14)
		ch_lbl.text = "偶遇旅人：%s（%d岁）" % [cand.npc_name, cand.age]
		cv.add_child(ch_lbl)
		for hint in cand.initial_hints:
			var hl := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_MUTED)
			hl.text = "· " + String(hint)
			hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cv.add_child(hl)
		var revealed_traits: Array[Dictionary] = cand.get_revealed_trait_entries()
		for tr_item in revealed_traits:
			var tl := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_DARK)
			tl.text = "· 性格印象：「%s」——%s" % [String(tr_item.get("name", "")), String(tr_item.get("desc", ""))]
			tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cv.add_child(tl)

		var act_row := HBoxContainer.new()
		act_row.add_theme_constant_override("separation", 8)
		var inv_label := "更换旅伴并邀请" if session.companion != null else "邀请结伴同行"
		var btn_inv := UiThemeHelper.make_button(inv_label, 150, true)
		btn_inv.disabled = session.companion_action_used_this_year
		btn_inv.pressed.connect(func():
			if session.companion != null:
				open_sub_modal("confirm_switch", session)
			else:
				station_invite_clicked.emit()
		)
		act_row.add_child(btn_inv)

		var btn_dec := UiThemeHelper.make_button("礼貌婉拒", 100)
		btn_dec.pressed.connect(func(): station_decline_clicked.emit())
		act_row.add_child(btn_dec)
		cv.add_child(act_row)
		body_box.add_child(c_panel)

	# 4. 城镇集市购买列表（V1.3 §8.1：篝火营地无集市）
	if is_town:
		_add_para("城镇集市（出售/拆解/制作请在右侧背包面板直接点击）：", UiThemeHelper.INK_DARK, 13)
		var keys := session.station_market_stock.keys()
		keys.sort()
		for iid_v in keys:
			var iid := String(iid_v)
			var stock := int(session.station_market_stock.get(iid, 0))
			if stock <= 0:
				continue
			var spec := ItemsCatalog.get_item(iid)
			var price := int(spec.get("buy", 0))
			var chk := Validators.can_buy_item(session, iid)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			var lbl := UiThemeHelper.style_label(Label.new(), 12)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.text = "%s  （余%d · %d金）" % [ItemsCatalog.get_item_name(iid), stock, price]
			row.add_child(lbl)
			var btn_b := UiThemeHelper.make_button("购买", 60, bool(chk["ok"]))
			btn_b.disabled = not bool(chk["ok"])
			btn_b.tooltip_text = String(chk.get("reason", ""))
			var id_cap := iid
			btn_b.pressed.connect(func(): station_buy_clicked.emit(id_cap))
			row.add_child(btn_b)
			body_box.add_child(row)
	else:
		if session.station_candidate == null:
			_add_para("今夜的篝火旁十分安静，未见其他过路旅人。", UiThemeHelper.INK_MUTED, 12)
		_add_para("提示：篝火营地无集市买卖；可在右侧背包面板进行制作、拆解或整理行囊。", UiThemeHelper.INK_MUTED, 12)

	var btn_leave := UiThemeHelper.make_button("整装启程，离开站点", 180, true)
	btn_leave.pressed.connect(func(): station_leave_clicked.emit())
	footer_box.add_child(btn_leave)


func _render_life_event(session: JourneySession) -> void:
	var ev: Dictionary = session.active_event
	title_lbl.text = "路途见闻 · %s" % String(ev.get("title", "旅途事件"))

	if _last_event_result.is_empty():
		_add_para(String(ev.get("desc", "")), UiThemeHelper.INK_DARK, 14)
		var options: Array = ev.get("options", [])
		for i in range(options.size()):
			var opt: Dictionary = options[i]
			var chk: Dictionary = LifeEventSystem.can_choose_option(session, opt)
			var ok := bool(chk["ok"])
			var txt := "%s. %s" % [String(opt.get("key", "")), String(opt.get("label", ""))]
			if not ok:
				txt += "  [%s]" % String(chk.get("reason", ""))
			var btn := UiThemeHelper.make_button(txt, 490, ok)
			btn.disabled = not ok
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var idx := i
			btn.pressed.connect(func(): life_event_option_picked.emit(idx))
			body_box.add_child(btn)
	else:
		_add_para(String(_last_event_result.get("outcome_desc", "")), UiThemeHelper.INK_DARK, 14)
		var comp_r := String(_last_event_result.get("companion_reaction", ""))
		if comp_r != "":
			_add_para(comp_r, UiThemeHelper.ACCENT_SAGE, 13)
		if not session.pending_event_rewards.is_empty():
			_add_para("奖励暂存于路旁，可装入背包、当场食用或舍弃。", Color(0.68, 0.36, 0.08), 12)
			for i in range(session.pending_event_rewards.size()):
				var iid := session.pending_event_rewards[i]
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 6)
				var lbl := UiThemeHelper.style_label(Label.new(), 12)
				lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				lbl.text = ItemsCatalog.get_item_name(iid)
				row.add_child(lbl)
				var idx := i
				var fits := session.bag.can_fit_item(iid)
				var btn_put := UiThemeHelper.make_button("装入背包", 76, fits)
				btn_put.disabled = not fits
				btn_put.pressed.connect(func(): life_event_claim_reward.emit(idx, false))
				row.add_child(btn_put)
				if ItemsCatalog.is_consumable(iid):
					var btn_eat := UiThemeHelper.make_button("当场食用", 76, true)
					btn_eat.pressed.connect(func(): life_event_claim_reward.emit(idx, true))
					row.add_child(btn_eat)
				var btn_drop := UiThemeHelper.make_button("舍弃", 52)
				btn_drop.pressed.connect(func(): life_event_discard_reward.emit(idx))
				row.add_child(btn_drop)
				body_box.add_child(row)

		var btn_ok := UiThemeHelper.make_button("继续前行" if session.pending_event_rewards.is_empty() else "舍弃余下奖励并前行", 140, true)
		btn_ok.pressed.connect(func(): life_event_closed.emit())
		footer_box.add_child(btn_ok)


func _render_year_end(session: JourneySession) -> void:
	## 修复 P1：年末防吞弹窗完整提供聊天/送礼/动作/拿取/道别/表白/跳过，绝不吞掉第15年或79岁表白机会
	var comp := session.companion
	var nm := comp.npc_name if comp != null else "旅伴"
	title_lbl.text = "岁末提醒（%d岁）" % session.age
	var warn := "今年尚有 1 次与 %s 的主动互动机会未用。" % nm
	if bool(active_payload.get("is_final_companion_year", false)):
		warn += "\n【重要】今年是与 %s 同行的最后一年，若不表白，岁末后将和平道别！" % nm
	_add_para(warn, UiThemeHelper.INK_DARK, 14)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	body_box.add_child(grid)

	var btn_c := UiThemeHelper.make_button("聊天", 145, true)
	btn_c.pressed.connect(func(): open_sub_modal("chat", session))
	grid.add_child(btn_c)

	var btn_g := UiThemeHelper.make_button("送礼", 145, not session.bag.is_empty())
	btn_g.disabled = session.bag.is_empty()
	btn_g.pressed.connect(func(): open_sub_modal("gift", session))
	grid.add_child(btn_g)

	var btn_a := UiThemeHelper.make_button("亲密动作", 145, true)
	btn_a.pressed.connect(func(): open_sub_modal("action", session))
	grid.add_child(btn_a)

	var btn_t := UiThemeHelper.make_button("拿取旅伴物品", 145)
	btn_t.disabled = not Validators.can_take_any_npc_item(session)
	btn_t.pressed.connect(func(): open_sub_modal("take_item", session))
	grid.add_child(btn_t)

	var btn_f := UiThemeHelper.make_button("主动道别", 145)
	btn_f.pressed.connect(func(): open_sub_modal("confirm_farewell", session))
	grid.add_child(btn_f)

	var btn_cf := UiThemeHelper.make_button("郑重表白", 145, true)
	btn_cf.pressed.connect(func(): open_sub_modal("confirm_confess", session))
	grid.add_child(btn_cf)

	var btn_skip := UiThemeHelper.make_button("跳过本年，进入下一年", 180)
	btn_skip.pressed.connect(func(): year_end_skip_clicked.emit())
	footer_box.add_child(btn_skip)


func _render_chat(session: JourneySession) -> void:
	var topics := ContentLibrary.get_chat_topics()
	var t: Dictionary = topics[clampi(_chat_topic_idx, 0, topics.size() - 1)]
	title_lbl.text = "与旅伴聊天 · %s" % String(t.get("title", ""))
	_add_para(String(t.get("prompt", "")), UiThemeHelper.INK_DARK, 14)

	var opts := [t.get("opt_a", {}), t.get("opt_b", {}), t.get("opt_c", {})]
	for i in range(3):
		var o: Dictionary = opts[i]
		var lbl_txt := String(o.get("label", ""))
		var btn := UiThemeHelper.make_button(lbl_txt, 490, true)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var idx := i
		btn.pressed.connect(func():
			active_sub_modal = ""
			chat_picked.emit(_chat_topic_idx, idx)
		)
		body_box.add_child(btn)

	var btn_back := UiThemeHelper.make_button("返回", 80)
	btn_back.pressed.connect(func(): close_sub_modal(session))
	footer_box.add_child(btn_back)


func _render_gift(session: JourneySession) -> void:
	title_lbl.text = "赠送礼物"
	_add_para("选择一件完好物品送给 %s：" % (session.companion.npc_name if session.companion != null else ""), UiThemeHelper.INK_MUTED)
	for inst in session.bag.instances:
		var uid := int(inst.get("uid", -1))
		var chk := Validators.can_gift_instance(session, uid)
		if not bool(chk["ok"]):
			continue
		var iid := String(inst.get("item_id", ""))
		var dur := int(inst.get("durability", 0))
		var mdur := int(inst.get("max_durability", 0))
		var txt := "%s%s" % [ItemsCatalog.get_item_name(iid), " (%d/%d)" % [dur, mdur] if mdur > 0 else ""]
		var btn := UiThemeHelper.make_button(txt, 490, true)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func():
			active_sub_modal = ""
			gift_picked.emit(uid)
		)
		body_box.add_child(btn)

	var btn_back := UiThemeHelper.make_button("返回", 80)
	btn_back.pressed.connect(func(): close_sub_modal(session))
	footer_box.add_child(btn_back)


func _render_action(session: JourneySession) -> void:
	title_lbl.text = "亲密互动动作"
	_add_para("牵手最多加1次好感（牵手后可持续同行），其余动作最多加2次；达上限后可随时免费演出：", UiThemeHelper.INK_MUTED)
	var comp := session.companion
	if comp != null and comp.is_holding_hands:
		var btn_rel := UiThemeHelper.make_button("松开手（随时免费 · 取消牵手）", 490, true)
		btn_rel.pressed.connect(func():
			active_sub_modal = ""
			action_picked.emit("release_hands")
		)
		body_box.add_child(btn_rel)
	for aid in ["hold_hands", "hug", "pat_head", "sit_back"]:
		if comp != null and aid == "hold_hands" and comp.is_holding_hands:
			continue
		var cap_id: String = String(aid)
		var chk := Validators.can_perform_companion_action(session, cap_id)
		var ok := bool(chk["ok"])
		var cnt := comp.get_action_gain_count(cap_id) if comp != null else 0
		var cap := comp.get_action_gain_cap(cap_id) if comp != null else 2
		var cost_txt := CompanionSystem.format_interaction_cost(cap_id)
		var suf := "（自由互动 · 不耗状态）" if cnt >= cap else "（%s · %d/%d）" % [cost_txt, cnt, cap]
		var btn := UiThemeHelper.make_button(String(CompanionSystem.ACTION_LABELS[cap_id]) + " " + suf, 490, ok)
		btn.disabled = not ok
		btn.pressed.connect(func():
			active_sub_modal = ""
			action_picked.emit(cap_id)
		)
		body_box.add_child(btn)

	var btn_back := UiThemeHelper.make_button("返回", 80)
	btn_back.pressed.connect(func(): close_sub_modal(session))
	footer_box.add_child(btn_back)


func _render_take_item(session: JourneySession) -> void:
	title_lbl.text = "向旅伴拿取物品"
	if session.companion == null:
		return
	var shareables := session.companion.get_personal_shareable_instances()
	if shareables.is_empty():
		_add_para("旅伴行囊里暂无可分享的自有物资（下次进站会补充）。", UiThemeHelper.INK_MUTED)
	for inst in shareables:
		var uid := int(inst.get("uid", -1))
		var iid := String(inst.get("item_id", ""))
		var chk := Validators.can_take_npc_item(session, uid)
		var ok := bool(chk["ok"])
		var txt := ItemsCatalog.get_item_name(iid) + ("" if ok else " [背包放不下]")
		var btn := UiThemeHelper.make_button(txt, 490, ok)
		btn.disabled = not ok
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func():
			active_sub_modal = ""
			take_item_picked.emit(uid)
		)
		body_box.add_child(btn)

	var btn_back := UiThemeHelper.make_button("返回", 80)
	btn_back.pressed.connect(func(): close_sub_modal(session))
	footer_box.add_child(btn_back)


func _render_confirm(title_str: String, msg: String, on_ok: Callable, session: JourneySession) -> void:
	title_lbl.text = title_str
	_add_para(msg, UiThemeHelper.INK_DARK, 14)
	var btn_cancel := UiThemeHelper.make_button("再想想", 100)
	btn_cancel.pressed.connect(func(): close_sub_modal(session))
	footer_box.add_child(btn_cancel)
	var btn_yes := UiThemeHelper.make_button("确认执行", 120, true)
	btn_yes.pressed.connect(on_ok)
	footer_box.add_child(btn_yes)


func _render_intro(session: JourneySession) -> void:
	title_lbl.text = String(active_payload.get("title", "启程 · 十岁"))
	_add_para(String(active_payload.get("body", "十岁启程，金黄的麦田路在脚下铺开。")), UiThemeHelper.INK_DARK, 14)
	var btn_go := UiThemeHelper.make_button("背上行囊，踏上麦田路", 200, true)
	btn_go.pressed.connect(func(): session.dismiss_intro())
	footer_box.add_child(btn_go)


func _render_town_event(session: JourneySession) -> void:
	var ev: Dictionary = active_payload.get("event", session.pending_town_event) as Dictionary
	var loc_zh := String(ev.get("location_zh", "城镇"))
	title_lbl.text = "%s奇遇 · %s" % [loc_zh, String(ev.get("title", "偶遇"))]
	if _last_town_event_result.is_empty():
		_add_para(String(ev.get("desc", "")), UiThemeHelper.INK_DARK, 14)
		var opts := [ev.get("opt_a", {}), ev.get("opt_b", {})]
		for i in range(2):
			var o: Dictionary = opts[i] as Dictionary
			var lbl := String(o.get("label", ""))
			if lbl == "":
				continue
			var btn := UiThemeHelper.make_button(lbl, 490, true)
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var idx := i
			btn.pressed.connect(func():
				_last_town_event_result = session.resolve_town_hangout_event(idx)
				refresh(session)
			)
			body_box.add_child(btn)
	else:
		_add_para(String(_last_town_event_result.get("narrative", "此行颇有收获。")), UiThemeHelper.INK_DARK, 14)
		var btn_ok := UiThemeHelper.make_button("继续", 120, true)
		btn_ok.pressed.connect(func():
			_last_town_event_result.clear()
			close_all()
			if session.is_at_station():
				session.modal_requested.emit(session.station_type, {"age": session.age})
		)
		footer_box.add_child(btn_ok)


static func _make_ending_btn(text: String, min_w: float, accent: bool) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.custom_minimum_size = Vector2(min_w, 50)
	btn.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	btn.add_theme_font_size_override("font_size", 21)
	btn.add_theme_color_override("font_color", Color(0.22, 0.14, 0.06, 1.0) if accent else Color(0.30, 0.24, 0.17, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(0.16, 0.09, 0.03, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.16, 0.09, 0.03, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.93, 0.79, 0.49, 0.96) if accent else Color(0.975, 0.948, 0.892, 0.94)
	normal.border_color = Color(0.70, 0.49, 0.18, 0.92) if accent else Color(0.68, 0.56, 0.38, 0.76)
	normal.border_width_left = 1
	normal.border_width_right = 1
	normal.border_width_top = 1
	normal.border_width_bottom = 3
	normal.set_corner_radius_all(12)
	normal.shadow_color = Color(0.14, 0.09, 0.03, 0.16)
	normal.shadow_size = 8
	normal.shadow_offset = Vector2(0, 3)
	normal.content_margin_left = 24
	normal.content_margin_right = 24
	normal.content_margin_top = 10
	normal.content_margin_bottom = 10

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.97, 0.84, 0.55, 1.0) if accent else Color(0.995, 0.978, 0.935, 0.98)
	hover.border_color = Color(0.78, 0.54, 0.18, 1.0)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.86, 0.71, 0.41, 0.98) if accent else Color(0.92, 0.87, 0.77, 0.96)
	pressed.border_width_bottom = 1
	pressed.shadow_size = 2

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return btn


func _render_ending(session: JourneySession) -> void:
	var ed: Dictionary = session.ending_data
	var is_victory: bool = bool(ed.get("victory", false))
	var title_font := MenuThemeFactory.get_title_font()
	var body_font := MenuThemeFactory.get_body_font()

	# 1. 顶部居中纪念眉题区（麦穗徽记 + 书法标题 + 结局导语）
	var header_v := VBoxContainer.new()
	header_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_v.add_theme_constant_override("separation", 6)
	body_box.add_child(header_v)

	header_v.add_child(_WheatEmblemDivider.new(false))

	var hero_title := Label.new()
	hero_title.text = String(ed.get("title", "旅途终点"))
	hero_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hero_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero_title.add_theme_font_override("font", title_font)
	hero_title.add_theme_font_size_override("font_size", 36)
	hero_title.add_theme_color_override("font_color", Color(0.28, 0.18, 0.08, 1.0) if is_victory else Color(0.32, 0.25, 0.19, 1.0))
	header_v.add_child(hero_title)

	var body_txt := String(ed.get("body", String(ed.get("reason", ""))))
	if body_txt.strip_edges() != "":
		var sub_lbl := Label.new()
		sub_lbl.text = body_txt
		sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub_lbl.add_theme_font_override("font", body_font)
		sub_lbl.add_theme_font_size_override("font_size", 19)
		sub_lbl.add_theme_color_override("font_color", Color(0.40, 0.31, 0.21, 0.96))
		header_v.add_child(sub_lbl)

	if is_victory:
		# 2. 左右双栏纪念书卷：左栏（38%）评分徽章 + 旅伴六维雷达图 + 同行档案，右栏（62%）精装通关寄语信笺
		var spread := HBoxContainer.new()
		spread.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
		spread.add_theme_constant_override("separation", 24)
		body_box.add_child(spread)

		# --- 左栏：评分徽章 + 旅伴六维图 + 口碑余韵 + 同行档案 ---
		var left_scroll := ScrollContainer.new()
		left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		left_scroll.size_flags_stretch_ratio = 0.38
		left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		spread.add_child(left_scroll)

		var left_col := VBoxContainer.new()
		left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left_col.add_theme_constant_override("separation", 12)
		left_scroll.add_child(left_col)

		# 评分徽章卡（紧凑横排突出总分与拆解，留足空间给六维图与档案）
		var score_card := PanelContainer.new()
		var sc_st := StyleBoxFlat.new()
		sc_st.bg_color = Color(0.992, 0.968, 0.905, 0.98)
		sc_st.border_color = Color(0.79, 0.61, 0.29, 0.82)
		sc_st.border_width_left = 1
		sc_st.border_width_right = 1
		sc_st.border_width_top = 4
		sc_st.border_width_bottom = 2
		sc_st.set_corner_radius_all(14)
		sc_st.shadow_color = Color(0.16, 0.11, 0.04, 0.12)
		sc_st.shadow_size = 10
		sc_st.shadow_offset = Vector2(0, 4)
		sc_st.content_margin_left = 20
		sc_st.content_margin_right = 20
		sc_st.content_margin_top = 12
		sc_st.content_margin_bottom = 12
		score_card.add_theme_stylebox_override("panel", sc_st)
		left_col.add_child(score_card)

		var sc_v := VBoxContainer.new()
		sc_v.add_theme_constant_override("separation", 4)
		score_card.add_child(sc_v)

		var sc_top_row := HBoxContainer.new()
		sc_top_row.alignment = BoxContainer.ALIGNMENT_CENTER
		sc_top_row.add_theme_constant_override("separation", 10)
		sc_v.add_child(sc_top_row)

		var sc_tag := Label.new()
		sc_tag.text = "旅途最终评分"
		sc_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sc_tag.add_theme_font_override("font", title_font)
		sc_tag.add_theme_font_size_override("font_size", 18)
		sc_tag.add_theme_color_override("font_color", Color(0.56, 0.39, 0.16, 0.95))
		sc_top_row.add_child(sc_tag)

		var sc_num := Label.new()
		sc_num.text = "%.1f" % float(ed.get("final_score", 0.0))
		sc_num.add_theme_font_override("font", title_font)
		sc_num.add_theme_font_size_override("font_size", 42)
		sc_num.add_theme_color_override("font_color", Color(0.66, 0.38, 0.08, 1.0))
		sc_top_row.add_child(sc_num)

		var sc_den := Label.new()
		sc_den.text = "/ 100.0"
		sc_den.size_flags_vertical = Control.SIZE_SHRINK_END
		sc_den.add_theme_font_override("font", body_font)
		sc_den.add_theme_font_size_override("font_size", 18)
		sc_den.add_theme_color_override("font_color", Color(0.55, 0.44, 0.30, 0.90))
		sc_top_row.add_child(sc_den)

		var sc_break := Label.new()
		sc_break.text = "基础分 %.2f  ×  对象属性分 %.1f" % [
			float(ed.get("base_score", 0.0)),
			float(ed.get("partner_attr_score", 0.0)),
		]
		sc_break.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sc_break.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sc_break.add_theme_font_override("font", body_font)
		sc_break.add_theme_font_size_override("font_size", 15)
		sc_break.add_theme_color_override("font_color", Color(0.45, 0.36, 0.24, 0.95))
		sc_v.add_child(sc_break)

		# 旅伴六维属性雷达图卡（通关后完整揭晓旅伴真实六维）
		var comp_stats: Dictionary = {}
		if ed.get("companion_stats", null) is Dictionary and not (ed["companion_stats"] as Dictionary).is_empty():
			comp_stats = (ed["companion_stats"] as Dictionary).duplicate(true)
		elif session != null and session.companion != null:
			for sk in ContentLibrary.NPC_STATS:
				comp_stats[sk] = int(session.companion.stats.get(sk, 0))
			comp_stats["morality"] = int(session.companion.morality)

		if not comp_stats.is_empty():
			var radar_card := PanelContainer.new()
			radar_card.name = "CompanionRadarCard"
			var rc_st := StyleBoxFlat.new()
			rc_st.bg_color = Color(0.990, 0.974, 0.930, 0.98)
			rc_st.border_color = Color(0.76, 0.60, 0.34, 0.72)
			rc_st.set_border_width_all(1)
			rc_st.border_width_bottom = 2
			rc_st.set_corner_radius_all(14)
			rc_st.shadow_color = Color(0.14, 0.09, 0.03, 0.10)
			rc_st.shadow_size = 8
			rc_st.shadow_offset = Vector2(0, 3)
			rc_st.content_margin_left = 14
			rc_st.content_margin_right = 14
			rc_st.content_margin_top = 12
			rc_st.content_margin_bottom = 10
			radar_card.add_theme_stylebox_override("panel", rc_st)
			left_col.add_child(radar_card)

			var rc_v := VBoxContainer.new()
			rc_v.add_theme_constant_override("separation", 4)
			radar_card.add_child(rc_v)

			var comp_nm := String(ed.get("companion_name", session.companion.npc_name if (session != null and session.companion != null) else "旅伴")).strip_edges()
			var rc_title := Label.new()
			rc_title.text = "%s · 六维属性" % (comp_nm if comp_nm != "" else "旅伴")
			rc_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			rc_title.add_theme_font_override("font", title_font)
			rc_title.add_theme_font_size_override("font_size", 18)
			rc_title.add_theme_color_override("font_color", Color(0.46, 0.30, 0.12, 1.0))
			rc_v.add_child(rc_title)

			var radar: Control = _StatHexRadar.new()
			radar.name = "CompanionHexRadar"
			radar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			radar.custom_minimum_size = Vector2(360.0, 224.0)
			radar.set("label_font_size", 16)
			radar.call("set_stats", comp_stats)
			rc_v.add_child(radar)

		var left_notes := left_col

		var moral_ep: Dictionary = ed.get("moral_epilogue", {}) as Dictionary
		if not moral_ep.is_empty() and String(moral_ep.get("body", "")) != "":
			var m_panel := PanelContainer.new()
			var m_st := StyleBoxFlat.new()
			m_st.bg_color = Color(0.952, 0.932, 0.876, 0.92)
			m_st.border_color = Color(0.56, 0.64, 0.48, 0.72)
			m_st.border_width_left = 4
			m_st.border_width_right = 1
			m_st.border_width_top = 1
			m_st.border_width_bottom = 1
			m_st.set_corner_radius_all(10)
			m_st.content_margin_left = 16
			m_st.content_margin_right = 14
			m_st.content_margin_top = 12
			m_st.content_margin_bottom = 12
			m_panel.add_theme_stylebox_override("panel", m_st)
			var mv := VBoxContainer.new()
			mv.add_theme_constant_override("separation", 5)
			m_panel.add_child(mv)
			var mt := Label.new()
			mt.text = String(moral_ep.get("title", "口碑余韵"))
			mt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			mt.add_theme_font_override("font", title_font)
			mt.add_theme_font_size_override("font_size", 18)
			mt.add_theme_color_override("font_color", Color(0.32, 0.44, 0.28, 1.0))
			mv.add_child(mt)
			var mb := Label.new()
			mb.text = String(moral_ep.get("body", ""))
			mb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			mb.add_theme_font_override("font", body_font)
			mb.add_theme_font_size_override("font_size", 16)
			mb.add_theme_constant_override("line_spacing", 4)
			mb.add_theme_color_override("font_color", Color(0.24, 0.20, 0.15, 1.0))
			mv.add_child(mb)
			left_notes.add_child(m_panel)

		var arch: Dictionary = ed.get("archive", {}) as Dictionary
		var arch_paras: Array = arch.get("paragraphs", []) as Array
		if not arch_paras.is_empty():
			var a_panel := PanelContainer.new()
			var a_st := StyleBoxFlat.new()
			a_st.bg_color = Color(0.962, 0.938, 0.878, 0.94)
			a_st.border_color = Color(0.75, 0.59, 0.34, 0.68)
			a_st.border_width_left = 4
			a_st.border_width_right = 1
			a_st.border_width_top = 1
			a_st.border_width_bottom = 1
			a_st.set_corner_radius_all(10)
			a_st.content_margin_left = 16
			a_st.content_margin_right = 14
			a_st.content_margin_top = 12
			a_st.content_margin_bottom = 12
			a_panel.add_theme_stylebox_override("panel", a_st)
			var av := VBoxContainer.new()
			av.add_theme_constant_override("separation", 6)
			a_panel.add_child(av)
			var at := Label.new()
			at.text = String(arch.get("title", "同行档案"))
			at.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			at.add_theme_font_override("font", title_font)
			at.add_theme_font_size_override("font_size", 18)
			at.add_theme_color_override("font_color", Color(0.54, 0.34, 0.12, 1.0))
			av.add_child(at)
			for p in arch_paras:
				var pl := Label.new()
				pl.text = String(p)
				pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				pl.add_theme_font_override("font", body_font)
				pl.add_theme_font_size_override("font_size", 16)
				pl.add_theme_constant_override("line_spacing", 4)
				pl.add_theme_color_override("font_color", Color(0.24, 0.19, 0.14, 1.0))
				av.add_child(pl)
			left_notes.add_child(a_panel)
		elif moral_ep.is_empty():
			var memo_panel := PanelContainer.new()
			var memo_st := StyleBoxFlat.new()
			memo_st.bg_color = Color(0.958, 0.934, 0.875, 0.88)
			memo_st.border_color = Color(0.75, 0.62, 0.40, 0.54)
			memo_st.set_border_width_all(1)
			memo_st.set_corner_radius_all(12)
			memo_st.content_margin_left = 18
			memo_st.content_margin_right = 18
			memo_st.content_margin_top = 14
			memo_st.content_margin_bottom = 14
			memo_panel.add_theme_stylebox_override("panel", memo_st)
			var mv_m := VBoxContainer.new()
			mv_m.add_theme_constant_override("separation", 6)
			memo_panel.add_child(mv_m)
			var m_age := Label.new()
			m_age.text = "定格时光 · %d 岁" % int(ed.get("age", session.age))
			m_age.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			m_age.add_theme_font_override("font", title_font)
			m_age.add_theme_font_size_override("font_size", 18)
			m_age.add_theme_color_override("font_color", Color(0.50, 0.35, 0.16, 1.0))
			mv_m.add_child(m_age)
			var m_quote := Label.new()
			m_quote.text = "风过麦田，行囊渐轻，\n而并肩走过的四季，早已留在纸页之间。"
			m_quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			m_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			m_quote.add_theme_font_override("font", body_font)
			m_quote.add_theme_font_size_override("font_size", 16)
			m_quote.add_theme_constant_override("line_spacing", 5)
			m_quote.add_theme_color_override("font_color", Color(0.38, 0.30, 0.21, 0.92))
			mv_m.add_child(m_quote)
			left_notes.add_child(memo_panel)

		# --- 右栏：精装通关寄语信笺（视觉主角，全篇一屏舒展呈现） ---
		var ep_panel := PanelContainer.new()
		ep_panel.name = "VictoryEpilogueLetter"
		ep_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ep_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ep_panel.size_flags_stretch_ratio = 0.62
		var ep_st := StyleBoxFlat.new()
		ep_st.bg_color = Color(0.996, 0.984, 0.950, 0.99)
		ep_st.border_color = Color(0.79, 0.60, 0.29, 0.78)
		ep_st.border_width_left = 5
		ep_st.border_width_right = 1
		ep_st.border_width_top = 1
		ep_st.border_width_bottom = 2
		ep_st.set_corner_radius_all(14)
		ep_st.shadow_color = Color(0.14, 0.09, 0.03, 0.14)
		ep_st.shadow_size = 16
		ep_st.shadow_offset = Vector2(0, 5)
		ep_st.content_margin_left = 42
		ep_st.content_margin_right = 38
		ep_st.content_margin_top = 28
		ep_st.content_margin_bottom = 26
		ep_panel.add_theme_stylebox_override("panel", ep_st)
		spread.add_child(ep_panel)

		var ep_scroll := ScrollContainer.new()
		ep_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ep_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ep_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		ep_panel.add_child(ep_scroll)

		var ep_v := VBoxContainer.new()
		ep_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ep_v.add_theme_constant_override("separation", 15)
		ep_scroll.add_child(ep_v)

		var ep_paras: Array[String] = ContentLibrary.VICTORY_EPILOGUE_PARAS
		for i in range(ep_paras.size()):
			var is_first: bool = (i == 0)
			var is_last: bool = (i == ep_paras.size() - 1)
			if is_last:
				var tail_spacer := Control.new()
				tail_spacer.custom_minimum_size = Vector2(0, 4)
				ep_v.add_child(tail_spacer)
				ep_v.add_child(_WheatEmblemDivider.new(true))
			var el := Label.new()
			el.text = ep_paras[i]
			el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			el.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if is_first:
				el.add_theme_font_override("font", title_font)
				el.add_theme_font_size_override("font_size", 30)
				el.add_theme_color_override("font_color", Color(0.56, 0.31, 0.09, 1.0))
				ep_v.add_child(el)
				var head_rule := ColorRect.new()
				head_rule.custom_minimum_size = Vector2(0, 1)
				head_rule.color = Color(0.78, 0.60, 0.30, 0.42)
				ep_v.add_child(head_rule)
			elif is_last:
				el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				el.add_theme_font_override("font", title_font)
				el.add_theme_font_size_override("font_size", 28)
				el.add_theme_color_override("font_color", Color(0.58, 0.27, 0.07, 1.0))
				ep_v.add_child(el)
			else:
				el.add_theme_font_override("font", body_font)
				el.add_theme_font_size_override("font_size", 20)
				el.add_theme_constant_override("line_spacing", 7)
				el.add_theme_color_override("font_color", Color(0.20, 0.15, 0.10, 1.0))
				ep_v.add_child(el)
	else:
		# 非胜利结局：端庄居中纪念笺
		var center_box := VBoxContainer.new()
		center_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		center_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		center_box.alignment = BoxContainer.ALIGNMENT_CENTER
		center_box.add_theme_constant_override("separation", 16)
		body_box.add_child(center_box)

		var moral_ep: Dictionary = ed.get("moral_epilogue", {}) as Dictionary
		if not moral_ep.is_empty() and String(moral_ep.get("body", "")) != "":
			var m_panel := PanelContainer.new()
			m_panel.custom_minimum_size = Vector2(680, 0)
			m_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			m_panel.add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style(Color(0.96, 0.935, 0.878, 0.94), 12, 1))
			var mv := VBoxContainer.new()
			mv.add_theme_constant_override("separation", 8)
			m_panel.add_child(mv)
			var mt := Label.new()
			mt.text = String(moral_ep.get("title", "口碑余韵"))
			mt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			mt.add_theme_font_override("font", title_font)
			mt.add_theme_font_size_override("font_size", 22)
			mt.add_theme_color_override("font_color", Color(0.46, 0.32, 0.14, 1.0))
			mv.add_child(mt)
			var mb := Label.new()
			mb.text = String(moral_ep.get("body", ""))
			mb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			mb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			mb.add_theme_font_override("font", body_font)
			mb.add_theme_font_size_override("font_size", 19)
			mb.add_theme_constant_override("line_spacing", 6)
			mb.add_theme_color_override("font_color", Color(0.24, 0.19, 0.14, 1.0))
			mv.add_child(mb)
			center_box.add_child(m_panel)

		var end_meta := Label.new()
		end_meta.text = "终局年龄：%d 岁  ·  最终评分：0.0" % int(ed.get("age", session.age))
		end_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		end_meta.add_theme_font_override("font", title_font)
		end_meta.add_theme_font_size_override("font_size", 22)
		end_meta.add_theme_color_override("font_color", Color(0.45, 0.36, 0.26, 0.92))
		center_box.add_child(end_meta)

	var btn_new := _make_ending_btn("开启新的人生旅途", 240, true)
	btn_new.pressed.connect(func(): restart_clicked.emit())
	footer_box.add_child(btn_new)

	var btn_menu := _make_ending_btn("返回主菜单", 180, false)
	btn_menu.pressed.connect(func(): return_to_menu_clicked.emit())
	footer_box.add_child(btn_menu)
