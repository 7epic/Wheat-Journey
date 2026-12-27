class_name StationService
extends RefCounted
## V1.2 篝火与城镇站点服务（集市库存、休息、5处闲逛、候选邀请/换伴、70%属性事件）


static func build_market_stock(is_town: bool, rng: RandomNumberGenerator) -> Dictionary:
	## V1.3 §8.1：仅城镇拥有集市，篝火站点无买卖功能
	if not is_town:
		return {}
	var stock: Dictionary = {}
	var all_items := ItemsCatalog.get_all_items()
	for iid in all_items.keys():
		var spec: Dictionary = all_items[iid]
		var qty := int(spec.get("stock", 0))
		var buy_p := int(spec.get("buy", 0))
		var rate := float(spec.get("rate", 1.0))
		if qty <= 0 or buy_p <= 0:
			continue
		if rate >= 0.999 or rng.randf() <= rate:
			stock[String(iid)] = qty
	return stock


static func enter_station(session, station_type: String) -> void:
	## station_type: "campfire" | "town"
	var is_town := (station_type == "town")
	session.station_type = station_type
	session.station_rest_used = false
	session.station_season_switched = false
	session.station_hangout_used = false
	session.station_hangout_id = ""
	session.station_hangout_event_done = false
	session.station_market_stock = build_market_stock(is_town, session.rng)
	session.station_candidate = null

	if session.companion != null:
		session.companion.restock_at_station(session.age, session.rng)
		if session.npc_director != null:
			if is_town:
				var ret_res: Dictionary = session.npc_director.try_return_assisted_item(session, false)
				if String(ret_res.get("line", "")) != "":
					session.emit_npc_behavior_bubble("NPC_ASSIST_RETURN", String(ret_res["line"]), {})
			var craft_res: Dictionary = session.npc_director.try_npc_craft_own(session)
			if bool(craft_res.get("triggered", false)):
				session._play_audio_commit("commit.npc_craft", String(craft_res.get("item_id", "")))
				session.emit_npc_behavior_bubble("NPC_CRAFT_OWN", String(craft_res["line"]), craft_res)
			var equip_res: Dictionary = session.npc_director.try_npc_equip_own(session)
			if bool(equip_res.get("triggered", false)):
				session.emit_npc_behavior_bubble("NPC_EQUIP_OWN", String(equip_res["line"]), equip_res)
			if is_town:
				var stroll_res: Dictionary = session.npc_director.try_hint_town_stroll(session)
				if bool(stroll_res.get("triggered", false)):
					session.emit_npc_behavior_bubble("NPC_HINT_TOWN_STROLL", String(stroll_res["line"]), stroll_res)

	if not is_town:
		# V1.4.22：78岁及以上篝火禁止刷出新候选；14岁首站必出；其余75%概率，连续空2站保底必出
		if session.age >= session.rules.candidate_max_age_exclusive:
			session.station_candidate = null
		else:
			var guaranteed: bool = (session.age == session.rules.campfire_start_age) \
				or (session.consecutive_campfire_misses >= session.rules.campfire_miss_pity)
			if guaranteed or session.rng.randf() < session.rules.campfire_encounter_prob:
				session.consecutive_campfire_misses = 0
				var p_gender: int = int(session.player_appearance.get("gender", 0))
				var used_names: Array[String] = []
				if session.companion != null:
					used_names.append(session.companion.npc_name)
				session.station_candidate = NpcModel.generate(
					"npc_camp_%d_%d" % [session.age, session.rng.randi_range(100, 999)],
					session.age,
					session.player_stats,
					"",
					session.rules,
					session.rng,
					p_gender,
					used_names,
					"campfire"
				)
			else:
				session.consecutive_campfire_misses += 1
				session.station_candidate = null


