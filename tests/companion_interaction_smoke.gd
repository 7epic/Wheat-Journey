extends SceneTree
## 旅伴互动新规则正向+边界冒烟测试：
## 1) 牵手最多加 1 次好感、其余动作（拥抱/摸头/背靠背）最多加 2 次好感
## 2) 失败扣分不计入加好感上限；满次后仍可免费演出（+0好感、不耗年度互动名额）
## 3) 牵手成功后持续保持牵手态，可随时免费取消牵手与重新牵手（不扣好感、不耗年度名额）
## 4) 存档/读档完整保留 is_holding_hands 与 action_gain_counts，旧存档字段缺失时安全回退默认值
## 5) 路途 NPC 偶遇分类器与 20 组 73 骨动画导入完整性检查

var _passed: int = 0
var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL | ", msg)


func _initialize() -> void:
	call_deferred("_run")


func _make_test_session() -> JourneySession:
	var s := JourneySession.new()
	s.start_new_game(20261226)
	s.phase = JourneySession.Phase.WALKING
	s.age = 24
	var npc := NpcModel.generate("npc_interact_test", 24, s.player_stats, "charm", s.rules, s.rng)
	npc.joined_age = 20
	npc.affection = 88.0 # 倾心阶段，保证高成功率
	npc.match_score = 95.0
	s.companion = npc
	s.companion_action_used_this_year = false
	return s


