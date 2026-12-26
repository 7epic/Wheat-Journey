extends SceneTree
## 贴身 3D 人物漫画对话框（逐框弹出 -> 玩家选回应 -> 玩家开口 -> NPC 回复 + 互动反馈 + 路遇双框）烟测

var _passed: int = 0
var _failed: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] ", msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var tmp_save := "user://test_speech_bub_save.json"
	var tmp_prefs := "user://test_speech_bub_prefs.json"
	var tmp_set := "user://test_speech_bub_set.json"
	for p in [tmp_save, tmp_prefs, tmp_set]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	var main_packed := load("res://scenes/main.tscn") as PackedScene
	var main_node := main_packed.instantiate()
	main_node.save_manager = SaveManager.new(tmp_save, tmp_prefs)
	main_node.game_settings = GameSettings.new(tmp_set)
	root.add_child(main_node)
	await _wait_frames(8)

	main_node.session.start_new_game(2026, false)
	while main_node.session.phase == JourneySession.Phase.CHILDHOOD:
		main_node.session.pick_childhood_choice(0)
	var comp := NpcModel.generate("npc_speech_test", main_node.session.age, main_node.session.player_stats, "knowledge", main_node.session.rules, main_node.session.rng)
	main_node.session.companion = comp
	main_node.session.companion_visual_changed.emit()
	main_node.enter_gameplay_for_session()
	main_node.session.dismiss_intro()
	await _wait_frames(8)

	var dir: WorldDialogueDirector = main_node.hud.dialogue_director
	_check(dir != null, "GameHud 正确挂载 WorldDialogueDirector")

	# 1. 第 1 框：启动旅伴对话 -> 旅伴身边弹出带尖尾开口框 + 触发 0.1x 缓速
	dir.start_companion_chat(main_node.session, 0)
	await _wait_frames(35)
	_check(dir.visible and dir.npc_card.visible and not dir.player_card.visible, "第 1 框仅弹出旅伴开口对话框，玩家框暂未出现")
	_check(dir.npc_card.size.y >= 80.0 and dir.npc_card.size.y <= 300.0, "旅伴单句气泡高度紧凑无竖长拉伸（%.0fpx）" % dir.npc_card.size.y)
	_check(dir.npc_card.tail_side == SpeechBubbleCard.TailSide.LEFT or dir.npc_card.tail_side == SpeechBubbleCard.TailSide.RIGHT, "旅伴对话框具备明确左右尖尾指向旅伴头部")
	_check(main_node.is_focus_slowmo_active() and absf(Engine.time_scale - 0.1) < 0.02, "旅伴开口等待回应时保持 0.1x 全局缓速")

	# 2. 第 2 框：点「回应 ▸」-> 玩家身旁弹出回应选项对话框（淡青玉色），与旅伴框并存且不重叠
	dir.advance_opening_to_choices()
	await _wait_frames(6)
	_check(dir.npc_card.visible and dir.player_card.visible, "第 2 框旅伴框保留柔化，同时在玩家身旁弹出回应选项框")
	_check(dir.player_card.speaker_theme == "player", "玩家回应框采用独立玩家主题色区分说话人")
	var rn := dir.npc_card.get_bubble_global_rect()
	var rp := dir.player_card.get_bubble_global_rect()
	_check(not rn.intersects(rp), "旅伴框与玩家回应框自动避让不重叠（npc=%s, player=%s）" % [str(rn), str(rp)])
	_check(absf(Engine.time_scale - 0.1) < 0.02, "玩家选择回应期间持续维持 0.1x 全局缓速")

	# 3. 第 3 框：玩家选定回应 -> 玩家身旁先弹所选台词框，全局流速恢复 1.0x
	var chosen_txt := String(dir._topic_data.get("opt_a", {}).get("label", ""))
	dir._on_player_option_selected(0, chosen_txt)
	await _wait_frames(45)
	_check(dir.player_card.visible and not dir.npc_card.visible, "第 3 框先在玩家身旁弹出玩家说出的台词，逐框接续")
	_check(absf(Engine.time_scale - 1.0) < 0.02, "选完回应后全局时间平滑恢复 1.0x（当前=%.3f）" % Engine.time_scale)

	# 4. 第 4 框：点击玩家气泡推进 -> 旅伴身旁弹出旅伴回复对话框；再次点击收起
	dir._on_player_card_clicked()
	await _wait_frames(4)
	_check(dir.npc_card.visible and not dir.player_card.visible, "第 4 框切换到旅伴身旁弹出旅伴回复对话框")
	dir._on_npc_card_clicked()
	# 若有额外线索框继续点一次收完
	for _k in range(3):
		if dir.visible:
			dir._on_npc_card_clicked()
	_check(not dir.visible and not dir.is_chat_active(), "全部对话气泡播完点击收起后干净关闭")

	# 5. 互动反馈气泡：摸头/送礼等直接从旅伴身边弹出，不再只藏在左下角日志
	main_node.session.companion_action_used_this_year = false
	main_node.session.companion_action("pat_head")
	await _wait_frames(4)
	_check(dir.visible and dir.npc_card.visible, "执行旅伴动作后反馈台词直接从旅伴身旁气泡弹出")
	dir.close_all()

	# 6. 路遇主动事件两步逐框（NPC 先说 -> 玩家身旁弹选项框 -> ESC 收起）
	var evs: Array = ContentLibrary.get_special_events_by_pool("general")
	main_node.session.active_event = (evs[0] as Dictionary).duplicate(true)
	main_node.session.active_event_result.clear()
	main_node.session.active_event_trigger_progress = main_node.session.get_journey_progress()
	main_node.session.active_event_expire_progress = main_node.session.get_journey_progress() + 2.0
	var eb: WorldEncounterBubble = main_node.hud.encounter_bubble
	eb.show_mode("life_event", main_node.session)
	eb._npc_approaching = false
	eb._last_render_stamp = -1
	eb.refresh(main_node.session)
	main_node.hud.focus_encounter_bubble()
	await _wait_frames(4)
	_check(eb.npc_bubble.visible and not eb._player_choice_bubble.visible, "路遇事件第 1 框先在 NPC 身旁弹出事件对话")
	eb.advance_event_to_choices()
	await _wait_frames(4)
	_check(eb.npc_bubble.visible and eb._player_choice_bubble.visible, "路遇事件第 2 框在玩家身旁弹出选项气泡")
	var esc_ev := InputEventKey.new()
	esc_ev.keycode = KEY_ESCAPE
	esc_ev.pressed = true
	main_node._input(esc_ev)
	await _wait_frames(45)
	_check(not eb._player_choice_bubble.visible and absf(Engine.time_scale - 1.0) < 0.02, "ESC 收起路遇双框并恢复 1.0x 流速")

	# 7. 篝火候选旅人气泡与 4 颗篝火胶囊互斥零重叠校验（含展开制作子面板）
	var tz_cf: float = main_node.world.get_travel_z()
	main_node.world.road_streamer.spawn_roadside_campfire(tz_cf - 4.2)
	main_node.session.open_roadside_campfire()
	var cand := NpcModel.generate("npc_cand_overlap", main_node.session.age, main_node.session.player_stats, "will", main_node.session.rules, main_node.session.rng)
	main_node.session.station_candidate = cand
	main_node.session.candidate_visual_changed.emit(true, cand.appearance)
	eb._npc_approaching = false
	eb._last_render_stamp = -1
	eb.refresh(main_node.session)
	await _wait_frames(12)
	var nr_cf := eb.npc_bubble.get_bubble_global_rect()
	var any_ov := false
	for p in eb._campfire_pills:
		if nr_cf.intersects(p.get_global_rect()):
			any_ov = true
	_check(eb.npc_bubble.visible and not any_ov, "篝火候选旅人对话框与 4 颗篝火胶囊零重叠（npc=%s）" % str(nr_cf))

	Engine.time_scale = 1.0
	for p in [tmp_save, tmp_prefs, tmp_set]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	print("SPEECH_BUBBLE_DIALOGUE_SMOKE: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame
