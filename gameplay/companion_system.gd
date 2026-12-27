class_name CompanionSystem
extends RefCounted
## V1.2 旅伴互动系统（聊天/送礼/拿取物品/亲密动作矩阵/主动告别/简化需求/自然疏远/低好感预警离队/告白）

const ACTION_LABELS: Dictionary = {
	"hold_hands": "牵手",
	"release_hands": "松开手",
	"hug": "拥抱",
	"pat_head": "摸头",
	"sit_back": "背靠背休息",
}

const ACTION_MATRIX: Dictionary = {
	# V1.3 §11.4 精确 20 格参数矩阵（p 为 0..1 基准概率）
	"hold_hands": [
		{"p": 0.20, "succ": 4.0, "fail": -4.0},
		{"p": 0.45, "succ": 5.0, "fail": -4.0},
		{"p": 0.70, "succ": 7.0, "fail": -4.0},
		{"p": 0.90, "succ": 8.0, "fail": -3.0},
		{"p": 0.97, "succ": 6.0, "fail": -3.0},
	],
	"hug": [
		{"p": 0.15, "succ": 4.0, "fail": -5.0},
		{"p": 0.40, "succ": 5.0, "fail": -5.0},
		{"p": 0.65, "succ": 7.0, "fail": -5.0},
		{"p": 0.88, "succ": 8.0, "fail": -4.0},
		{"p": 0.97, "succ": 7.0, "fail": -4.0},
	],
	"pat_head": [
		{"p": 0.15, "succ": 3.0, "fail": -3.0},
		{"p": 0.35, "succ": 4.0, "fail": -3.0},
		{"p": 0.60, "succ": 5.0, "fail": -3.0},
		{"p": 0.80, "succ": 6.0, "fail": -3.0},
		{"p": 0.95, "succ": 5.0, "fail": -2.0},
	],
	"sit_back": [
		{"p": 0.80, "succ": 3.0, "fail": -1.0},
		{"p": 0.90, "succ": 3.0, "fail": -1.0},
		{"p": 0.95, "succ": 4.0, "fail": -1.0},
		{"p": 0.98, "succ": 4.0, "fail": -1.0},
		{"p": 0.99, "succ": 3.0, "fail": -1.0},
	],
}

const REQUEST_FOOD_WATER_POOL: Array[String] = ["W01", "W02", "W03", "P01", "P02", "P03"]
const REQUEST_MATERIAL_POOL: Array[String] = ["M01", "M02", "M03", "M04"]
const REQUEST_CRAFT_POOL: Array[String] = ["C01", "C02", "C03"]

## V1.4.23 旅伴聊天与 6 项主动互动实时状态消耗（饮水 / 精神 / 体力翻倍调整）
const INTERACTION_COSTS: Dictionary = {
	"chat": {"thirst": 3.2, "hunger": 0.0, "spirit": 2.0, "stamina": 1.6},
	"hold_hands": {"thirst": 0.0, "hunger": 0.0, "spirit": 2.0, "stamina": 1.6},
	"pat_head": {"thirst": 0.0, "hunger": 0.0, "spirit": 2.0, "stamina": 1.6},
	"sit_back": {"thirst": 0.0, "hunger": 0.0, "spirit": 2.0, "stamina": 1.6},
	"hug": {"thirst": 0.0, "hunger": 0.0, "spirit": 4.0, "stamina": 3.2},
	"farewell": {"thirst": 0.0, "hunger": 0.0, "spirit": 4.0, "stamina": 1.6},
	"confess": {"thirst": 0.0, "hunger": 0.0, "spirit": 6.0, "stamina": 1.6},
}


static func format_interaction_cost(kind: String) -> String:
	var c: Dictionary = INTERACTION_COSTS.get(kind, {})
	if c.is_empty():
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for k in ["thirst", "hunger", "spirit", "stamina"]:
		var v: float = float(c.get(k, 0.0))
		if v > 0.0:
			var val_str: String = str(int(round(v))) if is_equal_approx(v, roundf(v)) else ("%.1f" % v)
			parts.append("%s−%s" % [String(SurvivalSystem.STATUS_LABELS.get(k, k)), val_str])
	return " · ".join(parts)


static func _apply_interaction_cost(session, kind: String) -> void:
	var c: Dictionary = INTERACTION_COSTS.get(kind, {})
	if c.is_empty():
		return
	for k in ["thirst", "hunger", "spirit", "stamina"]:
		var cost: float = float(c.get(k, 0.0))
		if cost > 0.0 and session.survival.has(k):
			session.survival[k] = maxf(0.0, float(session.survival[k]) - cost)


static func _apply_affection_delta(npc: NpcModel, delta: float, rng: RandomNumberGenerator = null) -> Dictionary:
	var old_stage: int = npc.get_relation_stage_index()
	npc.affection = clampf(npc.affection + delta, 0.0, maxf(1.0, npc.h_base))
	if npc.get_normalized_affection() >= 18.0:
		npc.low_affection_warned = false
	var new_stage: int = npc.get_relation_stage_index()
	var clue: String = npc.try_unlock_stage_clue()
	var unlocked_traits: Array[Dictionary] = []
	if new_stage > old_stage:
		for s_idx in range(old_stage + 1, new_stage + 1):
			var tr_entry: Dictionary = npc.reveal_one_unrevealed_trait_for_stage(s_idx, rng)
			if not tr_entry.is_empty():
				unlocked_traits.append(tr_entry)
				var t_note: String = "性格印象「%s」：%s" % [String(tr_entry["name"]), String(tr_entry["desc"])]
				clue = t_note if clue == "" else (clue + "；" + t_note)
	return {
		"stage_changed": new_stage != old_stage,
		"stage_up": new_stage > old_stage,
		"new_stage_name": npc.get_relation_stage_name(),
		"unlocked_clue": clue,
		"unlocked_traits": unlocked_traits,
	}


