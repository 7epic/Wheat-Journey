extends SceneTree
## 回归测试：
## 1) SpeechBubbleCard 长中文文本 & 切尖尾方向 & 玩家多选项气泡绝不溢出边框
## 2) 玩家对话/回应选项彻底移除括号属性标注（无（学识）/（体魄）/（倾听）等）
## 3) 城镇仓库取出装备后物理刚体 UID 严格一致、跨容器拖拽无 hud.root 崩溃、叠压右键命中顶层、右键可直接穿戴

var _passed: int = 0
var _failed: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("PASS | " + msg)
	else:
		_failed += 1
		printerr("FAIL | " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _assert_bubble_no_overflow(card: SpeechBubbleCard, label: String) -> void:
	var card_rect := card.get_bubble_global_rect()
	var tail_bot := SpeechBubbleCard.TAIL_LEN if card.tail_side == SpeechBubbleCard.TailSide.BOTTOM else 0.0
	var tail_right := SpeechBubbleCard.TAIL_LEN if card.tail_side == SpeechBubbleCard.TailSide.RIGHT else 0.0
	var body_bottom := card_rect.end.y - tail_bot
	var body_right := card_rect.end.x - tail_right
	var worst_bottom := card_rect.position.y
	var worst_right := card_rect.position.x
	for c in card.content_box.get_children():
		if c is Control and (c as Control).visible:
			var r := (c as Control).get_global_rect()
			worst_bottom = maxf(worst_bottom, r.end.y)
			worst_right = maxf(worst_right, r.end.x)
	_check(
		worst_bottom <= body_bottom - 2.0,
		"%s 文本/子控件底边不得超出气泡底框（child_end_y=%.1f <= body_end_y=%.1f, card_h=%.1f）" % [label, worst_bottom, body_bottom, card_rect.size.y]
	)
	_check(
		worst_right <= body_right - 2.0,
		"%s 文本/子控件右边不得超出气泡右框（child_end_x=%.1f <= body_end_x=%.1f, card_w=%.1f）" % [label, worst_right, body_right, card_rect.size.x]
	)


func _has_stat_bracket(txt: String) -> bool:
	for bad in ["（学识", "（体魄", "（商业", "（意志", "（魅力", "（道德", "（倾听", "（温和倾听", "（主要提升"]:
		if txt.find(bad) >= 0:
			return true
	return false


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var tmp_save := "user://test_ui_fix_save.json"
	var tmp_prefs := "user://test_ui_fix_prefs.json"
	var tmp_set := "user://test_ui_fix_set.json"
	for p in [tmp_save, tmp_prefs, tmp_set]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	var main_packed := load("res://scenes/main.tscn") as PackedScene
	var main_node := main_packed.instantiate()
	main_node.save_manager = SaveManager.new(tmp_save, tmp_prefs)
	main_node.game_settings = GameSettings.new(tmp_set)
	root.add_child(main_node)
	await _wait_frames(8)

	var session: JourneySession = main_node.session
	var hud: GameHud = main_node.hud
	var bag_input: BagInteraction = main_node.bag_input
	session.start_new_game(20261227, false)
	while session.phase == JourneySession.Phase.CHILDHOOD:
		session.pick_childhood_choice(0)
	var comp := NpcModel.generate("npc_fix_test", session.age, session.player_stats, "knowledge", session.rules, session.rng)
	comp.npc_name = "丁浩然"
	session.companion = comp
	session.companion_visual_changed.emit()
	main_node.enter_gameplay_for_session()
	session.dismiss_intro()
	await _wait_frames(6)

	# =====================================================================
	# 1. NPC 对话气泡不溢出（复现截图原句 + 极长中文句 + 切换尖尾方向）
	# =====================================================================
	var dir: WorldDialogueDirector = hud.dialogue_director
	var repro_line := "丁浩然顺着前路望向远处的连片绿麦浪与远山，轻声说道：“这一段的风景真开阔，走起来心里也松快。”"
	dir.show_world_speech("npc", "丁浩然", repro_line, "companion", true)
	await _wait_frames(6)
	_assert_bubble_no_overflow(dir.npc_card, "复现原句 NPC 气泡")
	_check(dir.npc_card.size.y <= 320.0, "复现原句 NPC 气泡高度必须紧凑不得虚高拉伸（card_h=%.1f）" % dir.npc_card.size.y)

	# 切换尖尾方向（BOTTOM / RIGHT / LEFT）不得挤压文本导致溢出
	for side in [SpeechBubbleCard.TailSide.BOTTOM, SpeechBubbleCard.TailSide.RIGHT, SpeechBubbleCard.TailSide.LEFT]:
		dir.npc_card.set_tail(side, 0.52)
		await _wait_frames(4)
		_assert_bubble_no_overflow(dir.npc_card, "切换尖尾=%d 后 NPC 气泡" % side)
		_check(dir.npc_card.size.y <= 320.0, "切换尖尾=%d 后高度仍须紧凑（card_h=%.1f）" % [side, dir.npc_card.size.y])

	var long_line := "这一段山谷里的风带着秋日麦穗和松针的香气，一路走过来鞋底都沾了细碎的草叶。前面不远处好像有处可以歇脚的木桥，咱们慢些走，把沿途的光景都好好记住吧。"
	dir.show_world_speech("npc", "丁浩然", long_line, "companion", true)
	await _wait_frames(6)
	_assert_bubble_no_overflow(dir.npc_card, "80字长文本 NPC 气泡")
	_check(dir.npc_card.size.y <= 420.0, "80字长文本气泡高度必须紧凑不得虚高拉伸（card_h=%.1f）" % dir.npc_card.size.y)
	dir.close_all()

	# =====================================================================
	# 2. 玩家回应选项无括号属性标注（逐框对话 / 旅伴气泡菜单 / 弹窗路由）
	# =====================================================================
	dir.start_companion_chat(session, 0)
	await _wait_frames(4)
	dir.advance_opening_to_choices()
	await _wait_frames(6)
	_assert_bubble_no_overflow(dir.player_card, "玩家 3 选项回应气泡")
	var opt_btn_cnt := 0
	var any_bracket := false
	for c in dir.player_card.content_box.get_children():
		if c is Button:
			var t := (c as Button).text
			opt_btn_cnt += 1
			if _has_stat_bracket(t):
				any_bracket = true
				printerr("FOUND_STAT_BRACKET_DIALOGUE | ", t)
	_check(opt_btn_cnt == 3 and not any_bracket, "WorldDialogueDirector 玩家回应按钮不得含括号属性标注")
	dir.close_all()

	# CompanionBubbleMenu 聊天子页校验
	hud.companion_bubble.open_menu(session)
	hud.companion_bubble._tab = "chat"
	hud.companion_bubble.refresh(session)
	await _wait_frames(3)
	var any_cb_bracket := false
	for c in hud.companion_bubble._body_box.get_children():
		if c is Button and _has_stat_bracket((c as Button).text):
			any_cb_bracket = true
			printerr("FOUND_STAT_BRACKET_COMP_MENU | ", (c as Button).text)
	_check(not any_cb_bracket, "CompanionBubbleMenu 聊天选项不得含括号属性标注")
	hud.companion_bubble.close_menu()

	# ModalRouter 聊天子弹窗校验
	hud.modal_router.show_modal("year_end", {}, session)
	hud.modal_router.open_sub_modal("chat", session)
	await _wait_frames(3)
	var any_mr_bracket := false
	for c in hud.modal_router.body_box.get_children():
		if c is Button and _has_stat_bracket((c as Button).text):
			any_mr_bracket = true
			printerr("FOUND_STAT_BRACKET_MODAL | ", (c as Button).text)
	_check(not any_mr_bracket, "ModalRouter 聊天选项不得含括号属性标注")
	hud.modal_router.close_all()

	# =====================================================================
	# 3. 城镇仓库 + 背包：取出装备 UID 严格有效、跨容器拖拽无报错、可正常右键穿戴
	# =====================================================================
	_check(hud.root != null, "GameHud.root 必须为有效成员变量以支持跨容器拖拽幽灵图标")
	session.phase = JourneySession.Phase.STATION
	session.station_type = "town"
	session.equipment.erase("hat")
	session.bag.reset_as_bag("E10")
	var add_hat := session.bag.try_add_item("E01", -1)
	var add_water := session.bag.try_add_item("W01", -1)
	var hat_uid := int((add_hat["instance"] as Dictionary)["uid"])
	var water_uid := int((add_water["instance"] as Dictionary)["uid"])
	bag_input.view.bind(session.bag, true)
	hud.toggle_warehouse_panel()
	await _wait_frames(4)
	_check(hud.is_warehouse_open(), "城镇中应成功打开共享仓库面板")

	# 3a. 跨容器拖拽幽灵图标显示与隐藏（不再报 hud.root 错）
	bag_input._show_cross_drag_ghost("E01", Vector2(960.0, 540.0), 0.15)
	_check(bag_input._cross_drag_ghost != null and bag_input._cross_drag_ghost.visible, "跨容器拖拽幽灵图标应正常创建并显示")
	bag_input._hide_cross_drag_ghost()

	# 3b. 存入仓库 -> 再从仓库取出到背包
	bag_input._transfer_bag_to_warehouse(hat_uid, 0.0)
	await _wait_frames(4)
	_check(session.warehouse.container.instances.size() == 1, "布帽应成功存入城镇仓库")
	var wh_hat_uid := int(session.warehouse.container.instances[0]["uid"])
	_check(wh_hat_uid > 0, "仓库内物品 UID 必须为正整数（实测=%d）" % wh_hat_uid)

	bag_input._transfer_warehouse_to_bag(wh_hat_uid, 0.0)
	await _wait_frames(4)
	_check(session.warehouse.container.instances.is_empty(), "取出后仓库应为空")
	var bag_hat_inst := {}
	for inst in session.bag.instances:
		if String(inst.get("item_id", "")) == "E01":
			bag_hat_inst = inst
			break
	var model_hat_uid := int(bag_hat_inst.get("uid", -1))
	var phys_hat_body: FieldPiece = null
	for b in bag_input.view.bag.bodies:
		if b.spec != null and b.spec.item_id == "E01":
			phys_hat_body = b
			break
	_check(model_hat_uid > 0 and phys_hat_body != null and phys_hat_body.uid == model_hat_uid,
		"从仓库取出布帽后物理刚体 UID 必须与逻辑实例一致且非 -1（model=%d, body=%d）" % [model_hat_uid, phys_hat_body.uid if phys_hat_body != null else -999])

	# 3c. 直接对刚从仓库取出的布帽触发右键菜单 -> 必须出现「穿戴」且启用，执行后成功穿戴！
	hud.backpack_panel._open_item_context_menu(phys_hat_body.uid, Vector2(1500.0, 700.0))
	await _wait_frames(2)
	var ctx: PopupMenu = hud.backpack_panel._ctx_menu
	var eq_idx := ctx.get_item_index(BackpackPanel.CtxAction.EQUIP)
	_check(eq_idx >= 0 and not ctx.is_item_disabled(eq_idx), "从仓库取出的装备右键菜单必须展示可用「穿戴」项")
	hud.backpack_panel._on_ctx_action(BackpackPanel.CtxAction.EQUIP)
	await _wait_frames(4)
	_check(String((session.equipment.get("hat", {}) as Dictionary).get("item_id", "")) == "E01", "执行「穿戴」后布帽应立即装备到帽子槽位")
	_check(session.bag.find_instance_by_uid(model_hat_uid).is_empty(), "穿戴后背包内原布帽实例应已移除")

	# 3d. 校验 PhysicalBagView._at 叠压命中顺序与 FieldBag.grab 一致（均优先顶层）
	var add_coat := session.bag.try_add_item("E03", -1)
	var coat_uid := int((add_coat["instance"] as Dictionary)["uid"])
	bag_input.view.bind(session.bag, true)
	await _wait_frames(2)
	var bodies_arr := bag_input.view.bag.bodies
	if bodies_arr.size() >= 2:
		var top_piece: FieldPiece = bodies_arr[bodies_arr.size() - 1]
		var bot_piece: FieldPiece = bodies_arr[0]
		top_piece.position = Vector2(140.0, 140.0)
		bot_piece.position = Vector2(140.0, 140.0)
		var hit_piece := bag_input.view._at(Vector2(140.0, 140.0))
		_check(hit_piece == top_piece, "叠压两件物品时 _at() 应命中顶层刚体与 grab() 保持一致（water=%d, coat=%d）" % [water_uid, coat_uid])

	Engine.time_scale = 1.0
	main_node.queue_free()
	await _wait_frames(2)
	for p in [tmp_save, tmp_prefs, tmp_set]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	print("[UI_BUBBLE_WAREHOUSE_FIX_SMOKE] passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
