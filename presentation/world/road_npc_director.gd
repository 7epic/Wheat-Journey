class_name RoadNpcDirector
extends Node3D
## 3D 偶遇 NPC 导演：遇上路途陌生人/站点候选人/告别旅伴时，让真实 3D 人物从前方迎面或身后追上平滑淡入，交互完毕后挥手走远淡出！

signal encounter_npc_arrived(kind: String)

const NPC_KEYWORDS: Array[String] = [
	"旅人", "行人", "路人", "摊主", "失主", "陌生人", "挑担", "老人", "老者", "长者",
	"商", "货郎", "匠", "少年", "女孩", "少女", "妇人", "农夫", "樵夫", "猎户", "车夫",
	"学徒", "书生", "游吟", "画师", "艺人", "有人", "对方", "主人", "保管人", "牧羊", "夫妇",
]

var registry: AssetRegistry
var active_rig: CharacterRigView = null
var active_kind: String = "" # "life_event" | "station_candidate"
var active_name: String = ""
var _state: String = "" # "approaching" | "conversing"
var _approach_from_ahead: bool = true
var _z_cur: float = 0.0
var _z_target: float = 0.0
var _lat_cur: float = 0.95
var _lat_target: float = 0.95
var _fade_t: float = 0.0
var _player_pos_ref: Vector3 = Vector3.ZERO
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# 正在告别走远并平滑淡出的 3D NPC 队列（含路途告别、站点婉拒、旅伴离队！）
var _departing: Array[Dictionary] = []


func setup(p_registry: AssetRegistry) -> void:
	registry = p_registry
	_rng.seed = 20261226


func reset() -> void:
	clear_active_immediately()
	for d in _departing:
		var r: Node3D = d.get("rig", null)
		if is_instance_valid(r):
			r.queue_free()
	_departing.clear()


func has_active_npc() -> bool:
	return active_rig != null and is_instance_valid(active_rig)


func is_active_npc_ready() -> bool:
	return has_active_npc() and _state == "conversing"


func get_active_bubble_world_pos() -> Vector3:
	if has_active_npc():
		return active_rig.get_bubble_anchor_world_pos()
	return _player_pos_ref + Vector3(0.75, 1.85, -1.6)


func is_screen_point_hit_active(cam: Camera3D, screen_pos: Vector2) -> bool:
	if not has_active_npc():
		return false
	return active_rig.is_screen_point_hit(cam, screen_pos, 22.0)


static func is_npc_life_event(ev: Dictionary) -> bool:
	return not ev.is_empty()


func spawn_life_event_npc(ev: Dictionary, travel_z: float, player_pos: Vector3) -> bool:
	## 所有路遇旅人事件一律生成新版 P2 V2 73 骨 3D 旅人从前方视野内迎面走来，杜绝“只有对话框没有人”
	clear_active_immediately()
	if registry == null or ev.is_empty():
		return false

	_player_pos_ref = player_pos
	var seed_hash := String(ev.get("id", "G01")).hash()
	_rng.seed = abs(seed_hash) + int(absf(travel_z) * 10.0)

	var txt := String(ev.get("title", "")) + " " + String(ev.get("desc", ""))
	var is_elder := txt.contains("老") or txt.contains("长者")
	var is_female := txt.contains("女") or txt.contains("妇") or (not txt.contains("他") and _rng.randf() < 0.45)
	var age := _rng.randi_range(58, 70) if is_elder else _rng.randi_range(19, 44)
	var btype := (3 + _rng.randi_range(0, 2)) if is_female else _rng.randi_range(0, 2)
	var outfit := 14 if (txt.contains("摊") or txt.contains("商") or txt.contains("货")) else _rng.randi_range(0, 19)
	var face_id := (_rng.randi_range(0, 9) * 2 + 1) if is_female else (_rng.randi_range(0, 9) * 2)
	var app := {
		"gender": 1 if is_female else 0,
		"body_type": btype,
		"face_id": face_id,
		"hair_id": _rng.randi_range(0, 9),
		"outfit_id": outfit,
	}

	var rig := CharacterRigView.new()
	rig.name = "EncounterNpcRig"
	add_child(rig)
	rig.build_from_appearance(registry, app, age, true, 1 if is_female else 0)
	var bag_id := "basket" if (txt.contains("挑担") or txt.contains("农") or is_female) else ("satchel" if outfit in [0, 14, 19] else "E10")
	rig.apply_equipment_visuals({"bag": {"item_id": bag_id, "durability": 18}})

	_approach_from_ahead = true
	_z_cur = travel_z - 9.2
	_z_target = travel_z - 1.85
	_lat_cur = 1.05
	_lat_target = 0.72
	_fade_t = 0.25
	_state = "approaching"
	active_rig = rig
	active_kind = "life_event"
	active_name = _guess_event_npc_label(txt)

	_place_rig_on_road(rig, _z_cur, _lat_cur, 0.0)
	rig.set_fade_alpha(0.25)
	rig.animate_walk_locked(true, 1.35)
	return true


