class_name InteractionChoreographer
extends Node3D
## 双人旅伴交互编排与《边境之旅》式拾取演出控制器（严格负责 3D 表现，绝不改写玩法数值）

const COMPANION_ACTION_SPEED: float = 0.5
const COMPANION_ACTION_DURATION_MULT: float = 2.0

var _active_kind: String = ""
var _elapsed: float = 0.0
var _duration: float = 0.0
var _p_start_pos: Vector3 = Vector3.ZERO
var _c_start_pos: Vector3 = Vector3.ZERO
var _p_target_pos: Vector3 = Vector3.ZERO
var _c_target_pos: Vector3 = Vector3.ZERO
var _p_start_yaw: float = 0.0
var _c_start_yaw: float = 0.0
var _p_target_yaw: float = 0.0
var _c_target_yaw: float = 0.0
var _blocks_walk: bool = false

# 持续牵手动态横距平滑插值（0=普通并肩 ±0.46m，1=十指相扣 ±0.268m）
var _hand_hold_blend: float = 0.0
var _flying_props: Array[Dictionary] = []
var _motes: Array[Dictionary] = []

# 路边拾取与拖拽侧身朝向、短暂顿步与 3D 手持入包表现
var _pickup_turn_timer: float = 0.0
var _pickup_turn_dur: float = 1.0
var _pickup_yaw_target: float = 0.0
var _pickup_yaw_cur: float = 0.0
var _pickup_walk_pause_timer: float = 0.0
var _drag_yaw_target: float = 0.0


func is_blocking_walk() -> bool:
	return (_blocks_walk and _active_kind != "") or _pickup_walk_pause_timer > 0.0


func is_active() -> bool:
	return _active_kind != ""


func is_pickup_active() -> bool:
	return _pickup_turn_timer > 0.0 or not _flying_props.is_empty()


func get_player_yaw_offset() -> float:
	return _pickup_yaw_cur


func get_hand_hold_blend() -> float:
	return _hand_hold_blend


func reset() -> void:
	_active_kind = ""
	_elapsed = 0.0
	_duration = 0.0
	_blocks_walk = false
	_hand_hold_blend = 0.0
	_pickup_turn_timer = 0.0
	_pickup_turn_dur = 1.0
	_pickup_yaw_target = 0.0
	_pickup_yaw_cur = 0.0
	_pickup_walk_pause_timer = 0.0
	_drag_yaw_target = 0.0
	for fp in _flying_props:
		var n: Node3D = fp.get("node", null)
		if is_instance_valid(n):
			n.queue_free()
	_flying_props.clear()
	for m in _motes:
		var mn: Node3D = m.get("node", null)
		if is_instance_valid(mn):
			mn.queue_free()
	_motes.clear()


func set_drag_target(player_rig: CharacterRigView, item_world_pos: Vector3, active: bool) -> void:
	if not active or player_rig == null:
		_drag_yaw_target = 0.0
		return
	var local_dir := player_rig.to_local(item_world_pos)
	_drag_yaw_target = clampf(atan2(-local_dir.x, maxf(-local_dir.z, 0.35)) * 0.42, -0.34, 0.34)


func cancel_pickup_proxies(player_rig: CharacterRigView = null) -> void:
	for fp in _flying_props:
		var n: Node3D = fp.get("node", null)
		if is_instance_valid(n):
			n.queue_free()
	_flying_props.clear()
	_pickup_turn_timer = 0.0
	_pickup_yaw_target = 0.0
	_pickup_walk_pause_timer = 0.0
	if player_rig != null and player_rig.is_playing_one_shot():
		player_rig.clear_one_shot()


