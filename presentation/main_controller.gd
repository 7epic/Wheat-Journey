extends Node3D
## 《麦穗与爱情》V1.3 主场景协调器（串联主菜单、设置面板、启程三幕建档/童年手记、3D 旅途世界、物理背包与局内暂停）

enum AppState {
	MAIN_MENU = 0,
	CHARACTER_CREATION = 1,
	PLAYING = 2,
	PAUSED = 3,
}

const MAIN_MENU_SCENE: PackedScene = preload("res://scenes/ui/main_menu.tscn")
const SETTINGS_PANEL_SCENE: PackedScene = preload("res://scenes/ui/settings_panel.tscn")
const PAUSE_MENU_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")
const CREATION_FLOW_SCENE: PackedScene = preload("res://scenes/ui/character_creation_flow.tscn")
const FOCUS_SLOWMO_SCALE: float = 0.1

var session: JourneySession
var save_manager: SaveManager
var game_settings: GameSettings
var world: TrailWorld
var hud: GameHud
var bag_input: BagInteraction
var cursor_mgr: CustomCursorManager

var menu_canvas: CanvasLayer
var main_menu: MainMenu
var settings_panel: SettingsPanel
var tutorial_panel: TutorialPanel
var records_panel: RecordsPanel
var save_load_panel: SaveLoadPanel
var pause_menu: PauseMenu
var creation_flow: CharacterCreationFlow
var eyelid_transition: EyelidTransition
var loading_overlay: LoadingOverlay

var app_state: AppState = AppState.MAIN_MENU
var _last_unscaled_usec: int = 0
var _focus_slowmo_active: bool = false
var _transition_busy: bool = false
var _audio_vis_seq: int = 0


func _get_audio() -> Node:
	return get_node_or_null("/root/JourneyAudio")


func _sync_region_audio() -> void:
	var ja := _get_audio()
	if ja == null or not ja.has_method("set_region"):
		return
	if app_state == AppState.MAIN_MENU or app_state == AppState.CHARACTER_CREATION:
		ja.call("set_region", true, false)
		return
	var in_town := (session != null and session.is_at_station() and session.station_type == "town")
	ja.call("set_region", not in_town, in_town)


func _ready() -> void:
	if save_manager == null:
		save_manager = SaveManager.new()
	if game_settings == null:
		game_settings = GameSettings.new()
	var has_saved_settings := game_settings.load_from_disk()
	session = JourneySession.new()

	# 隐藏 boot_smoke 保留的静态 Ground 占位网格，交由 TrailWorld 渲染蜿蜒道路
	var base_ground := get_node_or_null("Ground") as Node3D
	if base_ground != null:
		base_ground.visible = false

	var cam := get_node_or_null("Camera3D") as Camera3D
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	var env := get_node_or_null("WorldEnvironment") as WorldEnvironment

	process_mode = Node.PROCESS_MODE_ALWAYS
	world = TrailWorld.new()
	world.name = "TrailWorld"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	world.setup(session, cam, sun, env)
	world.pickup_hover_changed.connect(_on_pickup_hover_changed)
	world.companion_clicked.connect(func():
		if hud != null and app_state == AppState.PLAYING:
			hud.toggle_companion_bubble()
	)
	world.encounter_npc_clicked.connect(func(_kind: String):
		if hud != null and app_state == AppState.PLAYING:
			hud.focus_encounter_bubble()
	)
	world.campfire_clicked.connect(func():
		if app_state == AppState.PLAYING and session != null:
			if world.start_campfire_approach():
				if hud != null:
					hud.close_companion_bubble()
					hud.set_hover_item_name("")
					hud.set_hover_hint_text("")
					hud.set_bag_drag_preview({})
				if bag_input != null:
					bag_input.release_held_piece()
	)
	world.campfire_arrived.connect(func():
		if app_state == AppState.PLAYING and session != null:
			session.open_roadside_campfire()
	)
	world.character_hover_changed.connect(func(hint_txt: String):
		if hud != null and app_state == AppState.PLAYING:
			hud.set_hover_hint_text(hint_txt)
	)

	hud = GameHud.new()
	hud.name = "GameHud"
	hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(hud)
	hud.setup(session)
	hud.companion_dot_clicked.connect(func():
		if hud != null and app_state == AppState.PLAYING:
			hud.toggle_companion_bubble()
	)
	bag_input = BagInteraction.new()
	bag_input.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(bag_input)
	bag_input.setup(session, hud, world)
	_connect_hud_signals()

	cursor_mgr = CustomCursorManager.new()
	cursor_mgr.init_cursors()

	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title("麦穗之旅")
	# 应用持久化设置（首次启动不强改窗口大小以尊重测试或命令行参数；有配置文件时完整应用）
	game_settings.apply_to_engine(get_viewport(), world.camera_rig, has_saved_settings, sun, env)

	if session != null:
		session.modal_requested.connect(func(_k: String, _p: Dictionary): _sync_region_audio())
		session.modal_closed.connect(_sync_region_audio)

	# 挂载独立可实例化 UI 层（主菜单 / 启程三幕 / 暂停菜单 / 设置面板）
	_build_menu_layer()

	# 进入主菜单（真实 3D 独行旅人纯观赏行路模式，零互动）
	_enter_main_menu()


