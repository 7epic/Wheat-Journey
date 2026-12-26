class_name ContentDatabase
extends Resource
## 文案、童年事件、同行人原型、互动话题与人生事件配置总表（静态配置层，单一真相源）

@export var stat_keys: PackedStringArray = PackedStringArray([
	"appearance", "kindness", "knowledge", "morality", "talent", "vitality", "humor", "practicality"
])
@export var npc_stat_keys: PackedStringArray = PackedStringArray([
	"appearance", "kindness", "knowledge", "morality", "talent", "vitality", "humor", "practicality"
])
@export var stat_labels: Dictionary = {
	"appearance": "容貌",
	"kindness": "善良",
	"knowledge": "学识",
	"morality": "道德",
	"talent": "才华",
	"vitality": "活力",
	"humor": "幽默",
	"practicality": "务实",
}
@export var season_names: PackedStringArray = PackedStringArray(["春", "夏", "秋", "冬"])

@export var childhood_options: Array = [] # Array[Dictionary] {id, title, desc, effects}
@export var npc_surnames: PackedStringArray = PackedStringArray()
@export var npc_given_names: PackedStringArray = PackedStringArray()
@export var npc_archetypes: Array = [] # Array[Dictionary] {id, title, pref_stat, gift_tag, clue_pool, coat_color, accent_color}
@export var chat_topics: Array = [] # Array[Dictionary] {id, label, desc, stat_key, base_delta, mood_bonus}
@export var action_defs: Array = [] # Array[Dictionary] {id, label, min_affection, base_delta, reaction_id, desc}
@export var stroll_venues: Array = [] # Array[Dictionary] {id, label, bias_stat, desc}
@export var life_events: Array = [] # Array[Dictionary] {id, age_min, age_max, title, body, choices}


func get_stat_label(stat_key: String) -> String:
	return str(stat_labels.get(stat_key, stat_key))


func get_chat_topic(topic_id: String) -> Dictionary:
	for t in chat_topics:
		if str(t.get("id", "")) == topic_id:
			return t
	return {}


func get_action_def(action_id: String) -> Dictionary:
	for a in action_defs:
		if str(a.get("id", "")) == action_id:
			return a
	return {}


func get_stroll_venue(venue_id: String) -> Dictionary:
	for v in stroll_venues:
		if str(v.get("id", "")) == venue_id:
			return v
	return {}