static func _pick_line(arr: Array, rng: RandomNumberGenerator, fallback: String) -> String:
	if arr.is_empty():
		return fallback
	var pick := String(arr[rng.randi_range(0, arr.size() - 1)])
	return pick if pick != "" else fallback


static func _pick_indexed_line(arr: Array, idx: int, fallback: String) -> String:
	if arr.is_empty():
		return fallback
	var pick := String(arr[clampi(idx, 0, arr.size() - 1)])
	return pick if pick != "" else fallback


static func do_chat(session, topic_idx: int, option_idx: int) -> Dictionary:
	var chk := Validators.can_do_companion_action(session)
	if not bool(chk["ok"]):
		return chk
	var topics := ContentLibrary.get_chat_topics()
	var topic: Dictionary = topics[clampi(topic_idx, 0, topics.size() - 1)]
	var npc: NpcModel = session.companion
	var topic_id := String(topic.get("id", ""))
	if topic_id != "" and not npc.used_chat_ids.has(topic_id):
		npc.used_chat_ids.append(topic_id)
	var g: float = npc.get_growth_multiplier(float(session.player_stats.get("charm", 33)))
	var stage_idx: int = npc.get_relation_stage_index()
	# 提交前固有上限精神快照（供 TR268_03/04 使用）
	var mind_ratio: float = TraitEffectEngine.get_inherent_state_ratio(session.survival, session.player_stats, "spirit")
	var topic_cn: String = String(topic.get("category_cn", topic.get("theme", topic.get("category", ""))))
	var topic_cnt: int = npc.get_recent_topic_count(topic_cn, session.age)

	var delta: float = 0.0
	var tier_label: String = ""
	var reaction_text: String = ""
	var choice_str: String = "A" if option_idx == 0 else ("B" if option_idx == 1 else "C")
	var rank_str: String = "reserve"
	var stat_key: String = ""
	var attr_cn: String = ""
	var base_d: float = 0.0

	if option_idx == 2:
		# V1.3 §11.2 保底/低风险（倾听/附和）：基准 +2，乘以成长系数 G 后取整
		base_d = 2.0
		rank_str = "reserve"
		tier_label = "温和倾听"
		var opt_c: Dictionary = topic.get("opt_c", {}) as Dictionary
		var fb_c := String(opt_c.get("fb", ""))
		reaction_text = fb_c if fb_c != "" else ("你安静地听着%s说完，对方轻轻点头，神色放松了不少。" % npc.npc_name)
	else:
		var opt_key := "opt_a" if option_idx == 0 else "opt_b"
		var opt: Dictionary = topic.get(opt_key, {}) as Dictionary
		stat_key = String(opt.get("stat", "knowledge"))
		attr_cn = String(TraitEffectEngine.STAT_KEY_TO_CN.get(stat_key, ""))
		var pk := float(session.player_stats.get(stat_key, 33))
		var nk := float(npc.stats.get(stat_key, 50))
		var eps: float = session.rng.randf_range(-8.0, 8.0)
		var q := 0.55 * pk + 0.25 * nk + 0.20 * npc.match_score + eps
		var diff_val: float = 40.0
		if opt.has("threshold"):
			diff_val = float(opt.get("threshold", 40.0))
		else:
			var diff_tier := clampi(int(opt.get("diff_tier", topic.get("diff_tier", 0))), 0, session.rules.chat_difficulties.size() - 1)
			diff_val = float(session.rules.chat_difficulties[diff_tier])
		# V1.4.22 CHAT_CHECK 性格标签检定点修正
		var chat_chk_tr: Dictionary = TraitEffectEngine.evaluate(npc, "CHAT_CHECK", "CHECK_Q", {
			"answerAttr": attr_cn,
			"difficulty": int(round(diff_val)),
			"topic": topic_cn,
			"mindRatio": mind_ratio,
		}, true)
		q += float(chat_chk_tr.get("delta", 0.0))
		var margin := q - diff_val
		var fb_arr: Array = opt.get("fb", []) as Array
		if margin >= 12.0:
			base_d = 9.0
			rank_str = "deep"
			tier_label = "共鸣"
			reaction_text = _pick_indexed_line(fb_arr, 0, "%s眼睛一亮，顺着你的想法越聊越深，你们彼此都觉得十分投缘。" % npc.npc_name)
		elif margin >= 0.0:
			base_d = 6.0
			rank_str = "recognize"
			tier_label = "认可"
			reaction_text = _pick_indexed_line(fb_arr, 1, "%s认真回应了你的见解，一路上气氛轻松融洽。" % npc.npc_name)
		elif margin >= -12.0:
			base_d = 2.0
			rank_str = "reserve"
			tier_label = "保留"
			reaction_text = _pick_indexed_line(fb_arr, 2, "%s随口接了几句，对话虽不热烈，但也算平和自然。" % npc.npc_name)
		else:
			base_d = -4.0
			rank_str = "mismatch"
			tier_label = "不合拍"
			reaction_text = _pick_indexed_line(fb_arr, 3, "你们在这一话题上想法颇有分歧，%s沉默了一会儿，话题便淡了下来。" % npc.npc_name)

	# V1.4.22 CHAT_SETTLE 性格标签基础好感修正
	var chat_settle_tr: Dictionary = TraitEffectEngine.evaluate(npc, "CHAT_SETTLE", "BASE_AFF", {
		"answerAttr": attr_cn,
		"rank": rank_str,
		"stage": stage_idx,
		"sign": "positive" if base_d > 0.0 else "negative",
		"topic": topic_cn,
		"choice": choice_str,
		"answerIsDominant": (stat_key != "" and stat_key == npc.dominant_stat),
		"answerIsWeakest": (stat_key != "" and stat_key == npc.weakness_stat),
		"topicCount": topic_cnt,
	}, true)
	base_d += float(chat_settle_tr.get("delta", 0.0))
	delta = roundf(base_d * g) if base_d > 0.0 else base_d
	npc.record_chat_topic(topic_cn, session.age)

	_apply_interaction_cost(session, "chat")
	session.companion_action_used_this_year = true
	session.interacted_with_companion_this_year = true
	session.chatted_with_companion_this_year = true
	npc.years_without_interaction = 0
	npc.years_without_chat = 0
	npc.chat_count += 1
	var st: Dictionary = _apply_affection_delta(npc, delta, session.rng)
	if delta < 0.0:
		npc.last_negative_event = {
			"age": session.age,
			"reason": "chat",
			"txn_id": "chat_%d_%d" % [session.age, npc.chat_count],
			"explained": false,
		}

	var unlocked_clue := String(st.get("unlocked_clue", ""))
	var reveal_slot := String(topic.get("reveal_slot", ""))
	if reveal_slot != "":
		var rev := npc.try_trigger_info_reveal(reveal_slot)
		if bool(rev.get("triggered", false)):
			var rev_line := String(rev.get("line", ""))
			if rev_line != "":
				reaction_text += "\n" + rev_line
			var rev_sum := String(rev.get("hint_summary", ""))
			if rev_sum != "":
				unlocked_clue = rev_sum if unlocked_clue == "" else (unlocked_clue + "；" + rev_sum)

	return {
		"ok": true,
		"tier_label": tier_label,
		"narrative": reaction_text,
		"stage_changed": st["stage_changed"],
		"new_stage_name": st["new_stage_name"],
		"unlocked_clue": unlocked_clue,
	}