func cancel_transient_animations(player_rig: CharacterRigView = null, comp_rig: CharacterRigView = null) -> void:
	## 走向篝火等独占过场启动时，立刻清退所有正在播放的交互/拾取动画、飞行道具与光点，防止状态互踩
	_active_kind = ""
	_elapsed = 0.0
	_duration = 0.0
	_blocks_walk = false
	_pickup_turn_timer = 0.0
	_pickup_yaw_target = 0.0
	_pickup_yaw_cur = 0.0
	_pickup_walk_pause_timer = 0.0
	_drag_yaw_target = 0.0
	for fp in _flying_props:
		var n: Node3D = fp.get("node", null)
		if is_instance_valid(n):
			n.queue_free()
	_flying_props.clear()
	for m in _motes:
		var mn: Node3D = m.get("node", null)
		if is_instance_valid(mn):
			mn.queue_free()
	_motes.clear()
	if player_rig != null:
		player_rig.clear_one_shot()
	if comp_rig != null:
		comp_rig.clear_one_shot()


func update_holding_blend(delta: float, is_holding: bool) -> void:
	var target := 1.0 if is_holding else 0.0
	_hand_hold_blend = move_toward(_hand_hold_blend, target, delta * 2.6)


func start_companion_interaction(kind: String, payload: Dictionary, player_rig: CharacterRigView, comp_rig: CharacterRigView) -> void:
	if player_rig == null or comp_rig == null or not comp_rig.visible:
		return
	player_rig.clear_one_shot()
	comp_rig.clear_one_shot()
	var success := bool(payload.get("success", payload.get("agreed", payload.get("accepted", true))))
	var center := (player_rig.global_position + comp_rig.global_position) * 0.5
	var base_yaw := player_rig.rotation.y
	var right_dir := Vector3(cos(base_yaw), 0.0, -sin(base_yaw)).normalized()
	var fwd_dir := Vector3(-sin(base_yaw), 0.0, -cos(base_yaw)).normalized()

	_p_start_pos = player_rig.global_position
	_c_start_pos = comp_rig.global_position
	_p_start_yaw = player_rig.rotation.y
	_c_start_yaw = comp_rig.rotation.y
	_elapsed = 0.0

	match kind:
		"hold_hands":
			if success:
				_active_kind = ""
				_blocks_walk = false
				player_rig.set_expression_smile(0.88, 2.2)
				comp_rig.set_expression_smile(0.90, 2.2)
				_spawn_warm_motes(center + Vector3(0.0, 1.05, 0.0), Color("#FFD888"), 5)
			else:
				_active_kind = "refuse"
				_blocks_walk = false
				var d_hh_ref := comp_rig.play_one_shot("Refuse_Shy", 0.14, 0.15, COMPANION_ACTION_SPEED)
				_duration = maxf(d_hh_ref, 0.95 * COMPANION_ACTION_DURATION_MULT)
				player_rig.set_expression_smile(0.25, _duration)
				_p_target_pos = _p_start_pos
				_c_target_pos = _c_start_pos
				_p_target_yaw = _p_start_yaw
				_c_target_yaw = _c_start_yaw
		"release_hands":
			_active_kind = ""
			_blocks_walk = false
			player_rig.set_expression_smile(0.50, 1.0)
			comp_rig.set_expression_smile(0.50, 1.0)
		"hug":
			if success:
				_active_kind = "hug"
				_blocks_walk = true
				var p_pos := center - right_dir * 0.21
				var c_pos := center + right_dir * 0.21
				p_pos.y = RoadStreamer.get_terrain_height(p_pos.x, p_pos.z)
				c_pos.y = RoadStreamer.get_terrain_height(c_pos.x, c_pos.z)
				_p_target_pos = p_pos
				_c_target_pos = c_pos
				_p_target_yaw = atan2(-right_dir.x, -right_dir.z)
				_c_target_yaw = atan2(right_dir.x, right_dir.z)
				var d1 := player_rig.play_one_shot("Hug_A", 0.20, 0.96, COMPANION_ACTION_SPEED)
				var d2 := comp_rig.play_one_shot("Hug_B", 0.20, 0.96, COMPANION_ACTION_SPEED)
				_duration = maxf(maxf(d1, d2), 1.60 * COMPANION_ACTION_DURATION_MULT)
				_spawn_warm_motes(center + Vector3(0.0, 1.48, 0.0), Color("#FFB996"), 7)
			else:
				_start_refuse(player_rig, comp_rig)
		"pat_head":
			if success:
				_active_kind = "pat_head"
				_blocks_walk = true
				var p_pos := center - right_dir * 0.28
				var c_pos := center + right_dir * 0.28
				p_pos.y = RoadStreamer.get_terrain_height(p_pos.x, p_pos.z)
				c_pos.y = RoadStreamer.get_terrain_height(c_pos.x, c_pos.z)
				_p_target_pos = p_pos
				_c_target_pos = c_pos
				_p_target_yaw = atan2(-right_dir.x, -right_dir.z)
				_c_target_yaw = atan2(right_dir.x, right_dir.z)
				var d1 := player_rig.play_one_shot("PatHead_Give", 0.18, 0.90, COMPANION_ACTION_SPEED)
				var d2 := comp_rig.play_one_shot("PatHead_Recv", 0.18, 0.96, COMPANION_ACTION_SPEED)
				_duration = maxf(maxf(d1, d2), 1.40 * COMPANION_ACTION_DURATION_MULT)
				_spawn_warm_motes(c_pos + Vector3(0.0, 1.72, 0.0), Color("#FFE294"), 6)
			else:
				_start_refuse(player_rig, comp_rig)
		"sit_back":
			if success:
				_active_kind = "sit_back"
				_blocks_walk = true
				var p_pos := center - right_dir * 0.27
				var c_pos := center + right_dir * 0.27
				p_pos.y = RoadStreamer.get_terrain_height(p_pos.x, p_pos.z)
				c_pos.y = RoadStreamer.get_terrain_height(c_pos.x, c_pos.z)
				_p_target_pos = p_pos
				_c_target_pos = c_pos
				# 路边席地坐，篝火长凳继续用 SitBack_Rest。旧骨架保留原动作。
				_p_target_yaw = atan2(right_dir.x, right_dir.z)
				_c_target_yaw = atan2(-right_dir.x, -right_dir.z)
				var clip := "SitBack_Rest"
				if player_rig.anim_player != null and comp_rig.anim_player != null \
						and player_rig.anim_player.has_animation("SitGround_Rest") and comp_rig.anim_player.has_animation("SitGround_Rest"):
					clip = "SitGround_Rest"
				var d1 := player_rig.play_one_shot(clip, 0.22, 0.85, COMPANION_ACTION_SPEED)
				var d2 := comp_rig.play_one_shot(clip, 0.22, 0.88, COMPANION_ACTION_SPEED)
				_duration = maxf(maxf(d1, d2), 2.50 * COMPANION_ACTION_DURATION_MULT)
				_spawn_warm_motes(center + Vector3(0.0, 1.15, 0.0), Color("#E6F2B8"), 5)
			else:
				_start_refuse(player_rig, comp_rig)
		"chat":
			_active_kind = "chat"
			_blocks_walk = false
			_p_target_pos = _p_start_pos
			_c_target_pos = _c_start_pos
			_p_target_yaw = _p_start_yaw - 0.34
			_c_target_yaw = _c_start_yaw + 0.34
			var d1 := player_rig.play_one_shot("Chat_Talk", 0.18, 0.78, COMPANION_ACTION_SPEED)
			var d2 := comp_rig.play_one_shot("Chat_Talk", 0.22, 0.80, 0.94 * COMPANION_ACTION_SPEED)
			player_rig.face_chat_partner(true)
			comp_rig.face_chat_partner(false)
			_duration = maxf(maxf(d1, d2), 1.30 * COMPANION_ACTION_DURATION_MULT)
		"gift":
			_active_kind = "gift"
			_blocks_walk = true
			var p_pos := center - right_dir * 0.38
			var c_pos := center + right_dir * 0.38
			p_pos.y = RoadStreamer.get_terrain_height(p_pos.x, p_pos.z)
			c_pos.y = RoadStreamer.get_terrain_height(c_pos.x, c_pos.z)
			_p_target_pos = p_pos
			_c_target_pos = c_pos
			_p_target_yaw = atan2(-right_dir.x, -right_dir.z)
			_c_target_yaw = atan2(right_dir.x, right_dir.z)
			var d1 := player_rig.play_one_shot("Give_Item", 0.16, 0.85, COMPANION_ACTION_SPEED)
			var d2 := comp_rig.play_one_shot("Recv_Item", 0.16, 0.92, COMPANION_ACTION_SPEED)
			_duration = maxf(maxf(d1, d2), 1.10 * COMPANION_ACTION_DURATION_MULT)
			_spawn_warm_motes(center + Vector3(0.0, 1.22, 0.0), Color("#FFE294"), 5)
		"take_item":
			_active_kind = "take_item"
			_blocks_walk = true
			var p_pos := center - right_dir * 0.38
			var c_pos := center + right_dir * 0.38
			p_pos.y = RoadStreamer.get_terrain_height(p_pos.x, p_pos.z)
			c_pos.y = RoadStreamer.get_terrain_height(c_pos.x, c_pos.z)
			_p_target_pos = p_pos
			_c_target_pos = c_pos
			_p_target_yaw = atan2(-right_dir.x, -right_dir.z)
			_c_target_yaw = atan2(right_dir.x, right_dir.z)
			if success:
				var d1 := comp_rig.play_one_shot("Give_Item", 0.16, 0.82, COMPANION_ACTION_SPEED)
				var d2 := player_rig.play_one_shot("Recv_Item", 0.16, 0.85, COMPANION_ACTION_SPEED)
				_duration = maxf(maxf(d1, d2), 1.10 * COMPANION_ACTION_DURATION_MULT)
			else:
				var d_tk_ref := comp_rig.play_one_shot("Refuse_Shy", 0.16, 0.15, COMPANION_ACTION_SPEED)
				_duration = maxf(d_tk_ref, 0.95 * COMPANION_ACTION_DURATION_MULT)
		"confess":
			_active_kind = "confess"
			_blocks_walk = true
			var p_pos := center - right_dir * 0.34
			var c_pos := center + right_dir * 0.34
			p_pos.y = RoadStreamer.get_terrain_height(p_pos.x, p_pos.z)
			c_pos.y = RoadStreamer.get_terrain_height(c_pos.x, c_pos.z)
			_p_target_pos = p_pos
			_c_target_pos = c_pos
			_p_target_yaw = atan2(-right_dir.x, -right_dir.z)
			_c_target_yaw = atan2(right_dir.x, right_dir.z)
			var d1 := player_rig.play_one_shot("Confess_Ask", 0.18, 0.85, COMPANION_ACTION_SPEED)
			var d2 := comp_rig.play_one_shot("Hug_B" if success else "Refuse_Shy", 0.22, 0.98 if success else 0.15, COMPANION_ACTION_SPEED)
			_duration = maxf(maxf(d1, d2), 1.60 * COMPANION_ACTION_DURATION_MULT)
			if success:
				_spawn_warm_motes(center + Vector3(0.0, 1.55, 0.0), Color("#FFAE94"), 10)
		"farewell":
			_active_kind = "farewell"
			_blocks_walk = false
			var d_wave := player_rig.play_one_shot("Wave_Greet", 0.16, 0.35, COMPANION_ACTION_SPEED)
			_duration = maxf(d_wave, 1.05 * COMPANION_ACTION_DURATION_MULT)
			_p_target_pos = _p_start_pos + fwd_dir * 0.0
			_c_target_pos = _c_start_pos
			_p_target_yaw = _p_start_yaw
			_c_target_yaw = _c_start_yaw


