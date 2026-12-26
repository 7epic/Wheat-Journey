class_name CameraRig
extends RefCounted
## 第三人称 360° 自由环绕跟随相机控制器
## 支持右键 360° 水平环绕 + 上下俯仰、滚轮真实距离拉近/拉远、平滑回正、路线跟随保留玩家角度与距离、
## 以及树木/坡岸/建筑双层防遮挡防穿模（Jolt 独立 Layer 16 球体扫掠 + 连续地形解析高度检测）

const CAMERA_OCCLUDER_LAYER_BIT: int = 1 << 15 ## Layer 16：专用于镜头防遮挡，与玩法物理严格隔离

const DEFAULT_YAW: float = 0.16 ## 默认斜右后方视角（rad）
const DEFAULT_PITCH: float = 0.23 ## 默认轻微俯视角（rad，约 13.2°）
const MIN_PITCH: float = -0.18 ## 最低仰角（约 -10.3°），配合地形安全离地高度防穿地
const MAX_PITCH: float = 1.12 ## 最高俯角（约 +64.2°），杜绝万向节锁

const DEFAULT_DISTANCE: float = 5.65 ## 默认真实镜头距离（m）
const MIN_DISTANCE: float = 2.15 ## 最近特写距离（m）
const MAX_DISTANCE: float = 13.50 ## 最远全景距离（m）
const MIN_COLLISION_DISTANCE: float = 2.20 ## 遮挡拉近下限，防止贴脸或穿入角色脚下

const PIVOT_HEIGHT_OFFSET: float = 1.44 ## 环绕中心相对地面高度（角色胸肩高度）
const LOOK_HEIGHT_BIAS: float = 0.12 ## 画面纵深构图微抬偏置
const SPHERE_RADIUS: float = 0.34 ## 相机防遮挡球体扫掠半径（覆盖 near=0.1 近裁面角点）
const TERRAIN_CLEARANCE: float = 0.42 ## 相机距地表/坡岸最小垂直净空（m）
const TERRAIN_RAY_STEPS: int = 28

const YAW_SENSITIVITY: float = 0.0065
const PITCH_SENSITIVITY: float = 0.0052
const KEY_ORBIT_SPEED: float = 1.45
const ZOOM_STEP_RATIO: float = 0.13
const ZOOM_STEP_MIN: float = 0.55
const ZOOM_STEP_MAX: float = 1.35

const ORBIT_SMOOTH: float = 18.0
const ZOOM_SMOOTH: float = 13.5
const RECENTER_SMOOTH: float = 10.5
const COLLISION_RECOVER_SPEED: float = 7.0
const ANCHOR_Y_SMOOTH: float = 18.0

var camera: Camera3D

# 玩家设定值（绝不被遮挡拉近或前进自动覆盖）
var target_yaw: float = DEFAULT_YAW
var target_pitch: float = DEFAULT_PITCH
var target_distance: float = DEFAULT_DISTANCE

# 当前平滑插值值
var current_yaw: float = DEFAULT_YAW
var current_pitch: float = DEFAULT_PITCH
var current_distance: float = DEFAULT_DISTANCE
var effective_distance: float = DEFAULT_DISTANCE

var rotate_sensitivity_scale: float = 1.0
var zoom_sensitivity_scale: float = 1.0
var invert_y: bool = false

var right_dragging: bool = false
var _recentering: bool = false
var _anchor_y_initialized: bool = false
var _smoothed_anchor_y: float = 0.0

var _probe_sphere: SphereShape3D
var _last_pivot: Vector3 = Vector3.ZERO
var _last_is_occluded: bool = false
var _last_occlusion_reason: String = "none"


func _init() -> void:
	_probe_sphere = SphereShape3D.new()
	_probe_sphere.radius = SPHERE_RADIUS


func setup(p_camera: Camera3D) -> void:
	camera = p_camera
	if camera != null:
		camera.fov = 48.0
		camera.near = 0.1
		camera.far = 420.0


func reset() -> void:
	target_yaw = DEFAULT_YAW
	target_pitch = DEFAULT_PITCH
	target_distance = DEFAULT_DISTANCE
	current_yaw = DEFAULT_YAW
	current_pitch = DEFAULT_PITCH
	current_distance = DEFAULT_DISTANCE
	effective_distance = DEFAULT_DISTANCE
	right_dragging = false
	_recentering = false
	_anchor_y_initialized = false
	_last_is_occluded = false
	_last_occlusion_reason = "none"


func cancel_orbit() -> void:
	right_dragging = false


func is_orbiting() -> bool:
	return right_dragging


func is_recentering() -> bool:
	return _recentering


func request_recenter() -> void:
	## 立即解除残留拖拽与异常遮挡拉近，并沿最短圆弧平滑回正到默认视角与默认距离
	right_dragging = false
	_anchor_y_initialized = false
	effective_distance = DEFAULT_DISTANCE
	var delta_yaw := wrapf(DEFAULT_YAW - current_yaw, -PI, PI)
	target_yaw = current_yaw + delta_yaw
	target_pitch = DEFAULT_PITCH
	target_distance = DEFAULT_DISTANCE
	_recentering = true


func handle_input(event: InputEvent, allow_orbit: bool) -> bool:
	## 处理来自 3D 世界视口的相机输入；返回 true 表示事件已被相机消费
	if not allow_orbit:
		right_dragging = false
		return false

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			right_dragging = mb.pressed
			if mb.pressed:
				_interrupt_recenter()
			return true
		elif mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
			request_recenter()
			return true
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_apply_wheel_zoom(-1.0, mb.factor)
			return true
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_apply_wheel_zoom(1.0, mb.factor)
			return true

	elif event is InputEventMouseMotion and right_dragging:
		var mm := event as InputEventMouseMotion
		_apply_orbit_delta(mm.relative)
		return true

	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_R or ke.keycode == KEY_HOME):
			request_recenter()
			return true

	return false


func handle_active_orbit_event(event: InputEvent) -> bool:
	## 拖拽进行中在 _input 阶段持续接管鼠标移动与右键松开，避免划过 HUD 边缘时拖拽卡死
	if not right_dragging:
		return false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and not mb.pressed:
			right_dragging = false
			return true
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_apply_orbit_delta(mm.relative)
		return true
	return false


func apply_control_settings(rotate_pct: int, zoom_pct: int, p_invert_y: bool) -> void:
	rotate_sensitivity_scale = clampf(float(rotate_pct) / 100.0, 0.5, 2.0)
	zoom_sensitivity_scale = clampf(float(zoom_pct) / 100.0, 0.5, 2.0)
	invert_y = p_invert_y


func _apply_orbit_delta(rel: Vector2) -> void:
	if rel.length_squared() <= 0.0:
		return
	_interrupt_recenter()
	# 水平方向完全无限制，支持任意圈数 360° 连续环绕
	target_yaw -= rel.x * YAW_SENSITIVITY * rotate_sensitivity_scale
	# 垂直方向安全限幅，防止万向节锁与倒翻（支持 Y 轴反转）
	var y_sign := -1.0 if invert_y else 1.0
	target_pitch = clampf(target_pitch + rel.y * y_sign * PITCH_SENSITIVITY * rotate_sensitivity_scale, MIN_PITCH, MAX_PITCH)


func _apply_wheel_zoom(direction: float, raw_factor: float) -> void:
	_interrupt_recenter()
	var factor := raw_factor if raw_factor > 0.0 else 1.0
	var step := clampf(target_distance * ZOOM_STEP_RATIO, ZOOM_STEP_MIN, ZOOM_STEP_MAX) * factor * zoom_sensitivity_scale
	target_distance = clampf(target_distance + direction * step, MIN_DISTANCE, MAX_DISTANCE)


func _interrupt_recenter() -> void:
	if _recentering:
		_recentering = false
		target_yaw = current_yaw
		target_pitch = current_pitch
		target_distance = current_distance


func update_camera(delta: float, travel_z: float, allow_keys: bool, world_3d: World3D = null) -> void:
	if camera == null:
		return

	var dt := maxf(delta, 0.0)
	if allow_keys and dt > 0.0:
		var key_dir := 0.0
		if Input.is_key_pressed(KEY_Q):
			key_dir -= 1.0
		if Input.is_key_pressed(KEY_E):
			key_dir += 1.0
		if absf(key_dir) > 0.01:
			_interrupt_recenter()
			target_yaw += key_dir * KEY_ORBIT_SPEED * dt

	# 平滑阻尼更新角度与距离（同时保证角色前进时不改变玩家设定角度/距离）
	if dt > 0.0:
		var ang_rate := RECENTER_SMOOTH if _recentering else ORBIT_SMOOTH
		var zoom_rate := RECENTER_SMOOTH if _recentering else ZOOM_SMOOTH
		var a_ang := 1.0 - exp(-ang_rate * dt)
		var a_zoom := 1.0 - exp(-zoom_rate * dt)
		current_yaw = lerpf(current_yaw, target_yaw, a_ang)
		current_pitch = lerpf(current_pitch, target_pitch, a_ang)
		current_distance = lerpf(current_distance, target_distance, a_zoom)
		if _recentering:
			var yaw_err := absf(target_yaw - current_yaw)
			var pitch_err := absf(target_pitch - current_pitch)
			var dist_err := absf(target_distance - current_distance)
			if yaw_err < 0.004 and pitch_err < 0.004 and dist_err < 0.015:
				current_yaw = DEFAULT_YAW
				target_yaw = DEFAULT_YAW
				current_pitch = DEFAULT_PITCH
				target_pitch = DEFAULT_PITCH
				current_distance = DEFAULT_DISTANCE
				target_distance = DEFAULT_DISTANCE
				_recentering = false
	else:
		current_yaw = target_yaw
		current_pitch = target_pitch
		current_distance = target_distance

	var rx := RoadStreamer.get_road_x(travel_z)
	var base_y := RoadStreamer.get_terrain_height(rx, travel_z)
	if not _anchor_y_initialized or dt <= 0.0 or absf(base_y - _smoothed_anchor_y) > 4.0:
		_smoothed_anchor_y = base_y
		_anchor_y_initialized = true
	else:
		_smoothed_anchor_y = lerpf(_smoothed_anchor_y, base_y, 1.0 - exp(-ANCHOR_Y_SMOOTH * dt))

	var pivot_pos := Vector3(rx, _smoothed_anchor_y + PIVOT_HEIGHT_OFFSET, travel_z)
	_last_pivot = pivot_pos

	var horiz := cos(current_pitch)
	var orbit_dir := Vector3(
		sin(current_yaw) * horiz,
		sin(current_pitch),
		cos(current_yaw) * horiz
	).normalized()

	var resolved := _resolve_camera_collision(pivot_pos, orbit_dir, current_distance, dt, world_3d)
	var final_pos: Vector3 = resolved["position"]
	_last_is_occluded = bool(resolved["occluded"])
	_last_occlusion_reason = String(resolved["reason"])

	var look_target := pivot_pos + Vector3(0.0, LOOK_HEIGHT_BIAS, 0.0)
	if final_pos.distance_squared_to(look_target) < 0.04:
		final_pos = look_target + orbit_dir * MIN_COLLISION_DISTANCE
	camera.global_position = final_pos
	camera.look_at(look_target, Vector3.UP)


func _resolve_camera_collision(pivot_pos: Vector3, orbit_dir: Vector3, desired_dist: float, dt: float, world_3d: World3D) -> Dictionary:
	var phys_dist := desired_dist
	var phys_hit := false

	# 1. 树木 / 岩石 / 崖坡块 / 桥梁 / 站点建筑：Layer 16 球体扫掠 + 中心射线双保险
	if world_3d != null:
		var space_state := world_3d.direct_space_state
		if space_state != null:
			var shape_q := PhysicsShapeQueryParameters3D.new()
			shape_q.shape = _probe_sphere
			shape_q.transform = Transform3D(Basis.IDENTITY, pivot_pos)
			shape_q.motion = orbit_dir * desired_dist
			shape_q.collision_mask = CAMERA_OCCLUDER_LAYER_BIT
			shape_q.collide_with_bodies = true
			shape_q.collide_with_areas = false
			var cast_res: PackedFloat32Array = space_state.cast_motion(shape_q)
			if cast_res.size() >= 2 and cast_res[0] < 0.999:
				var hit_dist := desired_dist * cast_res[0]
				# 忽略距角色中心 < 0.85m 的自重叠误命中（如城镇门楼/庭院大包围盒）
				if hit_dist >= 0.85:
					phys_dist = minf(phys_dist, maxf(MIN_COLLISION_DISTANCE, hit_dist - 0.10))
					phys_hit = true

			var ray_q := PhysicsRayQueryParameters3D.create(
				pivot_pos,
				pivot_pos + orbit_dir * desired_dist,
				CAMERA_OCCLUDER_LAYER_BIT
			)
			ray_q.collide_with_bodies = true
			ray_q.collide_with_areas = false
			ray_q.hit_from_inside = false
			var ray_hit: Dictionary = space_state.intersect_ray(ray_q)
			if not ray_hit.is_empty():
				var hit_pos: Vector3 = ray_hit["position"]
				var d_ray := pivot_pos.distance_to(hit_pos)
				if d_ray >= 0.85:
					phys_dist = minf(phys_dist, maxf(MIN_COLLISION_DISTANCE, d_ray - SPHERE_RADIUS))
					phys_hit = true

	# 2. 连续地形与道路坡岸 / 溪谷边坡：沿视臂射线步进 + 二分精确定位
	var terrain_dist := desired_dist
	var terrain_hit := false
	var prev_t := 0.0
	for i in range(1, TERRAIN_RAY_STEPS + 1):
		var t := float(i) / float(TERRAIN_RAY_STEPS)
		var sample_p := pivot_pos + orbit_dir * (desired_dist * t)
		var min_y := _sample_terrain_envelope(sample_p.x, sample_p.z) + TERRAIN_CLEARANCE
		if sample_p.y < min_y:
			var lo := prev_t
			var hi := t
			for _iter in range(7):
				var mid := (lo + hi) * 0.5
				var mp := pivot_pos + orbit_dir * (desired_dist * mid)
				if mp.y < _sample_terrain_envelope(mp.x, mp.z) + TERRAIN_CLEARANCE:
					hi = mid
				else:
					lo = mid
			terrain_dist = maxf(MIN_COLLISION_DISTANCE, desired_dist * lo - 0.12)
			terrain_hit = true
			break
		prev_t = t

	# 3. 快速避障拉近（0 帧穿模），无遮挡后平滑恢复至玩家设定的 current_distance
	var safe_dist := minf(desired_dist, minf(phys_dist, terrain_dist))
	if dt <= 0.0 or safe_dist < effective_distance:
		effective_distance = safe_dist
	else:
		effective_distance = lerpf(effective_distance, safe_dist, 1.0 - exp(-COLLISION_RECOVER_SPEED * dt))

	var final_pos := pivot_pos + orbit_dir * effective_distance
	var final_floor := _sample_terrain_envelope(final_pos.x, final_pos.z) + TERRAIN_CLEARANCE
	if final_pos.y < final_floor:
		final_pos.y = final_floor
		terrain_hit = true

	var occluded := (effective_distance < desired_dist - 0.05) or phys_hit or terrain_hit
	var reason := "none"
	if phys_hit and terrain_hit:
		reason = "both"
	elif phys_hit:
		reason = "physics"
	elif terrain_hit:
		reason = "terrain"

	return {
		"position": final_pos,
		"occluded": occluded,
		"reason": reason,
	}


static func _sample_terrain_envelope(x: float, z: float) -> float:
	var r := SPHERE_RADIUS
	var h := RoadStreamer.get_terrain_height(x, z)
	h = maxf(h, RoadStreamer.get_terrain_height(x + r, z))
	h = maxf(h, RoadStreamer.get_terrain_height(x - r, z))
	h = maxf(h, RoadStreamer.get_terrain_height(x, z + r))
	h = maxf(h, RoadStreamer.get_terrain_height(x, z - r))
	return h


func get_debug_state() -> Dictionary:
	return {
		"target_yaw": target_yaw,
		"current_yaw": current_yaw,
		"target_pitch": target_pitch,
		"current_pitch": current_pitch,
		"target_distance": target_distance,
		"current_distance": current_distance,
		"effective_distance": effective_distance,
		"pivot": _last_pivot,
		"is_occluded": _last_is_occluded,
		"occlusion_reason": _last_occlusion_reason,
		"recentering": _recentering,
		"right_dragging": right_dragging,
	}
