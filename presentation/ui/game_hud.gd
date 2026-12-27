class_name GameHud
extends CanvasLayer
## V1.2 主界面 HUD 编排器（连接顶栏、实体物理背包、旅伴面板、日志栏与弹窗路由器）

signal pause_toggled()
signal speed_toggled()
signal speed_tier_selected(tier: int)
signal save_clicked()
signal load_clicked()
signal restart_clicked()
signal return_to_menu_clicked()
signal camera_recenter_requested()
signal settings_clicked()

signal use_instance_requested(uid: int)
signal equip_instance_requested(uid: int)
signal unequip_slot_requested(slot: String)
signal sell_instance_requested(uid: int)
signal dismantle_instance_requested(uid: int)
signal dismantle_equipped_requested(slot: String)
signal craft_requested(recipe_id: String)
signal rescue_requested(uid: int)

signal childhood_picked(idx: int)
signal station_rest_clicked()
signal station_hangout_clicked(hangout_id: String)
signal station_buy_clicked(item_id: String)
signal station_invite_clicked()
signal station_decline_clicked()
signal station_leave_clicked()
signal warehouse_deposit_requested(bag_uid: int)
signal warehouse_withdraw_requested(wh_uid: int)
signal warehouse_upgrade_requested()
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
signal companion_dot_clicked()

var session: JourneySession
var top_bar: HudTopBar
var backpack_panel: BackpackPanel
var warehouse_panel: WarehousePanel
var companion_panel: CompanionPanel
var companion_bubble: CompanionBubbleMenu
var encounter_bubble: WorldEncounterBubble
var dialogue_director: WorldDialogueDirector
var modal_router: ModalRouter
var log_panel: PanelContainer
var log_label: RichTextLabel
var speed_rail: PanelContainer
var _gear_shifter: Control
var _npc_dot_bubble: Control
var _speed_btns: Dictionary = {}
var root: Control
var hover_label: Label
var danger_vignette: DangerVignetteOverlay
var _item_hover_text: String = ""
var _char_hover_text: String = ""


func setup(p_session: JourneySession) -> void:
	session = p_session

	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 1. 世界贴身偶遇气泡 + 旅伴贴身气泡 + 阻断类弹窗路由器
	encounter_bubble = WorldEncounterBubble.new()
	encounter_bubble.name = "WorldEncounterBubble"
	encounter_bubble.build()
	root.add_child(encounter_bubble)

	companion_bubble = CompanionBubbleMenu.new()
	companion_bubble.name = "CompanionBubbleMenu"
	companion_bubble.build()
	root.add_child(companion_bubble)

	_npc_dot_bubble = NpcInteractDotBubble.new()
	_npc_dot_bubble.name = "NpcInteractDotBubble"
	_npc_dot_bubble.visible = false
	_npc_dot_bubble.connect("clicked", func(): companion_dot_clicked.emit())
	root.add_child(_npc_dot_bubble)

	dialogue_director = WorldDialogueDirector.new()
	dialogue_director.build()
	root.add_child(dialogue_director)

	modal_router = ModalRouter.new()
	modal_router.name = "ModalRouter"
	modal_router.build()
	root.add_child(modal_router)

	# 2. 分离式半透明状态卡片层（左上固定属性小卡 + 右上设置胶囊 + 底部居中实时属性）
	top_bar = HudTopBar.new()
	top_bar.name = "HudTopBar"
	top_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	top_bar.build()
	root.add_child(top_bar)

	# 2.5 最右侧竖长条三档速度控制（上快 / 中正常 / 下慢）
	_build_speed_rail(root)

	# 3. 右下角精简半透明物理背包面板（紧贴行囊高度，不遮挡右上 3D 风景）
	backpack_panel = BackpackPanel.new()
	backpack_panel.name = "BackpackPanel"
	backpack_panel.anchor_left = 1.0
	backpack_panel.anchor_right = 1.0
	backpack_panel.anchor_top = 1.0
	backpack_panel.anchor_bottom = 1.0
	backpack_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	backpack_panel.offset_left = -436
	backpack_panel.offset_right = -12
	backpack_panel.offset_top = -10
	backpack_panel.offset_bottom = -10
	backpack_panel.build()
	root.add_child(backpack_panel)

	warehouse_panel = WarehousePanel.new()
	warehouse_panel.name = "WarehousePanel"
	warehouse_panel.anchor_left = 1.0
	warehouse_panel.anchor_right = 1.0
	warehouse_panel.anchor_top = 1.0
	warehouse_panel.anchor_bottom = 1.0
	warehouse_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	warehouse_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	warehouse_panel.offset_left = -796
	warehouse_panel.offset_right = -444
	warehouse_panel.offset_top = -10
	warehouse_panel.offset_bottom = -10
	warehouse_panel.build()
	warehouse_panel.upgrade_requested.connect(func(): warehouse_upgrade_requested.emit())
	warehouse_panel.close_requested.connect(close_warehouse_panel)
	root.add_child(warehouse_panel)

	# 4. 左下角半透明旅途日志（加宽并翻倍高度以展示更多旅途信息）
	var left_col := VBoxContainer.new()
	left_col.anchor_left = 0.0
	left_col.anchor_right = 0.0
	left_col.anchor_top = 1.0
	left_col.anchor_bottom = 1.0
	left_col.offset_left = 12
	left_col.offset_right = 428
	left_col.offset_top = -268
	left_col.offset_bottom = -10
	left_col.add_theme_constant_override("separation", 4)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(left_col)

	log_panel = PanelContainer.new()
	log_panel.name = "LogPanel"
	log_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	log_panel.custom_minimum_size = Vector2(412, 256)
	log_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_panel.add_theme_stylebox_override("panel", UiThemeHelper.make_glass_panel_style(0.60, 12))
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = false
	log_label.scroll_following = true
	log_label.mouse_filter = Control.MOUSE_FILTER_STOP
	log_label.add_theme_font_size_override("normal_font_size", UiThemeHelper.scaled_font_size(14))
	log_label.add_theme_color_override("default_color", UiThemeHelper.INK_DARK)
	log_panel.add_child(log_label)
	left_col.add_child(log_panel)

	# 仅保留隐藏引用兼容旧冒烟测试，不在屏幕上占用任何布局空间
	companion_panel = CompanionPanel.new()
	companion_panel.name = "CompanionPanel"
	companion_panel.build()
	companion_panel.visible = false
	companion_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(companion_panel)

	# 5. 底部居中悬停提示（位于底部实时属性卡片上方，避免遮挡）
	hover_label = UiThemeHelper.style_label(Label.new(), 14, Color(0.98, 0.96, 0.90))
	hover_label.add_theme_color_override("font_shadow_color", Color(0.08, 0.06, 0.04, 0.78))
	hover_label.add_theme_constant_override("shadow_offset_x", 1)
	hover_label.add_theme_constant_override("shadow_offset_y", 2)
	hover_label.anchor_left = 0.28
	hover_label.anchor_right = 0.72
	hover_label.anchor_top = 1.0
	hover_label.anchor_bottom = 1.0
	hover_label.offset_top = -126
	hover_label.offset_bottom = -94
	hover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hover_label.text = ""
	root.add_child(hover_label)

	# 6. 低生存属性四周边缘泛红呼吸警示层（纯视觉不拦截输入，层级低于菜单与闭眼过场）
	danger_vignette = DangerVignetteOverlay.new()
	root.add_child(danger_vignette)

	# 7. 顶层确保阻断类弹窗（childhood / ending）显示在最前
	_wire_signals()
	refresh_all()


func _build_speed_rail(parent: Control) -> void:
	speed_rail = PanelContainer.new()
	speed_rail.name = "RightSpeedRail"
	speed_rail.mouse_filter = Control.MOUSE_FILTER_STOP
	speed_rail.anchor_left = 1.0
	speed_rail.anchor_right = 1.0
	speed_rail.anchor_top = 0.20
	speed_rail.anchor_bottom = 0.20
	speed_rail.offset_left = -84
	speed_rail.offset_right = -10
	speed_rail.offset_top = 0
	speed_rail.offset_bottom = 228
	var rail_st := UiThemeHelper.make_glass_panel_style(0.66, 20)
	rail_st.content_margin_left = 6
	rail_st.content_margin_right = 6
	rail_st.content_margin_top = 8
	rail_st.content_margin_bottom = 8
	speed_rail.add_theme_stylebox_override("panel", rail_st)
	parent.add_child(speed_rail)

	var shifter := CarGearShifter.new()
	shifter.name = "CarGearShifter"
	shifter.custom_minimum_size = Vector2(62, 212)
	shifter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shifter.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shifter.tooltip_text = "拖动、点击或滚轮换挡：快走 / 正常 / 慢走 / 驻足（不耗体力，仍耗食水）"
	shifter.gear_changed.connect(func(tid: int): speed_tier_selected.emit(tid))
	speed_rail.add_child(shifter)
	_gear_shifter = shifter


func _refresh_speed_rail() -> void:
	if session == null or _gear_shifter == null:
		return
	_gear_shifter.call("set_tier", session.walk_speed_tier)


func _wire_signals() -> void:
	top_bar.pause_toggled.connect(func(): pause_toggled.emit())
	top_bar.speed_toggled.connect(func(): speed_toggled.emit())
	top_bar.save_clicked.connect(func(): save_clicked.emit())
	top_bar.load_clicked.connect(func(): load_clicked.emit())
	top_bar.restart_clicked.connect(func(): restart_clicked.emit())
	top_bar.camera_recenter_requested.connect(func(): camera_recenter_requested.emit())
	top_bar.settings_clicked.connect(func(): settings_clicked.emit())

	backpack_panel.use_instance_requested.connect(func(uid: int): use_instance_requested.emit(uid))
	backpack_panel.equip_instance_requested.connect(func(uid: int): equip_instance_requested.emit(uid))
	backpack_panel.unequip_slot_requested.connect(func(slot: String): unequip_slot_requested.emit(slot))
	backpack_panel.sell_instance_requested.connect(func(uid: int): sell_instance_requested.emit(uid))
	backpack_panel.dismantle_instance_requested.connect(func(uid: int): dismantle_instance_requested.emit(uid))
	backpack_panel.dismantle_equipped_requested.connect(func(slot: String): dismantle_equipped_requested.emit(slot))
	backpack_panel.craft_requested.connect(func(rid: String): craft_requested.emit(rid))
	backpack_panel.rescue_requested.connect(func(uid: int): rescue_requested.emit(uid))

	companion_panel.open_chat_requested.connect(func(): modal_router.open_sub_modal("chat", session))
	companion_panel.open_gift_requested.connect(func(): modal_router.open_sub_modal("gift", session))
	companion_panel.open_action_requested.connect(func(): modal_router.open_sub_modal("action", session))
	companion_panel.open_take_item_requested.connect(func(): modal_router.open_sub_modal("take_item", session))
	companion_panel.open_farewell_confirm_requested.connect(func(): modal_router.open_sub_modal("confirm_farewell", session))
	companion_panel.open_confess_confirm_requested.connect(func(): modal_router.open_sub_modal("confirm_confess", session))

	companion_bubble.chat_picked.connect(func(t: int, o: int): chat_picked.emit(t, o))
	companion_bubble.start_chat_requested.connect(func(tidx: int):
		if dialogue_director != null and session != null:
			dialogue_director.start_companion_chat(session, tidx)
			dialogue_director.move_to_front()
	)
	companion_bubble.gift_picked.connect(func(uid: int): gift_picked.emit(uid))
	companion_bubble.take_item_picked.connect(func(uid: int): take_item_picked.emit(uid))
	companion_bubble.action_picked.connect(func(aid: String): action_picked.emit(aid))
	companion_bubble.farewell_confirmed.connect(func(): farewell_confirmed.emit())
	companion_bubble.confess_confirmed.connect(func(): confess_confirmed.emit())

	dialogue_director.chat_option_committed.connect(func(t: int, o: int): chat_picked.emit(t, o))

	encounter_bubble.life_event_option_picked.connect(func(idx: int): life_event_option_picked.emit(idx))
	encounter_bubble.life_event_claim_reward.connect(func(idx: int, dc: bool): life_event_claim_reward.emit(idx, dc))
	encounter_bubble.life_event_discard_reward.connect(func(idx: int): life_event_discard_reward.emit(idx))
	encounter_bubble.life_event_closed.connect(func(): life_event_closed.emit())
	encounter_bubble.companion_reaction_spoken.connect(func(sn: String, txt: String):
		if dialogue_director != null:
			dialogue_director.show_companion_reaction(sn, txt)
			dialogue_director.move_to_front()
	)
	encounter_bubble.station_rest_clicked.connect(func(): station_rest_clicked.emit())
	encounter_bubble.station_hangout_clicked.connect(func(hid: String): station_hangout_clicked.emit(hid))
	encounter_bubble.station_buy_clicked.connect(func(iid: String): station_buy_clicked.emit(iid))
	encounter_bubble.station_invite_clicked.connect(func(): station_invite_clicked.emit())
	encounter_bubble.station_decline_clicked.connect(func(): station_decline_clicked.emit())
	encounter_bubble.station_leave_clicked.connect(func(): station_leave_clicked.emit())
	encounter_bubble.craft_requested.connect(func(rid: String): craft_requested.emit(rid))
	encounter_bubble.sell_instance_requested.connect(func(uid: int): sell_instance_requested.emit(uid))
	encounter_bubble.warehouse_deposit_requested.connect(func(buid: int): warehouse_deposit_requested.emit(buid))
	encounter_bubble.warehouse_withdraw_requested.connect(func(wuid: int): warehouse_withdraw_requested.emit(wuid))
	encounter_bubble.warehouse_upgrade_requested.connect(func(): warehouse_upgrade_requested.emit())
	encounter_bubble.warehouse_toggle_requested.connect(toggle_warehouse_panel)

	modal_router.childhood_picked.connect(func(idx: int): childhood_picked.emit(idx))
	modal_router.station_rest_clicked.connect(func(): station_rest_clicked.emit())
	modal_router.station_hangout_clicked.connect(func(hid: String): station_hangout_clicked.emit(hid))
	modal_router.station_buy_clicked.connect(func(iid: String): station_buy_clicked.emit(iid))
	modal_router.station_invite_clicked.connect(func(): station_invite_clicked.emit())
	modal_router.station_decline_clicked.connect(func(): station_decline_clicked.emit())
	modal_router.station_leave_clicked.connect(func(): station_leave_clicked.emit())
	modal_router.chat_picked.connect(func(t: int, o: int): chat_picked.emit(t, o))
	modal_router.gift_picked.connect(func(uid: int): gift_picked.emit(uid))
	modal_router.action_picked.connect(func(aid: String): action_picked.emit(aid))
	modal_router.take_item_picked.connect(func(uid: int): take_item_picked.emit(uid))
	modal_router.farewell_confirmed.connect(func(): farewell_confirmed.emit())
	modal_router.confess_confirmed.connect(func(): confess_confirmed.emit())
	modal_router.life_event_option_picked.connect(func(idx: int): life_event_option_picked.emit(idx))
	modal_router.life_event_claim_reward.connect(func(idx: int, dc: bool): life_event_claim_reward.emit(idx, dc))
	modal_router.life_event_discard_reward.connect(func(idx: int): life_event_discard_reward.emit(idx))
	modal_router.life_event_closed.connect(func(): life_event_closed.emit())
	modal_router.year_end_skip_clicked.connect(func(): year_end_skip_clicked.emit())
	modal_router.companion_retain_decided.connect(func(tr: bool): companion_retain_decided.emit(tr))
	modal_router.rescuer_invite_decided.connect(func(acc: bool): rescuer_invite_decided.emit(acc))
	modal_router.restart_clicked.connect(func(): restart_clicked.emit())
	modal_router.return_to_menu_clicked.connect(func(): return_to_menu_clicked.emit())

	session.state_changed.connect(refresh_all)
	session.companion_interaction_performed.connect(_on_companion_interaction_spoken)
	session.auto_companion_chat_requested.connect(func(tidx: int):
		if dialogue_director != null and session != null and session.companion != null:
			companion_bubble.close_menu()
			dialogue_director.start_companion_chat(session, tidx)
			dialogue_director.move_to_front()
	)
	session.character_speech_requested.connect(func(speaker: String, speaker_name: String, text: String, target_anchor: String):
		if dialogue_director != null:
			dialogue_director.show_world_speech(speaker, speaker_name, text, target_anchor)
			dialogue_director.move_to_front()
	)
	session.npc_behavior_offer_requested.connect(_on_npc_behavior_offer_requested)
	session.session_reset.connect(_close_npc_offer_card)
	session.modal_requested.connect(_on_modal_requested)
	session.modal_closed.connect(func():
		modal_router.close_all()
		encounter_bubble.close_all()
	)