func _build_menu_layer() -> void:
	menu_canvas = CanvasLayer.new()
	menu_canvas.name = "MenuCanvas"
	menu_canvas.layer = 20
	menu_canvas.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(menu_canvas)

	main_menu = MAIN_MENU_SCENE.instantiate() as MainMenu
	main_menu.name = "MainMenu"
	menu_canvas.add_child(main_menu)
	main_menu.start_new_life_requested.connect(_on_menu_start_new_life)
	main_menu.continue_journey_requested.connect(_on_menu_continue_journey)
	main_menu.tutorial_requested.connect(_on_menu_open_tutorial)
	main_menu.records_requested.connect(_on_menu_open_records)
	main_menu.settings_requested.connect(_on_menu_open_settings)
	main_menu.quit_requested.connect(_on_menu_quit)

	creation_flow = CREATION_FLOW_SCENE.instantiate() as CharacterCreationFlow
	creation_flow.name = "CharacterCreationFlow"
	menu_canvas.add_child(creation_flow)
	creation_flow.back_to_menu_requested.connect(_enter_main_menu)
	creation_flow.identity_changed.connect(func(_pname: String, _gender: int):
		if world != null:
			world.rebuild_player_for_creation()
	)
	creation_flow.preview_dragged.connect(func(delta_rad: float):
		if world != null:
			world.rotate_creation_preview(delta_rad)
	)
	creation_flow.childhood_choice_picked.connect(_on_creation_childhood_picked)
	creation_flow.journey_begin_requested.connect(_on_creation_begin_journey)

	pause_menu = PAUSE_MENU_SCENE.instantiate() as PauseMenu
	pause_menu.name = "PauseMenu"
	menu_canvas.add_child(pause_menu)
	pause_menu.resume_requested.connect(_resume_from_pause)
	pause_menu.save_load_requested.connect(func():
		pause_menu.visible = false
		save_load_panel.open_panel("save", true)
	)
	pause_menu.tutorial_requested.connect(func():
		pause_menu.visible = false
		tutorial_panel.open_panel("in_game", 0)
	)
	pause_menu.settings_requested.connect(func():
		pause_menu.visible = false
		settings_panel.open_panel("in_game", 0)
	)
	pause_menu.return_to_menu_requested.connect(_on_pause_return_to_menu)
	pause_menu.quit_requested.connect(_on_pause_quit)
	pause_menu.export_fallback_requested.connect(func():
		pause_menu.visible = false
		settings_panel.open_panel("in_game", 3)
	)

	settings_panel = SETTINGS_PANEL_SCENE.instantiate() as SettingsPanel
	settings_panel.name = "SettingsPanel"
	menu_canvas.add_child(settings_panel)
	settings_panel.setup(game_settings, save_manager, world.camera_rig, get_node_or_null("Sun") as DirectionalLight3D, get_node_or_null("WorldEnvironment") as WorldEnvironment)
	settings_panel.closed.connect(_on_settings_closed)
	settings_panel.continue_requested.connect(_on_settings_continue)
	settings_panel.return_to_menu_requested.connect(_on_pause_return_to_menu)
	settings_panel.save_imported.connect(func(summary: Dictionary):
		if main_menu != null:
			main_menu.refresh_save_state(summary)
	)

	tutorial_panel = TutorialPanel.new()
	tutorial_panel.name = "TutorialPanel"
	menu_canvas.add_child(tutorial_panel)
	tutorial_panel.closed.connect(_on_tutorial_closed)

	records_panel = RecordsPanel.new()
	records_panel.name = "RecordsPanel"
	menu_canvas.add_child(records_panel)
	records_panel.build(save_manager)
	records_panel.closed.connect(_on_records_closed)

	save_load_panel = SaveLoadPanel.new()
	save_load_panel.name = "SaveLoadPanel"
	menu_canvas.add_child(save_load_panel)
	save_load_panel.build(save_manager)
	save_load_panel.slot_save_requested.connect(_on_slot_save_requested)
	save_load_panel.slot_load_requested.connect(_on_slot_load_requested)
	save_load_panel.slot_delete_requested.connect(_on_slot_delete_requested)
	save_load_panel.closed.connect(_on_save_load_closed)

	eyelid_transition = EyelidTransition.new()
	eyelid_transition.name = "EyelidTransition"
	add_child(eyelid_transition)

	loading_overlay = LoadingOverlay.new()
	loading_overlay.name = "LoadingOverlay"
	add_child(loading_overlay)


