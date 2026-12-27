class_name JourneySession
extends RefCounted
## V1.2 主游戏会话状态机（单一真相源调度器，串联生存/物理背包/旅伴/站点/80特殊事件/存档）

enum Phase {
	CHILDHOOD = 0,
	WALKING = 1,
	STATION = 2,
	LIFE_EVENT = 3,
	YEAR_END = 4,
	ENDED = 5,
	CHARACTER_CREATION = 6,
}

signal session_reset()
signal state_changed()
signal log_appended(text: String)
signal season_changed(season_idx: int, season_name: String)
signal modal_requested(kind: String, payload: Dictionary)
signal modal_closed()
signal pickup_spawn_requested(item_id: String, is_guaranteed: bool)
signal companion_visual_changed()
signal candidate_visual_changed(has_candidate: bool, appearance: Dictionary)
signal companion_interaction_performed(kind: String, payload: Dictionary)
signal roadside_pickup_performed(item_id: String, direct_consume: bool)
signal item_acquired_visual(kind: String, item_id: String, direct_consume: bool)
signal road_npc_event_resolved(res: Dictionary)
signal auto_companion_chat_requested(topic_idx: int)
signal death_rescue_check_requested(death_info: Dictionary)
signal character_speech_requested(speaker: String, speaker_name: String, text: String, target_anchor: String)
signal npc_behavior_offer_requested(kind: String, payload: Dictionary)
signal ending_reached(ending_data: Dictionary)

const RULES_PATH := "res://data/game_rules.tres"
const WALK_SPEED_MPS := 2.4

var rules: GameRulesConfig
var clock: SimulationClock = SimulationClock.new()
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var npc_director: NpcBehaviorDirector = NpcBehaviorDirector.new()

var phase: Phase = Phase.CHILDHOOD
var age: int = 10
var year_elapsed_sec: float = 0.0
var total_distance_m: float = 0.0
var _last_season_idx: int = 0
var _standstill_zero_sec: float = 0.0
var _pending_rescue_from_standstill: bool = false

var player_name: String = ""
var player_stats: Dictionary = {}
var player_appearance: Dictionary = {}
var survival: Dictionary = {}
var zero_years: Dictionary = {}
var gold: int = 6

var bag: PhysicalBagContainer = PhysicalBagContainer.new()
var warehouse: TownWarehouse = TownWarehouse.new()
var equipment: Dictionary = {}

var companion: NpcModel = null
var departed_ids: Array[String] = []
var companion_action_used_this_year: bool = false
var interacted_with_companion_this_year: bool = false
var chatted_with_companion_this_year: bool = false
var year_end_prompt_shown_this_year: bool = false
var confession_rejected_this_year: bool = false
var pending_companion_retain: Dictionary = {}
var pending_auto_chat: bool = false
var pending_rescuer: NpcModel = null
var pending_rescue_info: Dictionary = {}
var rescue_attempted: bool = false

var station_type: String = ""
var station_rest_used: bool = false
var station_season_switched: bool = false
var station_hangout_used: bool = false
var station_hangout_id: String = ""
var station_hangout_event_done: bool = false
var station_market_stock: Dictionary = {}
var station_candidate: NpcModel = null
var consecutive_campfire_misses: int = 0
var pending_campfire_milestone: bool = false
var triggered_town_events: Array[String] = []
var pending_town_event: Dictionary = {}

var childhood_round: int = 0
var childhood_used_ids: Array[String] = []
var childhood_current_choices: Array[Dictionary] = []

var walk_speed_tier: int = 1 # 0=慢走(0.75v), 1=正常(1.00v), 2=快走(1.40v)
var next_event_age: int = 14
var next_road_candidate_age: int = 16
var pending_road_event_this_year: bool = false
var used_event_ids: Array[String] = []
var active_event: Dictionary = {}
var active_event_result: Dictionary = {}
var active_event_trigger_progress: float = 0.0
var active_event_expire_progress: float = 0.0
var active_event_bound_companion_id: String = ""
var pending_event_rewards: Array[String] = []

var pickup_spawn_timer: float = 0.0
var _guarantee_window_years: int = 0
var _spawned_water_in_window: bool = false
var _spawned_food_in_window: bool = false
var early_craft_guarantees_remaining: Array[String] = []

var ending_data: Dictionary = {}
var logs: Array[String] = []
var is_loaded_from_save: bool = false
var audio_enabled: bool = true
var _audio_txn_seq: int = 0


func _get_audio() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("JourneyAudio")


func _play_audio_commit(binding_key: String, suffix: String = "") -> void:
	if not audio_enabled:
		return
	var ja := _get_audio()
	if ja == null or not ja.has_method("play_commit"):
		return
	_audio_txn_seq += 1
	var key := "%d:%d:%s" % [int(rng.seed), _audio_txn_seq, suffix if suffix != "" else binding_key]
	ja.call("play_commit", binding_key, key)


func _init() -> void:
	var loaded := ResourceLoader.load(RULES_PATH)
	if loaded is GameRulesConfig:
		rules = loaded
	else:
		rules = GameRulesConfig.new()
	rng.randomize()


func start_new_game(seed_value: int = -1, enter_creation: bool = false) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()

	is_loaded_from_save = false
	_audio_txn_seq = 0
	var ja := _get_audio()
	if ja != null and ja.has_method("reset_for_new_run"):
		ja.call("reset_for_new_run")
	clock.reset()
	walk_speed_tier = 1
	phase = Phase.CHARACTER_CREATION if enter_creation else Phase.CHILDHOOD
	age = rules.start_age
	year_elapsed_sec = 0.0
	total_distance_m = 0.0
	_last_season_idx = rules.get_season_index(age)
	active_event_trigger_progress = 0.0
	active_event_expire_progress = 0.0
	active_event_bound_companion_id = ""

	player_stats = _roll_unbiased_birth_stats()
	player_appearance = ContentLibrary.roll_appearance(rng)
	player_name = ContentLibrary.roll_npc_name(rng, int(player_appearance.get("gender", 0)))
	gold = rules.start_gold

	bag.reset_as_bag("E09")
	equipment.clear()
	InventoryCraftSystem.sync_bag_slot_mirror(self)

	var maxv := SurvivalSystem.get_max_values(player_stats, equipment)
	survival = {
		"thirst": float(maxv["thirst"]),
		"hunger": float(maxv["hunger"]),
		"stamina": float(maxv["stamina"]),
		"spirit": float(maxv["spirit"]),
	}
	zero_years = {"thirst": 0, "hunger": 0, "stamina": 0, "spirit": 0}

	companion = null
	departed_ids.clear()
	companion_action_used_this_year = false
	interacted_with_companion_this_year = false
	chatted_with_companion_this_year = false
	year_end_prompt_shown_this_year = false
	confession_rejected_this_year = false
	pending_companion_retain.clear()
	pending_auto_chat = false
	pending_rescuer = null
	pending_rescue_info.clear()
	rescue_attempted = false
	_standstill_zero_sec = 0.0
	_pending_rescue_from_standstill = false
	npc_director.reset()

	warehouse.reset()
	station_type = ""
	station_rest_used = false
	station_hangout_used = false
	station_hangout_id = ""
	station_hangout_event_done = false
	station_market_stock.clear()
	station_candidate = null
	consecutive_campfire_misses = 0
	pending_campfire_milestone = false
	triggered_town_events.clear()
	pending_town_event.clear()

	childhood_round = 0
	childhood_used_ids.clear()
	childhood_current_choices.clear()

	next_event_age = LifeEventSystem.schedule_next_event_age(age, rules, rng)
	next_road_candidate_age = 16
	pending_road_event_this_year = false
	used_event_ids.clear()
	active_event.clear()
	active_event_result.clear()
	pending_event_rewards.clear()

	pickup_spawn_timer = 0.0
	_guarantee_window_years = 0
	_spawned_water_in_window = false
	_spawned_food_in_window = false
	early_craft_guarantees_remaining = ["M01", "M02", "M03"]

	ending_data.clear()
	logs.clear()

	_sync_clock_pause_for_phase()
	if not enter_creation:
		_prepare_childhood_round()
	append_log("你带着 6 枚金币与一只小布包，站在十岁麦田路的起点。")
	session_reset.emit()
	season_changed.emit(_last_season_idx, rules.get_season_name(age))
	companion_visual_changed.emit()
	candidate_visual_changed.emit(false, {})
	if not enter_creation:
		modal_requested.emit("childhood", _build_childhood_payload())
	state_changed.emit()


func _roll_unbiased_birth_stats() -> Dictionary:
	## 严格无偏固定总和 200、单项 [20, 46]（由合法均匀态执行 240 次随机成对 +/-1 混合）
	var vals: Array[int] = [34, 34, 33, 33, 33, 33]
	var min_v: int = rules.birth_stat_min
	var max_v: int = rules.birth_stat_max
	for _step in range(240):
		var a := rng.randi_range(0, 5)
		var b := rng.randi_range(0, 5)
		if a == b:
			continue
		if vals[a] < max_v and vals[b] > min_v:
			vals[a] += 1
			vals[b] -= 1
	var out: Dictionary = {}
	for i in range(ContentLibrary.PLAYER_STATS.size()):
		out[ContentLibrary.PLAYER_STATS[i]] = vals[i]
	return out


func apply_player_stat_delta(stat_key: String, delta: int) -> void:
	if not ContentLibrary.PLAYER_STATS.has(stat_key):
		return
	var cur := int(player_stats.get(stat_key, 33))
	player_stats[stat_key] = clampi(cur + delta, 0, 100)
	if companion != null:
		companion.recalculate_match(player_stats)
	if station_candidate != null:
		station_candidate.recalculate_match(player_stats)
	SurvivalSystem.clamp_and_reset_recovered(survival, zero_years, player_stats, equipment)


func append_log(text: String) -> void:
	if text.strip_edges() == "":
		return
	logs.append("[%d岁·%s] %s" % [age, get_season_name(), text])
	if logs.size() > 80:
		logs.remove_at(0)
	log_appended.emit(logs[logs.size() - 1])


func is_at_station() -> bool:
	return phase == Phase.STATION and station_type != ""


func get_season_index() -> int:
	return clampi(_last_season_idx, 0, 3)


func get_season_name() -> String:
	const NAMES := ["春", "夏", "秋", "冬"]
	return NAMES[get_season_index()]


func get_walk_speed_tier_info() -> Dictionary:
	var idx := clampi(walk_speed_tier, 0, GameRulesConfig.WALK_SPEED_TIERS.size() - 1)
	return GameRulesConfig.WALK_SPEED_TIERS[idx]


func get_walk_speed_multiplier() -> float:
	return float(get_walk_speed_tier_info().get("speed_mult", 1.0))


func get_walk_stamina_multiplier() -> float:
	return float(get_walk_speed_tier_info().get("stamina_mult", 1.0))


func get_walk_speed_label() -> String:
	return String(get_walk_speed_tier_info().get("label", "正常"))


func set_walk_speed_tier(tier: int) -> void:
	walk_speed_tier = clampi(tier, 0, GameRulesConfig.WALK_SPEED_TIERS.size() - 1)
	state_changed.emit()


func cycle_walk_speed_tier() -> void:
	walk_speed_tier = (walk_speed_tier + 1) % GameRulesConfig.WALK_SPEED_TIERS.size()
	state_changed.emit()


func get_journey_progress() -> float:
	return float(age) + clampf(year_elapsed_sec / maxf(0.1, rules.seconds_per_year), 0.0, 1.0)


func get_active_event_remaining_years() -> float:
	if active_event.is_empty():
		return 0.0
	return maxf(0.0, active_event_expire_progress - get_journey_progress())


func set_drag_paused(paused: bool) -> void:
	## 拖拽拾取与入包摆位期间暂停行路时间，防止时间流逝造成误判
	clock.set_paused("drag", paused)


func _sync_clock_pause_for_phase() -> void:
	clock.set_paused("modal", phase != Phase.WALKING)


# =========================
# 开局人物建档（天命数值固定不可重随，支持自选性别与自填/随机姓名）
# =========================
func roll_random_player_name(p_gender: int = -1) -> String:
	var g := int(player_appearance.get("gender", 0)) if p_gender < 0 else (1 if p_gender == 1 else 0)
	return ContentLibrary.roll_npc_name(rng, g, [player_name])


func set_player_identity(p_name: String, p_gender: int) -> void:
	var clean_name := p_name.strip_edges()
	if clean_name != "":
		player_name = clean_name
	var norm_gender := 1 if p_gender == 1 else 0
	if int(player_appearance.get("gender", 0)) != norm_gender:
		player_appearance = ContentLibrary.roll_appearance(rng, norm_gender)
		companion_visual_changed.emit()
	state_changed.emit()


func confirm_character_creation(emit_modal: bool = false) -> void:
	if phase != Phase.CHARACTER_CREATION:
		return
	if player_name.strip_edges() == "":
		player_name = roll_random_player_name()
	phase = Phase.CHILDHOOD
	_sync_clock_pause_for_phase()
	_prepare_childhood_round()
	if emit_modal:
		modal_requested.emit("childhood", _build_childhood_payload())
	state_changed.emit()


# =========================
# 童年 5 轮选择
# =========================
func _prepare_childhood_round() -> void:
	childhood_current_choices.clear()
	var pool := ContentLibrary.get_childhood_options()
	var avail: Array[Dictionary] = []
	for opt in pool:
		var oid := String(opt.get("id", ""))
		if oid != "" and not childhood_used_ids.has(oid):
			avail.append(opt)
	for _i in range(rules.childhood_choices_per_round):
		if avail.is_empty():
			break
		var idx := rng.randi_range(0, avail.size() - 1)
		childhood_current_choices.append(avail[idx])
		avail.remove_at(idx)


func _build_childhood_payload() -> Dictionary:
	return {
		"round": childhood_round + 1,
		"total_rounds": rules.childhood_rounds,
		"choices": childhood_current_choices.duplicate(true),
	}


func pick_childhood_choice(choice_idx: int) -> Dictionary:
	if phase != Phase.CHILDHOOD:
		return {"ok": false, "reason": "当前不在童年阶段。"}
	if choice_idx < 0 or choice_idx >= childhood_current_choices.size():
		return {"ok": false, "reason": "无效的童年选项。"}

	var opt: Dictionary = childhood_current_choices[choice_idx]
	childhood_used_ids.append(String(opt.get("id", "")))

	var gained: Dictionary = {}
	var p_stat := String(opt.get("primary_stat", ""))
	if p_stat != "":
		var p_gain := rng.randi_range(int(opt.get("primary_min", 6)), int(opt.get("primary_max", 9)))
		apply_player_stat_delta(p_stat, p_gain)
		gained[p_stat] = p_gain
	var s_stat := String(opt.get("secondary_stat", ""))
	if s_stat != "" and int(opt.get("secondary_max", 0)) > 0:
		var s_gain := rng.randi_range(int(opt.get("secondary_min", 2)), int(opt.get("secondary_max", 4)))
		apply_player_stat_delta(s_stat, s_gain)
		gained[s_stat] = int(gained.get(s_stat, 0)) + s_gain

	append_log(String(opt.get("feedback", "童年的一段经历塑造了你的性格。")))
	childhood_round += 1

	if childhood_round >= rules.childhood_rounds:
		# 童年结束，按最终体质/意志补满开局状态并正式启程
		var maxv := SurvivalSystem.get_max_values(player_stats, equipment)
		for k in SurvivalSystem.STATUS_KEYS:
			survival[k] = float(maxv[k])
			zero_years[k] = 0
		phase = Phase.WALKING
		_sync_clock_pause_for_phase()
		var intro := ContentLibrary.get_intro_ending("INTRO_AGE10")
		if not intro.is_empty():
			clock.set_paused("intro", true)
			append_log(String(intro.get("body", "十岁启程，金黄的麦田路在脚下铺开。")))
			modal_requested.emit("intro", intro)
		else:
			modal_closed.emit()
			append_log("十岁启程，金黄的麦田路在脚下铺开。")
		state_changed.emit()
		return {"ok": true, "finished": true, "gained": gained}

	_prepare_childhood_round()
	modal_requested.emit("childhood", _build_childhood_payload())
	state_changed.emit()
	return {"ok": true, "finished": false, "gained": gained}


# =========================
# 主行路推进与年末结算
# =========================
func tick(delta: float) -> void:
	if phase != Phase.WALKING:
		return
	var sim_dt := clock.advance(delta)
	if sim_dt <= 0.0:
		return

	# 按四档速度推进：驻足档不前移、不耗体力与精神，但仍缓慢消耗饮水与饱腹；零饮水/零饱腹下驻足不再永生
	var spd_mult := get_walk_speed_multiplier()
	if spd_mult <= 0.001:
		var stand_dt_years := sim_dt / maxf(0.1, rules.seconds_per_year)
		var stand_rates := SurvivalSystem.get_annual_drain_rates(age, survival, equipment, rules, 0.0, _last_season_idx)
		survival["thirst"] = maxf(0.0, float(survival.get("thirst", 0.0)) - float(stand_rates.get("thirst", 12.0)) * stand_dt_years * 0.60)
		survival["hunger"] = maxf(0.0, float(survival.get("hunger", 0.0)) - float(stand_rates.get("hunger", 12.0)) * stand_dt_years * 0.60)
		if float(survival.get("thirst", 0.0)) <= 0.001 or float(survival.get("hunger", 0.0)) <= 0.001:
			_standstill_zero_sec += sim_dt
			if _standstill_zero_sec >= rules.seconds_per_year:
				_standstill_zero_sec -= rules.seconds_per_year
				var stand_death: Dictionary = SurvivalSystem.evaluate_year_end_death(survival, zero_years, player_stats)
				if bool(stand_death.get("dead", false)):
					stand_death["from_standstill"] = true
					_trigger_death_or_rescue(stand_death)
					return
		else:
			_standstill_zero_sec = 0.0
		state_changed.emit()
		return

	_standstill_zero_sec = 0.0
	var dist_dt := sim_dt * spd_mult
	var dt_years := dist_dt / maxf(0.1, rules.seconds_per_year)
	year_elapsed_sec += dist_dt
	total_distance_m += WALK_SPEED_MPS * dist_dt

	SurvivalSystem.apply_walking_drain(survival, dt_years, age, player_stats, equipment, rules, get_walk_stamina_multiplier(), _last_season_idx)
	if companion != null:
		if float(survival.get("spirit", 100.0)) < 20.0:
			var comf_w: Dictionary = npc_director.try_npc_comfort(self)
			if bool(comf_w.get("triggered", false)):
				emit_npc_behavior_bubble("NPC_COMFORT", String(comf_w["line"]), comf_w)
		if walk_speed_tier == 2 and float(survival.get("stamina", 100.0)) < 20.0:
			var slow_c: Dictionary = npc_director.evaluate_pure_cues(self, {})
			if bool(slow_c.get("triggered", false)):
				emit_npc_behavior_bubble(String(slow_c.get("kind", "NPC_HINT_SLOW_STAMINA_LT")), String(slow_c["line"]), slow_c)

	# V1.4.4 §9：2 年路程有效窗口自动静默过期检查（零惩罚）
	_check_active_event_validity()

	# V1.4.4 §9：若本岁为站点与特殊事件同岁，离站进入行路期后补发本年路途特殊事件（不暂停行路）
	if pending_road_event_this_year and year_elapsed_sec >= 0.5:
		pending_road_event_this_year = false
		_try_trigger_road_event()

	# V1.12 道路物资与工具节点生成（每年固定 5 个候选点：4 基础点 + 1 通用补充点）
	var pts_per_yr := float(ItemsCatalog.get_points_per_year())
	var spawn_interval := rules.seconds_per_year / pts_per_yr
	pickup_spawn_timer += dist_dt
	while pickup_spawn_timer >= spawn_interval:
		pickup_spawn_timer -= spawn_interval
		var slot_idx := int(round(year_elapsed_sec / maxf(0.1, spawn_interval))) - 1
		_request_next_roadside_spawn(slot_idx >= 4)

	if year_elapsed_sec >= rules.seconds_per_year:
		# 已去掉岁末提醒弹窗：年满直接平滑跨年
		_complete_year_rollover()

	state_changed.emit()


func _request_next_roadside_spawn(is_fifth_slot: bool = false) -> void:
	# 1. 每 2 年保底 1 份水(W01) + 1 份食(W02/W03)
	var is_second_year_of_window: bool = (_guarantee_window_years >= 1)
	if is_second_year_of_window and year_elapsed_sec >= rules.seconds_per_year * 0.45:
		if not _spawned_water_in_window:
			_spawned_water_in_window = true
			pickup_spawn_requested.emit("W01", true)
			return
		if not _spawned_food_in_window:
			_spawned_food_in_window = true
			var food_id := "W02" if rng.randf() < 0.6 else "W03"
			pickup_spawn_requested.emit(food_id, true)
			return

	# 2. 10-12 岁开荒前置保底 M01/M02/M03（不挤占水/食保底）
	if age <= 12 and not early_craft_guarantees_remaining.is_empty():
		var mat_id := early_craft_guarantees_remaining[0]
		early_craft_guarantees_remaining.remove_at(0)
		pickup_spawn_requested.emit(mat_id, true)
		return

	# 3. V1.12 第5点：段内饮水保底检查，缺水时优先补发1瓶W01清水
	if is_fifth_slot and not _spawned_water_in_window and float(survival.get("thirst", 100.0)) < 62.0:
		_spawned_water_in_window = true
		pickup_spawn_requested.emit("W01", true)
		return

	# 4. 四季权重抽取（前4点走四季基础组权重，第5点走通用补充池与食物倍率）
	var s_idx := get_season_index()
	var weights: Dictionary = ItemsCatalog.get_fifth_point_group_weights() if is_fifth_slot else ItemsCatalog.get_season_group_weights(s_idx)
	var total_w := 0.0
	for k in weights.keys():
		if String(k) == "season":
			continue
		# 14 岁首站前不刷新工具节点
		if String(k) == "tool_node" and age < 14:
			continue
		total_w += float(weights[k])
	var r := rng.randf() * maxf(1.0, total_w)
	var chosen_group := "food_drink"
	var acc := 0.0
	for k in weights.keys():
		if String(k) == "season":
			continue
		if String(k) == "tool_node" and age < 14:
			continue
		acc += float(weights[k])
		if r <= acc:
			chosen_group = String(k)
			break
	var pool := ItemsCatalog.get_drop_pool(chosen_group)
	if pool.is_empty():
		pickup_spawn_requested.emit("W01", false)
		return
	var fifth_mults: Dictionary = ItemsCatalog.get_fifth_point_food_multipliers() if (is_fifth_slot and chosen_group == "food_drink") else {}
	var pick := "W01"
	var p_total := 0.0
	for entry in pool:
		if entry is Dictionary:
			var eid := String(entry.get("id", ""))
			var w_arr: Array = entry.get("weights", [1, 1, 1, 1])
			var mult := float(fifth_mults.get(eid, 1.0))
			p_total += float(w_arr[clampi(s_idx, 0, w_arr.size() - 1)]) * mult
	if p_total > 0.0:
		var pr := rng.randf() * p_total
		var p_acc := 0.0
		for entry in pool:
			if entry is Dictionary:
				var eid := String(entry.get("id", ""))
				var w_arr: Array = entry.get("weights", [1, 1, 1, 1])
				var mult := float(fifth_mults.get(eid, 1.0))
				p_acc += float(w_arr[clampi(s_idx, 0, w_arr.size() - 1)]) * mult
				if pr <= p_acc:
					pick = eid
					break
	elif pool[0] is Dictionary:
		pick = String((pool[0] as Dictionary).get("id", "W01"))
	if pick == "W01":
		_spawned_water_in_window = true
	elif pick == "W02" or pick == "W03":
		_spawned_food_in_window = true
	pickup_spawn_requested.emit(pick, false)


