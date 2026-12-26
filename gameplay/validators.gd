class_name Validators
extends RefCounted
## V1.2 统一前置校验与单一真相源概率公式（彻底消除重复公式与校验漏洞）


static func get_confession_probability(npc: NpcModel) -> float:
	## V1.4.22 告白成功率唯一真相源（按 H_base 归一化 X = 100 * A / H）：
	## X<40 -> 0%; 40/60/80/95/100 -> 5/40/80/95/100% 分段线性；
	## 加上 0.10*(M-50) 修正并裁剪至 [0, 99%]（仅 X>=100 时严格 100%）
	if npc == null:
		return 0.0
	var x: float = npc.get_normalized_affection()
	if x >= 100.0 - 0.0001:
		return 1.0
	if x < 40.0:
		return 0.0
	var base_pct: float = 0.0
	if x < 60.0:
		base_pct = 5.0 + (x - 40.0) * (35.0 / 20.0)
	elif x < 80.0:
		base_pct = 40.0 + (x - 60.0) * (40.0 / 20.0)
	elif x < 95.0:
		base_pct = 80.0 + (x - 80.0) * (15.0 / 15.0)
	else:
		base_pct = 95.0 + (x - 95.0) * (5.0 / 5.0)
	var m_mod: float = 0.10 * (npc.match_score - 50.0)
	return clampf(base_pct + m_mod, 0.0, 99.0) / 100.0


static func get_confession_reject_leave_probability(npc: NpcModel) -> float:
	if npc == null:
		return 0.08
	var x: float = npc.get_normalized_affection()
	return clampf(0.08 + 0.55 * (1.0 - x / 100.0), 0.08, 0.63)


static func get_take_item_agree_probability(npc: NpcModel) -> float:
	if npc == null:
		return 0.40
	var x: float = npc.get_normalized_affection()
	return clampf((55.0 + 0.3 * x + 0.2 * (npc.match_score - 50.0)) / 100.0, 0.40, 0.90)


static func can_use_consumable(session, uid: int) -> Dictionary:
	var inst: Dictionary = session.bag.find_instance_by_uid(uid)
	if inst.is_empty():
		return {"ok": false, "reason": "背包中未找到该物品。"}
	var item_id := String(inst.get("item_id", ""))
	if not ItemsCatalog.is_consumable(item_id):
		return {"ok": false, "reason": "该物品不可直接食用或饮用。"}
	return {"ok": true}


static func can_equip_instance(session, uid: int) -> Dictionary:
	var inst: Dictionary = session.bag.find_instance_by_uid(uid)
	if inst.is_empty():
		return {"ok": false, "reason": "背包中未找到该装备。"}
	var item_id := String(inst.get("item_id", ""))
	var spec := ItemsCatalog.get_item(item_id)
	var slot := String(spec.get("slot", ""))
	if slot == "":
		return {"ok": false, "reason": "该物品不是可穿戴装备或工具。"}
	var max_dur := int(spec.get("dur", 0))
	if max_dur > 0 and int(inst.get("durability", 0)) <= 0:
		return {"ok": false, "reason": "该装备耐久已归零，无法穿戴，可在站点拆解。"}
	if slot == "bag":
		var plan: Dictionary = session.bag.plan_swap(item_id, int(inst.durability), uid)
		if not plan.ok:
			return plan
		return {"ok": true, "slot": "bag"}
	# 非背包槽位：若当前槽位已有旧件，检查移除新件后旧件能否放回背包
	var old_eq: Dictionary = session.equipment.get(slot, {})
	if not old_eq.is_empty():
		var remove_reqs := [{"item_id": item_id, "uid": uid, "qty": 1}]
		var add_ids: Array[String] = [String(old_eq.get("item_id", ""))]
		if not session.bag.can_fit_after_removing(remove_reqs, add_ids):
			return {"ok": false, "reason": "背包空间不足，无法收纳换下的旧装备。"}
	return {"ok": true, "slot": slot}


static func can_unequip_slot(session, slot: String) -> Dictionary:
	if slot == "bag":
		return {"ok": false, "reason": "主背包不可直接卸下，请通过更换其他背包替换。"}
	var eq: Dictionary = session.equipment.get(slot, {})
	if eq.is_empty():
		return {"ok": false, "reason": "该槽位未穿戴装备。"}
	if session.bag.is_broken():
		return {"ok": false, "reason": "当前背包耐久已归零，无法收纳卸下的装备。"}
	var item_id := String(eq.get("item_id", ""))
	if not session.bag.can_fit_item(item_id):
		return {"ok": false, "reason": "背包空间不足，无法收纳卸下的装备。"}
	return {"ok": true}


