extends SceneTree
## 《麦穗之旅》10 项完整音频接入与混音总线烟测（主菜单/旅行音乐切换、不重启、鸭降、环境切换、3D空间循环、提交音效去重、设置滑块）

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
	var ja := root.get_node_or_null("JourneyAudio")
	_check(ja != null, "Autoload JourneyAudio 已正确注册挂载")
	if ja == null:
		print("AUDIO_INTEGRATION_SMOKE: %d passed, %d failed" % [_passed, _failed])
		quit(1)
		return

	# 1. 全部 10 项音频资源均已原生加载非空，且循环标记正确
	var expected_ids := ["BGM_MENU", "BGM01", "AMB01", "AMB02", "AMB03", "AMB04", "SFX07", "SFX10", "SFX11", "SFX13"]
	for aid in expected_ids:
		var st: AudioStream = ja.call("get_stream", aid)
		_check(st != null, "音频资产 %s 成功加载为非空 AudioStream" % aid)
		if st is AudioStreamOggVorbis:
			_check((st as AudioStreamOggVorbis).loop, "循环 OGG 资产 %s 已启用 loop=true" % aid)
		elif st is AudioStreamWAV:
			_check((st as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED, "一次性 WAV 资产 %s 已关闭循环" % aid)

	# 确认主菜单与旅行音乐路径已正确互换
	var m_menu_path := String(ja.manifest["assets"]["BGM_MENU"]["path"])
	var m_travel_path := String(ja.manifest["assets"]["BGM01"]["path"])
	_check(m_menu_path.ends_with("BGM01_travel_first_light.ogg"), "主菜单音乐指向《第一束麦光》")
	_check(m_travel_path.ends_with("BGM_travel_twilight_wind.ogg"), "旅行音乐指向《暮光写给风》")

	# 2. 启动主场景：主菜单可见 + 主菜单音乐播放 + 户外风草播放 + 四条音频总线已校准
	var tmp_save := "user://test_audio_save.json"
	var tmp_prefs := "user://test_audio_prefs.json"
	var tmp_set := "user://test_audio_set.json"
	for p in [tmp_save, tmp_prefs, tmp_set]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	var main_packed := load("res://scenes/main.tscn") as PackedScene
	var main_node := main_packed.instantiate()
	main_node.save_manager = SaveManager.new(tmp_save, tmp_prefs)
	main_node.game_settings = GameSettings.new(tmp_set)
	root.add_child(main_node)
	await _wait_frames(10)

	_check(main_node.main_menu != null and main_node.main_menu.visible, "主菜单正常渲染显示，无编译/启动阻塞")
	_check(ja._music_mode == "menu", "主菜单阶段音频模式为 menu")
	var p_menu: AudioStreamPlayer = ja.call("get_global_player", "BGM_MENU")
	var p_amb1: AudioStreamPlayer = ja.call("get_global_player", "AMB01")
	_check(p_menu != null and p_menu.playing, "主菜单《第一束麦光》正在播放")
	_check(p_amb1 != null and p_amb1.playing, "户外环境音 AMB01 正在播放")

	# 校验校准混音总线（Ambience / SFX 不得压过 Music）
	var db_music := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
	var db_amb := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambience"))
	var db_sfx := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX"))
	_check(db_music > db_amb and db_music > db_sfx, "总线混音层次合理（Music %.1fdB > Ambience %.1fdB / SFX %.1fdB）" % [db_music, db_amb, db_sfx])

	# 3. 打开设置界面 -> 所有 4 条音量滑块可用
	main_node._on_menu_open_settings()
	await _wait_frames(4)
	_check(main_node.settings_panel._sld_music.editable and main_node.settings_panel._sld_ambient.editable and main_node.settings_panel._sld_sfx.editable, "设置界面背景音乐/环境音/音效滑块全部启用可调")
	main_node.settings_panel.close_without_apply()
	await _wait_frames(4)

	# 4. 进入建档/正式旅途 -> 切换至旅行音乐《暮光写给风》且跨暂停不重启
	main_node.session.start_new_game(2026, false)
	while main_node.session.phase == JourneySession.Phase.CHILDHOOD:
		main_node.session.pick_childhood_choice(0)
	main_node.enter_gameplay_for_session()
	await _wait_frames(8)

	_check(ja._music_mode == "travel", "进入旅途后音乐模式切换为 travel")
	var p_travel: AudioStreamPlayer = ja.call("get_global_player", "BGM01")
	_check(p_travel != null and p_travel.playing, "旅行音乐《暮光写给风》已启动播放")

	# 打开再关闭暂停菜单，BGM01 保持同一播放器持续播放不重启
	main_node._open_pause_menu()
	await _wait_frames(4)
	_check(p_travel.playing and ja._music_mode == "travel", "打开暂停菜单期间旅行音乐持续播放不中断")
	main_node._resume_from_pause()
	await _wait_frames(4)
	_check(ja.call("get_global_player", "BGM01") == p_travel and p_travel.playing, "恢复游玩后旅行音乐未重启")

	# 5. 进入城镇 -> AMB04 开启、AMB01 淡出；离开城镇 -> AMB01 恢复
	main_node.session.phase = JourneySession.Phase.STATION
	StationService.enter_station(main_node.session, "town")
	main_node._sync_region_audio()
	await _wait_frames(4)
	var p_town: AudioStreamPlayer = ja.call("get_global_player", "AMB04")
	_check(p_town != null and p_town.playing and bool(ja._wanted.get("AMB04", false)) and not bool(ja._wanted.get("AMB01", false)), "进城后平滑切至城镇环境音 AMB04")
	main_node.session.leave_station()
	main_node._sync_region_audio()
	await _wait_frames(4)
	_check(bool(ja._wanted.get("AMB01", false)) and not bool(ja._wanted.get("AMB04", false)), "离开城镇后恢复户外风草 AMB01")

	# 6. 3D 空间音效挂载（篝火 AMB03）与全部一次性音效提交/去重校验
	var tz: float = main_node.world.get_travel_z()
	main_node.world.road_streamer.spawn_roadside_campfire(tz - 6.0)
	await _wait_frames(4)
	var cf_node: Node3D = main_node.world.road_streamer.roadside_campfire
	_check(cf_node != null and cf_node.get_node_or_null("AMB03") is AudioStreamPlayer3D, "路边 3D 篝火已挂载 AMB03 空间循环音效")

	ja.call("reset_for_new_run")
	_check(bool(ja.call("play_commit", "commit.craft", "test_craft_1")), "制作音效 commit.craft 正常触发")
	_check(not bool(ja.call("play_commit", "commit.craft", "test_craft_1")), "相同事务键 commit.craft 自动去重防重复播放")
	_check(bool(ja.call("play_commit", "commit.buy", "test_buy_1")), "交易金币音效 commit.buy 正常触发")
	_check(bool(ja.call("play_commit", "commit.item_fall", "test_fall_1")), "物品掉落音效 commit.item_fall 正常触发")
	_check(bool(ja.call("play_commit", "transition.rest", "test_rest_1")), "闭睁眼转场音效 transition.rest 正常触发")

	# 7. 音乐鸭降开关
	ja.call("set_music_duck", true)
	_check(bool(ja._music_duck), "转场音乐轻降 -5 dB 生效")
	ja.call("set_music_duck", false)
	_check(not bool(ja._music_duck), "转场完成后音乐音量恢复")

	main_node.queue_free()
	await _wait_frames(2)
	for p in [tmp_save, tmp_prefs, tmp_set]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	print("AUDIO_INTEGRATION_SMOKE: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame
