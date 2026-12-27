extends SceneTree
## 全面正向 + 边界无头回归测试：
## - NPC 主动行为复苏：NPC_ASSIST_FULL（满包帮你拿 + 城镇归还 + 满包暂留 + 离队归还收口）、NPC_STEADY_BAG（v4 position_px 扶稳）、NPC_CUE_FIRST_CATEGORY（路边拾取触发）
## - 确认 #7 NPC_BARTER 保持关闭
## - P1-1（满包买/做/卸装备/取仓库不吞物不扣费）、P1-2（仓库真实容量上限与升级生效）、P1-3（路边拾取体力校验扣减且不重置包内刚体）
## - P1-4（驻足档传参正确且零状态驻足不再永生）、P1-5（季节三套口径统一与存档防跳季）、P1-7（救援无头不死锁+入档）、P1-8（全离队路径统一收口）
## - P2-2（切菜单清干净面板）、P2-3（赠物卡片纳入 UI 命中检测）

var _passed: int = 0
var _failed: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("PASS | ", msg)
	else:
		_failed += 1
		printerr("FAIL | ", msg)


func _initialize() -> void:
	call_deferred("_run")


func _make_session(seed_val: int = 20261227) -> JourneySession:
	var s := JourneySession.new()
	s.start_new_game(seed_val, false)
	while s.phase == JourneySession.Phase.CHILDHOOD:
		s.pick_childhood_choice(0)
	s.dismiss_intro()
	s.phase = JourneySession.Phase.WALKING
	return s


func _fill_bag_completely(bag: PhysicalBagContainer, item_id: String = "M06") -> int:
	var added := 0
	for fill_id in [item_id, "W04", "W01"]:
		for _i in range(60):
			var r := bag.try_add_item_strict(fill_id, -1)
			if not bool(r.get("ok", false)):
				break
			added += 1
	return added