static func do_gift(session, uid: int) -> Dictionary:
	var chk := Validators.can_gift_instance(session, uid)
	if not bool(chk["ok"]):
		return chk
	var npc: NpcModel = session.companion
	var inst: Dictionary = session.bag.remove_instance_by_uid(uid)
	var item_id := String(inst.get("item_id", ""))
	var dur := int(inst.get("durability", 0))
	var max_dur := int(inst.get("max_durability", 0))
	var spec := ItemsCatalog.get_item(item_id)
	var cat := String(spec.get("cat", "material"))
	var cat_name := String(ItemsCatalog.GIFT_CATEGORY_NAMES.get(cat, cat))
	var item_name := ItemsCatalog.get_item_name(item_id)
	var stage_idx := npc.get_relation_stage_index()
	var is_high := stage_idx >= 2 or npc.get_normalized_affection() >= 40.0

	var fulfilled_request := false
	var delta := 0.0
	var reaction := ""
	if not npc.active_request.is_empty() and String(npc.active_request.get("item_id", "")) == item_id:
		fulfilled_request = true
		var req_elapsed: int = maxi(0, session.age - int(npc.active_request.get("asked_age", session.age)))
		npc.active_request.clear()
		npc.req_fulfill_count += 1
		# V1.3 §11.3：满足当前需求基础 +6，适用成长系数 G，不触发重复衰减 R；叠加 REQUEST_FULFILL 性格标签
		var g_req: float = npc.get_growth_multiplier(float(session.player_stats.get("charm", 33)))
		var req_tr: Dictionary = TraitEffectEngine.evaluate(npc, "REQUEST_FULFILL", "BASE_AFF", {
			"itemCat": cat_name,
			"requestElapsed": req_elapsed,
		}, true)
		var base_req: float = 6.0 + float(req_tr.get("delta", 0.0))
		delta = roundf(base_req * g_req) if base_req > 0.0 else base_req
		var req_tpl := _pick_line(
			ContentLibrary.get_req_share_feedback("REQ_FULFILL", is_high),
			session.rng,
			"%s接过正急需的「{item_name}」，神情明显一暖，连声道谢。" % npc.npc_name
		)
		reaction = req_tpl.replace("{item_name}", item_name)
	else:
		npc.gift_count += 1
		var base_d: float = npc.get_gift_base_delta(item_id)
		var tier: String = npc.get_gift_tier(item_id)
		if tier == "favorite" or tier == "like":
			npc.liked_gift_count += 1
			npc.record_known_pref("偏爱「%s」" % cat_name)
		elif tier == "dislike" or tier == "hate":
			npc.record_known_pref("不太喜欢「%s」" % cat_name)
		var recent_cnt: int = 0
		for h in npc.gift_history:
			if String(h.get("cat", "")) == cat and (session.age - int(h.get("age", -99))) < 4:
				recent_cnt += 1
		var dur_ratio: float = (float(dur) / float(max_dur)) if max_dur > 0 else -1.0
		# V1.4.22 GIFT_SETTLE 性格标签基础好感修正
		var gift_tr: Dictionary = TraitEffectEngine.evaluate(npc, "GIFT_SETTLE", "BASE_AFF", {
			"item": item_id,
			"itemCat": cat_name,
			"craftable": TraitEffectEngine.is_item_craftable(item_id),
			"sign": "positive" if base_d > 0.0 else "negative",
			"recentGiftCount": recent_cnt,
			"durRatio": dur_ratio,
			"buyPrice": int(spec.get("buy", 0)),
			"itemEnergy": float(spec.get("stamina", 0.0)),
			"itemMind": float(spec.get("spirit", 0.0)),
		}, true)
		base_d += float(gift_tr.get("delta", 0.0))
		if base_d > 0.0:
			var g := npc.get_growth_multiplier(float(session.player_stats.get("charm", 33)))
			var r_rep := 1.0 if recent_cnt == 0 else (0.6 if recent_cnt == 1 else 0.3)
			var r_cond := 1.0
			if max_dur > 0:
				r_cond = 0.5 + 0.5 * (float(dur) / float(max_dur))
			delta = roundf(base_d * g * r_rep * r_cond)
		else:
			delta = base_d
		var v146_gift := ContentLibrary.get_gift_feedback(tier, stage_idx)
		if v146_gift != "":
			reaction = v146_gift
		else:
			match tier:
				"favorite":
					reaction = "%s看到「%s」时难掩惊喜，小心翼翼地收进了行囊。" % [npc.npc_name, item_name]
				"like":
					reaction = "%s笑着收下了「%s」，表示正好合心意。" % [npc.npc_name, item_name]
				"neutral":
					reaction = "%s礼貌地道了谢，把「%s」收好。" % [npc.npc_name, item_name]
				"dislike":
					reaction = "%s微微蹙眉，虽然收下了「%s」，但似乎并不太合心意。" % [npc.npc_name, item_name]
				_:
					reaction = "%s神色明显有些抗拒，勉强收下「%s」后气氛冷了不少。" % [npc.npc_name, item_name]

	npc.gift_history.append({"age": session.age, "cat": cat})
	# 非消耗品放入旅伴 E09 物理小包（记为礼物，不可反向拿取）；消耗品可直接用掉或有空再装
	if not ItemsCatalog.is_consumable(item_id):
		npc.bag.try_add_item(item_id, dur, true, false)
	elif npc.bag.can_fit_item(item_id):
		npc.bag.try_add_item(item_id, dur, true, false)

	session.companion_action_used_this_year = true
	session.interacted_with_companion_this_year = true
	npc.years_without_interaction = 0
	var st := _apply_affection_delta(npc, delta, session.rng)
	return {
		"ok": true,
		"item_id": item_id,
		"fulfilled_request": fulfilled_request,
		"narrative": reaction,
		"stage_changed": st["stage_changed"],
		"new_stage_name": st["new_stage_name"],
		"unlocked_clue": st["unlocked_clue"],
	}


