extends "res://tests/field_visit_smoke.gd"
## 正式 main.tscn 输入、转移与存读档。所有写入都在一次性工程目录内。
var s: JourneySession
var view: PhysicalBagView
var ui: GameHud
var driver: BagInteraction
var manager: SaveManager
var checks := 0


func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", msg)


func _idle() -> void:
	for i in 1250:
		await physics_frame
		if not driver.busy:
			break
	await _frames(2)
	check(not driver.busy and not s.clock.has_pause_reason("bag_physics"), "解锁输入和时间")
	check(view.bag.bodies.size() == s.bag.placed().size() and not view.bag.has_penetration(), "画面无重叠且实例数量一致")
	check(BagLayout.valid(s.bag.bag_id, s.bag.placed()), "合法边界")
	for node in view.bag.bodies:
		var item := s.bag.find_instance_by_uid(node.uid)
		check(not item.is_empty() and node.spec.item_id == item.item_id and node.transform.is_equal_approx(BagLayout.pose(item)), "逐件姿态一致")


func _set_bag(id: String, items: Array = []) -> void:
	s.bag.reset_as_bag(id)
	for key in items:
		check(s.bag.try_add_item(key).ok, "准备测试物品 " + key)
	InventoryCraftSystem.sync_bag_slot_mirror(s)
	s.state_changed.emit()
	await _frames(4)


func _one_road(id: String) -> Dictionary:
	var z := driver.world.visual_z - 2.7
	ctrl.reset(3345, z, false)
	ctrl.spawn_pickup(id, z, true)
	var entry := find_item(id)
	var x := RoadStreamer.get_road_x(z) - 0.87
	entry.node.position = Vector3(x, RoadStreamer.get_terrain_height(x, z), z)
	entry.origin = entry.node.position
	await _frames(3)
	return entry


func _inputs() -> void:
	var water := find_item("W01")
	var start := aim(water)
	click(start, true)
	var drop := view.screen_point(Vector2(220, 95))
	motion(drop, true)
	check(view.preview_id == "W01" and not water.node.visible, "同 ID 透明图接替三维水壶")
	click(drop, false)
	check(driver.busy and s.bag.is_empty() and not manager.save_session(s).ok, "操作中不提前装入或保存")
	screen.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not driver.busy and s.bag.is_empty() and water.node.visible and water.node.position == water.origin, "失焦回到地面")
	click(start, true)
	click(start, false)
	await _frames(14)
	check(driver.busy and not water.node.visible and s.bag.is_empty(), "点击后真实悬空下落")
	click(start, true)
	click(start, false)
	await _idle()
	check(s.bag.count_item("W01") == 1 and find_item("W01").is_empty(), "重复点击仅收一件")
	var body: FieldPiece = view.bag.bodies[0]
	var hit := view.screen_point(body.position)
	var target := view.screen_point(Vector2(70, 110))
	var snapshot := s.bag.to_dict()
	var zoom := driver.world.camera_rig.target_distance
	click(hit, true)
	motion(target, true)
	click(target, true, MOUSE_BUTTON_WHEEL_UP)
	await _frames(24)
	check(view.bag.held == body and body.position.distance_to(BagLayout.pose(s.bag.instances[0]).origin) > 40 and absf(body.rotation) > 0.1, "抓取和旋转")
	check(driver.world.camera_rig.target_distance == zoom, "滚轮仅用于物件")
	var esc := InputEventKey.new()
	esc.pressed = true
	esc.keycode = KEY_ESCAPE
	root.push_input(esc)
	click(target, false)
	check(not driver.busy and s.bag.to_dict() == snapshot, "取消整理保留原姿态")
	click(hit, true)
	motion(target, true)
	await _frames(24)
	click(target, false)
	await _idle()
	check(s.bag.to_dict() != snapshot and s.clock.has_pause_reason("user"), "摆放已保存且保留用户暂停")
	# 用真实 UI 按钮使用物品，验证命中的是当前 UID。
	var row := ui.backpack_panel.list_box.get_child(0)
	var button := row.get_child(row.get_child_count() - 1) as Button
	s.survival.thirst = 30.0
	var pos := button.get_global_rect().get_center()
	motion(pos)
	click(pos, true)
	click(pos, false)
	await _idle()
	check(s.bag.is_empty() and s.survival.thirst > 30.0, "行囊服用按钮消耗一件")


