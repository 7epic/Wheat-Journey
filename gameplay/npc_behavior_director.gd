class_name NpcBehaviorDirector
extends RefCounted
## V1.4.22 完整 NPC 自主行为（11项）与纯对话提示（11项）统一调度与仲裁器

const SEGMENT_BOUNDARIES: Array[int] = [10, 14, 18, 20, 22, 26, 30, 34, 38, 40, 42, 46, 50, 54, 58, 60, 62, 66, 70, 74, 78, 80]
const GATHER_ALLOWED_IDS: Array[String] = ["B01", "M01", "M02", "M03", "M04", "M12", "P01", "P02", "P05", "P09", "P10", "W13"]
const HINT_RESOURCE_IDS: Array[String] = ["W01", "W02", "W03", "W08", "W09"]
const WEARABLE_SLOTS: Array[String] = ["hat", "coat", "pants", "shoes", "tool"]
const TOWN_STROLL_STAT_ORDER: Array[String] = ["knowledge", "physique", "commerce", "will", "charm"]
const TOWN_STROLL_MAP: Dictionary = {
	"knowledge": "图书馆",
	"physique": "健身房",
	"commerce": "商场",
	"will": "自然风光",
	"charm": "酒馆",
}

# 主动行为冷却与待确认要约
var last_gift_offer_segment: int = -1
var last_gift_offer_age: int = -1
var last_comfort_age: int = -99
var last_gather_segment: int = -1
var last_craft_station_age: int = -1
var last_barter_segment: int = -1
var last_barter_age: int = -1
var last_equip_station_age: int = -1
var last_steady_bag_segment: int = -1
var last_assist_segment: int = -1
var wait_player_active: bool = false

var pending_gift_offer: Dictionary = {}
var pending_barter_offer: Dictionary = {}

# 纯提示行为冷却（无交互纯气泡不受年度名额或1/年限制，各自遵守自身冷却）
var last_slow_segment: int = -1
var last_resource_segment: int = -1
var tool_hint_mask: int = 0 # bit0=T03, bit1=T05
var last_explain_age: int = -99
var last_town_ordinal: int = -99
var last_season_rest_age: int = -1
var age_stage_cue_mask: int = 0 # bit0=20, bit1=30, bit2=50
var first_category_mask: int = 0 # bit0..4 对应 ItemsCatalog.GIFT_CATEGORIES
var last_interest_age: int = -99
var last_scenery_segment: int = -1


func reset() -> void:
	last_gift_offer_segment = -1
	last_gift_offer_age = -1
	last_comfort_age = -99
	last_gather_segment = -1
	last_craft_station_age = -1
	last_barter_segment = -1
	last_barter_age = -1
	last_equip_station_age = -1
	last_steady_bag_segment = -1
	last_assist_segment = -1
	wait_player_active = false
	pending_gift_offer.clear()
	pending_barter_offer.clear()
	last_slow_segment = -1
	last_resource_segment = -1
	tool_hint_mask = 0
	last_explain_age = -99
	last_town_ordinal = -99
	last_season_rest_age = -1
	age_stage_cue_mask = 0
	first_category_mask = 0
	last_interest_age = -99
	last_scenery_segment = -1


func to_dict() -> Dictionary:
	return {
		"last_gift_offer_segment": last_gift_offer_segment,
		"last_gift_offer_age": last_gift_offer_age,
		"last_comfort_age": last_comfort_age,
		"last_gather_segment": last_gather_segment,
		"last_craft_station_age": last_craft_station_age,
		"last_barter_segment": last_barter_segment,
		"last_barter_age": last_barter_age,
		"last_equip_station_age": last_equip_station_age,
		"last_steady_bag_segment": last_steady_bag_segment,
		"last_assist_segment": last_assist_segment,
		"last_slow_segment": last_slow_segment,
		"last_resource_segment": last_resource_segment,
		"tool_hint_mask": tool_hint_mask,
		"last_explain_age": last_explain_age,
		"last_town_ordinal": last_town_ordinal,
		"last_season_rest_age": last_season_rest_age,
		"age_stage_cue_mask": age_stage_cue_mask,
		"first_category_mask": first_category_mask,
		"last_interest_age": last_interest_age,
		"last_scenery_segment": last_scenery_segment,
	}


func from_dict(d: Dictionary) -> void:
	reset()
	if d.is_empty():
		return
	last_gift_offer_segment = int(d.get("last_gift_offer_segment", -1))
	last_gift_offer_age = int(d.get("last_gift_offer_age", -1))
	last_comfort_age = int(d.get("last_comfort_age", -99))
	last_gather_segment = int(d.get("last_gather_segment", -1))
	last_craft_station_age = int(d.get("last_craft_station_age", -1))
	last_barter_segment = int(d.get("last_barter_segment", -1))
	last_barter_age = int(d.get("last_barter_age", -1))
	last_equip_station_age = int(d.get("last_equip_station_age", -1))
	last_steady_bag_segment = int(d.get("last_steady_bag_segment", -1))
	last_assist_segment = int(d.get("last_assist_segment", -1))
	last_slow_segment = int(d.get("last_slow_segment", -1))
	last_resource_segment = int(d.get("last_resource_segment", -1))
	tool_hint_mask = int(d.get("tool_hint_mask", 0))
	last_explain_age = int(d.get("last_explain_age", -99))
	last_town_ordinal = int(d.get("last_town_ordinal", -99))
	last_season_rest_age = int(d.get("last_season_rest_age", -1))
	age_stage_cue_mask = int(d.get("age_stage_cue_mask", 0))
	first_category_mask = int(d.get("first_category_mask", 0))
	last_interest_age = int(d.get("last_interest_age", -99))
	last_scenery_segment = int(d.get("last_scenery_segment", -1))


func clear_companion_transient_offers() -> void:
	pending_gift_offer.clear()
	pending_barter_offer.clear()
	wait_player_active = false


static func get_segment_id(age: int) -> int:
	for i in range(SEGMENT_BOUNDARIES.size() - 1):
		if age >= SEGMENT_BOUNDARIES[i] and age < SEGMENT_BOUNDARIES[i + 1]:
			return i
	return SEGMENT_BOUNDARIES.size() - 2


static func get_town_ordinal(age: int, rules: GameRulesConfig) -> int:
	for i in range(rules.town_ages.size()):
		if rules.town_ages[i] == age:
			return i
	return -1


static func _get_effective_sell_price(inst: Dictionary) -> int:
	var item_id: String = String(inst.get("item_id", ""))
	var spec: Dictionary = ItemsCatalog.get_item(item_id)
	var base_sell: int = int(spec.get("sell", 0))
	if base_sell <= 0:
		return 0
	var max_dur: int = int(spec.get("dur", 0))
	if max_dur > 0:
		var cur_dur: int = int(inst.get("durability", max_dur))
		return int(floor(float(base_sell) * float(cur_dur) / float(max_dur)))
	return base_sell


func _count_player_owned_bag_items(session) -> int:
	var n: int = session.bag.instances.size()
	if session.companion != null and not session.companion.assisted_player_item.is_empty():
		n += 1
	return n


func _can_emit_pure_cue(session) -> bool:
	if session.companion == null or session.phase == JourneySession.Phase.ENDED:
		return false
	if not session.pending_companion_retain.is_empty() or not session.pending_rescue_info.is_empty():
		return false
	return true


# ==============================================================================
# 一、11 项 NPC 自主主动行为
# ==============================================================================

## 1. NPC_COMFORT：精神 < 20，每 10 年最多 1 次，实补 min(3, max_spirit - cur_spirit)
func try_npc_comfort(session) -> Dictionary:
	if session.companion == null or session.phase == JourneySession.Phase.ENDED:
		return {"triggered": false}
	if not session.pending_rescue_info.is_empty():
		return {"triggered": false}
	var cur_spirit: float = float(session.survival.get("spirit", 100.0))
	if cur_spirit >= 20.0:
		return {"triggered": false}
	if session.age - last_comfort_age < 10:
		return {"triggered": false}
	var maxv: Dictionary = SurvivalSystem.get_max_values(session.player_stats, session.equipment)
	var max_spirit: float = float(maxv.get("spirit", 100.0))
	var gain: float = minf(3.0, maxf(0.0, max_spirit - cur_spirit))
	if gain <= 0.001:
		return {"triggered": false}
	session.survival["spirit"] = clampf(cur_spirit + gain, 0.0, max_spirit)
	if float(session.survival["spirit"]) > 0.001:
		session.zero_years["spirit"] = 0
	last_comfort_age = session.age
	var npc: NpcModel = session.companion
	var line: String = "%s看你眉间有些疲惫，放缓脚步轻声宽慰了几句：“别太绷着自己，咱们顺着风慢慢走就是。”（精神 +%.0f）" % [npc.npc_name, gain]
	return {"triggered": true, "kind": "NPC_COMFORT", "line": line, "gain": gain}


## 2. NPC_ASSIST_FULL：玩家背包物理装不下时，每段最多帮拿 1 件玩家原物（至多 1 件未结清）
func can_assist_full_bag(session, item_id: String) -> bool:
	if session == null or session.companion == null or session.phase == JourneySession.Phase.ENDED:
		return false
	var npc: NpcModel = session.companion
	if not npc.assisted_player_item.is_empty():
		return false
	var seg: int = get_segment_id(session.age)
	if last_assist_segment == seg:
		return false
	return npc.bag.has_fit_space(item_id, 0.0)