static func do_rest(session) -> Dictionary:
	if not session.is_at_station():
		return {"ok": false, "reason": "当前不在站点。"}
	if session.station_rest_used:
		return {"ok": false, "reason": "本站已休息过一次。"}
	if session.station_type == "campfire":
		session.station_rest_used = true
		var res: Dictionary = SurvivalSystem.apply_campfire_rest(
			session.survival, session.zero_years, session.player_stats, session.equipment, session.rules
		)
		return {"ok": true, "type": "campfire", "restored": res, "narrative": "你在温暖的篝火旁小憩了一阵，体力与精神恢复了不少。"}
	else:
		var cost: int = session.rules.town_rest_cost
		if session.gold < cost:
			return {"ok": false, "reason": "金币不足（城镇旅店休息需要 %d 金）。" % cost}
		session.gold -= cost
		session.station_rest_used = true
		var res: Dictionary = SurvivalSystem.apply_town_rest(
			session.survival, session.zero_years, session.player_stats, session.equipment, session.rules
		)
		return {"ok": true, "type": "town", "cost": cost, "restored": res, "narrative": "你在城镇旅店好好睡了一觉并饱餐一顿，饮水、饱腹与体力已完全恢复，精神也恢复了半数已损。"}


static func do_town_hangout(session, hangout_id: String) -> Dictionary:
	if session.station_type != "town":
		return {"ok": false, "reason": "仅在城镇可外出闲逛。"}
	if session.station_hangout_used:
		return {"ok": false, "reason": "本城镇已闲逛过一次。"}
	var info := ContentLibrary.get_town_hangout(hangout_id)
	if info.is_empty():
		return {"ok": false, "reason": "未知的城镇闲逛地点。"}
	var cost: int = session.rules.town_hangout_cost
	if session.gold < cost:
		return {"ok": false, "reason": "金币不足（闲逛需要 %d 金）。" % cost}

	session.gold -= cost
	session.station_hangout_used = true
	session.station_hangout_id = hangout_id
	session.station_hangout_event_done = false
	# 70 岁以后不再结识新的 NPC 候选人，直接走独自闲逛见闻/属性事件
	if session.age >= session.rules.candidate_max_age_exclusive:
		session.station_candidate = null
		var ev_res: Dictionary = _try_roll_hangout_attr_event(session)
		var solo_narr: String = String(ev_res.get("narrative", "你在「%s」独自逛了一圈，岁月静好，并未再遇上同路的新客。" % String(info["name"])))
		return {
			"ok": true,
			"hangout": info,
			"candidate": null,
			"cost": cost,
			"event": ev_res,
			"narrative": solo_narr,
		}
	var bias := String(info.get("bias_stat", ""))
	var p_gender := int(session.player_appearance.get("gender", 0))
	var used_names: Array[String] = []
	if session.companion != null:
		used_names.append(session.companion.npc_name)
	var cand := NpcModel.generate(
		"npc_town_%d_%s_%d" % [session.age, hangout_id, session.rng.randi_range(100, 999)],
		session.age,
		session.player_stats,
		bias,
		session.rules,
		session.rng,
		p_gender,
		used_names,
		hangout_id
	)
	session.station_candidate = cand
	var scene_desc := cand.meet_scene_desc if cand.meet_scene_desc != "" else String(info["scene_hint"])
	var greet := (" " + cand.meet_greeting) if cand.meet_greeting != "" else ""
	return {
		"ok": true,
		"hangout": info,
		"candidate": cand,
		"cost": cost,
		"narrative": "你在「%s」逛了一圈，遇到了%s。%s%s" % [String(info["name"]), cand.npc_name, scene_desc, greet],
	}


static func _try_roll_hangout_attr_event(session) -> Dictionary:
	## 城镇闲逛未邀请/邀请失败时触发 70% 概率城镇 A/B 属性事件（Sheet 9），30% 落空（Sheet 10）
	if session.station_type != "town" or not session.station_hangout_used or session.station_hangout_event_done:
		return {}
	session.station_hangout_event_done = true
	var info := ContentLibrary.get_town_hangout(session.station_hangout_id)
	if info.is_empty():
		return {}
	if session.rng.randf() >= 0.70:
		var fallbacks := ContentLibrary.get_town_fallbacks(session.station_hangout_id)
		var fb_text := "你在「%s」又多待了一会儿，平静地逛完便返回了集市。" % String(info["name"])
		if not fallbacks.is_empty():
			fb_text = String(fallbacks[session.rng.randi_range(0, fallbacks.size() - 1)])
		return {"triggered": false, "narrative": fb_text}

	var ev_pool := ContentLibrary.get_town_events(session.station_hangout_id)
	if not ev_pool.is_empty():
		var unused: Array = []
		for e in ev_pool:
			if e is Dictionary and not session.triggered_town_events.has(String(e.get("id", ""))):
				unused.append(e)
		var pick_pool: Array = unused if not unused.is_empty() else ev_pool
		var ev: Dictionary = (pick_pool[session.rng.randi_range(0, pick_pool.size() - 1)] as Dictionary).duplicate(true)
		var ev_id := String(ev.get("id", ""))
		if ev_id != "" and not session.triggered_town_events.has(ev_id):
			session.triggered_town_events.append(ev_id)
		session.pending_town_event = ev
		return {
			"triggered": true,
			"pending": true,
			"event": ev,
			"narrative": "你在「%s」遇到了一件事：%s" % [String(info["name"]), String(ev.get("title", ""))],
		}

	var stat_key := String(info.get("event_stat", "knowledge"))
	var alt_key := String(info.get("alt_event_stat", ""))
	if alt_key != "" and session.rng.randf() < 0.50:
		stat_key = alt_key
	var gain: int = 2 if session.rng.randf() < 0.65 else 4
	session.apply_player_stat_delta(stat_key, gain)
	return {
		"triggered": true,
		"stat": stat_key,
		"gain": gain,
		"narrative": "%s（%s +%d）" % [String(info.get("event_desc", "此行颇有收获。")), ContentLibrary.get_stat_label(stat_key), gain],
	}


static func resolve_town_hangout_event(session, option_idx: int) -> Dictionary:
	if session.pending_town_event.is_empty():
		return {"ok": false, "reason": "当前没有待处理的城镇闲逛事件。"}
	var ev: Dictionary = session.pending_town_event
	var opt_key := "opt_a" if option_idx == 0 else "opt_b"
	var opt: Dictionary = ev.get(opt_key, {}) as Dictionary
	var deltas: Dictionary = opt.get("deltas", {}) as Dictionary
	var delta_parts: PackedStringArray = PackedStringArray()
	for sk in deltas.keys():
		var dv := int(deltas[sk])
		if dv != 0:
			session.apply_player_stat_delta(String(sk), dv)
			var sign_s := "+" if dv > 0 else ""
			delta_parts.append("%s %s%d" % [ContentLibrary.get_stat_label(String(sk)), sign_s, dv])
	var fb := String(opt.get("feedback", "此行颇有收获。"))
	if not delta_parts.is_empty():
		fb += "（%s）" % " · ".join(delta_parts)
	session.pending_town_event = {}
	return {
		"ok": true,
		"title": String(ev.get("title", "")),
		"narrative": fb,
		"deltas": deltas.duplicate(true),
	}