var _npc_offer_card: PanelContainer = null


func _close_npc_offer_card() -> void:
	if _npc_offer_card != null and is_instance_valid(_npc_offer_card):
		_npc_offer_card.queue_free()
	_npc_offer_card = null


func _on_npc_behavior_offer_requested(kind: String, payload: Dictionary) -> void:
	_close_npc_offer_card()
	if session == null or session.companion == null or kind != "gift_offer":
		return
	var card: PanelContainer = PanelContainer.new()
	card.name = "NpcGiftOfferCard"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.custom_minimum_size = Vector2(360.0, 0.0)
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.0
	card.anchor_bottom = 0.0
	card.offset_left = -180.0
	card.offset_right = 180.0
	card.offset_top = 86.0
	card.offset_bottom = 200.0
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.97, 0.94, 0.87, 0.95)
	sb.border_color = Color(0.76, 0.59, 0.31, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", sb)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var title_lbl: Label = Label.new()
	var npc_nm: String = String(payload.get("npc_name", session.companion.npc_name))
	title_lbl.text = "%s · 主动赠物" % npc_nm
	title_lbl.add_theme_font_size_override("font_size", 15)
	title_lbl.add_theme_color_override("font_color", Color(0.38, 0.25, 0.12))
	vb.add_child(title_lbl)

	var body_lbl: Label = Label.new()
	body_lbl.text = String(payload.get("line", ""))
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.add_theme_font_size_override("font_size", 13)
	body_lbl.add_theme_color_override("font_color", Color(0.24, 0.19, 0.14))
	vb.add_child(body_lbl)

	var err_lbl: Label = Label.new()
	err_lbl.visible = false
	err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	err_lbl.add_theme_font_size_override("font_size", 12)
	err_lbl.add_theme_color_override("font_color", Color(0.68, 0.22, 0.16))
	vb.add_child(err_lbl)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 8)
	vb.add_child(hb)

	var btn_no: Button = UiThemeHelper.make_button("暂不", 76, false)
	btn_no.pressed.connect(func():
		if session != null:
			session.resolve_npc_gift_offer(false)
		_close_npc_offer_card()
	)
	hb.add_child(btn_no)

	var btn_yes: Button = UiThemeHelper.make_button("接受（耗1年名额）", 148, true)
	btn_yes.pressed.connect(func():
		if session == null:
			_close_npc_offer_card()
			return
		var res: Dictionary = session.resolve_npc_gift_offer(true)
		if not bool(res.get("ok", false)):
			err_lbl.text = String(res.get("reason", "暂时无法接受这份赠物，可腾出行囊后重试或选择「暂不」。"))
			err_lbl.visible = true
			return
		refresh_all()
		_close_npc_offer_card()
	)
	hb.add_child(btn_yes)

	add_child(card)
	card.move_to_front()
	_npc_offer_card = card


