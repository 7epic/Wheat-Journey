class_name TrailWorld
extends Node3D
## V1.3 3D 旅途世界协调器（串联起伏道路、73 骨手绘角色、20 组双人交互/拾取动画、前后淡入淡出偶遇 NPC、3D 点击选人与镜头）

signal pickup_requested(item_id: String, node: Node3D, direct_consume: bool, planar_angle_deg: int)
signal pickup_hover_changed(item_name: String)
signal companion_clicked()
signal encounter_npc_clicked(kind: String)
signal campfire_clicked()
signal campfire_arrived()
signal character_hover_changed(hint_text: String)

enum WorldMode {
	GAMEPLAY = 0,
	MENU_ATTRACT = 1,
	CHARACTER_CREATE = 2,
}

const VISUAL_WALK_SPEED_MPS: float = 1.1625
const ATTRACT_WALK_SPEED_MPS: float = 1.05

var session: JourneySession
var registry: AssetRegistry
var road_streamer: RoadStreamer
var pickup_ctrl: PickupController
var camera_rig: CameraRig
var choreographer: InteractionChoreographer
var npc_director: RoadNpcDirector

var player_rig: CharacterRigView
var companion_rig: CharacterRigView

var world_mode: WorldMode = WorldMode.GAMEPLAY
var visual_z: float = 0.0
var _attract_z: float = 0.0
var _attract_time: float = 0.0
var _creation_yaw_offset: float = 0.0
var _last_comp_id: String = ""
var _last_pickup_pos: Vector3 = Vector3.ZERO
var _suppress_next_pickup_visual: bool = false
var _next_campfire_z: float = -18.0
var _campfire_approaching: bool = false
var _campfire_turning: bool = false
var _campfire_seated: bool = false
var _campfire_fire_pos: Vector3 = Vector3.ZERO
var _campfire_target_pos: Vector3 = Vector3.ZERO
var _campfire_comp_target_pos: Vector3 = Vector3.ZERO
var _camera: Camera3D
var _has_character_hover: bool = false
var _pencil_post_quad: MeshInstance3D = null
var _pencil_post_mat: ShaderMaterial = null
var _last_pickup_emote: String = ""
var _last_scenery_check_z: float = 0.0


func setup(p_session: JourneySession, p_camera: Camera3D, p_sun: DirectionalLight3D, p_env: WorldEnvironment) -> void:
	session = p_session
	_camera = p_camera
	registry = AssetRegistry.new()

	road_streamer = RoadStreamer.new()
	road_streamer.name = "RoadStreamer"
	add_child(road_streamer)
	road_streamer.setup(registry, p_sun, p_env)
	_mount_pencil_postprocess(p_camera)
	var painted_light := preload("res://presentation/rendering/painted_light.gd").new()
	add_child(painted_light)
	painted_light.setup(road_streamer)

	pickup_ctrl = PickupController.new()
	pickup_ctrl.name = "PickupController"
	add_child(pickup_ctrl)
	pickup_ctrl.setup(registry, p_camera)
	pickup_ctrl.pickup_requested.connect(func(id: String, n: Node3D, direct: bool, planar_deg: int):
		if is_instance_valid(n):
			_last_pickup_pos = n.global_position
		pickup_requested.emit(id, n, direct, planar_deg)
	)
	pickup_ctrl.hover_changed.connect(func(nm: String): pickup_hover_changed.emit(nm))
	pickup_ctrl.pickup_sighted.connect(func(item_id: String):
		if session != null:
			session.notify_npc_world_sight(item_id)
	)
	pickup_ctrl.pickup_passed.connect(func(item_id: String):
		if session != null:
			session.notify_npc_passed_pickup(item_id)
	)
	pickup_ctrl.drag_state_changed.connect(func(dragging: bool):
		if session != null:
			session.set_drag_paused(dragging)
		if choreographer != null and player_rig != null:
			if dragging and not pickup_ctrl.dragged_pickup.is_empty():
				choreographer.set_drag_target(player_rig, pickup_ctrl.dragged_pickup.get("origin", player_rig.global_position), true)
			else:
				choreographer.set_drag_target(player_rig, Vector3.ZERO, false)
	)

	choreographer = InteractionChoreographer.new()
	choreographer.name = "InteractionChoreographer"
	add_child(choreographer)

	npc_director = RoadNpcDirector.new()
	npc_director.name = "RoadNpcDirector"
	add_child(npc_director)
	npc_director.setup(registry)

	camera_rig = CameraRig.new()
	camera_rig.setup(p_camera)

	player_rig = CharacterRigView.new()
	player_rig.name = "PlayerRig"
	add_child(player_rig)

	companion_rig = CharacterRigView.new()
	companion_rig.name = "CompanionRig"
	add_child(companion_rig)
	companion_rig.visible = false

	session.session_reset.connect(reset_world)
	session.season_changed.connect(func(s_idx: int, _s_name: String):
		road_streamer.apply_season(s_idx)
		if session != null:
			road_streamer.apply_life_stage(session.age)
		sync_characters_appearance()
	)
	session.pickup_spawn_requested.connect(func(item_id: String, is_guaranteed: bool):
		pickup_ctrl.is_winter = (session.get_season_index() == 3)
		pickup_ctrl.spawn_pickup(item_id, get_travel_z() - 15.5, is_guaranteed)
	)
	session.companion_visual_changed.connect(sync_characters_appearance)
	session.candidate_visual_changed.connect(_on_candidate_visual_changed)
	session.companion_interaction_performed.connect(_on_companion_interaction_performed)
	session.character_speech_requested.connect(_on_character_speech_emote)
	session.roadside_pickup_performed.connect(_on_roadside_pickup_performed)
	session.item_acquired_visual.connect(_on_item_acquired_visual)
	session.road_npc_event_resolved.connect(_on_road_npc_event_resolved)
	session.modal_requested.connect(_on_modal_requested)
	session.modal_closed.connect(_on_modal_closed)
	session.state_changed.connect(_sync_equipment_visuals)

	reset_world()


func _mount_pencil_postprocess(p_camera: Camera3D) -> void:
	if p_camera == null or registry == null or registry.pencil_postprocess_shader == null:
		return
	var existing: Node = p_camera.get_node_or_null("PencilPostProcessQuad")
	if existing != null:
		existing.queue_free()
	var quad_mesh := QuadMesh.new()
	quad_mesh.size = Vector2(2.0, 2.0)
	quad_mesh.flip_faces = true

	_pencil_post_mat = ShaderMaterial.new()
	_pencil_post_mat.shader = registry.pencil_postprocess_shader
	_pencil_post_mat.render_priority = -100

	_pencil_post_quad = MeshInstance3D.new()
	_pencil_post_quad.name = "PencilPostProcessQuad"
	_pencil_post_quad.mesh = quad_mesh
	_pencil_post_quad.material_override = _pencil_post_mat
	_pencil_post_quad.extra_cull_margin = 16384.0
	_pencil_post_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p_camera.add_child(_pencil_post_quad)

	if road_streamer != null:
		road_streamer.set_pencil_post_material(_pencil_post_mat)


