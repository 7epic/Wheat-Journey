class_name SaveSchema
extends RefCounted
## v4 只读迁移旧档。玩家、旅伴和候选旅伴通过相同的二维容器迁移。

const CURRENT_VERSION: int = 4

const LEGACY_ITEM_MAP: Dictionary = {
	"water": "W01",
	"berry": "W02",
	"bread": "W04",
	"wheat": "M01",
	"herb": "P01",
	"wood": "M06",
	"stone": "M02",
	"fiber": "M03",
}


static func wrap_session_payload(session_dict: Dictionary, reason: String = "manual") -> Dictionary:
	return {
		"schema_version": CURRENT_VERSION,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"reason": reason,
		"session": session_dict,
	}


static func migrate_and_validate(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {"ok": false, "reason": "存档格式不是合法 JSON 对象", "data": {}}
	var d: Dictionary = (raw as Dictionary).duplicate(true)
	var ver := int(d.get("schema_version", 1))
	if ver > CURRENT_VERSION:
		return {"ok": false, "reason": "存档版本(%d)高于当前程序支持版本(%d)" % [ver, CURRENT_VERSION], "data": {}}

	if ver < 3:
		var legacy_session: Dictionary = d.get("session", d) if d.has("session") else d
		var migrated_session := _migrate_legacy_to_v3(legacy_session)
		d = {
			"schema_version": CURRENT_VERSION,
			"saved_at_unix": int(d.get("saved_at_unix", 0)),
			"reason": String(d.get("reason", "migrated_to_v3")),
			"session": migrated_session,
		}

	if not d.has("session") or not (d["session"] is Dictionary):
		return {"ok": false, "reason": "存档缺少 session 数据块", "data": {}}

	var sess: Dictionary = d["session"]
	if not sess.has("age") or not sess.has("phase"):
		return {"ok": false, "reason": "存档 session 缺少核心字段(age/phase)", "data": {}}

	for owner in [sess, sess.get("companion"), sess.get("station_candidate")]:
		if owner is Dictionary and owner.has("bag"):
			if not owner.bag is Dictionary or not owner.bag.get("instances", []) is Array:
				return {"ok": false, "reason": "背包数据无效", "data": {}}
			if int(owner.bag.get("layout_version", 0)) == 2:
				var pose_chk := _validate_v4_bag_poses(owner.bag)
				if not bool(pose_chk["ok"]):
					return {"ok": false, "reason": String(pose_chk["reason"]), "data": {}}
			var bag := PhysicalBagContainer.new()
			bag.from_dict(owner.bag)
			owner.bag = bag.to_dict()
	d.schema_version = CURRENT_VERSION
	sess.schema_version = CURRENT_VERSION
	return {"ok": true, "reason": "", "data": d}


static func _validate_v4_bag_poses(bag_dict: Dictionary) -> Dictionary:
	var bid := str(bag_dict.get("bag_id", "E09"))
	if not ItemsCatalog.is_bag(bid):
		bid = "E09"
	var bsz := BagGeometry.bag_size(bid)
	# 兼容敞口物理背包袋口上方适度堆叠（y 向上放宽至 -0.75 * height），同时严格拒绝损坏类型、非有限数与大幅越界坐标
	var env := Rect2(Vector2(-32.0, -bsz.y * 0.75), Vector2(bsz.x + 64.0, bsz.y * 1.75 + 32.0))
	var seen_uids: Dictionary = {}
	for raw in (bag_dict.get("instances", []) as Array):
		if not (raw is Dictionary):
			return {"ok": false, "reason": "背包物品条目格式无效"}
		var item: Dictionary = raw as Dictionary
		var iid := String(item.get("item_id", ""))
		if iid == "" or not ItemsCatalog.has_item(iid):
			return {"ok": false, "reason": "背包包含未知物品 ID: %s" % iid}
		var uid := int(item.get("uid", 0))
		if uid <= 0 or seen_uids.has(uid):
			return {"ok": false, "reason": "背包物品 UID 无效或重复"}
		seen_uids[uid] = true
		if item.has("position_px"):
			var xy: Variant = item["position_px"]
			if not (xy is Array) or (xy as Array).size() != 2:
				return {"ok": false, "reason": "背包物品坐标损坏"}
			var x_v: Variant = (xy as Array)[0]
			var y_v: Variant = (xy as Array)[1]
			if not (x_v is int or x_v is float) or not (y_v is int or y_v is float):
				return {"ok": false, "reason": "背包物品坐标非数值"}
			var px := float(x_v)
			var py := float(y_v)
			if not is_finite(px) or not is_finite(py):
				return {"ok": false, "reason": "背包物品坐标包含非有限值"}
			var rot_v: Variant = item.get("rotation_rad", 0.0)
			if not (rot_v is int or rot_v is float) or not is_finite(float(rot_v)):
				return {"ok": false, "reason": "背包物品角度损坏"}
			if not env.has_point(Vector2(px, py)):
				return {"ok": false, "reason": "背包物品布局越界（%.1f, %.1f）" % [px, py]}
	return {"ok": true, "reason": ""}


static func _migrate_legacy_to_v3(old: Dictionary) -> Dictionary:
	var age: int = clampi(int(old.get("age", 10)), 10, 80)
	var phase: int = clampi(int(old.get("phase", 1)), 0, 5)

	# 1. 映射旧 8 维/任意属性到 V1.2 6 维
	var raw_stats: Dictionary = old.get("player_stats", old.get("stats", {})) if (old.get("player_stats", null) is Dictionary or old.get("stats", null) is Dictionary) else {}
	var stats_v3: Dictionary = {
		"knowledge": clampi(int(raw_stats.get("knowledge", 34)), 0, 100),
		"physique": clampi(int(raw_stats.get("physique", raw_stats.get("vitality", 34))), 0, 100),
		"commerce": clampi(int(raw_stats.get("commerce", raw_stats.get("pragmatism", 33))), 0, 100),
		"will": clampi(int(raw_stats.get("will", raw_stats.get("talent", 33))), 0, 100),
		"charm": clampi(int(raw_stats.get("charm", raw_stats.get("appearance", 33))), 0, 100),
		"morality": clampi(int(raw_stats.get("morality", raw_stats.get("kindness", 33))), 0, 100),
	}

	# 2. 迁移旧背包计数字典到 V1.2 PhysicalBagContainer
	var bag := PhysicalBagContainer.new()
	bag.reset_as_bag("E09")
	var raw_inv: Variant = old.get("inventory", {})
	var items_map: Dictionary = {}
	if raw_inv is Dictionary:
		if (raw_inv as Dictionary).has("items") and raw_inv["items"] is Dictionary:
			items_map = raw_inv["items"]
		else:
			items_map = raw_inv
	for k in items_map.keys():
		var mapped_id := String(LEGACY_ITEM_MAP.get(String(k), String(k)))
		if not ItemsCatalog.has_item(mapped_id):
			continue
		var qty := maxi(int(items_map[k]), 0)
		for _i in range(qty):
			bag.instances.append(bag.make_instance_dict(mapped_id))
	var stock := bag.to_dict()
	stock.erase("layout_version")
	bag.from_dict(stock)

	# 3. 生存状态
	var raw_surv: Dictionary = old.get("survival", {}) if old.get("survival", null) is Dictionary else {}
	var surv_v3: Dictionary = {
		"thirst": float(raw_surv.get("thirst", old.get("thirst", 100.0))),
		"hunger": float(raw_surv.get("hunger", old.get("hunger", 100.0))),
		"stamina": float(raw_surv.get("stamina", old.get("stamina", 90.0))),
		"spirit": float(raw_surv.get("spirit", old.get("spirit", 90.0))),
	}

	# 4. 旅伴与离队名单
	var comp_sys: Dictionary = old.get("companion_sys", {}) if old.get("companion_sys", null) is Dictionary else {}
	var comp_raw: Variant = comp_sys.get("companion", old.get("companion", null))
	var departed_raw: Array = comp_sys.get("departed_ids", old.get("departed_ids", []))

	return {
		"schema_version": CURRENT_VERSION,
		"rules_version": "1.2",
		"phase": phase,
		"age": age,
		"year_elapsed_sec": float(old.get("year_elapsed_sec", 0.0)),
		"total_distance_m": float(old.get("total_distance_m", old.get("travel_distance", 0.0))),
		"player_stats": stats_v3,
		"player_appearance": old.get("player_appearance", {}),
		"survival": surv_v3,
		"zero_years": {"thirst": 0, "hunger": 0, "stamina": 0, "spirit": 0},
		"gold": maxi(0, int(old.get("gold", 6))),
		"bag": bag.to_dict(),
		"equipment": {},
		"companion": comp_raw if comp_raw is Dictionary else null,
		"departed_ids": departed_raw.duplicate(),
		"companion_action_used_this_year": bool(old.get("companion_action_used_this_year", false)),
		"interacted_with_companion_this_year": bool(old.get("interacted_with_companion_this_year", false)),
		"year_end_prompt_shown_this_year": false,
		"station_type": String(old.get("station_type", "")),
		"station_rest_used": bool(old.get("station_rest_used", false)),
		"station_hangout_used": bool(old.get("station_hangout_used", false)),
		"station_hangout_id": "",
		"station_hangout_event_done": false,
		"station_market_stock": {},
		"station_candidate": null,
		"childhood_round": int(old.get("childhood_round", 5 if phase > 0 else 0)),
		"childhood_used_ids": [],
		"childhood_current_choices": [],
		"next_event_age": age + 3,
		"used_event_ids": [],
		"active_event": {},
		"pending_event_rewards": [],
		"pickup_spawn_timer": float(old.get("pickup_spawn_timer", 0.0)),
		"guarantee_window_years": 0,
		"spawned_water_in_window": false,
		"spawned_food_in_window": false,
		"early_craft_guarantees_remaining": [],
		"ending_data": old.get("ending_data", {}),
		"logs": old.get("logs", []),
	}