static func do_take_npc_item(session, npc_item_uid: int) -> Dictionary:
	var chk := Validators.can_take_npc_item(session, npc_item_uid)
	if not bool(chk["ok"]):
		return chk
	var npc: NpcModel = session.companion
	var p_agree: float = Validators.get_take_item_agree_probability(npc)
	var is_high: bool = npc.get_relation_stage_index() >= 2 or npc.get_normalized_affection() >= 40.0

	var preview_item_id: String = ""
	var preview_item_name: String = "这份物资"
	for pinst in npc.bag.instances:
		if int(pinst.get("uid", -1)) == npc_item_uid:
			preview_item_id = String(pinst.get("item_id", ""))
			preview_item_name = ItemsCatalog.get_item_name(preview_item_id)
			break

	# V1.4.22 SHARE_CHECK 性格标签概率修正（含 TR259_01 固有上限低状态快照）
	var p_spec: Dictionary = ItemsCatalog.get_item(preview_item_id) if preview_item_id != "" else {}
	var p_cat_cn: String = String(ItemsCatalog.GIFT_CATEGORY_NAMES.get(String(p_spec.get("cat", "")), ""))
	var min_restored_ratio: float = 100.0
	for sk in ["thirst", "hunger", "stamina", "spirit"]:
		if float(p_spec.get(sk, 0.0)) > 0.0:
			var r_sk: float = TraitEffectEngine.get_inherent_state_ratio(session.survival, session.player_stats, sk)
			min_restored_ratio = minf(min_restored_ratio, r_sk)
	var sh_tr: Dictionary = TraitEffectEngine.evaluate(npc, "SHARE_CHECK", "CHECK_PP", {
		"stage": npc.get_relation_stage_index(),
		"itemCat": p_cat_cn,
		"itemWater": float(p_spec.get("thirst", 0.0)),
		"restoreStateMinRatio": min_restored_ratio,
	}, true)
	p_agree = clampf(p_agree + float(sh_tr.get("delta", 0.0)) / 100.0, 0.05, 0.99)
	var agreed: bool = session.rng.randf() < p_agree

	session.companion_action_used_this_year = true
	session.interacted_with_companion_this_year = true
	npc.years_without_interaction = 0

	if agreed:
		var inst: Dictionary = npc.bag.remove_instance_by_uid(npc_item_uid)
		var item_id := String(inst.get("item_id", ""))
		var dur := int(inst.get("durability", -1))
		var item_name := ItemsCatalog.get_item_name(item_id)
		session.bag.try_add_item(item_id, dur, false, false)
		npc.share_count += 1
		var acc_tpl := _pick_line(
			ContentLibrary.get_req_share_feedback("TAKE_ACCEPT", is_high),
			session.rng,
			"%s爽快地把「{item_name}」递给了你，嘱咐你路上用得上。" % npc.npc_name
		)
		return {
			"ok": true,
			"agreed": true,
			"item_id": item_id,
			"narrative": acc_tpl.replace("{item_name}", item_name),
		}
	else:
		var sr_tr: Dictionary = TraitEffectEngine.evaluate(npc, "SHARE_REFUSE", "RAW_AFF", {}, true)
		var refuse_delta: float = -2.0 + float(sr_tr.get("delta", 0.0))
		var st := _apply_affection_delta(npc, refuse_delta, session.rng)
		var ref_tpl := _pick_line(
			ContentLibrary.get_req_share_feedback("TAKE_REFUSE", is_high),
			session.rng,
			"%s护住行囊婉拒了你的请求，神情略有些介意。" % npc.npc_name
		)
		return {
			"ok": true,
			"agreed": false,
			"item_id": "",
			"narrative": ref_tpl.replace("{item_name}", preview_item_name),
			"stage_changed": st["stage_changed"],
			"new_stage_name": st["new_stage_name"],
		}


static func do_action(session, action_id: String) -> Dictionary:
	var chk := Validators.can_perform_companion_action(session, action_id)
	if not bool(chk["ok"]):
		return chk
	var npc: NpcModel = session.companion

	# 1. 随时免费取消牵手（不耗年度名额、不扣好感）
	if action_id == "release_hands":
		npc.is_holding_hands = false
		return {
			"ok": true,
			"action_id": "release_hands",
			"success": true,
			"free_play": true,
			"capped": false,
			"holding_hands": false,
			"affection_delta": 0.0,
			"narrative": "你轻轻松开了%s的手，两人继续并肩走在麦田路上。" % npc.npc_name,
			"stage_changed": false,
			"new_stage_name": npc.get_relation_stage_name(),
			"unlocked_clue": "",
		}

	# 2. 该动作已达加好感上限（牵手 1 次 / 其余动作 2 次）：仍可随时自由互动演出，好感 +0、不耗年度名额，也不消耗体力/精神
	if bool(chk.get("capped", false)):
		if action_id == "hold_hands":
			npc.is_holding_hands = true
		var stage_cap := npc.get_relation_stage_index()
		var fb_cap: Dictionary = ContentLibrary.get_intimacy_feedback(action_id, stage_cap)
		var lbl_cap := String(ACTION_LABELS.get(action_id, action_id))
		var fallback_cap := "你自然地再次牵起%s的手，两人十指相扣继续前行。" % npc.npc_name if action_id == "hold_hands" else "你与%s轻柔地「%s」，彼此间早已十分默契。" % [npc.npc_name, lbl_cap]
		var cap_msg := _pick_line(fb_cap.get("accept", []) as Array, session.rng, fallback_cap)
		return {
			"ok": true,
			"action_id": action_id,
			"success": true,
			"free_play": true,
			"capped": true,
			"holding_hands": npc.is_holding_hands,
			"affection_delta": 0.0,
			"narrative": cap_msg,
			"stage_changed": false,
			"new_stage_name": npc.get_relation_stage_name(),
			"unlocked_clue": "",
		}

	# 3. 尚未达加好感上限：按 V1.3 20 格参数矩阵判定；仅成功加分才计入上限，牵手成功后保持持续牵手态
	var stage_idx: int = npc.get_relation_stage_index()
	var row: Dictionary = (ACTION_MATRIX[action_id] as Array)[clampi(stage_idx, 0, 4)]
	var p_base_act: float = float(row["p"])
	var act_cn: String = String(TraitEffectEngine.ACTION_ID_TO_CN.get(action_id, action_id))
	var energy_ratio: float = TraitEffectEngine.get_inherent_state_ratio(session.survival, session.player_stats, "stamina")
	var p: float = clampf(p_base_act + 0.0018 * (npc.match_score - 50.0), 0.05, 0.99)
	var act_chk_tr: Dictionary = TraitEffectEngine.evaluate(npc, "ACTION_CHECK", "CHECK_PP", {
		"act": act_cn,
		"stage": stage_idx,
		"pBase": p_base_act,
		"energyRatio": energy_ratio,
	}, true)
	p = clampf(p + float(act_chk_tr.get("delta", 0.0)) / 100.0, 0.05, 0.99)
	var success: bool = session.rng.randf() < p

	var recent_cnt: int = 0
	for h in npc.action_history:
		if String(h.get("action", "")) == action_id and (session.age - int(h.get("age", -99))) < 2:
			recent_cnt += 1
	var r_rep: float = 1.0 if recent_cnt == 0 else (0.65 if recent_cnt == 1 else 0.35)
	var g: float = npc.get_growth_multiplier(float(session.player_stats.get("charm", 33)))
	var base_act: float = float(row["succ"]) if success else float(row["fail"])
	var act_settle_tr: Dictionary = TraitEffectEngine.evaluate(npc, "ACTION_SETTLE", "BASE_AFF", {
		"act": act_cn,
		"stage": stage_idx,
		"outcome": "accept" if success else "refuse",
		"sign": "positive" if success else "negative",
		"recentActCount": recent_cnt,
	}, true)
	base_act += float(act_settle_tr.get("delta", 0.0))
	var delta: float = roundf(base_act * g * r_rep) if (success and base_act > 0.0) else base_act

	npc.action_history.append({"age": session.age, "action": action_id})
	if success:
		npc.action_gain_counts[action_id] = npc.get_action_gain_count(action_id) + 1
		npc.intimacy_count += 1
		if action_id == "hold_hands":
			npc.is_holding_hands = true

	_apply_interaction_cost(session, action_id)
	session.companion_action_used_this_year = true
	session.interacted_with_companion_this_year = true
	npc.years_without_interaction = 0
	var st: Dictionary = _apply_affection_delta(npc, delta, session.rng)

	var label := String(ACTION_LABELS.get(action_id, action_id))
	var fb_dict := ContentLibrary.get_intimacy_feedback(action_id, stage_idx)
	var narrative := ""
	if success:
		var fb_fallback: String = "你轻轻握住%s的手，对方微微一笑没有躲开，你们牵着手继续走下去。" % npc.npc_name if action_id == "hold_hands" else "你试着与%s「%s」，对方没有躲开，反而报以温和的回应。" % [npc.npc_name, label]
		narrative = _pick_line(fb_dict.get("accept", []) as Array, session.rng, fb_fallback)
	else:
		npc.last_negative_event = {
			"age": session.age,
			"reason": "intimacy",
			"txn_id": "act_%s_%d" % [action_id, session.age],
			"explained": false,
		}
		narrative = _pick_line(fb_dict.get("refuse", []) as Array, session.rng, "你试着与%s「%s」，对方略显局促地避开了，空气一时有些尴尬。" % [npc.npc_name, label])
	return {
		"ok": true,
		"action_id": action_id,
		"success": success,
		"free_play": false,
		"capped": false,
		"holding_hands": npc.is_holding_hands,
		"affection_delta": delta,
		"narrative": narrative,
		"stage_changed": st["stage_changed"],
		"new_stage_name": st["new_stage_name"],
		"unlocked_clue": st["unlocked_clue"],
	}


static func detach_companion(session, extra_logs: Variant = null) -> void:
	## 统一旅伴离队收口：归还代背原物、清理待确认要约、松开牵手、写入 departed_ids 并清空 companion
	if session == null or session.companion == null:
		return
	var npc: NpcModel = session.companion
	npc.is_holding_hands = false
	if session.npc_director != null:
		var ret: Dictionary = session.npc_director.try_return_assisted_item(session, true)
		var ret_line := String(ret.get("line", ""))
		if ret_line != "":
			if extra_logs is Array:
				(extra_logs as Array).append(ret_line)
			else:
				session.append_log(ret_line)
		session.npc_director.clear_companion_transient_offers()
	if not session.departed_ids.has(npc.id):
		session.departed_ids.append(npc.id)
	session.companion = null


static func do_farewell(session) -> Dictionary:
	var chk: Dictionary = Validators.can_do_companion_action(session)
	if not bool(chk["ok"]):
		return chk
	var npc: NpcModel = session.companion
	var name_str: String = npc.npc_name
	var app_snap: Dictionary = npc.appearance.duplicate(true)
	var age_snap: int = npc.age
	var aff_snap: float = npc.get_normalized_affection()
	var leave_idx: int = 0 if aff_snap < 20.0 else (1 if aff_snap < 60.0 else 2)
	var leave_msg: String = _pick_indexed_line(
		ContentLibrary.get_lifecycle_lines("LEAVE_VOLUNTARY"),
		leave_idx,
		"你向%s郑重道别，彼此挥手后各自踏上了前路。" % name_str
	)
	_apply_interaction_cost(session, "farewell")
	detach_companion(session)
	session.companion_action_used_this_year = true
	return {
		"ok": true,
		"departed_name": name_str,
		"departed_appearance": app_snap,
		"departed_age": age_snap,
		"narrative": leave_msg,
	}


static func do_confess(session) -> Dictionary:
	var chk: Dictionary = Validators.can_confess(session)
	if not bool(chk["ok"]):
		return chk
	var npc: NpcModel = session.companion
	var p_accept: float = Validators.get_confession_probability(npc)
	_apply_interaction_cost(session, "confess")
	session.companion_action_used_this_year = true
	session.interacted_with_companion_this_year = true
	npc.years_without_interaction = 0

	if session.rng.randf() < p_accept:
		npc.is_holding_hands = true
		var score_data: Dictionary = npc.get_final_score(float(session.player_stats.get("morality", 33)), session.rules)
		var win_idx: int = 0 if session.age < 30 else 1
		var win_line: String = _pick_indexed_line(
			ContentLibrary.get_lifecycle_lines("CONFESS_SUCCESS"),
			win_idx,
			"%s停下脚步望向你，轻声答应了你的心意。你们携手走向麦田尽头。" % npc.npc_name
		)
		return {
			"ok": true,
			"accepted": true,
			"left": false,
			"score_data": score_data,
			"narrative": win_line,
		}

	var p_leave: float = Validators.get_confession_reject_leave_probability(npc)
	var cl_tr: Dictionary = TraitEffectEngine.evaluate(npc, "CONFESS_LEAVE_CHECK", "CHECK_PP", {}, true)
	p_leave = clampf(p_leave + float(cl_tr.get("delta", 0.0)) / 100.0, 0.01, 0.95)
	if session.rng.randf() < p_leave:
		var name_str: String = npc.npc_name
		var app_snap: Dictionary = npc.appearance.duplicate(true)
		var age_snap: int = npc.age
		npc.is_holding_hands = false
		if not npc.retention_used and session.age < session.rules.end_age - 1:
			session.pending_companion_retain = {
				"reason": "confess_reject",
				"npc_name": name_str,
				"affection": npc.affection,
				"extended_years": npc.extended_years,
				"line": "%s沉默了许久，轻声婉拒了你的心意：“这样走下去怕是会彼此尴尬……我想，还是在这里道别吧。”" % name_str,
			}
			return {
				"ok": true,
				"accepted": false,
				"left": false,
				"retain_pending": true,
				"narrative": String(session.pending_companion_retain["line"]),
			}
		detach_companion(session)
		var leave_line: String = _pick_line(
			ContentLibrary.get_lifecycle_lines("CONFESS_LEAVE"),
			session.rng,
			"%s沉默了许久，婉拒了你的心意，并决定就此分道扬镳。" % name_str
		)
		return {
			"ok": true,
			"accepted": false,
			"left": true,
			"departed_name": name_str,
			"departed_appearance": app_snap,
			"departed_age": age_snap,
			"narrative": leave_line,
		}

	session.confession_rejected_this_year = true
	npc.is_holding_hands = false
	var cs_tr: Dictionary = TraitEffectEngine.evaluate(npc, "CONFESS_STAY", "RAW_AFF", {}, true)
	var stay_pen: float = session.rules.confession_reject_stay_penalty + float(cs_tr.get("delta", 0.0))
	var st: Dictionary = _apply_affection_delta(npc, stay_pen, session.rng)
	var stay_line: String = _pick_line(
		ContentLibrary.get_lifecycle_lines("CONFESS_STAY"),
		session.rng,
		"%s轻轻摇头婉拒了你的心意，虽未就此离去，但两人之间明显疏远了许多。" % npc.npc_name
	)
	return {
		"ok": true,
		"accepted": false,
		"left": false,
		"narrative": stay_line,
		"stage_changed": st["stage_changed"],
		"new_stage_name": st["new_stage_name"],
	}


