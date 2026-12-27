class_name SurvivalSystem
extends RefCounted
## V1.2 生存消耗、上限、四季/老龄/低状态修正、装备减耗与连续归零死亡系统（彻底移除免费晕倒续命）

const STATUS_KEYS: Array[String] = ["thirst", "hunger", "stamina", "spirit"]
const STATUS_LABELS: Dictionary = {
	"thirst": "饮水",
	"hunger": "饱腹",
	"stamina": "体力",
	"spirit": "精神",
}
const LOW_WARNING_RATIO: float = 0.25
const LOW_WARNING_ABS: float = 20.0
const CRITICAL_RATIO: float = 0.10


static func evaluate_danger_state(
	survival: Dictionary,
	zero_years: Dictionary,
	player_stats: Dictionary,
	equipment: Dictionary
) -> Dictionary:
	## 单一真相源：计算四维生存低值危险度（0.0=安全，0.28~1.0=泛红预警强度）及触发属性列表
	var maxv := get_max_values(player_stats, equipment)
	var low_keys: Array[String] = []
	var worst_key := ""
	var worst_ratio := 1.0
	var max_sev := 0.0
	var is_critical := false

	for k in STATUS_KEYS:
		var cur := maxf(0.0, float(survival.get(k, 100.0)))
		var mx := maxf(1.0, float(maxv.get(k, 100.0)))
		var ratio := clampf(cur / mx, 0.0, 1.0)
		var zy := int(zero_years.get(k, 0))
		var eff_thresh := maxf(LOW_WARNING_RATIO, minf(0.35, LOW_WARNING_ABS / mx))
		var sev := 0.0
		if zy > 0 or cur <= 0.001:
			sev = 1.0
			is_critical = true
		elif ratio <= eff_thresh:
			var t := clampf((eff_thresh - ratio) / maxf(eff_thresh, 0.001), 0.0, 1.0)
			sev = lerpf(0.28, 0.90, pow(t, 0.85))
			if ratio <= CRITICAL_RATIO:
				is_critical = true
		if sev > 0.0:
			low_keys.append(k)
			if sev > max_sev or (is_equal_approx(sev, max_sev) and ratio < worst_ratio):
				max_sev = sev
				worst_ratio = ratio
				worst_key = k

	var total_sev := max_sev
	if low_keys.size() > 1 and total_sev > 0.0:
		total_sev = minf(1.0, total_sev + float(low_keys.size() - 1) * 0.08)

	return {
		"active": total_sev > 0.0,
		"severity": total_sev,
		"worst_key": worst_key,
		"worst_ratio": worst_ratio,
		"low_keys": low_keys,
		"is_critical": is_critical,
	}


static func get_hat_stamina_bonus(equipment: Dictionary) -> float:
	var hat: Dictionary = equipment.get("hat", {})
	if hat.is_empty() or int(hat.get("durability", 0)) <= 0:
		return 0.0
	var spec := ItemsCatalog.get_item(String(hat.get("item_id", "")))
	return float(spec.get("stamina_max", 0.0))


static func get_coat_spirit_bonus(equipment: Dictionary) -> float:
	var coat: Dictionary = equipment.get("coat", {})
	if coat.is_empty() or int(coat.get("durability", 0)) <= 0:
		return 0.0
	var spec := ItemsCatalog.get_item(String(coat.get("item_id", "")))
	return float(spec.get("spirit_max", 0.0))


static func get_winter_mitigation(equipment: Dictionary) -> float:
	var coat: Dictionary = equipment.get("coat", {})
	if coat.is_empty() or int(coat.get("durability", 0)) <= 0:
		return 0.0
	var spec := ItemsCatalog.get_item(String(coat.get("item_id", "")))
	return clampf(float(spec.get("winter_mit", spec.get("winter_red", 0.0))), 0.0, 1.0)


static func get_shoe_pants_reduction(equipment: Dictionary, rules: GameRulesConfig) -> float:
	var total := 0.0
	for slot in ["pants", "shoes"]:
		var eq: Dictionary = equipment.get(slot, {})
		if eq.is_empty() or int(eq.get("durability", 0)) <= 0:
			continue
		var spec := ItemsCatalog.get_item(String(eq.get("item_id", "")))
		total += float(spec.get("stamina_red", 0.0))
	return minf(total, rules.shoe_pants_reduction_cap)