func _enter_main_menu() -> void:
	if get_tree() != null:
		get_tree().paused = false
	app_state = AppState.MAIN_MENU
	_sync_focus_slowmo(true)
	if bag_input != null:
		bag_input.cancel()
	if world != null:
		world.on_focus_lost()
	if hud != null:
		hud.visible = false
		hud.close_companion_bubble()
		hud.close_dialogue_bubbles()
		hud.close_warehouse_panel()
		hud._close_npc_offer_card()
		if hud.encounter_bubble != null:
			hud.encounter_bubble.close_all()
		if hud.modal_router != null:
			hud.modal_router.close_all()
	session.clock.set_paused("menu", true)
	session.clock.set_paused("pause_menu", false)
	if creation_flow != null:
		creation_flow.visible = false
	if pause_menu != null:
		pause_menu.close_pause()
	if settings_panel != null:
		settings_panel.visible = false
	if tutorial_panel != null:
		tutorial_panel.visible = false
	if records_panel != null:
		records_panel.visible = false
	if save_load_panel != null:
		save_load_panel.visible = false
	if world != null:
		world.set_world_mode(TrailWorld.WorldMode.MENU_ATTRACT)
	if main_menu != null:
		main_menu.refresh_save_state(save_manager.get_save_summary())
		main_menu.visible = true
		main_menu.focus_default_button()
	var ja := _get_audio()
	if ja != null:
		if ja.has_method("set_music_mode"):
			ja.call("set_music_mode", "menu")
		if ja.has_method("set_region"):
			ja.call("set_region", true, false)


func _run_with_loading(subtitle: String, work: Callable) -> void:
	if _transition_busy:
		return
	_transition_busy = true
	if loading_overlay != null:
		loading_overlay.show_loading(subtitle)
	if is_inside_tree():
		await get_tree().process_frame
		await get_tree().process_frame
	work.call()
	if is_inside_tree():
		await get_tree().process_frame
	if loading_overlay != null:
		loading_overlay.hide_loading(0.36)
	_transition_busy = false


func _on_menu_start_new_life() -> void:
	_run_with_loading("正在准备十岁启程与人物画卷…", func():
		app_state = AppState.CHARACTER_CREATION
		_sync_focus_slowmo(true)
		main_menu.visible = false
		settings_panel.visible = false
		if tutorial_panel != null:
			tutorial_panel.visible = false
		if records_panel != null:
			records_panel.visible = false
		if save_load_panel != null:
			save_load_panel.visible = false
		if hud != null:
			hud.visible = false
			hud.close_companion_bubble()
			hud.close_dialogue_bubbles()
			hud.close_warehouse_panel()
			hud._close_npc_offer_card()
			if hud.encounter_bubble != null:
				hud.encounter_bubble.close_all()
			if hud.modal_router != null:
				hud.modal_router.close_all()
		session.start_new_game(-1, true)
		session.clock.set_paused("menu", true)
		world.set_world_mode(TrailWorld.WorldMode.CHARACTER_CREATE)
		creation_flow.begin_flow(session)
		var ja := _get_audio()
		if ja != null:
			if ja.has_method("reset_for_new_run"):
				ja.call("reset_for_new_run")
			if ja.has_method("set_music_mode"):
				ja.call("set_music_mode", "travel")
			if ja.has_method("set_region"):
				ja.call("set_region", true, false)
	)


func _on_menu_continue_journey() -> void:
	if not save_manager.has_any_save():
		main_menu.refresh_save_state(save_manager.get_save_summary())
		return
	main_menu.visible = false
	save_load_panel.open_panel("load", false)


func _on_menu_open_tutorial() -> void:
	main_menu.visible = false
	tutorial_panel.open_panel("main_menu", 0)


func _on_tutorial_closed() -> void:
	if app_state == AppState.MAIN_MENU:
		main_menu.visible = true
		main_menu.focus_default_button()
	elif app_state == AppState.PAUSED:
		pause_menu.open_pause(session)


func _on_menu_open_records() -> void:
	main_menu.visible = false
	if records_panel != null:
		records_panel.open_panel()


