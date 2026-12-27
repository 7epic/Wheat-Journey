class_name CharacterRigView
extends Node3D
## P2 V2 73 骨高精度模块化旅人表现组件（6 体型 × 20 脸 × 20 发型 × 20 服装 × 4 年龄预设 × 实模装备挂点，缺资产自动降级 P0/低模）

const TravelerMotion = preload("res://presentation/world/traveler_motion.gd")
const OUTFIT_PALETTE: Array[Color] = [
	Color(0.25, 0.39, 0.45), Color(0.72, 0.44, 0.32), Color(0.34, 0.50, 0.38), Color(0.66, 0.54, 0.34),
	Color(0.46, 0.38, 0.54), Color(0.26, 0.48, 0.48), Color(0.68, 0.42, 0.28), Color(0.42, 0.46, 0.50),
	Color(0.58, 0.32, 0.38), Color(0.36, 0.52, 0.42), Color(0.60, 0.48, 0.36), Color(0.28, 0.40, 0.54),
	Color(0.66, 0.40, 0.34), Color(0.44, 0.54, 0.32), Color(0.50, 0.40, 0.32), Color(0.34, 0.44, 0.56),
	Color(0.68, 0.56, 0.38), Color(0.44, 0.34, 0.46), Color(0.30, 0.50, 0.44), Color(0.54, 0.44, 0.34),
]

# 相对基础栗棕色发丝贴图（#68412A）的 10 档风格化暖色调制系数（避免与贴图相乘变死黑）
const HAIR_PALETTE: Array[Color] = [
	Color(1.00, 1.00, 1.00), # 0: 参考图经典暖栗棕
	Color(0.68, 0.62, 0.58), # 1: 深焙胡桃棕
	Color(1.24, 1.06, 0.82), # 2: 暖阳蜂蜜褐
	Color(0.50, 0.48, 0.52), # 3: 柔和炭墨黑
	Color(1.28, 0.90, 0.70), # 4: 暖琥珀红棕
	Color(0.84, 0.78, 0.72), # 5: 柔和可可棕
	Color(1.12, 0.96, 0.78), # 6: 浅焦糖栗棕
	Color(1.36, 1.18, 0.88), # 7: 麦田金棕
	Color(0.58, 0.54, 0.54), # 8: 深鸦青棕
	Color(1.16, 1.02, 0.86), # 9: 浅茶褐
]

# 与 20 张 CC0 精雕脸型贴图底色精确对齐的颈/手肤色表（保证脸部与脖颈、前臂、双手 0 色差衔接！）
const FACE_SKIN_TONES: Array[Color] = [
	Color("#E8B694"), Color("#F0C2A4"), Color("#DFA886"), Color("#EEC0A0"), Color("#E8BC9E"),
	Color("#DDA985"), Color("#D19A76"), Color("#F3C8AE"), Color("#C8926E"), Color("#EBBA9A"),
	Color("#E6B99B"), Color("#F1C4A8"), Color("#C28B68"), Color("#E0AD8B"), Color("#F5CCB4"),
	Color("#D8A482"), Color("#BE8764"), Color("#D5A17E"), Color("#EFC1A2"), Color("#E4B392"),
]

# 6 体型精确步速（与 60fps 2-Bone Analytical IK 严丝合缝，0.00mm 零滑步）
const BODY_WALK_SPEEDS: Array[float] = [
	1.1895, # 0: m_slim (1.76m)
	1.1760, # 1: m_med  (1.74m)
	1.1557, # 2: m_full (1.71m)
	1.0882, # 3: f_slim (1.61m)
	1.1017, # 4: f_med  (1.63m)
	1.0949, # 5: f_full (1.62m)
]

# 6 体型对应服装局部径向贴合 Shape Key 权重（fit_slim, fit_full, fit_female）
const BODY_FIT_WEIGHTS: Array[Vector3] = [
	Vector3(1.00, 0.00, 0.00), # m_slim
	Vector3(0.00, 0.00, 0.00), # m_med
	Vector3(0.00, 1.00, 0.00), # m_full
	Vector3(0.85, 0.00, 1.00), # f_slim
	Vector3(0.00, 0.00, 1.00), # f_med
	Vector3(0.00, 0.90, 1.00), # f_full
]

var _motion := TravelerMotion.new()
var pivot: Node3D
var external_model_mount: Node3D
var anim_player: AnimationPlayer
var uses_external_glb: bool = false
var uses_p2_modular: bool = false
var base_walk_speed_mps: float = 1.1625

# P2 73 骨模块化运行态引用
var _registry: AssetRegistry
var _skeleton: Skeleton3D
var _body_mesh: MeshInstance3D
var _outfit_mesh: MeshInstance3D
var _face_mesh: MeshInstance3D
var _hair_mesh: MeshInstance3D
var _head_socket: Node3D
var _neck_socket: Node3D
var _pack_socket: Node3D
var _hand_r_socket: Node3D
var _mounted_hat: Node3D
var _mounted_scarf: Node3D
var _mounted_pack: Node3D
var _mounted_tool: Node3D
var _cur_hat_key: String = ""
var _cur_scarf_key: String = ""
var _cur_pack_key: String = ""
var _cur_tool_key: String = ""
var _body_skin_mats: Array[ShaderMaterial] = []
var _default_pack_key: String = "equip_pack_E09"
var _show_default_bag: bool = true
var _has_explicit_tool: bool = false

# GLB 手绘 Shader 材质表：{ 原始材质名: Array[ShaderMaterial] }
var _shader_mats: Dictionary = {}
var _is_female_rig: bool = false
var _body_type: int = 1
var _current_age: int = 24
var _height_scale: float = 1.0
var _width_scale: float = 1.0
var _head_scale: float = 1.0
var _elder_stoop: float = 0.0
var _body_scale_x: float = 1.0
var _has_applied_initial_phase: bool = false

# 活体微表现（眨眼、自然呼吸、高龄柔和脊柱前倾、淡入淡出、持续牵手与单次交互动作）
var _blink_timer: float = 2.4
var _blink_duration: float = 0.16
var _blink_elapsed: float = -1.0
var _fade_alpha: float = 1.0
var _holding_hands: bool = false
var _hold_right_hand: bool = true
var _one_shot_clip: String = ""
var _one_shot_remaining: float = 0.0
var _expr_smile_base: float = 0.45
var _expr_smile_target: float = 0.45
var _expr_smile_cur: float = 0.45
var _expr_override_timer: float = 0.0
var _idx_head: int = -1
var _idx_sp1: int = -1
var _idx_sp2: int = -1
var _idx_sp3: int = -1
var _idx_nk1: int = -1
var _idx_nk2: int = -1
var _idx_hand_r: int = -1
var _idx_hand_l: int = -1
var _pack_bounce_t: float = 0.0
var _pack_bounce_strength: float = 0.0
var _last_written_q: Dictionary = {}
var _last_applied_q: Dictionary = {}

# 降级占位节点引用（仅当 GLB 缺失时启用）
var head_node: Node3D
var hat_mesh: MeshInstance3D
var bag_mesh: MeshInstance3D
var tool_mesh: MeshInstance3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var coat_mat: StandardMaterial3D
var accent_mat: StandardMaterial3D
var hair_mat: StandardMaterial3D
var skin_mat: StandardMaterial3D
var pants_mat: StandardMaterial3D
var boot_mat: StandardMaterial3D
var hat_mat: StandardMaterial3D
var bag_mat: StandardMaterial3D