func get_travel_z() -> float:
	return _attract_z if world_mode == WorldMode.MENU_ATTRACT else visual_z


func set_world_mode(mode: WorldMode) -> void:
	var prev := world_mode
	world_mode = mode
	_clear_campfire_pose()
	if pickup_ctrl != null:
		pickup_ctrl.cancel_drag()
		pickup_ctrl.visible = (mode == WorldMode.GAMEPLAY)
	if npc_director != null:
		npc_director.visible = (mode == WorldMode.GAMEPLAY)
	if camera_rig != null:
		camera_rig.cancel_orbit()
	_clear_character_hover()
	if mode == WorldMode.MENU_ATTRACT:
		if prev != WorldMode.MENU_ATTRACT:
			_attract_z = 0.0
			_attract_time = 0.0
			if road_streamer != null:
				road_streamer.clear_landmark(true)
				road_streamer.reset(2, _attract_z) # 秋金麦田与温暖草径
				road_streamer.apply_life_stage(24)
			if player_rig != null and session != null:
				var demo_app := session.player_appearance if not session.player_appearance.is_empty() else ContentLibrary.roll_appearance(session.rng)
				player_rig.build_from_appearance(registry, demo_app, 24, true, 0)
				player_rig.set_holding_hands(false, true)
		if companion_rig != null:
			companion_rig.visible = false
	elif mode == WorldMode.CHARACTER_CREATE:
		_creation_yaw_offset = 0.0
		visual_z = 0.0
		if road_streamer != null:
			road_streamer.clear_landmark(true)
			road_streamer.reset(0, visual_z)
			road_streamer.apply_life_stage(10)
		if companion_rig != null:
			companion_rig.visible = false
		rebuild_player_for_creation()
	else:
		reset_world()
	_sync_transforms(0.0)


func rebuild_player_for_creation() -> void:
	if session == null or player_rig == null:
		return
	player_rig.build_from_appearance(registry, session.player_appearance, session.age, true, 0)
	player_rig.set_holding_hands(false, true)
	_sync_equipment_visuals()


func rotate_creation_preview(delta_rad: float) -> void:
	if world_mode != WorldMode.CHARACTER_CREATE:
		return
	_creation_yaw_offset = wrapf(_creation_yaw_offset + delta_rad, -PI, PI)


func play_creation_choice_reaction() -> void:
	if player_rig != null:
		player_rig.play_one_shot("Chat_Talk", 0.16, 0.55)


func is_dragging_pickup() -> bool:
	return pickup_ctrl != null and pickup_ctrl.is_dragging()


func is_camera_orbiting() -> bool:
	return camera_rig != null and camera_rig.is_orbiting()


func recenter_camera() -> void:
	if camera_rig != null:
		camera_rig.request_recenter()


func rotate_dragged_pickup_planar(step_dir: int = 1) -> Dictionary:
	if pickup_ctrl == null:
		return {}
	return pickup_ctrl.rotate_dragged_planar(step_dir)


func get_dragged_pickup_preview() -> Dictionary:
	if pickup_ctrl == null:
		return {}
	return pickup_ctrl.get_dragged_preview()


func get_player_screen_anchor() -> Dictionary:
	if _camera == null or player_rig == null or not player_rig.visible:
		return {"visible": false, "pos": Vector2.ZERO}
	var wp := player_rig.get_bubble_anchor_world_pos()
	if _camera.is_position_behind(wp):
		return {"visible": false, "pos": Vector2.ZERO}
	return {"visible": true, "pos": _camera.unproject_position(wp)}


func get_companion_screen_anchor() -> Dictionary:
	if _camera == null or companion_rig == null or not companion_rig.visible or session == null or session.companion == null:
		return {"visible": false, "pos": Vector2.ZERO}
	var wp := companion_rig.get_bubble_anchor_world_pos()
	if _camera.is_position_behind(wp):
		return {"visible": false, "pos": Vector2.ZERO}
	return {"visible": true, "pos": _camera.unproject_position(wp)}


func get_encounter_screen_anchor() -> Dictionary:
	if _camera == null or npc_director == null:
		return {
			"visible": false, "pos": Vector2.ZERO,
			"has_npc": false, "npc_ready": false, "npc_name": "", "active_kind": "",
			"campfire_visible": false, "campfire_pos": Vector2.ZERO,
		}
	var has_npc := npc_director.has_active_npc()
	var wp := npc_director.get_active_bubble_world_pos() if has_npc else (player_rig.global_position + Vector3(0.65, 1.85, -1.2))
	var behind := _camera.is_position_behind(wp)

	var cf_wp := player_rig.global_position + Vector3(0.9, 1.35, -0.6)
	var has_cf := false
	if road_streamer != null and is_instance_valid(road_streamer.roadside_campfire):
		cf_wp = road_streamer.roadside_campfire.global_position + Vector3(0.0, 1.35, 0.0)
		has_cf = true
	elif _campfire_seated or _campfire_approaching or _campfire_turning:
		cf_wp = _campfire_fire_pos + Vector3(0.0, 1.35, 0.0)
		has_cf = true
	var cf_behind := (not has_cf) or _camera.is_position_behind(cf_wp)
	return {
		"visible": not behind,
		"pos": Vector2(640.0, 220.0) if behind else _camera.unproject_position(wp),
		"has_npc": has_npc,
		"npc_ready": npc_director.is_active_npc_ready(),
		"npc_name": npc_director.active_name,
		"active_kind": npc_director.active_kind,
		"campfire_visible": not cf_behind,
		"campfire_pos": Vector2(460.0, 280.0) if cf_behind else _camera.unproject_position(cf_wp),
	}


func reset_world() -> void:
	_last_comp_id = ""
	_clear_campfire_pose()
	visual_z = -session.total_distance_m if session != null else 0.0
	var tz := get_travel_z()
	camera_rig.reset()
	choreographer.reset()
	npc_director.reset()
	road_streamer.reset(session.get_season_index() if session != null else 0, tz)
	if session != null:
		road_streamer.apply_life_stage(session.age)
	var spawn_starters := (session == null or not session.is_loaded_from_save)
	pickup_ctrl.reset(int(session.rng.seed) if session != null else 20261228, tz, spawn_starters)
	if session != null:
		player_rig.build_from_appearance(registry, session.player_appearance, session.age, true, 0)
	sync_characters_appearance()
	_sync_equipment_visuals()
	if session != null and session.is_at_station():
		road_streamer.show_station_landmark(session.station_type, tz, null)
		if session.station_candidate != null:
			npc_director.spawn_station_candidate_npc(session.station_candidate, tz, player_rig.global_position)
	_sync_transforms(0.0)


func on_focus_lost() -> void:
	if pickup_ctrl != null:
		pickup_ctrl.cancel_drag()
	if camera_rig != null:
		camera_rig.cancel_orbit()


func _on_modal_requested(kind: String, payload: Dictionary) -> void:
	if pickup_ctrl != null:
		pickup_ctrl.cancel_drag()
	if kind == "campfire" or kind == "town":
		if kind == "town":
			road_streamer.clear_roadside_campfire()
		var reuse_roadside: bool = (kind == "campfire" and bool(payload.get("roadside", false)) and is_instance_valid(road_streamer.roadside_campfire))
		if not reuse_roadside:
			road_streamer.show_station_landmark(kind, get_travel_z(), null)
		if kind == "campfire" and is_instance_valid(road_streamer.roadside_campfire):
			_campfire_fire_pos = road_streamer.roadside_campfire.global_position
		if session != null and session.station_candidate != null:
			npc_director.spawn_station_candidate_npc(session.station_candidate, get_travel_z(), player_rig.global_position)
	elif kind == "life_event" and session != null and not session.active_event.is_empty():
		npc_director.spawn_life_event_npc(session.active_event, get_travel_z(), player_rig.global_position)


func _compute_campfire_clear_dist(campfire_node: Node3D, center: Vector3, dir_xz: Vector3) -> float:
	## 仅避开石圈与三脚架等中心障碍（排除脚下平土台 CampGroundPad），确保落座始终位于平坦营地内不悬空
	var max_proj := 1.15
	if campfire_node != null and is_instance_valid(campfire_node):
		var stack: Array[Node] = [campfire_node]
		while not stack.is_empty():
			var cur: Node = stack.pop_back() as Node
			if cur.name == "CampGroundPad" or cur.name == "CampGroundGlow" or cur.name == "LogBench":
				continue
			if cur is MeshInstance3D:
				var mi := cur as MeshInstance3D
				if mi.mesh != null:
					var aabb := mi.mesh.get_aabb()
					var xf := mi.global_transform
					for ci in range(8):
						var corner := xf * aabb.get_endpoint(ci)
						var rx := corner.x - center.x
						var rz := corner.z - center.z
						var proj := rx * dir_xz.x + rz * dir_xz.z
						var lat := absf(rx * (-dir_xz.z) + rz * dir_xz.x)
						if lat < 0.75:
							max_proj = maxf(max_proj, proj)
			for ch in cur.get_children():
				stack.append(ch)
	return clampf(max_proj + 0.36, 1.45, 2.05)


func is_campfire_approaching() -> bool:
	return _campfire_approaching or _campfire_turning


func start_campfire_approach() -> bool:
	if _campfire_approaching or _campfire_turning or _campfire_seated or session == null or road_streamer == null:
		return false
	if session.phase != JourneySession.Phase.WALKING or not is_instance_valid(road_streamer.roadside_campfire):
		return false
	var cf := road_streamer.roadside_campfire
	if bool(cf.get_meta("campfire_used", false)):
		return false
	cf.set_meta("campfire_used", true)
	_campfire_fire_pos = cf.global_position
	var bench := cf.get_node_or_null("LogBench") as Node3D
	if bench != null:
		# 落座在贴地原木长凳正对篝火的一侧，左右间距留足不穿模，高度严格贴合真实地面
		var tp := bench.to_global(Vector3(-0.38, 0.0, -0.14))
		tp.y = RoadStreamer.get_terrain_height(tp.x, tp.z)
		_campfire_target_pos = tp
		var cp := bench.to_global(Vector3(0.34, 0.0, -0.14))
		cp.y = RoadStreamer.get_terrain_height(cp.x, cp.z)
		_campfire_comp_target_pos = cp
	else:
		var road_x := RoadStreamer.get_road_x(_campfire_fire_pos.z)
		var to_road := Vector3(road_x - _campfire_fire_pos.x, 0.0, 0.35).normalized()
		var p_dist := _compute_campfire_clear_dist(cf, _campfire_fire_pos, to_road)
		var tp := _campfire_fire_pos + to_road * p_dist
		tp.y = RoadStreamer.get_terrain_height(tp.x, tp.z)
		_campfire_target_pos = tp
		var cdir := to_road.rotated(Vector3.UP, -0.46)
		var c_dist := _compute_campfire_clear_dist(cf, _campfire_fire_pos, cdir)
		var cp := _campfire_fire_pos + cdir * c_dist
		cp.y = RoadStreamer.get_terrain_height(cp.x, cp.z)
		_campfire_comp_target_pos = cp
	# 立即中断并清退所有其他交互/拾取/镜头操作与动画，保证走向篝火长凳期间独占状态不互踩
	if pickup_ctrl != null:
		pickup_ctrl.cancel_drag()
	if camera_rig != null:
		camera_rig.cancel_orbit()
	if choreographer != null:
		choreographer.cancel_transient_animations(player_rig, companion_rig)
	_clear_character_hover()
	_campfire_approaching = true
	_campfire_turning = false
	_campfire_seated = false
	if player_rig != null:
		player_rig.clear_one_shot()
	if companion_rig != null:
		companion_rig.clear_one_shot()
	session.clock.set_paused("campfire_approach", true)
	return true


func _clear_campfire_pose() -> void:
	_campfire_approaching = false
	_campfire_turning = false
	_campfire_seated = false
	if session != null:
		session.clock.set_paused("campfire_approach", false)
	if player_rig != null:
		player_rig.stop_seated_hold()
		player_rig.clear_one_shot()
	if companion_rig != null:
		companion_rig.stop_seated_hold()
		companion_rig.clear_one_shot()


func _on_modal_closed() -> void:
	_clear_campfire_pose()
	if npc_director != null and npc_director.has_active_npc():
		npc_director.dismiss_active_with_fade(true)
	if session != null and session.phase == JourneySession.Phase.WALKING:
		road_streamer.clear_landmark()
		_next_campfire_z = minf(_next_campfire_z, get_travel_z() - 22.0)