func _on_companion_interaction_spoken(kind: String, payload: Dictionary) -> void:
	if dialogue_director == null or session == null:
		return
	if kind == "chat":
		dialogue_director.on_chat_result_received(dialogue_director.get_last_chosen_label(), payload, session)
		dialogue_director.move_to_front()
		return
	if kind in ["gift", "take_item", "hold_hands", "release_hands", "hug", "pat_head", "sit_back", "farewell"]:
		var narr := String(payload.get("narrative", "")).strip_edges()
		var clue := String(payload.get("unlocked_clue", "")).strip_edges()
		if narr != "":
			var comp_nm := session.companion.npc_name if session.companion != null else "旅伴"
			dialogue_director.show_companion_reaction(comp_nm, narr, clue)
			dialogue_director.move_to_front()


func _on_modal_requested(kind: String, payload: Dictionary) -> void:
	# 童年与终局保留居中模态；路途遇人事件与站点全部改为贴近 3D NPC 的轻盈气泡与不遮景侧栏！
	if kind in ["life_event", "campfire", "town", "road_candidate"]:
		modal_router.close_all()
		companion_bubble.close_menu()
		encounter_bubble.show_mode(kind, session)
		top_bar.move_to_front()
		backpack_panel.move_to_front()
		encounter_bubble.move_to_front()
		return
	encounter_bubble.close_all()
	if kind in ["childhood", "intro", "town_event", "ending", "companion_retain", "rescue_invite"]:
		companion_bubble.close_menu()
		modal_router.move_to_front()
	else:
		top_bar.move_to_front()
		backpack_panel.move_to_front()
	modal_router.show_modal(kind, payload, session)


func toggle_companion_bubble() -> void:
	if companion_bubble == null or session == null or session.companion == null:
		return
	companion_bubble.toggle(session)
	if companion_bubble.is_open():
		companion_bubble.move_to_front()


func close_companion_bubble() -> void:
	if companion_bubble != null:
		companion_bubble.close_menu()


func is_companion_bubble_open() -> bool:
	return companion_bubble != null and companion_bubble.is_open()


func is_dialogue_choice_open() -> bool:
	return dialogue_director != null and dialogue_director.is_interactive_choice_open()


func cancel_dialogue_choice() -> void:
	if dialogue_director != null:
		dialogue_director.cancel_interactive_chat()


func close_dialogue_bubbles() -> void:
	if dialogue_director != null:
		dialogue_director.close_all()


func focus_encounter_bubble() -> void:
	if encounter_bubble != null and encounter_bubble.visible:
		encounter_bubble.focus_or_expand()


func is_life_event_expanded() -> bool:
	return encounter_bubble != null and encounter_bubble.is_life_event_focused()


func collapse_life_event_bubble() -> void:
	if encounter_bubble != null:
		encounter_bubble.collapse_life_event()


func is_focus_slowmo_active() -> bool:
	## 点到/展开路途主动事件，或选中旅伴准备操作 / 逐框对话选择期间，返回 true 以触发全局 0.1× 缓速
	if companion_bubble != null and companion_bubble.is_open():
		return true
	if dialogue_director != null and dialogue_director.is_interactive_choice_open():
		return true
	if encounter_bubble != null and encounter_bubble.is_life_event_focused():
		return true
	if modal_router != null and modal_router.visible and modal_router.active_sub_modal in ["chat", "gift", "action", "take_item", "confirm_confess", "confirm_farewell"]:
		return true
	return false


func set_life_event_result(res: Dictionary) -> void:
	if modal_router != null:
		modal_router.set_life_event_result(res, session)
	if encounter_bubble != null:
		encounter_bubble.set_life_event_result(res, session)


func update_world_anchors(comp_anchor: Dictionary, enc_anchor: Dictionary, player_anchor: Dictionary = {}) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var vp_sz := vp.get_visible_rect().size
	var bag_rect := backpack_panel.get_global_rect() if (backpack_panel != null and backpack_panel.visible) else Rect2(vp_sz.x, vp_sz.y, 0.0, 0.0)
	var bag_left := bag_rect.position.x if bag_rect.size.x > 0.0 else vp_sz.x
	var bag_top := bag_rect.position.y if bag_rect.size.y > 0.0 else vp_sz.y
	if companion_bubble != null and companion_bubble.is_open():
		if bool(comp_anchor.get("visible", false)):
			companion_bubble.update_anchor(comp_anchor["pos"] as Vector2, vp_sz, bag_left)
	if _npc_dot_bubble != null:
		var can_show_dot := (
			session != null
			and session.companion != null
			and session.phase != JourneySession.Phase.ENDED
			and not session.companion_action_used_this_year
			and bool(comp_anchor.get("visible", false))
			and (companion_bubble == null or not companion_bubble.is_open())
			and not is_blocking_modal_open()
			and (dialogue_director == null or not dialogue_director.is_interactive_choice_open())
		)
		_npc_dot_bubble.call("sync_anchor", can_show_dot, comp_anchor.get("pos", Vector2.ZERO) as Vector2, vp_sz)
	if encounter_bubble != null and encounter_bubble.visible:
		encounter_bubble.update_anchor(enc_anchor, vp_sz, bag_left, player_anchor, bag_top)
	if dialogue_director != null:
		dialogue_director.update_anchors(player_anchor, comp_anchor, vp_sz, bag_left, bag_top, enc_anchor)