var _base_coat_col: Color = Color(0.25, 0.39, 0.45)
var _base_cape_col: Color = Color(0.34, 0.45, 0.42)
var _base_pants_col: Color = Color(0.36, 0.32, 0.26)
var _base_boot_col: Color = Color(0.45, 0.27, 0.15)
var _base_hair_col: Color = Color(0.24, 0.16, 0.12)
var _base_pack_col: Color = Color(0.72, 0.56, 0.37)
var _seated_hold: bool = false
var _seated_clip: String = ""
var _seated_speed: float = 0.5
var _seated_hold_pos: float = 0.0
var _seated_reached_hold: bool = false


func _ready() -> void:
	# 确保在 AnimationPlayer 更新完骨骼后再叠加微调（头身比/高龄体态/自然眨眼）
	process_priority = 12
	_blink_timer = randf_range(1.6, 4.2)


func _process(delta: float) -> void:
	if not uses_p2_modular:
		return
	# 自然眨眼节拍（约 3.2~5.6 秒眨一次，0.16 秒轻柔闭合睁开）
	var blink := 0.0
	if _face_mesh != null:
		if _blink_elapsed >= 0.0:
			_blink_elapsed += delta
			if _blink_elapsed >= _blink_duration:
				_blink_elapsed = -1.0
				_blink_timer = randf_range(3.0, 5.6)
			else:
				var u := _blink_elapsed / _blink_duration
				blink = sin(u * PI)
		else:
			_blink_timer -= delta
			if _blink_timer <= 0.0:
				_blink_elapsed = 0.0
		if _expr_override_timer > 0.0:
			_expr_override_timer -= delta
			if _expr_override_timer <= 0.0:
				_expr_smile_target = _expr_smile_base
		_expr_smile_cur = lerpf(_expr_smile_cur, _expr_smile_target, clampf(delta * 6.0, 0.0, 1.0))
		_set_bs(_face_mesh, "smile_warm", _expr_smile_cur)
	if _seated_hold and uses_external_glb and anim_player != null and not _seated_clip.is_empty():
		if _one_shot_remaining > 0.0:
			_one_shot_remaining -= delta
			if _one_shot_remaining <= 0.0:
				_one_shot_clip = ""
				if anim_player.has_animation(_seated_clip):
					anim_player.speed_scale = _seated_speed
					anim_player.play(_seated_clip, 0.30)
					_seated_reached_hold = false
		elif anim_player.current_animation != _seated_clip:
			if anim_player.has_animation(_seated_clip):
				anim_player.speed_scale = _seated_speed
				anim_player.play(_seated_clip, 0.32)
				if _seated_reached_hold:
					anim_player.seek(_seated_hold_pos, true)
					anim_player.speed_scale = 0.0
		else:
			if not _seated_reached_hold:
				if not anim_player.is_playing():
					anim_player.speed_scale = _seated_speed
					anim_player.play(_seated_clip, 0.25)
				if anim_player.current_animation_position >= _seated_hold_pos:
					_seated_reached_hold = true
					anim_player.seek(_seated_hold_pos, true)
					anim_player.speed_scale = 0.0
			else:
				anim_player.speed_scale = 0.0
	elif _one_shot_remaining > 0.0:
		_one_shot_remaining -= delta
		if _one_shot_remaining <= 0.0:
			_one_shot_clip = ""
	if _pack_bounce_t > 0.0:
		_pack_bounce_t += delta
		var dur := 0.28
		if _pack_bounce_t >= dur:
			_pack_bounce_t = 0.0
			if _mounted_pack != null and is_instance_valid(_mounted_pack):
				_mounted_pack.scale = Vector3.ONE
		elif _mounted_pack != null and is_instance_valid(_mounted_pack):
			var u := _pack_bounce_t / dur
			var s := sin(u * PI * 2.0) * (1.0 - u) * _pack_bounce_strength
			_mounted_pack.scale = Vector3(1.0 + s, 1.0 - s * 0.85, 1.0 + s)
	apply_posture_overrides()
	_motion.update(delta, blink)


func build_from_appearance(registry: AssetRegistry, appearance: Dictionary, age: int, show_bag: bool = true, rig_variant: int = -1) -> void:
	## 优先挂载 P2 73 骨高精度模块化资产（完整响应 6 体型/20 脸/20 发型/20 服装/4 年龄），缺资产回退 P0/低模
	_registry = registry
	_show_default_bag = show_bag
	var body_type := clampi(int(appearance.get("body_type", 1)), 0, 5)
	var gender := clampi(int(appearance.get("gender", 1 if body_type >= 3 else 0)), 0, 1)
	var face_id := clampi(int(appearance.get("face_id", 0)), 0, 19)
	var hair_id := clampi(int(appearance.get("hair_id", 0)), 0, 9)
	var outfit_id := clampi(int(appearance.get("outfit_id", 0)), 0, 19)

	_body_type = body_type
	_is_female_rig = (body_type >= 3)
	_default_pack_key = "equip_pack_basket" if (rig_variant == 1 or (rig_variant < 0 and _is_female_rig)) else "equip_pack_E09"
	_base_hair_col = HAIR_PALETTE[hair_id % HAIR_PALETTE.size()]

	if registry != null and (registry.has_p2_modular_body(body_type) or registry.has_p2_modular_body(1)):
		if _build_p2_modular(registry, body_type, gender, face_id, hair_id, outfit_id, show_bag):
			apply_age(age)
			return

	# 回退至 P0 整体 GLB 或低模占位
	var build_idx := body_type % 3
	var is_female := (rig_variant == 1) if rig_variant >= 0 else (body_type >= 3)
	_is_female_rig = is_female
	_body_scale_x = (0.94 if build_idx == 0 else (1.06 if build_idx == 2 else 1.0))

	var coat_col := OUTFIT_PALETTE[outfit_id % OUTFIT_PALETTE.size()]
	var accent_col := coat_col.lightened(0.24)
	build(registry, coat_col, accent_col, _base_hair_col, show_bag, is_female)

	var tone_t := float(face_id) / 19.0
	var skin_col := Color(0.92 - tone_t * 0.10, 0.76 - tone_t * 0.10, 0.62 - tone_t * 0.10)
	if uses_external_glb:
		_set_shader_tint("Mat_Skin", skin_col)
		var hero_coat := Color("#C87A56") if is_female else Color("#3F6472")
		var hero_cape := Color("#7A946E") if is_female else Color("#56746A")
		_base_coat_col = hero_coat.lerp(coat_col, 0.38)
		_base_cape_col = hero_cape.lerp(accent_col, 0.28)
		_set_shader_tint("Mat_Coat", _base_coat_col)
		_set_shader_tint("Mat_Cape", _base_cape_col)
		_set_shader_tint("Mat_Hair", _base_hair_col)
	elif skin_mat != null:
		skin_mat.albedo_color = skin_col
	apply_age(age)