func _on_candidate_visual_changed(has_candidate: bool, _appearance: Dictionary) -> void:
	road_streamer.clear_candidate_rig()
	if npc_director == null:
		return
	if has_candidate and session != null and session.station_candidate != null:
		npc_director.spawn_station_candidate_npc(session.station_candidate, get_travel_z(), player_rig.global_position)
	elif npc_director.active_kind == "station_candidate":
		# 若被邀请成为新旅伴则直接切换为同行旅伴；若婉拒则挥手走远淡出！
		if session != null and session.companion != null and session.companion.npc_name == npc_director.active_name:
			npc_director.clear_active_immediately()
		else:
			npc_director.dismiss_active_with_fade(true)


var _survival_emote_cd: float = 0.0


func _on_character_speech_emote(speaker: String, _speaker_name: String, text: String, target_anchor: String) -> void:
	if world_mode != WorldMode.GAMEPLAY:
		return
	var emo: String = EmoteBubble3D.infer_emote_from_text(text, true)
	if target_anchor == "player" or speaker == "player":
		if player_rig != null and player_rig.visible:
			player_rig.show_emote(emo, 2.3)
	elif target_anchor == "companion":
		if companion_rig != null and companion_rig.visible:
			companion_rig.show_emote(emo, 2.4)
	elif target_anchor == "encounter" and npc_director != null:
		npc_director.show_active_emote(emo, 2.4)


func _on_companion_interaction_performed(kind: String, payload: Dictionary) -> void:
	if choreographer == null or is_campfire_approaching():
		return
	var aff_delta: int = int(payload.get("affection_delta", 0))
	var accepted: bool = bool(payload.get("accepted", true))
	var is_bad: bool = (not accepted) or aff_delta < 0 or bool(payload.get("left", false)) or kind in ["farewell", "release_hands"]
	if player_rig != null and player_rig.visible:
		if is_bad:
			var p_bad: String = "bad_tear" if kind in ["farewell", "confess"] else ("bad_cloud" if kind == "release_hands" else "bad_sigh")
			player_rig.show_bad_emote(p_bad, 2.5)
		elif kind == "confess":
			player_rig.show_good_emote("good_love_letter", 2.6)
		elif kind == "gift":
			player_rig.show_good_emote("good_flower", 2.5)
		elif kind in ["hold_hands", "hug", "pat_head"]:
			player_rig.show_good_emote("good_heart", 2.5)
		else:
			player_rig.show_good_emote("good_tea" if kind == "rest" else "good_happy", 2.3)
	if companion_rig != null and companion_rig.visible:
		if is_bad:
			var c_bad: String = "bad_angry" if (not accepted and aff_delta < 0) else ("bad_tear" if kind == "farewell" else "bad_cloud")
			companion_rig.show_bad_emote(c_bad, 2.5)
		elif kind == "confess":
			companion_rig.show_good_emote("good_love_letter", 2.6)
		elif kind == "gift":
			companion_rig.show_good_emote("good_flower", 2.6)
		elif kind in ["hold_hands", "hug", "pat_head"]:
			companion_rig.show_good_emote("good_heart", 2.6)
		elif kind == "chat":
			companion_rig.show_good_emote("good_music" if aff_delta > 0 else "good_sun", 2.4)
		else:
			companion_rig.show_good_emote("good_happy", 2.4)

	if kind == "farewell" or (kind == "confess" and bool(payload.get("left", false))):
		var dep_app: Dictionary = payload.get("departed_appearance", {})
		var dep_age: int = int(payload.get("departed_age", 22))
		if not dep_app.is_empty() and npc_director != null:
			npc_director.spawn_departing_companion(dep_app, dep_age, companion_rig.global_position, get_travel_z() + 0.34)
		player_rig.play_one_shot("Wave_Greet", 0.16, 0.35, InteractionChoreographer.COMPANION_ACTION_SPEED)
		return
	choreographer.start_companion_interaction(kind, payload, player_rig, companion_rig)


func _pick_pickup_emote(item_id: String, direct_consume: bool, kind: String = "pickup") -> String:
	var pool: Array[String] = []
	var item_info: Dictionary = ItemsCatalog.get_item(item_id)
	var nm: String = String(item_info.get("name", ""))
	var cat: String = String(item_info.get("gift_category", item_info.get("category", "")))
	if direct_consume:
		pool = ["good_tea", "good_happy", "good_sun", "good_heart"]
	elif kind == "craft":
		pool = ["good_clap", "good_sparkle", "good_happy", "good_sun"]
	elif kind == "buy":
		pool = ["good_sparkle", "good_happy", "good_clap", "good_music"]
	elif nm.find("麦") != -1 or nm.find("谷") != -1 or nm.find("稻") != -1:
		pool = ["good_wheat", "good_sun", "good_happy", "good_sparkle"]
	elif nm.find("花") != -1 or nm.find("草") != -1 or cat == "plant":
		pool = ["good_flower", "good_sun", "good_music", "good_happy"]
	elif nm.find("信") != -1 or nm.find("纸") != -1 or nm.find("书") != -1:
		pool = ["good_love_letter", "good_sparkle", "good_heart", "good_happy"]
	elif cat == "food_drink":
		pool = ["good_tea", "good_happy", "good_wheat", "good_sun"]
	elif cat == "craft" or cat == "equipment":
		pool = ["good_sparkle", "good_clap", "good_happy", "good_music"]
	else:
		pool = ["good_sparkle", "good_happy", "good_wheat", "good_music", "good_sun", "good_clap"]
	var filtered: Array[String] = []
	for e in pool:
		if e != _last_pickup_emote:
			filtered.append(e)
	var src: Array[String] = filtered if not filtered.is_empty() else pool
	var picked: String = src[randi() % src.size()]
	_last_pickup_emote = picked
	return picked


func play_roadside_pickup_visual(item_id: String, world_pos: Vector3, direct_consume: bool, cargo_ids: Array = []) -> void:
	## 玩家点击/拖入路边物品的瞬间立即停步弯腰拾取与入包抛物线，不等待右侧物理背包落稳！
	if choreographer == null or player_rig == null or is_campfire_approaching():
		return
	_last_pickup_pos = world_pos
	var holding := (session != null and session.companion != null and session.companion.is_holding_hands)
	choreographer.play_pickup_motion(player_rig, world_pos, item_id, direct_consume, registry, cargo_ids, holding)
	player_rig.show_good_emote(_pick_pickup_emote(item_id, direct_consume, "pickup"), 2.0)


func suppress_next_roadside_pickup_visual() -> void:
	_suppress_next_pickup_visual = true


func cancel_roadside_pickup_visual() -> void:
	_suppress_next_pickup_visual = false
	if choreographer != null:
		choreographer.cancel_pickup_proxies(player_rig)


func _on_roadside_pickup_performed(item_id: String, direct_consume: bool) -> void:
	if _suppress_next_pickup_visual:
		_suppress_next_pickup_visual = false
		return
	if choreographer == null or player_rig == null or is_campfire_approaching():
		return
	var pos := _last_pickup_pos if _last_pickup_pos != Vector3.ZERO else (player_rig.global_position + Vector3(0.45, 0.20, -0.55))
	var holding := (session != null and session.companion != null and session.companion.is_holding_hands)
	choreographer.play_pickup_motion(player_rig, pos, item_id, direct_consume, registry, [], holding)
	player_rig.show_good_emote(_pick_pickup_emote(item_id, direct_consume, "pickup"), 2.0)


func _on_item_acquired_visual(kind: String, item_id: String, direct_consume: bool) -> void:
	if choreographer == null or player_rig == null or is_campfire_approaching():
		return
	choreographer.play_item_acquired_motion(player_rig, kind, item_id, direct_consume, registry)
	player_rig.show_good_emote(_pick_pickup_emote(item_id, direct_consume, kind), 2.1)


func _on_road_npc_event_resolved(res: Dictionary) -> void:
	if is_campfire_approaching() or npc_director == null or not npc_director.has_active_npc():
		return
	var gave := (not (res.get("added_items", []) as Array).is_empty()) or (not (res.get("staged_items", []) as Array).is_empty()) or int(res.get("gold_delta", 0)) > 0
	var pos := bool(res.get("succeeded", true))
	npc_director.play_active_reaction(pos, gave)
	if gave:
		player_rig.play_one_shot("Recv_Item", 0.16, 0.80)
		player_rig.show_good_emote("good_clap", 2.4)
	elif pos:
		player_rig.play_one_shot("Chat_Talk", 0.16, 0.72)
		player_rig.show_good_emote("good_sun", 2.3)
	else:
		player_rig.play_one_shot("Chat_Talk", 0.16, 0.35)
		player_rig.show_bad_emote("bad_sigh", 2.4)


func sync_characters_appearance() -> void:
	if session == null:
		return
	if world_mode == WorldMode.MENU_ATTRACT:
		if companion_rig != null:
			companion_rig.visible = false
		return
	if world_mode == WorldMode.CHARACTER_CREATE:
		rebuild_player_for_creation()
		if companion_rig != null:
			companion_rig.visible = false
		return
	if player_rig.pivot == null:
		player_rig.build_from_appearance(registry, session.player_appearance, session.age, true, 0)
	else:
		player_rig.apply_age(session.age)
	road_streamer.apply_life_stage(session.age)

	var comp := session.companion
	companion_rig.visible = (comp != null)
	if comp != null:
		if _last_comp_id != comp.id or companion_rig.pivot == null:
			_last_comp_id = comp.id
			companion_rig.build_from_appearance(registry, comp.appearance, comp.age, true, 1)
		else:
			companion_rig.apply_age(comp.age)
	else:
		_last_comp_id = ""
		player_rig.set_holding_hands(false, true)
		companion_rig.set_holding_hands(false, false)


var _last_equip_sig: int = -1


func _sync_equipment_visuals() -> void:
	if session == null or player_rig == null:
		return
	var sig := hash([session.equipment, session.age >= 58])
	if sig == _last_equip_sig:
		return
	_last_equip_sig = sig
	player_rig.apply_equipment_visuals(session.equipment)


func _is_walking_active() -> bool:
	if world_mode == WorldMode.MENU_ATTRACT:
		return true
	if world_mode == WorldMode.CHARACTER_CREATE:
		return false
	if session == null or session.phase != JourneySession.Phase.WALKING or session.clock.is_paused():
		return false
	if session.get_walk_speed_multiplier() <= 0.001:
		return false
	if choreographer != null and choreographer.is_blocking_walk():
		return false
	return true


func _process(delta: float) -> void:
	if session == null:
		return
	if world_mode == WorldMode.MENU_ATTRACT:
		_attract_time += delta
		var ds_dz_a := RoadStreamer.get_road_ds_dz(_attract_z)
		_attract_z -= (ATTRACT_WALK_SPEED_MPS * delta) / maxf(ds_dz_a, 0.5)
		_sync_transforms(delta)
		return
	if world_mode == WorldMode.CHARACTER_CREATE:
		_attract_time += delta
		_sync_transforms(delta)
		return
	var is_walking := _is_walking_active()
	if is_walking:
		var world_speed := VISUAL_WALK_SPEED_MPS * session.get_walk_speed_multiplier() * session.clock.time_scale
		var ds_dz := RoadStreamer.get_road_ds_dz(visual_z)
		visual_z -= (world_speed * delta) / maxf(ds_dz, 0.5)
	_sync_transforms(delta)