func spawn_station_candidate_npc(candidate: NpcModel, travel_z: float, player_pos: Vector3) -> void:
	## 篝火/城镇候选旅人：不再瞬间瞬移出现，而是从营地/路旁缓步走近并平滑淡入！
	clear_active_immediately()
	if registry == null or candidate == null:
		return

	_player_pos_ref = player_pos
	var rig := CharacterRigView.new()
	rig.name = "StationCandidateRig"
	add_child(rig)
	var is_f := int(candidate.appearance.get("body_type", 1)) >= 3
	rig.build_from_appearance(registry, candidate.appearance, candidate.age, true, 1 if is_f else 0)

	_approach_from_ahead = true
	_z_cur = travel_z - 13.5
	_z_target = travel_z - 3.05
	_lat_cur = 2.60
	_lat_target = 1.15
	_fade_t = 0.0
	_state = "approaching"
	active_rig = rig
	active_kind = "station_candidate"
	active_name = candidate.npc_name

	_place_rig_on_road(rig, _z_cur, _lat_cur, 0.0)
	rig.set_fade_alpha(0.0)
	rig.animate_walk_locked(true, 1.18)


func play_active_reaction(positive: bool, gave_item: bool = false) -> void:
	if not has_active_npc():
		return
	if gave_item:
		active_rig.play_one_shot("Give_Item", 0.14, 0.88)
		active_rig.show_good_emote("good_sparkle", 2.5)
	elif positive:
		active_rig.play_one_shot("Wave_Greet", 0.14, 0.90)
		active_rig.show_good_emote("good_happy", 2.5)
	else:
		active_rig.play_one_shot("Refuse_Shy", 0.14, 0.20)
		active_rig.show_bad_emote("bad_cloud", 2.5)


func show_active_emote(emote_id: String, duration: float = 2.4) -> void:
	if has_active_npc():
		active_rig.show_emote(emote_id, duration)


func dismiss_active_with_fade(walk_ahead: bool = true) -> void:
	## 让当前 3D 偶遇 NPC 挥手后转身继续前行或向后离去，平滑淡出消失！
	if not has_active_npc():
		active_rig = null
		active_kind = ""
		_state = ""
		return
	var rig := active_rig
	active_rig = null
	active_kind = ""
	active_name = ""
	_state = ""

	var dir_z := -1.0 if walk_ahead else 1.0
	rig.play_one_shot("Wave_Greet", 0.14, 0.72)
	_departing.append({
		"rig": rig,
		"z": _z_cur,
		"lat": _lat_cur,
		"dir_z": dir_z,
		"wave_wait": 0.55,
		"t": 0.0,
		"dur": 3.60,
	})


func spawn_departing_companion(appearance: Dictionary, age: int, start_pos: Vector3, start_z: float) -> void:
	## 旅伴告别/离队：原地挥手后沿着路缓步走远并淡出，绝不瞬间消失！
	if registry == null or appearance.is_empty():
		return
	var rig := CharacterRigView.new()
	rig.name = "DepartingCompanionRig"
	add_child(rig)
	var is_f := int(appearance.get("body_type", 1)) >= 3
	rig.build_from_appearance(registry, appearance, age, true, 1 if is_f else 0)
	rig.position = start_pos
	rig.rotation.y = PI
	rig.set_fade_alpha(1.0)
	rig.play_one_shot("Wave_Greet", 0.14, 0.40, InteractionChoreographer.COMPANION_ACTION_SPEED)
	var lat := start_pos.x - RoadStreamer.get_road_x(start_z)
	_departing.append({
		"rig": rig,
		"z": start_z,
		"lat": lat,
		"dir_z": 1.0, # 向来路方向渐行渐远淡出
		"wave_wait": 0.85 * InteractionChoreographer.COMPANION_ACTION_DURATION_MULT,
		"t": 0.0,
		"dur": 4.20,
	})