func _on_records_closed() -> void:
	if app_state == AppState.MAIN_MENU:
		main_menu.visible = true
		main_menu.focus_default_button()


func _on_ending_reached(ed: Dictionary) -> void:
	if save_manager != null and not ed.is_empty():
		save_manager.save_ending_record(ed, session.player_name if session != null else "")


func _on_menu_open_settings() -> void:
	main_menu.visible = false
	settings_panel.open_panel("main_menu", 0)


func _on_menu_quit() -> void:
	if not OS.has_feature("web"):
		get_tree().quit()


func _on_creation_childhood_picked(idx: int) -> void:
	if idx < 0 or idx >= session.childhood_current_choices.size():
		return
	var ch: Dictionary = session.childhood_current_choices[idx]
	var title := String(ch.get("text", ch.get("title", ch.get("name", "成长选择"))))
	var desc := String(ch.get("feedback", ch.get("desc", ch.get("description", ""))))
	var res := session.pick_childhood_choice(idx)
	if world != null:
		world.play_creation_choice_reaction()
	var finished := bool(res.get("finished", false))
	creation_flow.refresh_after_childhood_pick(title, desc, finished)


func _on_creation_begin_journey() -> void:
	_run_with_loading("正在铺展金黄麦田与沿途风物…", func():
		var prefs := save_manager.load_preferences()
		session.clock.set_time_scale(float(prefs.get("time_scale", 1.0)))
		creation_flow.visible = false
		_enter_gameplay(false, "十岁启程")
		_do_save("childhood_done")
	)


func enter_gameplay_for_session() -> void:
	## 供集成测试在主场景实例化后直接切入局内游玩态
	_enter_gameplay(false, "")


func _enter_gameplay(legacy_layout: bool, hint_msg: String) -> void:
	if get_tree() != null:
		get_tree().paused = false
	app_state = AppState.PLAYING
	main_menu.visible = false
	creation_flow.visible = false
	pause_menu.close_pause()
	settings_panel.visible = false
	if tutorial_panel != null:
		tutorial_panel.visible = false
	if records_panel != null:
		records_panel.visible = false
	if save_load_panel != null:
		save_load_panel.visible = false
	for pr in ["menu", "pause_menu", "user", "confess_reveal"]:
		session.clock.set_paused(pr, false)
	if session.pending_rescuer == null and session.pending_rescue_info.is_empty():
		session.clock.set_paused("death_rescue", false)
	if not session.pending_companion_retain:
		session.clock.set_paused("companion_retain", false)
	if session.phase == JourneySession.Phase.CHARACTER_CREATION or session.phase == JourneySession.Phase.CHILDHOOD:
		session.phase = JourneySession.Phase.WALKING
	world.set_world_mode(TrailWorld.WorldMode.GAMEPLAY)
	hud.visible = true
	if legacy_layout and bag_input != null:
		bag_input.settle_migrated()
	if not session.pending_rescue_info.is_empty():
		session.resolve_death_rescue_check()
	hud.refresh_all()
	var ja := _get_audio()
	if ja != null and ja.has_method("set_music_mode"):
		ja.call("set_music_mode", "travel")
	_sync_region_audio()
	if hint_msg != "":
		hud.show_save_hint(hint_msg)


func _open_pause_menu() -> void:
	if app_state != AppState.PLAYING:
		return
	app_state = AppState.PAUSED
	_sync_focus_slowmo(true)
	if bag_input != null:
		bag_input.cancel()
	if world != null:
		world.on_focus_lost()
	session.clock.set_paused("pause_menu", true)
	if hud != null:
		hud.refresh_all()
	if get_tree() != null:
		get_tree().paused = true
	pause_menu.open_pause(session)


func _resume_from_pause() -> void:
	if app_state != AppState.PAUSED:
		return
	pause_menu.close_pause()
	settings_panel.visible = false
	if tutorial_panel != null:
		tutorial_panel.visible = false
	if get_tree() != null:
		get_tree().paused = false
	session.clock.set_paused("pause_menu", false)
	app_state = AppState.PLAYING
	if hud != null:
		hud.refresh_all()


func _on_settings_closed() -> void:
	if app_state == AppState.MAIN_MENU:
		main_menu.refresh_save_state(save_manager.get_save_summary())
		main_menu.visible = true
		main_menu.focus_default_button()
	elif app_state == AppState.PAUSED:
		pause_menu.open_pause(session)


func _on_settings_continue() -> void:
	if app_state == AppState.MAIN_MENU:
		settings_panel.visible = false
		_on_menu_continue_journey()
	elif app_state == AppState.PAUSED:
		_resume_from_pause()