func _sync_transforms(delta: float) -> void:
	var tz := get_travel_z()
	if world_mode == WorldMode.MENU_ATTRACT:
		road_streamer.recycle_for_z(tz)
		road_streamer.update_backdrop(tz)
		var rx_a := RoadStreamer.get_road_x(tz)
		var tang_a := RoadStreamer.get_road_tangent(tz)
		var yaw_a := atan2(-tang_a.x, -tang_a.z)
		var py_a := RoadStreamer.get_terrain_height(rx_a, tz)
		player_rig.position = Vector3(rx_a, py_a, tz)
		player_rig.rotation = Vector3(clampf(-tang_a.y * 0.20, -0.05, 0.06), yaw_a, 0.0)
		player_rig.animate_walk_locked(true, ATTRACT_WALK_SPEED_MPS, 0.0)
		_update_attract_camera(delta, rx_a, py_a, tz)
		return

	if world_mode == WorldMode.CHARACTER_CREATE:
		road_streamer.recycle_for_z(tz)
		road_streamer.update_backdrop(tz)
		var rx_c := RoadStreamer.get_road_x(tz)
		var py_c := RoadStreamer.get_terrain_height(rx_c, tz)
		player_rig.position = Vector3(rx_c, py_c, tz)
		# 角色正面朝向 -Z 侧特写镜头（不再背对玩家），左侧拖拽可自由旋转
		player_rig.rotation = Vector3(0.0, _creation_yaw_offset, 0.0)
		player_rig.animate_walk_locked(false, 0.0, 0.0)
		_update_creation_camera(delta, rx_c, py_c, tz)
		return

	var is_walking := _is_walking_active()
	var world_speed := (VISUAL_WALK_SPEED_MPS * session.get_walk_speed_multiplier() * session.clock.time_scale) if is_walking else 0.0

	_update_upcoming_town_preload(tz)
	_update_survival_emote(delta)
	road_streamer.recycle_for_z(tz)
	road_streamer.update_backdrop(tz)
	road_streamer.animate_campfires(delta)
	_update_roadside_campfire(tz)
	pickup_ctrl.update_pickups(delta, tz)

	var has_comp := (session.companion != null)
	var is_holding := has_comp and session.companion.is_holding_hands
	choreographer.update_holding_blend(delta, is_holding)
	var hb := choreographer.get_hand_hold_blend()
	player_rig.set_holding_hands(is_holding, true)
	companion_rig.set_holding_hands(is_holding, false)

	var choreo_taking_pos := choreographer.update(delta, player_rig, companion_rig)
	if _campfire_approaching:
		var to_t := _campfire_target_pos - player_rig.position
		var flat_dist := Vector2(to_t.x, to_t.z).length()
		var p_arrived := flat_dist <= 0.08
		if not p_arrived:
			var cur_speed := lerpf(0.65, 1.90, clampf(flat_dist / 0.90, 0.0, 1.0))
			var step_dist := cur_speed * maxf(delta, 0.001)
			var next_p := player_rig.position.move_toward(_campfire_target_pos, step_dist)
			next_p.y = RoadStreamer.get_terrain_height(next_p.x, next_p.z)
			player_rig.position = next_p
			visual_z = lerpf(visual_z, next_p.z, clampf(delta * 4.5, 0.0, 1.0))
			tz = visual_z
			var move_yaw := atan2(-to_t.x, -to_t.z)
			player_rig.rotation = Vector3(0.0, lerp_angle(player_rig.rotation.y, move_yaw, clampf(delta * 6.0, 0.0, 1.0)), 0.0)
			player_rig.animate_walk_locked(true, cur_speed, 0.0)
		else:
			player_rig.position = _campfire_target_pos
			player_rig.animate_walk_locked(false, 0.0, 0.0)

		var c_arrived := true
		if has_comp:
			var c_to := _campfire_comp_target_pos - companion_rig.position
			var c_flat := Vector2(c_to.x, c_to.z).length()
			c_arrived = c_flat <= 0.10
			if not c_arrived:
				var c_speed := lerpf(0.75, 2.10, clampf(c_flat / 0.90, 0.0, 1.0))
				var next_c := companion_rig.position.move_toward(_campfire_comp_target_pos, c_speed * maxf(delta, 0.001))
				next_c.y = RoadStreamer.get_terrain_height(next_c.x, next_c.z)
				companion_rig.position = next_c
				var cy := atan2(-c_to.x, -c_to.z)
				companion_rig.rotation = Vector3(0.0, lerp_angle(companion_rig.rotation.y, cy, clampf(delta * 6.5, 0.0, 1.0)), 0.0)
				companion_rig.animate_walk_locked(true, c_speed, 0.42)
			else:
				companion_rig.position = _campfire_comp_target_pos
				companion_rig.animate_walk_locked(false, 0.0, 0.0)

		if p_arrived and c_arrived:
			_campfire_approaching = false
			_campfire_turning = true
	elif _campfire_turning:
		visual_z = lerpf(visual_z, _campfire_target_pos.z, clampf(delta * 5.0, 0.0, 1.0))
		tz = visual_z
		var face_fire := _campfire_fire_pos - player_rig.position
		var target_yaw := atan2(-face_fire.x, -face_fire.z)
		player_rig.rotation = Vector3(0.0, lerp_angle(player_rig.rotation.y, target_yaw, clampf(delta * 6.0, 0.0, 1.0)), 0.0)
		player_rig.animate_walk_locked(false, 0.0, 0.0)
		var comp_turned := true
		if has_comp:
			companion_rig.position = _campfire_comp_target_pos
			var c_fire := _campfire_fire_pos - companion_rig.position
			var c_target_yaw := atan2(-c_fire.x, -c_fire.z)
			companion_rig.rotation = Vector3(0.0, lerp_angle(companion_rig.rotation.y, c_target_yaw, clampf(delta * 6.0, 0.0, 1.0)), 0.0)
			companion_rig.animate_walk_locked(false, 0.0, 0.0)
			comp_turned = absf(angle_difference(companion_rig.rotation.y, c_target_yaw)) < 0.14
		if absf(angle_difference(player_rig.rotation.y, target_yaw)) < 0.09 and comp_turned:
			player_rig.start_seated_hold("SitBack_Rest", 0.42, 0.72, 0.5)
			if has_comp:
				companion_rig.start_seated_hold("SitBack_Rest", 0.42, 0.75, 0.5)
			_campfire_turning = false
			_campfire_seated = true
			session.clock.set_paused("campfire_approach", false)
			campfire_arrived.emit()
	elif _campfire_seated:
		player_rig.position = _campfire_target_pos
		var face_fire2 := _campfire_fire_pos - player_rig.position
		player_rig.rotation = Vector3(0.0, lerp_angle(player_rig.rotation.y, atan2(-face_fire2.x, -face_fire2.z), clampf(delta * 5.0, 0.0, 1.0)), 0.0)
		if not player_rig.is_seated_hold():
			player_rig.start_seated_hold("SitBack_Rest", 0.35, 0.72, 0.5)
		player_rig.animate_walk_locked(false, 0.0, 0.0)
		if has_comp:
			companion_rig.position = _campfire_comp_target_pos
			var c_fire2 := _campfire_fire_pos - companion_rig.position
			companion_rig.rotation = Vector3(0.0, lerp_angle(companion_rig.rotation.y, atan2(-c_fire2.x, -c_fire2.z), clampf(delta * 5.0, 0.0, 1.0)), 0.0)
			if not companion_rig.is_seated_hold():
				companion_rig.start_seated_hold("SitBack_Rest", 0.35, 0.75, 0.5)
			companion_rig.animate_walk_locked(false, 0.0, 0.0)
	elif not choreo_taking_pos:
		var rx := RoadStreamer.get_road_x(tz)
		var tang := RoadStreamer.get_road_tangent(tz)
		var tang_ahead := RoadStreamer.get_road_tangent(tz - 2.0)
		var yaw := atan2(-tang.x, -tang.z)
		var yaw_ahead := atan2(-tang_ahead.x, -tang_ahead.z)
		var slope_pitch := clampf(-tang.y * 0.22, -0.055, 0.065) if is_walking else 0.0
		var curve_bank := clampf(wrapf(yaw_ahead - yaw, -PI, PI) * 0.15, -0.045, 0.045) if is_walking else 0.0

		var p_off := lerpf(0.46, 0.268, hb) if has_comp else 0.0
		# 牵手时沿道路法线并排站立，弯道上仍能肩并肩。
		var lateral := Vector3.RIGHT.lerp(Vector3(cos(yaw), 0.0, -sin(yaw)), hb)
		var px := rx - p_off * lateral.x
		var pz := tz - p_off * lateral.z
		var py := RoadStreamer.get_terrain_height(px, pz)
		var pickup_yaw := choreographer.get_player_yaw_offset() if choreographer != null else 0.0
		player_rig.position = Vector3(px, py, pz)
		player_rig.rotation = Vector3(slope_pitch, yaw + pickup_yaw, curve_bank)
		player_rig.animate_walk_locked(is_walking, world_speed, 0.0)

		if has_comp:
			var c_off := lerpf(0.48, 0.268, hb)
			var c_lag := lerpf(0.34, 0.0, hb)
			var cx := rx + c_off * lateral.x
			var cz := tz + c_lag + c_off * lateral.z
			var ctang := RoadStreamer.get_road_tangent(cz)
			var cyaw := lerp_angle(atan2(-ctang.x, -ctang.z), yaw, hb)
			var cslope := clampf(-ctang.y * 0.20, -0.05, 0.06) if is_walking else 0.0
			companion_rig.position = Vector3(cx, RoadStreamer.get_terrain_height(cx, cz), cz)
			# V1.4.22 NPC_WAIT_PLAYER：玩家停步时旅伴停步回望等待
			var waiting_player: bool = false
			if session != null and session.npc_director != null:
				var player_stopped: bool = (not is_walking) and session.phase == JourneySession.Phase.WALKING
				waiting_player = session.npc_director.update_wait_player(session, player_stopped, not is_holding)
			if waiting_player:
				var to_player: Vector3 = player_rig.position - companion_rig.position
				var wait_yaw: float = atan2(-to_player.x, -to_player.z)
				cyaw = lerp_angle(companion_rig.rotation.y, wait_yaw, clampf(delta * 5.5, 0.0, 1.0))
			companion_rig.rotation = Vector3(cslope, cyaw, curve_bank * 0.9)
			companion_rig.animate_walk_locked(is_walking and not waiting_player, world_speed, 0.0 if is_holding else 0.42)
			# V1.4.22 NPC_CUE_SCENERY：行路途经风景路段时触发纯风景提示（每段最多 1 次）
			if is_walking and session != null and session.phase == JourneySession.Phase.WALKING and absf(tz - _last_scenery_check_z) >= 28.0:
				_last_scenery_check_z = tz
				var scenery_labels: Array[String] = ["连片绿麦浪与远山", "金黄麦田与浅溪", "枫红坡地与风车", "覆雪麦原与松林"]
				var s_idx: int = clampi(session.get_season_index(), 0, scenery_labels.size() - 1)
				session.notify_npc_world_sight("", scenery_labels[s_idx])
			if is_holding:
				var center := (player_rig.position + companion_rig.position) * 0.5
				var scale_y := (player_rig.pivot.scale.y + companion_rig.pivot.scale.y) * 0.5
				var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
				var grip := center + Vector3.UP * (0.865 * scale_y) + forward * (0.097 + 0.018 * sin(tz * 5.0))
				var stagger := lateral * 0.019 + forward * 0.008 - Vector3.UP * 0.006
				var weight := smoothstep(0.0, 0.95, hb)
				player_rig.set_hand_goal(to_global(grip - stagger), weight)
				companion_rig.set_hand_goal(to_global(grip + stagger), weight)

	if npc_director != null:
		npc_director.update(delta, player_rig.global_position)

	var allow_keys := _is_camera_control_allowed()
	camera_rig.update_camera(delta, tz, allow_keys, get_world_3d())