func try_assist_full_bag(session, item_id: String, durability: int = -1) -> Dictionary:
	if not can_assist_full_bag(session, item_id):
		return {"ok": false}
	var npc: NpcModel = session.companion
	var seg: int = get_segment_id(session.age)
	var add_res: Dictionary = npc.bag.try_add_item_strict(item_id, durability, false, false)
	if not bool(add_res.get("ok", false)):
		return {"ok": false}
	var inst: Dictionary = add_res.get("instance", {}) as Dictionary
	npc.assisted_player_item = {
		"uid": int(inst.get("uid", -1)),
		"item_id": item_id,
		"durability": int(inst.get("durability", durability)),
		"segment_id": seg,
	}
	last_assist_segment = seg
	var item_name: String = ItemsCatalog.get_item_name(item_id)
	var line: String = "你的行囊已满，%s顺手接过「%s」放进自己小包里：“先放我这儿，到了下一座城镇再还你。”" % [npc.npc_name, item_name]
	return {"ok": true, "kind": "NPC_ASSIST_FULL", "line": line, "item_name": item_name}


## 城镇归还 / 离队返还暂存原物
func try_return_assisted_item(session, force_clear: bool = false) -> Dictionary:
	if session.companion == null:
		return {"returned": false}
	var npc: NpcModel = session.companion
	if npc.assisted_player_item.is_empty():
		return {"returned": false}
	var loan: Dictionary = npc.assisted_player_item
	var uid: int = int(loan.get("uid", -1))
	var item_id: String = String(loan.get("item_id", ""))
	var dur: int = int(loan.get("durability", -1))
	var item_name: String = ItemsCatalog.get_item_name(item_id)
	var put_res: Dictionary = session.bag.try_add_item_strict(item_id, dur, false, false)
	if bool(put_res.get("ok", false)):
		npc.bag.remove_instance_by_uid(uid)
		npc.assisted_player_item.clear()
		var line: String = "%s把替你暂存的「%s」递回你手中：“一路都替你收得好好的，放回包里吧。”" % [npc.npc_name, item_name]
		return {"returned": true, "line": line, "item_name": item_name}
	if force_clear:
		npc.bag.remove_instance_by_uid(uid)
		npc.assisted_player_item.clear()
		var drop_line: String = "%s临别前想归还暂存的「%s」，但你的行囊已满，只得遗憾留在了路边。" % [npc.npc_name, item_name]
		return {"returned": false, "dropped": true, "line": drop_line}
	return {"returned": false, "pending": true, "line": "%s想把暂存的「%s」还你，但你的行囊暂时放不下，先留着等你腾出空位。" % [npc.npc_name, item_name]}


## 3. NPC_GIFT_OFFER：玩家包内有效物 N < 3 时，每段/每年最多 1 次主动提议赠物
func try_npc_gift_offer(session) -> Dictionary:
	if session.companion == null or session.phase == JourneySession.Phase.ENDED:
		return {"triggered": false}
	if not pending_gift_offer.is_empty() or not pending_barter_offer.is_empty():
		return {"triggered": false}
	if _count_player_owned_bag_items(session) >= 3:
		return {"triggered": false}
	var seg: int = get_segment_id(session.age)
	if last_gift_offer_segment == seg or last_gift_offer_age == session.age:
		return {"triggered": false}
	var npc: NpcModel = session.companion
	var candidates: Array[Dictionary] = npc.get_personal_shareable_instances()
	if candidates.is_empty():
		return {"triggered": false}
	var pick_inst: Dictionary = candidates[session.rng.randi_range(0, candidates.size() - 1)]
	var item_id: String = String(pick_inst.get("item_id", ""))
	var item_name: String = ItemsCatalog.get_item_name(item_id)
	last_gift_offer_segment = seg
	last_gift_offer_age = session.age
	pending_gift_offer = {
		"npc_id": npc.id,
		"npc_name": npc.npc_name,
		"inst_uid": int(pick_inst.get("uid", -1)),
		"item_id": item_id,
		"item_name": item_name,
		"durability": int(pick_inst.get("durability", -1)),
		"segment_id": seg,
		"age": session.age,
		"line": "%s看你行囊空落落的，从包里翻出一件「%s」递过来：“路上留着防身用吧，要不要收下？”" % [npc.npc_name, item_name],
	}
	return {"triggered": true, "kind": "NPC_GIFT_OFFER", "offer": pending_gift_offer.duplicate(true)}


