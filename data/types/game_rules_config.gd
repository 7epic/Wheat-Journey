class_name GameRulesConfig
extends Resource
## V1.4.4 单一真相源全局规则配置

const WALK_SPEED_TIERS: Array[Dictionary] = [
	{"id": 0, "label": "慢走", "speed_mult": 0.75, "stamina_mult": 0.85},
	{"id": 1, "label": "正常", "speed_mult": 1.00, "stamina_mult": 1.00},
	{"id": 2, "label": "快走", "speed_mult": 1.40, "stamina_mult": 1.30},
	{"id": 3, "label": "驻足", "speed_mult": 0.00, "stamina_mult": 0.00},
]

@export var rules_version: String = "1.4.22"
@export var start_age: int = 10
@export var end_age: int = 80
@export var seconds_per_year: float = 20.0
@export var season_years: int = 2

@export var birth_stat_total: int = 200
@export var birth_stat_min: int = 20
@export var birth_stat_max: int = 46
@export var childhood_rounds: int = 5
@export var childhood_choices_per_round: int = 3

@export var campfire_start_age: int = 14
@export var campfire_interval: int = 4
@export var campfire_encounter_prob: float = 0.75
@export var campfire_miss_pity: int = 2
@export var candidate_max_age_exclusive: int = 71
@export var town_ages: PackedInt32Array = PackedInt32Array([20, 30, 40, 50, 60, 70])

@export var max_companion_years: int = 20
@export var max_retention_extension_years: int = 5
@export var npc_chat_idle_years: int = 3
@export var start_gold: int = 6
@export var town_rest_cost: int = 10
@export var town_hangout_cost: int = 8

## V1.4.22 生存基础消耗（每完整行路年；饮水/饱腹/体力统一乘以 water_food_energy_scale = 0.8，精神维持 1.0）
@export var base_thirst_drain: float = 17.0
@export var base_hunger_drain: float = 16.0
@export var base_stamina_drain: float = 18.0
@export var base_spirit_drain: float = 7.0
@export var water_food_energy_scale: float = 0.80
@export var mind_scale: float = 1.00
@export var summer_thirst_extra: float = 2.0
@export var winter_stamina_extra: float = 2.0
@export var shoe_pants_reduction_cap: float = 0.30

@export var campfire_stamina_missing_ratio: float = 0.80
@export var campfire_spirit_missing_ratio: float = 0.50
@export var town_rest_spirit_missing_ratio: float = 0.50

## V1.4.22 死亡救援参数（p = 0.10 + 0.005 * D_used，10%–60%，每局 1 次，恢复各状态缺失上限 20%）
@export var rescue_base_prob: float = 0.10
@export var rescue_morality_slope: float = 0.005
@export var rescue_recovery_ratio: float = 0.20

## V1.4.22 路边拾取、制作消耗与纯提示上限
@export var pickup_energy_cost: float = 1.0
@export var craft_hunger_cost: float = 2.0
@export var craft_stamina_cost: float = 1.0
@export var pure_cue_max_per_year: int = 1

## V1.2 对话难度（简单/普通/困难）
@export var chat_difficulties: PackedFloat32Array = PackedFloat32Array([40.0, 48.0, 58.0])

## V1.4.22 独立路途特殊事件参数（4-7年均匀抽取，2年路程有效窗口）
@export var event_interval_min: int = 4
@export var event_interval_max: int = 7
@export var event_window_years: float = 2.0
@export var event_general_prob: float = 0.50
@export var event_prob_min: float = 0.10
@export var event_prob_max: float = 0.90
@export var event_stat_slope: float = 0.004
@export var event_stat_base: float = 40.0
@export var event_morality_amp: float = 0.15
@export var event_affection_clamp: float = 4.0

## V1.1/V1.2 结局与道德系数
@export var morality_score_base: float = 0.90
@export var morality_score_slope: float = 0.002
@export var confession_reject_stay_penalty: float = -12.0
@export var decline_other_affection_bonus: float = 3.0


func get_season_index(age: int) -> int:
	## 10-11春(0), 12-13夏(1), 14-15秋(2), 16-17冬(3), 循环
	var offset: int = maxi(0, age - start_age)
	return int(floor(float(offset) / float(maxi(1, season_years)))) % 4


func get_season_name(age: int) -> String:
	var names: PackedStringArray = PackedStringArray(["春", "夏", "秋", "冬"])
	return names[get_season_index(age)]


func is_town_age(age: int) -> bool:
	for t in town_ages:
		if t == age:
			return true
	return false


func is_campfire_age(age: int) -> bool:
	if age < campfire_start_age or age >= end_age:
		return false
	if is_town_age(age):
		return false
	return (age - campfire_start_age) % campfire_interval == 0


func get_stage_key(age: int) -> String:
	if age < 20:
		return "youth"
	if age < 30:
		return "young_adult"
	if age < 50:
		return "middle"
	return "elder"


func get_stage_name(age: int) -> String:
	match get_stage_key(age):
		"youth":
			return "少年"
		"young_adult":
			return "青年"
		"middle":
			return "中年"
		_:
			return "老年"


func get_stage_age_range(age: int) -> Vector2i:
	match get_stage_key(age):
		"youth":
			return Vector2i(10, 19)
		"young_adult":
			return Vector2i(20, 29)
		"middle":
			return Vector2i(30, 49)
		_:
			return Vector2i(50, 79)