func _build_p2_modular(registry: AssetRegistry, body_type: int, gender: int, face_id: int, hair_id: int, outfit_id: int, show_bag: bool) -> bool:
	var body_inst := registry.instantiate_p2_body(body_type)
	if body_inst == null:
		return false

	_reset_children()
	uses_external_glb = true
	uses_p2_modular = true
	_body_scale_x = 1.0 # P2 体型差异来自真实骨架与径向变形，不做水平拉伸！
	base_walk_speed_mps = BODY_WALK_SPEEDS[clampi(body_type, 0, BODY_WALK_SPEEDS.size() - 1)]

	pivot = Node3D.new()
	pivot.name = "Pivot"
	add_child(pivot)

	external_model_mount = Node3D.new()
	external_model_mount.name = "ExternalModelMount"
	pivot.add_child(external_model_mount)
	external_model_mount.add_child(body_inst)

	_skeleton = _find_skeleton(body_inst)
	anim_player = _find_anim_player(body_inst)
	_configure_loop_anims(anim_player)

	# 给基础身体（颈/前臂/手/袜/靴）挂手绘 Shader，并单独记录身体皮肤材质以便精确匹配脸型肤色
	_body_mesh = _find_first_mesh_inst(body_inst)
	var body_mats := registry.apply_painterly_character_shader(body_inst)
	_merge_shader_mats(body_mats)
	_body_skin_mats.clear()
	if body_mats.has("Mat_Skin"):
		for sm in (body_mats["Mat_Skin"] as Array):
			if sm is ShaderMaterial:
				_body_skin_mats.append(sm as ShaderMaterial)

	if _skeleton != null:
		_idx_head = _skeleton.find_bone("Head")
		_idx_sp1 = _skeleton.find_bone("Spine.01")
		_idx_sp2 = _skeleton.find_bone("Spine.02")
		_idx_sp3 = _skeleton.find_bone("Spine.03")
		_idx_nk1 = _skeleton.find_bone("Neck.01")
		_idx_nk2 = _skeleton.find_bone("Neck.02")
		_idx_hand_r = _skeleton.find_bone("Hand.R")
		_idx_hand_l = _skeleton.find_bone("Hand.L")

		# 1) 挂载蒙皮服装（跨 GLB 共享 73 骨 Skeleton3D + 局部径向体型贴合 Shape Keys！）
		var outfit_inst := registry.instantiate_p2_outfit(outfit_id)
		if outfit_inst != null:
			_outfit_mesh = _attach_skinned_module(registry, outfit_inst, "P2Outfit")
			if _outfit_mesh != null:
				var fw: Vector3 = BODY_FIT_WEIGHTS[clampi(body_type, 0, BODY_FIT_WEIGHTS.size() - 1)]
				_set_bs(_outfit_mesh, "fit_slim", fw.x)
				_set_bs(_outfit_mesh, "fit_full", fw.y)
				_set_bs(_outfit_mesh, "fit_female", fw.z)
				_capture_base_colors(_outfit_mesh)

		# 2) 脸部保留自己的肤色与表情，和身体共享骨架。
		var face_inst := registry.instantiate_p2_face(face_id)
		if face_inst != null:
			_face_mesh = _attach_skinned_module(registry, face_inst, "P2Face")
			if _face_mesh != null:
				_set_bs(_face_mesh, "smile_warm", 0.45)
				_set_bs(_face_mesh, "fit_female", 1.0 if body_type >= 3 else 0.0)

		# 只给身体、前臂和双手调色，避免重复染色。
		var target_body_skin := FACE_SKIN_TONES[clampi(face_id, 0, FACE_SKIN_TONES.size() - 1)]
		for sm in _body_skin_mats:
			sm.set_shader_parameter("albedo_tint", target_body_skin)

		# 3) 挂载蒙皮立体发型（共享 Head + HairBack.01/02/03 + HairSide.L/R + hat_fit 形态键）
		var hair_inst := registry.instantiate_p2_hair(gender, hair_id)
		if hair_inst != null:
			_hair_mesh = _attach_skinned_module(registry, hair_inst, "P2Hair")
			_set_shader_tint("Mat_Hair", _base_hair_col)

		# 4) 创建 4 个零滚转直立实模装备挂点（Head / Neck.01 / Backpack / Hand.R）
		_head_socket = _create_upright_socket("Head", "SocketHead")
		_neck_socket = _create_upright_socket("Neck.01", "SocketNeck")
		_pack_socket = _create_upright_socket("Backpack", "SocketBackpack")
		_hand_r_socket = _create_hand_tool_socket("Hand.R", "SocketHandR")

		if show_bag:
			_mount_equip_slot("bag", _default_pack_key)

	if anim_player != null and anim_player.has_animation("Idle"):
		anim_player.play("Idle", 0.0)
	_motion.bind(_skeleton, anim_player, _face_mesh, _outfit_mesh)
	return true


func _attach_skinned_module(registry: AssetRegistry, glb_inst: Node3D, tag: String) -> MeshInstance3D:
	var mi := _find_first_mesh_inst(glb_inst)
	if mi == null:
		glb_inst.queue_free()
		return null
	if mi.get_parent() != null:
		mi.get_parent().remove_child(mi)
	mi.owner = null
	mi.name = tag
	_skeleton.add_child(mi)
	mi.transform = Transform3D.IDENTITY
	mi.skeleton = NodePath("..")
	glb_inst.queue_free()
	var mats := registry.apply_painterly_character_shader(mi)
	_merge_shader_mats(mats)
	return mi


func _create_upright_socket(bone_name: String, socket_name: String) -> Node3D:
	if _skeleton == null:
		return null
	var bidx := _skeleton.find_bone(bone_name)
	if bidx < 0:
		return null
	var ba := BoneAttachment3D.new()
	ba.name = "Attach_" + bone_name
	ba.bone_name = bone_name
	_skeleton.add_child(ba)
	var sock := Node3D.new()
	sock.name = socket_name
	# 抵消骨骼 rest 旋转，使装备在静止时严格保持世界直立（+Y 朝上，-Z 朝前）并实时随骨骼摆动！
	sock.basis = _skeleton.get_bone_global_rest(bidx).basis.inverse()
	ba.add_child(sock)
	return sock


func _create_hand_tool_socket(bone_name: String, socket_name: String) -> Node3D:
	if _skeleton == null:
		return null
	var bidx := _skeleton.find_bone(bone_name)
	if bidx < 0:
		return null
	var ba := BoneAttachment3D.new()
	ba.name = "Attach_" + bone_name
	ba.bone_name = bone_name
	_skeleton.add_child(ba)
	var sock := Node3D.new()
	sock.name = socket_name
	# 置于掌心自然握持点并向前伸出工具刃头
	sock.position = Vector3(0.0, 0.048, 0.015)
	sock.basis = _skeleton.get_bone_global_rest(bidx).basis.inverse() * Basis.from_euler(Vector3(0.18, 0.0, 0.0))
	ba.add_child(sock)
	return sock


