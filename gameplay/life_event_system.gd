class_name LifeEventSystem
extends RefCounted
## V1.2 独立路途特殊事件系统（80个事件、3-5年触发、通用/单人/旅伴三池全局不重复、道德运气与[-4,+4]好感裁剪）


static func schedule_next_event_age(from_age: int, rules: GameRulesConfig, rng: RandomNumberGenerator) -> int:
	return from_age + rng.randi_range(rules.event_interval_min, rules.event_interval_max)


static func pick_event(session) -> Dictionary:
	var has_comp: bool = (session.companion != null)
	var specific_pool: String = "companion" if has_comp else "solo"
	var primary_pool: String = "general" if session.rng.randf() < session.rules.event_general_prob else specific_pool
	var fallback_pool: String = specific_pool if primary_pool == "general" else "general"

	for pool_name in [primary_pool, fallback_pool]:
		var pool_events := ContentLibrary.get_special_events_by_pool(pool_name)
		var avail: Array[Dictionary] = []
		for ev in pool_events:
			var eid := String(ev.get("id", ""))
			if eid != "" and not session.used_event_ids.has(eid):
				avail.append(ev)
		if not avail.is_empty():
			return avail[session.rng.randi_range(0, avail.size() - 1)]
	return {}


static func can_choose_option(session, opt: Dictionary) -> Dictionary:
	var cost_gold := int(opt.get("cost_gold", 0))
	if cost_gold > 0 and session.gold < cost_gold:
		return {"ok": false, "reason": "金币不足（需要 %d 金）。" % cost_gold}

	var cost_items: Array = opt.get("cost_items", [])
	if not cost_items.is_empty():
		var counts: Dictionary = session.bag.get_item_counts()
		for req in cost_items:
			var iid := String(req.get("item_id", ""))
			var qty := int(req.get("qty", 1))
			if int(counts.get(iid, 0)) < qty:
				return {"ok": false, "reason": "缺少物品：%s ×%d。" % [ItemsCatalog.get_item_name(iid), qty]}

	var req_status := String(opt.get("req_status", ""))
	if req_status != "":
		var min_v := float(opt.get("req_status_min", 0.0))
		if float(session.survival.get(req_status, 0.0)) < min_v:
			var lbl := String(SurvivalSystem.STATUS_LABELS.get(req_status, req_status))
			return {"ok": false, "reason": "%s不足（需要 ≥%.0f）。" % [lbl, min_v]}

	var req_stat := String(opt.get("req_stat", ""))
	if req_stat != "":
		var min_s := int(opt.get("req_stat_min", 0))
		if int(session.player_stats.get(req_stat, 0)) < min_s:
			return {"ok": false, "reason": "%s不足（需要 ≥%d）。" % [ContentLibrary.get_stat_label(req_stat), min_s]}

	return {"ok": true}


static func compute_option_probability(session, opt: Dictionary) -> float:
	if String(opt.get("result_type", "certain")) == "certain":
		return 1.0
	var p0 := float(opt.get("base_prob", 0.65))
	var check_stat := String(opt.get("check_stat", ""))
	var q: float = float(session.player_stats.get(check_stat, 40)) if check_stat != "" else 40.0
	var l_flag: float = 1.0 if bool(opt.get("morality_luck", false)) else 0.0
	var dm: float = float(session.player_stats.get("morality", 50))
	var p: float = p0 + float(session.rules.event_stat_slope) * (q - float(session.rules.event_stat_base)) \
		+ l_flag * float(session.rules.event_morality_amp) * (dm - 50.0) / 50.0
	return clampf(p, float(session.rules.event_prob_min), float(session.rules.event_prob_max))