func _five() -> void:
	await _set_bag("E10")
	var keys := ["M02", "W02", "W01", "P09", "M01"]
	var columns := [0.22, 0.22, 0.78, 0.45, 0.55]
	for i in keys.size():
		var entry := await _one_road(keys[i])
		var target := view.screen_point(Vector2(view.bag.inner.x * columns[i], 74))
		click(aim(entry), true)
		motion(target, true)
		if i == 4:
			await _frames(2)
			await _shot("transfer")
		click(target, false)
		check(driver.busy, "开始投放 " + keys[i])
		await _idle()
		check(s.bag.count_item(keys[i]) == 1 and ctrl.active_pickups.is_empty(), "仅收一次 " + keys[i])
	check(view.bag.bodies.size() == 5, "五个样件混放")
	await _shot("stack")
	var before := s.bag.to_dict()
	check(manager.save_session(s).ok, "允许保存稳定布局")
	var restored := JourneySession.new()
	check(manager.load_session(restored).ok and restored.bag.instances.size() == before.instances.size(), "v4 文件往返")
	for item in before.instances:
		var copy := restored.bag.find_instance_by_uid(item.uid)
		check(not copy.is_empty() and item.item_id == copy.item_id and BagLayout.pose(item).is_equal_approx(BagLayout.pose(copy)), "续档姿态 " + item.item_id)
	var poses := view.bag.poses()
	poses[1] = poses[2]
	check(not s.bag.accept_poses(poses) and before == s.bag.to_dict(), "重叠布局原子拒绝")
	s.bag.bag_durability = 0
	var extra := await _one_road("W02")
	click(aim(extra), true)
	click(aim(extra), false)
	check(not driver.busy and extra.node.visible and s.bag.instances.size() == 5, "坏包不吞来源")
	s.survival.hunger = 10.0
	var direct := InputEventMouseButton.new()
	direct.button_index = MOUSE_BUTTON_LEFT
	direct.position = root.get_final_transform() * aim(extra)
	direct.global_position = direct.position
	direct.shift_pressed = true
	direct.pressed = true
	root.push_input(direct)
	direct.pressed = false
	root.push_input(direct)
	check(ctrl.active_pickups.is_empty() and s.survival.hunger > 10 and s.bag.instances.size() == 5, "坏包仍允许直接食用")


func _tools() -> void:
	await _set_bag("E09")
	var entry := await _one_road("NODE_C")
	var hit := aim(entry)
	click(hit, true)
	click(hit, false)
	check(entry.node.visible and not driver.busy, "无工具不可采集")
	s.equipment.tool = {"item_id":"T05", "durability":3, "max_durability":8}
	click(hit, true)
	click(hit, false)
	check(driver.busy and entry.node.has_meta("harvest"), "工具节点暂存本次产物")
	await _frames(95)
	driver.cancel()
	check(s.bag.is_empty() and entry.node.visible and int(s.equipment.tool.durability) == 3, "采集中途取消完整回退")
	click(hit, true)
	click(hit, false)
	await _idle()
	check(s.bag.count_item("M09") == 2 and int(s.equipment.tool.durability) == 2 and ctrl.active_pickups.is_empty(), "采集两件只扣一次耐久")
	await _set_bag("E09", ["E11"])
	var old := s.bag.to_dict()
	var bulky := await _one_road("E11")
	# 用超大折叠包做满包测试，直接发送与拾取器相同的请求。
	driver.pickup("E11", bulky.node, false, 0)
	await _idle()
	check(bulky.node.visible and old == s.bag.to_dict(), "满包回滚包含原姿态和 uid")