func _commit_safe_save_before_exit(reason: String) -> Dictionary:
	# 严格取消未完成拖拽，不提交半成品事务
	if bag_input != null:
		bag_input.cancel()
	if world != null:
		world.on_focus_lost()
	session.set_drag_paused(false)
	if session.phase == JourneySession.Phase.CHARACTER_CREATION:
		return {"ok": true, "reason": ""}
	return save_manager.save_session(session, reason)


func _on_pause_return_to_menu() -> void:
	var res := _commit_safe_save_before_exit("return_to_menu")
	if not bool(res["ok"]):
		settings_panel.visible = false
		if tutorial_panel != null:
			tutorial_panel.visible = false
		pause_menu.open_pause(session)
		pause_menu.show_save_failed_prompt(String(res.get("reason", "未知错误")), "menu")
		return
	_enter_main_menu()


func _on_pause_quit() -> void:
	var res := _commit_safe_save_before_exit("quit")
	if not bool(res["ok"]):
		settings_panel.visible = false
		if tutorial_panel != null:
			tutorial_panel.visible = false
		pause_menu.open_pause(session)
		pause_menu.show_save_failed_prompt(String(res.get("reason", "未知错误")), "quit")
		return
	if get_tree() != null:
		get_tree().paused = false
	if not OS.has_feature("web"):
		get_tree().quit()


func _connect_hud_signals() -> void:
	hud.pause_toggled.connect(func():
		session.clock.set_paused("user", not session.clock.has_pause_reason("user"))
		hud.refresh_all()
	)
	hud.speed_toggled.connect(func():
		session.clock.set_time_scale(1.0)
		session.cycle_walk_speed_tier()
		hud.refresh_all()
	)
	hud.speed_tier_selected.connect(func(tier: int):
		session.clock.set_time_scale(1.0)
		session.walk_speed_tier = clampi(tier, 0, 3)
		session.state_changed.emit()
		hud.refresh_all()
	)
	hud.save_clicked.connect(func(): _open_save_load_panel("save"))
	hud.load_clicked.connect(func(): _open_save_load_panel("load"))
	hud.settings_clicked.connect(_handle_escape_action)
	hud.restart_clicked.connect(_on_restart)
	hud.return_to_menu_clicked.connect(_enter_main_menu)
	session.ending_reached.connect(_on_ending_reached)
	hud.camera_recenter_requested.connect(func():
		if world != null:
			world.recenter_camera()
	)

	hud.childhood_picked.connect(func(idx: int):
		var res := session.pick_childhood_choice(idx)
		if bool(res.get("finished", false)):
			_do_save("childhood_done")
	)
	hud.station_rest_clicked.connect(_on_station_rest_requested)
	hud.station_hangout_clicked.connect(func(hid: String): session.station_town_hangout(hid))
	hud.station_invite_clicked.connect(func(): session.station_invite_candidate())
	hud.station_decline_clicked.connect(func(): session.station_decline_candidate())
	hud.station_leave_clicked.connect(func():
		if session != null and session.is_at_station() and session.station_type == "town" and not session.station_season_switched and eyelid_transition != null and not eyelid_transition.is_playing():
			eyelid_transition.play_rest_blink(
				func():
					if session != null and session.is_at_station():
						session.leave_station()
						_do_save("leave_station")
			)
		else:
			session.leave_station()
			_do_save("leave_station")
	)
	hud.warehouse_deposit_requested.connect(func(bag_uid: int):
		var res := session.warehouse_deposit_from_bag(bag_uid)
		if bool(res.get("ok", false)) and bag_input != null and bag_input.view != null:
			bag_input.view.bind(session.bag, true)
	)
	hud.warehouse_withdraw_requested.connect(func(wh_uid: int):
		var res := session.warehouse_withdraw_to_bag(wh_uid)
		if bool(res.get("ok", false)) and bag_input != null and bag_input.view != null:
			bag_input.view.bind(session.bag, true)
	)
	hud.warehouse_upgrade_requested.connect(func():
		session.warehouse_upgrade()
	)

	hud.chat_picked.connect(func(t: int, o: int):
		session.companion_chat(t, o)
		if session.phase == JourneySession.Phase.YEAR_END:
			session.finish_year_end_prompt()
	)
	hud.action_picked.connect(func(aid: String):
		session.companion_action(aid)
		if session.phase == JourneySession.Phase.YEAR_END and session.companion_action_used_this_year:
			session.finish_year_end_prompt()
	)
	hud.farewell_confirmed.connect(func():
		session.companion_farewell()
		if session.phase == JourneySession.Phase.YEAR_END:
			session.finish_year_end_prompt()
	)
	hud.confess_confirmed.connect(_on_confess_confirmed)

	hud.life_event_discard_reward.connect(func(idx: int):
		session.discard_pending_event_reward(idx)
	)
	hud.life_event_closed.connect(func():
		session.close_life_event()
		_do_save("life_event_done")
	)
	hud.year_end_skip_clicked.connect(func():
		session.finish_year_end_prompt()
		_do_save("year_end")
	)
	hud.companion_retain_decided.connect(func(try_retain: bool):
		session.resolve_companion_retain(try_retain)
		_do_save("companion_retain")
	)
	hud.rescuer_invite_decided.connect(func(accept: bool):
		session.resolve_rescuer_invite(accept)
		_do_save("rescue_invite")
	)
	session.death_rescue_check_requested.connect(_on_death_rescue_check_requested)


func _on_death_rescue_check_requested(death_info: Dictionary) -> void:
	if session == null:
		return
	if eyelid_transition != null and not eyelid_transition.is_playing():
		if hud != null:
			hud.close_companion_bubble()
			hud.close_dialogue_bubbles()
		var ja := _get_audio()
		if ja != null:
			_audio_vis_seq += 1
			ja.call("set_music_duck", true)
			ja.call("play_commit", "transition.death_rescue", "death_%d" % _audio_vis_seq)
		eyelid_transition.play_rest_blink(
			func():
				if session != null:
					session.resolve_death_rescue_check(death_info),
			func():
				var ja2 := _get_audio()
				if ja2 != null:
					ja2.call("set_music_duck", false)
		)
	else:
		session.resolve_death_rescue_check(death_info)


func _on_station_rest_requested() -> void:
	if session == null or not session.is_at_station() or session.station_rest_used:
		return
	if session.station_type == "town" and session.gold < session.rules.town_rest_cost:
		return
	if eyelid_transition != null:
		if eyelid_transition.is_playing():
			return
		var ja := _get_audio()
		if ja != null:
			_audio_vis_seq += 1
			ja.call("set_music_duck", true)
			ja.call("play_commit", "transition.rest", "rest_%d" % _audio_vis_seq)
		eyelid_transition.play_rest_blink(
			func():
				if session != null:
					session.station_rest(),
			func():
				var ja2 := _get_audio()
				if ja2 != null:
					ja2.call("set_music_duck", false)
		)
	else:
		session.station_rest()


func _on_confess_confirmed() -> void:
	if session == null:
		return
	if eyelid_transition != null and not eyelid_transition.is_playing():
		if hud != null:
			hud.close_companion_bubble()
			hud.close_dialogue_bubbles()
			hud.visible = false
		_sync_focus_slowmo(true)
		session.clock.set_paused("confess_reveal", true)
		var ja := _get_audio()
		if ja != null:
			_audio_vis_seq += 1
			ja.call("set_music_duck", true)
			ja.call("play_commit", "transition.confession", "confess_%d" % _audio_vis_seq)
		eyelid_transition.play_confession_reveal(
			func():
				if session != null:
					session.companion_confess()
					_do_save("confess"),
			func():
				var ja2 := _get_audio()
				if ja2 != null:
					ja2.call("set_music_duck", false)
				if session != null:
					session.clock.set_paused("confess_reveal", false)
					if session.phase == JourneySession.Phase.YEAR_END:
						session.finish_year_end_prompt()
				if hud != null:
					hud.visible = (app_state == AppState.PLAYING)
					hud.refresh_all()
		)
	else:
		session.companion_confess()
		if session.phase == JourneySession.Phase.YEAR_END:
			session.finish_year_end_prompt()


func _exit_tree() -> void:
	if get_tree() != null:
		get_tree().paused = false
	Engine.time_scale = 1.0


func _sync_focus_slowmo(immediate: bool = false) -> void:
	var want_slow := (
		app_state == AppState.PLAYING
		and session != null
		and session.phase != JourneySession.Phase.ENDED
		and session.phase != JourneySession.Phase.CHILDHOOD
		and session.phase != JourneySession.Phase.CHARACTER_CREATION
		and (eyelid_transition == null or not eyelid_transition.is_playing())
		and hud != null
		and hud.visible
		and hud.is_focus_slowmo_active()
	)
	_focus_slowmo_active = want_slow
	var target := FOCUS_SLOWMO_SCALE if want_slow else 1.0
	if immediate:
		Engine.time_scale = target
		_last_unscaled_usec = Time.get_ticks_usec()
		return
	var now_usec := Time.get_ticks_usec()
	var real_dt := 0.016 if _last_unscaled_usec <= 0 else clampf(float(now_usec - _last_unscaled_usec) / 1000000.0, 0.004, 0.1)
	_last_unscaled_usec = now_usec
	var rate := 9.0 if target < Engine.time_scale else 7.0
	Engine.time_scale = move_toward(Engine.time_scale, target, real_dt * rate)


