extends SceneTree
## 正向 + 边界冒烟测试：
## 1) 玩家与旅伴交互动作动画时长翻倍、速度减半（0.5x），且不影响拾取动画与行走步频
## 2) 每次制作任何物品消耗 2 点饱腹与 1 点体力（含直接调用、物理背包交易、低值截断与失败不扣减）
## 3) 篝火/城镇制作面板标题单源展示单次制作消耗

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


func _collect_label_texts(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for c in node.get_children():
		_collect_label_texts(c, out)


func _run() -> void:
	var main_packed := load("res://scenes/main.tscn") as PackedScene
	var main_inst := main_packed.instantiate()
	root.add_child(main_inst)
	await process_frame
	await process_frame

	var ms: JourneySession = main_inst.session
	var mbi: BagInteraction = main_inst.bag_input
	var mview: PhysicalBagView = main_inst.hud.backpack_panel.plane_canvas
	var mw: TrailWorld = main_inst.world
	var bubble: WorldEncounterBubble = main_inst.hud.encounter_bubble

	# 0. 配置常量单源核验
	_assert(is_equal_approx(ms.rules.craft_hunger_cost, 2.0), "规则配置 craft_hunger_cost 应为 2.0")
	_assert(is_equal_approx(ms.rules.craft_stamina_cost, 1.0), "规则配置 craft_stamina_cost 应为 1.0")
	_assert(is_equal_approx(InteractionChoreographer.COMPANION_ACTION_SPEED, 0.5), "旅伴交互动画倍速应为 0.5")
	_assert(is_equal_approx(InteractionChoreographer.COMPANION_ACTION_DURATION_MULT, 2.0), "旅伴交互动画时长倍率应为 2.0")

	# 1. 制作消耗正向 + 边界测试
	ms.start_new_game(20261227, false)
	while ms.phase == JourneySession.Phase.CHILDHOOD:
		ms.pick_childhood_choice(0)
	ms.player_stats["knowledge"] = 60
	ms.survival["hunger"] = 80.0
	ms.survival["stamina"] = 70.0

	# 1a. 边界：行路期制作失败不得扣除饱腹/体力
	ms.phase = JourneySession.Phase.WALKING
	ms.bag.reset_as_bag("E09")
	ms.bag.try_add_item("W02", -1)
	ms.bag.try_add_item("W02", -1)
	var fail_walk := ms.craft_recipe("R002")
	_assert(not bool(fail_walk.get("ok", false)), "行路期应禁止制作")
	_assert(is_equal_approx(float(ms.survival["hunger"]), 80.0) and is_equal_approx(float(ms.survival["stamina"]), 70.0), "制作失败不得扣除饱腹或体力")

	# 1b. 正向：篝火直接制作食品 R002 (W02×2 -> W05) 扣 2 饱腹、1 体力
	ms.phase = JourneySession.Phase.STATION
	ms.station_type = "campfire"
	var r_food := ms.craft_recipe("R002")
	_assert(bool(r_food.get("ok", false)), "篝火制作 R002 果干应成功")
	_assert(is_equal_approx(float(ms.survival["hunger"]), 78.0), "制作果干后饱腹应为 78.0（实测 %.2f）" % float(ms.survival["hunger"]))
	_assert(is_equal_approx(float(ms.survival["stamina"]), 69.0), "制作果干后体力应为 69.0（实测 %.2f）" % float(ms.survival["stamina"]))
	_assert(not ms.logs.is_empty() and ms.logs.back().contains("饱腹-2") and ms.logs.back().contains("体力-1"), "制作日志应注明 饱腹-2、体力-1")

	# 1c. 正向：经由 BagInteraction 物理背包交易制作工艺品 R024 (M01+M02 -> C01) 扣 2 饱腹、1 体力
	ms.bag.reset_as_bag("E09")
	ms.bag.try_add_item("M01", -1)
	ms.bag.try_add_item("M02", -1)
	mview.bind(ms.bag, true)
	await process_frame
	mbi.run_action(&"craft_recipe", ["R024"])
	await process_frame
	_assert(ms.bag.count_item("C01") == 1, "物理交易制作 R024 应产出 1 件 C01")
	_assert(is_equal_approx(float(ms.survival["hunger"]), 76.0), "物理交易制作工艺品后饱腹应为 76.0（实测 %.2f）" % float(ms.survival["hunger"]))
	_assert(is_equal_approx(float(ms.survival["stamina"]), 68.0), "物理交易制作工艺品后体力应为 68.0（实测 %.2f）" % float(ms.survival["stamina"]))

	# 1d. 正向：制作工具 R062 (M01+M02+M03 -> T03) 同样扣 2 饱腹、1 体力
	ms.bag.reset_as_bag("E09")
	ms.bag.try_add_item("M01", -1)
	ms.bag.try_add_item("M02", -1)
	ms.bag.try_add_item("M03", -1)
	var r_tool := ms.craft_recipe("R062")
	_assert(bool(r_tool.get("ok", false)), "制作工具 R062 应成功")
	_assert(is_equal_approx(float(ms.survival["hunger"]), 74.0) and is_equal_approx(float(ms.survival["stamina"]), 67.0), "制作工具同样消耗 2 饱腹与 1 体力")

	# 1e. 边界：缺材料制作失败不得扣减
	var fail_mat := ms.craft_recipe("R062")
	_assert(not bool(fail_mat.get("ok", false)), "缺材料制作应失败")
	_assert(is_equal_approx(float(ms.survival["hunger"]), 74.0) and is_equal_approx(float(ms.survival["stamina"]), 67.0), "缺材料失败不得扣减饱腹/体力")

	# 1f. 边界：低饱腹/低体力时仍可烤鱼 R078，结果截断至 0.0 不变负
	ms.station_type = "town"
	ms.survival["hunger"] = 1.0
	ms.survival["stamina"] = 0.5
	ms.bag.reset_as_bag("E09")
	ms.bag.try_add_item("W13", -1)
	var r_low := ms.craft_recipe("R078")
	_assert(bool(r_low.get("ok", false)), "低饱腹/低体力时应允许在站点烤鱼不卡死")
	_assert(is_equal_approx(float(ms.survival["hunger"]), 0.0) and is_equal_approx(float(ms.survival["stamina"]), 0.0), "低值扣减后应安全截断为 0.0 不为负")

	# 2. UI 制作面板标题校验（篝火 + 城镇）
	ms.station_type = "campfire"
	bubble.show_mode("campfire", ms)
	bubble._show_craft = true
	bubble._last_render_stamp = -1
	bubble.refresh(ms)
	await process_frame
	var cf_texts: Array[String] = []
	_collect_label_texts(bubble, cf_texts)
	var has_cf_cost := false
	for t in cf_texts:
		if t.contains("每次饱腹-2 / 体力-1"):
			has_cf_cost = true
			break
	_assert(has_cf_cost, "篝火制作面板标题应显示「每次饱腹-2 / 体力-1」")

	ms.station_type = "town"
	bubble.show_mode("town", ms)
	bubble._show_craft = true
	bubble._last_render_stamp = -1
	bubble.refresh(ms)
	await process_frame
	var tw_texts: Array[String] = []
	_collect_label_texts(bubble, tw_texts)
	var has_tw_cost := false
	for t in tw_texts:
		if t.contains("每次饱腹-2 / 体力-1"):
			has_tw_cost = true
			break
	_assert(has_tw_cost, "城镇制作面板标题应显示「每次饱腹-2 / 体力-1」")

	# 3. 旅伴交互动作动画速度减半 (0.5x)、时长翻倍 (2.0x)
	bubble.close_all()
	main_inst.app_state = main_inst.AppState.PLAYING
	main_inst.main_menu.visible = false
	ms.phase = JourneySession.Phase.WALKING
	var npc := NpcModel.generate("npc_anim_test", 24, ms.player_stats, "charm", ms.rules, ms.rng)
	npc.joined_age = 20
	ms.companion = npc
	mw.set_world_mode(TrailWorld.WorldMode.GAMEPLAY)
	mw.sync_characters_appearance()
	await process_frame

	var pr := mw.player_rig
	var cr := mw.companion_rig
	var ch := mw.choreographer
	_assert(pr != null and cr != null and pr.anim_player != null and cr.anim_player != null, "主角与旅伴 3D 骨架与 AnimationPlayer 应就绪")

	var action_cases := [
		{"kind": "hug", "payload": {"success": true}, "p_clip": "Hug_A", "c_clip": "Hug_B", "floor": 3.20, "p_spd": 0.5, "c_spd": 0.5},
		{"kind": "pat_head", "payload": {"success": true}, "p_clip": "PatHead_Give", "c_clip": "PatHead_Recv", "floor": 2.80, "p_spd": 0.5, "c_spd": 0.5},
		{"kind": "sit_back", "payload": {"success": true}, "p_clip": "SitGround_Rest", "c_clip": "SitGround_Rest", "floor": 5.00, "p_spd": 0.5, "c_spd": 0.5},
		{"kind": "chat", "payload": {"success": true}, "p_clip": "Chat_Talk", "c_clip": "Chat_Talk", "floor": 2.60, "p_spd": 0.5, "c_spd": 0.47},
		{"kind": "gift", "payload": {"success": true}, "p_clip": "Give_Item", "c_clip": "Recv_Item", "floor": 2.20, "p_spd": 0.5, "c_spd": 0.5},
		{"kind": "take_item", "payload": {"success": true}, "p_clip": "Recv_Item", "c_clip": "Give_Item", "floor": 2.20, "p_spd": 0.5, "c_spd": 0.5},
		{"kind": "confess", "payload": {"success": true}, "p_clip": "Confess_Ask", "c_clip": "Hug_B", "floor": 3.20, "p_spd": 0.5, "c_spd": 0.5},
		{"kind": "farewell", "payload": {"success": true}, "p_clip": "Wave_Greet", "c_clip": "", "floor": 2.10, "p_spd": 0.5, "c_spd": 0.0},
	]

	for c in action_cases:
		var k: String = c["kind"]
		ch.start_companion_interaction(k, c["payload"], pr, cr)
		var p_clip: String = c["p_clip"]
		var c_clip: String = c["c_clip"]
		if k == "sit_back" and not pr.anim_player.has_animation("SitGround_Rest"):
			p_clip = "SitBack_Rest"
			c_clip = "SitBack_Rest"
		var exp_p_dur := (pr.anim_player.get_animation(p_clip).length / float(c["p_spd"])) if p_clip != "" else 0.0
		var exp_c_dur := (cr.anim_player.get_animation(c_clip).length / float(c["c_spd"])) if c_clip != "" else 0.0
		var exp_total := maxf(maxf(exp_p_dur, exp_c_dur), float(c["floor"]))
		_assert(is_equal_approx(pr.anim_player.speed_scale, float(c["p_spd"])), "%s 主角播放倍速应为 %.2f（实测 %.2f）" % [k, float(c["p_spd"]), pr.anim_player.speed_scale])
		if c_clip != "":
			_assert(is_equal_approx(cr.anim_player.speed_scale, float(c["c_spd"])), "%s 旅伴播放倍速应为 %.2f（实测 %.2f）" % [k, float(c["c_spd"]), cr.anim_player.speed_scale])
		_assert(is_equal_approx(ch._duration, exp_total), "%s 编排总时长应翻倍至 %.2fs（实测 %.2fs）" % [k, exp_total, ch._duration])
		_assert(pr._one_shot_remaining >= exp_p_dur - 0.01, "%s 主角单次动作剩余时长应为原长 2 倍（实测 %.2fs vs %.2fs）" % [k, pr._one_shot_remaining, exp_p_dur])

	# 3b. 拒绝动作（拥抱被拒）同样 0.5x 速度与 2x 时长
	ch.start_companion_interaction("hug", {"success": false}, pr, cr)
	var ref_len := cr.anim_player.get_animation("Refuse_Shy").length
	_assert(is_equal_approx(cr.anim_player.speed_scale, 0.5), "拒绝动作倍速应为 0.5")
	_assert(is_equal_approx(ch._duration, maxf(ref_len * 2.0, 1.90)), "拒绝动作时长应翻倍（实测 %.2fs）" % ch._duration)

	# 3c. 边界：路边拾取动画不受影响，仍为 1.0x 原速
	ch.cancel_transient_animations(pr, cr)
	ch.play_pickup_motion(pr, pr.global_position + Vector3(0.5, 0.2, -0.6), "W01", false, mw.registry, ["W01"], false)
	_assert(is_equal_approx(pr.anim_player.speed_scale, 1.0), "路边拾取动画倍速应保持 1.0（实测 %.2f）" % pr.anim_player.speed_scale)

	main_inst.queue_free()
	await process_frame

	print("[CRAFT_COST_AND_COMPANION_ANIM_SMOKE] passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
