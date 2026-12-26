class_name NpcModel
extends RefCounted
## V1.2 NPC 数据模型（严格5维无道德、5类唯一礼物喜好、4个人生阶段、E09物理小包、隐藏数值逐层揭露）

const RELATION_STAGE_NAMES: Array[String] = ["相识", "熟悉", "好感", "暧昧", "倾心"]
const GIFT_TIER_DELTAS: Dictionary = {
	"favorite": 10.0,
	"like": 7.0,
	"neutral": 2.0,
	"dislike": -3.0,
	"hate": -6.0,
}
const ACTION_GAIN_CAPS: Dictionary = {
	"hold_hands": 1,
	"hug": 2,
	"pat_head": 2,
	"sit_back": 2,
}

var id: String = ""
var npc_name: String = ""
var age: int = 15
var met_age: int = 15
var joined_age: int = -1
var appearance: Dictionary = {}
var stats: Dictionary = {} # 严格5维：knowledge, physique, commerce, will, charm
var dominant_stat: String = "knowledge"
var secondary_stat: String = "will"
var weakness_stat: String = "commerce"
var base_ability: float = 50.0
var morality: int = 50 # V1.4.22 隐藏道德倾向 (0..100)，用于双人危急关头施救判定
var gift_prefs: Dictionary = {} # cat -> "favorite"|"like"|"neutral"|"dislike"|"hate"

var match_score: float = 50.0 # M (0..100)，隐藏
var affection: float = 15.0 # A (0..h_base)，隐藏，保存小数
var h_base: float = 80.0 # 个人隐藏好感上限 H (基础 60..100，已累计下调 20)
var revealed_clues: Array[String] = []
var revealed_clue_ids: Array[String] = []
var revealed_keys: Array[String] = []
var used_chat_ids: Array[String] = []
var known_prefs: Array[String] = []

var gift_history: Array[Dictionary] = [] # [{age, cat}]
var action_history: Array[Dictionary] = [] # [{age, action}]
var action_gain_counts: Dictionary = {} # { action_id: positive_gain_count }
var is_holding_hands: bool = false
var active_request: Dictionary = {} # {item_id, asked_age, expire_age}
var next_request_age: int = -1
var years_without_interaction: int = 0
var years_without_chat: int = 0
var extended_years: int = 0 # 挽留成功延长的同行年数（最多 5 年）
var retention_used: bool = false # 每个 NPC 最多一次挽留机会
var low_affection_warned: bool = false
var last_restocked_station_age: int = -1

# V1.4.22 NPC 自主行为与纯提示状态
var equipped_slots: Dictionary = {} # { slot_name: {item_id, durability, max_durability, is_gift} }
var assisted_player_item: Dictionary = {} # NPC_ASSIST_FULL 暂存的玩家原物（最多1件）
var interest_cue_shown: bool = false
var anniversary_cues_shown: Array[int] = []
var last_negative_event: Dictionary = {} # { age: int, reason: String, txn_id: String, explained: bool }

# V1.4.22 80 条性格/天赋标签（每人 10 组各 1 条，渐进揭露，永久保存）
var trait_config_version: String = "1.2"
var traits: Array[String] = []
var revealed_traits: Array[String] = []
var revealed_trait_stages: Array[int] = []
var join_traits_applied: bool = false
var chat_topic_history: Array[Dictionary] = [] # [{age: int, topic: String}]

# V1.4.6 档案统计与初遇文案字段
var meet_scene: String = "campfire"
var meet_scene_desc: String = ""
var meet_greeting: String = ""
var meet_trait_clue: String = ""
var chat_count: int = 0
var gift_count: int = 0
var liked_gift_count: int = 0
var intimacy_count: int = 0
var req_fulfill_count: int = 0
var share_count: int = 0

var bag: PhysicalBagContainer = PhysicalBagContainer.new()
var initial_hints: Array[String] = []


static func _get_all_shareable_item_ids() -> Array[String]:
	## 用户指定：NPC 共享补给池覆盖全部活跃非容器道具（不含背包/仓库壳体）
	var out: Array[String] = []
	var all_items: Dictionary = ItemsCatalog.get_all_items()
	for iid_v in all_items.keys():
		var iid: String = String(iid_v)
		var spec: Dictionary = all_items[iid] as Dictionary
		var slot: String = String(spec.get("slot", ""))
		if slot == "bag" or slot == "warehouse" or iid.begins_with("WH_"):
			continue
		if bool(spec.get("deprecated", false)):
			continue
		out.append(iid)
	out.sort()
	return out