func resolve_npc_gift_offer(session, accept: bool) -> Dictionary:
	if pending_gift_offer.is_empty():
		return {"ok": false, "message": ""}
	var offer: Dictionary = pending_gift_offer.duplicate(true)
	pending_gift_offer.clear()
	if not accept:
		return {"ok": true, "accepted": false, "message": "你婉谢了%s的好意，对方笑着把「%s」收了回去。" % [String(offer["npc_name"]), String(offer["item_name"])]}
	if session.companion == null or session.companion.id != String(offer["npc_id"]):
		return {"ok": false, "message": "旅伴已不在身旁，赠予已失效。"}
	if _count_player_owned_bag_items(session) >= 3:
		return {"ok": false, "message": "你现在行囊已不缺物，对方便把东西收了回去。"}
	if session.companion_action_used_this_year:
		pending_gift_offer = offer
		return {"ok": false, "message": "本年度旅伴互动名额已用完，可待下一年再收下。"}
	var npc: NpcModel = session.companion
	var uid: int = int(offer["inst_uid"])
	if npc.bag.find_instance_by_uid(uid).is_empty():
		return {"ok": false, "message": "该物件已不在旅伴行囊中。"}
	var item_id: String = String(offer["item_id"])
	var dur: int = int(offer["durability"])
	var put_res: Dictionary = session.bag.try_add_item_strict(item_id, dur, false, false)
	if not bool(put_res.get("ok", false)):
		pending_gift_offer = offer
		return {"ok": false, "message": "行囊空间不足，暂时无法收下「%s」。" % String(offer["item_name"])}
	npc.bag.remove_instance_by_uid(uid)
	session.companion_action_used_this_year = true
	session.interacted_with_companion_this_year = true
	npc.years_without_interaction = 0
	return {
		"ok": true,
		"accepted": true,
		"item_id": item_id,
		"message": "你接过了%s主动相赠的「%s」，装进了行囊。" % [npc.npc_name, String(offer["item_name"])],
	}


## 4. NPC_GATHER_OWN：玩家走过未拾的非即食材料（12种ID），每段最多拾 1 件入 NPC 自有袋
func try_npc_gather_own(session, passed_item_id: String) -> Dictionary:
	if session.companion == null or session.phase == JourneySession.Phase.ENDED:
		return {"triggered": false}
	if not GATHER_ALLOWED_IDS.has(passed_item_id):
		return {"triggered": false}
	var seg: int = get_segment_id(session.age)
	if last_gather_segment == seg:
		return {"triggered": false}
	var npc: NpcModel = session.companion
	if npc.count_personal_shareable_items() >= 3:
		return {"triggered": false}
	var add_res: Dictionary = npc.bag.try_add_item(passed_item_id, -1, false, true)
	if not bool(add_res.get("ok", false)):
		return {"triggered": false}
	last_gather_segment = seg
	var item_name: String = ItemsCatalog.get_item_name(passed_item_id)
	var line: String = "%s弯腰把你走过时留下的「%s」拾进了自己包里：“说不定后面在营地能派上用场。”" % [npc.npc_name, item_name]
	return {"triggered": true, "kind": "NPC_GATHER_OWN", "line": line, "item_id": passed_item_id}


## 5. NPC_CRAFT_OWN：站点中用 NPC 自有可分享原料按其学识合成，每站最多 1 次
func try_npc_craft_own(session) -> Dictionary:
	if session.companion == null or session.phase == JourneySession.Phase.ENDED:
		return {"triggered": false}
	if last_craft_station_age == session.age:
		return {"triggered": false}
	var npc: NpcModel = session.companion
	var shareables: Array[Dictionary] = npc.get_personal_shareable_instances()
	if shareables.is_empty():
		return {"triggered": false}
	var npc_know: int = int(npc.stats.get("knowledge", 50))
	var counts: Dictionary = {}
	for inst in shareables:
		var iid: String = String(inst.get("item_id", ""))
		counts[iid] = int(counts.get(iid, 0)) + 1

	var best_recipe: Dictionary = {}
	var best_score: int = -9999
	var recipes: Array = ItemsCatalog.get_recipes()
	for r_v in recipes:
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v as Dictionary
		if int(r.get("min_knowledge", 0)) > npc_know:
			continue
		var inputs_arr: Array = r.get("inputs", []) as Array
		if inputs_arr.is_empty():
			continue
		var can_make: bool = true
		var in_value: int = 0
		for req_v in inputs_arr:
			if not (req_v is Dictionary):
				continue
			var req: Dictionary = req_v as Dictionary
			var ing_id: String = String(req.get("item_id", ""))
			var need: int = int(req.get("qty", 1))
			if int(counts.get(ing_id, 0)) < need:
				can_make = false
				break
			in_value += int(ItemsCatalog.get_item(ing_id).get("sell", 0)) * need
		if not can_make:
			continue
		var out_id: String = String(r.get("output_id", ""))
		if out_id == "":
			continue
		var out_spec: Dictionary = ItemsCatalog.get_item(out_id)
		var out_slot: String = String(out_spec.get("slot", ""))
		if out_slot == "bag" or out_slot == "warehouse":
			continue
		var out_qty: int = maxi(1, int(r.get("output_qty", 1)))
		var out_val: int = int(out_spec.get("sell", 0)) * out_qty
		var slot_bonus: int = 50 if (WEARABLE_SLOTS.has(out_slot) and not npc.equipped_slots.has(out_slot)) else 0
		var score: int = (out_val - in_value) + slot_bonus
		if out_val >= in_value or slot_bonus > 0:
			if score > best_score:
				best_score = score
				best_recipe = r

	if best_recipe.is_empty():
		return {"triggered": false}

	# 扣除 NPC 自有可分享原料
	var inputs_use: Array = best_recipe.get("inputs", []) as Array
	var consumed_uids: Array[int] = []
	for req_v in inputs_use:
		if not (req_v is Dictionary):
			continue
		var req: Dictionary = req_v as Dictionary
		var ing_id: String = String(req.get("item_id", ""))
		var need: int = int(req.get("qty", 1))
		for inst in npc.get_personal_shareable_instances():
			if need <= 0:
				break
			var u: int = int(inst.get("uid", -1))
			if String(inst.get("item_id", "")) == ing_id and not consumed_uids.has(u):
				consumed_uids.append(u)
				need -= 1
	for uid in consumed_uids:
		npc.bag.remove_instance_by_uid(uid)

	var out_id_final: String = String(best_recipe.get("output_id", ""))
	var out_qty_final: int = maxi(1, int(best_recipe.get("output_qty", 1)))
	var added_any: bool = false
	for _q in range(out_qty_final):
		if npc.count_personal_shareable_items() >= 3:
			break
		var add_r: Dictionary = npc.bag.try_add_item(out_id_final, -1, false, true)
		if bool(add_r.get("ok", false)):
			added_any = true

	if not added_any:
		return {"triggered": false}
	last_craft_station_age = session.age
	var out_name: String = ItemsCatalog.get_item_name(out_id_final)
	var line: String = "%s趁着歇脚的工夫，用手头材料自己做好了一件「%s」。" % [npc.npc_name, out_name]
	return {"triggered": true, "kind": "NPC_CRAFT_OWN", "line": line, "item_id": out_id_final}


