extends SceneTree
## 篝火透明渐变环绕胶囊 UI 与主动事件/旅伴选中 0.1 倍全局缓速（正向+边界）无头烟测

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
	var tmp_save := "user://test_slowmo_cf_save.json"
	var tmp_prefs := "user://test_slowmo_cf_prefs.json"
	var tmp_set := "user://test_slowmo_cf_set.json"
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
	main_node.enter_gameplay_for_session()
	main_node.session.dismiss_intro()
	await _wait_frames(6)

	_check(is_equal_approx(Engine.time_scale, 1.0), "正常行路默认 Engine.time_scale 为 1.0")
	_check(not main_node.is_focus_slowmo_active(), "未选中事件/旅伴时不开启缓速")

	# 1. 选中同伴准备操作 -> 全局 0.1 倍缓速；关闭或 ESC -> 恢复 1.0 倍
	var comp := NpcModel.generate("npc_slowmo_test", main_node.session.age, main_node.session.player_stats, "knowledge", main_node.session.rules, main_node.session.rng)
	main_node.session.companion = comp
	main_node.hud.toggle_companion_bubble()
	await _wait_frames(35)
	_check(main_node.hud.is_companion_bubble_open() and main_node.is_focus_slowmo_active(), "点击旅伴打开交互菜单触发缓速态")
	_check(absf(Engine.time_scale - 0.1) < 0.02, "选中同伴时 Engine.time_scale 平滑降至 0.1（当前=%.3f）" % Engine.time_scale)

	# 切到「动作」子页仍维持 0.1x
	main_node.hud.companion_bubble._tab = "action"
	main_node.hud.companion_bubble.refresh(main_node.session)
	await _wait_frames(6)
	_check(absf(Engine.time_scale - 0.1) < 0.02, "同伴子菜单操作准备阶段持续保持 0.1 倍缓速")

	# 模拟 ESC 关闭旅伴气泡 -> 恢复 1.0x
	var esc_ev := InputEventKey.new()
	esc_ev.keycode = KEY_ESCAPE
	esc_ev.pressed = true
	main_node._input(esc_ev)
	await _wait_frames(45)
	_check(not main_node.hud.is_companion_bubble_open(), "ESC 正确关闭旅伴交互气泡")
	_check(absf(Engine.time_scale - 1.0) < 0.02, "关闭旅伴气泡后 Engine.time_scale 恢复 1.0（当前=%.3f）" % Engine.time_scale)

	# 2. 主动事件：刚出现未点击保持 1.0x；点到/展开选项 -> 0.1x；ESC 收起 -> 恢复 1.0x
	var evs: Array = ContentLibrary.get_special_events_by_pool("general")
	_check(not evs.is_empty(), "通用事件库非空")
	main_node.session.active_event = (evs[0] as Dictionary).duplicate(true)
	main_node.session.active_event_result.clear()
	main_node.session.active_event_trigger_progress = main_node.session.get_journey_progress()
	main_node.session.active_event_expire_progress = main_node.session.get_journey_progress() + 2.0
	main_node.hud.encounter_bubble.show_mode("life_event", main_node.session)
	main_node.hud.encounter_bubble._npc_approaching = false
	main_node.hud.encounter_bubble._last_render_stamp = -1
	main_node.hud.encounter_bubble.refresh(main_node.session)
	await _wait_frames(6)
	_check(not main_node.hud.is_life_event_expanded() and absf(Engine.time_scale - 1.0) < 0.02, "主动事件未点击展开前保持 1.0 倍速")

	main_node.hud.focus_encounter_bubble()
	await _wait_frames(35)
	_check(main_node.hud.is_life_event_expanded() and main_node.is_focus_slowmo_active(), "点击主动事件后正确展开选项并进入缓速态")
	_check(absf(Engine.time_scale - 0.1) < 0.02, "选择主动事件时 Engine.time_scale 降至 0.1（当前=%.3f）" % Engine.time_scale)

	# 边界：缓速期间按 ESC 收起事件 -> 立刻恢复 1.0x
	main_node._input(esc_ev)
	await _wait_frames(45)
	_check(not main_node.hud.is_life_event_expanded() and absf(Engine.time_scale - 1.0) < 0.02, "ESC 收起主动事件后恢复 1.0 倍速（当前=%.3f）" % Engine.time_scale)

	# 边界：缓速期间打开暂停菜单 -> 立即切回 1.0x 不拖慢暂停界面动画
	main_node.hud.focus_encounter_bubble()
	await _wait_frames(35)
	main_node._open_pause_menu()
	_check(is_equal_approx(Engine.time_scale, 1.0), "打开暂停菜单立即恢复 Engine.time_scale=1.0")
	main_node._resume_from_pause()
	main_node.hud.encounter_bubble.close_all()
	await _wait_frames(6)

	# 3. 篝火透明渐变环绕胶囊 UI 校验
	main_node.session.open_roadside_campfire()
	await _wait_frames(6)
	var eb: WorldEncounterBubble = main_node.hud.encounter_bubble
	_check(eb._campfire_cluster.visible and eb._campfire_pills.size() == 4, "篝火环绕胶囊显示全部 4 颗按钮（制作/出售/休息/离开）")
	var shader_ok := true
	for pill in eb._campfire_pills:
		var bg := pill.get_node_or_null("GlassBackdrop") as ColorRect
		if bg == null or not (bg.material is ShaderMaterial):
			shader_ok = false
	_check(shader_ok, "全部 4 颗篝火胶囊均挂载透明渐变琉璃 ShaderMaterial")
	_check(eb._campfire_cluster.anchor_points.size() == 4, "篝火弧形装饰细金线同步计算 4 颗弧形锚点")

	# 点击制作展开半透明子面板
	eb._campfire_pills[0].pressed.emit()
	await _wait_frames(3)
	_check(eb._campfire_sub_bubble.visible, "点击「制作」琉璃胶囊正确展开制作子面板")

	main_node.queue_free()
	await _wait_frames(2)
	_check(is_equal_approx(Engine.time_scale, 1.0), "场景退出后 Engine.time_scale 完整恢复 1.0")

	for p in [tmp_save, tmp_prefs, tmp_set]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	print("FOCUS_SLOWMO_CAMPFIRE_SMOKE: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame
