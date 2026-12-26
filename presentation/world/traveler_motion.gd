extends RefCounted
## 角色的局部动作。由 CharacterRigView 在动画和年龄体态应用后调用。
## 身体、衣服或脸来自旧版时，只应用该模块具备的轨道与形态键。

var walk_rate := 0.0
var phase := 0.0
var walking_gesture := false
var partner_side := 0.0
var _head := -1
var _authored_head := Quaternion.IDENTITY
var _last_head := Quaternion.IDENTITY
var _turning := false
var _rig: Skeleton3D
var _player: AnimationPlayer
var _coat: MeshInstance3D
var _face: MeshInstance3D
var _walk: Animation
var _leg_tracks: Dictionary[int, int] = {}
var _shins: Dictionary[String, int] = {}
var _arms: Dictionary[String, PackedInt32Array] = {}
var _hand_goal := Vector3.ZERO
var _grip := 0.0


func bind(rig: Skeleton3D, player: AnimationPlayer, face: MeshInstance3D, coat: MeshInstance3D) -> void:
	if rig == null or player == null:
		return
	_rig = rig
	_head = rig.find_bone("Head")
	_player = player
	_face = face
	_coat = coat
	for side in ["L", "R"]:
		_shins[side] = rig.find_bone("Shin." + side)
		_arms[side] = PackedInt32Array([rig.find_bone("UpperArm." + side),
			rig.find_bone("Forearm." + side), rig.find_bone("Hand." + side)])
	if player.has_animation("Walk"):
		_walk = player.get_animation("Walk")
		for track in _walk.get_track_count():
			var path := _walk.track_get_path(track)
			if path.get_subname_count() != 1:
				continue
			var bone := String(path.get_subname(0))
			if bone.get_slice(".", 0) in ["Hips", "Thigh", "Shin", "Foot", "Toe", "Toes"]:
				var idx := rig.find_bone(bone)
				if idx >= 0:
					_leg_tracks[track] = idx


func set_hand_goal(point: Vector3, weight: float) -> void:
	_hand_goal = point
	_grip = clampf(weight, 0.0, 1.0)


func update(delta: float, blink: float) -> void:
	if _player == null:
		return
	var clip := _player.current_animation
	var t := _player.current_animation_position if not clip.is_empty() else 0.0
	var u := t / maxf(_player.current_animation_length, 0.001) if not clip.is_empty() else 0.0
	var edge := minf(u, 1.0 - u)
	var talking := clip == "Chat_Talk"
	if not talking:
		partner_side = 0.0
	var reply := smoothstep(0.36, 0.54, u)
	var focus := smoothstep(0.01, 0.2, edge)
	if _head >= 0 and (partner_side != 0.0 or _turning):
		# 头部保留原动作的点头节奏，行走与说话的交接帧不重复叠加转角。
		var base := _rig.get_bone_pose_rotation(_head)
		if _turning and base.is_equal_approx(_last_head):
			base = _authored_head
		_authored_head = base
		var yaw := -partner_side * focus * (0.73 + 0.065 * sin(6.0 * t))
		var nod := focus * (0.052 * sin(10.0 * t) - 0.055 * partner_side)
		# Neck.02 的本地 Y 朝下。使用头骨局部向上轴转向，避免左右反转。
		_last_head = (base * Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, nod)).normalized()
		_rig.set_bone_pose_rotation(_head, _last_head)
		_turning = partner_side != 0.0
	var walking := clip.contains("Walk")
	walking_gesture = walk_rate > 0.0 and _walk != null and clip in ["Chat_Talk", "Wave_Greet", "Refuse_Shy"]
	if walking:
		phase = t
	elif walking_gesture:
		# 保留上身说话和挥手，下身按当前体型的步速接着走。
		phase = fposmod(phase + delta * walk_rate, _walk.length)
		for track in _leg_tracks:
			var joint := _leg_tracks[track]
			match _walk.track_get_type(track):
				Animation.TYPE_POSITION_3D:
					_rig.set_bone_pose_position(joint, _walk.position_track_interpolate(track, phase))
				Animation.TYPE_ROTATION_3D:
					_rig.set_bone_pose_rotation(joint, _walk.rotation_track_interpolate(track, phase))

	if _coat != null:
		var seated := smoothstep(0.0, 0.247, edge)
		_shape(_coat, "ground", seated if clip == "SitGround_Rest" else 0.0)
		_shape(_coat, "sit", seated if clip == "SitBack_Rest" else 0.0)
		_shape(_coat, "reach", smoothstep(0.035, 0.27, edge) if clip.begins_with("Hug_") else 0.0)
		var bend := smoothstep(0.036, 0.26, u) * (1.0 - smoothstep(0.313, 0.545, u))
		_shape(_coat, "crouch", bend if clip.begins_with("Pickup_") else 0.0)
		for side in _shins:
			var knee := _shins[side]
			var stride := 0.0
			if knee >= 0 and (walking or walking_gesture):
				stride = clampf(-_rig.get_bone_global_pose(knee).origin.z / 0.26, 0.0, 1.0)
			_shape(_coat, "stride_" + side, stride)
	if _face != null:
		var syllable := 0.42 + 0.33 * sin(t * 22.0) + 0.19 * sin(t * 36.0)
		var speech := smoothstep(0.0, 0.12, edge) * maxf(0.0, syllable) if clip in ["Chat_Talk", "Confess_Ask"] else 0.0
		if partner_side != 0.0:
			speech *= (1.0 - reply) if partner_side > 0.0 else reply
		var embrace := smoothstep(0.18, 0.31, edge) if clip.begins_with("Hug_") else 0.0
		_shape(_face, "blink", maxf(blink, embrace))
		_shape(_face, "speak", speech)
		_shape(_face, "concern", smoothstep(0.0, 0.21, edge) if clip == "Refuse_Shy" else 0.0)
	if _grip > 0.0 and clip.begins_with("HoldHands_"):
		_reach_hand(clip.right(1))
	_grip = 0.0


func _shape(mesh: MeshInstance3D, key: String, weight: float) -> void:
	var index := mesh.find_blend_shape_by_name(key)
	if index >= 0 and not is_equal_approx(mesh.get_blend_shape_value(index), weight):
		mesh.set_blend_shape_value(index, weight)


func _quat_from_to(from_v: Vector3, to_v: Vector3) -> Quaternion:
	if from_v.length_squared() < 1e-8 or to_v.length_squared() < 1e-8:
		return Quaternion.IDENTITY
	var a: Vector3 = from_v.normalized()
	var b: Vector3 = to_v.normalized()
	var d: float = a.dot(b)
	if d > 0.99995:
		return Quaternion.IDENTITY
	if d < -0.99995:
		var ortho: Vector3 = a.cross(Vector3.UP)
		if ortho.length_squared() < 1e-6:
			ortho = a.cross(Vector3.RIGHT)
		return Quaternion(ortho.normalized(), PI)
	return Quaternion(a, b).normalized()


func _set_bone_global_rotation_only(bone_idx: int, global_basis: Basis) -> void:
	## 仅写入局部旋转并锁定缩放为 1，绝不调用 set_bone_global_pose，彻底杜绝跨帧矩阵剪切/骨骼拉伸爆炸
	var parent_idx: int = _rig.get_bone_parent(bone_idx)
	var parent_basis: Basis = (_rig.get_bone_global_pose(parent_idx).basis if parent_idx >= 0 else Basis.IDENTITY).orthonormalized()
	var local_basis: Basis = (parent_basis.inverse() * global_basis.orthonormalized()).orthonormalized()
	var local_q: Quaternion = local_basis.get_rotation_quaternion().normalized()
	if not local_q.is_finite():
		return
	_rig.set_bone_pose_rotation(bone_idx, local_q)
	_rig.set_bone_pose_scale(bone_idx, Vector3.ONE)


func _reach_hand(side: String) -> void:
	# 在骨架坐标系内做纯旋转双骨 IK：保留腕部朝向并限制臂长，绝不修改骨骼缩放或位移。
	if not _arms.has(side):
		return
	var chain := _arms[side]
	if chain.has(-1):
		return
	var upper := _rig.get_bone_global_pose(chain[0])
	var lower := _rig.get_bone_global_pose(chain[1])
	var palm := _rig.get_bone_global_pose(chain[2])
	var palm_basis_keep: Basis = palm.basis.orthonormalized()
	var l1 := upper.origin.distance_to(lower.origin)
	var l2 := lower.origin.distance_to(palm.origin)
	var target := _rig.to_local(_hand_goal) - palm_basis_keep.y * 0.055
	var span := palm.origin.lerp(target, _grip) - upper.origin
	if span.length_squared() < 0.000001 or minf(l1, l2) < 0.001:
		return
	var axis := span.normalized()
	var d := clampf(span.length(), absf(l1 - l2) + 0.0001, l1 + l2 - 0.00035)
	var run := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var pole := Vector3(0.21 if side == "R" else -0.21, 0.05, 0.97)
	var bend_raw: Vector3 = pole.slide(axis)
	if bend_raw.length_squared() < 1e-6:
		bend_raw = Vector3.UP.slide(axis)
	var bend := bend_raw.normalized()
	var elbow := axis * run + bend * sqrt(maxf(0.0, l1 * l1 - run * run))
	var turn1 := _quat_from_to(lower.origin - upper.origin, elbow)
	_set_bone_global_rotation_only(chain[0], Basis(turn1) * upper.basis.orthonormalized())
	lower = _rig.get_bone_global_pose(chain[1])
	var wrist := _rig.get_bone_global_pose(chain[2]).origin
	var turn2 := _quat_from_to(wrist - lower.origin, axis * d - elbow)
	_set_bone_global_rotation_only(chain[1], Basis(turn2) * lower.basis.orthonormalized())
	_set_bone_global_rotation_only(chain[2], palm_basis_keep)