func _start_refuse(player_rig: CharacterRigView, comp_rig: CharacterRigView) -> void:
	_active_kind = "refuse"
	_blocks_walk = true
	_p_target_pos = _p_start_pos
	_c_target_pos = _c_start_pos
	_p_target_yaw = _p_start_yaw
	_c_target_yaw = _c_start_yaw
	var d_ref := comp_rig.play_one_shot("Refuse_Shy", 0.14, 0.15, COMPANION_ACTION_SPEED)
	_duration = maxf(d_ref, 0.95 * COMPANION_ACTION_DURATION_MULT)
	player_rig.set_expression_smile(0.20, _duration)


func play_pickup_motion(player_rig: CharacterRigView, item_world_pos: Vector3, item_id: String, direct_consume: bool, registry: AssetRegistry, cargo_ids: Array = [], is_holding_hands: bool = false) -> void:
	## 路边拾取演出：短暂驻足停步 + 侧身伸手捞起 + 3D 代理实模随手骨入包；牵手时用空闲左手拾取并由旅伴原地拉手等待
	if player_rig == null:
		return
	var local_dir := player_rig.to_local(item_world_pos)
	var is_right := false if is_holding_hands else (local_dir.x >= -0.05)
	var clip := "Eat_Drink" if direct_consume else ("Pickup_R" if is_right else "Pickup_L")
	var dur := player_rig.play_one_shot(clip, 0.12, 0.84 if direct_consume else 0.70, 1.0)
	if dur <= 0.01:
		dur = 1.0

	# 拾取期间停住脚步不滑步位移；牵手时限制侧身角度以免拉扯旅伴手臂
	_pickup_yaw_target = clampf(atan2(-local_dir.x, maxf(-local_dir.z, 0.35)) * 0.65, -0.58, 0.58)
	if is_holding_hands:
		_pickup_yaw_target = clampf(_pickup_yaw_target, -0.20, 0.36)
	elif absf(_pickup_yaw_target) < 0.22:
		_pickup_yaw_target = -0.32 if is_right else 0.32
	_pickup_turn_dur = maxf(dur, 0.96)
	_pickup_turn_timer = _pickup_turn_dur
	_pickup_walk_pause_timer = clampf(dur * 0.88, 0.68, 1.15)

	if registry == null:
		return
	var fly_ids: Array[String] = []
	for cid in cargo_ids:
		var s := String(cid)
		if s != "" and fly_ids.size() < 4:
			fly_ids.append(s)
	if fly_ids.is_empty():
		fly_ids.append(item_id)

	# 地面起手闪光反馈，清晰标示拾取起点
	_spawn_warm_motes(item_world_pos + Vector3(0.0, 0.18, 0.0), Color("#FFE9A8"), 4)

	for i in range(fly_ids.size()):
		var fid := fly_ids[i]
		var proxy := registry.instantiate_pickup(fid, Color(0.86, 0.68, 0.36))
		if proxy == null:
			continue
		var spread := Vector3((float(i) - float(fly_ids.size() - 1) * 0.5) * 0.14, 0.0, 0.0)
		var start_p := item_world_pos + spread
		proxy.position = start_p
		proxy.scale = Vector3.ONE * 0.96
		add_child(proxy)
		_flying_props.append({
			"node": proxy,
			"rig": player_rig,
			"start": start_p,
			"is_right": is_right,
			"direct_eat": direct_consume,
			"mode": "eat" if direct_consume else "roadside",
			"delay": float(i) * 0.10,
			"t": 0.0,
			"dur": 0.92 if not direct_consume else 0.78,
			"motes_done": false,
		})