static func generate(p_id: String, player_age: int, player_stats: Dictionary, bias_stat: String, rules: GameRulesConfig, rng: RandomNumberGenerator, player_gender: int = -1, excluded_names: Array[String] = [], meet_scene_key: String = "campfire") -> NpcModel:
	var npc: NpcModel = NpcModel.new()
	npc.id = p_id
	npc.meet_scene = meet_scene_key if meet_scene_key != "" else "campfire"
	# 旅伴固定为玩家异性（player_gender: 0=男 -> 1=女；1=女 -> 0=男；-1时随机）
	var npc_gender: int = (1 - player_gender) if player_gender in [0, 1] else rng.randi_range(0, 1)
	npc.appearance = ContentLibrary.roll_appearance(rng, npc_gender)
	npc.npc_name = ContentLibrary.roll_npc_name(rng, npc_gender, excluded_names)
	var stage_range: Vector2i = rules.get_stage_age_range(player_age)
	npc.age = rng.randi_range(stage_range.x, stage_range.y)
	npc.met_age = player_age
	# V1.4.22 隐藏道德 D_n = round(50 * (u1 + u2))，0..100，均值约 50
	npc.morality = clampi(int(round(50.0 * (rng.randf() + rng.randf()))), 0, 100)
	# 隐藏好感上限 H_base ∈ [60, 100]（累计下调 20，后续由生成类标签 CAP_DELTA 修正）
	npc.h_base = float(rng.randi_range(60, 100))

	# 1. 决定主优势（篝火五维各20%；城镇地点65%对应维，其余各8.75%）
	var dom: String = bias_stat
	if dom == "" or not ContentLibrary.NPC_STATS.has(dom):
		dom = ContentLibrary.NPC_STATS[rng.randi_range(0, ContentLibrary.NPC_STATS.size() - 1)]
	else:
		if rng.randf() >= 0.65:
			var others: Array[String] = []
			for s in ContentLibrary.NPC_STATS:
				if s != dom:
					others.append(s)
			dom = others[rng.randi_range(0, others.size() - 1)]
	npc.dominant_stat = dom

	# 2. V1.1 §8.2 能力基准 b 分布
	var roll: float = rng.randf()
	var b: float = 50.0
	if roll < 0.20:
		b = float(rng.randi_range(32, 44))
	elif roll < 0.75:
		b = float(rng.randi_range(45, 60))
	elif roll < 0.95:
		b = float(rng.randi_range(61, 75))
	elif roll < 0.995:
		b = float(rng.randi_range(76, 89))
	else:
		b = float(rng.randi_range(90, 100))
	npc.base_ability = b

	var f: float = minf(1.0, minf(b / 17.0, (100.0 - b) / 18.0))
	var rest_stats: Array[String] = []
	for s in ContentLibrary.NPC_STATS:
		if s != dom:
			rest_stats.append(s)
	# 洗牌其余4项对应 [9, 0, -10, -17]
	for i in range(rest_stats.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: String = rest_stats[i]
		rest_stats[i] = rest_stats[j]
		rest_stats[j] = tmp

	npc.stats[dom] = clampi(int(round(b + f * 18.0)), 0, 100)
	var rest_offsets: Array[float] = [9.0, 0.0, -10.0, -17.0]
	for i in range(4):
		npc.stats[rest_stats[i]] = clampi(int(round(b + f * rest_offsets[i])), 0, 100)
	npc.secondary_stat = rest_stats[0]
	npc.weakness_stat = rest_stats[3]

	# 3. V1.2 五类唯一礼物喜好（每档恰1类，主优势60%偏向；原喜好不因能力转移再抽）
	npc._roll_gift_preferences(rng)

	# 3.5 V1.4.22 固定抽取 10 组各 1 条不重复性格标签，并执行 GEN 结算（五维守恒转移 + CAP_DELTA）
	npc.trait_config_version = "1.2"
	npc.traits = TraitEffectEngine.roll_traits_for_npc(rng)
	TraitEffectEngine.apply_generation_traits(npc)

	# 4. 计算 M 与初始 A_0（按修饰后五维重算 M；INIT_DELTA 仅在正式入队时叠加）
	npc.recalculate_match(player_stats)
	var init_pct: float = clampf(15.0 + 0.20 * (npc.match_score - 50.0), 10.0, 25.0)
	npc.affection = clampf(npc.h_base * init_pct / 100.0, 0.0, npc.h_base)

	# 4.5 初遇（相识层 stage=0）揭露 1 条真实未知标签
	npc.reveal_one_unrevealed_trait_for_stage(0, rng)

	# 5. 初始化 E09 小包与 1~2 件自有可分享物资（全活跃道具池，受 E09 物理容量限制）
	npc.bag.reset_as_bag("E09")
	var starter_pool: Array[String] = _get_all_shareable_item_ids()
	if starter_pool.is_empty():
		starter_pool = ["W01", "W02", "W03", "M01", "M03", "P01"]
	var init_cnt: int = rng.randi_range(1, 2)
	var added: int = 0
	var attempts: int = 0
	while added < init_cnt and attempts < 12:
		attempts += 1
		var pick: String = starter_pool[rng.randi_range(0, starter_pool.size() - 1)]
		var res: Dictionary = npc.bag.try_add_item(pick, -1, false, true)
		if bool(res.get("ok", false)):
			added += 1

	# 6. 初遇相识层外在真实线索（Sheet 5 属性外显 + Sheet 6 场景状态与问候）
	npc._build_initial_hints(rng, npc.meet_scene)
	return npc


func _roll_gift_preferences(rng: RandomNumberGenerator) -> void:
	var fav_cat := ""
	var favored_pool: Array[String] = []
	match dominant_stat:
		"knowledge":
			favored_pool = ["craft"]
		"physique":
			favored_pool = ["equipment", "food_drink"]
		"commerce":
			favored_pool = ["material", "craft"]
		"will":
			favored_pool = ["plant", "food_drink"]
		_: # charm
			favored_pool = ["craft", "equipment"]

	if rng.randf() < 0.60:
		fav_cat = favored_pool[rng.randi_range(0, favored_pool.size() - 1)]
	else:
		var others: Array[String] = []
		for c in ItemsCatalog.GIFT_CATEGORIES:
			if not favored_pool.has(c):
				others.append(c)
		fav_cat = others[rng.randi_range(0, others.size() - 1)]

	var rem: Array[String] = []
	for c in ItemsCatalog.GIFT_CATEGORIES:
		if c != fav_cat:
			rem.append(c)
	for i in range(rem.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := rem[i]
		rem[i] = rem[j]
		rem[j] = tmp

	gift_prefs = {
		fav_cat: "favorite",
		rem[0]: "like",
		rem[1]: "neutral",
		rem[2]: "dislike",
		rem[3]: "hate",
	}


func _build_initial_hints(rng: RandomNumberGenerator = null, scene_key: String = "campfire") -> void:
	var trait_pool := ContentLibrary.get_meet_trait_hints(dominant_stat)
	var scene_pool := ContentLibrary.get_meet_scene_hints(scene_key)
	var dom_hint := ""
	if not trait_pool.is_empty():
		var t_idx := rng.randi_range(0, trait_pool.size() - 1) if rng != null else 0
		var t_item: Dictionary = trait_pool[t_idx] as Dictionary
		dom_hint = String(t_item.get("text", ""))
		meet_trait_clue = String(t_item.get("clue", ""))
	if dom_hint == "":
		match dominant_stat:
			"knowledge":
				dom_hint = "总在留意路边的旧路牌和地名，说话条理清晰。"
			"physique":
				dom_hint = "步履轻快沉稳，背着行囊爬坡也气息平稳。"
			"commerce":
				dom_hint = "很擅长打量手头物件的成色与沿途补给价值。"
			"will":
				dom_hint = "神情沉静，遇上逆风或长路也很少露出焦躁。"
			_:
				dom_hint = "待人温和自然，几句话就能把生疏的气氛聊暖。"

	meet_scene_desc = ""
	meet_greeting = ""
	if not scene_pool.is_empty():
		var s_idx := rng.randi_range(0, scene_pool.size() - 1) if rng != null else 0
		var s_item: Dictionary = scene_pool[s_idx] as Dictionary
		meet_scene_desc = String(s_item.get("scene_desc", ""))
		meet_greeting = String(s_item.get("greeting", ""))

	var age_stage := _stage_name_for_age(age)
	initial_hints.clear()
	if meet_scene_desc != "":
		initial_hints.append("%s（正值%s）" % [meet_scene_desc, age_stage])
	else:
		initial_hints.append("看起来正值%s，行囊收拾得利落。" % age_stage)
	initial_hints.append(dom_hint)
	if meet_greeting != "":
		initial_hints.append(meet_greeting)


static func _stage_name_for_age(a: int) -> String:
	if a < 20:
		return "少年"
	if a < 30:
		return "青年"
	if a < 50:
		return "中年"
	return "老年"


func get_ability_average() -> float:
	## S = sum(N_i) / 5（仅5维，不含道德）
	var total := 0.0
	for k in ContentLibrary.NPC_STATS:
		total += float(stats.get(k, 50))
	return total / 5.0


func recalculate_match(player_stats: Dictionary) -> void:
	## w_i = (N_i + 10)^2 / sum((N_j + 10)^2); M = sum(w_i * P_i)
	var sum_w := 0.0
	var weights: Dictionary = {}
	for k in ContentLibrary.NPC_STATS:
		var ni: float = float(stats.get(k, 50))
		var w: float = (ni + 10.0) * (ni + 10.0)
		weights[k] = w
		sum_w += w
	var m := 0.0
	for k in ContentLibrary.NPC_STATS:
		var pi: float = float(player_stats.get(k, 33))
		m += (float(weights[k]) / maxf(1.0, sum_w)) * pi
	match_score = clampf(m, 0.0, 100.0)


func get_growth_multiplier(player_charm: float) -> float:
	## G = clamp((0.75 + 0.005*M) * (0.85 + 0.003*P_charm), 0.75, 1.35)
	return clampf((0.75 + 0.005 * match_score) * (0.85 + 0.003 * player_charm), 0.75, 1.35)


func get_normalized_affection() -> float:
	## V1.4.22 归一化关系值 X = 100 * A / H
	return clampf(100.0 * affection / maxf(1.0, h_base), 0.0, 100.0)


func get_relation_stage_index() -> int:
	var x: float = get_normalized_affection()
	if x < 20.0:
		return 0
	if x < 40.0:
		return 1
	if x < 60.0:
		return 2
	if x < 80.0:
		return 3
	return 4


func get_relation_stage_name() -> String:
	return RELATION_STAGE_NAMES[get_relation_stage_index()]


func get_join_probability() -> float:
	return clampf(0.83 + 0.004 * (match_score - 50.0), 0.65, 0.95)


func get_gift_tier(item_id: String) -> String:
	var d: Dictionary = ItemsCatalog.get_item(item_id)
	var cat: String = String(d.get("cat", "material"))
	return String(gift_prefs.get(cat, "neutral"))


func get_gift_base_delta(item_id: String) -> float:
	return float(GIFT_TIER_DELTAS.get(get_gift_tier(item_id), 2.0))


func get_category_by_tier(tier: String) -> String:
	for cat in gift_prefs.keys():
		if String(gift_prefs[cat]) == tier:
			return String(cat)
	return "material"


func get_final_score(_player_morality: float = 0.0, _rules: GameRulesConfig = null) -> Dictionary:
	## 结局评分：道德不参与计分；最终评分 = 基础分(好感比 clamp(A / H, 0, 1)) × 对象属性分(五维均分 S)
	var attr_score: float = get_ability_average()
	var base_ratio: float = clampf(affection / maxf(1.0, h_base), 0.0, 1.0)
	var final_score: float = snappedf(clampf(base_ratio * attr_score, 0.0, 100.0), 0.1)
	return {
		"base_score": snappedf(base_ratio, 0.01),
		"partner_attr_score": snappedf(attr_score, 0.1),
		"final_score": final_score,
	}


func get_last_available_age(rules: GameRulesConfig) -> int:
	if joined_age < 0:
		return rules.end_age - 1
	return mini(joined_age + rules.max_companion_years + mini(extended_years, rules.max_retention_extension_years) - 1, rules.end_age - 1)


func get_remaining_years(current_age: int, rules: GameRulesConfig) -> int:
	return maxi(0, get_last_available_age(rules) - current_age + 1)


func count_personal_shareable_items() -> int:
	var n: int = 0
	for inst in bag.instances:
		if bool(inst.get("is_personal_shareable", false)) and not bool(inst.get("is_gift", false)):
			n += 1
	return n


func get_personal_shareable_instances() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for inst in bag.instances:
		if bool(inst.get("is_personal_shareable", false)) and not bool(inst.get("is_gift", false)):
			out.append(inst)
	return out


func restock_at_station(station_age: int, rng: RandomNumberGenerator) -> bool:
	## 每新站最多补1件自身可分享物资（全活跃道具池），原生可分享上限3且须能装入 E09 物理小包
	if last_restocked_station_age == station_age:
		return false
	last_restocked_station_age = station_age
	if count_personal_shareable_items() >= 3:
		return false
	var pool: Array[String] = _get_all_shareable_item_ids()
	if pool.is_empty():
		pool = ["W01", "W02", "W03", "M01", "M03", "P01", "P02"]
	for _attempt in range(8):
		var pick: String = pool[rng.randi_range(0, pool.size() - 1)]
		var res: Dictionary = bag.try_add_item(pick, -1, false, true)
		if bool(res.get("ok", false)):
			return true
	return false


func try_unlock_stage_clue() -> String:
	## 随好感阶段逐步揭露真实倾向与喜好，绝不公开精确五维或A值
	var st := get_relation_stage_index()
	if st >= 1 and not revealed_clue_ids.has("clue_s1_dom"):
		revealed_clue_ids.append("clue_s1_dom")
		var c1 := "谈起沿途见闻，%s坦言自己最拿手的是%s，对%s则不太擅长。" % [
			npc_name, ContentLibrary.get_stat_label(dominant_stat), ContentLibrary.get_stat_label(weakness_stat)
		]
		revealed_clues.append(c1)
		return c1
	if st >= 2 and not revealed_clue_ids.has("clue_s2_fav"):
		revealed_clue_ids.append("clue_s2_fav")
		var fav_cn := String(ItemsCatalog.GIFT_CATEGORY_NAMES.get(get_category_by_tier("favorite"), "工艺品"))
		var like_cn := String(ItemsCatalog.GIFT_CATEGORY_NAMES.get(get_category_by_tier("like"), "植物"))
		var c2 := "%s笑着提到，路上最合心意的物件通常是「%s」，偶尔也很喜欢「%s」。" % [npc_name, fav_cn, like_cn]
		revealed_clues.append(c2)
		return c2
	if st >= 3 and not revealed_clue_ids.has("clue_s3_hate"):
		revealed_clue_ids.append("clue_s3_hate")
		var hate_cn := String(ItemsCatalog.GIFT_CATEGORY_NAMES.get(get_category_by_tier("hate"), "材料"))
		var c3 := "%s认真地告诉你，自己不太喜欢「%s」这类物件，更看重彼此商量着前行。" % [npc_name, hate_cn]
		revealed_clues.append(c3)
		return c3
	if st >= 4 and not revealed_clue_ids.has("clue_s4_heart"):
		revealed_clue_ids.append("clue_s4_heart")
		var c4 := "%s轻声说，能和你看同一片麦田、走同一段长路，心里一直很珍惜。" % npc_name
		revealed_clues.append(c4)
		return c4
	return ""


func get_secondary_stat() -> String:
	if secondary_stat != "" and secondary_stat != dominant_stat and ContentLibrary.NPC_STATS.has(secondary_stat):
		return secondary_stat
	var best_k := ""
	var best_v := -999
	for k in ContentLibrary.NPC_STATS:
		if k == dominant_stat:
			continue
		var v := int(stats.get(k, 0))
		if v > best_v:
			best_v = v
			best_k = k
	return best_k if best_k != "" else "will"


func record_known_pref(entry: String) -> void:
	if entry != "" and not known_prefs.has(entry):
		known_prefs.append(entry)


func build_trait_impression() -> String:
	if meet_trait_clue != "":
		return meet_trait_clue
	return "最拿手的是%s" % ContentLibrary.get_stat_label(dominant_stat)


func build_known_pref_text() -> String:
	if known_prefs.is_empty():
		var fav_cn := String(ItemsCatalog.GIFT_CATEGORY_NAMES.get(get_category_by_tier("favorite"), "工艺品"))
		return "偏好「%s」" % fav_cn
	return "、".join(known_prefs.slice(0, 3))


func _find_info_reveal_by_id(info_id: String) -> Dictionary:
	for item in ContentLibrary.get_info_reveals():
		if item is Dictionary and String(item.get("id", "")) == info_id:
			return item
	return {}


func try_trigger_info_reveal(slot: String) -> Dictionary:
	## 严格按 Sheet 8（34条隐藏信息自然揭露表）的互斥与去重规则匹配
	if slot == "":
		return {"triggered": false}
	var stage_idx := get_relation_stage_index()
	var stat_ids := {"knowledge": 0, "physique": 1, "commerce": 2, "will": 3, "charm": 4}
	var cat_love_ids := {"food_drink": "INFO_19", "plant": "INFO_20", "material": "INFO_21", "craft": "INFO_22", "equipment": "INFO_23"}
	var cat_dis_ids := {"food_drink": "INFO_24", "plant": "INFO_25", "material": "INFO_26", "craft": "INFO_27", "equipment": "INFO_28"}
	var target_id := ""

	match slot:
		"[SLOT_STRENGTH]":
			var idx := int(stat_ids.get(dominant_stat, 0))
			target_id = "INFO_%02d" % (1 + idx)
		"[SLOT_SECONDARY]":
			var idx := int(stat_ids.get(get_secondary_stat(), 0))
			target_id = "INFO_%02d" % (6 + idx)
		"[SLOT_WEAKNESS]":
			var idx := int(stat_ids.get(weakness_stat, 0))
			target_id = "INFO_%02d" % (11 + idx)
		"[SLOT_ABILITY_TIER]":
			if base_ability <= 44.0:
				target_id = "INFO_16"
			elif base_ability <= 60.0:
				target_id = "INFO_17"
			else:
				target_id = "INFO_18"
		"[SLOT_ITEM_LOVE]":
			var fav_cat := get_category_by_tier("favorite")
			var fav_id := String(cat_love_ids.get(fav_cat, "INFO_19"))
			var fav_rec := _find_info_reveal_by_id(fav_id)
			if not fav_rec.is_empty() and not revealed_keys.has(String(fav_rec.get("dedup_key", ""))):
				target_id = fav_id
			else:
				var like_cat := get_category_by_tier("like")
				target_id = String(cat_love_ids.get(like_cat, ""))
		"[SLOT_ITEM_DISLIKE]":
			var hate_cat := get_category_by_tier("hate")
			var hate_id := String(cat_dis_ids.get(hate_cat, "INFO_24"))
			var hate_rec := _find_info_reveal_by_id(hate_id)
			if not hate_rec.is_empty() and not revealed_keys.has(String(hate_rec.get("dedup_key", ""))):
				target_id = hate_id
			else:
				var dis_cat := get_category_by_tier("dislike")
				target_id = String(cat_dis_ids.get(dis_cat, ""))
		"[SLOT_MATCH_M]":
			if match_score >= 68.0:
				target_id = "INFO_29"
			elif match_score >= 48.0:
				target_id = "INFO_30"
			else:
				target_id = "INFO_31"
		"[SLOT_CONFESSION]":
			if stage_idx >= 4 and match_score >= 60.0:
				target_id = "INFO_32"
			elif (stage_idx == 3 and match_score >= 50.0) or (stage_idx >= 4 and match_score < 60.0):
				target_id = "INFO_33"
			else:
				target_id = "INFO_34"
		_:
			return {"triggered": false}

	if target_id == "":
		return {"triggered": false}
	var rec := _find_info_reveal_by_id(target_id)
	if rec.is_empty():
		return {"triggered": false}
	var min_st := int(rec.get("min_stage", 0))
	if stage_idx < min_st:
		return {"triggered": false}
	var dkey := String(rec.get("dedup_key", target_id))
	if revealed_keys.has(dkey):
		return {"triggered": false}

	revealed_keys.append(dkey)
	var line := String(rec.get("line", ""))
	# 禁止把设计表内部注释 hint_summary（如“暗示NPC为...”）写入玩家可见线索或日志
	return {
		"triggered": true,
		"id": target_id,
		"dedup_key": dkey,
		"line": line,
		"hint_summary": "",
	}


func get_action_gain_count(action_id: String) -> int:
	return maxi(0, int(action_gain_counts.get(action_id, 0)))


func get_action_gain_cap(action_id: String) -> int:
	return int(ACTION_GAIN_CAPS.get(action_id, 2))


func is_action_gain_capped(action_id: String) -> bool:
	if not ACTION_GAIN_CAPS.has(action_id):
		return false
	return get_action_gain_count(action_id) >= get_action_gain_cap(action_id)


func reveal_trait(trait_id: String) -> bool:
	if trait_id == "" or not traits.has(trait_id):
		return false
	if revealed_traits.has(trait_id):
		return false
	revealed_traits.append(trait_id)
	return true


func reveal_one_unrevealed_trait_for_stage(stage_idx: int, rng: RandomNumberGenerator = null) -> Dictionary:
	## 初遇(0)及首次进入新关系阶段(1/2/3/4)各揭露 1 条未知标签，永久保存不重复
	if revealed_trait_stages.has(stage_idx):
		return {}
	revealed_trait_stages.append(stage_idx)
	var unrevealed: Array[String] = []
	for tid in traits:
		if not revealed_traits.has(tid):
			unrevealed.append(tid)
	if unrevealed.is_empty():
		return {}
	var pick_idx: int = rng.randi_range(0, unrevealed.size() - 1) if rng != null else 0
	var chosen: String = unrevealed[pick_idx]
	revealed_traits.append(chosen)
	var tr: Dictionary = TraitEffectEngine.get_trait(chosen)
	return {
		"id": chosen,
		"name": String(tr.get("name", chosen)),
		"desc": String(tr.get("desc", "")),
	}


func get_revealed_trait_entries() -> Array[Dictionary]:
	## 返回已揭露的性格标签（仅名称与自然特征说明，绝不暴露数值）
	var out: Array[Dictionary] = []
	for tid in revealed_traits:
		var tr: Dictionary = TraitEffectEngine.get_trait(tid)
		if not tr.is_empty():
			out.append({
				"id": tid,
				"name": String(tr.get("name", tid)),
				"desc": String(tr.get("desc", "")),
			})
	return out


func apply_join_init_traits() -> void:
	## 正式入队时执行一次 JOIN INIT_DELTA（如一见钟情 +10 / 初见拘谨 -6）
	if join_traits_applied:
		return
	join_traits_applied = true
	var init_delta: float = TraitEffectEngine.get_join_init_delta(self)
	if absf(init_delta) > 0.0001:
		affection = clampf(affection + init_delta, 0.0, maxf(1.0, h_base))


func get_recent_topic_count(topic_cn: String, current_age: int) -> int:
	if topic_cn == "":
		return 0
	var cnt: int = 0
	for rec in chat_topic_history:
		if String(rec.get("topic", "")) == topic_cn and current_age - int(rec.get("age", -99)) <= 4:
			cnt += 1
	return cnt


func record_chat_topic(topic_cn: String, current_age: int) -> void:
	if topic_cn == "":
		return
	chat_topic_history.append({"age": current_age, "topic": topic_cn})
	if chat_topic_history.size() > 32:
		chat_topic_history = chat_topic_history.slice(chat_topic_history.size() - 32)


func to_dict() -> Dictionary:
	return {
		"id": id,
		"npc_name": npc_name,
		"age": age,
		"met_age": met_age,
		"joined_age": joined_age,
		"appearance": appearance.duplicate(true),
		"stats": stats.duplicate(true),
		"dominant_stat": dominant_stat,
		"secondary_stat": secondary_stat,
		"weakness_stat": weakness_stat,
		"base_ability": base_ability,
		"gift_prefs": gift_prefs.duplicate(true),
		"match_score": match_score,
		"affection": affection,
		"revealed_clues": revealed_clues.duplicate(),
		"revealed_clue_ids": revealed_clue_ids.duplicate(),
		"revealed_keys": revealed_keys.duplicate(),
		"used_chat_ids": used_chat_ids.duplicate(),
		"known_prefs": known_prefs.duplicate(),
		"gift_history": gift_history.duplicate(true),
		"action_history": action_history.duplicate(true),
		"action_gain_counts": action_gain_counts.duplicate(true),
		"is_holding_hands": is_holding_hands,
		"active_request": active_request.duplicate(true),
		"morality": morality,
		"next_request_age": next_request_age,
		"years_without_interaction": years_without_interaction,
		"years_without_chat": years_without_chat,
		"extended_years": extended_years,
		"h_base": h_base,
		"retention_used": retention_used,
		"equipped_slots": equipped_slots.duplicate(true),
		"assisted_player_item": assisted_player_item.duplicate(true),
		"last_negative_event": last_negative_event.duplicate(true),
		"interest_cue_shown": interest_cue_shown,
		"anniversary_cues_shown": anniversary_cues_shown.duplicate(),
		"trait_config_version": trait_config_version,
		"traits": traits.duplicate(),
		"revealed_traits": revealed_traits.duplicate(),
		"revealed_trait_stages": revealed_trait_stages.duplicate(),
		"join_traits_applied": join_traits_applied,
		"chat_topic_history": chat_topic_history.duplicate(true),
		"low_affection_warned": low_affection_warned,
		"last_restocked_station_age": last_restocked_station_age,
		"meet_scene": meet_scene,
		"meet_scene_desc": meet_scene_desc,
		"meet_greeting": meet_greeting,
		"meet_trait_clue": meet_trait_clue,
		"chat_count": chat_count,
		"gift_count": gift_count,
		"liked_gift_count": liked_gift_count,
		"intimacy_count": intimacy_count,
		"req_fulfill_count": req_fulfill_count,
		"share_count": share_count,
		"bag": bag.to_dict(),
		"initial_hints": initial_hints.duplicate(),
	}


static func from_dict(d: Dictionary) -> NpcModel:
	var npc: NpcModel = NpcModel.new()
	npc.id = String(d.get("id", ""))
	npc.npc_name = String(d.get("npc_name", "旅人"))
	npc.age = int(d.get("age", 18))
	npc.met_age = int(d.get("met_age", 18))
	npc.joined_age = int(d.get("joined_age", -1))
	npc.appearance = (d.get("appearance", {}) as Dictionary).duplicate(true)
	npc.stats = (d.get("stats", {}) as Dictionary).duplicate(true)
	# 确保旧存档不把 morality 混进 NPC 5维
	npc.stats.erase("morality")
	for k in ContentLibrary.NPC_STATS:
		if not npc.stats.has(k):
			npc.stats[k] = 50
	npc.dominant_stat = String(d.get("dominant_stat", "knowledge"))
	npc.weakness_stat = String(d.get("weakness_stat", "commerce"))
	npc.secondary_stat = String(d.get("secondary_stat", ""))
	if npc.secondary_stat == "":
		npc.secondary_stat = npc.get_secondary_stat()
	npc.base_ability = float(d.get("base_ability", npc.get_ability_average()))
	npc.gift_prefs = (d.get("gift_prefs", {}) as Dictionary).duplicate(true)
	if npc.gift_prefs.size() != 5:
		npc.gift_prefs = {"craft": "favorite", "food_drink": "like", "plant": "neutral", "material": "dislike", "equipment": "hate"}
	npc.match_score = float(d.get("match_score", 50.0))
	npc.h_base = maxf(10.0, float(d.get("h_base", 80.0)))
	npc.affection = clampf(float(d.get("affection", 15.0)), 0.0, npc.h_base)
	npc.revealed_clues.clear()
	for c in d.get("revealed_clues", []):
		npc.revealed_clues.append(String(c))
	npc.revealed_clue_ids.clear()
	for cid in d.get("revealed_clue_ids", []):
		npc.revealed_clue_ids.append(String(cid))
	npc.revealed_keys.clear()
	for rk in d.get("revealed_keys", []):
		npc.revealed_keys.append(String(rk))
	npc.used_chat_ids.clear()
	for ucid in d.get("used_chat_ids", []):
		npc.used_chat_ids.append(String(ucid))
	npc.known_prefs.clear()
	for kp in d.get("known_prefs", []):
		npc.known_prefs.append(String(kp))
	npc.gift_history.clear()
	for g in d.get("gift_history", []):
		if g is Dictionary:
			npc.gift_history.append(g.duplicate(true))
	npc.action_history.clear()
	for a in d.get("action_history", []):
		if a is Dictionary:
			npc.action_history.append(a.duplicate(true))
	npc.action_gain_counts.clear()
	var raw_agc: Variant = d.get("action_gain_counts", {})
	if raw_agc is Dictionary:
		for k in (raw_agc as Dictionary).keys():
			npc.action_gain_counts[String(k)] = maxi(0, int((raw_agc as Dictionary)[k]))
	npc.is_holding_hands = bool(d.get("is_holding_hands", false))
	npc.active_request = (d.get("active_request", {}) as Dictionary).duplicate(true)
	npc.morality = clampi(int(d.get("morality", 50)), 0, 100)
	npc.next_request_age = int(d.get("next_request_age", -1))
	npc.years_without_interaction = int(d.get("years_without_interaction", 0))
	npc.years_without_chat = int(d.get("years_without_chat", 0))
	npc.extended_years = clampi(int(d.get("extended_years", 0)), 0, 5)
	npc.retention_used = bool(d.get("retention_used", npc.extended_years > 0))
	npc.equipped_slots = (d.get("equipped_slots", {}) as Dictionary).duplicate(true)
	npc.assisted_player_item = (d.get("assisted_player_item", {}) as Dictionary).duplicate(true)
	npc.last_negative_event = (d.get("last_negative_event", {}) as Dictionary).duplicate(true)
	npc.interest_cue_shown = bool(d.get("interest_cue_shown", false))
	npc.anniversary_cues_shown.clear()
	for am in d.get("anniversary_cues_shown", []):
		npc.anniversary_cues_shown.append(int(am))
	npc.trait_config_version = String(d.get("trait_config_version", "1.2"))
	npc.traits.clear()
	for tid in (d.get("traits", []) as Array):
		npc.traits.append(String(tid))
	npc.revealed_traits.clear()
	for rtid in (d.get("revealed_traits", []) as Array):
		npc.revealed_traits.append(String(rtid))
	npc.revealed_trait_stages.clear()
	for rst in (d.get("revealed_trait_stages", []) as Array):
		npc.revealed_trait_stages.append(int(rst))
	npc.join_traits_applied = bool(d.get("join_traits_applied", npc.joined_age >= 0))
	npc.chat_topic_history.clear()
	for cth in (d.get("chat_topic_history", []) as Array):
		if cth is Dictionary:
			npc.chat_topic_history.append((cth as Dictionary).duplicate(true))
	npc.low_affection_warned = bool(d.get("low_affection_warned", false))
	npc.last_restocked_station_age = int(d.get("last_restocked_station_age", -1))
	npc.meet_scene = String(d.get("meet_scene", "campfire"))
	npc.meet_scene_desc = String(d.get("meet_scene_desc", ""))
	npc.meet_greeting = String(d.get("meet_greeting", ""))
	npc.meet_trait_clue = String(d.get("meet_trait_clue", ""))
	npc.chat_count = int(d.get("chat_count", 0))
	npc.gift_count = int(d.get("gift_count", 0))
	npc.liked_gift_count = int(d.get("liked_gift_count", 0))
	npc.intimacy_count = int(d.get("intimacy_count", 0))
	npc.req_fulfill_count = int(d.get("req_fulfill_count", 0))
	npc.share_count = int(d.get("share_count", 0))
	npc.bag.from_dict(d.get("bag", {}))
	npc.initial_hints.clear()
	for h in d.get("initial_hints", []):
		npc.initial_hints.append(String(h))
	if npc.traits.is_empty():
		var legacy_rng := RandomNumberGenerator.new()
		legacy_rng.seed = maxi(1, abs(npc.id.hash()))
		npc.traits = TraitEffectEngine.roll_traits_for_npc(legacy_rng)
		var cur_stage: int = npc.get_relation_stage_index()
		for st_i in range(cur_stage + 1):
			npc.reveal_one_unrevealed_trait_for_stage(st_i, legacy_rng)
	return npc
