class_name InventoryCraftSystem
extends RefCounted
## V1.2 物理背包、装备耐久保留、制作、集市买卖与损坏拆解系统

const WEARABLE_SLOTS: Array[String] = ["hat", "coat", "pants", "shoes"]
const ALL_EQUIP_SLOTS: Array[String] = ["hat", "coat", "pants", "shoes", "tool"]


static func sync_bag_slot_mirror(session) -> void:
	session.equipment["bag"] = {
		"item_id": session.bag.bag_id,
		"durability": session.bag.bag_durability,
		"max_durability": session.bag.bag_max_durability,
	}


static func use_consumable_instance(session, uid: int) -> Dictionary:
	var chk := Validators.can_use_consumable(session, uid)
	if not bool(chk["ok"]):
		return chk
	var inst: Dictionary = session.bag.remove_instance_by_uid(uid)
	var item_id := String(inst.get("item_id", ""))
	var gained := SurvivalSystem.apply_item_restore(
		session.survival, session.zero_years, item_id, session.player_stats, session.equipment
	)
	return {"ok": true, "item_id": item_id, "gained": gained}


static func consume_item_directly(session, item_id: String) -> Dictionary:
	if not ItemsCatalog.is_consumable(item_id):
		return {"ok": false, "reason": "该物品不可直接食用或饮用。"}
	var gained := SurvivalSystem.apply_item_restore(
		session.survival, session.zero_years, item_id, session.player_stats, session.equipment
	)
	return {"ok": true, "item_id": item_id, "gained": gained}


static func equip_instance(session, uid: int) -> Dictionary:
	## 严格保留物品实例的剩余耐久，彻底杜绝拆装无限回满耐久漏洞
	var chk := Validators.can_equip_instance(session, uid)
	if not bool(chk["ok"]):
		return chk
	var slot := String(chk["slot"])
	var inst: Dictionary = session.bag.find_instance_by_uid(uid)
	var item_id := String(inst.get("item_id", ""))
	var dur := int(inst.get("durability", 0))
	var max_dur := int(inst.get("max_durability", 0))

	if slot == "bag":
		var swap_res: Dictionary = session.bag.try_swap_bag(item_id, dur, uid)
		if not bool(swap_res["ok"]):
			return swap_res
		var old_bag_id := String(swap_res.get("old_bag_id", ""))
		sync_bag_slot_mirror(session)
		return {"ok": true, "slot": "bag", "item_id": item_id, "old_bag_id": old_bag_id, "kept_old": true}

	var snapshot: Dictionary = session.bag.to_dict()
	session.bag.remove_instance_by_uid(uid)
	var old_eq: Dictionary = session.equipment.get(slot, {})
	if not old_eq.is_empty():
		var put_back: Dictionary = session.bag.try_add_item_strict(
			String(old_eq.get("item_id", "")),
			int(old_eq.get("durability", 0))
		)
		if not bool(put_back["ok"]):
			# 原子回滚
			session.bag.from_dict(snapshot)
			return {"ok": false, "reason": "背包空间不足，无法换下旧装备。"}

	session.equipment[slot] = {
		"item_id": item_id,
		"durability": dur,
		"max_durability": max_dur,
	}
	SurvivalSystem.clamp_and_reset_recovered(
		session.survival, session.zero_years, session.player_stats, session.equipment
	)
	return {"ok": true, "slot": slot, "item_id": item_id, "durability": dur}


static func unequip_slot(session, slot: String) -> Dictionary:
	## 卸下时原样保留剩余耐久，绝不重置为满耐久
	var chk := Validators.can_unequip_slot(session, slot)
	if not bool(chk["ok"]):
		return chk
	var eq: Dictionary = session.equipment.get(slot, {})
	var item_id := String(eq.get("item_id", ""))
	var dur := int(eq.get("durability", 0))
	var add_res: Dictionary = session.bag.try_add_item_strict(item_id, dur)
	if not bool(add_res["ok"]):
		return add_res
	session.equipment.erase(slot)
	SurvivalSystem.clamp_and_reset_recovered(
		session.survival, session.zero_years, session.player_stats, session.equipment
	)
	return {"ok": true, "slot": slot, "item_id": item_id, "durability": dur}


static func wear_equipment_one_year(session) -> Array[String]:
	## 每完整行路1年：已穿戴的帽子/外套/裤子/鞋子与主背包各扣1耐久（最低0，损坏不自动删除）
	var broken_names: Array[String] = []
	for slot in WEARABLE_SLOTS:
		if not session.equipment.has(slot):
			continue
		var eq: Dictionary = session.equipment[slot]
		var dur := int(eq.get("durability", 0))
		if dur > 0:
			dur = maxi(0, dur - 1)
			eq["durability"] = dur
			session.equipment[slot] = eq
			if dur == 0:
				broken_names.append(ItemsCatalog.get_item_name(String(eq.get("item_id", ""))))
	if session.bag.bag_durability > 0:
		session.bag.bag_durability = maxi(0, session.bag.bag_durability - 1)
		if session.bag.bag_durability == 0:
			broken_names.append(ItemsCatalog.get_item_name(session.bag.bag_id))
	sync_bag_slot_mirror(session)
	SurvivalSystem.clamp_and_reset_recovered(
		session.survival, session.zero_years, session.player_stats, session.equipment
	)
	return broken_names


static func consume_equipped_tool_durability(session) -> Dictionary:
	var tool_eq: Dictionary = session.equipment.get("tool", {})
	if tool_eq.is_empty():
		return {"ok": false, "broken": false}
	var dur := int(tool_eq.get("durability", 0))
	if dur <= 0:
		return {"ok": false, "broken": true}
	dur = maxi(0, dur - 1)
	tool_eq["durability"] = dur
	session.equipment["tool"] = tool_eq
	return {"ok": true, "durability": dur, "broken": dur == 0, "item_id": String(tool_eq.get("item_id", ""))}


static func craft(session, recipe_id: String) -> Dictionary:
	var chk := Validators.can_craft(session, recipe_id)
	if not bool(chk["ok"]):
		return chk
	var rec := ItemsCatalog.get_recipe(recipe_id)
	var reqs: Array = rec.get("inputs", [])
	var snapshot: Dictionary = session.bag.to_dict()
	for req in reqs:
		var rid := String(req.get("item_id", ""))
		var qty := int(req.get("qty", 1))
		for _i in range(qty):
			session.bag.remove_first_item(rid)
	var out_id := String(rec.get("output_id", ""))
	var out_qty := int(rec.get("output_qty", 1))
	for _i in range(out_qty):
		var add_r: Dictionary = session.bag.try_add_item_strict(out_id, -1)
		if not bool(add_r.get("ok", false)):
			session.bag.from_dict(snapshot)
			return {"ok": false, "reason": "背包空间不足，无法装下制作成品，已保留原料。"}
	var h_cost: float = session.rules.craft_hunger_cost if session.rules != null else 2.0
	var s_cost: float = session.rules.craft_stamina_cost if session.rules != null else 1.0
	if h_cost > 0.0:
		session.survival["hunger"] = maxf(0.0, float(session.survival.get("hunger", 0.0)) - h_cost)
	if s_cost > 0.0:
		session.survival["stamina"] = maxf(0.0, float(session.survival.get("stamina", 0.0)) - s_cost)
	return {
		"ok": true,
		"recipe_id": recipe_id,
		"output_id": out_id,
		"output_qty": out_qty,
		"hunger_cost": h_cost,
		"stamina_cost": s_cost,
	}


static func buy_item(session, item_id: String) -> Dictionary:
	var chk := Validators.can_buy_item(session, item_id)
	if not bool(chk["ok"]):
		return chk
	var price := int(chk["price"])
	if ItemsCatalog.is_bag(item_id):
		var swap_res: Dictionary = session.bag.try_swap_bag(item_id, -1)
		if bool(swap_res["ok"]):
			session.gold -= price
			session.station_market_stock[item_id] = maxi(0, int(session.station_market_stock.get(item_id, 1)) - 1)
			sync_bag_slot_mirror(session)
			return {"ok": true, "item_id": item_id, "price": price, "swapped_bag": true}
		# 若当前物品无法直接换入新包，尝试装入当前包
		var add_bag: Dictionary = session.bag.try_add_item_strict(item_id, -1)
		if not bool(add_bag["ok"]):
			return {"ok": false, "reason": "无法直接换用新背包，且当前背包空间不足以装下它。"}
		session.gold -= price
		session.station_market_stock[item_id] = maxi(0, int(session.station_market_stock.get(item_id, 1)) - 1)
		return {"ok": true, "item_id": item_id, "price": price, "swapped_bag": false}

	var add_res: Dictionary = session.bag.try_add_item_strict(item_id, -1)
	if not bool(add_res["ok"]):
		return add_res
	session.gold -= price
	session.station_market_stock[item_id] = maxi(0, int(session.station_market_stock.get(item_id, 1)) - 1)
	return {"ok": true, "item_id": item_id, "price": price, "swapped_bag": false}


static func sell_instance(session, uid: int) -> Dictionary:
	var chk := Validators.can_sell_instance(session, uid)
	if not bool(chk["ok"]):
		return chk
	var price := int(chk["price"])
	var inst: Dictionary = session.bag.remove_instance_by_uid(uid)
	session.gold += price
	return {"ok": true, "item_id": String(inst.get("item_id", "")), "price": price}


static func dismantle_instance(session, uid: int) -> Dictionary:
	var chk := Validators.can_dismantle_instance(session, uid)
	if not bool(chk["ok"]):
		return chk
	var dis_id := String(chk["dis_id"])
	var dis_qty := int(chk["dis_qty"])
	var snapshot: Dictionary = session.bag.to_dict()
	var inst: Dictionary = session.bag.remove_instance_by_uid(uid)
	for _i in range(dis_qty):
		var add_r: Dictionary = session.bag.try_add_item_strict(dis_id, -1)
		if not bool(add_r.get("ok", false)):
			session.bag.from_dict(snapshot)
			return {"ok": false, "reason": "背包空间不足，无法装下拆解所得材料。"}
	return {"ok": true, "source_id": String(inst.get("item_id", "")), "dis_id": dis_id, "dis_qty": dis_qty}


static func dismantle_equipped(session, slot: String) -> Dictionary:
	var chk := Validators.can_dismantle_equipped(session, slot)
	if not bool(chk["ok"]):
		return chk
	var dis_id := String(chk["dis_id"])
	var dis_qty := int(chk["dis_qty"])
	var snapshot: Dictionary = session.bag.to_dict()
	var eq: Dictionary = session.equipment.get(slot, {})
	for _i in range(dis_qty):
		var add_r: Dictionary = session.bag.try_add_item_strict(dis_id, -1)
		if not bool(add_r.get("ok", false)):
			session.bag.from_dict(snapshot)
			return {"ok": false, "reason": "背包空间不足，无法装下拆解所得材料。"}
	session.equipment.erase(slot)
	SurvivalSystem.clamp_and_reset_recovered(
		session.survival, session.zero_years, session.player_stats, session.equipment
	)
	return {"ok": true, "slot": slot, "source_id": String(eq.get("item_id", "")), "dis_id": dis_id, "dis_qty": dis_qty}
