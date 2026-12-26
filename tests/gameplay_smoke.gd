extends SceneTree
## V1.2 无作弊端到端核心规则与 P0/P1/P2 回归自测脚本

var _passed: int = 0
var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] ", msg)


func _init() -> void:
	_test_v12_data_tables()
	_test_birth_childhood_and_npc_5stats()
	_test_seasons_stages_and_27_stations()
	_test_survival_drain_and_death()
	_test_physical_bag_and_durability_persistence()
	_test_station_economy_and_hangouts()
	_test_companion_interactions_confession_and_no_leak()
	_test_special_events_and_score_formula()
	_test_v13_rules()

	print("[GAMEPLAY_SMOKE_V13] passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _finish_childhood(s: JourneySession) -> void:
	for _i in range(5):
		var res := s.pick_childhood_choice(0)
		_assert(bool(res.get("ok", false)), "童年选择应成功")


func _test_v12_data_tables() -> void:
	var items := ItemsCatalog.get_all_items()
	var recipes := ItemsCatalog.get_recipes()
	var childhood := ContentLibrary.get_childhood_options()
	var events := ContentLibrary.get_all_special_events()

	_assert(items.size() == 65, "V1.2 道具表应为 65 件，实际=%d" % items.size())
	_assert(recipes.size() == 38, "V1.2 配方表应为 38 条，实际=%d" % recipes.size())
	_assert(childhood.size() == 40, "V1.2 童年选项应为 40 条，实际=%d" % childhood.size())
	_assert(events.size() == 80, "V1.2 路途特殊事件应为 80 个，实际=%d" % events.size())
	_assert(ContentLibrary.get_special_events_by_pool("general").size() == 40, "通用事件池应为 40 个")
	_assert(ContentLibrary.get_special_events_by_pool("solo").size() == 20, "单人事件池应为 20 个")
	_assert(ContentLibrary.get_special_events_by_pool("companion").size() == 20, "旅伴事件池应为 20 个")
	_assert(ContentLibrary.get_town_hangouts().size() == 5, "城镇闲逛地点应为 5 处")

	_assert(is_equal_approx(float(ItemsCatalog.get_item("E07").get("stamina_red", 0.0)), 0.12), "V1.2 E07 粗鞋减耗应为 12%")
	_assert(is_equal_approx(float(ItemsCatalog.get_item("E08").get("stamina_red", 0.0)), 0.20), "V1.2 E08 皮靴减耗应为 20%")
	_assert(ItemsCatalog.get_bag_inner_cm("E09") == Vector3(30, 29, 19), "E09 内腔应为 30x29x19cm")
	_assert(ItemsCatalog.get_bag_inner_cm("E10") == Vector3(35, 35, 24), "E10 内腔应为 35x35x24cm")
	_assert(ItemsCatalog.get_bag_inner_cm("E11") == Vector3(41, 44, 29), "E11 内腔应为 41x44x29cm")


func _test_birth_childhood_and_npc_5stats() -> void:
	var s := JourneySession.new()
	s.start_new_game(20261226)
	_assert(s.gold == 6, "开局金币应为 6")
	_assert(s.bag.bag_id == "E09" and s.bag.is_empty(), "开局仅自带空 E09 小布包，绝不白送高级靴/包")

	var sum_stats := 0
	for k in ContentLibrary.PLAYER_STATS:
		var v := int(s.player_stats.get(k, -1))
		_assert(v >= 20 and v <= 46, "出生属性 %s=%d 应在 [20,46]" % [k, v])
		sum_stats += v
	_assert(sum_stats == 200, "出生 6 维总和应严格为 200，实际=%d" % sum_stats)

	_finish_childhood(s)
	_assert(s.phase == JourneySession.Phase.WALKING, "5 轮童年结束后应进入 WALKING")
	_assert(s.childhood_used_ids.size() == 5, "5 轮童年应记录 5 个不重复选项")

	var npc := NpcModel.generate("npc_t1", 20, s.player_stats, "knowledge", s.rules, s.rng)
	_assert(not npc.stats.has("morality") and npc.stats.size() == 5, "NPC 必须严格 5 维且不含道德")
	var m_before := npc.match_score
	s.apply_player_stat_delta("morality", 40)
	npc.recalculate_match(s.player_stats)
	_assert(is_equal_approx(m_before, npc.match_score), "玩家道德变化绝不能影响 NPC 契合度 M")

	var tiers := {}
	for cat in ItemsCatalog.GIFT_CATEGORIES:
		tiers[String(npc.gift_prefs.get(cat, ""))] = true
	_assert(tiers.size() == 5, "NPC 5 类礼物喜好必须各占 1 档且不重复")


func _test_seasons_stages_and_27_stations() -> void:
	var r := GameRulesConfig.new()
	_assert(r.get_season_index(10) == 0 and r.get_season_index(11) == 0, "10-11岁应为春")
	_assert(r.get_season_index(12) == 1 and r.get_season_index(13) == 1, "12-13岁应为夏")
	_assert(r.get_season_index(14) == 2 and r.get_season_index(15) == 2, "14-15岁应为秋")
	_assert(r.get_season_index(16) == 3 and r.get_season_index(17) == 3, "16-17岁应为冬")
	_assert(r.get_season_index(18) == 0, "18岁应回到春")

	_assert(r.get_stage_key(19) == "youth" and r.get_stage_key(20) == "young_adult", "19/20 阶段边界")
	_assert(r.get_stage_key(29) == "young_adult" and r.get_stage_key(30) == "middle", "29/30 阶段边界")
	_assert(r.get_stage_key(49) == "middle" and r.get_stage_key(50) == "elder", "49/50 阶段边界")
	_assert(r.get_stage_key(79) == "elder", "79岁应为老年")

	var camp_cnt := 0
	var town_cnt := 0
	for a in range(10, 80):
		if r.is_town_age(a):
			town_cnt += 1
		elif r.is_campfire_age(a):
			camp_cnt += 1
	_assert(town_cnt == 6 and camp_cnt == 21 and (town_cnt + camp_cnt) == 27, "全程应为 6 城镇 + 21 篝火 = 27 站")
	_assert(r.is_town_age(40) and not r.is_campfire_age(40), "40岁仅城镇不叠篝火")
	_assert(r.is_town_age(70) and not r.is_campfire_age(70), "70岁仅城镇不叠篝火")


func _test_survival_drain_and_death() -> void:
	var r := GameRulesConfig.new()
	var stats := {"knowledge": 30, "physique": 40, "commerce": 30, "will": 30, "charm": 30, "morality": 40}
	var eq := {
		"pants": {"item_id": "E06", "durability": 10, "max_durability": 10}, # 6%
		"shoes": {"item_id": "E08", "durability": 10, "max_durability": 10}, # 20% -> sum 26% cap
	}
	var surv := {"thirst": 10.0, "hunger": 100.0, "stamina": 100.0, "spirit": 100.0} # thirst<20 -> +3 stamina
	# 16岁冬季无外套：winter +2 不受鞋裤 26% 减免，低口渴 +3 也不受减免
	var rates := SurvivalSystem.get_annual_drain_rates(16, surv, eq, r)
	var expected_stam := 18.0 * (1.0 - 0.26) + 2.0 + 3.0
	_assert(is_equal_approx(float(rates["stamina"]), expected_stam), "冬季与低状态惩罚绝不可吃鞋裤减免，预期=%.2f 实际=%.2f" % [expected_stam, float(rates["stamina"])])

	# 真实死亡测试（will=30 -> 连续归零 1 年即死，绝无免费晕倒续命）
	var s := JourneySession.new()
	s.start_new_game(101)
	_finish_childhood(s)
	s.player_stats["will"] = 30 # limit = 1 + floor(30/40) = 1
	s.survival["thirst"] = 0.0
	s.tick(10.05) # 推进整整 1 年
	_assert(s.phase == JourneySession.Phase.ENDED and String(s.ending_data.get("type", "")) == "DEFEAT_DEATH", "状态连续归零达意志上限必须触发 DEFEAT_DEATH")


func _test_physical_bag_and_durability_persistence() -> void:
	var s := JourneySession.new()
	s.start_new_game(202)
	_finish_childhood(s)

	# 装入 E07 粗鞋，穿戴后推进1年磨损，再卸下重穿，验证耐久不回满（修复 P1）
	var add_r := s.bag.try_add_item("E07", -1)
	_assert(bool(add_r["ok"]), "E07 应能装入 E09")
	var uid := int(add_r["instance"]["uid"])
	var eq_r := s.equip_item(uid)
	_assert(bool(eq_r["ok"]), "应成功穿戴 E07")
	var full_dur := int(s.equipment["shoes"]["durability"])
	InventoryCraftSystem.wear_equipment_one_year(s)
	var worn_dur := int(s.equipment["shoes"]["durability"])
	_assert(worn_dur == full_dur - 1, "行路 1 年后鞋耐久应减 1")

	var un_r := s.unequip_slot("shoes")
	_assert(bool(un_r["ok"]), "应成功卸下 E07")
	var bag_inst := s.bag.find_first_instance("E07")
	_assert(int(bag_inst.get("durability", -1)) == worn_dur, "卸下回包必须保留剩余耐久")
	var re_eq := s.equip_item(int(bag_inst["uid"]))
	_assert(bool(re_eq["ok"]) and int(s.equipment["shoes"]["durability"]) == worn_dur, "重穿必须保留剩余耐久，严禁回满")

	# 背包耐久归零禁止装入新物但保留已有物品
	s.bag.bag_durability = 0
	var blocked := s.bag.try_add_item("W01", -1)
	_assert(not bool(blocked["ok"]), "耐久归零背包必须禁止装入新物")

	# 换包事务：装满大包后尝试换回小包失败须原子回滚
	s.bag.reset_as_bag("E11")
	for _i in range(18):
		s.bag.try_add_item("M06", -1) # 木材 24x8x8
	var cnt_before := s.bag.instances.size()
	var swap_fail := s.bag.try_swap_bag("E09")
	_assert(not bool(swap_fail["ok"]) and s.bag.bag_id == "E11" and s.bag.instances.size() == cnt_before, "大包物品装不下小包时换包必须原子回滚")


func _test_station_economy_and_hangouts() -> void:
	var s := JourneySession.new()
	s.start_new_game(303)
	_finish_childhood(s)
	s.player_stats["commerce"] = 60 # 年度收入 = 1 + floor(60/30) = 3
	var g0 := s.gold
	s.tick(10.05) # 10 -> 11 岁结算
	_assert(s.gold == g0 + 3, "年度经商收入应为 1+floor(60/30)=3 金")

	# 进入 20 岁城镇，测试买、卖、损坏拆解与 5 处闲逛婉拒后 70% 属性事件
	s.age = 20
	s.phase = JourneySession.Phase.STATION
	StationService.enter_station(s, "town")
	s.gold = 50
	var buy_r := s.buy_station_item("W01")
	_assert(bool(buy_r["ok"]), "城镇应能购买 W01")
	var w01 := s.bag.find_first_instance("W01")
	var sell_r := s.sell_bag_item(int(w01["uid"]))
	_assert(bool(sell_r["ok"]) and int(sell_r["price"]) > 0, "站点应支持出售物品回笼金币")

	# 损坏装备禁售但可拆解
	var b_add := s.bag.try_add_item("E07", 0)
	var b_uid := int(b_add["instance"]["uid"])
	_assert(not bool(Validators.can_sell_instance(s, b_uid)["ok"]), "耐久 0 装备不可出售")
	var dis_r := s.dismantle_bag_item(b_uid)
	_assert(bool(dis_r["ok"]), "耐久 0 装备可在站点拆解")

	# 城镇闲逛（图书馆）+ 婉拒候选
	var h_r := s.station_town_hangout("library")
	_assert(bool(h_r["ok"]) and s.station_candidate != null, "城镇闲逛应生成候选旅人")
	var dec_r := s.station_decline_candidate()
	_assert(bool(dec_r["ok"]) and s.station_candidate == null and s.station_hangout_event_done, "婉拒候选后应清除候选并结算70%属性事件")


func _test_companion_interactions_confession_and_no_leak() -> void:
	var s := JourneySession.new()
	s.start_new_game(404)
	_finish_childhood(s)
	var npc := NpcModel.generate("npc_c1", 20, s.player_stats, "charm", s.rules, s.rng)
	npc.joined_age = 20
	npc.affection = 25.0 # 低于旧版 70 硬锁，验证 V1.2 允许表白且 A<40 概率为 0%
	s.age = 20
	s.companion = npc

	_assert(bool(Validators.can_confess(s)["ok"]), "V1.2 不得在 A<70 时硬锁表白入口")
	_assert(is_equal_approx(Validators.get_confession_probability(npc), 0.0), "A<40 时告白成功率应严格为 0%")
	npc.affection = 100.0
	_assert(is_equal_approx(Validators.get_confession_probability(npc), 1.0), "A=100 时告白成功率应严格为 100%")

	# 验证拿取物品按钮遍历全部可分享物品（不因索引 0 超大而误锁索引 1）
	npc.bag.reset_as_bag("E09")
	npc.bag.try_add_item("M06", -1, false, true) # 24x8x8 较大
	npc.bag.try_add_item("W02", -1, false, true) # 6x6x6 很小
	s.bag.reset_as_bag("E09")
	for _i in range(6):
		s.bag.try_add_item("M06", -1)
	if not s.bag.can_fit_item("M06") and s.bag.can_fit_item("W02"):
		_assert(Validators.can_take_any_npc_item(s), "即使第0件放不下，第1件放得下也必须允许拿取")

	# 验证聊天日志绝不泄露数值好感
	npc.affection = 30.0
	s.companion_action_used_this_year = false
	var chat_r := s.companion_chat(0, 2)
	_assert(bool(chat_r["ok"]), "保底倾听聊天应成功")
	for line in s.logs:
		_assert(not line.contains("好感 +") and not line.contains("好感 -"), "前台日志严禁泄露数值好感：%s" % line)

	# 验证低好感（同行>=4年且 A<15）：第一年仅预警不秒走
	s.age = 25
	npc.joined_age = 20
	npc.affection = 8.0
	npc.low_affection_warned = false
	s.interacted_with_companion_this_year = true
	CompanionSystem.on_year_end_tick(s)
	_assert(s.companion != null and npc.low_affection_warned, "同行>=4年低好感第一年必须先预警，不得零预警秒走")

	# 验证主动道别
	s.companion_action_used_this_year = false
	var fw := s.companion_farewell()
	_assert(bool(fw["ok"]) and s.companion == null and s.departed_ids.has("npc_c1"), "主动道别应清除旅伴并记入 departed_ids")


func _test_special_events_and_score_formula() -> void:
	var s := JourneySession.new()
	s.start_new_game(505)
	_finish_childhood(s)
	var npc := NpcModel.generate("npc_e1", 15, s.player_stats, "knowledge", s.rules, s.rng)
	npc.joined_age = 15
	npc.affection = 70.0
	s.companion = npc

	# 验证评分公式：最终评分 = 基础分(好感比) × 对象属性分，且道德不影响计分
	var sc70 := npc.get_final_score(10.0, s.rules)
	var sc70_high_m := npc.get_final_score(100.0, s.rules)
	_assert(is_equal_approx(float(sc70["final_score"]), float(sc70_high_m["final_score"])), "道德不得影响最终评分")
	npc.affection = 100.0
	var sc100 := npc.get_final_score(50.0, s.rules)
	_assert(float(sc100["final_score"]) > float(sc70["final_score"]), "基础分随好感提升，A=100 应严格高于 A=70")
	for k in ContentLibrary.NPC_STATS:
		npc.stats[k] = 100
	var sc_cap := npc.get_final_score(10.0, s.rules)
	_assert(is_equal_approx(float(sc_cap["final_score"]), 100.0), "满属性+满好感评分应为 100.0（与道德无关）")

	# 验证 80 特殊事件结算：不消耗旅伴年度互动、不重置自然疏远、道德不双重叠加
	var ev := ContentLibrary.get_special_event("G02")
	_assert(not ev.is_empty(), "应能读取 G02 事件")
	s.active_event = ev
	s.phase = JourneySession.Phase.LIFE_EVENT
	var m_before := int(s.player_stats["morality"])
	npc.years_without_interaction = 2
	var ev_r := s.resolve_life_event_option(2) # G02C: morality +1
	_assert(bool(ev_r["ok"]), "事件选项应结算成功")
	_assert(int(s.player_stats["morality"]) == m_before + 1, "道德加成不得双重叠加（应恰好 +1）")
	_assert(not s.companion_action_used_this_year, "路途特殊事件不得消耗旅伴年度互动次数")
	_assert(npc.years_without_interaction == 2, "路途特殊事件不得重置自然疏远计数")


func _test_v13_rules() -> void:
	var s := JourneySession.new()
	s.start_new_game(606)
	_finish_childhood(s)
	_assert(s.rules.rules_version == "1.3", "全局规则版本应升级为 1.3")

	# 1. 行路期禁止制作，仅站点可制作
	s.bag.try_add_item("M01", -1)
	s.bag.try_add_item("M01", -1)
	s.bag.try_add_item("M02", -1)
	s.player_stats["knowledge"] = 60
	_assert(not bool(Validators.can_craft(s, "rec_C01")["ok"]), "V1.3 §7.3：行路期不得制作")

	# 2. 篝火无集市（禁买禁卖），但可制作；13岁必出候选；79岁禁出候选；连空2站保底必出
	s.age = 13
	s.phase = JourneySession.Phase.STATION
	StationService.enter_station(s, "campfire")
	_assert(s.station_market_stock.is_empty(), "V1.3 §8.1：篝火站点不得生成集市库存")
	_assert(not bool(Validators.can_buy_item(s, "W01")["ok"]), "V1.3 §8.1：篝火站点禁止购买")
	var m01 := s.bag.find_first_instance("M01")
	_assert(not bool(Validators.can_sell_instance(s, int(m01["uid"]))["ok"]), "V1.3 §8.1：篝火站点禁止出售")
	_assert(bool(Validators.can_craft(s, "rec_C01")["ok"]), "V1.3 §7.3：篝火站点应允许制作")
	var craft_r := s.craft_recipe("rec_C01")
	_assert(bool(craft_r["ok"]) and s.bag.count_item("C01") == 1 and s.bag.count_item("M01") == 0, "篝火制作 rec_C01 应扣原料并产出 C01")
	_assert(s.station_candidate != null, "V1.3 §8.1：13岁首个篝火必出候选")

	s.age = 79
	StationService.enter_station(s, "campfire")
	_assert(s.station_candidate == null, "V1.3 §3.1：79岁篝火禁止生成新候选")

	s.age = 16
	s.consecutive_campfire_misses = 2
	StationService.enter_station(s, "campfire")
	_assert(s.station_candidate != null and s.consecutive_campfire_misses == 0, "V1.3 §8.1：连续2站空篝火后第3站必出候选并清零计数")

	# 3. 同岁站点 + 特殊事件顺序：先站点，离站进入行路期后补发本年特殊事件
	s.start_new_game(607)
	_finish_childhood(s)
	s.age = 12
	s.next_event_age = 13
	s.tick(10.05) # 12 -> 13 岁，既到达篝火又到达 next_event_age
	_assert(s.phase == JourneySession.Phase.STATION and s.station_type == "campfire", "同岁时必须先进入站点")
	_assert(s.pending_road_event_this_year, "同岁站点不得吞掉特殊事件，应挂起 pending_road_event_this_year")
	s.leave_station()
	_assert(s.phase == JourneySession.Phase.WALKING, "离站后先进入行路期")
	s.tick(0.6)
	_assert(s.phase == JourneySession.Phase.LIFE_EVENT and not s.active_event.is_empty(), "离站进入行路期后应补发本年特殊事件")

	# 4. V1.3 动作矩阵精确值 + 聊天C乘G + 需求送礼+6乘G + 非消耗品赠礼NPC背包空间前置校验
	var hh0: Dictionary = (CompanionSystem.ACTION_MATRIX["hold_hands"] as Array)[0]
	var sb4: Dictionary = (CompanionSystem.ACTION_MATRIX["sit_back"] as Array)[4]
	_assert(is_equal_approx(float(hh0["p"]), 0.20) and is_equal_approx(float(hh0["fail"]), -4.0), "V1.3 §11.4：牵手相识应为 0.20/+4/-4")
	_assert(is_equal_approx(float(sb4["p"]), 0.99) and is_equal_approx(float(sb4["succ"]), 3.0), "V1.3 §11.4：背靠背倾心应为 0.99/+3/-1")

	var npc := NpcModel.generate("npc_v13", 20, s.player_stats, "charm", s.rules, s.rng)
	npc.joined_age = 20
	npc.match_score = 90.0
	npc.affection = 30.0
	s.player_stats["charm"] = 80
	s.companion = npc
	s.companion_action_used_this_year = false
	var g_exp := npc.get_growth_multiplier(80.0)
	var a_before := npc.affection
	s.companion_chat(0, 2)
	_assert(is_equal_approx(npc.affection - a_before, roundf(2.0 * g_exp)), "V1.3 §11.2：聊天选项C应为 round(2 * G)")

	# 需求送礼 +6 * G
	s.companion_action_used_this_year = false
	npc.active_request = {"item_id": "W01", "asked_age": 20, "expire_age": 22}
	var w_add := s.bag.try_add_item("W01", -1)
	var a_req0 := npc.affection
	s.companion_gift(int(w_add["instance"]["uid"]))
	_assert(is_equal_approx(npc.affection - a_req0, roundf(6.0 * g_exp)), "V1.3 §11.3：满足当前需求送礼应为 round(6 * G)")

	# 非消耗品赠礼 NPC 背包空间前置校验
	npc.bag.reset_as_bag("E09")
	for _i in range(8):
		npc.bag.try_add_item("M06", -1, true, false)
	var m06_add := s.bag.try_add_item("M06", -1)
	if bool(m06_add["ok"]) and not npc.bag.can_fit_item("M06"):
		s.companion_action_used_this_year = false
		var gift_block := Validators.can_gift_instance(s, int(m06_add["instance"]["uid"]))
		_assert(not bool(gift_block["ok"]), "V1.3 §6.2 & §11.3：NPC背包装不下非消耗品礼物时必须前置拦截")

	# 5. 告白被拒且留队时，本年年末不判定常规低好感离队
	s.age = 25
	npc.joined_age = 20
	npc.affection = 5.0
	npc.low_affection_warned = true
	s.confession_rejected_this_year = true
	s.interacted_with_companion_this_year = true
	CompanionSystem.on_year_end_tick(s)
	_assert(s.companion != null, "V1.3 §12 & §13：告白被拒留队当年年末不得再触发常规低好感离队")

	# 6. 特殊事件高关系(A>=60)负向 -1 放大
	npc.affection = 70.0
	var fake_ev := {
		"id": "TEST_NEG",
		"title": "测试负向",
		"options": [{
			"key": "A",
			"label": "测试",
			"result_type": "certain",
			"outcomes": [{"branch": "certain", "desc": "测试", "base_affection": -2.0}],
		}],
	}
	LifeEventSystem.resolve_option(s, fake_ev, 0)
	_assert(is_equal_approx(npc.affection, 67.0), "V1.3 §9：A>=60 时负向事件好感 -2 应放大为 -3（70 -> 67）")

	# 7. 旅伴必为异性 + 姓氏库+分性别名字库（不含“小”字）
	s.player_appearance["gender"] = 0 # 男主角
	s.age = 13
	s.phase = JourneySession.Phase.STATION
	StationService.enter_station(s, "campfire")
	_assert(s.station_candidate != null and int(s.station_candidate.appearance.get("gender", -1)) == 1, "男主角在篝火遇到的旅伴候选必须为女性")
	s.age = 20
	s.gold = 50
	StationService.enter_station(s, "town")
	s.station_town_hangout("library")
	_assert(s.station_candidate != null and int(s.station_candidate.appearance.get("gender", -1)) == 1, "男主角在城镇遇到的旅伴候选必须为女性")

	s.player_appearance["gender"] = 1 # 女主角
	s.age = 13
	StationService.enter_station(s, "campfire")
	_assert(s.station_candidate != null and int(s.station_candidate.appearance.get("gender", -1)) == 0, "女主角在篝火遇到的旅伴候选必须为男性")

	var all_names_ok := true
	for _k in range(60):
		var nm_m := ContentLibrary.roll_npc_name(s.rng, 0)
		var nm_f := ContentLibrary.roll_npc_name(s.rng, 1)
		if nm_m.contains("小") or nm_f.contains("小"):
			all_names_ok = false
			break
		if not ContentLibrary.NPC_SURNAMES.has(nm_m.substr(0, 1)) or not ContentLibrary.NPC_MALE_GIVEN_NAMES.has(nm_m.substr(1)):
			all_names_ok = false
			break
		if not ContentLibrary.NPC_SURNAMES.has(nm_f.substr(0, 1)) or not ContentLibrary.NPC_FEMALE_GIVEN_NAMES.has(nm_f.substr(1)):
			all_names_ok = false
			break
	_assert(all_names_ok, "随机姓名必须来自姓氏库+对应性别名字库，且严禁出现“小”字")