func _run() -> void:
	# 1. P1-1：满包严禁扣金币/原料/卸装备/吞物
	var s1 := _make_session(1001)
	s1.bag.reset_as_bag("E09")
	var filled_cnt := _fill_bag_completely(s1.bag, "M06")
	_check(filled_cnt > 0 and not s1.bag.can_fit_item("M06"), "E09 小包塞满后 can_fit_item 必须返回 false（塞入=%d）" % filled_cnt)

	s1.phase = JourneySession.Phase.STATION
	s1.station_type = "town"
	s1.station_market_stock["W04"] = 5
	s1.gold = 100
	var buy_fail := s1.buy_station_item("W04")
	_check(not bool(buy_fail.get("ok", false)) and s1.gold == 100 and int(s1.station_market_stock["W04"]) == 5,
		"满包购买应拒收且绝不扣金币或库存（gold=%d）" % s1.gold)

	s1.equipment["hat"] = {"item_id": "E01", "durability": 4, "max_durability": 4}
	var unequip_fail := s1.unequip_slot("hat")
	_check(not bool(unequip_fail.get("ok", false)) and s1.equipment.has("hat"),
		"满包卸下装备应拒收且保留原穿戴槽位不吞装备")

	# 制作校验：原料占用 < 成品占用或额外塞满时拒收不扣料；消耗原料腾出足够空间后应正常制作
	var s_craft := _make_session(1002)
	s_craft.bag.reset_as_bag("E09")
	s_craft.phase = JourneySession.Phase.STATION
	s_craft.station_type = "campfire"
	s_craft.player_stats["knowledge"] = 80
	s_craft.bag.try_add_item_strict("W02", -1)
	s_craft.bag.try_add_item_strict("W02", -1)
	var craft_ok := s_craft.craft_recipe("R002")
	_check(bool(craft_ok.get("ok", false)) and s_craft.bag.count_item("W05") >= 1, "有空间时制作 R002 正常成功")

	# 2. P1-2：城镇仓库真实物理容积上限 + 升级扩容生效
	var wh := TownWarehouse.new()
	var wh20_cnt := 0
	for _i in range(120):
		var sr := wh.try_store_item({"item_id": "M06", "durability": 0, "max_durability": 0})
		if not bool(sr.get("ok", false)):
			break
		wh20_cnt += 1
	var wh20_full_res := wh.try_store_item({"item_id": "M06", "durability": 0, "max_durability": 0})
	_check(wh20_cnt > 0 and not bool(wh20_full_res.get("ok", false)) and String(wh20_full_res.get("reason", "")).contains("空间已满"),
		"WH_20 仓库填满后应拒收并提示空间已满（已存=%d）" % wh20_cnt)
	var up_r := wh.upgrade()
	_check(bool(up_r.get("ok", false)) and wh.get_bag_id() == "WH_25", "升级仓库后切换至 WH_25")
	var wh25_extra := wh.try_store_item({"item_id": "M06", "durability": 0, "max_durability": 0})
	_check(bool(wh25_extra.get("ok", false)), "升级 WH_25 后应立刻能继续存入新物品")

	# 3. #2 NPC_ASSIST_FULL（满包帮你拿 + 城镇归还 + 满包暂留 + P1-8 离队归还收口）
	var s2 := _make_session(1003)
	s2.bag.reset_as_bag("E09")
	_fill_bag_completely(s2.bag, "M06")
	var comp := NpcModel.generate("npc_assist_1", 22, s2.player_stats, "will", s2.rules, s2.rng)
	comp.npc_name = "沈清川"
	comp.joined_age = 18
	comp.bag.reset_as_bag("E09")
	s2.companion = comp
	s2.survival["stamina"] = 80.0
	var pk_res := s2.pickup_roadside_item("W04", false)
	_check(bool(pk_res.get("ok", false)) and bool(pk_res.get("assisted", false)),
		"满包拾取时同行旅伴必须触发 NPC_ASSIST_FULL 帮拿东西")
	_check(not comp.assisted_player_item.is_empty() and String(comp.assisted_player_item.get("item_id", "")) == "W04",
		"旅伴 assisted_player_item 必须记录暂存的 W04 麦饼")
	_check(comp.bag.count_item("W04") == 1, "旅伴小包内应真实存入 1 件 W04")

	# 边界：同段内不得重复帮拿第 2 件
	_check(not s2.npc_director.can_assist_full_bag(s2, "W01"), "已有未结清代背物时不得重复帮拿")

	# 进城镇时玩家包仍满 -> 暂留不吞物
	var ret_full := s2.npc_director.try_return_assisted_item(s2, false)
	_check(not bool(ret_full.get("returned", false)) and bool(ret_full.get("pending", false)) and not comp.assisted_player_item.is_empty(),
		"进城镇时玩家背包仍满，代背物应安全暂留于旅伴包中不丢失")

	# 腾出顶部空位后再归还 -> 准确还入玩家背包
	if not s2.bag.instances.is_empty():
		s2.bag.instances.pop_back()
	if not s2.bag.instances.is_empty():
		s2.bag.instances.pop_back()
	var before_w04 := s2.bag.count_item("W04")
	var ret_ok := s2.npc_director.try_return_assisted_item(s2, false)
	_check(bool(ret_ok.get("returned", false)) and comp.assisted_player_item.is_empty() and s2.bag.count_item("W04") == before_w04 + 1,
		"玩家腾出空位后，旅伴应把暂存的 W04 准确归还入包")

	# P1-8：满期直接离队（retention_used=true）必须同样归还代背物并清空 pending_gift_offer
	var s_dep := _make_session(1004)
	s_dep.bag.reset_as_bag("E09")
	_fill_bag_completely(s_dep.bag, "M06")
	var comp_d := NpcModel.generate("npc_dep_1", 40, s_dep.player_stats, "will", s_dep.rules, s_dep.rng)
	comp_d.joined_age = 18
	comp_d.retention_used = true
	comp_d.bag.reset_as_bag("E09")
	s_dep.age = 42
	s_dep.companion = comp_d
	var a_dep := s_dep.npc_director.try_assist_full_bag(s_dep, "W01", -1)
	_check(bool(a_dep.get("ok", false)), "离队测试前置：旅伴成功代背 W01")
	if not s_dep.bag.instances.is_empty():
		s_dep.bag.instances.pop_back()
	if not s_dep.bag.instances.is_empty():
		s_dep.bag.instances.pop_back()
	var before_w01 := s_dep.bag.count_item("W01")
	s_dep.npc_director.pending_gift_offer = {"npc_id": comp_d.id, "item_id": "W02"}
	CompanionSystem.on_year_end_tick(s_dep)
	_check(s_dep.companion == null and s_dep.bag.count_item("W01") == before_w01 + 1 and s_dep.npc_director.pending_gift_offer.is_empty(),
		"P1-8：旅伴满期直接离队必须归还代背 W01 并清空待确认赠物要约")

	# 4. #8 NPC_STEADY_BAG（兼容 v4 position_px 边缘判定且保持 BagLayout.valid）
	var s3 := _make_session(1005)
	var comp_st := NpcModel.generate("npc_steady_1", 25, s3.player_stats, "knowledge", s3.rules, s3.rng)
	comp_st.bag.reset_as_bag("E09")
	var st_add := comp_st.bag.try_add_item_strict("W01", -1)
	var st_inst: Dictionary = st_add["instance"]
	# 故意将物品放到贴近左壁边缘（合法包内但近边缘）
	st_inst["position_px"] = [26.0, 120.0]
	s3.companion = comp_st
	var steady_r := s3.npc_director.try_npc_steady_bag(s3)
	_check(bool(steady_r.get("triggered", false)) and String(steady_r.get("kind", "")) == "NPC_STEADY_BAG",
		"NPC_STEADY_BAG 在 v4 position_px 近边缘物件上必须真实触发")
	_check(float((st_inst["position_px"] as Array)[0]) > 26.0, "稳包后物件应向内轻移且不破坏合法姿态")
	var steady_cd := s3.npc_director.try_npc_steady_bag(s3)
	_check(not bool(steady_cd.get("triggered", false)), "同段内 NPC_STEADY_BAG 冷却不得重复触发")

	# 确认 #7 等价易物保持关闭
	_check(not bool(s3.npc_director.try_npc_barter_offer(s3).get("triggered", false)), "#7 NPC_BARTER 保持关闭不触发")

	# 5. P1-4：驻足档传参正确 + 零饮水驻足不再永生
	var s4 := _make_session(1006)
	s4.walk_speed_tier = 3 # 驻足
	s4.player_stats["will"] = 20 # 容忍上限 = 1 年
	s4.survival["thirst"] = 0.0
	s4.survival["hunger"] = 50.0
	s4.rescue_attempted = true # 直接测死亡不走随机救援
	var age_before := s4.age
	s4.tick(s4.rules.seconds_per_year + 0.5)
	_check(s4.phase == JourneySession.Phase.ENDED and s4.age == age_before,
		"P1-4：零饮水持续驻足满 1 年时长后必须触发死亡（不涨年龄、不得永生）")

	# 6. P1-5：季节三套口径统一 + 存档往返不跳季 + 城镇不重复换季
	var s5 := _make_session(1007)
	s5.age = 20
	s5.phase = JourneySession.Phase.STATION
	s5.station_type = "town"
	s5.gold = 50
	s5._last_season_idx = 0
	s5.station_season_switched = false
	s5._advance_town_season("城镇休息进入%s季。") # 0 -> 1 (夏)
	s5._advance_town_season("离镇不得二次跳季：%s季。") # 同镇再调不应跳季
	_check(s5.get_season_index() == 1 and s5.station_season_switched, "城镇内重复调用换季不得二次跳季（season=%d）" % s5.get_season_index())
	var sm5 := SaveManager.new("user://test_p15_save.json", "user://test_p15_prefs.json", "user://test_p15_rec.json")
	sm5.save_session(s5, "test_season")
	var sum5 := sm5.get_slot_summary(0)
	_check(String(sum5.get("season", "")) == "夏", "SaveManager 存档槽位摘要季节必须与局内真实季节一致（实测=%s）" % String(sum5.get("season", "")))
	var s5_loaded := JourneySession.new()
	sm5.load_session(s5_loaded)
	_check(s5_loaded.get_season_index() == 1 and s5_loaded.station_season_switched,
		"读档后必须保留真实季节(1=夏)与 station_season_switched=true，防止离镇二次跳季")
	s5_loaded._advance_town_season("离镇校验：%s季。")
	_check(s5_loaded.get_season_index() == 1, "读档后离镇再调 _advance_town_season 不得跳成秋季")

	# 7. P1-7：无 UI 监听时濒死救援自动结算不卡死 + pending_rescue_info 存档往返
	var s7 := _make_session(1008)
	s7.player_stats["will"] = 10 # limit = 1
	s7.survival["thirst"] = 0.0
	s7.year_elapsed_sec = s7.rules.seconds_per_year - 0.01
	s7.tick(0.2)
	_check(not s7.clock.has_pause_reason("death_rescue"),
		"P1-7：无 UI 监听时濒死救援应自动结算，不得永久卡死在 death_rescue 暂停态")
	var s7b := _make_session(1009)
	s7b.pending_rescue_info = {"dead": true, "cause_key": "hunger", "cause_label": "饱腹", "zero_years": 1, "limit": 1}
	var sd7 := s7b.to_save_dict()
	var s7c := JourneySession.new()
	s7c.from_save_dict(sd7)
	_check(bool(s7c.pending_rescue_info.get("dead", false)) and String(s7c.pending_rescue_info.get("cause_key", "")) == "hunger",
		"P1-7：pending_rescue_info 必须正确写入与恢复存档")

	# 8. P1-3 + P2-2 + P2-3：主场景实测（路边拾取体力拦截/扣减/首次品类气泡/帮拿 + 赠物卡片 UI 命中 + 切主菜单面板全清）
	var main_packed := load("res://scenes/main.tscn") as PackedScene
	var main_inst := main_packed.instantiate()
	root.add_child(main_inst)
	await process_frame
	await process_frame
	var ms: JourneySession = main_inst.session
	var mbi: BagInteraction = main_inst.bag_input
	var mhud: GameHud = main_inst.hud
	ms.start_new_game(1010, false)
	while ms.phase == JourneySession.Phase.CHILDHOOD:
		ms.pick_childhood_choice(0)
	var mcomp := NpcModel.generate("npc_main_1", 20, ms.player_stats, "charm", ms.rules, ms.rng)
	mcomp.npc_name = "林溪"
	mcomp.bag.reset_as_bag("E09")
	ms.companion = mcomp
	main_inst.enter_gameplay_for_session()
	await process_frame

	# 8a. P1-3：0 体力路边拾取必须拦截；正常体力拾取扣减体力并触发 NPC_CUE_FIRST_CATEGORY
	main_inst.world.pickup_ctrl.spawn_pickup("W01", main_inst.world.get_travel_z() - 5.0, false)
	await process_frame
	var p_entry: Dictionary = main_inst.world.pickup_ctrl.active_pickups.back()
	var p_node: Node3D = p_entry["node"]
	ms.survival["stamina"] = 0.0
	mbi.pickup("W01", p_node, false, 0)
	_check(is_instance_valid(p_node) and ms.bag.count_item("W01") == 0, "P1-3：0 体力时路边拾取必须被拦截，不得白捡")

	ms.survival["stamina"] = 50.0
	var pre_mask := ms.npc_director.first_category_mask
	mbi.pickup("W01", p_node, false, 0)
	await process_frame
	_check(ms.bag.count_item("W01") == 1 and is_equal_approx(float(ms.survival["stamina"]), 49.0),
		"P1-3：正常路边拾取应入包并扣减 1 点体力（stamina=%.1f）" % float(ms.survival["stamina"]))
	_check(ms.npc_director.first_category_mask != pre_mask,
		"NPC_CUE_FIRST_CATEGORY：路边普通拾取必须正常触发首次品类记录与提示")

	# 8b. P2-3：赠物卡片纳入 is_mouse_over_ui 命中检测，且 barter_offer 不弹窗
	mhud._on_npc_behavior_offer_requested("barter_offer", {"npc_name": "林溪", "line": "测试"})
	_check(mhud._npc_offer_card == null, "P2-3：已关闭的 barter_offer 不得再弹出卡片")
	mhud._on_npc_behavior_offer_requested("gift_offer", {"npc_name": "林溪", "line": "送你一块麦饼"})
	await process_frame
	_check(mhud._npc_offer_card != null and mhud.is_mouse_over_ui(mhud._npc_offer_card.get_global_rect().get_center()),
		"P2-3：主动赠物卡片必须纳入 is_mouse_over_ui() 阻止穿透 3D 镜头")

	# 8c. P2-2：切回主菜单必须隐藏 save_load_panel、仓库与赠物卡片
	main_inst.save_load_panel.visible = true
	mhud.warehouse_panel.visible = true
	main_inst._enter_main_menu()
	await process_frame
	_check(not main_inst.save_load_panel.visible and not mhud.warehouse_panel.visible and mhud._npc_offer_card == null,
		"P2-2：切回主菜单必须完整清理 save_load_panel、仓库面板与赠物卡片")

	main_inst.queue_free()
	await process_frame
	for p in ["user://test_p15_save.json", "user://test_p15_prefs.json", "user://test_p15_rec.json"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	print("[P1_FIXES_AND_NPC_BEHAVIORS_SMOKE] passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