func get_bag_global_rect() -> Rect2:
	if backpack_panel == null:
		return Rect2()
	var panel_rect := backpack_panel.get_global_rect()
	var canvas_rect := backpack_panel.get_plane_canvas_global_rect()
	if panel_rect.has_area() and canvas_rect.has_area():
		return panel_rect.merge(canvas_rect)
	return panel_rect if panel_rect.has_area() else canvas_rect


func is_mouse_over_ui(screen_pos: Vector2) -> bool:
	## UI 滚动/交互区域与 3D 世界镜头操作严格分流：指针落在任一可见 HUD、气泡或弹窗面板内即禁止透传世界镜头
	if modal_router != null and modal_router.is_point_in_modal(screen_pos):
		return true
	if dialogue_director != null and dialogue_director.is_point_inside(screen_pos):
		return true
	if companion_bubble != null and companion_bubble.is_open() and companion_bubble.get_global_rect().has_point(screen_pos):
		return true
	if _npc_dot_bubble != null and _npc_dot_bubble.visible and _npc_dot_bubble.get_global_rect().has_point(screen_pos):
		return true
	if _npc_offer_card != null and is_instance_valid(_npc_offer_card) and _npc_offer_card.visible and _npc_offer_card.get_global_rect().has_point(screen_pos):
		return true
	if encounter_bubble != null and encounter_bubble.is_point_inside(screen_pos):
		return true
	var blocking_panels: Array[Control] = []
	if top_bar != null:
		blocking_panels.append_array(top_bar.get_blocking_panels())
	for p in [speed_rail, backpack_panel, warehouse_panel, companion_panel, log_panel]:
		if p != null:
			blocking_panels.append(p)
	for panel in blocking_panels:
		if panel != null and panel.visible and panel.get_global_rect().has_point(screen_pos):
			return true
	var vp := get_viewport()
	if vp != null:
		var hovered := vp.gui_get_hovered_control()
		if hovered != null and hovered.visible and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			return true
	return false


func is_blocking_modal_open() -> bool:
	return modal_router != null and modal_router.is_blocking_modal()


func is_warehouse_open() -> bool:
	return warehouse_panel != null and warehouse_panel.visible


func toggle_warehouse_panel() -> void:
	if warehouse_panel == null or session == null:
		return
	if session.phase != JourneySession.Phase.STATION or session.station_type != "town":
		warehouse_panel.visible = false
		return
	warehouse_panel.visible = not warehouse_panel.visible
	if warehouse_panel.visible:
		warehouse_panel.refresh(session, true)
		warehouse_panel.move_to_front()
		if backpack_panel != null:
			backpack_panel.move_to_front()
	if encounter_bubble != null:
		encounter_bubble.set_warehouse_open_state(warehouse_panel.visible)


func close_warehouse_panel() -> void:
	if warehouse_panel != null:
		warehouse_panel.visible = false
	if encounter_bubble != null:
		encounter_bubble.set_warehouse_open_state(false)


func set_bag_drag_preview(preview: Dictionary, at := Vector2.ZERO) -> void:
	if backpack_panel != null:
		backpack_panel.set_item_drag_preview(preview, at)


func show_save_hint(text: String) -> void:
	if top_bar != null:
		top_bar.show_save_hint(text)


func set_hover_item_name(item_name: String) -> void:
	_item_hover_text = "" if item_name == "" else ("路边发现：%s（左键点击/拖入右侧背包，Shift+左键可直接食用）" % item_name)
	_sync_hover_label()


func set_hover_hint_text(hint_text: String) -> void:
	_char_hover_text = hint_text
	_sync_hover_label()


func _sync_hover_label() -> void:
	if hover_label == null:
		return
	hover_label.text = _item_hover_text if _item_hover_text != "" else _char_hover_text


func is_hovering_npc_dot_bubble() -> bool:
	return _npc_dot_bubble != null and _npc_dot_bubble.visible and bool(_npc_dot_bubble.get("is_hovered"))


func get_world_cursor_hint() -> String:
	if _item_hover_text != "":
		return "grab"
	if is_hovering_npc_dot_bubble() or _char_hover_text.begins_with("点击与"):
		return "talk"
	return ""


var _last_log_sig: int = -1


func refresh_all() -> void:
	if session == null:
		return
	top_bar.refresh(session)
	_refresh_speed_rail()
	if danger_vignette != null:
		danger_vignette.sync_from_session(session)
	backpack_panel.refresh(session)
	if warehouse_panel != null:
		var in_town: bool = (session.phase == JourneySession.Phase.STATION and session.station_type == "town")
		if not in_town and warehouse_panel.visible:
			close_warehouse_panel()
		elif warehouse_panel.visible:
			warehouse_panel.refresh(session)
	companion_panel.refresh(session)
	if companion_bubble != null:
		companion_bubble.refresh(session)
	if encounter_bubble != null:
		encounter_bubble.refresh(session)
	modal_router.refresh(session)
	if log_label != null:
		var lcnt := session.logs.size()
		var last_line := session.logs[lcnt - 1] if lcnt > 0 else ""
		var lsig := hash([lcnt, last_line])
		if lsig != _last_log_sig:
			_last_log_sig = lsig
			var tail_start := maxi(0, lcnt - 8)
			var lines: PackedStringArray = PackedStringArray()
			for i in range(tail_start, lcnt):
				lines.append(session.logs[i])
			log_label.text = "\n".join(lines)


class NpcInteractDotBubble extends Control:
	signal clicked()

	var is_hovered: bool = false
	var _anim_t: float = 0.0
	var _base_pos: Vector2 = Vector2.ZERO

	func _init() -> void:
		custom_minimum_size = Vector2(54, 42)
		size = Vector2(54, 42)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func():
			is_hovered = true
			queue_redraw()
		)
		mouse_exited.connect(func():
			is_hovered = false
			queue_redraw()
		)

	func sync_anchor(show_bubble: bool, screen_pos: Vector2, vp_sz: Vector2) -> void:
		visible = show_bubble
		if not show_bubble:
			is_hovered = false
			return
		var x := clampf(screen_pos.x - size.x * 0.5, 16.0, vp_sz.x - size.x - 16.0)
		var y := clampf(screen_pos.y - size.y - 10.0, 68.0, vp_sz.y - size.y - 84.0)
		_base_pos = Vector2(x, y)
		position = Vector2(_base_pos.x, _base_pos.y + sin(_anim_t * 2.5) * 2.4)

	func _process(delta: float) -> void:
		if not visible:
			return
		_anim_t += delta
		position = Vector2(_base_pos.x, _base_pos.y + sin(_anim_t * 2.5) * 2.4)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			clicked.emit()

	func _draw() -> void:
		var body_rect := Rect2(2.0, 2.0, size.x - 4.0, 30.0)
		var r := 14.0
		# 柔和投影
		var sh_sb := StyleBoxFlat.new()
		sh_sb.bg_color = Color(0.14, 0.10, 0.06, 0.18 if not is_hovered else 0.24)
		sh_sb.set_corner_radius_all(int(r))
		draw_style_box(sh_sb, Rect2(body_rect.position + Vector2(0.0, 2.5), body_rect.size))
		# 气泡主体
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.992, 0.978, 0.945, 0.96) if is_hovered else Color(0.978, 0.960, 0.922, 0.90)
		sb.border_color = Color(0.84, 0.63, 0.28, 0.95) if is_hovered else Color(0.75, 0.62, 0.42, 0.78)
		sb.set_border_width_all(2 if is_hovered else 1)
		sb.set_corner_radius_all(int(r))
		draw_style_box(sb, body_rect)
		# 底部尖尾
		var cx := size.x * 0.5
		var ty := body_rect.end.y - 1.5
		var tail := PackedVector2Array([
			Vector2(cx - 5.5, ty),
			Vector2(cx + 5.5, ty),
			Vector2(cx, ty + 7.5),
		])
		draw_colored_polygon(tail, sb.bg_color)
		draw_line(tail[0], tail[2], sb.border_color, 1.4, true)
		draw_line(tail[1], tail[2], sb.border_color, 1.4, true)
		# 三个律动圆点
		var dot_col := Color(0.68, 0.44, 0.16, 0.96) if is_hovered else Color(0.42, 0.30, 0.18, 0.88)
		for i in range(3):
			var phase := _anim_t * 3.6 - float(i) * 0.72
			var bounce := maxf(0.0, sin(phase)) * 2.6
			var dot_pos := Vector2(cx + (float(i) - 1.0) * 11.0, body_rect.get_center().y + 0.5 - bounce)
			draw_circle(dot_pos, 3.0 if is_hovered else 2.7, dot_col)