func dismiss_intro() -> void:
	clock.set_paused("intro", false)
	modal_closed.emit()
	state_changed.emit()


func finish_year_end_prompt() -> void:
	if phase != Phase.YEAR_END:
		return
	modal_closed.emit()
	_complete_year_rollover()
	state_changed.emit()


func _trigger_death_or_rescue(death: Dictionary) -> void:
	if rescue_attempted or age >= rules.end_age - 1:
		_commit_death_ending(death)
		return
	rescue_attempted = true
	_pending_rescue_from_standstill = bool(death.get("from_standstill", false))
	clock.set_paused("death_rescue", true)
	pending_rescue_info = death.duplicate(true)
	if death_rescue_check_requested.get_connections().is_empty():
		resolve_death_rescue_check(pending_rescue_info)
		return
	death_rescue_check_requested.emit(pending_rescue_info)
	state_changed.emit()


func _complete_year_rollover() -> void:
	# 1. 生存连续归零死亡判定 -> V1.4.22：每局最多 1 次救援尝试，且 79 岁年末无可救
	var death: Dictionary = SurvivalSystem.evaluate_year_end_death(survival, zero_years, player_stats)
	if bool(death.get("dead", false)):
		_trigger_death_or_rescue(death)
		return
	_finish_year_rollover_after_survival()


func _commit_death_ending(death: Dictionary) -> void:
	var cause_key: String = String(death.get("cause_key", death.get("cause", "thirst")))
	var dead_id: String = "END_DEAD_WATER"
	match cause_key:
		"thirst": dead_id = "END_DEAD_WATER"
		"hunger": dead_id = "END_DEAD_FOOD"
		"spirit": dead_id = "END_DEAD_SPIRIT"
		"stamina": dead_id = "END_DEAD_STAMINA"
	var dead_doc: Dictionary = ContentLibrary.get_intro_ending(dead_id)
	var fallback_reason: String = "因%s连续 %d 年耗尽（意志耐受上限 %d 年），你倒在了麦田路上。" % [
		String(death.get("cause_label", "体力")), int(death.get("zero_years", 1)), int(death.get("limit", 1))
	]
	_trigger_ending({
		"type": "DEFEAT_DEATH",
		"victory": false,
		"title": String(dead_doc.get("title", "旅途止步")),
		"body": String(dead_doc.get("body", fallback_reason)),
		"reason": fallback_reason,
		"age": age,
		"final_score": 0.0,
	})


func resolve_death_rescue_check(death: Dictionary = {}) -> void:
	## V1.4.22 死亡眨眼黑屏瞬间救援判定：
	## - 独行 D_used = 玩家道德；同行 D_used = 现任 NPC 隐藏道德
	## - p = 0.10 + 0.005 * clamp(D_used, 0, 100)（10%–60%）
	var d: Dictionary = death if not death.is_empty() else pending_rescue_info
	var from_standstill: bool = bool(d.get("from_standstill", _pending_rescue_from_standstill))
	_pending_rescue_from_standstill = from_standstill
	pending_rescue_info.clear()
	var is_pair: bool = (companion != null)
	var judge_morality: float = float(companion.morality) if is_pair else float(player_stats.get("morality", 50))
	var rescue_prob: float = clampf(rules.rescue_base_prob + rules.rescue_morality_slope * clampf(judge_morality, 0.0, 100.0), 0.10, 0.60)
	if rng.randf() < rescue_prob:
		var max_vals: Dictionary = SurvivalSystem.get_max_values(player_stats, equipment)
		var restored_names: Array[String] = []
		var label_map: Dictionary = {"thirst": "饮水", "hunger": "饱腹", "stamina": "体力", "spirit": "精神"}
		var ratio: float = rules.rescue_recovery_ratio
		for k in ["thirst", "hunger", "stamina", "spirit"]:
			var mx: float = float(max_vals.get(k, 100.0))
			var cur: float = float(survival.get(k, 0.0))
			if cur < mx - 0.01:
				survival[k] = minf(mx, cur + mx * ratio)
				restored_names.append("%s +%d%%" % [String(label_map[k]), int(round(ratio * 100.0))])
			if float(survival[k]) > 0.001:
				zero_years[k] = 0
		var restore_desc: String = "、".join(restored_names) if not restored_names.is_empty() else "状态已稳住"

		if is_pair:
			# 两人同行：由现任旅伴出手相救，不新生成也不邀请
			pending_rescuer = null
			append_log("危急关头你眼前一黑，幸得同行的「%s」不离不弃悉心照料（%s）。" % [companion.npc_name, restore_desc])
			modal_requested.emit("rescue_invite", {
				"is_companion_rescue": true,
				"npc_name": companion.npc_name,
				"age": companion.age,
				"restore_desc": restore_desc,
			})
			state_changed.emit()
			return

		# 70 岁以后不再遇上新的具名 NPC，由过路商队施救后直接继续流程
		if age >= rules.candidate_max_age_exclusive:
			pending_rescuer = null
			append_log("危急关头你眼前一黑，幸得路过的商队好心施救（%s），醒来时对方已悄然远去。" % restore_desc)
			clock.set_paused("death_rescue", false)
			var was_standstill := _pending_rescue_from_standstill
			_pending_rescue_from_standstill = false
			if not was_standstill:
				_finish_year_rollover_after_survival()
			state_changed.emit()
			return

		# 独自一人（<=70岁）：生成高道德（75..100）同阶段异性陌生救援者；不因救援自动加好感
		var p_gender: int = int(player_appearance.get("gender", 0))
		var rescuer: NpcModel = NpcModel.generate(
			"npc_rescue_%d_%d" % [age, rng.randi_range(100, 999)],
			age,
			player_stats,
			"will",
			rules,
			rng,
			p_gender,
			[],
			"road"
		)
		rescuer.morality = rng.randi_range(75, 100)
		append_log("危急关头你眼前一黑，幸得心地善良的旅人「%s」路过施救（%s）。" % [rescuer.npc_name, restore_desc])
		# 仅年度互动名额空闲时提供邀请入口
		if not companion_action_used_this_year:
			pending_rescuer = rescuer
			candidate_visual_changed.emit(true, rescuer.appearance)
			modal_requested.emit("rescue_invite", {
				"is_companion_rescue": false,
				"npc_name": rescuer.npc_name,
				"age": rescuer.age,
				"restore_desc": restore_desc,
			})
			state_changed.emit()
			return
		# 本年名额已用完时仅施救不邀请，直接恢复继续流程
		clock.set_paused("death_rescue", false)
		var was_standstill_used := _pending_rescue_from_standstill
		_pending_rescue_from_standstill = false
		if not was_standstill_used:
			_finish_year_rollover_after_survival()
		state_changed.emit()
		return
	_pending_rescue_from_standstill = false
	clock.set_paused("death_rescue", false)
	_commit_death_ending(d)


func resolve_rescuer_invite(accept: bool) -> void:
	var rescuer := pending_rescuer
	pending_rescuer = null
	candidate_visual_changed.emit(false, {})
	if accept and rescuer != null:
		if companion != null:
			CompanionSystem.detach_companion(self)
		rescuer.joined_age = age
		rescuer.apply_join_init_traits()
		rescuer.years_without_interaction = 0
		companion = rescuer
		companion_action_used_this_year = true
		interacted_with_companion_this_year = true
		companion_visual_changed.emit()
		var line := "你诚挚致谢并邀请「%s」同行，对方微笑应允，与你并肩踏上余下的麦田路。" % rescuer.npc_name
		append_log(line)
		_emit_character_speech("前面路还长，能与你搭个伴也好。", "npc", rescuer.npc_name, "companion")
	elif rescuer != null:
		append_log("你郑重向「%s」道谢告别，重整行装继续前行。" % rescuer.npc_name)
		_emit_character_speech("保重身子，后会有期。", "npc", rescuer.npc_name, "encounter")
		if companion != null:
			var loy: Dictionary = CompanionSystem.on_declined_other_person(self, rescuer.npc_name)
			if bool(loy.get("applied", false)):
				append_log(String(loy.get("narrative", "")))
				if String(loy.get("unlocked_clue", "")) != "":
					append_log(String(loy["unlocked_clue"]))
	clock.set_paused("death_rescue", false)
	modal_closed.emit()
	var was_standstill_res := _pending_rescue_from_standstill
	_pending_rescue_from_standstill = false
	if not was_standstill_res:
		_finish_year_rollover_after_survival()
	state_changed.emit()


func resolve_companion_retain(try_retain: bool) -> void:
	var reason: String = String(pending_companion_retain.get("reason", "tenure"))
	pending_companion_retain.clear()
	var had_comp: bool = (companion != null)
	var comp_nm: String = companion.npc_name if companion != null else "旅伴"
	var res: Dictionary = CompanionSystem.resolve_companion_retain(self, try_retain, reason)
	var msg: String = String(res.get("message", ""))
	if msg != "":
		append_log(msg)
		_emit_character_speech(msg, "npc", comp_nm, "companion")
	if had_comp and companion == null:
		companion_visual_changed.emit()
	clock.set_paused("companion_retain", false)
	modal_closed.emit()
	if reason != "confess_reject":
		_complete_post_retain_step()
	state_changed.emit()


func _finish_year_rollover_after_survival() -> void:
	# 2. 年度经商基础收入 = 1 + floor(commerce / 30)
	var income: int = 1 + int(floor(float(player_stats.get("commerce", 0)) / 30.0))
	gold += income
	append_log("岁末结余：沿途经商与劳作收入 +%d 金。" % income)

	# 3. 穿戴装备与主背包扣 1 年耐久
	var broken := InventoryCraftSystem.wear_equipment_one_year(self)
	for bname in broken:
		append_log("你的「%s」已经磨损坏掉（可在站点拆解或更换）。" % bname)

	# 4. 旅伴年末结算（长1岁、需求、3年疏远、4年低好感预警/离队、满期挽留、3年未聊自动触发）
	var had_comp := (companion != null)
	var comp_logs := CompanionSystem.on_year_end_tick(self)
	for line in comp_logs:
		append_log(line)
	if had_comp and companion == null:
		companion_visual_changed.emit()

	# 5. 推进年龄与重置年度计数
	age += 1
	year_elapsed_sec = 0.0
	companion_action_used_this_year = false
	interacted_with_companion_this_year = false
	chatted_with_companion_this_year = false
	year_end_prompt_shown_this_year = false
	confession_rejected_this_year = false
	pending_road_event_this_year = false

	_guarantee_window_years += 1
	if _guarantee_window_years >= 2:
		_guarantee_window_years = 0
		_spawned_water_in_window = false
		_spawned_food_in_window = false

	# 若旅伴即将离队且尚有挽留机会，先弹出离别挽留对话
	if not pending_companion_retain.is_empty() and companion != null:
		clock.set_paused("companion_retain", true)
		modal_requested.emit("companion_retain", pending_companion_retain.duplicate(true))
		state_changed.emit()
		return

	_complete_post_retain_step()


func _complete_post_retain_step() -> void:
	# 6. 季节视觉不在行路途中突兀切换，统一留待抵达城镇休息睁眼时自然更替

	# 7. 80岁终点未告白直接失败
	if age >= rules.end_age:
		var end80_id := "END_80_COMP" if companion != null else "END_80_SOLO"
		var end80_doc := ContentLibrary.get_intro_ending(end80_id)
		_trigger_ending({
			"type": "DEFEAT_AGE_80",
			"victory": false,
			"title": String(end80_doc.get("title", "孤身抵岸")),
			"body": String(end80_doc.get("body", "八十岁走到麦田尽头，终究未能与心仪之人携手定情。")),
			"reason": "八十岁走到麦田尽头，终究未能与心仪之人携手定情。",
			"age": age,
			"final_score": 0.0,
		})
		return

	# 8. 站点优先：城镇 (20/30/40/50/60/70) > 篝火 (13起每3年，40/70不叠加)
	# V1.3 §3.1 & §9：若本岁同时到达特殊事件岁数，先完成站点，离开站点进入行路期后再触发特殊事件
	if rules.is_town_age(age):
		pending_campfire_milestone = false
		if age >= next_event_age:
			pending_road_event_this_year = true
		phase = Phase.STATION
		StationService.enter_station(self, "town")
		_sync_clock_pause_for_phase()
		append_log("你抵达了一座热闹的沿途城镇。")
		candidate_visual_changed.emit(false, {})
		modal_requested.emit("town", {"age": age})
		return

	if rules.is_campfire_age(age):
		# 篝火交互统一由玩家主动点击路边 3D 篝火触发，不再在离开后凭空强弹篝火菜单；到达篝火岁数时记为待结缘里程碑
		pending_campfire_milestone = true
		append_log("前方路旁飘来温暖火光，点击路边篝火即可停步休整或结识旅伴。")

	# 9. 非站点岁独立路途特殊事件（V1.4.4 §9：4-7年间隔、2年路程悬浮气泡、不暂停行路、不叠加）
	if age >= next_event_age and active_event.is_empty():
		_try_trigger_road_event()

	phase = Phase.WALKING
	_sync_clock_pause_for_phase()

	# 9b. 每 6 年路上偶遇 1 位可结伴旅人（仅 <= 70 岁，且不与特殊路途事件重叠）
	if age >= next_road_candidate_age and age < rules.candidate_max_age_exclusive and active_event.is_empty() and station_candidate == null:
		next_road_candidate_age = age + 6
		_spawn_road_candidate_encounter()

	# 10. 连续3年未主动与NPC聊天 -> 自动触发NPC主动聊天（与主动聊天效果一致）
	if pending_auto_chat and companion != null:
		pending_auto_chat = false
		var topics: Array = ContentLibrary.get_chat_topics()
		if not topics.is_empty():
			var tidx: int = rng.randi_range(0, topics.size() - 1)
			append_log("%s见你许久未曾搭话，主动凑过来找你聊起天来。" % companion.npc_name)
			auto_companion_chat_requested.emit(tidx)

	# 11. V1.4.22 完整 NPC 自主行为与纯提示对话（年度推进触发，受每年 1 条纯提示上限约束）
	_evaluate_npc_behaviors_on_new_year()


func _spawn_road_candidate_encounter() -> void:
	var p_gender: int = int(player_appearance.get("gender", 0))
	var used_names: Array[String] = []
	if companion != null:
		used_names.append(companion.npc_name)
	station_candidate = NpcModel.generate(
		"npc_road_%d_%d" % [age, rng.randi_range(100, 999)],
		age,
		player_stats,
		"",
		rules,
		rng,
		p_gender,
		used_names,
		"road"
	)
	clock.set_paused("road_candidate", true)
	append_log("行至中途，你在麦田小道上偶遇了同路旅人「%s」。" % station_candidate.npc_name)
	candidate_visual_changed.emit(true, station_candidate.appearance)
	modal_requested.emit("road_candidate", {"age": age})


func emit_npc_behavior_bubble(kind: String, text: String, _payload: Dictionary = {}) -> void:
	if text == "":
		return
	append_log(text)
	var spk_name: String = companion.npc_name if companion != null else "旅伴"
	_emit_character_speech(text, "npc", spk_name, "companion")
	if kind == "NPC_COMFORT":
		state_changed.emit()


func _evaluate_npc_behaviors_on_new_year() -> void:
	if companion == null or phase == Phase.ENDED:
		return
	var comf: Dictionary = npc_director.try_npc_comfort(self)
	if bool(comf.get("triggered", false)):
		emit_npc_behavior_bubble("NPC_COMFORT", String(comf["line"]), comf)

	var steady: Dictionary = npc_director.try_npc_steady_bag(self)
	if bool(steady.get("triggered", false)):
		emit_npc_behavior_bubble("NPC_STEADY_BAG", String(steady["line"]), steady)

	var gift_res: Dictionary = npc_director.try_npc_gift_offer(self)
	if bool(gift_res.get("triggered", false)):
		var offer: Dictionary = gift_res.get("offer", {}) as Dictionary
		emit_npc_behavior_bubble("NPC_GIFT_OFFER", String(offer.get("line", "")), offer)
		npc_behavior_offer_requested.emit("gift_offer", offer)

	var cue: Dictionary = npc_director.evaluate_pure_cues(self, {})
	if bool(cue.get("triggered", false)):
		emit_npc_behavior_bubble(String(cue.get("kind", "NPC_CUE")), String(cue.get("line", "")), cue)


func resolve_npc_gift_offer(accept: bool) -> Dictionary:
	var res: Dictionary = npc_director.resolve_npc_gift_offer(self, accept)
	var msg: String = String(res.get("message", ""))
	if msg != "":
		append_log(msg)
		if companion != null:
			_emit_character_speech(msg, "npc", companion.npc_name, "companion")
	if bool(res.get("accepted", false)):
		var iid: String = String(res.get("item_id", ""))
		if iid != "":
			var fc: Dictionary = npc_director.record_first_category_obtained(self, iid)
			if bool(fc.get("triggered", false)):
				emit_npc_behavior_bubble("NPC_CUE_FIRST_CATEGORY", String(fc["line"]), fc)
		state_changed.emit()
	return res


func resolve_npc_barter_offer(accept: bool) -> Dictionary:
	var res: Dictionary = npc_director.resolve_npc_barter_offer(self, accept)
	var msg: String = String(res.get("message", ""))
	if msg != "":
		append_log(msg)
		if companion != null:
			_emit_character_speech(msg, "npc", companion.npc_name, "companion")
	if bool(res.get("accepted", false)):
		state_changed.emit()
	return res


func notify_npc_pickup_result(item_id: String, added_to_player: bool, player_bag_full: bool = false) -> Dictionary:
	if added_to_player:
		var fc: Dictionary = npc_director.record_first_category_obtained(self, item_id)
		if bool(fc.get("triggered", false)):
			emit_npc_behavior_bubble("NPC_CUE_FIRST_CATEGORY", String(fc["line"]), fc)
		return fc
	if player_bag_full and companion != null:
		var assist: Dictionary = npc_director.try_assist_full_bag(self, item_id, -1)
		if bool(assist.get("ok", false)):
			emit_npc_behavior_bubble("NPC_ASSIST_FULL", String(assist["line"]), assist)
			state_changed.emit()
			return assist
	return {"ok": false}


func _check_active_event_validity() -> void:
	if active_event.is_empty():
		return
	var expired := get_journey_progress() >= active_event_expire_progress
	var comp_lost := active_event_bound_companion_id != "" and (companion == null or companion.id != active_event_bound_companion_id)
	if expired or comp_lost:
		active_event.clear()
		active_event_result.clear()
		pending_event_rewards.clear()
		active_event_bound_companion_id = ""
		modal_closed.emit()
		state_changed.emit()


func _try_trigger_road_event() -> bool:
	if not active_event.is_empty():
		return false
	var ev := LifeEventSystem.pick_event(self)
	next_event_age = LifeEventSystem.schedule_next_event_age(age, rules, rng)
	if not ev.is_empty():
		active_event = ev
		active_event_result.clear()
		pending_event_rewards.clear()
		active_event_trigger_progress = get_journey_progress()
		active_event_expire_progress = active_event_trigger_progress + rules.event_window_years
		active_event_bound_companion_id = companion.id if (String(ev.get("pool", "")) == "companion" and companion != null) else ""
		# V1.4.4 §9：路途特殊事件以悬浮气泡呈现，出现/展开/收起均不暂停行路
		modal_requested.emit("life_event", {"event": active_event})
		return true
	return false


func _trigger_ending(data: Dictionary) -> void:
	active_event.clear()
	active_event_result.clear()
	pending_event_rewards.clear()
	active_event_bound_companion_id = ""
	phase = Phase.ENDED
	ending_data = data.duplicate(true)
	_sync_clock_pause_for_phase()
	ending_reached.emit(ending_data)
	modal_requested.emit("ending", ending_data)
	state_changed.emit()


# =========================
# 路边拾取 / 工具节点采集 / 背包与制作
# =========================
func prepare_pickup(item_id: String, reserved: Array[String] = []) -> Dictionary:
	var energy_cost := float(ItemsCatalog.get_pickup_energy_cost())
	if energy_cost > 0.0 and float(survival.get("stamina", 0.0)) < energy_cost:
		return {"ok": false, "reason": "体力不足（拾取需要至少 %d 点体力），请先食用补给或休息。" % int(energy_cost)}
	var cargo: Array[String] = []
	if ItemsCatalog.is_tool_node(item_id):
		var tool: Dictionary = equipment.get("tool", {})
		var tool_id := str(tool.get("item_id", ""))
		if int(tool.get("durability", 0)) <= 0 or not ItemsCatalog.can_tool_harvest_node(tool_id, item_id):
			var node := ItemsCatalog.get_tool_node(item_id)
			return {"ok": false, "reason": "请先穿戴完好的「%s」。" % ItemsCatalog.get_item_name(node.basic_tool)}
		if not reserved.is_empty():
			cargo.assign(reserved)
		else:
			for row in ItemsCatalog.roll_tool_node_yield(tool_id, item_id, rng):
				for _i in int(row.qty):
					cargo.append(row.item_id)
	else:
		cargo.append(item_id)
	for id in cargo:
		var check := bag.can_receive(id)
		if not check.ok:
			return check
	return {"ok": not cargo.is_empty(), "cargo": cargo}


func pickup_roadside_item(item_id: String, direct_consume: bool = false, preferred_planar_deg: int = 0, poses: Dictionary = {}, reserved: Array[String] = []) -> Dictionary:
	var energy_cost := float(ItemsCatalog.get_pickup_energy_cost())
	if direct_consume and not ItemsCatalog.is_tool_node(item_id):
		if energy_cost > 0.0 and float(survival.get("stamina", 0.0)) < energy_cost:
			return {"ok": false, "reason": "体力不足（拾取需要至少 %d 点体力）。" % int(energy_cost)}
		var res := InventoryCraftSystem.consume_item_directly(self, item_id)
		if bool(res["ok"]):
			if energy_cost > 0.0:
				survival["stamina"] = maxf(0.0, float(survival.get("stamina", 0.0)) - energy_cost)
			append_log("你当场享用了拾到的「%s」。" % ItemsCatalog.get_item_name(item_id))
			roadside_pickup_performed.emit(item_id, true)
			state_changed.emit()
		return res

	var plan: Dictionary = prepare_pickup(item_id, reserved)
	if not plan.ok:
		if not ItemsCatalog.is_tool_node(item_id) and companion != null and (energy_cost <= 0.0 or float(survival.get("stamina", 0.0)) >= energy_cost):
			var assist_p: Dictionary = notify_npc_pickup_result(item_id, false, true)
			if bool(assist_p.get("ok", false)):
				if energy_cost > 0.0:
					survival["stamina"] = maxf(0.0, float(survival.get("stamina", 0.0)) - energy_cost)
				roadside_pickup_performed.emit(item_id, false)
				state_changed.emit()
				return {"ok": true, "assisted": true, "harvested": [item_id]}
		return plan
	var cargo: Array[String] = plan.cargo
	if not poses.is_empty():
		if not bag.accept_poses(poses, cargo):
			return {"ok": false, "reason": "物品没有放稳，请换个位置。"}
	else:
		var snapshot: Dictionary = bag.to_dict()
		for id in cargo:
			var res: Dictionary = bag.try_add_item_strict(id, -1, false, false, preferred_planar_deg)
			if not res.ok:
				bag.from_dict(snapshot)
				if not ItemsCatalog.is_tool_node(item_id) and companion != null and (energy_cost <= 0.0 or float(survival.get("stamina", 0.0)) >= energy_cost):
					var assist_r: Dictionary = notify_npc_pickup_result(item_id, false, true)
					if bool(assist_r.get("ok", false)):
						if energy_cost > 0.0:
							survival["stamina"] = maxf(0.0, float(survival.get("stamina", 0.0)) - energy_cost)
						roadside_pickup_performed.emit(item_id, false)
						state_changed.emit()
						return {"ok": true, "assisted": true, "harvested": [item_id]}
				return res
	if energy_cost > 0.0:
		survival["stamina"] = maxf(0.0, float(survival.get("stamina", 0.0)) - energy_cost * float(cargo.size()))
	if ItemsCatalog.is_tool_node(item_id):
		var wear: Dictionary = InventoryCraftSystem.consume_equipped_tool_durability(self)
		var msg: String = "使用工具采集成功，获得 %d 件素材（体力-%d）。" % [cargo.size(), int(energy_cost) * cargo.size()]
		if bool(wear.get("broken", false)):
			msg += "（工具耐久已归零）"
		append_log(msg)
	else:
		append_log("拾取并装入背包：「%s」（体力-%d）。" % [ItemsCatalog.get_item_name(item_id), int(energy_cost)])
	for cid in cargo:
		notify_npc_pickup_result(cid, true, false)
	roadside_pickup_performed.emit(item_id, false)
	state_changed.emit()
	return {"ok": true, "harvested": cargo, "instance": bag.instances.back()}


func use_consumable(uid: int) -> Dictionary:
	var res := InventoryCraftSystem.use_consumable_instance(self, uid)
	if bool(res["ok"]):
		var iid := String(res["item_id"])
		append_log("服用了「%s」。" % ItemsCatalog.get_item_name(iid))
		item_acquired_visual.emit("eat_bag", iid, true)
		state_changed.emit()
	return res


func equip_item(uid: int) -> Dictionary:
	var res := InventoryCraftSystem.equip_instance(self, uid)
	if bool(res["ok"]):
		append_log("装备了「%s」。" % ItemsCatalog.get_item_name(String(res["item_id"])))
		state_changed.emit()
	return res


func unequip_slot(slot: String) -> Dictionary:
	var res := InventoryCraftSystem.unequip_slot(self, slot)
	if bool(res["ok"]):
		append_log("卸下了「%s」并放回背包。" % ItemsCatalog.get_item_name(String(res["item_id"])))
		state_changed.emit()
	return res


func craft_recipe(recipe_id: String) -> Dictionary:
	var res := InventoryCraftSystem.craft(self, recipe_id)
	if bool(res["ok"]):
		var out_id := String(res["output_id"])
		var h_cost := int(round(float(res.get("hunger_cost", rules.craft_hunger_cost))))
		var s_cost := int(round(float(res.get("stamina_cost", rules.craft_stamina_cost))))
		append_log("制作完成：「%s」×%d（饱腹-%d、体力-%d）。" % [
			ItemsCatalog.get_item_name(out_id), int(res["output_qty"]), h_cost, s_cost
		])
		_play_audio_commit("commit.craft", recipe_id)
		item_acquired_visual.emit("craft", out_id, false)
		state_changed.emit()
	return res


# =========================
# 站点动作（买卖、拆解、休息、闲逛、邀请/换伴、离站）
# =========================
func buy_station_item(item_id: String) -> Dictionary:
	var res := InventoryCraftSystem.buy_item(self, item_id)
	if bool(res["ok"]):
		res["item_id"] = item_id
		append_log("花费 %d 金购入「%s」。" % [int(res["price"]), ItemsCatalog.get_item_name(item_id)])
		_play_audio_commit("commit.buy", item_id)
		item_acquired_visual.emit("buy", item_id, false)
		state_changed.emit()
	return res


func sell_bag_item(uid: int) -> Dictionary:
	var res := InventoryCraftSystem.sell_instance(self, uid)
	if bool(res["ok"]):
		append_log("出售「%s」，获得 %d 金。" % [ItemsCatalog.get_item_name(String(res["item_id"])), int(res["price"])])
		_play_audio_commit("commit.sell", str(uid))
		state_changed.emit()
	return res


func dismantle_bag_item(uid: int) -> Dictionary:
	var res := InventoryCraftSystem.dismantle_instance(self, uid)
	if bool(res["ok"]):
		append_log("拆解损坏的「%s」，回收「%s」×%d。" % [
			ItemsCatalog.get_item_name(String(res["source_id"])),
			ItemsCatalog.get_item_name(String(res["dis_id"])),
			int(res["dis_qty"]),
		])
		_play_audio_commit("commit.disassemble", "bag_%d" % uid)
		state_changed.emit()
	return res


func dismantle_equipped_slot(slot: String) -> Dictionary:
	var res := InventoryCraftSystem.dismantle_equipped(self, slot)
	if bool(res["ok"]):
		append_log("拆解已损坏的「%s」，回收「%s」×%d。" % [
			ItemsCatalog.get_item_name(String(res["source_id"])),
			ItemsCatalog.get_item_name(String(res["dis_id"])),
			int(res["dis_qty"]),
		])
		_play_audio_commit("commit.disassemble", "eq_%s" % slot)
		state_changed.emit()
	return res


func open_roadside_campfire() -> Dictionary:
	## 玩家在行路中点击路边可见 3D 篝火，随时停步休整 / 制作 / 出售（到达篝火里程碑岁数时同步刷出旅伴候选）
	if phase != Phase.WALKING:
		return {"ok": false, "reason": "当前不在行路状态。"}
	phase = Phase.STATION
	if pending_campfire_milestone:
		pending_campfire_milestone = false
		StationService.enter_station(self, "campfire")
	else:
		station_type = "campfire"
		station_rest_used = false
		station_hangout_used = false
		station_hangout_id = ""
		station_hangout_event_done = false
		station_market_stock = {}
		station_candidate = null
	_sync_clock_pause_for_phase()
	append_log("你在路旁一处温暖的篝火边停下脚步。")
	if station_candidate != null:
		candidate_visual_changed.emit(true, station_candidate.appearance)
	else:
		candidate_visual_changed.emit(false, {})
	modal_requested.emit("campfire", {"age": age, "roadside": true})
	state_changed.emit()
	return {"ok": true}


func _emit_character_speech(raw_text: String, default_speaker: String, default_name: String, target_anchor: String) -> void:
	var clean := raw_text.strip_edges()
	if clean == "":
		return
	var sp := default_speaker
	var nm := default_name
	var body := clean
	var colon_idx := clean.find("：")
	if colon_idx > 0 and colon_idx <= 12:
		var prefix := clean.substr(0, colon_idx).strip_edges()
		var rest := clean.substr(colon_idx + 1).strip_edges()
		if prefix != "" and rest != "" and not prefix.begins_with("【"):
			nm = prefix
			body = rest
			if nm == player_name:
				sp = "player"
			else:
				sp = "npc"
	if nm.strip_edges() == "":
		nm = (player_name if player_name.strip_edges() != "" else "我") if sp == "player" else "旅人"
	character_speech_requested.emit(sp, nm, body, target_anchor)


func _advance_town_season(log_fmt: String) -> void:
	if station_season_switched:
		return
	station_season_switched = true
	_last_season_idx = (_last_season_idx + 1) % 4
	var sname: String = get_season_name()
	append_log(log_fmt % sname)
	season_changed.emit(_last_season_idx, sname)
	var season_cue: Dictionary = npc_director.try_cue_season_change(self, sname)
	if bool(season_cue.get("triggered", false)):
		emit_npc_behavior_bubble("NPC_CUE_SEASON", String(season_cue["line"]), season_cue)


func station_rest() -> Dictionary:
	var res := StationService.do_rest(self)
	if bool(res["ok"]):
		var narr := String(res["narrative"])
		append_log(narr)
		var p_nm := player_name if player_name.strip_edges() != "" else "我"
		_emit_character_speech(narr, "player", p_nm, "player")
		# 城镇休息时在闭眼黑屏中点自然切换至下一季节
		if station_type == "town":
			_play_audio_commit("commit.town_rest_fee", "age_%d" % age)
			_advance_town_season("一觉醒来，镇外风物已悄然步入「%s」。")
		state_changed.emit()
	return res