func play_item_acquired_motion(player_rig: CharacterRigView, kind: String, item_id: String, direct_consume: bool, registry: AssetRegistry) -> void:
	## 购买 / 手作 / 事件领奖 / 包内服用等所有“获得/享用物品”途径的 3D 动作与实模入包演出
	if player_rig == null:
		return
	if _active_kind != "" and _blocks_walk:
		# 双人驻足交互（送礼/拿取等）已在播放主演出时不强行打断
		return
	var clip := "Eat_Drink" if direct_consume else "Recv_Item"
	var dur := player_rig.play_one_shot(clip, 0.14, 0.85 if direct_consume else 0.80, 1.0)
	if dur <= 0.01:
		dur = 1.0
	_pickup_yaw_target = -0.22 if not direct_consume else -0.14
	_pickup_turn_dur = maxf(dur, 0.95)
	_pickup_turn_timer = _pickup_turn_dur

	if registry == null or item_id == "":
		return
	var proxy := registry.instantiate_pickup(item_id, Color(0.88, 0.72, 0.38))
	if proxy == null:
		return
	var start_p := player_rig.to_global(Vector3(0.18, 1.08, -0.58))
	proxy.position = start_p
	proxy.scale = Vector3.ONE * 0.72
	add_child(proxy)
	_flying_props.append({
		"node": proxy,
		"rig": player_rig,
		"start": start_p,
		"is_right": true,
		"direct_eat": direct_consume,
		"mode": "eat" if direct_consume else "acquire",
		"delay": 0.0,
		"t": 0.0,
		"dur": 0.88 if not direct_consume else 0.76,
		"motes_done": false,
	})