static func on_year_end_tick(session) -> Array[String]:
	## 每年结算：旅伴增长1岁、简化需求过期/新触发、3年未互动自然疏远、同行>=4年低好感先预警再概率离队、20年满期离队
	var logs: Array[String] = []
	if session.companion == null:
		return logs
	var npc: NpcModel = session.companion
	npc.age += 1
	var is_high: bool = npc.get_relation_stage_index() >= 2 or npc.get_normalized_affection() >= 40.0

	# 1. 简化需求过期检查
	if not npc.active_request.is_empty() and session.age > int(npc.active_request.get("expire_age", 999)):
		var req_name := ItemsCatalog.get_item_name(String(npc.active_request.get("item_id", "")))
		npc.active_request.clear()
		var exp_tr: Dictionary = TraitEffectEngine.evaluate(npc, "REQUEST_EXPIRE", "RAW_AFF", {}, true)
		_apply_affection_delta(npc, -2.0 + float(exp_tr.get("delta", 0.0)), session.rng)
		var exp_tpl := _pick_line(
			ContentLibrary.get_req_share_feedback("REQ_EXPIRE", is_high),
			session.rng,
			"%s先前念叨着想要「{item_name}」，久未等到，神情有些失落。" % npc.npc_name
		)
		logs.append(exp_tpl.replace("{item_name}", req_name))

	# 2. 自然疏远（连续3年未与现任旅伴主动互动，此后每年 -1 + IDLE_DECAY 标签修正）& 连续3年未主动聊天计数
	if not session.interacted_with_companion_this_year:
		npc.years_without_interaction += 1
		if npc.years_without_interaction >= 3:
			var idle_tr: Dictionary = TraitEffectEngine.evaluate(npc, "IDLE_DECAY", "RAW_AFF", {}, true)
			var idle_delta: float = -1.0 + float(idle_tr.get("delta", 0.0))
			if absf(idle_delta) > 0.0001:
				_apply_affection_delta(npc, idle_delta, session.rng)
			logs.append("你们已连续多年鲜少交流，%s与你之间渐渐疏远了些。" % npc.npc_name)
	else:
		npc.years_without_interaction = 0
	if not session.chatted_with_companion_this_year:
		npc.years_without_chat += 1
	else:
		npc.years_without_chat = 0

	# 3.0 老年 NPC 79 岁提前一年铺垫，80 岁自然离队（不进挽留流程）
	if npc.age == 79:
		logs.append("%s扶着路旁的木桩歇了口气，微笑着对你说道：“明年我就八十了，怕是走不动更远的麦田路啦，趁现在咱们好好把这一年走完吧。”" % npc.npc_name)
	elif npc.age >= 80:
		var old_nm: String = npc.npc_name
		detach_companion(session, logs)
		logs.append("%s已满八十高龄，微笑着拍了拍你的手背：“这一程走到这里便够圆满啦，剩下的路，你自己好好走。”说罢安然告别离去。" % old_nm)
		return logs

	# 3. 达到最大同行上限时触发离别挽留（每个 NPC 最多 1 次，且当前年龄 < 79）
	var tenure: int = session.age - npc.joined_age
	if session.age > npc.get_last_available_age(session.rules):
		var nm: String = npc.npc_name
		if not npc.retention_used and session.age < session.rules.end_age - 1:
			session.pending_companion_retain = {
				"reason": "tenure",
				"npc_name": nm,
				"affection": npc.affection,
				"extended_years": npc.extended_years,
				"line": "%s停下脚步，轻轻整理着行囊：“和你走了这么久，我也该去赶自己接下来的路了……就在这里道别吧。”" % nm,
			}
			return logs
		detach_companion(session, logs)
		var end15: String = _pick_indexed_line(
			ContentLibrary.get_lifecycle_lines("LEAVE_15Y_WARN"),
			2,
			"与%s同行已久，彼此道别后各奔前程。" % nm
		)
		logs.append(end15)
		return logs

	# 4. 同行>=4年且低好感（归一化 X<15）：第一年先预警，次年仍<15再概率离队；X>=18清除预警
	# V1.3 §12 & §13：本年若刚经历告白被拒且留队，则本年年末不再额外判定常规低好感离队
	var norm_aff: float = npc.get_normalized_affection()
	if norm_aff >= 18.0:
		npc.low_affection_warned = false
	elif not session.confession_rejected_this_year and tenure >= 4 and norm_aff < 15.0:
		if not npc.low_affection_warned:
			npc.low_affection_warned = true
			var low_w: String = _pick_indexed_line(
				ContentLibrary.get_lifecycle_lines("LEAVE_LOW_AFF"),
				0,
				"%s显得心事重重，似乎在犹豫是否还要继续与你同行。" % npc.npc_name
			)
			logs.append(low_w)
		else:
			var p_leave: float = clampf(0.10 + 0.02 * (15.0 - norm_aff), 0.10, 0.40)
			if session.rng.randf() < p_leave:
				var nm: String = npc.npc_name
				if not npc.retention_used and session.age < session.rules.end_age - 1:
					session.pending_companion_retain = {
						"reason": "low_affection",
						"npc_name": nm,
						"affection": npc.affection,
						"extended_years": npc.extended_years,
						"line": "%s停下脚步，神色有些落寞：“这些日子我们似乎越走越远了……我想，或许该在这里分道扬镳了。”" % nm,
					}
					return logs
				detach_companion(session, logs)
				var low_l: String = _pick_indexed_line(
					ContentLibrary.get_lifecycle_lines("LEAVE_LOW_AFF"),
					1,
					"%s终究决定不再同行，收拾行囊向你告辞离去。" % nm
				)
				logs.append(low_l)
				return logs

	# 4.5 连续3年玩家未主动与NPC对话 -> 标记自动触发NPC聊天（效果与主动聊天一致）
	if npc.years_without_chat >= session.rules.npc_chat_idle_years:
		npc.years_without_chat = 0
		session.pending_auto_chat = true

	# 5. 每4-6年触发一次简化需求（V1.3 §11.3：40% 食水 / 35% 材料 / 25% 工艺品）
	if npc.active_request.is_empty():
		if npc.next_request_age < 0:
			npc.next_request_age = session.age + session.rng.randi_range(4, 6)
		elif session.age >= npc.next_request_age:
			var r_pool: float = session.rng.randf()
			var pool: Array[String] = REQUEST_FOOD_WATER_POOL if r_pool < 0.40 else (REQUEST_MATERIAL_POOL if r_pool < 0.75 else REQUEST_CRAFT_POOL)
			var pick: String = pool[session.rng.randi_range(0, pool.size() - 1)]
			npc.active_request = {
				"item_id": pick,
				"asked_age": session.age,
				"expire_age": session.age + 2,
			}
			npc.next_request_age = session.age + session.rng.randi_range(4, 6)
			var ask_tpl: String = _pick_line(
				ContentLibrary.get_req_share_feedback("REQ_ASK", is_high),
				session.rng,
				"%s轻声提起，路上若能弄到一份「{item_name}」就好了。" % npc.npc_name
			)
			logs.append(ask_tpl.replace("{item_name}", ItemsCatalog.get_item_name(pick)))

	return logs


static func resolve_companion_retain(session, try_retain: bool, reason: String = "tenure") -> Dictionary:
	if session.companion == null:
		return {"ok": false, "retained": false, "message": ""}
	var npc: NpcModel = session.companion
	var nm: String = npc.npc_name
	npc.retention_used = true
	if try_retain:
		# V1.4.22 挽留概率 p = clamp(A / H, 0, 1)，不乘契合/魅力/道德修正
		var chance: float = clampf(npc.affection / maxf(1.0, npc.h_base), 0.0, 1.0)
		if session.rng.randf() < chance:
			var max_ext: int = session.rules.max_retention_extension_years
			var add_years: int = mini(max_ext, max_ext - npc.extended_years)
			npc.extended_years = mini(max_ext, npc.extended_years + add_years)
			npc.low_affection_warned = false
			if reason == "confess_reject":
				session.confession_rejected_this_year = true
				var cs_tr: Dictionary = TraitEffectEngine.evaluate(npc, "CONFESS_STAY", "RAW_AFF", {}, true)
				_apply_affection_delta(npc, session.rules.confession_reject_stay_penalty + float(cs_tr.get("delta", 0.0)), session.rng)
				return {
					"ok": true,
					"retained": true,
					"add_years": add_years,
					"message": "%s听完你的挽留，终究轻轻叹了口气留了下来：“好吧，先把这段路走完，只是彼此都需要缓一缓。”（同行上限延长 %d 年，好感略有回落）" % [nm, add_years],
				}
			return {
				"ok": true,
				"retained": true,
				"add_years": add_years,
				"message": "%s听完你的挽留，停下脚步轻轻点了点头：“既然你开口了，那我再陪你走一程吧。”（同行时间延长 %d 年）" % [nm, add_years],
			}
		detach_companion(session)
		return {
			"ok": true,
			"retained": false,
			"message": "你试着挽留，但%s轻叹一声，还是摇了摇头：“前路各有归处，不必强留，一路保重。”说罢背起行囊独自离去。" % nm,
		}
	detach_companion(session)
	return {
		"ok": true,
		"retained": false,
		"message": "你没有强留，目送%s收拾行囊，微笑着互相道别后各奔前程。" % nm,
	}


static func on_declined_other_person(session, other_name: String = "") -> Dictionary:
	## 有现任旅伴时婉拒他人同行邀请：现任旅伴好感度 +3（不消耗年度互动名额，按 h_base 限幅并正常判定阶段提升/线索解锁）
	if session == null or session.companion == null:
		return {"applied": false, "delta": 0.0, "narrative": ""}
	var bonus: float = float(session.rules.decline_other_affection_bonus) if session.rules != null else 3.0
	if bonus <= 0.0:
		return {"applied": false, "delta": 0.0, "narrative": ""}
	var npc: NpcModel = session.companion
	var before_aff: float = npc.affection
	var st: Dictionary = _apply_affection_delta(npc, bonus, session.rng)
	var actual_delta: float = npc.affection - before_aff
	var other_txt := ("「%s」" % other_name) if other_name.strip_edges() != "" else "对方"
	var narr := "%s见你礼貌婉拒了%s，眉眼轻轻一弯，不动声色地往你身旁靠得更近了些。" % [npc.npc_name, other_txt]
	return {
		"applied": true,
		"delta": actual_delta,
		"narrative": narr,
		"stage_changed": st["stage_changed"],
		"stage_up": st["stage_up"],
		"new_stage_name": st["new_stage_name"],
		"unlocked_clue": st["unlocked_clue"],
	}