func is_focus_slowmo_active() -> bool:
	return _focus_slowmo_active


func _physics_process(delta: float) -> void:
	if session != null and app_state == AppState.PLAYING:
		session.tick(delta)


func _process(_delta: float) -> void:
	_sync_focus_slowmo(false)
	if world != null and hud != null and app_state == AppState.PLAYING:
		hud.update_world_anchors(
			world.get_companion_screen_anchor(),
			world.get_encounter_screen_anchor(),
			world.get_player_screen_anchor()
		)
	_sync_custom_cursor()


func _sync_custom_cursor() -> void:
	if cursor_mgr == null:
		return
	if app_state != AppState.PLAYING or world == null or hud == null:
		cursor_mgr.set_mode(CustomCursorManager.Mode.DEFAULT)
		return
	if world.is_dragging_pickup():
		cursor_mgr.set_mode(CustomCursorManager.Mode.GRABBING)
		return
	var hint := hud.get_world_cursor_hint()
	if hint == "grab":
		cursor_mgr.set_mode(CustomCursorManager.Mode.GRAB)
	elif hint == "talk":
		cursor_mgr.set_mode(CustomCursorManager.Mode.TALK)
	else:
		cursor_mgr.set_mode(CustomCursorManager.Mode.DEFAULT)


func _handle_escape_action() -> bool:
	if world == null or hud == null:
		return false
	if save_load_panel != null and save_load_panel.visible:
		save_load_panel.close_panel()
		return true
	if records_panel != null and records_panel.visible:
		records_panel.close_panel()
		return true
	if tutorial_panel != null and tutorial_panel.visible:
		tutorial_panel.close_panel()
		return true
	if settings_panel != null and settings_panel.visible:
		if settings_panel.handle_escape():
			return true
	if app_state == AppState.MAIN_MENU:
		if main_menu != null and main_menu.is_confirm_open():
			main_menu.close_confirm()
			return true
		return false
	elif app_state == AppState.PAUSED:
		_resume_from_pause()
		return true
	elif app_state == AppState.PLAYING:
		if world.is_campfire_approaching():
			return true
		if hud.is_dialogue_choice_open():
			hud.cancel_dialogue_choice()
			return true
		if hud.is_companion_bubble_open():
			hud.close_companion_bubble()
			return true
		if hud.is_life_event_expanded():
			hud.collapse_life_event_bubble()
			return true
		_open_pause_menu()
		return true
	return false


func _input(event: InputEvent) -> void:
	if world == null or hud == null:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		if _handle_escape_action():
			get_viewport().set_input_as_handled()
			return

	# 非局内游玩状态彻底隔离所有世界/背包交互
	if app_state != AppState.PLAYING:
		return

	# 点击篝火走向长凳落座期间：独占演出，屏蔽一切鼠标与键盘操作（防止动画与状态互踩）
	if world.is_campfire_approaching():
		if event is InputEventMouse or event is InputEventKey:
			get_viewport().set_input_as_handled()
		return

	if bag_input != null and bag_input.input(event):
		get_viewport().set_input_as_handled()
		return

	# 1. 右键 360° 镜头拖拽进行中：持续接管移动与右键松开，避免划过 HUD 边缘时拖拽卡死
	if world.is_camera_orbiting():
		if world.handle_active_orbit_input(event):
			get_viewport().set_input_as_handled()
			return

	# 2. 左键路边物品拖拽进行中：拖到背包区域时滚轮优先执行物品平面旋转，绝不缩放世界镜头
	if world.is_dragging_pickup():
		var bag_rect := hud.get_bag_global_rect()
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN) and mb.pressed:
				if bag_rect.has_point(mb.position):
					var step := 1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1
					var prev := world.rotate_dragged_pickup_planar(step)
					hud.set_bag_drag_preview(prev, mb.position)
				get_viewport().set_input_as_handled()
				return
		if world.handle_active_drag_input(event, bag_rect):
			if world.is_dragging_pickup():
				var show_prev := event is InputEventMouse and bag_rect.has_point((event as InputEventMouse).position)
				hud.set_bag_drag_preview(world.get_dragged_pickup_preview() if show_prev else {}, (event as InputEventMouse).position)
			else:
				hud.set_bag_drag_preview({})
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if world == null or hud == null or app_state != AppState.PLAYING:
		return
	if save_load_panel != null and save_load_panel.visible:
		return
	if world.is_campfire_approaching():
		return
	# 严格分流：指针位于任何可见 HUD 面板 / UI 滚动区 / 弹窗卡片上时，禁止透传到 3D 世界镜头或路边拾取
	if event is InputEventMouse:
		var me := event as InputEventMouse
		if hud.is_mouse_over_ui(me.position):
			return
	if event is InputEventKey and hud.is_blocking_modal_open():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and hud.is_companion_bubble_open():
			if world.companion_rig == null or not world.companion_rig.is_screen_point_hit(get_viewport().get_camera_3d(), mb.position):
				hud.close_companion_bubble()
	world.handle_world_input(event, hud.get_bag_global_rect())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if bag_input != null:
			bag_input.cancel()