static func invite_candidate(session) -> Dictionary:
	if session.station_candidate == null:
		return {"ok": false, "reason": "当前没有可邀请的旅伴候选。"}
	if session.companion_action_used_this_year:
		return {"ok": false, "reason": "今年的主动互动次数已用完，无法发起同行邀请。"}

	var cand: NpcModel = session.station_candidate
	session.companion_action_used_this_year = true
	var p_join_before: float = cand.get_join_probability()
	var join_chk_tr: Dictionary = TraitEffectEngine.evaluate(cand, "JOIN_CHECK", "CHECK_PP", {}, false)
	var p_join: float = clampf(p_join_before + float(join_chk_tr.get("delta", 0.0)) / 100.0, 0.05, 0.99)
	if absf(p_join - p_join_before) > 0.0001:
		TraitEffectEngine.reveal_triggered_traits(cand, join_chk_tr.get("triggered_traits", []))
	var accepted: bool = session.rng.randf() < p_join

	if accepted:
		var replaced_name: String = ""
		if session.companion != null:
			replaced_name = session.companion.npc_name
			CompanionSystem.detach_companion(session)
		cand.joined_age = session.age
		cand.apply_join_init_traits()
		cand.years_without_interaction = 0
		cand.next_request_age = session.age + session.rng.randi_range(4, 6)
		session.companion = cand
		session.station_candidate = null
		session.interacted_with_companion_this_year = true
		var msg := ""
		if replaced_name != "":
			var sw := ContentLibrary.get_lifecycle_lines("COMP_SWITCH")
			if sw.size() >= 2:
				msg = "%s：%s\n%s：%s" % [replaced_name, String(sw[0]), cand.npc_name, String(sw[1])]
			else:
				msg = "你向%s道别后，%s欣然答应与你结伴同行。" % [replaced_name, cand.npc_name]
		else:
			var ok_lines := ContentLibrary.get_lifecycle_lines("COMP_JOIN_OK")
			if not ok_lines.is_empty():
				msg = "%s：%s" % [cand.npc_name, String(ok_lines[session.rng.randi_range(0, ok_lines.size() - 1)])]
			else:
				msg = "%s欣然答应了你的邀请，与你结伴踏上接下来的路途。" % cand.npc_name
		session.clock.set_paused("road_candidate", false)
		return {"ok": true, "accepted": true, "replaced_name": replaced_name, "narrative": msg}

	# 邀请被拒：不重置现任旅伴的自然疏远计数！
	session.departed_ids.append(cand.id)
	session.station_candidate = null
	session.clock.set_paused("road_candidate", false)
	var attr_ev := _try_roll_hangout_attr_event(session)
	var ref_lines := ContentLibrary.get_lifecycle_lines("COMP_JOIN_REFUSE")
	var msg := ""
	if not ref_lines.is_empty():
		msg = "%s：%s" % [cand.npc_name, String(ref_lines[session.rng.randi_range(0, ref_lines.size() - 1)])]
	else:
		msg = "%s微笑着婉拒了你的同行邀请，祝你一路平安。" % cand.npc_name
	return {"ok": true, "accepted": false, "narrative": msg, "hangout_event": attr_ev}


static func decline_candidate(session) -> Dictionary:
	var declined_name := ""
	var had_cand := (session.station_candidate != null)
	if had_cand:
		declined_name = session.station_candidate.npc_name
		session.departed_ids.append(session.station_candidate.id)
		session.station_candidate = null
	session.clock.set_paused("road_candidate", false)
	var loyalty_res: Dictionary = {}
	if had_cand and session.companion != null:
		loyalty_res = CompanionSystem.on_declined_other_person(session, declined_name)
	var attr_ev := _try_roll_hangout_attr_event(session)
	return {"ok": true, "hangout_event": attr_ev, "companion_loyalty": loyalty_res}


static func leave_station(session) -> Dictionary:
	## 离开站点时将未邀请候选写入 departed_ids，若城镇闲逛未结算属性事件则一并结算
	var attr_ev := {}
	if session.station_candidate != null:
		session.departed_ids.append(session.station_candidate.id)
		session.station_candidate = null
	if session.station_type == "town" and session.station_hangout_used and not session.station_hangout_event_done:
		attr_ev = _try_roll_hangout_attr_event(session)
	session.station_type = ""
	session.station_market_stock.clear()
	return {"ok": true, "hangout_event": attr_ev}