func _mount_equip_slot(slot: String, equip_key: String) -> void:
	if _registry == null or not uses_p2_modular:
		return
	match slot:
		"hat":
			if _cur_hat_key == equip_key:
				return
			_cur_hat_key = equip_key
			if _mounted_hat != null and is_instance_valid(_mounted_hat):
				_mounted_hat.queue_free()
				_mounted_hat = null
			var has_hat := not equip_key.is_empty()
			if _hair_mesh != null:
				_set_bs(_hair_mesh, "hat_fit", 1.0 if has_hat else 0.0)
			if has_hat and _head_socket != null:
				var inst := _registry.instantiate_p2_equip(equip_key)
				if inst != null:
					_head_socket.add_child(inst)
					_apply_equip_shader_and_fade(inst)
					_mounted_hat = inst
		"scarf":
			if _cur_scarf_key == equip_key:
				return
			_cur_scarf_key = equip_key
			if _mounted_scarf != null and is_instance_valid(_mounted_scarf):
				_mounted_scarf.queue_free()
				_mounted_scarf = null
			if not equip_key.is_empty() and _neck_socket != null:
				var inst := _registry.instantiate_p2_equip(equip_key)
				if inst != null:
					_neck_socket.add_child(inst)
					_apply_equip_shader_and_fade(inst)
					_mounted_scarf = inst
		"bag":
			if _cur_pack_key == equip_key:
				return
			_cur_pack_key = equip_key
			if _mounted_pack != null and is_instance_valid(_mounted_pack):
				_mounted_pack.queue_free()
				_mounted_pack = null
			if not equip_key.is_empty() and _pack_socket != null:
				var inst := _registry.instantiate_p2_equip(equip_key)
				if inst != null:
					_pack_socket.add_child(inst)
					_apply_equip_shader_and_fade(inst)
					_mounted_pack = inst
		"tool":
			if _cur_tool_key == equip_key:
				return
			_cur_tool_key = equip_key
			if _mounted_tool != null and is_instance_valid(_mounted_tool):
				_mounted_tool.queue_free()
				_mounted_tool = null
			if not equip_key.is_empty() and _hand_r_socket != null:
				var inst := _registry.instantiate_p2_equip(equip_key)
				if inst != null:
					_hand_r_socket.add_child(inst)
					_apply_equip_shader_and_fade(inst)
					_mounted_tool = inst


func _apply_equip_shader_and_fade(inst: Node3D) -> void:
	if _registry == null or inst == null:
		return
	var emats := _registry.apply_painterly_character_shader(inst)
	# 换下的围巾、手杖会在帧尾逐层释放。由挂件根节点持有覆写材质，直到子网格退出。
	inst.set_meta(&"character_materials", emats)
	for k in emats.keys():
		for sm in (emats[k] as Array):
			if sm is ShaderMaterial:
				(sm as ShaderMaterial).set_shader_parameter("fade_alpha", _fade_alpha)


func _reset_children() -> void:
	_motion = TravelerMotion.new()
	for c in get_children().duplicate():
		c.queue_free()
	_shader_mats.clear()
	anim_player = null
	_skeleton = null
	_body_mesh = null
	_outfit_mesh = null
	_face_mesh = null
	_hair_mesh = null
	_head_socket = null
	_neck_socket = null
	_pack_socket = null
	_hand_r_socket = null
	_mounted_hat = null
	_mounted_scarf = null
	_mounted_pack = null
	_mounted_tool = null
	_cur_hat_key = ""
	_cur_scarf_key = ""
	_cur_pack_key = ""
	_cur_tool_key = ""
	_body_skin_mats.clear()
	_last_written_q.clear()
	_last_applied_q.clear()
	_has_explicit_tool = false
	uses_external_glb = false
	uses_p2_modular = false
	_has_applied_initial_phase = false
	_seated_hold = false
	_seated_clip = ""
	_seated_reached_hold = false


func build(registry: AssetRegistry, coat_col: Color, accent_col: Color, hair_col: Color, show_bag: bool = true, is_female: bool = false) -> void:
	_reset_children()
	_is_female_rig = is_female
	base_walk_speed_mps = 1.1160 if is_female else 1.1625

	_base_coat_col = coat_col
	_base_hair_col = hair_col
	_base_pants_col = Color("#5C493D") if is_female else Color("#5B5242")
	_base_boot_col = Color("#7E4C2B") if is_female else Color("#724426")
	_base_pack_col = Color("#C99E5E") if is_female else Color("#B8905E")

	pivot = Node3D.new()
	add_child(pivot)

	external_model_mount = Node3D.new()
	external_model_mount.name = "ExternalModelMount"
	pivot.add_child(external_model_mount)

	# 回退至 P0 整体 GLB
	if registry != null:
		var glb_inst := registry.instantiate_character(is_female)
		if glb_inst != null:
			uses_external_glb = true
			external_model_mount.add_child(glb_inst)
			_shader_mats = registry.apply_painterly_character_shader(glb_inst)
			anim_player = _find_anim_player(glb_inst)
			_configure_loop_anims(anim_player)
			if anim_player != null and anim_player.has_animation("Idle"):
				anim_player.play("Idle", 0.0)
			return

	# 最终缺资产回退：低模方块占位
	coat_mat = registry.make_flat_mat(coat_col, 0.85)
	accent_mat = registry.make_flat_mat(accent_col, 0.80)
	hair_mat = registry.make_flat_mat(hair_col, 0.90)
	skin_mat = registry.make_flat_mat(Color(0.92, 0.78, 0.66), 0.78)
	pants_mat = registry.make_flat_mat(_base_pants_col, 0.90)
	boot_mat = registry.make_flat_mat(_base_boot_col, 0.88)
	hat_mat = registry.make_flat_mat(Color(0.90, 0.78, 0.44), 0.90)
	bag_mat = registry.make_flat_mat(Color(0.62, 0.44, 0.26), 0.90)

	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.42, 0.64, 0.24)
	torso.mesh = tm
	torso.material_override = coat_mat
	torso.position = Vector3(0.0, 1.06, 0.0)
	pivot.add_child(torso)

	var scarf := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.44, 0.12, 0.28)
	scarf.mesh = sm
	scarf.material_override = accent_mat
	scarf.position = Vector3(0.0, 1.38, 0.0)
	pivot.add_child(scarf)

	head_node = Node3D.new()
	head_node.position = Vector3(0.0, 1.60, 0.0)
	pivot.add_child(head_node)

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.17
	hm.height = 0.36
	hm.radial_segments = 8
	hm.rings = 5
	head.mesh = hm
	head.material_override = skin_mat
	head_node.add_child(head)

	var hair := MeshInstance3D.new()
	var hrm := SphereMesh.new()
	hrm.radius = 0.185
	hrm.height = 0.24
	hrm.radial_segments = 8
	hrm.rings = 4
	hair.mesh = hrm
	hair.material_override = hair_mat
	hair.position = Vector3(0.0, 0.06, 0.02)
	head_node.add_child(hair)

	hat_mesh = MeshInstance3D.new()
	var brim := CylinderMesh.new()
	brim.top_radius = 0.18
	brim.bottom_radius = 0.34
	brim.height = 0.12
	brim.radial_segments = 9
	hat_mesh.mesh = brim
	hat_mesh.material_override = hat_mat
	hat_mesh.position = Vector3(0.0, 0.17, 0.0)
	hat_mesh.visible = false
	head_node.add_child(hat_mesh)

	bag_mesh = MeshInstance3D.new()
	var bgm := BoxMesh.new()
	bgm.size = Vector3(0.32, 0.42, 0.20)
	bag_mesh.mesh = bgm
	bag_mesh.material_override = bag_mat
	bag_mesh.position = Vector3(0.0, 1.08, 0.22)
	bag_mesh.visible = show_bag
	pivot.add_child(bag_mesh)

	leg_l = _make_limb(Vector3(-0.11, 0.72, 0.0), Vector3(0.14, 0.68, 0.15), pants_mat, boot_mat)
	leg_r = _make_limb(Vector3(0.11, 0.72, 0.0), Vector3(0.14, 0.68, 0.15), pants_mat, boot_mat)
	arm_l = _make_limb(Vector3(-0.29, 1.32, 0.0), Vector3(0.11, 0.56, 0.11), coat_mat, skin_mat)
	arm_r = _make_limb(Vector3(0.29, 1.32, 0.0), Vector3(0.11, 0.56, 0.11), coat_mat, skin_mat)
	pivot.add_child(leg_l)
	pivot.add_child(leg_r)
	pivot.add_child(arm_l)
	pivot.add_child(arm_r)

	tool_mesh = MeshInstance3D.new()
	var tlm := BoxMesh.new()
	tlm.size = Vector3(0.06, 0.42, 0.08)
	tool_mesh.mesh = tlm
	tool_mesh.material_override = registry.make_flat_mat(Color(0.72, 0.74, 0.78), 0.45)
	tool_mesh.position = Vector3(0.0, -0.58, -0.14)
	tool_mesh.rotation.x = 0.6
	tool_mesh.visible = false
	arm_r.add_child(tool_mesh)