func _on_pickup_hover_changed(item_name: String) -> void:
	if hud != null and app_state == AppState.PLAYING:
		hud.set_hover_item_name(item_name)


func _open_save_load_panel(mode: String) -> void:
	if save_load_panel == null or app_state != AppState.PLAYING:
		return
	if bag_input != null:
		bag_input.release_held_piece()
	if world != null:
		world.on_focus_lost()
	session.clock.set_paused("save_panel", true)
	save_load_panel.open_panel(mode, true)


func _on_save_load_closed() -> void:
	if session != null:
		session.clock.set_paused("save_panel", false)
	if app_state == AppState.PAUSED and pause_menu != null:
		pause_menu.open_pause(session)
	elif app_state == AppState.MAIN_MENU and main_menu != null:
		main_menu.refresh_save_state(save_manager.get_save_summary())
		main_menu.visible = true
		main_menu.focus_default_button()


func _on_slot_save_requested(slot_id: int) -> void:
	if save_manager == null or session == null:
		return
	if bag_input != null:
		bag_input.settle_migrated()
	var res := save_manager.save_to_slot(slot_id, session, "manual")
	var slot_name := "自动存档" if slot_id <= 0 else ("存档 %d" % slot_id)
	if bool(res.get("ok", false)):
		save_load_panel.refresh_slots()
		save_load_panel.show_feedback("已保存至 %s" % slot_name, false)
		if hud != null:
			hud.show_save_hint("已存至%s" % slot_name)
	else:
		save_load_panel.show_feedback(String(res.get("reason", "存档失败")), true)


func _on_slot_load_requested(slot_id: int) -> void:
	if save_manager == null or session == null:
		return
	_run_with_loading("正在唤醒旅途记忆与行囊…", func():
		if bag_input != null:
			bag_input.cancel()
		if hud != null:
			hud.close_companion_bubble()
			hud.close_dialogue_bubbles()
			hud.close_warehouse_panel()
			hud._close_npc_offer_card()
			if hud.encounter_bubble != null:
				hud.encounter_bubble.close_all()
			if hud.modal_router != null:
				hud.modal_router.close_all()
		var load_res := save_manager.load_from_slot(slot_id, session)
		if not bool(load_res.get("ok", false)):
			save_load_panel.show_feedback(String(load_res.get("reason", "读取失败")), true)
			return
		var prefs := save_manager.load_preferences()
		session.clock.set_time_scale(float(prefs.get("time_scale", 1.0)))
		session.clock.set_paused("save_panel", false)
		save_load_panel.visible = false
		if bag_input != null and bag_input.view != null:
			bag_input.view.bind(session.bag, true)
		var slot_name := "自动存档" if slot_id <= 0 else ("存档 %d" % slot_id)
		_enter_gameplay(bool(load_res.get("legacy_layout", false)), "已读取%s" % slot_name)
	)


func _on_slot_delete_requested(slot_id: int) -> void:
	if save_manager == null:
		return
	save_manager.delete_slot(slot_id)
	var slot_name := "自动存档" if slot_id <= 0 else ("存档 %d" % slot_id)
	save_load_panel.refresh_slots()
	save_load_panel.show_feedback("已删除 %s" % slot_name, false)
	if main_menu != null:
		main_menu.refresh_save_state(save_manager.get_save_summary())


func _do_save(reason: String) -> void:
	if save_manager == null or session == null:
		return
	var res := save_manager.save_session(session, reason)
	if hud != null:
		hud.show_save_hint("已存档" if bool(res["ok"]) else "存档失败")


func _save_prefs() -> void:
	if save_manager == null or session == null:
		return
	save_manager.save_preferences({
		"time_scale": session.clock.time_scale,
	})


func _on_restart() -> void:
	bag_input.cancel()
	if hud != null and hud.modal_router != null:
		hud.modal_router.close_all()
	_on_menu_start_new_life()