func _update_attract_camera(delta: float, rx: float, py: float, tz: float) -> void:
	if _camera == null:
		return
	# 略俯视柔和跟拍，镜头偏左以将独行旅人与蜿蜒道路置于右侧 65% 景观区，附极轻呼吸起伏
	var breath_y := sin(_attract_time * 0.45) * 0.05
	var breath_x := cos(_attract_time * 0.30) * 0.06
	var desired_pos := Vector3(rx - 2.25 + breath_x, py + 3.25 + breath_y, tz + 6.4)
	var look_z := tz - 5.5
	var look_x := RoadStreamer.get_road_x(look_z) - 1.35
	var look_y := RoadStreamer.get_road_y(look_z) + 1.35
	var look_target := Vector3(look_x, look_y, look_z)
	if delta <= 0.0:
		_camera.global_position = desired_pos
	else:
		var alpha := 1.0 - exp(-4.5 * delta)
		_camera.global_position = _camera.global_position.lerp(desired_pos, alpha)
	_camera.look_at(look_target, Vector3.UP)


func _update_creation_camera(delta: float, rx: float, py: float, tz: float) -> void:
	if _camera == null:
		return
	# 建档与童年手记机位：相机在 -Z 看向 +Z，相机右侧为 -X，故将注视点移向 rx - 0.90 让人物稳居屏幕左侧空白区，绝不被右侧卡片遮挡
	var breath_y := sin(_attract_time * 0.6) * 0.025
	var desired_pos := Vector3(rx - 0.85, py + 1.46 + breath_y, tz - 3.20)
	var look_target := Vector3(rx - 0.90, py + 1.10, tz)
	if delta <= 0.0:
		_camera.global_position = desired_pos
	else:
		var alpha := 1.0 - exp(-6.0 * delta)
		_camera.global_position = _camera.global_position.lerp(desired_pos, alpha)
	_camera.look_at(look_target, Vector3.UP)


func _is_camera_control_allowed() -> bool:
	if world_mode != WorldMode.GAMEPLAY or session == null or is_campfire_approaching():
		return false
	return session.phase != JourneySession.Phase.CHILDHOOD and session.phase != JourneySession.Phase.ENDED and session.phase != JourneySession.Phase.CHARACTER_CREATION


func handle_active_orbit_input(event: InputEvent) -> bool:
	if camera_rig == null or is_campfire_approaching():
		return false
	return camera_rig.handle_active_orbit_event(event)


func handle_active_drag_input(event: InputEvent, bag_rect: Rect2) -> bool:
	if session == null or not is_dragging_pickup() or is_campfire_approaching():
		return false
	var allow_world := (session.phase == JourneySession.Phase.WALKING)
	return pickup_ctrl.handle_input(event, bag_rect, allow_world, player_rig.global_position)