func update(delta: float, player_rig: CharacterRigView, comp_rig: CharacterRigView) -> bool:
	## 返回 true 表示本帧由编排器接管双人空间站位（驻足拥抱/摸头/背靠背/赠礼/表白）
	_update_flying_props(delta)
	_update_motes(delta)

	if _pickup_walk_pause_timer > 0.0:
		_pickup_walk_pause_timer = maxf(0.0, _pickup_walk_pause_timer - delta)
	if _pickup_turn_timer > 0.0:
		_pickup_turn_timer = maxf(0.0, _pickup_turn_timer - delta)
		var prog := 1.0 - (_pickup_turn_timer / maxf(_pickup_turn_dur, 0.01))
		var env := smoothstep(0.0, 0.22, prog) * (1.0 - smoothstep(0.76, 1.0, prog))
		var desired := _pickup_yaw_target * env
		_pickup_yaw_cur = lerpf(_pickup_yaw_cur, desired, clampf(delta * 14.0, 0.0, 1.0))
	else:
		_pickup_yaw_cur = lerpf(_pickup_yaw_cur, _drag_yaw_target, clampf(delta * 9.0, 0.0, 1.0))

	if _active_kind == "":
		return false
	_elapsed += delta
	if _elapsed >= _duration:
		_active_kind = ""
		_blocks_walk = false
		return false

	if not _blocks_walk:
		return false

	if player_rig == null or comp_rig == null:
		return false

	var u := clampf(_elapsed / maxf(_duration, 0.01), 0.0, 1.0)
	var w := 1.0
	if u < 0.18:
		w = smoothstep(0.0, 0.18, u)
	elif u > 0.82:
		w = 1.0 - smoothstep(0.82, 1.0, u)

	player_rig.position = _p_start_pos.lerp(_p_target_pos, w)
	comp_rig.position = _c_start_pos.lerp(_c_target_pos, w)
	player_rig.rotation.y = lerp_angle(_p_start_yaw, _p_target_yaw, w)
	comp_rig.rotation.y = lerp_angle(_c_start_yaw, _c_target_yaw, w)
	return true


func _update_flying_props(delta: float) -> void:
	for i in range(_flying_props.size() - 1, -1, -1):
		var fp: Dictionary = _flying_props[i]
		var n: Node3D = fp["node"]
		var rig: CharacterRigView = fp["rig"]
		if not is_instance_valid(n) or not is_instance_valid(rig):
			_flying_props.remove_at(i)
			continue
		var rem_delay := float(fp.get("delay", 0.0))
		if rem_delay > 0.0:
			fp["delay"] = rem_delay - delta
			continue
		fp["t"] = float(fp["t"]) + delta
		var u := clampf(float(fp["t"]) / maxf(float(fp["dur"]), 0.05), 0.0, 1.0)
		var is_right := bool(fp["is_right"])
		var mode := String(fp.get("mode", "roadside"))
		var hand_p := rig.get_hand_world_pos(is_right)
		var pack_p := rig.get_backpack_mouth_world_pos()
		var mouth_p := rig.get_mouth_world_pos()
		var p0: Vector3 = fp["start"]
		var pos: Vector3

		if mode == "eat":
			if u < 0.34:
				var t1 := smoothstep(0.0, 0.34, u)
				pos = p0.lerp(hand_p, t1) + Vector3(0.0, sin(t1 * PI) * 0.22, 0.0)
				n.scale = Vector3.ONE * lerpf(0.92, 0.68, t1)
			elif u < 0.78:
				var t2 := smoothstep(0.34, 0.78, u)
				pos = hand_p.lerp(mouth_p, t2 * 0.65)
				n.scale = Vector3.ONE * lerpf(0.68, 0.48, t2)
			else:
				var t3 := smoothstep(0.78, 1.0, u)
				pos = hand_p.lerp(mouth_p, 0.65 + t3 * 0.35)
				n.scale = Vector3.ONE * lerpf(0.48, 0.10, t3)
			if u >= 0.85 and not bool(fp.get("motes_done", false)):
				fp["motes_done"] = true
				_spawn_warm_motes(mouth_p, Color("#FFE294"), 5)
		else:
			# Phase 1 (0.00..0.28): 从路边/身前轻跃入正在探出的手掌
			# Phase 2 (0.28..0.74): 稳稳随真实手骨挥向体侧高举并甩过肩头（后方视角清晰可见！）
			# Phase 3 (0.74..1.00): 脱手沿优雅抛物线落入背包口 + 背包 Q 弹反馈 + 暖金星光！
			if u < 0.28:
				var t1 := smoothstep(0.0, 0.28, u)
				pos = p0.lerp(hand_p, t1) + Vector3(0.0, sin(t1 * PI) * 0.16, 0.0)
				n.scale = Vector3.ONE * lerpf(0.96 if mode == "roadside" else 0.72, 0.82, t1)
			elif u < 0.74:
				pos = hand_p
				n.scale = Vector3.ONE * 0.82
			else:
				var t3 := smoothstep(0.74, 1.0, u)
				pos = hand_p.lerp(pack_p, t3) + Vector3(0.0, sin(t3 * PI) * 0.22, 0.0)
				n.scale = Vector3.ONE * lerpf(0.82, 0.16, t3)
			if u >= 0.90 and not bool(fp.get("motes_done", false)):
				fp["motes_done"] = true
				rig.trigger_pack_bounce(0.16)
				_spawn_warm_motes(pack_p, Color("#FFE288"), 6)

		n.position = pos
		n.rotation.y += delta * 4.4
		if u >= 1.0:
			n.queue_free()
			_flying_props.remove_at(i)