func station_town_hangout(hangout_id: String) -> Dictionary:
	var res := StationService.do_town_hangout(self, hangout_id)
	if bool(res["ok"]):
		_play_audio_commit("commit.town_stroll_fee", hangout_id)
		var narr := String(res["narrative"])
		append_log(narr)
		if station_candidate != null:
			candidate_visual_changed.emit(true, station_candidate.appearance)
			_emit_character_speech(narr, "npc", station_candidate.npc_name, "encounter")
		else:
			var p_nm := player_name if player_name.strip_edges() != "" else "我"
			_emit_character_speech(narr, "player", p_nm, "player")
			if not pending_town_event.is_empty():
				modal_requested.emit("town_event", {"event": pending_town_event})
		state_changed.emit()
	return res


func station_invite_candidate() -> Dictionary:
	var cand_nm := station_candidate.npc_name if station_candidate != null else "旅人"
	var res := StationService.invite_candidate(self)
	if bool(res["ok"]):
		var narr := String(res["narrative"])
		append_log(narr)
		var accepted := bool(res.get("accepted", false))
		# 无论接受或拒绝，候选都已从站场移除，彻底消除 3D 分身
		candidate_visual_changed.emit(false, {})
		if accepted:
			companion_visual_changed.emit()
		_emit_character_speech(narr, "npc", cand_nm, "companion" if accepted else "encounter")
		var hev: Dictionary = res.get("hangout_event", {})
		if not hev.is_empty() and String(hev.get("narrative", "")) != "":
			var h_narr := String(hev["narrative"])
			append_log(h_narr)
			_emit_character_speech(h_narr, "npc", cand_nm, "companion" if accepted else "encounter")
		if not pending_town_event.is_empty():
			modal_requested.emit("town_event", {"event": pending_town_event})
		state_changed.emit()
	return res


func station_decline_candidate() -> Dictionary:
	var cand_nm := station_candidate.npc_name if station_candidate != null else "旅人"
	var res := StationService.decline_candidate(self)
	if bool(res["ok"]):
		candidate_visual_changed.emit(false, {})
		var loy: Dictionary = res.get("companion_loyalty", {}) as Dictionary
		if bool(loy.get("applied", false)):
			var loy_narr := String(loy.get("narrative", ""))
			if loy_narr != "":
				append_log(loy_narr)
			if String(loy.get("unlocked_clue", "")) != "":
				append_log(String(loy["unlocked_clue"]))
			if companion != null and loy_narr != "":
				_emit_character_speech(loy_narr, "npc", companion.npc_name, "companion")
		var hev: Dictionary = res.get("hangout_event", {})
		if not hev.is_empty() and String(hev.get("narrative", "")) != "":
			var h_narr := String(hev["narrative"])
			append_log(h_narr)
			_emit_character_speech(h_narr, "npc", cand_nm, "encounter")
		if not pending_town_event.is_empty():
			modal_requested.emit("town_event", {"event": pending_town_event})
		state_changed.emit()
	return res


func resolve_town_hangout_event(option_idx: int) -> Dictionary:
	var res := StationService.resolve_town_hangout_event(self, option_idx)
	if bool(res.get("ok", false)):
		var narr := String(res.get("narrative", ""))
		append_log("【%s】%s" % [String(res.get("title", "城镇奇遇")), narr])
		var p_nm := player_name if player_name.strip_edges() != "" else "我"
		_emit_character_speech(narr, "player", p_nm, "player")
		state_changed.emit()
	return res


func leave_station() -> Dictionary:
	if phase != Phase.STATION:
		return {"ok": false, "reason": "当前不在站点。"}
	var was_town := (station_type == "town")
	var cand_nm := station_candidate.npc_name if station_candidate != null else "旅人"
	# 若在城镇内未休息直接离镇，离开时同样自然推进至下一季节
	if was_town and not station_season_switched:
		_advance_town_season("走出城镇，沿途风物已悄然步入「%s」。")
	var res := StationService.leave_station(self)
	candidate_visual_changed.emit(false, {})
	var hev: Dictionary = res.get("hangout_event", {})
	if not hev.is_empty() and String(hev.get("narrative", "")) != "":
		var h_narr := String(hev["narrative"])
		append_log(h_narr)
		_emit_character_speech(h_narr, "npc", cand_nm, "encounter")
	phase = Phase.WALKING
	_sync_clock_pause_for_phase()
	modal_closed.emit()
	if not pending_town_event.is_empty():
		modal_requested.emit("town_event", {"event": pending_town_event})
	elif pending_auto_chat and companion != null:
		pending_auto_chat = false
		var topics := ContentLibrary.get_chat_topics()
		if not topics.is_empty():
			var tidx := rng.randi_range(0, topics.size() - 1)
			append_log("%s见你许久未曾搭话，主动凑过来找你聊起天来。" % companion.npc_name)
			auto_companion_chat_requested.emit(tidx)
	append_log("你整理好行囊，重新踏上前路。")
	state_changed.emit()
	return res


func warehouse_deposit_from_bag(bag_uid: int) -> Dictionary:
	if phase != Phase.STATION or station_type != "town":
		return {"ok": false, "reason": "仅可在城镇中存取仓库。"}
	var inst := bag.find_instance_by_uid(bag_uid)
	if inst.is_empty():
		return {"ok": false, "reason": "背包中未找到该物品。"}
	var store_res := warehouse.try_store_item(inst)
	if not bool(store_res.get("ok", false)):
		append_log(String(store_res.get("reason", "存入仓库失败。")))
		state_changed.emit()
		return store_res
	bag.remove_instance_by_uid(bag_uid)
	var item_name := ItemsCatalog.get_item_name(String(inst.get("item_id", "")))
	append_log("已将「%s」存入城镇共享仓库。" % item_name)
	state_changed.emit()
	return store_res


func warehouse_withdraw_to_bag(wh_uid: int) -> Dictionary:
	if phase != Phase.STATION or station_type != "town":
		return {"ok": false, "reason": "仅可在城镇中存取仓库。"}
	var entry := warehouse.find_by_uid(wh_uid)
	if entry.is_empty():
		return {"ok": false, "reason": "仓库中未找到该物品。"}
	var iid := String(entry.get("item_id", ""))
	var add_res := bag.try_add_item(
		iid,
		int(entry.get("durability", -1)),
		bool(entry.get("is_gift", false)),
		bool(entry.get("is_personal_shareable", false))
	)
	if not bool(add_res.get("ok", false)):
		append_log(String(add_res.get("reason", "背包无法放入该物品。")))
		state_changed.emit()
		return add_res
	warehouse.remove_by_uid(wh_uid)
	append_log("已从城镇共享仓库取出「%s」放入背包。" % ItemsCatalog.get_item_name(iid))
	state_changed.emit()
	return {"ok": true, "item_id": iid}


func warehouse_upgrade() -> Dictionary:
	if phase != Phase.STATION or station_type != "town":
		return {"ok": false, "reason": "仅可在城镇中升级仓库。"}
	if not warehouse.can_upgrade():
		return {"ok": false, "reason": "仓库已达最大容量（30×30）。"}
	var cost := warehouse.get_next_upgrade_cost()
	if gold < cost:
		return {"ok": false, "reason": "金币不足，升级需要 %d 金。" % cost}
	gold -= cost
	var up_res := warehouse.upgrade()
	var dim := int(up_res.get("dim", warehouse.get_grid_dim()))
	append_log("花费 %d 金将城镇共享仓库扩建至 %d×%d！" % [cost, dim, dim])
	_play_audio_commit("commit.warehouse_upgrade", "dim_%d" % dim)
	state_changed.emit()
	return {"ok": true, "cost": cost, "dim": dim}


# =========================
# 旅伴互动（绝不向日志泄露好感精确数值或隐藏线索摘要）
# =========================
func companion_chat(topic_idx: int, option_idx: int) -> Dictionary:
	var res := CompanionSystem.do_chat(self, topic_idx, option_idx)
	if bool(res["ok"]):
		append_log(String(res["narrative"]))
		companion_interaction_performed.emit("chat", res)
		state_changed.emit()
	return res


func companion_gift(uid: int) -> Dictionary:
	var res := CompanionSystem.do_gift(self, uid)
	if bool(res["ok"]):
		append_log(String(res["narrative"]))
		companion_interaction_performed.emit("gift", res)
		state_changed.emit()
	return res


func companion_take_item(npc_item_uid: int) -> Dictionary:
	var res := CompanionSystem.do_take_npc_item(self, npc_item_uid)
	if bool(res["ok"]):
		append_log(String(res["narrative"]))
		companion_interaction_performed.emit("take_item", res)
		state_changed.emit()
	return res


func companion_action(action_id: String) -> Dictionary:
	var res := CompanionSystem.do_action(self, action_id)
	if bool(res["ok"]):
		append_log(String(res["narrative"]))
		if String(res.get("unlocked_clue", "")) != "":
			append_log(String(res["unlocked_clue"]))
		companion_interaction_performed.emit(action_id, res)
		state_changed.emit()
	return res


func companion_release_hands() -> Dictionary:
	return companion_action("release_hands")


func companion_farewell() -> Dictionary:
	var res := CompanionSystem.do_farewell(self)
	if bool(res["ok"]):
		append_log(String(res["narrative"]))
		companion_interaction_performed.emit("farewell", res)
		companion_visual_changed.emit()
		state_changed.emit()
	return res


func _format_archive_tpl(tpl: String, vars: Dictionary) -> String:
	var out := tpl
	for k in vars.keys():
		out = out.replace("{" + String(k) + "}", String(vars[k]))
	return out


