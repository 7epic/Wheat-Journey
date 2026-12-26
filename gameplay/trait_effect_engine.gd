class_name TraitEffectEngine
extends RefCounted
## V1.4.22 80 条 NPC 性格/天赋标签与 173 条原子效果统一引擎（唯一真相源）

const TRAITS_JSON_PATH: String = "res://data/npc_traits_v12.json"

const STAT_CN_TO_KEY: Dictionary = {
	"学识": "knowledge",
	"体质": "physique",
	"经商": "commerce",
	"意志": "will",
	"魅力": "charm",
}

const STAT_KEY_TO_CN: Dictionary = {
	"knowledge": "学识",
	"physique": "体质",
	"commerce": "经商",
	"will": "意志",
	"charm": "魅力",
}

const CAT_KEY_TO_CN: Dictionary = {
	"food_drink": "饮食",
	"material": "材料",
	"plant": "植物",
	"craft": "工艺品",
	"equipment": "装备",
}

const ACTION_ID_TO_CN: Dictionary = {
	"hold_hands": "牵手",
	"hug": "拥抱",
	"pat_head": "摸头",
	"sit_back": "背靠背坐",
}

const POOL_KEY_TO_CN: Dictionary = {
	"general": "通用",
	"solo": "独行",
	"companion": "旅伴",
}