## 6. NPC_EQUIP_OWN：站点中 NPC 穿戴自有更高耐久装备，每站最多 1 次
func try_npc_equip_own(session) -> Dictionary:
	if session.companion == null or session.phase == JourneySession.Phase.ENDED:
		return {"triggered": false}
	if last_equip_station_age == session.age:
		return {"triggered": false}
	var npc: NpcModel = session.companion
	var best_inst: Dictionary = {}
	var best_slot: String = ""
	var best_ratio: float = -1.0

	for inst in npc.bag.instances:
		if not npc.assisted_player_item.is_empty() and int(inst.get("uid", -1)) == int(npc.assisted_player_item.get("uid", -2)):
			continue
		var iid: String = String(inst.get("item_id", ""))
		var spec: Dictionary = ItemsCatalog.get_item(iid)
		var slot: String = String(spec.get("slot", ""))
		if not WEARABLE_SLOTS.has(slot):
			continue
		var max_dur: int = maxi(1, int(spec.get("dur", 1)))
		var cur_dur: int = int(inst.get("durability", max_dur))
		if cur_dur <= 0:
			continue
		var ratio: float = float(cur_dur) / float(max_dur)
		var cur_eq: Dictionary = npc.equipped_slots.get(slot, {}) as Dictionary
		var cur_ratio: float = -1.0
		if not cur_eq.is_empty():
			var c_max: int = maxi(1, int(cur_eq.get("max_durability", 1)))
			cur_ratio = float(cur_eq.get("durability", 0)) / float(c_max)
		if ratio > cur_ratio + 0.01 and ratio > best_ratio:
			best_ratio = ratio
			best_inst = inst
			best_slot = slot

	if best_inst.is_empty():
		return {"triggered": false}

	var prev_eq: Dictionary = npc.equipped_slots.get(best_slot, {}) as Dictionary
	var new_iid: String = String(best_inst.get("item_id", ""))
	var new_spec: Dictionary = ItemsCatalog.get_item(new_iid)
	var new_max: int = maxi(1, int(new_spec.get("dur", 1)))
	npc.bag.remove_instance_by_uid(int(best_inst.get("uid", -1)))
	npc.equipped_slots[best_slot] = {
		"item_id": new_iid,
		"durability": int(best_inst.get("durability", new_max)),
		"max_durability": new_max,
		"is_gift": bool(best_inst.get("is_gift", false)),
		"is_personal_shareable": bool(best_inst.get("is_personal_shareable", false)),
	}
	if not prev_eq.is_empty():
		npc.bag.try_add_item(
			String(prev_eq.get("item_id", "")),
			int(prev_eq.get("durability", -1)),
			bool(prev_eq.get("is_gift", false)),
			bool(prev_eq.get("is_personal_shareable", false))
		)
	last_equip_station_age = session.age
	var eq_name: String = ItemsCatalog.get_item_name(new_iid)
	var line: String = "%s整理行装时，顺手换上了自己的「%s」。" % [npc.npc_name, eq_name]
	return {"triggered": true, "kind": "NPC_EQUIP_OWN", "line": line, "slot": best_slot, "item_id": new_iid}


## 7. NPC_BARTER：已按用户要求移除等价交换主动行为
func try_npc_barter_offer(_session) -> Dictionary:
	pending_barter_offer.clear()
	return {"triggered": false}