static func get_max_values(player_stats: Dictionary, equipment: Dictionary) -> Dictionary:
	var physique := float(player_stats.get("physique", 33))
	var will := float(player_stats.get("will", 33))
	var hat_bonus := get_hat_stamina_bonus(equipment)
	var coat_bonus := get_coat_spirit_bonus(equipment)
	return {
		"thirst": 100.0,
		"hunger": 100.0,
		"stamina": 70.0 + 0.6 * physique + hat_bonus,
		"spirit": 70.0 + 0.6 * will + coat_bonus,
	}


static func get_death_limit_years(player_stats: Dictionary) -> int:
	## 任一状态连续归零达 1 + floor(意志 / 40) 年即死亡失败（1~3年）
	var will := float(player_stats.get("will", 0))
	return 1 + int(floor(will / 40.0))


static func get_annual_drain_rates(
	age: int,
	survival: Dictionary,
	equipment: Dictionary,
	rules: GameRulesConfig,
	stamina_speed_mult: float = 1.0,
	season_idx_override: int = -1
) -> Dictionary:
	var age_thirst := 0.0
	var age_hunger := 0.0
	var age_stamina := 0.0
	var age_spirit := 0.0
	if age >= 50:
		age_thirst = 2.0
		age_hunger = 2.0
		age_stamina = 3.0
		age_spirit = 1.0
	elif age >= 30:
		age_thirst = 1.0
		age_hunger = 1.0
		age_stamina = 1.0

	var season_idx := season_idx_override if (season_idx_override >= 0 and season_idx_override <= 3) else rules.get_season_index(age)
	var summer_thirst := rules.summer_thirst_extra if season_idx == 1 else 0.0
	var winter_stamina := 0.0
	if season_idx == 3:
		var mit := get_winter_mitigation(equipment)
		winter_stamina = rules.winter_stamina_extra * (1.0 - mit)

	var red := get_shoe_pants_reduction(equipment, rules)
	# V1.4.4 §2.2：仅基础体力消耗受步行档位倍率影响（0.85 / 1.00 / 1.30），饮水/饱腹/精神按年路程进度扣除
	var base_and_age_stamina := (rules.base_stamina_drain * stamina_speed_mult + age_stamina) * (1.0 - red)

	var low_stamina_extra := 0.0
	if float(survival.get("thirst", 100.0)) < 20.0:
		low_stamina_extra += 3.0
	if float(survival.get("hunger", 100.0)) < 20.0:
		low_stamina_extra += 3.0
	if float(survival.get("spirit", 100.0)) < 20.0:
		low_stamina_extra += 2.0

	var wfe_scale: float = rules.water_food_energy_scale
	var m_scale: float = rules.mind_scale
	return {
		"thirst": (rules.base_thirst_drain + age_thirst + summer_thirst) * wfe_scale,
		"hunger": (rules.base_hunger_drain + age_hunger) * wfe_scale,
		"stamina": (base_and_age_stamina + winter_stamina + low_stamina_extra) * wfe_scale,
		"spirit": (rules.base_spirit_drain + age_spirit) * m_scale,
		"shoe_pants_reduction": red,
		"winter_stamina": winter_stamina * wfe_scale,
		"low_stamina_extra": low_stamina_extra * wfe_scale,
	}


static func apply_walking_drain(
	survival: Dictionary,
	dt_years: float,
	age: int,
	player_stats: Dictionary,
	equipment: Dictionary,
	rules: GameRulesConfig,
	stamina_speed_mult: float = 1.0,
	season_idx_override: int = -1
) -> Dictionary:
	var rates := get_annual_drain_rates(age, survival, equipment, rules, stamina_speed_mult, season_idx_override)
	var maxv := get_max_values(player_stats, equipment)
	for k in STATUS_KEYS:
		var cur := float(survival.get(k, 0.0))
		cur = clampf(cur - float(rates[k]) * dt_years, 0.0, float(maxv[k]))
		survival[k] = cur
	return rates