func _merge_shader_mats(src: Dictionary) -> void:
	for k in src.keys():
		if not _shader_mats.has(k):
			_shader_mats[k] = []
		for sm in (src[k] as Array):
			(_shader_mats[k] as Array).append(sm)


func _capture_base_colors(mi: MeshInstance3D) -> void:
	var c_coat := _extract_mat_color(mi, "Mat_Coat")
	if c_coat.r >= 0.0:
		_base_coat_col = c_coat
	var c_cape := _extract_mat_color(mi, "Mat_Cape")
	if c_cape.r >= 0.0:
		_base_cape_col = c_cape
	var c_pants := _extract_mat_color(mi, "Mat_Pants")
	if c_pants.r >= 0.0:
		_base_pants_col = c_pants


func _extract_mat_color(mi: MeshInstance3D, mat_name: String) -> Color:
	if mi == null or mi.mesh == null:
		return Color(-1, -1, -1)
	for si in range(mi.mesh.get_surface_count()):
		var bm := mi.mesh.surface_get_material(si)
		if bm is StandardMaterial3D and bm.resource_name.trim_prefix("Atelier_") == mat_name:
			return (bm as StandardMaterial3D).albedo_color
	return Color(-1, -1, -1)


func _set_bs(mi: MeshInstance3D, bs_name: String, value: float) -> void:
	if mi == null:
		return
	var idx := mi.find_blend_shape_by_name(bs_name)
	if idx >= 0:
		mi.set_blend_shape_value(idx, value)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null