func _spawn_warm_motes(origin: Vector3, col: Color, count: int) -> void:
	for i in range(count):
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.032
		sm.height = 0.064
		sm.radial_segments = 8
		sm.rings = 4
		mi.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = col
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ang := float(i) * TAU / float(maxi(1, count))
		mi.position = origin + Vector3(cos(ang) * 0.18, randf_range(-0.06, 0.08), sin(ang) * 0.18)
		add_child(mi)
		_motes.append({
			"node": mi,
			"mat": mat,
			"vel": Vector3(cos(ang) * 0.22, randf_range(0.55, 0.85), sin(ang) * 0.22),
			"t": 0.0,
			"dur": randf_range(0.95, 1.35),
		})


func _update_motes(delta: float) -> void:
	for i in range(_motes.size() - 1, -1, -1):
		var m: Dictionary = _motes[i]
		var n: Node3D = m["node"]
		if not is_instance_valid(n):
			_motes.remove_at(i)
			continue
		m["t"] = float(m["t"]) + delta
		var u := clampf(float(m["t"]) / float(m["dur"]), 0.0, 1.0)
		n.position += (m["vel"] as Vector3) * delta
		n.scale = Vector3.ONE * (1.0 - u * 0.75)
		var mat: StandardMaterial3D = m["mat"]
		mat.albedo_color.a = 1.0 - u
		if u >= 1.0:
			n.queue_free()
			_motes.remove_at(i)