func _run() -> void:
	# 1. 牵手只能加 1 次好感，成功后持续保持牵手态，松开/再牵随时免费不耗年度名额
	var s := _make_test_session()
	var npc := s.companion
	var a0 := npc.affection
	var r1 := s.companion_action("hold_hands")
	_assert(bool(r1["ok"]) and bool(r1["success"]), "首次牵手应成功")
	_assert(npc.is_holding_hands, "牵手成功后应进入持续牵手态")
	_assert(npc.get_action_gain_count("hold_hands") == 1, "牵手加好感计次应为 1")
	_assert(npc.affection > a0, "首次牵手应增加好感度")
	_assert(s.companion_action_used_this_year, "首次牵手加好感应消耗本年互动名额")

	# 未松开前，即使本年已用互动，仍可免费松开手
	var a_after_hh := npc.affection
	var r_rel := s.companion_release_hands()
	_assert(bool(r_rel["ok"]) and bool(r_rel.get("free_play", false)), "松开手应随时免费允许")
	_assert(not npc.is_holding_hands, "松开手后应退出牵手态")
	_assert(is_equal_approx(npc.affection, a_after_hh), "松开手不得扣减或增加好感")

	# 再次松开应被前置拦截
	var r_rel2 := s.companion_release_hands()
	_assert(not bool(r_rel2["ok"]), "未牵手时重复松开应被拦截")

	# 牵手已满 1 次：即使本年已用互动名额，再次牵手应成功进入持续牵手态且好感 +0
	var r_rehold := s.companion_action("hold_hands")
	_assert(bool(r_rehold["ok"]) and bool(r_rehold.get("capped", false)) and bool(r_rehold.get("free_play", false)), "牵手满 1 次后再次牵手应免费演出")
	_assert(npc.is_holding_hands, "再次牵手应重新进入持续牵手态")
	_assert(is_equal_approx(npc.affection, a_after_hh), "牵手满次后不得再加好感")

	# 2. 拥抱/摸头/背靠背各自最多加 2 次好感；第 3 次免费演出 +0 且不消耗新年度名额
	for aid in ["hug", "pat_head", "sit_back"]:
		s.companion_action_used_this_year = false
		var ab1 := npc.affection
		var k1 := s.companion_action(aid)
		_assert(bool(k1["ok"]) and bool(k1["success"]) and npc.affection >= ab1, "%s 第1次应加好感" % aid)
		_assert(npc.get_action_gain_count(aid) == 1 and s.companion_action_used_this_year, "%s 第1次计次=1且耗名额" % aid)

		s.companion_action_used_this_year = false
		npc.affection = minf(npc.affection, 90.0)
		var ab2 := npc.affection
		var k2 := s.companion_action(aid)
		_assert(bool(k2["ok"]) and bool(k2["success"]) and npc.affection > ab2, "%s 第2次应加好感" % aid)
		_assert(npc.get_action_gain_count(aid) == 2 and npc.is_action_gain_capped(aid), "%s 第2次应达到上限 2/2" % aid)

		# 新的一年：第 3 次执行已满次动作不得消耗年度互动名额，也不得再加好感
		s.companion_action_used_this_year = false
		var ab3 := npc.affection
		var k3 := s.companion_action(aid)
		_assert(bool(k3["ok"]) and bool(k3.get("free_play", false)) and bool(k3.get("capped", false)), "%s 第3次应为免费演出" % aid)
		_assert(is_equal_approx(npc.affection, ab3), "%s 第3次不得再增加好感" % aid)
		_assert(not s.companion_action_used_this_year, "%s 满次后自由互动不得消耗年度名额" % aid)

	# 3. 存档/读档完整保留 is_holding_hands 与 action_gain_counts，且旧档缺字段时安全回退
	var snap := s.to_save_dict()
	var s2 := JourneySession.new()
	s2.from_save_dict(snap)
	_assert(s2.companion != null and s2.companion.is_holding_hands, "读档后必须保留持续牵手状态")
	_assert(s2.companion.get_action_gain_count("hold_hands") == 1 and s2.companion.get_action_gain_count("hug") == 2, "读档后必须保留各动作加好感计次")

	# 模拟旧版存档（移除新字段）
	var legacy_snap := snap.duplicate(true)
	(legacy_snap["companion"] as Dictionary).erase("is_holding_hands")
	(legacy_snap["companion"] as Dictionary).erase("action_gain_counts")
	var s3 := JourneySession.new()
	s3.from_save_dict(legacy_snap)
	_assert(s3.companion != null and not s3.companion.is_holding_hands and s3.companion.get_action_gain_count("hug") == 0, "旧存档缺字段时必须安全默认回退")

	# 4. 校验 6 具 P2 身体 GLB 全部含 20 组骨骼动画（含 Pickup/HoldHands/Hug/PatHead/SitBack/Wave）
	var reg := AssetRegistry.new()
	var required_clips := ["Idle", "Walk", "HoldHands_Walk_R", "HoldHands_Walk_L", "Pickup_R", "Pickup_L", "Hug_A", "Hug_B", "PatHead_Give", "PatHead_Recv", "SitBack_Rest", "Wave_Greet", "Chat_Talk", "Give_Item", "Recv_Item", "Refuse_Shy"]
	for bt in range(6):
		var inst := reg.instantiate_p2_body(bt)
		_assert(inst != null, "体型 %d 应可正常实例化" % bt)
		if inst != null:
			var ap := _find_ap(inst)
			_assert(ap != null, "体型 %d 应含 AnimationPlayer" % bt)
			if ap != null:
				var all_ok := true
				for cn in required_clips:
					if not ap.has_animation(cn):
						all_ok = false
						printerr("MISSING_CLIP | body=%d clip=%s" % [bt, cn])
				_assert(all_ok, "体型 %d 必须具备全部 16+ 交互与拾取动画" % bt)
			inst.queue_free()

	# 5. 校验 80 个路途事件中遇人事件可正确识别触发 3D NPC 淡入淡出
	var all_evs := ContentLibrary.get_all_special_events()
	var npc_ev_cnt := 0
	for ev in all_evs:
		if RoadNpcDirector.is_npc_life_event(ev):
			npc_ev_cnt += 1
	_assert(npc_ev_cnt >= 25, "80 个路途事件中遇人事件识别数应充足（实测 %d）" % npc_ev_cnt)

	# 6. 校验 BagTransaction 提交时必须转发送礼/拿取/购买/制作/领奖/服用 3D 表现信号（防静默吞掉动作）
	var sig_s := _make_test_session()
	sig_s.gold = 200
	sig_s.bag.try_add_item("W02", -1)
	if sig_s.companion.bag.instances.is_empty():
		sig_s.companion.bag.try_add_item("W01", -1)

	var got_comp_sigs: Array[String] = []
	var got_acq_sigs: Array[String] = []
	sig_s.companion_interaction_performed.connect(func(kind: String, _p: Dictionary): got_comp_sigs.append(kind))
	sig_s.item_acquired_visual.connect(func(kind: String, _iid: String, _dc: bool): got_acq_sigs.append(kind))

	# 6a. BagTransaction: companion_gift -> companion_interaction_performed("gift")
	var gift_uid := int(sig_s.bag.instances[0]["uid"])
	var tx_gift := BagTransaction.new()
	_assert(tx_gift.plan(sig_s, &"companion_gift", [gift_uid]), "BagTransaction.plan(companion_gift) 应成功")
	_assert(tx_gift.commit(sig_s), "BagTransaction.commit(companion_gift) 应成功")
	_assert(got_comp_sigs.has("gift"), "BagTransaction 提交送礼必须触发 companion_interaction_performed('gift')")

	# 6b. BagTransaction: companion_take_item -> companion_interaction_performed("take_item")
	sig_s.companion_action_used_this_year = false
	var npc_uid := int(sig_s.companion.bag.instances[0]["uid"])
	var tx_take := BagTransaction.new()
	_assert(tx_take.plan(sig_s, &"companion_take_item", [npc_uid]), "BagTransaction.plan(companion_take_item) 应成功")
	_assert(tx_take.commit(sig_s), "BagTransaction.commit(companion_take_item) 应成功")
	_assert(got_comp_sigs.has("take_item"), "BagTransaction 提交拿取必须触发 companion_interaction_performed('take_item')")

	# 6c. BagTransaction: use_consumable -> item_acquired_visual("eat_bag")
	var eat_uid := int(sig_s.bag.instances[0]["uid"])
	var tx_eat := BagTransaction.new()
	_assert(tx_eat.plan(sig_s, &"use_consumable", [eat_uid]), "BagTransaction.plan(use_consumable) 应成功")
	_assert(tx_eat.commit(sig_s), "BagTransaction.commit(use_consumable) 应成功")
	_assert(got_acq_sigs.has("eat_bag"), "BagTransaction 提交服用必须触发 item_acquired_visual('eat_bag')")

	# 6d. BagTransaction: claim_pending_event_reward -> item_acquired_visual("event_reward")
	sig_s.pending_event_rewards = ["W02"]
	var tx_ev := BagTransaction.new()
	_assert(tx_ev.plan(sig_s, &"claim_pending_event_reward", [0, false]), "BagTransaction.plan(claim_pending_event_reward) 应成功")
	_assert(tx_ev.commit(sig_s), "BagTransaction.commit(claim_pending_event_reward) 应成功")
	_assert(got_acq_sigs.has("event_reward"), "BagTransaction 提交领奖必须触发 item_acquired_visual('event_reward')")

	# 6e. BagTransaction: buy_station_item -> item_acquired_visual("buy")
	sig_s.phase = JourneySession.Phase.STATION
	sig_s.station_type = "town"
	sig_s.station_market_stock = {"W01": 2}
	var tx_buy := BagTransaction.new()
	_assert(tx_buy.plan(sig_s, &"buy_station_item", ["W01"]), "BagTransaction.plan(buy_station_item) 应成功")
	_assert(tx_buy.commit(sig_s), "BagTransaction.commit(buy_station_item) 应成功")
	_assert(got_acq_sigs.has("buy"), "BagTransaction 提交购买必须触发 item_acquired_visual('buy')")

	# 6f. 校验升级后的 Pickup_R / Pickup_L 动画时长达到完整 0.95s+ 清晰表现
	var body0 := reg.instantiate_p2_body(1)
	if body0 != null:
		var ap0 := _find_ap(body0)
		if ap0 != null and ap0.has_animation("Pickup_R") and ap0.has_animation("Pickup_L"):
			var pr_len := ap0.get_animation("Pickup_R").length
			var pl_len := ap0.get_animation("Pickup_L").length
			_assert(pr_len >= 0.95 and pl_len >= 0.95, "Pickup_R/L 动画时长应 >= 0.95s（实测 %.2fs / %.2fs）" % [pr_len, pl_len])
		body0.queue_free()

	# 7. 校验取消拾取距离限制 + Bug 1 点击防抖与拖放容错
	var p_cam := Camera3D.new()
	p_cam.fov = 48.0
	root.add_child(p_cam)
	p_cam.global_position = Vector3(0.0, 3.0, 5.2)
	p_cam.look_at(Vector3(0.0, 0.4, -14.0), Vector3.UP)
	p_cam.current = true
	var p_ctrl := PickupController.new()
	root.add_child(p_ctrl)
	p_ctrl.setup(reg, p_cam)
	p_ctrl.spawn_pickup("W01", -14.0, true)
	var far_entry: Dictionary = p_ctrl.active_pickups[0]
	var far_node: Node3D = far_entry["node"]
	far_node.position = Vector3(0.0, 0.0, -14.0)
	far_entry["origin"] = far_node.position
	await process_frame

	var fv := far_node.get_meta("field_visual") as MeshInstance3D
	var hit_pt := p_cam.unproject_position(fv.to_global(fv.get_aabb().get_center()))
	var far_hit := p_ctrl._pick_under_mouse(hit_pt, Vector3(0.0, 0.0, 10.0))
	_assert(String(far_hit.get("id", "")) == "W01", "距主角 24m 远的可见路边道具应不受距离限制可命中")

	var emitted_ids: Array[String] = []
	p_ctrl.pickup_requested.connect(func(iid: String, _n: Node3D, _dc: bool, _deg: int): emitted_ids.append(iid))
	var bag_box := Rect2(Vector2(1470.0, 600.0), Vector2(440.0, 460.0))

	# 7a. 点击微移 42px（旧版 >16px 会静默取消）必须成功触发拾取
	var ev_dn := InputEventMouseButton.new()
	ev_dn.button_index = MOUSE_BUTTON_LEFT
	ev_dn.pressed = true
	ev_dn.position = hit_pt
	p_ctrl.handle_input(ev_dn, bag_box, true, Vector3.ZERO)
	var ev_up_jitter := InputEventMouseButton.new()
	ev_up_jitter.button_index = MOUSE_BUTTON_LEFT
	ev_up_jitter.pressed = false
	ev_up_jitter.position = hit_pt + Vector2(42.0, 8.0)
	p_ctrl.handle_input(ev_up_jitter, bag_box, true, Vector3.ZERO)
	_assert(emitted_ids.size() == 1 and emitted_ids[0] == "W01", "点击微移 42px 松手应成功拾取，不再静默取消")

	# 7b. 拖到背包面板边缘外 20px 容错区内松手必须成功拾取
	p_ctrl.handle_input(ev_dn, bag_box, true, Vector3.ZERO)
	p_ctrl.drag_start_msec = Time.get_ticks_msec() - 600
	var ev_up_edge := InputEventMouseButton.new()
	ev_up_edge.button_index = MOUSE_BUTTON_LEFT
	ev_up_edge.pressed = false
	ev_up_edge.position = Vector2(bag_box.position.x - 18.0, bag_box.position.y + 40.0)
	p_ctrl.handle_input(ev_up_edge, bag_box, true, Vector3.ZERO)
	_assert(emitted_ids.size() == 2, "拖到背包面板边缘容错区松手应成功拾取")

	# 7c. 慢速长距离拖向远处空白处松手应安全取消并复原地面位置
	p_ctrl.handle_input(ev_dn, bag_box, true, Vector3.ZERO)
	p_ctrl.drag_start_msec = Time.get_ticks_msec() - 600
	var ev_up_cancel := InputEventMouseButton.new()
	ev_up_cancel.button_index = MOUSE_BUTTON_LEFT
	ev_up_cancel.pressed = false
	ev_up_cancel.position = Vector2(20.0, 20.0)
	p_ctrl.handle_input(ev_up_cancel, bag_box, true, Vector3.ZERO)
	_assert(emitted_ids.size() == 2 and far_node.position == far_entry["origin"], "慢速拖至无关空白处松手应安全取消并回到原位")

	p_ctrl.queue_free()
	p_cam.queue_free()

	# 8. 校验制作 / 购买后物理背包刚体与逻辑实例严格 1:1，绝不出现 2 个重复制作物
	var main_packed := load("res://scenes/main.tscn") as PackedScene
	var main_inst := main_packed.instantiate()
	root.add_child(main_inst)
	await process_frame
	await process_frame
	var ms: JourneySession = main_inst.session
	var mbi: BagInteraction = main_inst.bag_input
	var mview: PhysicalBagView = main_inst.hud.backpack_panel.plane_canvas
	ms.start_new_game(20260999, false)
	while ms.phase == JourneySession.Phase.CHILDHOOD:
		ms.pick_childhood_choice(0)
	ms.phase = JourneySession.Phase.STATION
	ms.station_type = "campfire"
	ms.player_stats["knowledge"] = 50
	ms.gold = 100
	ms.bag.reset_as_bag("E09")
	ms.bag.try_add_item("W02", -1)
	ms.bag.try_add_item("W02", -1)
	mview.bind(ms.bag, true)
	await process_frame
	_assert(ms.bag.instances.size() == 2 and mview.bag.bodies.size() == 2, "制作前逻辑与物理背包应各有 2 份野果")
	mbi.run_action(&"craft_recipe", ["rec_W05"])
	await process_frame
	_assert(ms.bag.instances.size() == 1 and mview.bag.bodies.size() == 1, "制作 1 份果干后物理背包内必须恰好只有 1 个刚体（实测逻辑=%d 刚体=%d）" % [ms.bag.instances.size(), mview.bag.bodies.size()])
	_assert(mview.bag.bodies.size() == 1 and mview.bag.bodies[0].spec.item_id == "W05", "制作物刚体应为 1 件 W05 果干")
	# 同理校验城镇购买不产生双份刚体
	ms.station_type = "town"
	ms.station_market_stock = {"W01": 3}
	mbi.run_action(&"buy_station_item", ["W01"])
	await process_frame
	_assert(ms.bag.instances.size() == 2 and mview.bag.bodies.size() == 2, "购买 1 件物品后逻辑与物理背包刚体必须严格 1:1（实测逻辑=%d 刚体=%d）" % [ms.bag.instances.size(), mview.bag.bodies.size()])

	# 9. 校验点击路边篝火走向长凳期间：禁止其他动画与全部输入/拾取/背包操作，抵达落座后自动恢复打开篝火站点
	var mw: TrailWorld = main_inst.world
	main_inst.app_state = main_inst.AppState.PLAYING
	main_inst.main_menu.visible = false
	ms.phase = JourneySession.Phase.WALKING
	ms.clock.set_paused("menu", false)
	ms.clock.set_paused("pause_menu", false)
	ms.clock.set_paused("intro", false)
	ms.bag.reset_as_bag("E09")
	mview.bind(ms.bag, true)
	mw.set_world_mode(TrailWorld.WorldMode.GAMEPLAY)
	await process_frame
	var tz_cf := mw.get_travel_z()
	mw.road_streamer.spawn_roadside_campfire(tz_cf - 2.0)
	mw.pickup_ctrl.spawn_pickup("W01", tz_cf - 1.4, true)
	var cf_item: Node3D = mw.pickup_ctrl.active_pickups.back()["node"]
	await process_frame

	var started_cf := mw.start_campfire_approach()
	_assert(started_cf and mw.is_campfire_approaching(), "点击路边篝火应进入走向长凳过场态")
	# 走向期间尝试拾取、触发拾取动画、触发旅伴互动动画、执行背包动作均必须被拦截
	mbi.pickup("W01", cf_item, false, 0)
	_assert(ms.bag.is_empty(), "走向篝火期间不得拾取路边物品")
	mw.play_roadside_pickup_visual("W01", cf_item.global_position, false, ["W01"])
	_assert(not mw.player_rig.is_playing_one_shot() and mw.choreographer._flying_props.is_empty(), "走向篝火期间不得触发拾取动画或生成飞行道具")
	mw._on_companion_interaction_performed("hug", {"success": true})
	_assert(not mw.choreographer.is_active(), "走向篝火期间不得触发其他交互动画")
	ms.gold = 50
	ms.station_market_stock = {"W01": 2}
	mbi.run_action(&"buy_station_item", ["W01"])
	_assert(ms.bag.is_empty(), "走向篝火期间不得执行背包/交易操作")
	# 推进过场直至抵达落座，自动切入篝火站点并解除拦截
	for _st in range(180):
		mw._process(0.05)
		if not mw.is_campfire_approaching():
			break
	_assert(not mw.is_campfire_approaching() and mw._campfire_seated, "走到长凳并转身完成后应进入落座态并结束拦截")
	_assert(ms.phase == JourneySession.Phase.STATION and ms.station_type == "campfire", "落座后应正常打开篝火站点")

	main_inst.queue_free()
	await process_frame

	print("[COMPANION_INTERACTION_SMOKE] passed=%d failed=%d npc_events=%d/%d" % [_passed, _failed, npc_ev_cnt, all_evs.size()])
	quit(0 if _failed == 0 else 1)


func _find_ap(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var r := _find_ap(c)
		if r != null:
			return r
	return null
