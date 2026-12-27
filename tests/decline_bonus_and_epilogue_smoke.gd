extends SceneTree
const _StatHexRadar := preload("res://presentation/ui/stat_hex_radar.gd")
## 正向 + 边界冒烟测试：
## 1) 有旅伴时婉拒他人（路途/篝火/城镇候选 + 施救者）：现任旅伴好感 +3，不耗年度互动名额，按 h_base 限幅，不重复刷分，可触发阶段升级
## 2) 无旅伴婉拒候选 / 无候选重复调用：安全通过不崩溃不加分
## 3) 通关作者寄语（ModalRouter 结算页 + RecordsPanel 回顾记录）统一读取最新文案并完整显示

var _passed: int = 0
var _failed: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("PASS | " + msg)
	else:
		_failed += 1
		printerr("FAIL | " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _make_session() -> JourneySession:
	var s := JourneySession.new()
	s.start_new_game(20261227, false)
	while s.phase == JourneySession.Phase.CHILDHOOD:
		s.pick_childhood_choice(0)
	s.age = 24
	return s


func _collect_label_texts(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for c in node.get_children():
		_collect_label_texts(c, out)


func _run() -> void:
	# 1. 配置值校验
	var s := _make_session()
	_check(is_equal_approx(s.rules.decline_other_affection_bonus, 3.0), "GameRulesConfig.decline_other_affection_bonus 应为 3.0")

	# 2. 有旅伴时婉拒路途/篝火候选 -> 好感精确 +3.0，不消耗年度互动名额，有日志记录
	var comp := NpcModel.generate("npc_comp_1", 24, s.player_stats, "knowledge", s.rules, s.rng)
	comp.npc_name = "林清禾"
	comp.affection = 20.0
	comp.h_base = 100.0
	s.companion = comp
	s.companion_action_used_this_year = false

	var cand := NpcModel.generate("npc_cand_1", 24, s.player_stats, "charm", s.rules, s.rng)
	cand.npc_name = "周明远"
	s.station_candidate = cand
	var before_logs := s.logs.size()
	var res1 := s.station_decline_candidate()
	_check(bool(res1.get("ok", false)), "有旅伴时婉拒候选应返回 ok=true")
	_check(is_equal_approx(comp.affection, 23.0), "婉拒他人后现任旅伴好感必须精确 +3.0（实测=%.2f）" % comp.affection)
	_check(not s.companion_action_used_this_year, "婉拒他人不得消耗本年旅伴互动名额")
	_check(s.station_candidate == null and s.departed_ids.has("npc_cand_1"), "候选人应清空并加入 departed_ids")
	_check(s.logs.size() > before_logs and s.logs.back().find("林清禾") >= 0, "应写入现任旅伴的暖心反应日志")

	# 3. 边界：无候选人时重复调用 station_decline_candidate 不得重复刷分
	var res_dup := s.station_decline_candidate()
	_check(bool(res_dup.get("ok", false)) and is_equal_approx(comp.affection, 23.0), "无候选人重复调用婉拒不得再加分（实测=%.2f）" % comp.affection)

	# 4. 边界：接近 h_base 上限时安全限幅不得溢出
	comp.affection = 98.5
	var cand2 := NpcModel.generate("npc_cand_2", 25, s.player_stats, "will", s.rules, s.rng)
	s.station_candidate = cand2
	s.station_decline_candidate()
	_check(is_equal_approx(comp.affection, 100.0), "好感加 3 时必须严格限幅在 h_base（实测=%.2f）" % comp.affection)

	# 5. 边界：有旅伴时婉拒城镇闲逛候选，同时正常结算城镇闲逛后续与旅伴 +3
	comp.affection = 38.0 # 距熟悉->亲近(40)差2点，+3后应升阶
	s.phase = JourneySession.Phase.STATION
	s.station_type = "town"
	s.station_hangout_used = true
	s.station_hangout_id = "library"
	s.station_hangout_event_done = true
	var cand3 := NpcModel.generate("npc_cand_3", 30, s.player_stats, "knowledge", s.rules, s.rng)
	s.station_candidate = cand3
	var old_stage := comp.get_relation_stage_index()
	s.station_decline_candidate()
	_check(is_equal_approx(comp.affection, 41.0), "城镇婉拒候选应同样 +3.0（实测=%.2f）" % comp.affection)
	_check(comp.get_relation_stage_index() > old_stage, "婉拒他人触发的好感 +3 跨阈值时应正常推进关系阶段")

	# 6. 边界：有旅伴时婉拒施救者邀请同样 +3.0
	comp.affection = 50.0
	var resc := NpcModel.generate("npc_resc_1", 30, s.player_stats, "will", s.rules, s.rng)
	s.pending_rescuer = resc
	s.resolve_rescuer_invite(false)
	_check(is_equal_approx(comp.affection, 53.0), "有旅伴时婉拒施救者同行同样 +3.0（实测=%.2f）" % comp.affection)

	# 7. 边界：独行无旅伴时婉拒候选安全通过
	var s_solo := _make_session()
	s_solo.companion = null
	s_solo.station_candidate = NpcModel.generate("npc_cand_solo", 20, s_solo.player_stats, "", s_solo.rules, s_solo.rng)
	var res_solo := s_solo.station_decline_candidate()
	_check(bool(res_solo.get("ok", false)) and s_solo.station_candidate == null, "独行无旅伴时婉拒候选应安全成功")

	# 7.5 校验玩家主动对话与动作的状态消耗已翻倍（实际扣减与 UI 展示同源）
	var s_cost := _make_session()
	var comp_c := NpcModel.generate("npcomp_c_test", 24, s_cost.player_stats, "knowledge", s_cost.rules, s_cost.rng)
	comp_c.affection = 85.0
	s_cost.companion = comp_c
	s_cost.survival["thirst"] = 80.0
	s_cost.survival["spirit"] = 80.0
	s_cost.survival["stamina"] = 80.0
	s_cost.companion_action_used_this_year = false
	var chat_r := s_cost.companion_chat(0, 2)
	_check(bool(chat_r.get("ok", false)) and is_equal_approx(float(s_cost.survival["thirst"]), 76.8) and is_equal_approx(float(s_cost.survival["spirit"]), 78.0) and is_equal_approx(float(s_cost.survival["stamina"]), 78.4),
		"主动聊天应扣减翻倍后的饮水-3.2/精神-2/体力-1.6（实测=%.1f/%.1f/%.1f）" % [float(s_cost.survival["thirst"]), float(s_cost.survival["spirit"]), float(s_cost.survival["stamina"])])
	s_cost.companion_action_used_this_year = false
	s_cost.survival["spirit"] = 80.0
	s_cost.survival["stamina"] = 80.0
	s_cost.companion_action("hug")
	_check(is_equal_approx(float(s_cost.survival["spirit"]), 76.0) and is_equal_approx(float(s_cost.survival["stamina"]), 76.8),
		"拥抱动作应扣减翻倍后的精神-4/体力-3.2（实测=%.1f/%.1f）" % [float(s_cost.survival["spirit"]), float(s_cost.survival["stamina"])])
	# 边界：动作达好感上限（hug 2/2）后自由互动不得再扣体力/精神，也不占年度名额
	comp_c.action_gain_counts["hug"] = 2
	s_cost.companion_action_used_this_year = false
	s_cost.survival["spirit"] = 70.0
	s_cost.survival["stamina"] = 65.0
	var free_r := s_cost.companion_action("hug")
	_check(bool(free_r.get("ok", false)) and bool(free_r.get("free_play", false)) and bool(free_r.get("capped", false)),
		"满次后拥抱应进入自由互动分支")
	_check(is_equal_approx(float(s_cost.survival["spirit"]), 70.0) and is_equal_approx(float(s_cost.survival["stamina"]), 65.0) and not s_cost.companion_action_used_this_year,
		"满次自由互动不得消耗体力/精神或年度名额（实测 spirit=%.1f stamina=%.1f）" % [float(s_cost.survival["spirit"]), float(s_cost.survival["stamina"])])
	var cbm := CompanionBubbleMenu.new()
	cbm.build()
	root.add_child(cbm)
	cbm.open_menu(s_cost, "action")
	await process_frame
	var cbm_btn_texts: Array[String] = []
	for child in cbm.find_children("*", "Button", true, false):
		cbm_btn_texts.append((child as Button).text)
	var cbm_joined := "\n".join(cbm_btn_texts)
	_check(cbm_joined.contains("拥抱 （自由互动 · 不耗状态）"), "达上限动作按钮应显示「自由互动 · 不耗状态」")
	_check(cbm_joined.contains("摸头 （精神−2 · 体力−1.6 · 0/2）"), "未达上限动作按钮应显示翻倍消耗与次数")
	cbm.queue_free()

	_check(CompanionSystem.format_interaction_cost("chat") == "饮水−3.2 · 精神−2 · 体力−1.6", "聊天消耗文案同步翻倍：%s" % CompanionSystem.format_interaction_cost("chat"))
	_check(CompanionSystem.format_interaction_cost("hug") == "精神−4 · 体力−3.2", "拥抱消耗文案同步翻倍：%s" % CompanionSystem.format_interaction_cost("hug"))
	_check(CompanionSystem.format_interaction_cost("pat_head") == "精神−2 · 体力−1.6", "摸头消耗文案同步翻倍：%s" % CompanionSystem.format_interaction_cost("pat_head"))
	_check(CompanionSystem.format_interaction_cost("confess") == "精神−6 · 体力−1.6", "表白消耗文案同步翻倍：%s" % CompanionSystem.format_interaction_cost("confess"))

	# 7.7 校验顶栏休息弯月多边形严格可三角剖分（零 Invalid polygon data）+ 退化参数边界
	var moon_pts := HudTopBar.RestIconButton._build_crescent_polygon(Vector2(20.0, 20.0), 10.0, Vector2(4.6, -2.4), 8.2, 24)
	var moon_tris := Geometry2D.triangulate_polygon(moon_pts)
	_check(moon_pts.size() >= 30 and not moon_tris.is_empty(), "顶栏休息月牙多边形必须严格简单且可三角剖分（pts=%d tris=%d）" % [moon_pts.size(), moon_tris.size()])
	var bad_moon := HudTopBar.RestIconButton._build_crescent_polygon(Vector2.ZERO, 10.0, Vector2(0.0, 0.0), 8.2, 24)
	_check(bad_moon.is_empty(), "两圆无交点退化参数应安全返回空多边形")

	# 7.8 校验 PauseMenu 局内暂停（有旅伴/无旅伴/空会话边界）零报错且展示准确摘要
	var pm_scene := load("res://scenes/ui/pause_menu.tscn") as PackedScene
	var pm := pm_scene.instantiate() as PauseMenu
	root.add_child(pm)
	await process_frame
	s_cost.age = 36
	s_cost.gold = 128
	comp_c.npc_name = "林溪"
	pm.open_pause(s_cost)
	_check(pm.visible and pm._status_bar.visible and pm._status_label.text.contains("36 岁") and pm._status_label.text.contains("128 金币") and pm._status_label.text.contains("同伴：林溪"),
		"有旅伴时 PauseMenu 必须正确展示摘要（实测=%s）" % pm._status_label.text)
	s_cost.companion = null
	pm.open_pause(s_cost)
	_check(pm._status_label.text.contains("独行旅途"), "独行时 PauseMenu 摘要应显示独行旅途（实测=%s）" % pm._status_label.text)
	pm.open_pause(null)
	_check(pm.visible and not pm._status_bar.visible, "传入 null 会话时 PauseMenu 应安全隐藏状态条不报错")
	pm.queue_free()

	# 7.6 校验坡岩专用着色器挂载且不再刷出扁平绿石盘 env_terrain_rockbank_01
	var reg_r := AssetRegistry.new()
	var rs_r := RoadStreamer.new()
	root.add_child(rs_r)
	rs_r.setup(reg_r, null, null)
	var rock_sh_p := rs_r.rock_season_mat.shader.resource_path if (rs_r.rock_season_mat != null and rs_r.rock_season_mat.shader != null) else ""
	_check(rock_sh_p.ends_with("stylized_slope_rock.gdshader"), "RoadStreamer 岩石材质必须挂载去绿风化坡岩 Shader（实测=%s）" % rock_sh_p)
	var found_rockbank := false
	for ch in rs_r.chunks_root.get_children():
		for sub in ch.get_children():
			if sub.name.to_lower().contains("rockbank"):
				found_rockbank = true
	_check(not found_rockbank, "土坡区块不得再生成突兀扁平绿石盘 env_terrain_rockbank_01")
	rs_r.queue_free()

	# 8. 校验通关寄语文案（ModalRouter + RecordsPanel 双入口统一）
	var expected_snippets := [
		"恭喜你，通关了。",
		"我们总在斤斤计较着什么，计较着工作与房贷，又幻想着诗与远方，又渴望着遇上人生最好的麦穗",
		"那个最高的得分，代表的就是你最爱的人生旅伴吗？条件最好的那个人，就是你最珍视的那支麦穗吗？",
		"或许再试玩几次，你就能刷新纪录，或者遇上更好的人。",
		"可惜，人生没有试玩。",
	]
	var joined_lib := "\n".join(ContentLibrary.VICTORY_EPILOGUE_PARAS)
	for snip in expected_snippets:
		_check(joined_lib.find(snip) >= 0, "ContentLibrary.VICTORY_EPILOGUE_PARAS 包含：%s" % snip.substr(0, 18))

	root.size = Vector2i(1920, 1080)
	var mr := ModalRouter.new()
	mr.build()
	root.add_child(mr)
	# 8a. 校验真实表白成功时 ending_data 自动写入旅伴完整六维属性
	var s_win := _make_session()
	var c_win := NpcModel.generate("npc_win_radar", 34, s_win.player_stats, "knowledge", s_win.rules, s_win.rng)
	c_win.npc_name = "丁浩然"
	c_win.h_base = 100.0
	c_win.affection = 100.0
	c_win.match_score = 95.0
	s_win.companion = c_win
	s_win.companion_action_used_this_year = false
	var cf_r := s_win.companion_confess()
	var cs_d: Dictionary = s_win.ending_data.get("companion_stats", {}) as Dictionary
	_check(bool(cf_r.get("accepted", false)) and cs_d.size() == 6 and cs_d.has("morality") and cs_d.has("knowledge"),
		"表白通关 ending_data 必须写入旅伴完整 6 维属性（size=%d）" % cs_d.size())

	s.ending_data = {
		"title": "停步 · 中年（30-49岁）",
		"body": "走过半程，风霜早把年少时的执念磨平了。",
		"victory": true,
		"final_score": 86.5,
		"base_score": 0.95,
		"partner_attr_score": 91.0,
		"age": 42,
		"companion_name": "丁浩然",
		"companion_stats": {"knowledge": 78, "physique": 64, "commerce": 52, "will": 85, "charm": 71, "morality": 68},
	}
	mr.show_modal("ending", s.ending_data, s)
	await process_frame
	await process_frame
	var card_sz: Vector2 = mr.card_panel.size
	var area_ratio: float = (card_sz.x * card_sz.y) / (1920.0 * 1080.0)
	_check(area_ratio >= 0.75, "通关结算面板面积必须占全屏 >= 75%%（实测 %.0fx%.0f = %.1f%%）" % [card_sz.x, card_sz.y, area_ratio * 100.0])
	var found_mr_radar := mr.find_child("CompanionHexRadar", true, false)
	_check(found_mr_radar != null and found_mr_radar.get_script() == _StatHexRadar, "ModalRouter 通关页必须挂载旅伴六维雷达图 CompanionHexRadar")
	var mr_texts: Array[String] = []
	_collect_label_texts(mr, mr_texts)
	var mr_joined := "\n".join(mr_texts)
	for snip in expected_snippets:
		_check(mr_joined.find(snip) >= 0, "ModalRouter 通关页完整呈现：%s" % snip.substr(0, 18))
	mr.show_modal("intro", {"title": "启程", "body": "测试"}, s)
	await process_frame
	_check(mr.card_panel.custom_minimum_size.x <= 660.0 and mr.title_lbl.visible, "切回普通弹窗后应自动恢复紧凑 640x430 尺寸与标题栏")
	mr.queue_free()

	var rp := RecordsPanel.new()
	var sm := SaveManager.new("user://test_ep_save.json", "user://test_ep_prefs.json", "user://test_ep_rec.json")
	sm.save_ending_record(s.ending_data, "测试旅人")
	sm.save_ending_record({"title": "独行终点", "body": "行至八十岁。", "victory": false, "final_score": 0.0, "age": 80}, "测试旅人")
	rp.build(sm)
	root.add_child(rp)
	rp.open_panel()
	await process_frame
	await process_frame
	var rp_card_sz: Vector2 = rp.card_panel.size
	var rp_area_ratio: float = (rp_card_sz.x * rp_card_sz.y) / (1920.0 * 1080.0)
	_check(rp_area_ratio >= 0.75, "RecordsPanel 回顾记录面板面积应占全屏 >= 75%%（实测 %.0fx%.0f = %.1f%%）" % [rp_card_sz.x, rp_card_sz.y, rp_area_ratio * 100.0])
	# 选中最新保存的通关记录（或切换索引）并验证通关双栏 + 独行记录边界
	var win_idx := -1
	var lose_idx := -1
	for ri in range(rp._records.size()):
		if bool(rp._records[ri].get("victory", false)):
			win_idx = ri
		else:
			lose_idx = ri
	_check(win_idx >= 0 and lose_idx >= 0, "回顾记录应同时载入通关与独行两条测试记录")
	rp._selected_idx = win_idx
	rp._render_all()
	await process_frame
	var found_rp_radar := rp.find_child("RecordCompanionHexRadar", true, false)
	_check(found_rp_radar != null and found_rp_radar.get_script() == _StatHexRadar, "RecordsPanel 回顾记录必须挂载旅伴六维雷达图 RecordCompanionHexRadar")
	var rp_texts: Array[String] = []
	_collect_label_texts(rp, rp_texts)
	var rp_joined := "\n".join(rp_texts)
	for snip in expected_snippets:
		_check(rp_joined.find(snip) >= 0, "RecordsPanel 回顾记录完整呈现：%s" % snip.substr(0, 18))
	rp._selected_idx = lose_idx
	rp._render_all()
	await process_frame
	var lose_texts: Array[String] = []
	_collect_label_texts(rp, lose_texts)
	_check("\n".join(lose_texts).contains("终局年龄：80 岁"), "非通关回顾记录切换渲染正常")
	rp.queue_free()
	for p in ["user://test_ep_save.json", "user://test_ep_prefs.json", "user://test_ep_rec.json"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	print("[DECLINE_BONUS_AND_EPILOGUE_SMOKE] passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