class CarGearShifter extends Control:
	signal gear_changed(tier_id: int)

	# 从上到下：快(2) -> 常(1) -> 慢(0) -> 驻(3)
	const GEAR_IDS := [2, 1, 0, 3]
	const GEAR_LABELS := ["快", "常", "慢", "驻"]

	var _slot_idx: int = 1
	var _knob_slot_f: float = 1.0
	var _dragging: bool = false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		set_process(true)

	func set_tier(tier_id: int) -> void:
		var found := GEAR_IDS.find(tier_id)
		if found >= 0:
			_slot_idx = found
			queue_redraw()

	func _process(delta: float) -> void:
		var target := float(_slot_idx)
		if absf(_knob_slot_f - target) > 0.002:
			_knob_slot_f = lerpf(_knob_slot_f, target, clampf(delta * 16.0, 0.0, 1.0))
			queue_redraw()

	func _slot_y(idx: float) -> float:
		var top_y := 24.0
		var bot_y := maxf(top_y + 60.0, size.y - 24.0)
		return lerpf(top_y, bot_y, idx / 3.0)

	func _pick_slot_from_y(local_y: float) -> int:
		var top_y := 24.0
		var bot_y := maxf(top_y + 60.0, size.y - 24.0)
		var t := clampf((local_y - top_y) / maxf(1.0, bot_y - top_y), 0.0, 1.0)
		return clampi(int(round(t * 3.0)), 0, 3)

	func _commit_slot(new_idx: int) -> void:
		new_idx = clampi(new_idx, 0, 3)
		if new_idx != _slot_idx:
			_slot_idx = new_idx
			gear_changed.emit(int(GEAR_IDS[_slot_idx]))
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_dragging = true
					_commit_slot(_pick_slot_from_y(mb.position.y))
					accept_event()
				else:
					_dragging = false
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_commit_slot(_slot_idx - 1)
				accept_event()
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_commit_slot(_slot_idx + 1)
				accept_event()
		elif event is InputEventMouseMotion and _dragging:
			var mm := event as InputEventMouseMotion
			_commit_slot(_pick_slot_from_y(mm.position.y))
			accept_event()

	func _draw() -> void:
		if size.x < 20.0 or size.y < 80.0:
			return
		var track_x := size.x * 0.68
		var label_x := size.x * 0.24
		var top_y := _slot_y(0.0)
		var bot_y := _slot_y(3.0)

		# 1. 凹陷金属感换挡滑槽与四档横向卡口（汽车换挡门栅）
		var groove_sb := StyleBoxFlat.new()
		groove_sb.bg_color = Color(0.24, 0.18, 0.12, 0.42)
		groove_sb.border_color = Color(0.54, 0.42, 0.26, 0.55)
		groove_sb.set_border_width_all(1)
		groove_sb.set_corner_radius_all(5)
		draw_style_box(groove_sb, Rect2(track_x - 5.0, top_y - 10.0, 10.0, (bot_y - top_y) + 20.0))

		var font := get_theme_default_font()
		var fsize := UiThemeHelper.scaled_font_size(14)
		for i in range(4):
			var sy := _slot_y(float(i))
			var active := (i == _slot_idx)
			# 横向档位卡槽刻线
			var notch_col := Color(0.76, 0.50, 0.14, 0.92) if active else Color(0.42, 0.33, 0.22, 0.55)
			draw_line(Vector2(track_x - 11.0, sy), Vector2(track_x + 11.0, sy), notch_col, 2.5 if active else 1.5, true)
			draw_circle(Vector2(track_x, sy), 3.2 if active else 2.2, notch_col)
			# 左侧档位字标（当前档位带微亮麦金底）
			var lbl_txt := String(GEAR_LABELS[i])
			var sz := font.get_string_size(lbl_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
			if active:
				var pill := StyleBoxFlat.new()
				pill.bg_color = Color(0.95, 0.78, 0.38, 0.88)
				pill.set_corner_radius_all(8)
				draw_style_box(pill, Rect2(label_x - sz.x * 0.5 - 6.0, sy - sz.y * 0.56, sz.x + 12.0, sz.y * 1.05))
			var tcol := UiThemeHelper.INK_DARK if active else UiThemeHelper.INK_MUTED
			draw_string(font, Vector2(label_x - sz.x * 0.5, sy + sz.y * 0.32), lbl_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, tcol)

		# 2. 可滑动的立体黄铜麦金换挡推杆头（带阴影与防滑横纹）
		var ky := _slot_y(_knob_slot_f)
		var knob_rect := Rect2(track_x - 14.0, ky - 11.0, 28.0, 22.0)
		var knob_sb := StyleBoxFlat.new()
		knob_sb.bg_color = Color(0.96, 0.79, 0.39, 0.98)
		knob_sb.border_color = Color(0.56, 0.36, 0.10, 0.96)
		knob_sb.set_border_width_all(2)
		knob_sb.set_corner_radius_all(8)
		knob_sb.shadow_color = Color(0.10, 0.06, 0.03, 0.34)
		knob_sb.shadow_size = 5
		knob_sb.shadow_offset = Vector2(0, 2)
		draw_style_box(knob_sb, knob_rect)
		# 推杆防滑刻纹
		for dy in [-3.5, 0.0, 3.5]:
			draw_line(Vector2(track_x - 7.0, ky + dy), Vector2(track_x + 7.0, ky + dy), Color(0.52, 0.34, 0.10, 0.75), 1.5, true)