func clear_active_immediately() -> void:
	if is_instance_valid(active_rig):
		active_rig.queue_free()
	active_rig = null
	active_kind = ""
	active_name = ""
	_state = ""


func update(delta: float, player_pos: Vector3) -> void:
	_player_pos_ref = player_pos
	if has_active_npc():
		if _state == "approaching":
			var spd := 3.25 if _approach_from_ahead else 2.85
			_z_cur = move_toward(_z_cur, _z_target, spd * delta)
			_lat_cur = move_toward(_lat_cur, _lat_target, 0.85 * delta)
			_fade_t = minf(_fade_t + delta / 1.25, 1.0)
			active_rig.set_fade_alpha(smoothstep(0.0, 1.0, _fade_t))
			var move_yaw := _road_heading_yaw(_z_cur, 1.0 if _approach_from_ahead else -1.0)
			_place_rig_on_road(active_rig, _z_cur, _lat_cur, move_yaw)
			active_rig.animate_walk_locked(true, 1.32)

			if absf(_z_cur - _z_target) < 0.08:
				_state = "conversing"
				var to_p := player_pos - active_rig.global_position
				var face_yaw := atan2(-to_p.x, -to_p.z)
				active_rig.rotation.y = face_yaw
				active_rig.play_one_shot("Wave_Greet", 0.18, 0.85)
				encounter_npc_arrived.emit(active_kind)
		else:
			# 若到达时淡入尚未完全结束，继续平滑补完，避免瞬间跳到不透明
			if _fade_t < 1.0:
				_fade_t = minf(_fade_t + delta / 3.20, 1.0)
				active_rig.set_fade_alpha(smoothstep(0.0, 1.0, _fade_t))
			# 交谈期间微微面向玩家，自然呼吸待机
			var to_p := player_pos - active_rig.global_position
			var face_yaw := atan2(-to_p.x, -to_p.z)
			active_rig.rotation.y = lerp_angle(active_rig.rotation.y, face_yaw, clampf(delta * 5.0, 0.0, 1.0))
			active_rig.animate_walk_locked(false, 0.0)

	# 更新所有正在走远淡出的 NPC
	for i in range(_departing.size() - 1, -1, -1):
		var d: Dictionary = _departing[i]
		var rig: CharacterRigView = d.get("rig", null)
		if not is_instance_valid(rig):
			_departing.remove_at(i)
			continue
		var wait_t := float(d["wave_wait"])
		if wait_t > 0.0:
			d["wave_wait"] = wait_t - delta
			continue
		d["t"] = float(d["t"]) + delta
		var u := clampf(float(d["t"]) / float(d["dur"]), 0.0, 1.0)
		var dir_z := float(d["dir_z"])
		d["z"] = float(d["z"]) + dir_z * 2.15 * delta
		d["lat"] = lerpf(float(d["lat"]), 1.25, delta * 0.6)
		var yaw := _road_heading_yaw(float(d["z"]), dir_z)
		_place_rig_on_road(rig, float(d["z"]), float(d["lat"]), yaw)
		rig.animate_walk_locked(true, 1.25)
		rig.set_fade_alpha(1.0 - smoothstep(0.08, 1.0, u))
		if u >= 1.0:
			rig.queue_free()
			_departing.remove_at(i)


func _road_heading_yaw(z_pos: float, dir_z: float) -> float:
	var tang := RoadStreamer.get_road_tangent(z_pos)
	# Road tangent points toward -Z (forward along trail); flip when walking toward +Z!
	var v := tang if dir_z < 0.0 else -tang
	return atan2(-v.x, -v.z)


func _place_rig_on_road(rig: CharacterRigView, z_pos: float, lat: float, yaw: float) -> void:
	var rx := RoadStreamer.get_road_x(z_pos) + lat
	var ry := RoadStreamer.get_terrain_height(rx, z_pos)
	rig.position = Vector3(rx, ry, z_pos)
	rig.rotation = Vector3(0.0, yaw, 0.0)


func _guess_event_npc_label(txt: String) -> String:
	if txt.contains("摊主") or txt.contains("小摊") or txt.contains("试吃"):
		return "路边摊主"
	if txt.contains("货车") or txt.contains("商") or txt.contains("货郎"):
		return "行商旅人"
	if txt.contains("老") or txt.contains("长者"):
		return "沿途长者"
	if txt.contains("挑担"):
		return "挑担行人"
	if txt.contains("争执"):
		return "争论的旅人"
	return "路遇旅人"
