extends SceneTree
## 死亡/中途重开人生后物理背包彻底清空（含自由落体 _settling 与拖拽 held 边界）回归烟测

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
	var tmp_save := "user://test_restart_bag_save.json"
	var tmp_prefs := "user://test_restart_bag_prefs.json"
	var tmp_set := "user://test_restart_bag_set.json"
	for p in [tmp_save, tmp_prefs, tmp_set]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	var main_packed := load("res://scenes/main.tscn") as PackedScene
	var main_node := main_packed.instantiate()
	main_node.save_manager = SaveManager.new(tmp_save, tmp_prefs)
	main_node.game_settings = GameSettings.new(tmp_set)
	root.add_child(main_node)
	await _wait_frames(8)

	# 1. 进入第 1 局并向背包投放 6 件物品，令 FieldBag 处于自由落体 _settling（busy()=true 但 BagInteraction.busy=false）
	main_node.session.start_new_game(1001, false)
	while main_node.session.phase == JourneySession.Phase.CHILDHOOD:
		main_node.session.pick_childhood_choice(0)
	main_node.enter_gameplay_for_session()
	await _wait_frames(4)

	var view: PhysicalBagView = main_node.hud.backpack_panel.plane_canvas
	var panel: BackpackPanel = main_node.hud.backpack_panel
	for iid in ["W01", "W02", "M01", "M02"]:
		var inst: Dictionary = main_node.session.bag.make_instance_dict(iid)
		inst["position_px"] = [view.bag.inner.x * 0.5, -12.0]
		inst["rotation_rad"] = 0.0
		main_node.session.bag.instances.append(inst)
		view.drop_freefall(iid, int(inst["uid"]), 0.0)
		await _wait_frames(3)

	_check(main_node.session.bag.instances.size() == 4 and view.bag.bodies.size() == 4, "第 1 局背包已投入 4 件物理物品（model=%d, bodies=%d）" % [main_node.session.bag.instances.size(), view.bag.bodies.size()])
	_check(view.bag.busy() and not main_node.bag_input.busy, "复现现场：FieldBag 正处于自由落体结算 busy=true 且 BagInteraction.busy=false")

	# 2. 触发死亡结局并点击「开启新的人生旅途」（_on_restart -> 建档 -> 童年 -> 进入新局）
	main_node.session.survival["thirst"] = 0.0
	main_node.session.zero_years["thirst"] = 5
	main_node.session.phase = JourneySession.Phase.ENDED
	main_node._on_restart()
	await _wait_frames(6)

	_check(main_node.session.bag.instances.is_empty(), "死亡重开后逻辑背包 instances 已清空")
	_check(view.bag.bodies.is_empty(), "死亡重开后物理背包刚体 bodies 已彻底清空（无上局残留）")
	_check(not view.bag.busy(), "死亡重开后 FieldBag 不再处于 busy/settling 状态")
	_check(view._loaded, "死亡重开后 PhysicalBagView._loaded 保持为 true")

	# 走完建档与童年进入第 2 局
	main_node.creation_flow._on_begin_childhood_pressed()
	while main_node.session.phase == JourneySession.Phase.CHILDHOOD:
		main_node._on_creation_childhood_picked(0)
	main_node._on_creation_begin_journey()
	await _wait_frames(8)

	_check(main_node.session.bag.instances.is_empty() and view.bag.bodies.is_empty(), "第 2 局踏上麦田路后物理背包依旧彻底为空")
	_check(panel._notice == "", "新局背包底部无「部分素材缺失」误报提示（当前='%s'）" % panel._notice)

	# 3. 边界用例：新局拾取 1 件物品后，正在鼠标抓起拖拽（held != null）途中直接重开
	var new_inst: Dictionary = main_node.session.bag.make_instance_dict("W01")
	new_inst["position_px"] = [view.bag.inner.x * 0.5, view.bag.inner.y * 0.5]
	new_inst["rotation_rad"] = 0.0
	main_node.session.bag.instances.append(new_inst)
	view.bind(main_node.session.bag, true)
	await _wait_frames(3)
	_check(view.bag.bodies.size() == 1, "第 2 局新物可正常加载进物理背包")
	var grabbed := view.bag.grab(view.bag.bodies[0].position)
	_check(grabbed and view.bag.held != null, "模拟拖拽中 held != null")

	main_node._on_restart()
	await _wait_frames(4)
	_check(view.bag.held == null and not view.bag.busy() and view.bag.bodies.is_empty(), "拖拽途中强制重开同样清空 held 与全部刚体")

	for p in [tmp_save, tmp_prefs, tmp_set]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	print("RESTART_BAG_CLEANUP_SMOKE: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame
