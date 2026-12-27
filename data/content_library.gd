class_name ContentLibrary
extends RefCounted
## V1.2 玩家6维/NPC5维、40条童年选项、80个路途特殊事件、5处城镇闲逛与聊天话题单一真相源

const CHILDHOOD_JSON_PATH := "res://data/childhood_v12.json"
const EVENTS_FILES: Array[String] = [
	"res://data/events_v12_general_a.json",
	"res://data/events_v12_general_b.json",
	"res://data/events_v12_solo.json",
	"res://data/events_v12_companion.json",
]

const PLAYER_STATS: Array[String] = ["knowledge", "physique", "commerce", "will", "charm", "morality"]
const NPC_STATS: Array[String] = ["knowledge", "physique", "commerce", "will", "charm"]

const STAT_LABELS: Dictionary = {
	"knowledge": "学识",
	"physique": "体质",
	"commerce": "经商",
	"will": "意志",
	"charm": "魅力",
	"morality": "道德",
}

const VICTORY_EPILOGUE_PARAS: Array[String] = [
	"恭喜你，通关了。",
	"游戏中的评分系统衡量着你的感情，你和旅伴都有各项属性，一切似乎都可以被量化，甚至包括爱。",
	"可退出游戏，回到日常生活，当我们望向一个人时，也总会想到对方的财富、相貌、身材，乃至性格与内在。我们有意无意地量化、比较，试图寻找属于自己的最优解。我们总在斤斤计较着什么，计较着工作与房贷，又幻想着诗与远方，又渴望着遇上人生最好的麦穗。",
	"我无法断言，这样的审视是否玷污了神圣而抽象的爱情。毕竟生活中还有柴米油盐，正如游戏里的生存压力，有时也会压得我们喘不过气。爱情，也并非人生的全部。",
	"但我可以肯定的是，麦穗理论或许能够推算出最优解，却永远无法告诉你，哪一支麦穗最爱你，又有哪一支是你最爱的。",
	"那个最高的得分，代表的就是你最爱的人生旅伴吗？条件最好的那个人，就是你最珍视的那支麦穗吗？\n或许再试玩几次，你就能刷新纪录，或者遇上更好的人。",
	"可惜，人生没有试玩。",
]

const TOWN_HANGOUTS: Array[Dictionary] = [
	{
		"id": "library",
		"name": "图书馆",
		"bias_stat": "knowledge",
		"event_stat": "knowledge",
		"scene_hint": "靠窗的木桌前，那人正安静地翻着一册旧地图与风土志。",
		"event_desc": "你在静谧的书架间读完一册行旅见闻，记下了不少辨路与手作诀窍。",
	},
	{
		"id": "gym",
		"name": "健身房",
		"bias_stat": "physique",
		"event_stat": "physique",
		"scene_hint": "场边木架旁，那人刚结束一轮适龄体能训练，呼吸沉稳。",
		"event_desc": "你跟着完成了几组呼吸与步幅训练，脚步更稳了。",
	},
	{
		"id": "tavern",
		"name": "酒馆（交流厅）",
		"bias_stat": "charm",
		"event_stat": "charm",
		"scene_hint": "暖茶与炉火边，那人正绘声绘色地和旅人们分享路上的趣事。",
		"event_desc": "你端着热茶听大家讲各地故事，也自然地接上了几段见闻。",
	},
	{
		"id": "market",
		"name": "商场",
		"bias_stat": "commerce",
		"event_stat": "commerce",
		"scene_hint": "货棚前，那人正熟练地比对不同摊位的成色与价差。",
		"event_desc": "你向老商旅请教了各地货品流通和换算门道，账目更清楚了。",
	},
	{
		"id": "nature",
		"name": "自然风光",
		"bias_stat": "will",
		"event_stat": "will",
		"alt_event_stat": "morality",
		"scene_hint": "山坡观景处，那人正迎着风静静眺望远方的田野与道路。",
		"event_desc": "在开阔的山风里，你想清楚了许多一路走来的取舍。",
	},
]

const CHAT_TOPICS: Array[Dictionary] = [
	{
		"id": "chat_road_sign",
		"title": "风化的旧路牌",
		"prompt": "路边一块旧木牌的字迹被雨水冲得模糊，对方停下脚步打量着它。",
		"opt_a": {"label": "结合沿途地名与旧文字辨认方向", "stat": "knowledge"},
		"opt_b": {"label": "建议顺着旁边土坡登高望远看清路势", "stat": "physique"},
		"opt_c": {"label": "坦诚自己不太确定，安静听对方怎么想"},
		"diff_tier": 0,
	},
	{
		"id": "chat_supply_plan",
		"title": "下个城镇的盘算",
		"prompt": "走过一片麦田时，对方提起下一个城镇该留钱补给还是换些趁手物件。",
		"opt_a": {"label": "细算沿途价差与结余，列出稳妥方案", "stat": "commerce"},
		"opt_b": {"label": "顺着对方的话聊起各自最看重的旅途体验", "stat": "charm"},
		"opt_c": {"label": "点头倾听对方的打算，不急着下结论"},
		"diff_tier": 0,
	},
	{
		"id": "chat_long_slope",
		"title": "漫长的上坡路",
		"prompt": "眼前是一段看不到顶的缓坡，风吹得草叶沙沙作响。",
		"opt_a": {"label": "分享调整呼吸与稳步前行的节奏", "stat": "physique"},
		"opt_b": {"label": "聊起遇上枯燥长路时如何让自己沉下心来", "stat": "will"},
		"opt_c": {"label": "放慢步子并肩走着，默默陪对方过这段坡"},
		"diff_tier": 0,
	},
	{
		"id": "chat_old_story",
		"title": "旅途里的旧故事",
		"prompt": "歇脚时，对方说起曾在书页和路人口中听过的一则麦穗寓言。",
		"opt_a": {"label": "从典故与来龙去脉讲出自己的理解", "stat": "knowledge"},
		"opt_b": {"label": "用温和的语气谈起故事里人与人的牵挂", "stat": "charm"},
		"opt_c": {"label": "认真听完对方的话，轻声回应你的感受"},
		"diff_tier": 1,
	},
	{
		"id": "chat_trade_choice",
		"title": "舍得与积蓄",
		"prompt": "聊起行囊空间有限时，对方问你会把位置留给实用补给还是心仪小物。",
		"opt_a": {"label": "从长途周转与交换价值分析如何取舍", "stat": "commerce"},
		"opt_b": {"label": "谈起明确目标后不被一路杂念带偏的定力", "stat": "will"},
		"opt_c": {"label": "先听对方最舍不得丢下哪类东西"},
		"diff_tier": 1,
	},
	{
		"id": "chat_future_path",
		"title": "远方的岔路口",
		"prompt": "夕阳把道路拉得很长，对方轻声问你，走到更远以后想过怎样的日子。",
		"opt_a": {"label": "坦诚讲出自己一路坚持的念头与底线", "stat": "will"},
		"opt_b": {"label": "真诚表达和对方并肩走过这段路的感受", "stat": "charm"},
		"opt_c": {"label": "安静望着前方的麦浪，陪着对方慢慢想"},
		"diff_tier": 2,
	},
	{
		"id": "chat_craft_world",
		"title": "风物与手艺",
		"prompt": "看见路旁手艺人留下的木雕和草编，对方兴致勃勃地聊起各地风物。",
		"opt_a": {"label": "细说不同材料的来路与制作门道", "stat": "knowledge"},
		"opt_b": {"label": "聊起各地集市上最受欢迎的手作行情", "stat": "commerce"},
		"opt_c": {"label": "笑着听对方讲最喜欢哪件小手艺"},
		"diff_tier": 1,
	},
	{
		"id": "chat_rain_resolve",
		"title": "风雨里的步调",
		"prompt": "天边起了风，对方提起漫长旅途里最难熬的往往是没着落的等待。",
		"opt_a": {"label": "说起靠脚力与体力硬撑过难路的经历", "stat": "physique"},
		"opt_b": {"label": "谈起在低谷时如何守住心神、不轻易放弃", "stat": "will"},
		"opt_c": {"label": "安静陪在身旁，递上一个温和的眼神"},
		"diff_tier": 2,
	},
]

const NPC_SURNAMES: Array[String] = [
	"林", "苏", "周", "陆", "许", "沈", "顾", "陈", "温", "程",
	"宋", "叶", "白", "江", "唐", "夏", "谢", "徐", "杨", "赵",
	"黄", "吴", "郑", "王", "李", "张", "刘", "孙", "何", "高",
	"罗", "梁", "韩", "冯", "于", "董", "萧", "曹", "袁", "邓",
	"傅", "卢", "蒋", "蔡", "贾", "丁", "魏", "薛", "阎", "余",
	"潘", "杜", "戴", "钟", "汪", "田", "任", "姜", "范", "方"
]
const NPC_MALE_GIVEN_NAMES: Array[String] = [
	"远", "川", "安", "晏", "明", "清", "松", "柏", "舟", "辞",
	"衡", "朗", "谦", "修", "哲", "彦", "辰", "阳", "峰", "航",
	"知行", "明秋", "景行", "书遥", "清和", "文博", "子昂", "思远", "嘉言", "致远",
	"承泽", "彦霖", "浩然", "宇轩", "俊驰", "泽洋", "睿渊", "鸿涛", "伟祺", "荣轩",
	"星河", "云帆", "长风", "怀瑾", "沐风", "青岩", "闻舟", "言蹊", "临川", "望舒",
	"景明", "知许", "念安", "序南", "时安", "归帆", "松年", "砚青", "鹤鸣", "禾鸣"
]
const NPC_FEMALE_GIVEN_NAMES: Array[String] = [
	"禾", "宁", "棠", "溪", "岚", "晴", "月", "霜", "露", "晚",
	"音", "瑶", "琳", "萱", "若", "婉", "舒", "清", "微", "苒",
	"青岚", "素云", "知意", "温言", "书瑶", "清欢", "明月", "初夏", "秋水", "白露",
	"晚晴", "念慈", "安宁", "婉清", "诗涵", "语嫣", "欣怡", "静姝", "思琪", "雅静",
	"南风", "竹韵", "疏影", "云舒", "映雪", "知微", "若溪", "锦瑟", "星染", "听雨",
	"轻舟", "岁安", "梨落", "嘉禾", "望秋", "清晏", "初见", "月白", "扶摇", "枕书"
]

const NARRATIVE_CORE_PATH := "res://data/narrative_v146_core.json"
const NARRATIVE_TOWN_PATH := "res://data/narrative_v146_town.json"
const NARRATIVE_CHAT_FILES: Array[String] = [
	"res://data/narrative_v146_chat_a.json",
	"res://data/narrative_v146_chat_b.json",
]

static var _loaded: bool = false
static var _childhood_options: Array = []
static var _events_all: Array = []
static var _events_by_id: Dictionary = {}
static var _events_by_pool: Dictionary = {"general": [], "solo": [], "companion": []}
static var _narrative_core: Dictionary = {}
static var _chat_topics_v146: Array[Dictionary] = []
static var _town_events_by_loc: Dictionary = {}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var fc := FileAccess.open(CHILDHOOD_JSON_PATH, FileAccess.READ)
	if fc != null:
		var parsed: Variant = JSON.parse_string(fc.get_as_text())
		if parsed is Dictionary:
			_childhood_options = parsed.get("options", [])

	_events_all.clear()
	_events_by_id.clear()
	_events_by_pool = {"general": [], "solo": [], "companion": []}
	for path in EVENTS_FILES:
		var fe := FileAccess.open(path, FileAccess.READ)
		if fe == null:
			continue
		var parsed_e: Variant = JSON.parse_string(fe.get_as_text())
		if parsed_e is Dictionary:
			var arr: Array = parsed_e.get("events", [])
			for ev in arr:
				if ev is Dictionary and ev.has("id"):
					_events_all.append(ev)
					_events_by_id[String(ev["id"])] = ev
					var pool: String = String(ev.get("pool", "general"))
					if not _events_by_pool.has(pool):
						_events_by_pool[pool] = []
					(_events_by_pool[pool] as Array).append(ev)

	_narrative_core = {}
	var fn_core := FileAccess.open(NARRATIVE_CORE_PATH, FileAccess.READ)
	if fn_core != null:
		var parsed_core: Variant = JSON.parse_string(fn_core.get_as_text())
		if parsed_core is Dictionary:
			_narrative_core = parsed_core

	_chat_topics_v146.clear()
	for cpath in NARRATIVE_CHAT_FILES:
		var fch := FileAccess.open(cpath, FileAccess.READ)
		if fch == null:
			continue
		var parsed_ch: Variant = JSON.parse_string(fch.get_as_text())
		if parsed_ch is Dictionary:
			for t in parsed_ch.get("topics", []):
				if t is Dictionary and t.has("id"):
					_chat_topics_v146.append(t)

	_town_events_by_loc.clear()
	var fn_town := FileAccess.open(NARRATIVE_TOWN_PATH, FileAccess.READ)
	if fn_town != null:
		var parsed_town: Variant = JSON.parse_string(fn_town.get_as_text())
		if parsed_town is Dictionary:
			for tev in parsed_town.get("events", []):
				if tev is Dictionary and tev.has("location"):
					var loc := String(tev["location"])
					if not _town_events_by_loc.has(loc):
						_town_events_by_loc[loc] = []
					(_town_events_by_loc[loc] as Array).append(tev)


static func get_childhood_options() -> Array:
	_ensure_loaded()
	return _childhood_options


static func get_childhood_option_by_id(opt_id: String) -> Dictionary:
	_ensure_loaded()
	for o in _childhood_options:
		if String(o.get("id", "")) == opt_id or String(o.get("code", "")) == opt_id:
			return o
	return {}


static func get_all_special_events() -> Array:
	_ensure_loaded()
	return _events_all


static func get_special_event(event_id: String) -> Dictionary:
	_ensure_loaded()
	return _events_by_id.get(event_id, {})


static func get_special_events_by_pool(pool: String) -> Array:
	_ensure_loaded()
	return _events_by_pool.get(pool, [])


static func get_town_hangouts() -> Array[Dictionary]:
	return TOWN_HANGOUTS


static func get_town_hangout(hangout_id: String) -> Dictionary:
	for h in TOWN_HANGOUTS:
		if String(h["id"]) == hangout_id:
			return h
	return {}


static func get_chat_topics() -> Array[Dictionary]:
	_ensure_loaded()
	if not _chat_topics_v146.is_empty():
		return _chat_topics_v146
	return CHAT_TOPICS


static func pick_chat_topic_index(stage_idx: int, rng: RandomNumberGenerator, used_ids: Array = []) -> int:
	## 优先抽取当前好感阶段的未用话题，其次抽取 <= 当前阶段的未用话题，最后回退到所有 <= 当前阶段话题
	var topics := get_chat_topics()
	if topics.is_empty():
		return 0
	var exact_unused: Array[int] = []
	var eligible_unused: Array[int] = []
	var eligible_all: Array[int] = []
	for i in range(topics.size()):
		var t: Dictionary = topics[i]
		var t_stage := int(t.get("stage_idx", 0))
		if t_stage <= stage_idx:
			eligible_all.append(i)
			var tid := String(t.get("id", ""))
			if not used_ids.has(tid):
				eligible_unused.append(i)
				if t_stage == stage_idx:
					exact_unused.append(i)
	if not exact_unused.is_empty():
		return exact_unused[rng.randi_range(0, exact_unused.size() - 1)]
	if not eligible_unused.is_empty():
		return eligible_unused[rng.randi_range(0, eligible_unused.size() - 1)]
	if not eligible_all.is_empty():
		return eligible_all[rng.randi_range(0, eligible_all.size() - 1)]
	return rng.randi_range(0, topics.size() - 1)


static func get_intro_ending(entry_id: String) -> Dictionary:
	_ensure_loaded()
	var tbl: Dictionary = _narrative_core.get("intro_endings", {})
	return tbl.get(entry_id, {}) as Dictionary


static func get_archive_template(key: String) -> String:
	_ensure_loaded()
	var tbl: Dictionary = _narrative_core.get("archive_templates", {})
	return String(tbl.get(key, ""))