func _build_confession_archive(npc: NpcModel, final_score: float) -> Dictionary:
	if npc == null:
		return {}
	var join_a := npc.joined_age if npc.joined_age > 0 else npc.met_age
	var comp_years := maxi(1, age - join_a + 1)
	var total_act := npc.chat_count + npc.gift_count + npc.intimacy_count + npc.req_fulfill_count + npc.share_count
	var vars := {
		"npc_name": npc.npc_name,
		"join_age": str(join_a),
		"win_age": str(age),
		"companionship_years": str(comp_years),
		"total_interact_count": str(total_act),
		"chat_count": str(npc.chat_count),
		"gift_count": str(npc.gift_count),
		"liked_gift_count": str(npc.liked_gift_count),
		"intimacy_count": str(npc.intimacy_count),
		"req_fulfill_count": str(npc.req_fulfill_count),
		"share_count": str(npc.share_count),
		"final_stage": npc.get_relation_stage_name(),
		"npc_trait_impression": npc.build_trait_impression(),
		"npc_known_pref": npc.build_known_pref_text(),
		"final_score": "%.1f" % final_score,
	}
	var title := _format_archive_tpl(ContentLibrary.get_archive_template("ARCHIVE_TITLE"), vars)
	var paras: Array[String] = []
	var p_time := _format_archive_tpl(ContentLibrary.get_archive_template("ARCHIVE_TIME"), vars)
	if p_time != "":
		paras.append(p_time)
	var clauses: Array[String] = []
	if npc.chat_count > 0:
		clauses.append(_format_archive_tpl(ContentLibrary.get_archive_template("ARCHIVE_ACT_CHAT"), vars))
	if npc.gift_count > 0:
		var gkey := "ARCHIVE_ACT_GIFT_LIKED" if npc.liked_gift_count > 0 else "ARCHIVE_ACT_GIFT"
		clauses.append(_format_archive_tpl(ContentLibrary.get_archive_template(gkey), vars))
	if npc.intimacy_count > 0:
		clauses.append(_format_archive_tpl(ContentLibrary.get_archive_template("ARCHIVE_ACT_INTIMACY"), vars))
	if npc.req_fulfill_count > 0:
		clauses.append(_format_archive_tpl(ContentLibrary.get_archive_template("ARCHIVE_ACT_REQ"), vars))
	if npc.share_count > 0:
		clauses.append(_format_archive_tpl(ContentLibrary.get_archive_template("ARCHIVE_ACT_SHARE"), vars))
	if clauses.is_empty():
		var p_zero := _format_archive_tpl(ContentLibrary.get_archive_template("ARCHIVE_ACT_ZERO"), vars)
		if p_zero != "":
			paras.append(p_zero)
	else:
		var lead := _format_archive_tpl(ContentLibrary.get_archive_template("ARCHIVE_ACT_LEAD"), vars)
		if clauses.size() >= 2:
			var last_c := clauses[clauses.size() - 1]
			if last_c.begins_with("有"):
				clauses[clauses.size() - 1] = "也有" + last_c.substr(1)
		paras.append(lead + "，".join(clauses) + "。")
	for tkey in ["ARCHIVE_BOND", "ARCHIVE_REVEAL", "ARCHIVE_CLOSING"]:
		var pt := _format_archive_tpl(ContentLibrary.get_archive_template(tkey), vars)
		if pt != "":
			paras.append(pt)
	return {"title": title, "paragraphs": paras}


func companion_confess() -> Dictionary:
	var res := CompanionSystem.do_confess(self)
	if bool(res["ok"]):
		append_log(String(res["narrative"]))
		companion_interaction_performed.emit("confess", res)
		if bool(res.get("accepted", false)):
			var sc: Dictionary = res.get("score_data", {})
			var win_id := "END_WIN_TEEN" if age < 20 else ("END_WIN_YOUTH" if age < 30 else ("END_WIN_MID" if age < 50 else "END_WIN_ELDER"))
			var win_doc := ContentLibrary.get_intro_ending(win_id)
			var moral_val := int(player_stats.get("morality", 33))
			var moral_doc: Dictionary = {}
			if moral_val >= 70:
				moral_doc = ContentLibrary.get_intro_ending("END_MORAL_HIGH")
			elif moral_val <= 29:
				moral_doc = ContentLibrary.get_intro_ending("END_MORAL_LOW")
			var fscore := float(sc.get("final_score", 0.0))
			var comp_six: Dictionary = {}
			if companion != null:
				for sk in ContentLibrary.NPC_STATS:
					comp_six[sk] = int(companion.stats.get(sk, 0))
				comp_six["morality"] = int(companion.morality)
			_trigger_ending({
				"type": "VICTORY_LOVE",
				"victory": true,
				"title": String(win_doc.get("title", "麦穗之约")),
				"body": String(win_doc.get("body", String(res["narrative"]))),
				"reason": String(res["narrative"]),
				"moral_epilogue": moral_doc.duplicate(true),
				"archive": _build_confession_archive(companion, fscore),
				"age": age,
				"companion_name": companion.npc_name if companion != null else "",
				"companion_age": companion.age if companion != null else 0,
				"companion_stats": comp_six,
				"base_score": float(sc.get("base_score", 0.0)),
				"partner_attr_score": float(sc.get("partner_attr_score", 0.0)),
				"final_score": fscore,
			})
			return res
		if bool(res.get("retain_pending", false)) and not pending_companion_retain.is_empty():
			clock.set_paused("companion_retain", true)
			modal_requested.emit("companion_retain", pending_companion_retain.duplicate(true))
			state_changed.emit()
			return res
		if bool(res.get("left", false)):
			companion_visual_changed.emit()
		state_changed.emit()
	return res


# =========================
# 特殊事件与暂存奖励
# =========================
func resolve_life_event_option(option_idx: int, hold_rewards := false) -> Dictionary:
	if active_event.is_empty():
		return {"ok": false, "reason": "当前没有待处理的路途事件。"}
	if not active_event_result.is_empty():
		return {"ok": false, "reason": "本次事件已结算，请处理余下的奖励。"}
	var res := LifeEventSystem.resolve_option(self, active_event, option_idx, hold_rewards)
	if bool(res["ok"]):
		active_event_result = res.duplicate(true)
		var gd_val: int = int(res.get("gold_delta", 0))
		if gd_val != 0:
			_play_audio_commit("commit.moneybag_pickup", "ev_%s_%d" % [String(active_event.get("id", "ev")), option_idx])
		append_log("【%s】%s" % [String(res["event_title"]), String(res["outcome_desc"])])
		if String(res.get("companion_reaction", "")) != "":
			append_log(String(res["companion_reaction"]))
		road_npc_event_resolved.emit(res)
		state_changed.emit()
	return res


func claim_pending_event_reward(idx: int, direct_consume: bool = false) -> Dictionary:
	if idx < 0 or idx >= pending_event_rewards.size():
		return {"ok": false, "reason": "无效的暂存奖励索引。"}
	var iid := pending_event_rewards[idx]
	if direct_consume:
		var res := InventoryCraftSystem.consume_item_directly(self, iid)
		if bool(res["ok"]):
			res["item_id"] = iid
			res["direct_consume"] = true
			pending_event_rewards.remove_at(idx)
			item_acquired_visual.emit("event_reward", iid, true)
			state_changed.emit()
		return res
	var add_res := bag.try_add_item_strict(iid, -1)
	if bool(add_res["ok"]):
		add_res["item_id"] = iid
		add_res["direct_consume"] = false
		pending_event_rewards.remove_at(idx)
		item_acquired_visual.emit("event_reward", iid, false)
		state_changed.emit()
	return add_res


func discard_pending_event_reward(idx: int) -> void:
	if idx >= 0 and idx < pending_event_rewards.size():
		pending_event_rewards.remove_at(idx)
		_play_audio_commit("commit.item_discard", "ev_%d" % idx)
		state_changed.emit()


func close_life_event() -> void:
	if active_event.is_empty() and phase != Phase.LIFE_EVENT:
		return
	active_event.clear()
	active_event_result.clear()
	pending_event_rewards.clear()
	active_event_bound_companion_id = ""
	if phase == Phase.LIFE_EVENT:
		phase = Phase.WALKING
		_sync_clock_pause_for_phase()
	modal_closed.emit()
	state_changed.emit()


## 3D 世界视野/路标通知：触发 NPC_HINT_RESOURCE / NPC_HINT_TOOL_NODE / NPC_CUE_INTEREST / NPC_CUE_SCENERY
func notify_npc_world_sight(item_id: String = "", scenery_label: String = "", tool_node_id: String = "") -> void:
	if companion == null or phase != Phase.WALKING:
		return
	var ctx: Dictionary = {}
	if item_id != "":
		ctx["nearby_resource_id"] = item_id
		ctx["observable_item_id"] = item_id
		if tool_node_id == "":
			if item_id == "M01" or item_id == "M04":
				ctx["nearby_tool_node"] = "NODE_W"
			elif item_id == "M03" or item_id == "M02":
				ctx["nearby_tool_node"] = "NODE_C"
	if tool_node_id != "":
		ctx["nearby_tool_node"] = tool_node_id
	if scenery_label != "":
		ctx["scenery_label"] = scenery_label
	if ctx.is_empty():
		return
	var cue: Dictionary = npc_director.evaluate_pure_cues(self, ctx)
	if bool(cue.get("triggered", false)):
		emit_npc_behavior_bubble(String(cue.get("kind", "NPC_CUE")), String(cue.get("line", "")), cue)


## 3D 世界路过未拾取物通知：触发 NPC_GATHER_OWN（旅伴顺手自用采集）
func notify_npc_passed_pickup(item_id: String) -> void:
	if companion == null or phase != Phase.WALKING or item_id == "":
		return
	var gather_res: Dictionary = npc_director.try_npc_gather_own(self, item_id)
	if bool(gather_res.get("triggered", false)):
		emit_npc_behavior_bubble("NPC_GATHER_OWN", String(gather_res.get("line", "")), gather_res)


# =========================
# 序列化（v4 含二维行囊布局）
# =========================
func to_save_dict() -> Dictionary:
	return {
		"schema_version": SaveSchema.CURRENT_VERSION,
		"rules_version": rules.rules_version,
		"phase": int(phase),
		"age": age,
		"season_idx": _last_season_idx,
		"standstill_zero_sec": _standstill_zero_sec,
		"walk_speed_tier": walk_speed_tier,
		"year_elapsed_sec": year_elapsed_sec,
		"total_distance_m": total_distance_m,
		"player_name": player_name,
		"player_stats": player_stats.duplicate(true),
		"player_appearance": player_appearance.duplicate(true),
		"survival": survival.duplicate(true),
		"zero_years": zero_years.duplicate(true),
		"gold": gold,
		"bag": bag.to_dict(),
		"warehouse": warehouse.to_dict(),
		"equipment": equipment.duplicate(true),
		"companion": companion.to_dict() if companion != null else null,
		"departed_ids": departed_ids.duplicate(),
		"companion_action_used_this_year": companion_action_used_this_year,
		"interacted_with_companion_this_year": interacted_with_companion_this_year,
		"chatted_with_companion_this_year": chatted_with_companion_this_year,
		"year_end_prompt_shown_this_year": year_end_prompt_shown_this_year,
		"confession_rejected_this_year": confession_rejected_this_year,
		"rescue_attempted": rescue_attempted,
		"pending_rescue_info": pending_rescue_info.duplicate(true),
		"npc_director": npc_director.to_dict(),
		"station_type": station_type,
		"station_rest_used": station_rest_used,
		"station_season_switched": station_season_switched,
		"station_hangout_used": station_hangout_used,
		"station_hangout_id": station_hangout_id,
		"station_hangout_event_done": station_hangout_event_done,
		"station_market_stock": station_market_stock.duplicate(true),
		"station_candidate": station_candidate.to_dict() if station_candidate != null else null,
		"consecutive_campfire_misses": consecutive_campfire_misses,
		"pending_campfire_milestone": pending_campfire_milestone,
		"triggered_town_events": triggered_town_events.duplicate(),
		"pending_town_event": pending_town_event.duplicate(true),
		"childhood_round": childhood_round,
		"childhood_used_ids": childhood_used_ids.duplicate(),
		"childhood_current_choices": childhood_current_choices.duplicate(true),
		"next_event_age": next_event_age,
		"next_road_candidate_age": next_road_candidate_age,
		"pending_road_event_this_year": pending_road_event_this_year,
		"used_event_ids": used_event_ids.duplicate(),
		"active_event": active_event.duplicate(true),
		"active_event_result": active_event_result.duplicate(true),
		"active_event_trigger_progress": active_event_trigger_progress,
		"active_event_expire_progress": active_event_expire_progress,
		"active_event_bound_companion_id": active_event_bound_companion_id,
		"pending_event_rewards": pending_event_rewards.duplicate(),
		"pickup_spawn_timer": pickup_spawn_timer,
		"guarantee_window_years": _guarantee_window_years,
		"spawned_water_in_window": _spawned_water_in_window,
		"spawned_food_in_window": _spawned_food_in_window,
		"early_craft_guarantees_remaining": early_craft_guarantees_remaining.duplicate(),
		"pending_companion_retain": pending_companion_retain.duplicate(true),
		"pending_rescuer": pending_rescuer.to_dict() if pending_rescuer != null else null,
		"ending_data": ending_data.duplicate(true),
		"logs": logs.duplicate(),
	}