func _find_first_mesh_inst(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for c in node.get_children():
		var r := _find_first_mesh_inst(c)
		if r != null:
			return r
	return null


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var r := _find_anim_player(c)
		if r != null:
			return r
	return null


func _configure_loop_anims(ap: AnimationPlayer) -> void:
	if ap == null:
		return
	var loop_names := ["Idle", "Walk", "HoldHands_Walk_R", "HoldHands_Walk_L", "HoldHands_Idle_R", "HoldHands_Idle_L"]
	for aname in ap.get_animation_list():
		var anim := ap.get_animation(aname)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR if (String(aname) in loop_names) else Animation.LOOP_NONE


func set_fade_alpha(alpha: float) -> void:
	## 4x4 Bayer 屏幕空间平滑淡入淡出（同步驱动身体/脸/发/服装与全部挂点装备，无透明深度穿帮）
	_fade_alpha = clampf(alpha, 0.0, 1.0)
	visible = _fade_alpha > 0.005
	for k in _shader_mats.keys():
		for sm in (_shader_mats[k] as Array):
			if sm is ShaderMaterial:
				(sm as ShaderMaterial).set_shader_parameter("fade_alpha", _fade_alpha)
	for eq in [_mounted_hat, _mounted_scarf, _mounted_pack, _mounted_tool]:
		if eq != null and is_instance_valid(eq):
			_set_fade_recursive(eq, _fade_alpha)


func _set_fade_recursive(node: Node, alpha: float) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var mat := mi.get_surface_override_material(si)
				if mat is ShaderMaterial:
					(mat as ShaderMaterial).set_shader_parameter("fade_alpha", alpha)
	for c in node.get_children():
		_set_fade_recursive(c, alpha)


func set_holding_hands(enabled: bool, use_right_hand: bool) -> void:
	_holding_hands = enabled
	_hold_right_hand = use_right_hand


func set_hand_goal(point: Vector3, weight: float) -> void:
	_motion.set_hand_goal(point, weight)


func face_chat_partner(on_right: bool) -> void:
	_motion.partner_side = 1.0 if on_right else -1.0


func set_expression_smile(smile_w: float, hold_sec: float = 1.6) -> void:
	_expr_smile_target = clampf(smile_w, 0.0, 1.0)
	_expr_override_timer = maxf(hold_sec, 0.1)


func play_one_shot(clip_name: String, blend_sec: float = 0.16, smile_w: float = -1.0, speed: float = 1.0) -> float:
	## 播放单次交互/拾取骨架动画，播放完毕自动无缝回归行路或牵手状态
	var safe_speed := maxf(speed, 0.1)
	if not uses_external_glb or anim_player == null or not anim_player.has_animation(clip_name):
		if smile_w >= 0.0:
			set_expression_smile(smile_w, 1.8 / safe_speed)
		return 0.0
	var anim := anim_player.get_animation(clip_name)
	var dur := (anim.length / safe_speed) if anim != null else (1.0 / safe_speed)
	if smile_w >= 0.0:
		set_expression_smile(smile_w, maxf(1.8, dur))
	_one_shot_clip = clip_name
	_one_shot_remaining = dur
	anim_player.speed_scale = safe_speed
	anim_player.play(clip_name, blend_sec)
	apply_posture_overrides()
	return dur


func is_playing_one_shot() -> bool:
	return _one_shot_remaining > 0.0 and not _one_shot_clip.is_empty()


func clear_one_shot() -> void:
	_one_shot_clip = ""
	_one_shot_remaining = 0.0
	stop_seated_hold()


func is_seated_hold() -> bool:
	return _seated_hold


func start_seated_hold(clip_name: String = "SitBack_Rest", blend_sec: float = 0.42, smile_w: float = 0.72, speed: float = 0.5) -> void:
	## 以指定倍速（默认 0.5x 减半）轻柔坐下并定格保持在坐姿休息中段，直至离开篝火调用 stop_seated_hold()
	if smile_w >= 0.0:
		set_expression_smile(smile_w, 999.0)
	_one_shot_clip = ""
	_one_shot_remaining = 0.0
	_seated_hold = true
	_seated_clip = clip_name
	_seated_speed = clampf(speed, 0.15, 1.5)
	_seated_reached_hold = false
	if uses_external_glb and anim_player != null:
		var resolved := clip_name
		if not anim_player.has_animation(resolved):
			for cname in anim_player.get_animation_list():
				if String(cname).to_lower().contains("sit"):
					resolved = String(cname)
					break
		_seated_clip = resolved
		if anim_player.has_animation(resolved):
			var anim := anim_player.get_animation(resolved)
			_seated_hold_pos = (anim.length * 0.50) if anim != null else 0.9
			if anim_player.current_animation == resolved:
				anim_player.stop(false)
			anim_player.speed_scale = _seated_speed
			anim_player.play(resolved, blend_sec)
			apply_posture_overrides()


func stop_seated_hold() -> void:
	if not _seated_hold:
		return
	_seated_hold = false
	_seated_clip = ""
	_seated_reached_hold = false
	_expr_override_timer = minf(_expr_override_timer, 0.25)
	if anim_player != null:
		anim_player.speed_scale = 1.0


func get_hand_world_pos(is_right: bool) -> Vector3:
	if uses_p2_modular and _skeleton != null:
		var bidx := _idx_hand_r if is_right else _idx_hand_l
		if bidx >= 0:
			var gp := _skeleton.get_bone_global_pose(bidx)
			# 沿手掌心偏出约 5cm，让 3D 代理道具稳稳托在指掌间
			var palm_local := gp.origin + gp.basis.y * 0.055
			return _skeleton.to_global(palm_local)
	var sgn := 1.0 if is_right else -1.0
	return to_global(Vector3(sgn * 0.30 * _height_scale, 0.78 * _height_scale, -0.22))


func get_backpack_mouth_world_pos() -> Vector3:
	if _pack_socket != null and is_instance_valid(_pack_socket):
		return _pack_socket.global_position + Vector3(0.0, 0.14 * _height_scale, 0.0)
	return to_global(Vector3(0.0, 1.32 * _height_scale, 0.22))


func get_mouth_world_pos() -> Vector3:
	if uses_p2_modular and _skeleton != null and _idx_head >= 0:
		var gp := _skeleton.get_bone_global_pose(_idx_head)
		return _skeleton.to_global(gp.origin + Vector3(0.0, 0.05, 0.0)) + global_basis * Vector3(0.0, 0.02, -0.14)
	return to_global(Vector3(0.0, 1.48 * _height_scale, -0.14))


func trigger_pack_bounce(strength: float = 0.16) -> void:
	_pack_bounce_t = 0.001
	_pack_bounce_strength = clampf(strength, 0.04, 0.28)


var _emote_bubble: EmoteBubble3D = null


func show_emote(emote_id: String, duration: float = 2.4) -> void:
	if _emote_bubble == null or not is_instance_valid(_emote_bubble):
		_emote_bubble = EmoteBubble3D.new()
		_emote_bubble.name = "EmoteBubble3D"
		add_child(_emote_bubble)
	var head_y: float = (1.68 if _is_female_rig else 1.78) * _height_scale + 0.42
	_emote_bubble.show_emote(emote_id, Vector3(0.0, head_y, 0.0), duration)


func show_good_emote(prefer: String = "", duration: float = 2.4) -> void:
	show_emote(EmoteBubble3D.pick_good_emote(prefer), duration)


func show_bad_emote(prefer: String = "", duration: float = 2.4) -> void:
	show_emote(EmoteBubble3D.pick_bad_emote(prefer), duration)


func hide_emote() -> void:
	if _emote_bubble != null and is_instance_valid(_emote_bubble):
		_emote_bubble.hide_immediately()


func get_bubble_anchor_world_pos() -> Vector3:
	return global_position + Vector3(0.0, (1.68 if _is_female_rig else 1.78) * _height_scale, 0.0)


func is_screen_point_hit(cam: Camera3D, screen_pos: Vector2, pad_px: float = 20.0) -> bool:
	if cam == null or not is_visible_in_tree() or _fade_alpha < 0.25:
		return false
	var h := (1.65 if _is_female_rig else 1.75) * _height_scale
	var samples := [
		global_position + Vector3(0.0, 0.10, 0.0),
		global_position + Vector3(0.0, h * 0.50, 0.0),
		global_position + Vector3(0.0, h, 0.0),
		global_position + Vector3(-0.30, h * 0.55, 0.0),
		global_position + Vector3(0.30, h * 0.55, 0.0),
		global_position + Vector3(0.0, h * 0.55, -0.28),
		global_position + Vector3(0.0, h * 0.55, 0.28),
	]
	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	var valid := 0
	for pt in samples:
		if cam.is_position_behind(pt):
			continue
		var sp := cam.unproject_position(pt)
		min_p.x = minf(min_p.x, sp.x)
		min_p.y = minf(min_p.y, sp.y)
		max_p.x = maxf(max_p.x, sp.x)
		max_p.y = maxf(max_p.y, sp.y)
		valid += 1
	if valid < 2:
		return false
	var rect := Rect2(min_p - Vector2(pad_px, pad_px * 0.7), (max_p - min_p) + Vector2(pad_px * 2.0, pad_px * 1.4))
	return rect.has_point(screen_pos)


func _set_shader_tint(mat_name: String, col: Color) -> void:
	if not _shader_mats.has(mat_name):
		return
	for sm in (_shader_mats[mat_name] as Array):
		if sm is ShaderMaterial:
			(sm as ShaderMaterial).set_shader_parameter("albedo_tint", col)


func _make_limb(joint_pos: Vector3, sz: Vector3, main_mat: Material, tip_mat: Material) -> Node3D:
	var joint := Node3D.new()
	joint.position = joint_pos
	var limb := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	limb.mesh = bm
	limb.material_override = main_mat
	limb.position = Vector3(0.0, -sz.y * 0.5, 0.0)
	joint.add_child(limb)

	var tip := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(sz.x * 1.05, sz.y * 0.22, sz.z * 1.2)
	tip.mesh = tm
	tip.material_override = tip_mat
	tip.position = Vector3(0.0, -sz.y * 0.92, -0.02)
	joint.add_child(tip)
	return joint


func apply_age(age: int) -> void:
	## 4 档真实人生年龄预设：少年(10-19) / 青年(20-29) / 中年(30-49) / 老年(50-79)
	_current_age = age
	if pivot == null:
		return

	var teen_w := 0.0
	var mid_w := 0.0
	var eld_w := 0.0
	_width_scale = 1.0
	_head_scale = 1.0
	_elder_stoop = 0.0

	if age < 20:
		# 少年（10-19）：自然少年身高与约 5.8 头身比例，绝非 Q 版大头娃娃！
		var u := clampf(float(age - 10) / 9.0, 0.0, 1.0)
		_height_scale = lerpf(0.86, 0.93, u)
		_head_scale = lerpf(1.09, 1.04, u)
		teen_w = 1.0 - 0.35 * u
	elif age < 30:
		# 青年（20-29）：舒展挺拔标准比例
		_height_scale = 1.00
		_head_scale = 1.00
	elif age < 50:
		# 中年（30-49）：体态沉稳，轮廓略成熟
		var u := clampf(float(age - 30) / 19.0, 0.0, 1.0)
		_height_scale = 1.01
		_width_scale = lerpf(1.01, 1.035, u)
		mid_w = 0.65 + 0.35 * u
	else:
		# 老年（50-79）：身高轻收、柔和脊柱三段自然微倾、霜白银发
		var u := clampf(float(age - 50) / 29.0, 0.0, 1.0)
		_height_scale = lerpf(0.97, 0.93, u)
		_elder_stoop = lerpf(0.45, 1.00, u)
		eld_w = 0.65 + 0.35 * u

	# 银发渐变（44 岁起出现微霜，55+ 温和暖银；老年切去深栗贴图避免暗灰脏色）
	var silver_t := clampf(float(age - 44) / 14.0, 0.0, 1.0)
	if uses_external_glb and _shader_mats.has("Mat_Hair"):
		for sm in (_shader_mats["Mat_Hair"] as Array):
			if sm is ShaderMaterial:
				var s_mat := sm as ShaderMaterial
				if _registry != null and s_mat.shader == _registry.traveler_shader:
					s_mat.set_shader_parameter("silver", silver_t)
					s_mat.set_shader_parameter("albedo_tint", _base_hair_col)
				elif silver_t >= 0.75:
					s_mat.set_shader_parameter("use_albedo_tex", 0.0)
					s_mat.set_shader_parameter("albedo_tint", Color(0.84, 0.84, 0.87))
				elif silver_t > 0.01:
					s_mat.set_shader_parameter("use_albedo_tex", 1.0)
					s_mat.set_shader_parameter("albedo_tint", _base_hair_col.lerp(Color(1.45, 1.44, 1.46), silver_t))
				else:
					s_mat.set_shader_parameter("use_albedo_tex", 1.0)
					s_mat.set_shader_parameter("albedo_tint", _base_hair_col)
	elif hair_mat != null:
		hair_mat.albedo_color = _base_hair_col.lerp(Color(0.82, 0.82, 0.85), silver_t)

	if uses_p2_modular:
		if _face_mesh != null:
			_set_bs(_face_mesh, "age_teen", teen_w)
			_set_bs(_face_mesh, "age_middle", mid_w)
			_set_bs(_face_mesh, "age_elder", eld_w)
		# 参考图老年温情配置：58 岁以上自动搭暖姜黄围巾，未持采集工具时配木质旅途手杖！
		_mount_equip_slot("scarf", "equip_elder_scarf" if age >= 58 else "")
		if not _has_explicit_tool:
			_mount_equip_slot("tool", "equip_elder_staff" if age >= 58 else "")

	pivot.scale = Vector3(_body_scale_x * _width_scale * _height_scale, _height_scale, _width_scale * _height_scale)
	apply_posture_overrides()


func apply_posture_overrides() -> void:
	## 叠加少年真实头身比与老年三段脊柱柔和前倾（100% 幂等，静帧/暂停/跨帧均不累积翻折，且绝不破坏 2-Bone IK 足部锁地！）
	if not uses_p2_modular or _skeleton == null:
		return
	if _idx_head >= 0:
		_skeleton.set_bone_pose_scale(_idx_head, Vector3.ONE * _head_scale)
	# Godot +X 右手定则：绕 +X 负角向前倾(-Z)，正角向后仰(+Z)
	_set_additive_bone_pitch(_idx_sp1, deg_to_rad(-4.2 * _elder_stoop))
	_set_additive_bone_pitch(_idx_sp2, deg_to_rad(-5.8 * _elder_stoop))
	_set_additive_bone_pitch(_idx_sp3, deg_to_rad(-5.0 * _elder_stoop))
	_set_additive_bone_pitch(_idx_nk1, deg_to_rad(5.6 * _elder_stoop))
	_set_additive_bone_pitch(_idx_nk2, deg_to_rad(4.2 * _elder_stoop))


func _set_additive_bone_pitch(bidx: int, pitch_rad: float) -> void:
	if bidx < 0 or _skeleton == null:
		return
	var q_cur := _skeleton.get_bone_pose_rotation(bidx)
	var q_base := q_cur
	if _last_written_q.has(bidx) and q_cur.is_equal_approx(_last_written_q[bidx] as Quaternion):
		q_base = (q_cur * (_last_applied_q[bidx] as Quaternion).inverse()).normalized()
	var q_add := Quaternion(Vector3.RIGHT, pitch_rad) if absf(pitch_rad) > 0.0001 else Quaternion.IDENTITY
	var q_new := (q_base * q_add).normalized()
	_skeleton.set_bone_pose_rotation(bidx, q_new)
	_last_written_q[bidx] = q_new
	_last_applied_q[bidx] = q_add


func apply_equipment_visuals(equipment: Dictionary) -> void:
	if uses_p2_modular:
		# 1) 帽子实模挂点（自动联动发型 hat_fit 形态键，绝不穿模！）
		var hat: Dictionary = equipment.get("hat", {})
		if not hat.is_empty() and int(hat.get("durability", 1)) > 0:
			var hid := String(hat.get("item_id", "E01"))
			_mount_equip_slot("hat", "equip_hat_E02" if hid == "E02" else "equip_hat_E01")
		else:
			_mount_equip_slot("hat", "")

		# 2) 三档背包实模挂点（E09 / E10 / E11 / basket / satchel）
		var bag_eq: Dictionary = equipment.get("bag", {})
		if not bag_eq.is_empty():
			var bid := String(bag_eq.get("item_id", "E09"))
			if bid == "basket":
				_mount_equip_slot("bag", "equip_pack_basket")
			elif bid == "satchel":
				_mount_equip_slot("bag", "equip_pack_satchel")
			elif bid == "E11":
				_mount_equip_slot("bag", "equip_pack_E11")
			elif bid == "E10":
				_mount_equip_slot("bag", "equip_pack_E10")
			else:
				_mount_equip_slot("bag", "equip_pack_E09")
		else:
			_mount_equip_slot("bag", _default_pack_key if _show_default_bag else "")

		# 3) 手持采集工具实模挂点（T03 / T05，老年空手自动保留手杖）
		var tool_eq: Dictionary = equipment.get("tool", {})
		if not tool_eq.is_empty() and int(tool_eq.get("durability", 1)) > 0:
			_has_explicit_tool = true
			var tid := String(tool_eq.get("item_id", "T03"))
			var tkey := "equip_tool_T05" if tid == "T05" else "equip_tool_T03"
			_mount_equip_slot("tool", tkey)
		else:
			_has_explicit_tool = false
			_mount_equip_slot("tool", "equip_elder_staff" if _current_age >= 58 else "")

		# 4) 外套 / 裤子 / 鞋子材质工艺切换反馈
		var coat: Dictionary = equipment.get("coat", {})
		if not coat.is_empty() and int(coat.get("durability", 1)) > 0:
			var ccol := Color("#4B362A") if String(coat.get("item_id", "")) == "E04" else Color("#5F5544")
			_set_shader_tint("Mat_Coat", ccol)
		else:
			_set_shader_tint("Mat_Coat", _base_coat_col)

		var pants: Dictionary = equipment.get("pants", {})
		if not pants.is_empty() and int(pants.get("durability", 1)) > 0:
			var ptcol := Color("#483424") if String(pants.get("item_id", "")) == "E06" else Color("#544C40")
			_set_shader_tint("Mat_Pants", ptcol)
		else:
			_set_shader_tint("Mat_Pants", _base_pants_col)

		var shoes: Dictionary = equipment.get("shoes", {})
		if not shoes.is_empty() and int(shoes.get("durability", 1)) > 0:
			var bcol := Color("#3B2417") if String(shoes.get("item_id", "")) == "E08" else Color("#7A5233")
			_set_shader_tint("Mat_Boots", bcol)
		else:
			_set_shader_tint("Mat_Boots", _base_boot_col)
		return

	if uses_external_glb:
		var bag_eq: Dictionary = equipment.get("bag", {})
		if not bag_eq.is_empty():
			var bid := String(bag_eq.get("item_id", "E09"))
			var pcol := Color("#6E482C") if bid == "E11" else (Color("#8C623B") if bid == "E10" else _base_pack_col)
			_set_shader_tint("Mat_Pack", pcol)
		else:
			_set_shader_tint("Mat_Pack", _base_pack_col)

		var coat: Dictionary = equipment.get("coat", {})
		if not coat.is_empty() and int(coat.get("durability", 0)) > 0:
			var ccol := Color("#4B362A") if String(coat.get("item_id", "")) == "E04" else Color("#5F5544")
			_set_shader_tint("Mat_Coat", ccol)
		else:
			_set_shader_tint("Mat_Coat", _base_coat_col)

		var pants: Dictionary = equipment.get("pants", {})
		if not pants.is_empty() and int(pants.get("durability", 0)) > 0:
			var ptcol := Color("#483424") if String(pants.get("item_id", "")) == "E06" else Color("#544C40")
			_set_shader_tint("Mat_Pants", ptcol)
		else:
			_set_shader_tint("Mat_Pants", _base_pants_col)

		var shoes: Dictionary = equipment.get("shoes", {})
		if not shoes.is_empty() and int(shoes.get("durability", 0)) > 0:
			var bcol := Color("#3B2417") if String(shoes.get("item_id", "")) == "E08" else Color("#7A5233")
			_set_shader_tint("Mat_Boots", bcol)
		else:
			_set_shader_tint("Mat_Boots", _base_boot_col)
		return

	# 降级占位模式穿脱外观反馈
	if hat_mesh != null:
		var hat: Dictionary = equipment.get("hat", {})
		var has_hat := not hat.is_empty() and int(hat.get("durability", 0)) > 0
		hat_mesh.visible = has_hat
		if has_hat:
			hat_mat.albedo_color = Color(0.46, 0.30, 0.18) if String(hat.get("item_id", "")) == "E02" else Color(0.90, 0.78, 0.44)

	if bag_mesh != null:
		var bag_eq: Dictionary = equipment.get("bag", {})
		var has_bag := not bag_eq.is_empty()
		bag_mesh.visible = has_bag
		if has_bag:
			var bid := String(bag_eq.get("item_id", "E09"))
			bag_mesh.scale = Vector3(1.28, 1.32, 1.30) if bid == "E11" else (Vector3(1.12, 1.15, 1.14) if bid == "E10" else Vector3.ONE)
			bag_mat.albedo_color = Color(0.44, 0.28, 0.16) if bid == "E11" else (Color(0.56, 0.38, 0.22) if bid == "E10" else Color(0.66, 0.54, 0.36))

	if coat_mat != null:
		var coat: Dictionary = equipment.get("coat", {})
		if not coat.is_empty() and int(coat.get("durability", 0)) > 0:
			coat_mat.albedo_color = Color(0.30, 0.22, 0.18) if String(coat.get("item_id", "")) == "E04" else Color(0.50, 0.44, 0.36)
		else:
			coat_mat.albedo_color = _base_coat_col

	if pants_mat != null:
		var pants: Dictionary = equipment.get("pants", {})
		if not pants.is_empty() and int(pants.get("durability", 0)) > 0:
			pants_mat.albedo_color = Color(0.36, 0.24, 0.16) if String(pants.get("item_id", "")) == "E06" else Color(0.42, 0.38, 0.32)
		else:
			pants_mat.albedo_color = _base_pants_col

	if boot_mat != null:
		var shoes: Dictionary = equipment.get("shoes", {})
		if not shoes.is_empty() and int(shoes.get("durability", 0)) > 0:
			boot_mat.albedo_color = Color(0.20, 0.12, 0.08) if String(shoes.get("item_id", "")) == "E08" else Color(0.46, 0.34, 0.22)
		else:
			boot_mat.albedo_color = _base_boot_col

	if tool_mesh != null:
		var tool_eq: Dictionary = equipment.get("tool", {})
		tool_mesh.visible = not tool_eq.is_empty() and int(tool_eq.get("durability", 0)) > 0


func animate_walk_locked(walking: bool, world_speed_mps: float, initial_phase_offset: float = 0.0) -> void:
	if pivot == null:
		return
	if uses_external_glb and anim_player != null:
		var effective_base := base_walk_speed_mps * maxf(_height_scale, 0.5)
		_motion.walk_rate = clampf(world_speed_mps / maxf(effective_base, 0.2), 0.35, 3.2) if walking and not _seated_hold else 0.0
		if _seated_hold or is_playing_one_shot():
			apply_posture_overrides()
			return
		var target := "Walk" if walking else "Idle"
		if _holding_hands:
			var hh := ("HoldHands_Walk_" if walking else "HoldHands_Idle_") + ("R" if _hold_right_hand else "L")
			if anim_player.has_animation(hh):
				target = hh
		if anim_player.has_animation(target):
			if walking:
				anim_player.speed_scale = _motion.walk_rate
			else:
				anim_player.speed_scale = 0.95 if _is_female_rig else 1.0
			if anim_player.current_animation != target or not anim_player.is_playing():
				anim_player.play(target, 0.24)
				if walking and _motion.walking_gesture:
					anim_player.seek(_motion.phase, true)
				elif walking and initial_phase_offset > 0.0 and not _has_applied_initial_phase:
					_has_applied_initial_phase = true
					anim_player.seek(fposmod(initial_phase_offset, maxf(anim_player.current_animation_length, 0.1)), true)
		apply_posture_overrides()
		return

	# 降级占位模式动画
	if leg_l != null and leg_r != null:
		var swing := sin(Time.get_ticks_msec() * 0.0065) * 0.46 if walking else 0.0
		leg_l.rotation.x = swing
		leg_r.rotation.x = -swing
		arm_l.rotation.x = -swing * 0.72
		arm_r.rotation.x = swing * 0.72
		pivot.position.y = absf(sin(Time.get_ticks_msec() * 0.0065)) * 0.065 if walking else 0.0


func animate_walk(phase_t: float, walking: bool) -> void:
	if uses_external_glb:
		animate_walk_locked(walking, base_walk_speed_mps * _height_scale)
		return
	if pivot == null or leg_l == null:
		return
	var swing := sin(phase_t) * 0.46 if walking else 0.0
	leg_l.rotation.x = swing
	leg_r.rotation.x = -swing
	arm_l.rotation.x = -swing * 0.72
	arm_r.rotation.x = swing * 0.72
	pivot.position.y = absf(sin(phase_t)) * 0.065 if walking else 0.0