static func get_meet_trait_hints(stat_key: String) -> Array:
	_ensure_loaded()
	var tbl: Dictionary = _narrative_core.get("meet_trait_hints", {})
	return tbl.get(stat_key, []) as Array


static func get_meet_scene_hints(scene_key: String) -> Array:
	_ensure_loaded()
	var tbl: Dictionary = _narrative_core.get("meet_scene_hints", {})
	return tbl.get(scene_key, []) as Array


static func get_info_reveals() -> Array:
	_ensure_loaded()
	return _narrative_core.get("info_reveals", []) as Array


static func get_town_events(location_id: String) -> Array:
	_ensure_loaded()
	return _town_events_by_loc.get(location_id, []) as Array


static func get_town_fallbacks(location_id: String) -> Array:
	_ensure_loaded()
	var tbl: Dictionary = _narrative_core.get("town_fallbacks", {})
	return tbl.get(location_id, []) as Array


static func get_intimacy_feedback(action_id: String, stage_idx: int) -> Dictionary:
	_ensure_loaded()
	var tbl: Dictionary = _narrative_core.get("intimacy_feedback", {})
	var arr: Array = tbl.get(action_id, []) as Array
	if arr.is_empty():
		return {}
	return arr[clampi(stage_idx, 0, arr.size() - 1)] as Dictionary


static func get_gift_feedback(tier: String, stage_idx: int) -> String:
	_ensure_loaded()
	var tbl: Dictionary = _narrative_core.get("gift_feedback", {})
	var row: Dictionary = tbl.get(tier, {}) as Dictionary
	if row.is_empty():
		return ""
	var band := "low" if stage_idx <= 1 else ("mid" if stage_idx <= 3 else "high")
	return String(row.get(band, ""))


static func get_req_share_feedback(key: String, is_high: bool) -> Array:
	_ensure_loaded()
	var tbl: Dictionary = _narrative_core.get("req_share_feedback", {})
	var row: Dictionary = tbl.get(key, {}) as Dictionary
	if row.is_empty():
		return []
	return row.get("high" if is_high else "low", []) as Array


static func get_lifecycle_lines(key: String) -> Array:
	_ensure_loaded()
	var tbl: Dictionary = _narrative_core.get("companion_lifecycle", {})
	return tbl.get(key, []) as Array


static func get_stat_label(stat_key: String) -> String:
	return String(STAT_LABELS.get(stat_key, stat_key))


static func roll_npc_name(rng: RandomNumberGenerator, gender: int = -1, excluded_names: Array[String] = []) -> String:
	## 从姓氏库 + 对应性别名字库随机组合（0=男, 1=女），不含“小”字称呼
	var pool: Array[String] = NPC_MALE_GIVEN_NAMES if gender == 0 else (NPC_FEMALE_GIVEN_NAMES if gender == 1 else (NPC_MALE_GIVEN_NAMES if rng.randi_range(0, 1) == 0 else NPC_FEMALE_GIVEN_NAMES))
	for _attempt in range(16):
		var s := NPC_SURNAMES[rng.randi_range(0, NPC_SURNAMES.size() - 1)]
		var g := pool[rng.randi_range(0, pool.size() - 1)]
		var full := s + g
		if not excluded_names.has(full):
			return full
	return NPC_SURNAMES[rng.randi_range(0, NPC_SURNAMES.size() - 1)] + pool[rng.randi_range(0, pool.size() - 1)]


static func roll_appearance(rng: RandomNumberGenerator, forced_gender: int = -1) -> Dictionary:
	## 6种男女体型(0..5), 20种面部(0..19), 男女各10种头发(0..9), 20套基础衣服(0..19)
	var gender: int = forced_gender if forced_gender in [0, 1] else rng.randi_range(0, 1) # 0=男, 1=女
	var build: int = rng.randi_range(0, 2) # 0=瘦, 1=中, 2=胖
	return {
		"gender": gender,
		"body_type": gender * 3 + build,
		"face_id": rng.randi_range(0, 19),
		"hair_id": rng.randi_range(0, 9),
		"outfit_id": rng.randi_range(0, 19),
	}