static func clamp_and_reset_recovered(
	survival: Dictionary,
	zero_years: Dictionary,
	player_stats: Dictionary,
	equipment: Dictionary
) -> void:
	var maxv := get_max_values(player_stats, equipment)
	for k in STATUS_KEYS:
		var v := clampf(float(survival.get(k, 0.0)), 0.0, float(maxv[k]))
		survival[k] = v
		if v > 0.001:
			zero_years[k] = 0


static func evaluate_year_end_death(
	survival: Dictionary,
	zero_years: Dictionary,
	player_stats: Dictionary
) -> Dictionary:
	var limit := get_death_limit_years(player_stats)
	var worst_key := ""
	var worst_cnt := 0
	for k in STATUS_KEYS:
		if float(survival.get(k, 0.0)) <= 0.001:
			zero_years[k] = int(zero_years.get(k, 0)) + 1
			if int(zero_years[k]) >= limit and int(zero_years[k]) > worst_cnt:
				worst_cnt = int(zero_years[k])
				worst_key = k
		else:
			zero_years[k] = 0
	if worst_key != "":
		return {
			"dead": true,
			"cause_key": worst_key,
			"cause_label": String(STATUS_LABELS.get(worst_key, worst_key)),
			"zero_years": worst_cnt,
			"limit": limit,
		}
	return {"dead": false, "limit": limit}


static func apply_item_restore(
	survival: Dictionary,
	zero_years: Dictionary,
	item_id: String,
	player_stats: Dictionary,
	equipment: Dictionary
) -> Dictionary:
	var spec := ItemsCatalog.get_item(item_id)
	var maxv := get_max_values(player_stats, equipment)
	var gained := {}
	for k in STATUS_KEYS:
		var d := float(spec.get(k, 0.0))
		if d != 0.0:
			var before := float(survival.get(k, 0.0))
			var after := clampf(before + d, 0.0, float(maxv[k]))
			survival[k] = after
			gained[k] = after - before
			if after > 0.001:
				zero_years[k] = 0
	return gained


static func apply_campfire_rest(
	survival: Dictionary,
	zero_years: Dictionary,
	player_stats: Dictionary,
	equipment: Dictionary,
	rules: GameRulesConfig
) -> Dictionary:
	var maxv := get_max_values(player_stats, equipment)
	var s_before := float(survival.get("stamina", 0.0))
	var p_before := float(survival.get("spirit", 0.0))
	var s_add := (float(maxv["stamina"]) - s_before) * rules.campfire_stamina_missing_ratio
	var p_add := (float(maxv["spirit"]) - p_before) * rules.campfire_spirit_missing_ratio
	survival["stamina"] = clampf(s_before + s_add, 0.0, float(maxv["stamina"]))
	survival["spirit"] = clampf(p_before + p_add, 0.0, float(maxv["spirit"]))
	clamp_and_reset_recovered(survival, zero_years, player_stats, equipment)
	return {"stamina": survival["stamina"] - s_before, "spirit": survival["spirit"] - p_before}


static func apply_town_rest(
	survival: Dictionary,
	zero_years: Dictionary,
	player_stats: Dictionary,
	equipment: Dictionary,
	rules: GameRulesConfig = null
) -> Dictionary:
	## V1.4.22 城镇休息：饮水、饱腹、体力补满，精神恢复缺失量 50%（按含外套实际有效上限）
	var maxv: Dictionary = get_max_values(player_stats, equipment)
	var out: Dictionary = {}
	for k in ["stamina", "thirst", "hunger"]:
		var before: float = float(survival.get(k, 0.0))
		survival[k] = float(maxv[k])
		out[k] = float(survival[k]) - before
	var spirit_ratio: float = rules.town_rest_spirit_missing_ratio if rules != null else 0.50
	var p_before: float = float(survival.get("spirit", 0.0))
	var p_max: float = float(maxv["spirit"])
	var p_add: float = maxf(0.0, p_max - p_before) * spirit_ratio
	survival["spirit"] = clampf(p_before + p_add, 0.0, p_max)
	out["spirit"] = float(survival["spirit"]) - p_before
	clamp_and_reset_recovered(survival, zero_years, player_stats, equipment)
	return out