static func can_craft(session, recipe_id: String) -> Dictionary:
	if not session.is_at_station():
		return {"ok": false, "reason": "仅在篝火或城镇站点可进行制作。"}
	var rec := ItemsCatalog.get_recipe(recipe_id)
	if rec.is_empty():
		return {"ok": false, "reason": "未知配方。"}
	var min_k: int = int(rec.get("min_knowledge", 0))
	var player_k: int = int(session.player_stats.get("knowledge", 0))
	if player_k < min_k:
		return {"ok": false, "reason": "学识不足（需要 %d，当前 %d）。" % [min_k, player_k]}
	var reqs: Array = rec.get("inputs", [])
	var counts: Dictionary = session.bag.get_item_counts()
	for req in reqs:
		var rid := String(req.get("item_id", ""))
		var qty := int(req.get("qty", 1))
		if int(counts.get(rid, 0)) < qty:
			return {"ok": false, "reason": "材料不足：缺少 %s ×%d。" % [ItemsCatalog.get_item_name(rid), qty]}
	var out_id := String(rec.get("output_id", ""))
	var out_qty := int(rec.get("output_qty", 1))
	var add_ids: Array[String] = []
	for _i in range(out_qty):
		add_ids.append(out_id)
	if not session.bag.can_fit_after_removing(reqs, add_ids):
		return {"ok": false, "reason": "取出原料后仍放不下成品，请整理背包。"}
	return {"ok": true}


static func can_buy_item(session, item_id: String) -> Dictionary:
	if not session.is_at_station() or session.station_type != "town":
		return {"ok": false, "reason": "仅在城镇集市可购买商品（篝火站点无集市）。"}
	var stock: int = int(session.station_market_stock.get(item_id, 0))
	if stock <= 0:
		return {"ok": false, "reason": "该商品在本站已售罄。"}
	var spec := ItemsCatalog.get_item(item_id)
	if spec.is_empty():
		return {"ok": false, "reason": "未知商品。"}
	var price: int = int(spec.get("buy", 0))
	if price <= 0:
		return {"ok": false, "reason": "该物品不可购买。"}
	if session.gold < price:
		return {"ok": false, "reason": "金币不足（需要 %d，当前 %d）。" % [price, session.gold]}
	if not session.bag.can_fit_item(item_id):
		if not ItemsCatalog.is_bag(item_id) or not session.bag.plan_swap(item_id).ok:
			return {"ok": false, "reason": "背包装不下这件商品，请先整理。"}
	return {"ok": true, "price": price}


static func can_sell_instance(session, uid: int) -> Dictionary:
	if not session.is_at_station() or session.station_type != "town":
		return {"ok": false, "reason": "仅在城镇集市可出售物品。"}
	var inst: Dictionary = session.bag.find_instance_by_uid(uid)
	if inst.is_empty():
		return {"ok": false, "reason": "背包中未找到该物品。"}
	var item_id := String(inst.get("item_id", ""))
	var dur := int(inst.get("durability", 0))
	var spec := ItemsCatalog.get_item(item_id)
	var max_dur := int(spec.get("dur", 0))
	if max_dur > 0 and dur <= 0:
		return {"ok": false, "reason": "耐久归零的损坏装备不可出售，请选择拆解。"}
	var price := ItemsCatalog.get_sell_price_for_instance(item_id, dur)
	if price <= 0:
		return {"ok": false, "reason": "该物品无回收价值。"}
	return {"ok": true, "price": price}


static func can_dismantle_instance(session, uid: int) -> Dictionary:
	if not session.is_at_station():
		return {"ok": false, "reason": "仅在站点可拆解损坏装备。"}
	var inst: Dictionary = session.bag.find_instance_by_uid(uid)
	if inst.is_empty():
		return {"ok": false, "reason": "背包中未找到该装备。"}
	var item_id := String(inst.get("item_id", ""))
	var spec := ItemsCatalog.get_item(item_id)
	var max_dur := int(spec.get("dur", 0))
	if max_dur <= 0 or int(inst.get("durability", 0)) > 0:
		return {"ok": false, "reason": "仅耐久归零的装备可拆解。"}
	var dis_id := String(spec.get("dis_id", spec.get("salvage", "")))
	var dis_qty := int(spec.get("dis_qty", 1 if dis_id != "" else 0))
	if dis_id == "" or dis_qty <= 0:
		return {"ok": false, "reason": "该物品不可拆解。"}
	var add_ids: Array[String] = []
	for _i in range(dis_qty):
		add_ids.append(dis_id)
	if not session.bag.can_fit_after_removing([{"item_id": item_id, "uid": uid, "qty": 1}], add_ids):
		return {"ok": false, "reason": "背包空间不足，无法装下拆解所得材料。"}
	return {"ok": true, "dis_id": dis_id, "dis_qty": dis_qty}


static func can_dismantle_equipped(session, slot: String) -> Dictionary:
	if not session.is_at_station():
		return {"ok": false, "reason": "仅在站点可拆解损坏装备。"}
	if slot == "bag":
		return {"ok": false, "reason": "请先更换新背包，再拆解旧空包。"}
	var eq: Dictionary = session.equipment.get(slot, {})
	if eq.is_empty():
		return {"ok": false, "reason": "该槽位未穿戴装备。"}
	var item_id := String(eq.get("item_id", ""))
	var spec := ItemsCatalog.get_item(item_id)
	if int(spec.get("dur", 0)) <= 0 or int(eq.get("durability", 0)) > 0:
		return {"ok": false, "reason": "仅耐久归零的装备可拆解。"}
	var dis_id := String(spec.get("dis_id", spec.get("salvage", "")))
	var dis_qty := int(spec.get("dis_qty", 1 if dis_id != "" else 0))
	if dis_id == "" or dis_qty <= 0:
		return {"ok": false, "reason": "该装备不可拆解。"}
	var add_ids: Array[String] = []
	for _i in range(dis_qty):
		add_ids.append(dis_id)
	if not session.bag.can_fit_after_removing([], add_ids):
		return {"ok": false, "reason": "背包空间不足，无法装下拆解所得材料。"}
	return {"ok": true, "dis_id": dis_id, "dis_qty": dis_qty}


static func can_do_companion_action(session) -> Dictionary:
	if session.companion == null:
		return {"ok": false, "reason": "当前没有同行旅伴。"}
	if session.companion_action_used_this_year:
		return {"ok": false, "reason": "今年的旅伴主动互动次数已用完。"}
	return {"ok": true}


static func can_perform_companion_action(session, action_id: String) -> Dictionary:
	## 亲密动作单一真相源校验：牵手/松开手及已达加好感上限的动作随时可免费演出，不消耗年度互动名额
	if session.companion == null:
		return {"ok": false, "reason": "当前没有同行旅伴。"}
	var npc: NpcModel = session.companion
	if action_id == "release_hands":
		if not npc.is_holding_hands:
			return {"ok": false, "reason": "当前并未牵手。"}
		return {"ok": true, "free_play": true, "capped": false}
	if not CompanionSystem.ACTION_MATRIX.has(action_id):
		return {"ok": false, "reason": "未知的互动动作。"}
	if npc.is_action_gain_capped(action_id):
		return {"ok": true, "free_play": true, "capped": true}
	var base := can_do_companion_action(session)
	if not bool(base["ok"]):
		return base
	return {"ok": true, "free_play": false, "capped": false}


static func can_gift_instance(session, uid: int) -> Dictionary:
	var base := can_do_companion_action(session)
	if not bool(base["ok"]):
		return base
	var inst: Dictionary = session.bag.find_instance_by_uid(uid)
	if inst.is_empty():
		return {"ok": false, "reason": "背包中未找到该物品。"}
	var item_id := String(inst.get("item_id", ""))
	var spec := ItemsCatalog.get_item(item_id)
	var max_dur := int(spec.get("dur", 0))
	if max_dur > 0 and int(inst.get("durability", 0)) <= 0:
		return {"ok": false, "reason": "耐久归零的损坏物品不可作为礼物赠送。"}
	# 非消耗品赠礼先用旅伴背包的二维轮廓预检。
	if not ItemsCatalog.is_consumable(item_id):
		if not session.companion.bag.can_fit_item(item_id):
			return {"ok": false, "reason": "旅伴背包空间不足，装不下 %s。" % ItemsCatalog.get_item_name(item_id)}
	return {"ok": true}


static func can_take_npc_item(session, npc_item_uid: int) -> Dictionary:
	var base := can_do_companion_action(session)
	if not bool(base["ok"]):
		return base
	var inst: Dictionary = session.companion.bag.find_instance_by_uid(npc_item_uid)
	if inst.is_empty() or not bool(inst.get("is_personal_shareable", false)) or bool(inst.get("is_gift", false)):
		return {"ok": false, "reason": "该物品不可向旅伴拿取。"}
	var item_id := String(inst.get("item_id", ""))
	if not session.bag.can_fit_item(item_id):
		return {"ok": false, "reason": "背包空间不足，放不下 %s。" % ItemsCatalog.get_item_name(item_id)}
	return {"ok": true, "instance": inst}


static func can_take_any_npc_item(session) -> bool:
	## 修复 P1 误锁：遍历旅伴全部可分享物品，只要有任意 1 件能放进背包即可开启入口
	if session.companion == null or session.companion_action_used_this_year:
		return false
	var shareables: Array[Dictionary] = session.companion.get_personal_shareable_instances()
	for inst in shareables:
		if session.bag.can_fit_item(String(inst.get("item_id", ""))):
			return true
	return false


static func can_confess(session) -> Dictionary:
	## 修复 P0-6：取消 A>=70 硬锁，任意有旅伴且本年未用互动次数时均可表白（A<40时成功率为0%）
	return can_do_companion_action(session)