func from_save_dict(d: Dictionary) -> void:
	is_loaded_from_save = true
	var prev_time_scale := clock.time_scale
	clock.reset()
	clock.time_scale = prev_time_scale # 修复 P1：读档不丢玩家倍速偏好！

	phase = clampi(int(d.get("phase", Phase.WALKING)), Phase.CHILDHOOD, Phase.ENDED) as Phase
	age = clampi(int(d.get("age", rules.start_age)), rules.start_age, rules.end_age)
	walk_speed_tier = clampi(int(d.get("walk_speed_tier", 1)), 0, GameRulesConfig.WALK_SPEED_TIERS.size() - 1)
	year_elapsed_sec = clampf(float(d.get("year_elapsed_sec", 0.0)), 0.0, rules.seconds_per_year)
	active_event_trigger_progress = float(d.get("active_event_trigger_progress", float(age)))
	active_event_expire_progress = float(d.get("active_event_expire_progress", active_event_trigger_progress + rules.event_window_years))
	active_event_bound_companion_id = String(d.get("active_event_bound_companion_id", ""))
	total_distance_m = maxf(0.0, float(d.get("total_distance_m", 0.0)))
	_last_season_idx = clampi(int(d.get("season_idx", rules.get_season_index(age))), 0, 3)
	_standstill_zero_sec = maxf(0.0, float(d.get("standstill_zero_sec", 0.0)))
	_pending_rescue_from_standstill = false

	player_stats = (d.get("player_stats", {}) as Dictionary).duplicate(true)
	for k in ContentLibrary.PLAYER_STATS:
		if not player_stats.has(k):
			player_stats[k] = 33
	player_appearance = (d.get("player_appearance", {}) as Dictionary).duplicate(true)
	if player_appearance.is_empty():
		player_appearance = ContentLibrary.roll_appearance(rng)
	player_name = String(d.get("player_name", "")).strip_edges()

	gold = maxi(0, int(d.get("gold", rules.start_gold)))
	bag.from_dict(d.get("bag", {}) as Dictionary)
	warehouse.from_dict(d.get("warehouse", {}) as Dictionary)
	equipment = (d.get("equipment", {}) as Dictionary).duplicate(true)
	InventoryCraftSystem.sync_bag_slot_mirror(self)

	var maxv := SurvivalSystem.get_max_values(player_stats, equipment)
	var raw_surv: Dictionary = d.get("survival", {})
	survival = {
		"thirst": clampf(float(raw_surv.get("thirst", maxv["thirst"])), 0.0, float(maxv["thirst"])),
		"hunger": clampf(float(raw_surv.get("hunger", maxv["hunger"])), 0.0, float(maxv["hunger"])),
		"stamina": clampf(float(raw_surv.get("stamina", maxv["stamina"])), 0.0, float(maxv["stamina"])),
		"spirit": clampf(float(raw_surv.get("spirit", maxv["spirit"])), 0.0, float(maxv["spirit"])),
	}
	var raw_zero: Dictionary = d.get("zero_years", {})
	zero_years = {
		"thirst": maxi(0, int(raw_zero.get("thirst", 0))),
		"hunger": maxi(0, int(raw_zero.get("hunger", 0))),
		"stamina": maxi(0, int(raw_zero.get("stamina", 0))),
		"spirit": maxi(0, int(raw_zero.get("spirit", 0))),
	}

	var comp_raw: Variant = d.get("companion", null)
	companion = NpcModel.from_dict(comp_raw) if comp_raw is Dictionary and not (comp_raw as Dictionary).is_empty() else null

	departed_ids.clear()
	for did in (d.get("departed_ids", []) as Array):
		departed_ids.append(String(did))
	companion_action_used_this_year = bool(d.get("companion_action_used_this_year", false))
	interacted_with_companion_this_year = bool(d.get("interacted_with_companion_this_year", false))
	chatted_with_companion_this_year = bool(d.get("chatted_with_companion_this_year", false))
	year_end_prompt_shown_this_year = bool(d.get("year_end_prompt_shown_this_year", false))
	confession_rejected_this_year = bool(d.get("confession_rejected_this_year", false))
	rescue_attempted = bool(d.get("rescue_attempted", false))
	var raw_pri: Variant = d.get("pending_rescue_info", {})
	pending_rescue_info = (raw_pri as Dictionary).duplicate(true) if raw_pri is Dictionary else {}
	_pending_rescue_from_standstill = bool(pending_rescue_info.get("from_standstill", false))
	pending_rescuer = null
	pending_companion_retain.clear()
	var dir_raw: Variant = d.get("npc_director", null)
	if dir_raw is Dictionary and not (dir_raw as Dictionary).is_empty():
		npc_director.from_dict(dir_raw as Dictionary)
	else:
		npc_director.reset()

	station_type = String(d.get("station_type", ""))
	station_rest_used = bool(d.get("station_rest_used", false))
	station_season_switched = bool(d.get("station_season_switched", false))
	station_hangout_used = bool(d.get("station_hangout_used", false))
	station_hangout_id = String(d.get("station_hangout_id", ""))
	station_hangout_event_done = bool(d.get("station_hangout_event_done", false))
	station_market_stock = (d.get("station_market_stock", {}) as Dictionary).duplicate(true)
	var cand_raw: Variant = d.get("station_candidate", null)
	station_candidate = NpcModel.from_dict(cand_raw) if cand_raw is Dictionary and not (cand_raw as Dictionary).is_empty() else null
	consecutive_campfire_misses = maxi(0, int(d.get("consecutive_campfire_misses", 0)))
	pending_campfire_milestone = bool(d.get("pending_campfire_milestone", false))
	triggered_town_events.clear()
	for tid in (d.get("triggered_town_events", []) as Array):
		triggered_town_events.append(String(tid))
	pending_town_event = (d.get("pending_town_event", {}) as Dictionary).duplicate(true)

	childhood_round = clampi(int(d.get("childhood_round", 0)), 0, rules.childhood_rounds)
	childhood_used_ids.clear()
	for cid in (d.get("childhood_used_ids", []) as Array):
		childhood_used_ids.append(String(cid))
	childhood_current_choices.clear()
	for ch in (d.get("childhood_current_choices", []) as Array):
		if ch is Dictionary:
			childhood_current_choices.append(ch.duplicate(true))
	if phase == Phase.CHILDHOOD and childhood_current_choices.is_empty():
		_prepare_childhood_round()

	next_event_age = int(d.get("next_event_age", age + 3))
	next_road_candidate_age = int(d.get("next_road_candidate_age", maxi(16, age + 6)))
	pending_road_event_this_year = bool(d.get("pending_road_event_this_year", false))
	used_event_ids.clear()
	for eid in (d.get("used_event_ids", []) as Array):
		used_event_ids.append(String(eid))
	active_event = (d.get("active_event", {}) as Dictionary).duplicate(true)
	active_event_result = (d.get("active_event_result", {}) as Dictionary).duplicate(true)
	pending_event_rewards.clear()
	for pr in (d.get("pending_event_rewards", []) as Array):
		pending_event_rewards.append(String(pr))
	if active_event_result.is_empty() and not active_event.is_empty() and (not pending_event_rewards.is_empty() or used_event_ids.has(str(active_event.get("id", "")))):
		active_event_result = {"outcome_desc": "本次事件已结算。"}

	pickup_spawn_timer = clampf(float(d.get("pickup_spawn_timer", 0.0)), 0.0, rules.seconds_per_year)
	_guarantee_window_years = clampi(int(d.get("guarantee_window_years", 0)), 0, 1)
	_spawned_water_in_window = bool(d.get("spawned_water_in_window", false))
	_spawned_food_in_window = bool(d.get("spawned_food_in_window", false))
	early_craft_guarantees_remaining.clear()
	for m in (d.get("early_craft_guarantees_remaining", []) as Array):
		early_craft_guarantees_remaining.append(String(m))

	pending_companion_retain = (d.get("pending_companion_retain", {}) as Dictionary).duplicate(true)
	var raw_rescuer: Variant = d.get("pending_rescuer", null)
	pending_rescuer = NpcModel.from_dict(raw_rescuer as Dictionary) if raw_rescuer is Dictionary else null
	ending_data = (d.get("ending_data", {}) as Dictionary).duplicate(true)
	logs.clear()
	for line in (d.get("logs", []) as Array):
		logs.append(String(line))

	_sync_clock_pause_for_phase()
	session_reset.emit()
	season_changed.emit(_last_season_idx, get_season_name())
	companion_visual_changed.emit()
	candidate_visual_changed.emit(station_candidate != null, station_candidate.appearance if station_candidate != null else {})
	if phase == Phase.WALKING and station_candidate != null:
		clock.set_paused("road_candidate", true)
		modal_requested.emit("road_candidate", {"age": age})
		state_changed.emit()
		return
	if not pending_companion_retain.is_empty() and companion != null:
		clock.set_paused("companion_retain", true)
		modal_requested.emit("companion_retain", pending_companion_retain.duplicate(true))
		state_changed.emit()
		return
	if pending_rescuer != null:
		clock.set_paused("death_rescue", true)
		candidate_visual_changed.emit(true, pending_rescuer.appearance)
		modal_requested.emit("rescue_invite", {
			"is_companion_rescue": false,
			"npc_name": pending_rescuer.npc_name,
			"age": pending_rescuer.age,
			"restore_desc": "状态已稳住",
		})
		state_changed.emit()
		return
	match phase:
		Phase.CHILDHOOD:
			modal_requested.emit("childhood", _build_childhood_payload())
		Phase.STATION:
			modal_requested.emit(station_type if station_type != "" else "campfire", {"age": age})
			if not pending_town_event.is_empty():
				modal_requested.emit("town_event", {"event": pending_town_event})
		Phase.LIFE_EVENT:
			if not active_event.is_empty():
				modal_requested.emit("life_event", {"event": active_event})
		Phase.YEAR_END:
			finish_year_end_prompt()
			return
		Phase.ENDED:
			modal_requested.emit("ending", ending_data)
		_:
			if not active_event.is_empty():
				modal_requested.emit("life_event", {"event": active_event})
			else:
				modal_closed.emit()
	state_changed.emit()