static var _loaded: bool = false
static var _traits_by_id: Dictionary = {}
static var _groups: Dictionary = {}
static var _group_order: Array[String] = []
static var _craftable_output_ids: Dictionary = {}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_traits_by_id.clear()
	_groups.clear()
	_group_order.clear()
	_craftable_output_ids.clear()

	if FileAccess.file_exists(TRAITS_JSON_PATH):
		var raw: String = FileAccess.get_file_as_string(TRAITS_JSON_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			var root: Dictionary = parsed as Dictionary
			var grps: Dictionary = root.get("groups", {}) as Dictionary
			for gk_v in grps.keys():
				var gk: String = String(gk_v)
				var arr: Array[String] = []
				for tid_v in (grps[gk] as Array):
					arr.append(String(tid_v))
				_groups[gk] = arr
				_group_order.append(gk)
			_group_order.sort()
			for tr_v in (root.get("traits", []) as Array):
				if tr_v is Dictionary:
					var tr: Dictionary = tr_v as Dictionary
					var tid: String = String(tr.get("id", ""))
					if tid != "":
						_traits_by_id[tid] = tr

	# 预索引活跃配方产物，供 craftable 条件判定
	var all_recipes: Array = ItemsCatalog.get_recipes()
	for rec_v in all_recipes:
		if rec_v is Dictionary:
			var rec: Dictionary = rec_v as Dictionary
			var out_id: String = String(rec.get("output_id", rec.get("output", rec.get("out", ""))))
			if out_id != "":
				_craftable_output_ids[out_id] = true


static func get_trait(trait_id: String) -> Dictionary:
	_ensure_loaded()
	return (_traits_by_id.get(trait_id, {}) as Dictionary)


static func is_item_craftable(item_id: String) -> bool:
	_ensure_loaded()
	return _craftable_output_ids.has(item_id)


static func roll_traits_for_npc(rng: RandomNumberGenerator) -> Array[String]:
	## 10 组互斥分组各随机抽 1 条，恒为 10 条不重复标签
	_ensure_loaded()
	var picked: Array[String] = []
	for gk in _group_order:
		var pool: Array = _groups.get(gk, []) as Array
		if pool.is_empty():
			continue
		var idx: int = rng.randi_range(0, pool.size() - 1) if rng != null else 0
		picked.append(String(pool[idx]))
	return picked


static func apply_generation_traits(npc) -> void:
	## 生成结算：GEN_TRANSFER（五维守恒转移，单维距原值 ±8，范围 0..100）+ CAP_DELTA（H 修正，无硬夹）
	_ensure_loaded()
	if npc == null or npc.traits.is_empty():
		return
	var orig_stats: Dictionary = npc.stats.duplicate(true)
	var stat_changed: bool = false
	var cap_delta: float = 0.0

	for tid in npc.traits:
		var tr: Dictionary = _traits_by_id.get(tid, {}) as Dictionary
		for eff_v in (tr.get("effects", []) as Array):
			if not (eff_v is Dictionary):
				continue
			var eff: Dictionary = eff_v as Dictionary
			if String(eff.get("hook", "")) != "GEN":
				continue
			var target: String = String(eff.get("target", ""))
			var val: float = float(eff.get("value", 0.0))
			if target == "GEN_TRANSFER":
				var cond: Dictionary = eff.get("cond", {}) as Dictionary
				var from_key: String = String(STAT_CN_TO_KEY.get(String(cond.get("from", "")), ""))
				var to_key: String = String(STAT_CN_TO_KEY.get(String(cond.get("to", "")), ""))
				if from_key == "" or to_key == "" or from_key == to_key:
					continue
				var cur_from: int = int(npc.stats.get(from_key, 50))
				var cur_to: int = int(npc.stats.get(to_key, 50))
				var orig_from: int = int(orig_stats.get(from_key, cur_from))
				var orig_to: int = int(orig_stats.get(to_key, cur_to))
				var req: int = int(round(val))
				var avail_from: int = mini(cur_from, cur_from - (orig_from - 8))
				var avail_to: int = mini(100 - cur_to, (orig_to + 8) - cur_to)
				var moved: int = maxi(0, mini(req, mini(avail_from, avail_to)))
				if moved > 0:
					npc.stats[from_key] = cur_from - moved
					npc.stats[to_key] = cur_to + moved
					stat_changed = true
			elif target == "CAP_DELTA":
				cap_delta += val

	if absf(cap_delta) > 0.0001:
		npc.h_base = maxf(10.0, npc.h_base + cap_delta)

	if stat_changed:
		_recompute_stat_rankings(npc)


static func _recompute_stat_rankings(npc) -> void:
	var keys: Array[String] = ["knowledge", "physique", "commerce", "will", "charm"]
	var sorted_keys: Array[String] = keys.duplicate()
	sorted_keys.sort_custom(func(a: String, b: String) -> bool:
		var va: int = int(npc.stats.get(a, 0))
		var vb: int = int(npc.stats.get(b, 0))
		if va != vb:
			return va > vb
		return keys.find(a) < keys.find(b)
	)
	npc.dominant_stat = sorted_keys[0]
	npc.secondary_stat = sorted_keys[1]
	npc.weakness_stat = sorted_keys[sorted_keys.size() - 1]
	var total: float = 0.0
	for k in keys:
		total += float(npc.stats.get(k, 50))
	npc.base_ability = total / 5.0


static func get_join_init_delta(npc) -> float:
	## 正式入队时计算 INIT_DELTA（TR217 +10 / TR218 -6），不自动揭露
	var res: Dictionary = evaluate(npc, "JOIN", "INIT_DELTA", {}, false)
	return float(res.get("delta", 0.0))


static func get_inherent_state_ratio(survival: Dictionary, player_stats: Dictionary, key: String) -> float:
	## V1.4.22 §10.2.1：固有上限快照（不含装备/外套加成），返回 0..100 百分数
	var inherent_max: Dictionary = SurvivalSystem.get_max_values(player_stats, {})
	var denom: float = maxf(1.0, float(inherent_max.get(key, 100.0)))
	return clampf(100.0 * float(survival.get(key, 0.0)) / denom, 0.0, 100.0)


static func evaluate(npc, hook: String, target: String, ctx: Dictionary = {}, auto_reveal: bool = true) -> Dictionary:
	_ensure_loaded()
	var total_delta: float = 0.0
	var triggered_traits: Array[String] = []
	var newly_revealed: Array[Dictionary] = []

	if npc == null or npc.traits.is_empty():
		return {"delta": 0.0, "triggered_traits": triggered_traits, "newly_revealed": newly_revealed}

	for tid in npc.traits:
		var tr: Dictionary = _traits_by_id.get(tid, {}) as Dictionary
		if tr.is_empty():
			continue
		var trait_hit: bool = false
		for eff_v in (tr.get("effects", []) as Array):
			if not (eff_v is Dictionary):
				continue
			var eff: Dictionary = eff_v as Dictionary
			if String(eff.get("hook", "")) != hook:
				continue
			if String(eff.get("target", "")) != target:
				continue
			var cond: Dictionary = eff.get("cond", {}) as Dictionary
			if _matches_cond(npc, cond, ctx):
				var val: float = float(eff.get("value", 0.0))
				if absf(val) > 0.0001:
					total_delta += val
					trait_hit = true
		if trait_hit:
			triggered_traits.append(tid)
			if auto_reveal and npc.reveal_trait(tid):
				newly_revealed.append({
					"id": tid,
					"name": String(tr.get("name", tid)),
					"desc": String(tr.get("desc", "")),
				})

	return {
		"delta": total_delta,
		"triggered_traits": triggered_traits,
		"newly_revealed": newly_revealed,
	}


static func reveal_triggered_traits(npc, trait_ids: Array[String]) -> Array[Dictionary]:
	_ensure_loaded()
	var newly: Array[Dictionary] = []
	if npc == null:
		return newly
	for tid in trait_ids:
		if npc.reveal_trait(tid):
			var tr: Dictionary = _traits_by_id.get(tid, {}) as Dictionary
			newly.append({
				"id": tid,
				"name": String(tr.get("name", tid)),
				"desc": String(tr.get("desc", "")),
			})
	return newly


static func _matches_cond(npc, cond: Dictionary, ctx: Dictionary) -> bool:
	if cond.is_empty():
		return true

	for k_v in cond.keys():
		var k: String = String(k_v)
		var expected: Variant = cond[k]
		match k:
			"answerAttr":
				var attr_cn: String = String(ctx.get("answerAttr", ""))
				if not _array_has_str(expected, attr_cn):
					return false
			"rank":
				var rnk: String = String(ctx.get("rank", ""))
				if not _array_has_str(expected, rnk):
					return false
			"eventQ":
				var eq_cn: String = String(ctx.get("eventQ", ""))
				if not _array_has_str(expected, eq_cn):
					return false
			"branch":
				var br_cn: String = String(ctx.get("branch", ""))
				if not _array_has_str(expected, br_cn):
					return false
			"sign":
				var sgn: String = String(ctx.get("sign", ""))
				if sgn != String(expected):
					return false
			"itemCat":
				var ic_cn: String = String(ctx.get("itemCat", ""))
				if not _array_has_str(expected, ic_cn):
					return false
			"itemCatNot":
				var icn_cn: String = String(ctx.get("itemCat", ""))
				if icn_cn == "" or _array_has_str(expected, icn_cn):
					return false
			"craftable":
				if bool(ctx.get("craftable", false)) != bool(expected):
					return false
			"itemCost":
				if bool(ctx.get("itemCost", false)) != bool(expected):
					return false
			"act":
				var act_cn: String = String(ctx.get("act", ""))
				if not _array_has_str(expected, act_cn):
					return false
			"outcome":
				var oc: String = String(ctx.get("outcome", ""))
				if not _array_has_str(expected, oc):
					return false
			"stage":
				var st_idx: int = int(ctx.get("stage", npc.get_relation_stage_index()))
				if not _array_has_int(expected, st_idx):
					return false
			"recentGiftCountEq":
				if int(ctx.get("recentGiftCount", -1)) != int(expected):
					return false
			"difficulty":
				var diff_val: int = int(ctx.get("difficulty", -1))
				if not _array_has_int(expected, diff_val):
					return false
			"topic":
				var tp: String = String(ctx.get("topic", ""))
				if not _array_has_str(expected, tp):
					return false
			"choice":
				var ch: String = String(ctx.get("choice", ""))
				if not _array_has_str(expected, ch):
					return false
			"answerIsDominant":
				if bool(ctx.get("answerIsDominant", false)) != bool(expected):
					return false
			"answerIsWeakest":
				if bool(ctx.get("answerIsWeakest", false)) != bool(expected):
					return false
			"topicCountEq":
				if int(ctx.get("topicCount", -1)) != int(expected):
					return false
			"topicCountMin":
				if int(ctx.get("topicCount", -1)) < int(expected):
					return false
			"recentActCountEq":
				if int(ctx.get("recentActCount", -1)) != int(expected):
					return false
			"recentActCountMin":
				if int(ctx.get("recentActCount", -1)) < int(expected):
					return false
			"item":
				var iid: String = String(ctx.get("item", ""))
				if not _array_has_str(expected, iid):
					return false
			"durRatioMin":
				if float(ctx.get("durRatio", -1.0)) < float(expected):
					return false
			"durRatioLt":
				var dr: float = float(ctx.get("durRatio", 1.0))
				if dr < 0.0 or dr >= float(expected):
					return false
			"buyPriceMax":
				var bp_max: int = int(ctx.get("buyPrice", 9999))
				if bp_max <= 0 or bp_max > int(expected):
					return false
			"buyPriceMin":
				if int(ctx.get("buyPrice", 0)) < int(expected):
					return false
			"restoreLowState":
				var thr: float = float(expected)
				if not bool(ctx.get("restoreLowStateMatched", false)):
					var min_matched_ratio: float = float(ctx.get("restoreStateMinRatio", 100.0))
					if min_matched_ratio >= thr:
						return false
			"rewardCatAny":
				var rcats: Array = ctx.get("rewardCats", []) as Array
				var any_hit: bool = false
				for rc in rcats:
					if _array_has_str(expected, String(rc)):
						any_hit = true
						break
				if not any_hit:
					return false
			"requestElapsedEq":
				if int(ctx.get("requestElapsed", -1)) != int(expected):
					return false
			"requestElapsedMin":
				if int(ctx.get("requestElapsed", -1)) < int(expected):
					return false
			"pool":
				var pl: String = String(ctx.get("pool", ""))
				if not _array_has_str(expected, pl):
					return false
			"stateReq":
				if bool(ctx.get("stateReq", false)) != bool(expected):
					return false
			"requiredStateRatioMin":
				if float(ctx.get("requiredStateRatio", -1.0)) < float(expected):
					return false
			"requiredStateRatioLt":
				if float(ctx.get("requiredStateRatio", 100.0)) >= float(expected):
					return false
			"energyRatioLt":
				if float(ctx.get("energyRatio", 100.0)) >= float(expected):
					return false
			"mindRatioMin":
				if float(ctx.get("mindRatio", -1.0)) < float(expected):
					return false
			"mindRatioLt":
				if float(ctx.get("mindRatio", 100.0)) >= float(expected):
					return false
			"pBaseMax":
				if float(ctx.get("pBase", 1.0)) > float(expected) + 0.0001:
					return false
			"pBaseMin":
				if float(ctx.get("pBase", 0.0)) < float(expected) - 0.0001:
					return false
			"eventQValueMin":
				if float(ctx.get("eventQValue", -1.0)) < float(expected):
					return false
			"eventQValueLt":
				if float(ctx.get("eventQValue", 100.0)) >= float(expected):
					return false
			"eventElapsedMax":
				if float(ctx.get("eventElapsed", 99.0)) > float(expected) + 0.0001:
					return false
			"eventElapsedMin":
				if float(ctx.get("eventElapsed", 0.0)) < float(expected) - 0.0001:
					return false
			"moralSign":
				var ms: String = String(ctx.get("moralSign", ""))
				if not _array_has_str(expected, ms):
					return false
			"stateGainAny":
				var sg: Array = ctx.get("stateGains", []) as Array
				var sg_hit: bool = false
				for g in sg:
					if _array_has_str(expected, String(g)):
						sg_hit = true
						break
				if not sg_hit:
					return false
			"itemEnergyMin":
				if float(ctx.get("itemEnergy", 0.0)) < float(expected):
					return false
			"waterBenefit":
				if bool(ctx.get("waterBenefit", false)) != bool(expected):
					return false
			"itemWaterMin":
				if float(ctx.get("itemWater", 0.0)) < float(expected):
					return false
			"itemMindMin":
				if float(ctx.get("itemMind", 0.0)) < float(expected):
					return false
			_:
				pass
	return true


static func _array_has_str(arr_v: Variant, target: String) -> bool:
	if arr_v is Array:
		for v in (arr_v as Array):
			if String(v) == target:
				return true
		return false
	return String(arr_v) == target


static func _array_has_int(arr_v: Variant, target: int) -> bool:
	if arr_v is Array:
		for v in (arr_v as Array):
			if int(v) == target:
				return true
		return false
	return int(arr_v) == target
