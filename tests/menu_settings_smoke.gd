extends SceneTree
## 主菜单、设置界面、启程三幕（建档/童年手记）与局内暂停全链路验收脚本（支持双分辨率 1280x720 / 1920x1080 实机截屏）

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
	var capture_tag := OS.get_environment("MENU_CAPTURE_TAG")
	var capture_dir := OS.get_environment("MENU_CAPTURE_DIR")

	# 1. 独立实例化 4 个 Control 场景验证
	var s_menu := load("res://scenes/ui/main_menu.tscn") as PackedScene
	var s_set := load("res://scenes/ui/settings_panel.tscn") as PackedScene
	var s_pause := load("res://scenes/ui/pause_menu.tscn") as PackedScene
	var s_create := load("res://scenes/ui/character_creation_flow.tscn") as PackedScene
	_check(s_menu != null and s_set != null and s_pause != null and s_create != null, "4 个独立 UI .tscn 均可正常加载")

	# 2. GameSettings 单元测试（持久化、恢复默认、显示变更判定、真实参数应用）
	var tmp_set_path := "user://test_menu_settings_tmp.json"
	if FileAccess.file_exists(tmp_set_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_set_path))
	var gs := GameSettings.new(tmp_set_path)
	var def := gs.snapshot()
	_check(String(def["quality"]) == "medium" and int(def["fps_limit"]) == 60, "设置默认值符合规范（画质中/帧率60）")
	_check(int(def["camera_rotate_sensitivity"]) == 100 and not bool(def["invert_y"]), "操作默认值符合规范（100%/不反转Y）")
	_check(not GameSettings.has_audio_assets(), "如实检测当前无音频资源，不虚构音乐音效")

	var custom := def.duplicate(true)
	custom["quality"] = "high"
	custom["fps_limit"] = 120
	custom["camera_rotate_sensitivity"] = 150
	custom["camera_zoom_sensitivity"] = 75
	custom["invert_y"] = true
	custom["master_volume"] = 0
	gs.load_from_dict(custom)
	_check(bool(gs.save_to_disk()["ok"]), "设置原子写盘成功")

	var gs2 := GameSettings.new(tmp_set_path)
	_check(gs2.load_from_disk(), "重启读取设置文件成功")
	_check(String(gs2.data["quality"]) == "high" and int(gs2.data["fps_limit"]) == 120 and bool(gs2.data["invert_y"]), "持久化字段完整保留")
	_check(GameSettings.display_changed(def, {"display_mode": "fullscreen", "resolution_w": 1920, "resolution_h": 1080}), "显示模式变化正确触发15秒确认判定")

	var rig := CameraRig.new()
	gs2.apply_to_engine(root, rig, false)
	_check(Engine.max_fps == 120, "帧率上限真实写入 Engine.max_fps")
	_check(absf(rig.rotate_sensitivity_scale - 1.5) < 0.01 and absf(rig.zoom_sensitivity_scale - 0.75) < 0.01 and rig.invert_y, "操作灵敏度与Y轴反转真实接入 CameraRig")
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "主音量 0 真实静音 Master 总线")

	gs2.restore_defaults()
	gs2.apply_to_engine(root, rig, false)
	_check(String(gs2.data["quality"]) == "medium" and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "恢复默认仅还原设置并解除静音")

	# 3. 存档导入导出校验测试（不污染玩家真实存档）
	var tmp_save := "user://test_menu_save_tmp.json"
	var tmp_export := ProjectSettings.globalize_path("user://test_menu_export_tmp.json")
	var tmp_bad := ProjectSettings.globalize_path("user://test_menu_bad_tmp.json")
	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
	var sm := SaveManager.new(tmp_save, "user://test_menu_prefs_tmp.json")
	_check(not bool(sm.get_save_summary()["valid"]), "无存档时摘要正确标记 valid=false")

	var test_sess := JourneySession.new()
	test_sess.start_new_game(42, true)
	_check(test_sess.phase == JourneySession.Phase.CHARACTER_CREATION, "开始人生进入 CHARACTER_CREATION 阶段")
	var birth_stats := test_sess.player_stats.duplicate(true)
	test_sess.set_player_identity("林清禾", 1)
	_check(test_sess.player_name == "林清禾" and int(test_sess.player_appearance["gender"]) == 1, "建档可自填姓名并切换性别")
	_check(test_sess.player_stats == birth_stats, "切换性别/姓名不会重随初始天命数值")
	test_sess.confirm_character_creation(false)
	_check(test_sess.phase == JourneySession.Phase.CHILDHOOD and test_sess.childhood_current_choices.size() > 0, "步入童年进入文字模拟回合")
	while test_sess.phase == JourneySession.Phase.CHILDHOOD:
		test_sess.pick_childhood_choice(0)
	_check(test_sess.phase == JourneySession.Phase.WALKING, "童年模拟完成后进入 WALKING 状态")
	_check(bool(sm.save_session(test_sess, "test")["ok"]), "测试存档保存成功")
	var sum := sm.get_save_summary()
	_check(bool(sum["valid"]) and String(sum["player_name"]) == "林清禾", "存档摘要正确读取主角姓名与状态")
	_check(bool(sm.export_save_to_path(tmp_export)["ok"]), "导出存档成功")

	var bf := FileAccess.open(tmp_bad, FileAccess.WRITE)
	bf.store_string("{not valid json")
	bf.close()
	_check(not bool(sm.import_save_from_path(tmp_bad)["ok"]), "非法存档文件被校验拦截，不覆盖原档")
	_check(bool(sm.import_save_from_path(tmp_export)["ok"]), "合法导出存档校验通过并可导入")

	# 4. 完整主场景（真实 3D 纯观赏行路 + 主菜单 + 设置 + 启程三幕 + ESC 暂停）实机验证
	var main_packed := load("res://scenes/main.tscn") as PackedScene
	var main_node := main_packed.instantiate()
	main_node.save_manager = sm
	main_node.game_settings = gs2
	# 先测无存档态
	sm.delete_save()
	root.add_child(main_node)
	await _wait_frames(8)

	_check(main_node.app_state == main_node.AppState.MAIN_MENU, "启动默认进入主菜单")
	_check(main_node.main_menu.visible and not main_node.hud.visible, "主菜单可见且局内 HUD 隐藏")
	_check(main_node.world.world_mode == TrailWorld.WorldMode.MENU_ATTRACT, "主菜单背景处于真实 3D 纯观赏行路模式")
	var z0: float = main_node.world.get_travel_z()
	await _wait_frames(12)
	var z1: float = main_node.world.get_travel_z()
	_check(z1 < z0 - 0.05, "主菜单 3D 独行旅人持续向前行进（%.3f -> %.3f）" % [z0, z1])
	_check(main_node.main_menu._btn_continue.disabled, "无存档时「继续旅程」灰显禁用")

	if capture_dir != "":
		await _capture(capture_dir, "%s_01_menu_nosave.png" % capture_tag)

	# 写入存档并刷新主菜单 -> 有存档态 + 悬停焦点
	sm.save_session(test_sess, "has_save_test")
	main_node.main_menu.refresh_save_state(sm.get_save_summary())
	main_node.main_menu.focus_default_button()
	await _wait_frames(6)
	_check(not main_node.main_menu._btn_continue.disabled, "有存档时「继续旅程」可用")
	_check(main_node.main_menu._menu_box.get_child(0) == main_node.main_menu._btn_continue, "有存档时「继续旅程」置顶为主按钮")

	# 验证有存档点「开始人生」触发二次确认
	main_node.main_menu._on_start_pressed()
	await _wait_frames(3)
	_check(main_node.main_menu.is_confirm_open(), "有存档点开始人生触发覆盖二次确认")
	main_node.main_menu.close_confirm()
	await _wait_frames(3)

	if capture_dir != "":
		await _capture(capture_dir, "%s_02_menu_hassave.png" % capture_tag)

	# 打开设置界面（保留同一 3D 麦田行路背景）
	main_node._on_menu_open_settings()
	await _wait_frames(6)
	_check(main_node.settings_panel.visible and main_node.world.world_mode == TrailWorld.WorldMode.MENU_ATTRACT, "打开设置时保留同一 3D 行路背景")
	if capture_dir != "":
		await _capture(capture_dir, "%s_03_settings_display.png" % capture_tag)

	# 切到声音与操作标签验证
	main_node.settings_panel._switch_tab(1)
	await _wait_frames(3)
	_check(not main_node.settings_panel._sld_music.editable, "无音频资源时背景音乐滑条灰显禁用")
	main_node.settings_panel._switch_tab(2)
	await _wait_frames(3)
	main_node.settings_panel.close_without_apply()
	await _wait_frames(4)
	_check(main_node.main_menu.visible and not main_node.settings_panel.visible, "取消设置后平滑回到主菜单")

	# 进入启程三幕：人物建档 -> 童年手记 -> 踏上麦田路
	main_node._on_menu_start_new_life()
	await _wait_frames(8)
	_check(main_node.app_state == main_node.AppState.CHARACTER_CREATION and main_node.world.world_mode == TrailWorld.WorldMode.CHARACTER_CREATE, "进入人物建档 3D 特写机位")
	if capture_dir != "":
		await _capture(capture_dir, "%s_04_creation_identity.png" % capture_tag)

	main_node.creation_flow._on_begin_childhood_pressed()
	await _wait_frames(6)
	if capture_dir != "":
		await _capture(capture_dir, "%s_05_creation_childhood.png" % capture_tag)

	while main_node.session.phase == JourneySession.Phase.CHILDHOOD:
		main_node._on_creation_childhood_picked(0)
	await _wait_frames(4)
	main_node._on_creation_begin_journey()
	await _wait_frames(8)
	_check(main_node.app_state == main_node.AppState.PLAYING and main_node.hud.visible and main_node.world.world_mode == TrailWorld.WorldMode.GAMEPLAY, "踏上麦田路后切回第三人称跟随并显示 HUD")

	# 测试局内 ESC 暂停与恢复
	main_node._open_pause_menu()
	await _wait_frames(4)
	_check(main_node.app_state == main_node.AppState.PAUSED and main_node.session.clock.has_pause_reason("pause_menu"), "局内暂停冻结自动行路与游戏时间")
	if capture_dir != "":
		await _capture(capture_dir, "%s_06_pause_menu.png" % capture_tag)

	main_node._resume_from_pause()
	await _wait_frames(4)
	_check(main_node.app_state == main_node.AppState.PLAYING and not main_node.session.clock.has_pause_reason("pause_menu"), "关闭暂停回到原游戏状态")

	# 5. 双分辨率（1280x720 与 1920x1080）布局越界、面板占比与焦点链验证
	for vp_sz in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = vp_sz
		main_node._enter_main_menu()
		await _wait_frames(4)
		var canvas_sz: Vector2 = main_node.get_viewport().get_visible_rect().size
		var menu_r: Rect2 = main_node.main_menu._menu_box.get_global_rect()
		_check(menu_r.position.x >= 0.0 and menu_r.end.x <= canvas_sz.x * 0.42 and menu_r.end.y <= canvas_sz.y, "%dx%d 主菜单左侧栏无裁切越界" % [vp_sz.x, vp_sz.y])
		_check(main_node.main_menu._btn_continue.focus_neighbor_bottom != NodePath(""), "%dx%d 主菜单键盘焦点链完整" % [vp_sz.x, vp_sz.y])
		main_node._on_menu_open_settings()
		await _wait_frames(4)
		var set_r: Rect2 = main_node.settings_panel._paper_panel.get_global_rect()
		var set_ratio := set_r.size.x / maxf(canvas_sz.x, 1.0)
		_check(set_ratio >= 0.36 and set_ratio <= 0.48 and set_r.end.y <= canvas_sz.y, "%dx%d 设置信纸宽度占比合规（%.2f）且无越界" % [vp_sz.x, vp_sz.y, set_ratio])
		main_node.settings_panel.close_without_apply()
		await _wait_frames(2)

	# 6. 极简背包（无合上按钮/自由落体不阻塞）、建档人物不遮挡、精致大型城镇、路边篝火与城镇换季验证
	main_node._on_menu_start_new_life()
	await _wait_frames(6)
	var cam: Camera3D = main_node.world._camera
	var p_screen: Vector2 = cam.unproject_position(main_node.world.player_rig.global_position + Vector3(0, 1.0, 0))
	var card_r: Rect2 = main_node.creation_flow._card.get_global_rect()
	_check(p_screen.x < card_r.position.x - 20.0, "建档 3D 角色清晰位于左侧空白区（x=%.0f < 卡片左缘 %.0f），不被遮挡" % [p_screen.x, card_r.position.x])

	main_node.session.phase = JourneySession.Phase.WALKING
	main_node._enter_gameplay(false, "")
	await _wait_frames(4)
	_check(main_node.hud.backpack_panel.get_node_or_null("BagItemContextMenu") != null, "极简背包已挂载右键操作菜单")
	_check(main_node.hud.backpack_panel.get_list_scroll_global_rect().size == Vector2.ZERO, "极简背包已移除下方冗余物品列表")
	_check(main_node.hud.backpack_panel.plane_canvas.drop_freefall("W01", 9001, 0.0), "拾取物品支持从袋口正中直接自由落体投放")
	_check(not main_node.session.clock.has_pause_reason("bag_physics"), "自由落体期间绝不暂停人物脚步")

	# 验证大型城镇广场构建
	var town_node := TownBuilder.build_town(main_node.world.registry)
	_check(town_node.get_child_count() >= 10, "新城镇广场包含丰富建筑与场景层级（子节点数=%d）" % town_node.get_child_count())
	town_node.free()

	# 验证路边篝火与城镇休息换季
	var start_season: int = int(main_node.session.get_season_index())
	main_node.world.road_streamer.spawn_roadside_campfire(main_node.world.get_travel_z() - 12.0)
	_check(is_instance_valid(main_node.world.road_streamer.roadside_campfire), "路边 3D 篝火成功生成")
	var cf_res: Dictionary = main_node.session.open_roadside_campfire()
	_check(bool(cf_res["ok"]) and main_node.session.station_type == "campfire", "点击路边篝火正确进入篝火营地交互")
	main_node.session.station_rest()
	_check(main_node.session.get_season_index() == start_season, "篝火休息不切换四季")
	main_node.session.leave_station()

	# 验证城镇休息触发 2 秒闭眼睁眼过场并在黑屏中点切换四季
	main_node.session.phase = JourneySession.Phase.STATION
	StationService.enter_station(main_node.session, "town")
	main_node.session.gold = 100
	main_node._on_station_rest_requested()
	_check(main_node.eyelid_transition.is_playing(), "休息触发 2 秒第一人称闭眼睁眼过场")
	# 模拟推进到黑屏中点之后触发休息与换季
	main_node.eyelid_transition._process(0.95)
	_check(main_node.session.station_rest_used, "黑屏中点完成城镇休息恢复")
	_check(main_node.session.get_season_index() != start_season, "城镇休息在闭眼黑屏中点自然切换四季")
	main_node.eyelid_transition._process(1.15)
	_check(not main_node.eyelid_transition.is_playing(), "2 秒结束后睁眼过场正常收尾")

	# 清理临时文件
	for p in [tmp_set_path, tmp_save, "user://test_menu_prefs_tmp.json"]:
		var ap := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ap)
	if FileAccess.file_exists(tmp_export):
		DirAccess.remove_absolute(tmp_export)
	if FileAccess.file_exists(tmp_bad):
		DirAccess.remove_absolute(tmp_bad)

	print("MENU_SETTINGS_SMOKE: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _capture(dir_path: String, file_name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		DirAccess.make_dir_recursive_absolute(dir_path)
		img.save_png(dir_path.path_join(file_name))