func resolve_npc_barter_offer(session, accept: bool) -> Dictionary:
	if pending_barter_offer.is_empty():
		return {"ok": false, "message": ""}
	var offer: Dictionary = pending_barter_offer.duplicate(true)
	pending_barter_offer.clear()
	if not accept:
		return {"ok": true, "accepted": false, "message": "你婉拒了%s的交换提议，对方点头一笑并未介意。" % String(offer["npc_name"])}
	if session.companion == null or session.companion.id != String(offer["npc_id"]):
		return {"ok": false, "message": "旅伴已不在身旁，交换已失效。"}
	if session.companion_action_used_this_year:
		return {"ok": false, "message": "本年度旅伴互动名额已用完，无法完成交换。"}
	var npc: NpcModel = session.companion
	var p_uid: int = int(offer["player_uid"])
	var n_uid: int = int(offer["npc_uid"])
	var p_found: Dictionary = session.bag.find_instance_by_uid(p_uid)
	var n_found: Dictionary = npc.bag.find_instance_by_uid(n_uid)
	if p_found.is_empty() or n_found.is_empty():
		return {"ok": false, "message": "拟交换的物件已变动，交换取消。"}
	# 原子互换（先移除再尝试装入，失败则回滚）
	session.bag.remove_instance_by_uid(p_uid)
	npc.bag.remove_instance_by_uid(n_uid)
	var p_add: Dictionary = session.bag.try_add_item(String(offer["npc_item_id"]), int(offer["npc_durability"]), false, false)
	var n_add: Dictionary = npc.bag.try_add_item(String(offer["player_item_id"]), int(offer["player_durability"]), false, true)
	if not bool(p_add.get("ok", false)) or not bool(n_add.get("ok", false)):
		if bool(p_add.get("ok", false)):
			session.bag.remove_instance_by_uid(int((p_add.get("instance", {}) as Dictionary).get("uid", -1)))
		if bool(n_add.get("ok", false)):
			npc.bag.remove_instance_by_uid(int((n_add.get("instance", {}) as Dictionary).get("uid", -1)))
		session.bag.try_add_item(String(offer["player_item_id"]), int(offer["player_durability"]), false, false)
		npc.bag.try_add_item(String(offer["npc_item_id"]), int(offer["npc_durability"]), false, true)
		return {"ok": false, "message": "双方行囊空间不足以容纳互换物件，交换取消。"}
	session.companion_action_used_this_year = true
	session.interacted_with_companion_this_year = true
	npc.years_without_interaction = 0
	return {
		"ok": true,
		"accepted": true,
		"message": "你与%s等价交换了「%s」与「%s」。" % [npc.npc_name, String(offer["player_item_name"]), String(offer["npc_item_name"])],
	}


## 8. NPC_STEADY_BAG：每段最多 1 次稳住 NPC 袋内近边缘或靠口沿的物件（兼容 v4 position_px 与旧 x 字段）
func try_npc_steady_bag(session) -> Dictionary:
	if session.companion == null or session.phase == JourneySession.Phase.ENDED:
		return {"triggered": false}
	var seg: int = get_segment_id(session.age)
	if last_steady_bag_segment == seg:
		return {"triggered": false}
	var npc: NpcModel = session.companion
	var bag_sz: Vector2 = BagGeometry.bag_size(npc.bag.bag_id)
	var bw: float = maxf(100.0, bag_sz.x)
	var edge_margin: float = maxf(44.0, bw * 0.24)
	for inst in npc.bag.instances:
		if not npc.assisted_player_item.is_empty() and int(inst.get("uid", -1)) == int(npc.assisted_player_item.get("uid", -2)):
			continue
		var has_pos_px: bool = inst.has("position_px") and inst["position_px"] is Array and (inst["position_px"] as Array).size() >= 2
		var cx: float = float((inst["position_px"] as Array)[0]) if has_pos_px else float(inst.get("x", bw * 0.5))
		var cy: float = float((inst["position_px"] as Array)[1]) if has_pos_px else bag_sz.y * 0.5
		var near_side: bool = (cx < edge_margin or cx > bw - edge_margin)
		var near_rim: bool = has_pos_px and cy < maxf(48.0, bag_sz.y * 0.26)
		if near_side or near_rim:
			if has_pos_px:
				var old_xy: Array = (inst["position_px"] as Array).duplicate()
				var target_x: float = clampf(lerpf(cx, bw * 0.5, 0.35), bw * 0.25, bw * 0.75)
				inst["position_px"] = [target_x, cy]
				if not BagLayout.valid(npc.bag.bag_id, npc.bag.placed()):
					inst["position_px"] = old_xy
			else:
				inst["x"] = clampf(cx, bw * 0.25, bw * 0.75)
			last_steady_bag_segment = seg
			var item_name: String = ItemsCatalog.get_item_name(String(inst.get("item_id", "")))
			return {
				"triggered": true,
				"kind": "NPC_STEADY_BAG",
				"line": "%s伸手把包边晃动的「%s」往里按稳了些。" % [npc.npc_name, item_name],
			}
	return {"triggered": false}