func _station() -> void:
	s.phase = JourneySession.Phase.STATION
	s.station_type = "town"
	s.gold = 100
	s.player_stats.knowledge = 60
	s.station_market_stock = {"W01":4, "E10":1, "E11":1}
	await _set_bag("E09")
	s.modal_requested.emit("town", {"age": s.age})
	ui.station_buy_clicked.emit("W01")
	check(driver.busy and s.gold == 100 and s.station_market_stock.W01 == 4, "商品未落稳不扣款")
	driver.cancel()
	check(s.bag.is_empty() and s.gold == 100 and s.station_market_stock.W01 == 4, "取消买入")
	ui.station_buy_clicked.emit("W01")
	await _idle()
	check(s.bag.count_item("W01") == 1 and s.gold == 98 and s.station_market_stock.W01 == 3, "商品落稳仅扣一次")
	ui.sell_instance_requested.emit(1)
	await _idle()
	check(s.bag.is_empty() and s.gold == 99, "出售后物件移出")
	s.bag.bag_durability = 4
	InventoryCraftSystem.sync_bag_slot_mirror(s)
	ui.station_buy_clicked.emit("E11")
	await _idle()
	check(s.bag.bag_id == "E11" and s.bag.find_first_instance("E09").get("durability") == 4 and s.gold == 77, "购买大包保留旧包耐久")
	await _shot("exchange")
	ui.equip_instance_requested.emit(int(s.bag.instances[0].uid))
	await _idle()
	check(s.bag.bag_id == "E09" and s.bag.bag_durability == 4 and s.bag.count_item("E11") == 1, "再换回原包")
	await _set_bag("E09", ["M01","M01","M02"])
	var old := s.bag.to_dict()
	ui.craft_requested.emit("rec_C01")
	check(driver.busy and s.bag.to_dict() == old, "制作等待成品")
	driver.cancel()
	check(s.bag.to_dict() == old, "取消制作不扣原材料")
	ui.craft_requested.emit("rec_C01")
	await _idle()
	check(s.bag.count_item("C01") == 1 and s.bag.count_item("M01") == 0, "真实制作与扣材")
	await _set_bag("E09")
	var item := s.bag.try_add_item("E07", 3)
	s.state_changed.emit()
	ui.equip_instance_requested.emit(int(item.instance.uid))
	await _idle()
	check(s.bag.is_empty() and s.equipment.get("shoes",{}).get("durability") == 3, "穿戴保留剩余耐久")
	ui.unequip_slot_requested.emit("shoes")
	await _idle()
	check(s.bag.find_first_instance("E07").get("durability") == 3 and not s.equipment.has("shoes"), "卸下再入包")
	s.bag.instances[0].durability = 0
	ui.dismantle_instance_requested.emit(int(s.bag.instances[0].uid))
	await _idle()
	check(s.bag.count_item("E07") == 0 and s.bag.count_item(ItemsCatalog.get_item("E07").dis_id) > 0, "拆解产物回到包中")
	s.modal_closed.emit()


func _npc_and_event() -> void:
	await _set_bag("E09", ["M02"])
	s.companion = NpcModel.generate("trial", s.age, s.player_stats, "knowledge", s.rules, s.rng)
	s.companion.bag.reset_as_bag()
	s.companion_action_used_this_year = false
	ui.gift_picked.emit(1)
	check(driver.busy and s.bag.count_item("M02") == 1 and not s.companion_action_used_this_year, "旅伴未收下前保留礼物和互动机会")
	await _idle()
	check(s.bag.is_empty() and s.companion.bag.count_item("M02") == 1 and s.companion_action_used_this_year, "旅伴独立物理结算")
	s.companion_action_used_this_year = false
	s.companion.bag.reset_as_bag()
	s.companion.bag.try_add_item("W01", -1, false, true)
	var rng := RandomNumberGenerator.new()
	rng.state = s.rng.state
	var agree := rng.randf() < Validators.get_take_item_agree_probability(s.companion)
	ui.take_item_picked.emit(1)
	await _idle()
	check(s.rng.state == rng.state and s.companion_action_used_this_year, "分享结算仅使用一次随机数和名额")
	check(s.bag.count_item("W01") == int(agree) and s.companion.bag.count_item("W01") == int(not agree), "分享来源唯一")
	s.companion = null
	s.phase = JourneySession.Phase.LIFE_EVENT
	s.station_type = ""
	await _set_bag("E09")
	s.active_event = {"id":"test", "title":"沿途发现", "options":[{"label":"收下","result_type":"certain","outcomes":[{"rewards":[{"item_id":"M02","qty":1}]}]}]}
	s.modal_requested.emit("life_event", {"event":s.active_event})
	ui.life_event_option_picked.emit(0)
	check(s.pending_event_rewards == ["M02"] and s.bag.is_empty(), "奖励试放前保留来源")
	driver.cancel()
	check(s.pending_event_rewards == ["M02"] and s.bag.is_empty(), "取消后仍可领取")
	var restored := JourneySession.new()
	check(manager.save_session(s).ok and manager.load_session(restored).ok, "待领取事件存读档")
	check(not restored.resolve_life_event_option(0).ok and restored.pending_event_rewards == ["M02"] and restored.bag.is_empty(), "读档不重复发放事件奖励")
	ui.life_event_claim_reward.emit(0, false)
	await _idle()
	check(s.pending_event_rewards.is_empty() and s.bag.count_item("M02") == 1, "领取只结算一次")
	check(not s.claim_pending_event_reward(0).ok and not s.resolve_life_event_option(0).ok, "领取完毕后禁止重入")


func _migration() -> void:
	var model := PhysicalBagContainer.new()
	model.reset_as_bag("E09",15)
	for key in ["M01", "M02", "W03", "W01", "P10", "W08"]:
		model.instances.append(model.make_instance_dict(key))
	var legacy := model.to_dict()
	legacy.erase("layout_version")
	s.bag.from_dict(legacy)
	s.state_changed.emit()
	driver.settle_migrated()
	await _idle()
	check(not s.bag.needs_recovery() and s.bag.instances.size() == 6 and s.bag.bag_durability == 15, "旧档六件与耐久全部恢复")
	await _shot("migrated")
	var extra := model.make_instance_dict("E11", 17)
	legacy.instances.append(extra)
	legacy.instances.append(model.make_instance_dict("E11", 14))
	model.from_dict(legacy)
	check(model.needs_recovery() and model.instances.size() == 8 and not model.can_fit_item("W02"), "超量旧档保留物品且不开放额外容量")
	var full := model.to_dict()
	var check_model := PhysicalBagContainer.new()
	check_model.from_dict(full)
	check(check_model.to_dict() == full, "待处理状态不丢失")


func _catalog() -> void:
	# 与主场景奖励按钮走同一信号，包含制作物和装备，不扩充地图生成池。
	s.phase = JourneySession.Phase.LIFE_EVENT
	ui.modal_router.close_all()
	for id in ItemsCatalog.get_all_items():
		await _set_bag("E09")
		s.pending_event_rewards.assign([id])
		ui.life_event_claim_reward.emit(0, false)
		await _idle()
		check(s.bag.count_item(id) == 1 and s.pending_event_rewards.is_empty(), "逐件收入 " + id)
	print("BAG CATALOG | items=", ItemsCatalog.get_all_items().size())


func _run() -> void:
	var small := "--small" in OS.get_cmdline_user_args()
	root.size = Vector2i(1280,720) if small else Vector2i(1920,1080)
	path = "res://.dsh-tmp/bag_integration/" + ("720/" if small else "1080/")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	manager = SaveManager.new(path + "test.json", path + "prefs.json")
	manager.delete_save()
	screen = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	screen.save_manager = manager
	root.add_child(screen)
	current_scene = screen
	s = screen.session
	ui = screen.hud
	ctrl = screen.world.pickup_ctrl
	driver = screen.bag_input
	view = driver.view
	s.start_new_game(2297)
	for i in 5:
		s.pick_childhood_choice(0)
	screen.enter_gameplay_for_session()
	s.clock.set_time_scale(1.0)
	await _frames(118)
	s.clock.set_paused("user", true)
	await _frames(3)
	await _inputs()
	await _five()
	await _migration()
	if not small:
		await _tools()
		await _station()
		await _npc_and_event()
	if "--catalog" in OS.get_cmdline_user_args():
		await _catalog()
	screen.queue_free()
	await _frames(3)
	print("BAG INTEGRATION | checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