func handle_world_input(event: InputEvent, bag_rect: Rect2) -> void:
	if session == null or world_mode != WorldMode.GAMEPLAY or is_campfire_approaching():
		_clear_character_hover()
		return
	var allow_cam := _is_camera_control_allowed() and not is_dragging_pickup()
	var consumed_by_cam := camera_rig.handle_input(event, allow_cam)
	if consumed_by_cam:
		return
	var allow_pickup := (session.phase == JourneySession.Phase.WALKING) and not is_camera_orbiting()
	var consumed_by_pickup := pickup_ctrl.handle_input(event, bag_rect, allow_pickup, player_rig.global_position)
	if consumed_by_pickup:
		_clear_character_hover()
		return

	# 3D 点击/悬停旅伴与偶遇 NPC（点击旅伴弹出身边交互选项；点击路遇/站点 NPC 聚焦对话气泡）
	if _camera == null or is_camera_orbiting() or is_dragging_pickup():
		_clear_character_hover()
		return

	if event is InputEventMouseMotion:
		var mp := (event as InputEventMouseMotion).position
		_update_character_hover(mp)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if session.phase != JourneySession.Phase.CHILDHOOD and session.phase != JourneySession.Phase.ENDED:
				if session.phase == JourneySession.Phase.WALKING and _is_screen_point_hit_campfire(mb.position):
					campfire_clicked.emit()
					return
				if npc_director != null and npc_director.is_screen_point_hit_active(_camera, mb.position):
					encounter_npc_clicked.emit(npc_director.active_kind)
					return
				if session.companion != null and companion_rig != null and companion_rig.is_screen_point_hit(_camera, mb.position):
					companion_clicked.emit()
					return


func _update_survival_emote(delta: float) -> void:
	## 玩家口渴/饥饿/精力告急时，低频弹出冷汗或晕眩小表情气泡（16秒冷却防刷屏）
	if _survival_emote_cd > 0.0:
		_survival_emote_cd -= delta
		return
	if session == null or player_rig == null or not player_rig.visible:
		return
	if session.phase != JourneySession.Phase.WALKING:
		return
	var thirst: float = float(session.survival.get("thirst", 100.0))
	var hunger: float = float(session.survival.get("hunger", 100.0))
	var stamina: float = float(session.survival.get("stamina", 100.0))
	var mood: float = float(session.survival.get("mood", 100.0))
	if stamina < 20.0:
		player_rig.show_bad_emote("bad_dizzy", 2.6)
		_survival_emote_cd = 16.0
	elif thirst < 24.0:
		player_rig.show_bad_emote("bad_thirsty", 2.6)
		_survival_emote_cd = 16.0
	elif hunger < 24.0:
		player_rig.show_bad_emote("bad_hungry", 2.6)
		_survival_emote_cd = 16.0
	elif mood < 25.0:
		player_rig.show_bad_emote("bad_cloud", 2.6)
		_survival_emote_cd = 16.0


func _update_upcoming_town_preload(tz: float) -> void:
	## 提前按剩余路程流式预留城镇平地并在 86m 远景立起城镇（抵达时 0ms 无缝衔接，彻底消除凭空闪现与单帧卡顿）
	if road_streamer == null or session == null or session.rules == null:
		return
	if session.phase != JourneySession.Phase.WALKING or session.is_at_station():
		return
	var next_town_age: int = -1
	for a in range(session.age + 1, session.rules.end_age):
		if session.rules.is_town_age(a):
			next_town_age = a
			break
	if next_town_age <= 0:
		return
	var rem_sec: float = maxf(0.0, float(next_town_age - session.age) * session.rules.seconds_per_year - session.year_elapsed_sec)
	var rem_z: float = rem_sec * VISUAL_WALK_SPEED_MPS * 0.975
	if rem_z <= 128.0:
		road_streamer.prepare_upcoming_town(next_town_age, tz - rem_z, tz)


func _update_roadside_campfire(tz: float) -> void:
	if road_streamer == null or session == null or session.rules == null:
		return
	if session.phase != JourneySession.Phase.WALKING or session.is_at_station():
		return
	var is_town_window: bool = session.rules.is_town_age(session.age) or session.rules.is_town_age(session.age + 1)
	var has_town_node: bool = road_streamer._preloaded_town_node != null and is_instance_valid(road_streamer._preloaded_town_node)
	var town_z: float = road_streamer._preloaded_town_z
	if is_instance_valid(road_streamer.roadside_campfire):
		var cf_z: float = road_streamer.roadside_campfire.global_position.z
		var overlaps_town: bool = has_town_node and absf(cf_z - town_z) < 44.0
		if cf_z > tz + 9.0 or overlaps_town or session.rules.is_town_age(session.age):
			road_streamer.clear_roadside_campfire()
			_next_campfire_z = minf(tz - 26.0, town_z - 46.0) if has_town_node else (tz - 26.0)
	else:
		if is_town_window:
			_next_campfire_z = minf(_next_campfire_z, (town_z - 46.0) if has_town_node else (tz - 26.0))
			return
		if session.pending_campfire_milestone:
			_next_campfire_z = maxf(_next_campfire_z, tz - 14.0)
		if tz <= _next_campfire_z + 18.0:
			var spawn_z: float = minf(_next_campfire_z, tz - 14.0)
			if has_town_node and absf(spawn_z - town_z) < 44.0:
				_next_campfire_z = town_z - 46.0
				return
			road_streamer.spawn_roadside_campfire(spawn_z)


func _is_screen_point_hit_campfire(screen_pos: Vector2) -> bool:
	if _camera == null or road_streamer == null or not is_instance_valid(road_streamer.roadside_campfire):
		return false
	if bool(road_streamer.roadside_campfire.get_meta("campfire_used", false)):
		return false
	var wp := road_streamer.roadside_campfire.global_position + Vector3(0.0, 0.55, 0.0)
	if _camera.is_position_behind(wp):
		return false
	if player_rig != null and wp.distance_to(player_rig.global_position) > 26.0:
		return false
	var sp := _camera.unproject_position(wp)
	return sp.distance_to(screen_pos) <= 78.0


func _clear_character_hover() -> void:
	if _has_character_hover:
		_has_character_hover = false
		character_hover_changed.emit("")


func _update_character_hover(screen_pos: Vector2) -> void:
	if session.phase == JourneySession.Phase.WALKING and _is_screen_point_hit_campfire(screen_pos):
		_has_character_hover = true
		character_hover_changed.emit("路边篝火 · 点击停步（休息 / 制作）")
		return
	if npc_director != null and npc_director.is_screen_point_hit_active(_camera, screen_pos):
		_has_character_hover = true
		character_hover_changed.emit("点击与「%s」交流" % npc_director.active_name)
		return
	if session.companion != null and companion_rig != null and companion_rig.is_screen_point_hit(_camera, screen_pos):
		_has_character_hover = true
		character_hover_changed.emit("点击与旅伴「%s」互动（对话 / 背包 / 动作）" % session.companion.npc_name)
		return
	_clear_character_hover()


func consume_pickup_node(node: Node3D) -> void:
	if pickup_ctrl != null:
		pickup_ctrl.consume_pickup_node(node)