## 9. NPC_WAIT_PLAYER：玩家停步且旅伴在前方时，停步回望等待
func update_wait_player(session, player_stopped: bool, companion_ahead: bool) -> bool:
	if session.companion == null or session.phase == JourneySession.Phase.ENDED:
		wait_player_active = false
		return false
	if player_stopped and companion_ahead:
		wait_player_active = true
	elif not player_stopped:
		wait_player_active = false
	return wait_player_active


# ==============================================================================
# 二、11 项 NPC 纯对话提示（无交互纯气泡，不受年度名额或1/年限制，各自遵守自身冷却）
# ==============================================================================

## 通知玩家首次获得五大类道具（记录掩码，即使独行也记录）
func record_first_category_obtained(session, item_id: String) -> Dictionary:
	var spec: Dictionary = ItemsCatalog.get_item(item_id)
	var cat: String = String(spec.get("cat", ""))
	var idx: int = ItemsCatalog.GIFT_CATEGORIES.find(cat)
	if idx < 0:
		return {"triggered": false}
	var bit: int = 1 << idx
	if (first_category_mask & bit) != 0:
		return {"triggered": false}
	first_category_mask |= bit
	if not _can_emit_pure_cue(session):
		return {"triggered": false}
	var cat_cn: String = String(ItemsCatalog.GIFT_CATEGORY_NAMES.get(cat, cat))
	var item_name: String = ItemsCatalog.get_item_name(item_id)
	var line: String = "%s看你收好「%s」，笑着随口一提：“这也是你这趟路上头一回带「%s」吧。”" % [session.companion.npc_name, item_name, cat_cn]
	return {"triggered": true, "kind": "NPC_CUE_FIRST_CATEGORY", "line": line}


## 城镇付费休息成功换季后的纯提示（NPC_CUE_SEASON）
func try_cue_season_change(session, new_season_name: String) -> Dictionary:
	if not _can_emit_pure_cue(session):
		return {"triggered": false}
	if last_season_rest_age == session.age:
		return {"triggered": false}
	last_season_rest_age = session.age
	var line: String = "%s推开旅店窗望了望天色：“一觉醒来，风里已经是%s天的气息了。”" % [session.companion.npc_name, new_season_name]
	return {"triggered": true, "kind": "NPC_CUE_SEASON", "line": line}


## 城镇首次进入且可闲逛时的地点建议（NPC_HINT_TOWN_STROLL）
func try_hint_town_stroll(session) -> Dictionary:
	if not _can_emit_pure_cue(session):
		return {"triggered": false}
	if session.station_type != "town" or session.station_hangout_used:
		return {"triggered": false}
	var ord: int = get_town_ordinal(session.age, session.rules)
	if ord < 0 or ord - last_town_ordinal < 2:
		return {"triggered": false}
	var npc: NpcModel = session.companion
	var best_stat: String = TOWN_STROLL_STAT_ORDER[0]
	var best_val: int = -1
	for st in TOWN_STROLL_STAT_ORDER:
		var v: int = int(npc.stats.get(st, 0))
		if v > best_val:
			best_val = v
			best_stat = st
	var place_cn: String = String(TOWN_STROLL_MAP.get(best_stat, "图书馆"))
	last_town_ordinal = ord
	var line: String = "%s望了望镇上的街口，轻声提议：“要是有空闲逛，去「%s」那边走走说不定挺合心意。”" % [npc.npc_name, place_cn]
	return {"triggered": true, "kind": "NPC_HINT_TOWN_STROLL", "line": line, "place": place_cn}