static func resolve_option(session, ev: Dictionary, option_idx: int, hold_rewards := false) -> Dictionary:
	var options: Array = ev.get("options", [])
	if option_idx < 0 or option_idx >= options.size():
		return {"ok": false, "reason": "无效的事件选项。"}
	var opt: Dictionary = options[option_idx]
	var chk := can_choose_option(session, opt)
	if not bool(chk["ok"]):
		return chk

	# 0. 事件前快照（供 ROAD_CHECK 固有上限比例与确定性 G 快照使用）
	var pre_mind_ratio: float = TraitEffectEngine.get_inherent_state_ratio(session.survival, session.player_stats, "spirit")
	var req_status_key: String = String(opt.get("req_status", ""))
	var has_state_req: bool = (req_status_key != "")
	var pre_req_state_ratio: float = TraitEffectEngine.get_inherent_state_ratio(session.survival, session.player_stats, req_status_key) if has_state_req else -1.0
	var pre_g: float = session.companion.get_growth_multiplier(float(session.player_stats.get("charm", 33))) if session.companion != null else 1.0
	var has_item_cost: bool = not (opt.get("cost_items", []) as Array).is_empty()
	var pool_cn: String = String(TraitEffectEngine.POOL_KEY_TO_CN.get(String(ev.get("pool", "general")), "通用"))
	var check_stat_key: String = String(opt.get("check_stat", ""))
	var event_q_cn: String = String(TraitEffectEngine.STAT_KEY_TO_CN.get(check_stat_key, ""))
	var event_q_val: float = float(session.player_stats.get(check_stat_key, 40)) if check_stat_key != "" else -1.0
	var cur_progress: float = float(session.age) + clampf(session.year_elapsed_sec / maxf(1.0, session.rules.seconds_per_year), 0.0, 1.0)
	var event_elapsed: float = maxf(0.0, cur_progress - session.active_event_trigger_progress)

	# 1. 扣除前置消耗
	var cost_gold := int(opt.get("cost_gold", 0))
	if cost_gold > 0:
		session.gold = maxi(0, session.gold - cost_gold)
	for req in (opt.get("cost_items", []) as Array):
		var iid := String(req.get("item_id", ""))
		var qty := int(req.get("qty", 1))
		for _i in range(qty):
			session.bag.remove_first_item(iid)

	# 2. 判定成功/失败/必然分支（含 ROAD_CHECK 性格标签概率修正）
	var outcomes: Array = opt.get("outcomes", [])
	var chosen_outcome: Dictionary = {}
	var succeeded := true
	if String(opt.get("result_type", "certain")) == "certain":
		chosen_outcome = outcomes[0] if not outcomes.is_empty() else {}
	else:
		var p_base: float = float(opt.get("base_prob", 0.65))
		var p: float = compute_option_probability(session, opt)
		if session.companion != null:
			var road_chk_tr: Dictionary = TraitEffectEngine.evaluate(session.companion, "ROAD_CHECK", "CHECK_PP", {
				"eventQ": event_q_cn,
				"itemCost": has_item_cost,
				"pool": pool_cn,
				"stateReq": has_state_req,
				"requiredStateRatio": pre_req_state_ratio,
				"mindRatio": pre_mind_ratio,
				"pBase": p_base,
				"eventQValue": event_q_val,
				"eventElapsed": event_elapsed,
			}, false)
			var p_after: float = clampf(p + float(road_chk_tr.get("delta", 0.0)) / 100.0, float(session.rules.event_prob_min), float(session.rules.event_prob_max))
			if absf(p_after - p) > 0.0001:
				TraitEffectEngine.reveal_triggered_traits(session.companion, road_chk_tr.get("triggered_traits", []) as Array[String])
			p = p_after
		succeeded = (session.rng.randf() < p)
		var target_branch := "success" if succeeded else "fail"
		for o in outcomes:
			if String(o.get("branch", "")) == target_branch:
				chosen_outcome = o
				break
		if chosen_outcome.is_empty() and not outcomes.is_empty():
			chosen_outcome = outcomes[0]

	# 3. 结算属性（单一字典，杜绝道德双重叠加 Bug）
	var stats_delta: Dictionary = chosen_outcome.get("stats_delta", {})
	for k in stats_delta.keys():
		session.apply_player_stat_delta(String(k), int(stats_delta[k]))

	# 4. 结算生存状态
	var status_delta: Dictionary = chosen_outcome.get("status_delta", {})
	for k in status_delta.keys():
		if session.survival.has(k):
			session.survival[k] = float(session.survival[k]) + float(status_delta[k])
	SurvivalSystem.clamp_and_reset_recovered(
		session.survival, session.zero_years, session.player_stats, session.equipment
	)

	# 5. 结算金币
	var gold_delta := int(chosen_outcome.get("gold_delta", 0))
	if gold_delta != 0:
		session.gold = maxi(0, session.gold + gold_delta)

	# 6. 结算奖励物品（放得下直接进物理背包，放不下进入事件暂存区由玩家当场取舍）
	var added_items: Array[String] = []
	var staged_items: Array[String] = []
	var reward_cats: Array[String] = []
	var water_benefit: bool = float(status_delta.get("thirst", 0.0)) > 0.0
	for rew in (chosen_outcome.get("rewards", []) as Array):
		var iid := String(rew.get("item_id", ""))
		var r_spec: Dictionary = ItemsCatalog.get_item(iid)
		var r_cat_cn: String = String(ItemsCatalog.GIFT_CATEGORY_NAMES.get(String(r_spec.get("cat", "")), ""))
		if r_cat_cn != "" and not reward_cats.has(r_cat_cn):
			reward_cats.append(r_cat_cn)
		if float(r_spec.get("thirst", 0.0)) > 0.0:
			water_benefit = true
		var qty := int(rew.get("qty", 1))
		for _i in range(qty):
			var add_res: Dictionary = {"ok": false} if hold_rewards else session.bag.try_add_item(iid, -1)
			if bool(add_res["ok"]):
				added_items.append(iid)
			else:
				staged_items.append(iid)
				session.pending_event_rewards.append(iid)

	# 7. 结算旅伴附带好感（0年度互动消耗，不重置自然疏远，V1.4.22 含 ROAD_SETTLE 性格标签与 ±4 封顶防无效揭露）
	var comp_reaction := ""
	if session.companion != null:
		var npc: NpcModel = session.companion
		var base_d_raw: float = float(chosen_outcome.get("base_affection", 0.0))
		var d_base: float = base_d_raw
		var like_dom := String(chosen_outcome.get("like_dominant_stat", ""))
		var dislike_dom := String(chosen_outcome.get("dislike_dominant_stat", ""))
		if like_dom != "" and npc.dominant_stat == like_dom:
			d_base += 1.0
		if dislike_dom != "" and npc.dominant_stat == dislike_dom:
			d_base -= 1.0
		if npc.get_normalized_affection() >= 60.0 and d_base != 0.0:
			if d_base > 0.0:
				d_base += 1.0
			else:
				d_base -= 1.0

		var state_gains: Array[String] = []
		if float(status_delta.get("stamina", 0.0)) > 0.0:
			state_gains.append("体力")
		if float(status_delta.get("spirit", 0.0)) > 0.0:
			state_gains.append("精神")
		var m_delta: int = int(stats_delta.get("morality", 0))
		var moral_sign: String = "positive" if m_delta > 0 else ("negative" if m_delta < 0 else "")
		var branch_cn: String = "失败" if (String(opt.get("result_type", "certain")) != "certain" and not succeeded) else "成功"
		var raw_sign: String = "positive" if base_d_raw > 0.0 else ("negative" if base_d_raw < 0.0 else "")
		var road_settle_tr: Dictionary = TraitEffectEngine.evaluate(npc, "ROAD_SETTLE", "BASE_AFF", {
			"branch": branch_cn,
			"sign": raw_sign,
			"rewardCats": reward_cats,
			"moralSign": moral_sign,
			"stateGains": state_gains,
			"waterBenefit": water_benefit,
			"itemCost": has_item_cost,
		}, false)
		var tr_delta: float = float(road_settle_tr.get("delta", 0.0))

		var d_no_tr: float = roundf(d_base * pre_g) if d_base > 0.0 else d_base
		d_no_tr = clampf(d_no_tr, -session.rules.event_affection_clamp, session.rules.event_affection_clamp)
		var d_with_tr_raw: float = d_base + tr_delta
		var d: float = roundf(d_with_tr_raw * pre_g) if d_with_tr_raw > 0.0 else d_with_tr_raw
		d = clampf(d, -session.rules.event_affection_clamp, session.rules.event_affection_clamp)
		if absf(d - d_no_tr) > 0.0001:
			TraitEffectEngine.reveal_triggered_traits(npc, road_settle_tr.get("triggered_traits", []) as Array[String])

		if absf(d) > 0.001:
			CompanionSystem._apply_affection_delta(npc, d, session.rng)
			comp_reaction = "%s似乎颇赞同你的做法。" % npc.npc_name if d > 0.0 else "%s对这个决定略有些介怀。" % npc.npc_name

	# 标记事件已使用
	var eid := String(ev.get("id", ""))
	if eid != "" and not session.used_event_ids.has(eid):
		session.used_event_ids.append(eid)

	return {
		"ok": true,
		"event_id": eid,
		"event_title": String(ev.get("title", "")),
		"option_label": String(opt.get("label", "")),
		"succeeded": succeeded,
		"outcome_desc": String(chosen_outcome.get("desc", "")),
		"stats_delta": stats_delta,
		"status_delta": status_delta,
		"gold_delta": gold_delta,
		"added_items": added_items,
		"staged_items": staged_items,
		"companion_reaction": comp_reaction,
	}