## 统一纯提示仲裁入口（单次最多触发 1 条最高优先级气泡，不设年度上限）
func evaluate_pure_cues(session, ctx: Dictionary = {}) -> Dictionary:
	if not _can_emit_pure_cue(session):
		return {"triggered": false}
	var npc: NpcModel = session.companion
	var seg: int = get_segment_id(session.age)

	# 1. NPC_HINT_SLOW_STAMINA_LT：快走档 + 体力 < 20
	if int(session.walk_speed_tier) == 2 and float(session.survival.get("stamina", 100.0)) < 20.0 and last_slow_segment != seg:
		last_slow_segment = seg
		return {
			"triggered": true,
			"kind": "NPC_HINT_SLOW_STAMINA_LT",
			"line": "%s看你步子迈得太急，轻声提醒：“你气息有些喘了，不如把步速放慢一档歇歇脚吧。”" % npc.npc_name,
		}

	# 2. NPC_HINT_RESOURCE：前方有可直食的食水资源
	var nearby_res_id: String = String(ctx.get("nearby_resource_id", ""))
	if HINT_RESOURCE_IDS.has(nearby_res_id) and last_resource_segment != seg:
		last_resource_segment = seg
		var r_name: String = ItemsCatalog.get_item_name(nearby_res_id)
		return {
			"triggered": true,
			"kind": "NPC_HINT_RESOURCE",
			"line": "%s朝路边抬了抬下巴：“前头好像有「%s」，正好可以补点食水。”" % [npc.npc_name, r_name],
		}

	# 3. NPC_HINT_TOOL_NODE：14岁后持有效工具遇对应节点
	var nearby_node: String = String(ctx.get("nearby_tool_node", ""))
	if session.age >= 14 and nearby_node != "":
		var tool_eq: Dictionary = session.equipment.get("tool", {}) as Dictionary
		var tid: String = String(tool_eq.get("item_id", ""))
		if int(tool_eq.get("durability", 0)) > 0:
			if tid == "T03" and (nearby_node == "NODE_W" or nearby_node == "NODE_A") and (tool_hint_mask & 1) == 0:
				tool_hint_mask |= 1
				return {
					"triggered": true,
					"kind": "NPC_HINT_TOOL_NODE",
					"line": "%s看了一眼你手里的采集刀：“前头那处林木丛，正好能用刀顺手采些材料。”" % npc.npc_name,
				}
			if tid == "T05" and nearby_node == "NODE_C" and (tool_hint_mask & 2) == 0:
				tool_hint_mask |= 2
				return {
					"triggered": true,
					"kind": "NPC_HINT_TOOL_NODE",
					"line": "%s指了指路旁的湿润土坡：“你带着小铲子，这儿正好能挖些好土料。”" % npc.npc_name,
				}

	# 4. NPC_HINT_EXPLAIN_NEGATIVE：上一年负面聊天或普通亲密被拒，次年自动解释（全局 ≥4 年冷却）
	if not npc.last_negative_event.is_empty():
		var neg: Dictionary = npc.last_negative_event
		var neg_age: int = int(neg.get("age", -99))
		if not bool(neg.get("explained", false)) and session.age == neg_age + 1 and session.age - last_explain_age >= 4:
			neg["explained"] = true
			last_explain_age = session.age
			var reason: String = String(neg.get("reason", "chat"))
			var line: String = "%s轻声开口：“去年那回聊得不太投机，我语气有点急，其实不是针对你。”" % npc.npc_name if reason == "chat" else "%s有些不好意思地笑了笑：“去年拒绝你的时候别往心里去，我只是那会儿还没习惯。”" % npc.npc_name
			return {"triggered": true, "kind": "NPC_HINT_EXPLAIN_NEGATIVE", "line": line}

	# 5. NPC_CUE_AGE：玩家跨入 20/30/50 岁新人生阶段，原伴仍在
	var stage_ages: Array[int] = [20, 30, 50]
	for i in range(stage_ages.size()):
		var sa: int = stage_ages[i]
		var bit: int = 1 << i
		if session.age == sa and npc.joined_age < sa and (age_stage_cue_mask & bit) == 0:
			age_stage_cue_mask |= bit
			var st_name: String = session.rules.get_stage_name(sa)
			return {
				"triggered": true,
				"kind": "NPC_CUE_AGE",
				"line": "%s转头看了看你，眼中带着笑意：“一晃你都步入%s了，能陪你走到这一程真好。”" % [npc.npc_name, st_name],
			}

	# 6. NPC_CUE_ANNIVERSARY：同一现任同行满 5/10/15 年
	if npc.joined_age >= 0 and session.age < session.rules.end_age:
		var years_together: int = session.age - npc.joined_age
		for m in [5, 10, 15]:
			if years_together == m and not npc.anniversary_cues_shown.has(m):
				npc.anniversary_cues_shown.append(m)
				return {
					"triggered": true,
					"kind": "NPC_CUE_ANNIVERSARY",
					"line": "%s数着路程轻轻感叹：“算起来，咱们已经结伴走过整整 %d 年了呢。”" % [npc.npc_name, m],
				}

	# 7. NPC_CUE_INTEREST：熟悉及以上，当前观察到喜好前 2 类物品（每 NPC 1 次 + 全局 ≥5 年）
	var obs_item_id: String = String(ctx.get("observable_item_id", ""))
	if obs_item_id != "" and npc.get_relation_stage_index() >= 1 and not npc.interest_cue_shown and session.age - last_interest_age >= 5:
		var tier: String = npc.get_gift_tier(obs_item_id)
		if tier == "favorite" or tier == "like":
			npc.interest_cue_shown = true
			last_interest_age = session.age
			var obs_name: String = ItemsCatalog.get_item_name(obs_item_id)
			return {
				"triggered": true,
				"kind": "NPC_CUE_INTEREST",
				"line": "%s多看了两眼「%s」，神色柔和了些：“这种物件看着就挺合眼缘的。”" % [npc.npc_name, obs_name],
			}

	# 8. NPC_CUE_SCENERY：道路前方景色锚点，每段最多 1 次
	var scenery_label: String = String(ctx.get("scenery_label", ""))
	if scenery_label != "" and last_scenery_segment != seg:
		last_scenery_segment = seg
		return {
			"triggered": true,
			"kind": "NPC_CUE_SCENERY",
			"line": "%s顺着前路望向远处的%s，轻声说道：“这一段的风景真开阔，走起来心里也松快。”" % [npc.npc_name, scenery_label],
		}

	return {"triggered": false}
