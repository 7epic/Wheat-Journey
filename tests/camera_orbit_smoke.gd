extends SceneTree
## PC 鼠标全链路镜头验收测试：
## 1) 右键 360° 水平环绕 + 上下俯仰；2) 滚轮真实物理拉近/拉远；3) 平滑回正与打断；
## 4) 角色沿路前进保留玩家角度与距离；5) 树木/坡岸/建筑防遮挡穿模；
## 6) 左键拾取 / 背包滚轮平面旋转 / UI 滚动与世界镜头严格分流；
## 7) 三档步速 (0.5x/1x/2x)、年龄、资源生成、NPC 交互零污染。

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("PASS | " + msg)
	else:
		_failed += 1
		printerr("FAIL | " + msg)


func _to_window_pos(canvas_pos: Vector2) -> Vector2:
	return root.get_final_transform() * canvas_pos


func _push_mouse_button(canvas_pos: Vector2, button: MouseButton, pressed: bool, shift: bool = false, factor: float = 1.0) -> void:
	var wp := _to_window_pos(canvas_pos)
	var ev := InputEventMouseButton.new()
	ev.position = wp
	ev.global_position = wp
	ev.button_index = button
	ev.pressed = pressed
	ev.shift_pressed = shift
	ev.factor = factor
	root.push_input(ev, false)


func _push_mouse_motion(canvas_pos: Vector2, canvas_rel: Vector2, mask: int = 0) -> void:
	var wp := _to_window_pos(canvas_pos)
	var wr := root.get_final_transform().basis_xform(canvas_rel)
	var ev := InputEventMouseMotion.new()
	ev.position = wp
	ev.global_position = wp
	ev.relative = wr
	ev.button_mask = mask as MouseButtonMask
	root.push_input(ev, false)


func _push_key(keycode: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	root.push_input(ev)


func _step_sim(world: TrailWorld, steps: int, dt: float = 0.04) -> void:
	for _i in range(steps):
		world._process(dt)
		await process_frame


func _step_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _spawn_fresh_main(seed_val: int) -> Node3D:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var stage := packed.instantiate() as Node3D
	stage.set("save_manager", SaveManager.new("res://.dsh-tmp/bag_integration/camera.json", "res://.dsh-tmp/bag_integration/camera_prefs.json"))
	root.add_child(stage)
	current_scene = stage
	await _step_frames(3)
	var session: JourneySession = stage.get("session")
	session.start_new_game(seed_val)
	for _i in range(5):
		session.pick_childhood_choice(0)
	session.clock.set_time_scale(1.0)
	await _step_frames(3)
	return stage


func _settle(view: PhysicalBagView) -> void:
	for i in 340:
		await physics_frame
		if not view.bag.busy():
			return
	_assert(false, "袋内事务必须在时限内结束")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var stage := await _spawn_fresh_main(20261226)
	var session: JourneySession = stage.get("session")
	var world: TrailWorld = stage.get("world")
	var hud: GameHud = stage.get("hud")
	var cam: Camera3D = stage.get_node("Camera3D") as Camera3D
	var rig: CameraRig = world.camera_rig

	# 先暂停行走时间，验证纯镜头操作响应
	session.clock.set_paused("user", true)
	await _step_frames(3)
	var world_pt := Vector2(640.0, 380.0)
	_assert(not hud.is_mouse_over_ui(world_pt), "世界中央点 (640,380) 未被任何 UI 面板遮挡")

	# =========================================================
	# 1. 右键拖动 360° 水平环绕 + 上下俯仰
	# =========================================================
	var yaw0: float = rig.target_yaw
	var pitch0: float = rig.target_pitch
	_push_mouse_button(world_pt, MOUSE_BUTTON_RIGHT, true)
	await process_frame
	_assert(rig.is_orbiting(), "世界区域右键按下应启动环绕拖动")

	var saw_front := false
	var saw_left := false
	var saw_right := false
	# 连续水平拖满超过 420°（> 7.3 rad）
	for step_i in range(24):
		_push_mouse_motion(world_pt + Vector2(float(step_i) * 2.0, 0.0), Vector2(52.0, 0.0), MOUSE_BUTTON_MASK_RIGHT)
		await _step_frames(2)
		var pivot: Vector3 = rig.get_debug_state()["pivot"]
		var offset: Vector3 = cam.global_position - pivot
		if offset.z < -1.5:
			saw_front = true
		if offset.x < -1.5:
			saw_left = true
		if offset.x > 1.5:
			saw_right = true
	_push_mouse_button(world_pt, MOUSE_BUTTON_RIGHT, false)
	await _step_frames(4)
	_assert(not rig.is_orbiting(), "右键松开后应退出环绕状态")
	_assert(absf(rig.target_yaw - yaw0) > TAU, "右键拖动应实现无上限 360° 水平环绕（实测 Δyaw=%.2f rad）" % absf(rig.target_yaw - yaw0))
	_assert(saw_front and saw_left and saw_right, "360° 环绕期间相机真实位置应经过前/左/右全周象限")

	# 上下俯仰（先拉高到接近 MAX_PITCH，再压低到接近 MIN_PITCH）
	_push_mouse_button(world_pt, MOUSE_BUTTON_RIGHT, true)
	for _i in range(10):
		_push_mouse_motion(world_pt, Vector2(0.0, 35.0), MOUSE_BUTTON_MASK_RIGHT)
		await process_frame
	var high_pitch: float = rig.target_pitch
	await _step_frames(10)
	var high_y: float = cam.global_position.y
	for _i in range(18):
		_push_mouse_motion(world_pt, Vector2(0.0, -35.0), MOUSE_BUTTON_MASK_RIGHT)
		await process_frame
	var low_pitch: float = rig.target_pitch
	_push_mouse_button(world_pt, MOUSE_BUTTON_RIGHT, false)
	await _step_frames(10)
	var low_y: float = cam.global_position.y
	_assert(high_pitch > pitch0 + 0.55 and high_pitch <= CameraRig.MAX_PITCH + 0.001, "向下拖动应抬高俯角并安全限幅（high=%.2f）" % high_pitch)
	_assert(low_pitch < pitch0 - 0.25 and low_pitch >= CameraRig.MIN_PITCH - 0.001, "向上拖动应压低仰角并安全限幅（low=%.2f）" % low_pitch)
	_assert(high_y > low_y + 1.5, "上下俯仰应真实改变 3D 相机高度（high_y=%.2f low_y=%.2f）" % [high_y, low_y])

	# =========================================================
	# 2. 滚轮真实物理拉近 / 拉远（非改 FOV）
	# =========================================================
	var fov0: float = cam.fov
	rig.request_recenter()
	await _step_frames(45)
	var d_default: float = cam.global_position.distance_to(rig.get_debug_state()["pivot"])

	for _i in range(10):
		_push_mouse_button(world_pt, MOUSE_BUTTON_WHEEL_UP, true)
		_push_mouse_button(world_pt, MOUSE_BUTTON_WHEEL_UP, false)
		await process_frame
	await _step_frames(22)
	var d_near: float = cam.global_position.distance_to(rig.get_debug_state()["pivot"])
	_assert(is_equal_approx(rig.target_distance, CameraRig.MIN_DISTANCE), "滚轮上滚应拉近至最小距离 %.2fm（实际=%.2f）" % [CameraRig.MIN_DISTANCE, rig.target_distance])
	_assert(d_near < d_default - 2.0, "真实机位距离应明显拉近（%.2fm -> %.2fm）" % [d_default, d_near])

	for _i in range(18):
		_push_mouse_button(world_pt, MOUSE_BUTTON_WHEEL_DOWN, true)
		_push_mouse_button(world_pt, MOUSE_BUTTON_WHEEL_DOWN, false)
		await process_frame
	await _step_frames(25)
	var d_far_target: float = rig.target_distance
	_assert(is_equal_approx(d_far_target, CameraRig.MAX_DISTANCE), "滚轮下滚应拉远至最大距离 %.2fm（实际=%.2f）" % [CameraRig.MAX_DISTANCE, d_far_target])
	_assert(is_equal_approx(cam.fov, fov0), "滚轮缩放不得偷改 FOV 伪造缩放（FOV=%.1f）" % cam.fov)

	# =========================================================
	# 3. 平滑回正（中键 + R 键打断 + 顶栏「回正」按钮）
	# =========================================================
	rig.target_yaw = CameraRig.DEFAULT_YAW + 2.3
	rig.current_yaw = rig.target_yaw
	rig.target_pitch = 0.78
	rig.current_pitch = 0.78
	rig.target_distance = 10.2
	rig.current_distance = 10.2
	await _step_frames(2)

	_push_mouse_button(world_pt, MOUSE_BUTTON_MIDDLE, true)
	_push_mouse_button(world_pt, MOUSE_BUTTON_MIDDLE, false)
	await _step_sim(world, 2, 0.04)
	_assert(rig.is_recentering(), "鼠标中键点击应触发平滑回正")
	var mid_yaw: float = rig.current_yaw
	_assert(absf(mid_yaw - CameraRig.DEFAULT_YAW) > 0.25 and absf(mid_yaw - (CameraRig.DEFAULT_YAW + 2.3)) > 0.15, "平滑回正应渐变插值而非 1 帧瞬移（mid_yaw=%.2f）" % mid_yaw)
	await _step_sim(world, 30, 0.04)
	_assert(not rig.is_recentering() and absf(wrapf(rig.current_yaw - CameraRig.DEFAULT_YAW, -PI, PI)) < 0.02 and absf(rig.current_pitch - CameraRig.DEFAULT_PITCH) < 0.02 and absf(rig.current_distance - CameraRig.DEFAULT_DISTANCE) < 0.05, "中键平滑回正应精确回归默认角度与距离")

	# R 键触发平滑回正 + 右键拖动立刻打断
	rig.target_yaw = CameraRig.DEFAULT_YAW - 2.1
	rig.current_yaw = rig.target_yaw
	_push_key(KEY_R, true)
	_push_key(KEY_R, false)
	await _step_sim(world, 2, 0.04)
	_assert(rig.is_recentering(), "R 键应触发平滑回正")
	_push_mouse_button(world_pt, MOUSE_BUTTON_RIGHT, true)
	_push_mouse_motion(world_pt, Vector2(20.0, 0.0), MOUSE_BUTTON_MASK_RIGHT)
	_push_mouse_button(world_pt, MOUSE_BUTTON_RIGHT, false)
	await _step_sim(world, 2, 0.04)
	_assert(not rig.is_recentering(), "回正期间手动右键拖动应立即打断回正、不与玩家抢镜头")

	# HUD 顶栏「回正」按钮触发平滑回正
	hud.top_bar.btn_recenter_cam.pressed.emit()
	await _step_sim(world, 2, 0.04)
	_assert(rig.is_recentering(), "顶栏「回正」按钮应触发平滑回正")
	await _step_sim(world, 30, 0.04)
	_assert(not rig.is_recentering(), "顶栏「回正」按钮应完整平滑回正完毕")

	# =========================================================
	# 4. 角色沿路线自动前进，镜头跟随位置但保留玩家设定的角度和距离
	# =========================================================
	var custom_yaw := CameraRig.DEFAULT_YAW + 1.85
	var custom_pitch := 0.44
	var custom_dist := 7.60
	rig.target_yaw = custom_yaw
	rig.current_yaw = custom_yaw
	rig.target_pitch = custom_pitch
	rig.current_pitch = custom_pitch
	rig.target_distance = custom_dist
	rig.current_distance = custom_dist
	rig.effective_distance = custom_dist

	session.clock.set_paused("user", false)
	var z_start: float = world.get_travel_z()
	for _i in range(45):
		world._process(0.10)
		await process_frame
	var z_end: float = world.get_travel_z()
	var pivot_end: Vector3 = rig.get_debug_state()["pivot"]
	_assert(z_start - z_end > 4.0, "角色应沿路线自动前进（实测前进 %.2fm）" % (z_start - z_end))
	_assert(absf(pivot_end.z - z_end) < 0.08, "镜头环绕中心应紧跟角色当前路线位置")
	_assert(absf(rig.target_yaw - custom_yaw) < 0.001 and absf(rig.target_pitch - custom_pitch) < 0.001 and absf(rig.target_distance - custom_dist) < 0.001, "前进过程中必须完整保留玩家设定的角度与距离，绝不自动回弹")

	session.clock.set_paused("user", true)
	await _step_frames(2)

	# =========================================================
	# 5. 树木 / 坡岸 / 建筑防遮挡与防穿模
	# =========================================================
	# 5A: 树木防遮挡
	var tz_now: float = world.get_travel_z()
	var pivot_now := Vector3(RoadStreamer.get_road_x(tz_now), RoadStreamer.get_road_y(tz_now) + CameraRig.PIVOT_HEIGHT_OFFSET, tz_now)
	var found_tree_pos := Vector3.ZERO
	var found_tree := false
	for chunk in world.road_streamer.road_chunks:
		for ch in chunk.get_children():
			if ch is Node3D and ch.visible and ch.get_node_or_null("CameraOccluderBody") != null:
				var body: StaticBody3D = ch.get_node("CameraOccluderBody") as StaticBody3D
				var is_tree_col := false
				for sh in body.get_children():
					if sh is CollisionShape3D and (sh as CollisionShape3D).shape is CylinderShape3D and not (sh as CollisionShape3D).disabled:
						is_tree_col = true
						break
				if is_tree_col:
					var d_xz := Vector2(ch.global_position.x - pivot_now.x, ch.global_position.z - pivot_now.z).length()
					if d_xz > 3.0 and d_xz < 10.5:
						found_tree_pos = ch.global_position + Vector3(0.0, 2.2, 0.0)
						found_tree = true
						break
		if found_tree:
			break
	_assert(found_tree, "当前路侧应存在挂载 Layer 16 碰撞体的实景树木")
	if found_tree:
		var dir_tree := (found_tree_pos - pivot_now).normalized()
		rig.target_yaw = atan2(dir_tree.x, dir_tree.z)
		rig.current_yaw = rig.target_yaw
		rig.target_pitch = clampf(asin(clampf(dir_tree.y, -0.9, 0.9)), CameraRig.MIN_PITCH, CameraRig.MAX_PITCH)
		rig.current_pitch = rig.target_pitch
		rig.target_distance = 12.0
		rig.current_distance = 12.0
		await _step_frames(4)
		var st_tree := rig.get_debug_state()
		_assert(bool(st_tree["is_occluded"]) and float(st_tree["effective_distance"]) < 11.2, "镜头背后有树木时应立即防遮挡前推（eff=%.2fm / target=12.0m, reason=%s）" % [float(st_tree["effective_distance"]), String(st_tree["occlusion_reason"])])
		_assert(is_equal_approx(rig.target_distance, 12.0), "树木遮挡拉近后必须保留玩家设定的 12.0m 目标距离")

	# 5B: 坡岸 / 地形防穿模
	rig.target_yaw = PI * 0.5 # 朝向右侧上坡岸
	rig.current_yaw = rig.target_yaw
	rig.target_pitch = CameraRig.MIN_PITCH
	rig.current_pitch = CameraRig.MIN_PITCH
	rig.target_distance = 12.5
	rig.current_distance = 12.5
	await _step_frames(5)
	var g_h := RoadStreamer.get_terrain_height(cam.global_position.x, cam.global_position.z)
	_assert(cam.global_position.y >= g_h + CameraRig.TERRAIN_CLEARANCE - 0.03, "低仰角贴近坡岸时相机绝不得穿入地表（cam_y=%.2f, terrain_y=%.2f）" % [cam.global_position.y, g_h])
	var st_bank := rig.get_debug_state()
	_assert(bool(st_bank["is_occluded"]), "视线臂穿过坡岸时应触发坡岸防遮挡避让（reason=%s, eff=%.2fm）" % [String(st_bank["occlusion_reason"]), float(st_bank["effective_distance"])])

	# 5C: 站点建筑防遮挡与防穿模
	world.road_streamer.show_station_landmark("town", tz_now)
	await _step_frames(4)
	var lz := tz_now - 5.8
	var lx := RoadStreamer.get_road_x(lz) + 3.2
	var house_center := Vector3(lx, RoadStreamer.get_terrain_height(lx, lz) + 1.4, lz)
	var dir_house := (house_center - pivot_now).normalized()
	rig.target_yaw = atan2(dir_house.x, dir_house.z)
	rig.current_yaw = rig.target_yaw
	rig.target_pitch = clampf(asin(clampf(dir_house.y, -0.9, 0.9)), CameraRig.MIN_PITCH, CameraRig.MAX_PITCH)
	rig.current_pitch = rig.target_pitch
	rig.target_distance = 11.5
	rig.current_distance = 11.5
	await _step_frames(4)
	var st_bldg := rig.get_debug_state()
	var d_to_house := pivot_now.distance_to(house_center)
	_assert(bool(st_bldg["is_occluded"]) and float(st_bldg["effective_distance"]) < d_to_house, "镜头穿过城镇建筑墙体时应提前阻挡拉近（eff=%.2fm < house_dist=%.2fm, reason=%s）" % [float(st_bldg["effective_distance"]), d_to_house, String(st_bldg["occlusion_reason"])])
	world.road_streamer.clear_landmark()

	# 回正镜头供后续拾取与 UI 分流测试
	rig.reset()
	await _step_frames(4)

	# =========================================================
	# 6. 左键拾取 / 背包滚轮平面旋转 / UI 滚动与世界镜头严格分流
	# =========================================================
	# 6A: 路边可食用物上右键拖动 = 环绕不误吃；左键点击 = 正常拾取入包
	world.pickup_ctrl.reset(999, tz_now, false)
	world.pickup_ctrl.spawn_pickup("W02", tz_now - 2.6, true)
	await _step_frames(2)
	var berry_node: Node3D = world.pickup_ctrl.active_pickups[0]["node"]
	# 确保测试野果位于可见开放路面中段（避免落到右侧背包面板下方）
	var bz_test := tz_now - 2.4
	var bx_test := RoadStreamer.get_road_x(bz_test) - 0.65
	berry_node.position = Vector3(bx_test, RoadStreamer.get_terrain_height(bx_test, bz_test), bz_test)
	world.pickup_ctrl.active_pickups[0]["origin"] = berry_node.position
	await _step_sim(world, 3, 0.04)
	var berry_screen := cam.unproject_position(berry_node.global_position)
	_assert(not hud.is_mouse_over_ui(berry_screen), "测试路边野果屏幕投影应位于开放 3D 视口内")
	var bag_before := session.bag.instances.size()
	var yaw_before_berry := rig.target_yaw

	_push_mouse_button(berry_screen, MOUSE_BUTTON_RIGHT, true)
	_push_mouse_motion(berry_screen + Vector2(36.0, 0.0), Vector2(36.0, 0.0), MOUSE_BUTTON_MASK_RIGHT)
	_push_mouse_button(berry_screen + Vector2(36.0, 0.0), MOUSE_BUTTON_RIGHT, false)
	await _step_sim(world, 3, 0.04)
	_assert(absf(rig.target_yaw - yaw_before_berry) > 0.15 and world.pickup_ctrl.active_pickups.size() == 1 and session.bag.instances.size() == bag_before, "在路边食物上右键拖动应仅环绕镜头，不得误食或拾取")

	# 回正后左键点击拾取
	rig.reset()
	await _step_sim(world, 3, 0.04)
	berry_screen = cam.unproject_position(berry_node.global_position)
	_push_mouse_button(berry_screen, MOUSE_BUTTON_LEFT, true)
	_push_mouse_button(berry_screen, MOUSE_BUTTON_LEFT, false)
	var view := hud.backpack_panel.plane_canvas
	_assert(view.bag.busy() and session.bag.is_empty(), "落稳之前保留来源，不能提前写入背包")
	await _settle(view)
	_assert(session.bag.count_item("W02") == 1 and world.pickup_ctrl.active_pickups.is_empty(), "左键点击路边物资应正常拾取装入背包")

	# 6B-1 直接抓住非对称谷物旋转，观察真实刚体和轮廓，而非旧 X/Z 长方体互换。
	var add_w04 := session.bag.try_add_item("W04")
	_assert(bool(add_w04.get("ok", false)), "谷物 W04 应可装入")
	session.state_changed.emit()
	await _step_frames(4)
	var piece := view.bag.bodies.back() as FieldPiece
	var orig := piece.transform
	var hit := view.screen_point(piece.position)
	var plane_center := view.screen_point(Vector2(95, 100))
	var cam_dist_before := rig.target_distance
	var list_scroll_before := hud.backpack_panel.get_list_scroll_vertical()
	_push_mouse_button(hit, MOUSE_BUTTON_LEFT, true)
	_push_mouse_motion(plane_center, plane_center - hit, MOUSE_BUTTON_MASK_LEFT)
	_assert(view.bag.held == piece, "鼠标应命中对应谷物的实际轮廓")
	await _step_frames(28)
	_push_mouse_button(plane_center, MOUSE_BUTTON_WHEEL_UP, true)
	_push_mouse_button(plane_center, MOUSE_BUTTON_WHEEL_UP, false)
	await _step_frames(14)
	var after := piece.rotation
	_assert(after > orig.get_rotation() + 0.1, "按住谷物滚轮向上应绕屏幕法线旋转")
	_assert(not piece.spec.bounds_at(orig).size.is_equal_approx(piece.spec.bounds_at(piece.transform).size), "非方形轮廓的实际投影随旋转改变")
	_assert(is_equal_approx(rig.target_distance, cam_dist_before), "背包内滚轮旋转物品时绝不得触发世界镜头缩放")
	_assert(hud.backpack_panel.get_list_scroll_vertical() == list_scroll_before, "背包平面区滚轮旋转时绝不得误滚下方列表")
	_push_mouse_button(plane_center, MOUSE_BUTTON_WHEEL_DOWN, true)
	_push_mouse_button(plane_center, MOUSE_BUTTON_WHEEL_DOWN, false)
	await _step_frames(15)
	_assert(piece.rotation < after - 0.1, "滚轮下滚应反向旋转")
	_push_mouse_button(plane_center, MOUSE_BUTTON_LEFT, false)
	await _settle(view)

	# 6B-2 长木枝可按真实平面旋转，越过袋壁的角度和位置必须拒绝，原姿态不能被改写。
	var test_bag := PhysicalBagContainer.new()
	test_bag.reset_as_bag("E09")
	var m01_add := test_bag.try_add_item("M01")
	var m01_inst: Dictionary = m01_add.instance
	var before := test_bag.to_dict()
	var outside := {int(m01_inst.uid): Transform2D(PI * 0.5, Vector2(0, 20))}
	_assert(m01_add.ok and not test_bag.accept_poses(outside) and test_bag.to_dict() == before, "木枝转向后伸出袋口必须回滚")
	plane_center = view.screen_point(Vector2(229, 120))

	# 6B-3: 左键拖拽路边物品悬停到背包区时，滚轮旋转待入包物品朝向并禁止缩放世界镜头
	world.pickup_ctrl.reset(999, tz_now, false)
	world.pickup_ctrl.spawn_pickup("W04", tz_now - 2.4, true)
	await _step_frames(2)
	var grain_node: Node3D = world.pickup_ctrl.active_pickups[0]["node"]
	var gx_test := RoadStreamer.get_road_x(tz_now - 2.4) - 0.55
	grain_node.position = Vector3(gx_test, RoadStreamer.get_terrain_height(gx_test, tz_now - 2.4), tz_now - 2.4)
	world.pickup_ctrl.active_pickups[0]["origin"] = grain_node.position
	await _step_sim(world, 3, 0.04)
	var grain_screen := cam.unproject_position(grain_node.global_position)
	var dist_drag0 := rig.target_distance
	_push_mouse_button(grain_screen, MOUSE_BUTTON_LEFT, true)
	await process_frame
	_push_mouse_motion(plane_center, plane_center - grain_screen, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	_push_mouse_button(plane_center, MOUSE_BUTTON_WHEEL_UP, true)
	_push_mouse_button(plane_center, MOUSE_BUTTON_WHEEL_UP, false)
	await process_frame
	var drag_prev := world.get_dragged_pickup_preview()
	var angle := BagGeometry.RULES.turn_degrees
	_assert(int(drag_prev.get("planar_angle_deg", -1)) == angle and is_equal_approx(rig.target_distance, dist_drag0), "拖入预览滚轮旋转且镜头不缩放")
	_push_mouse_button(plane_center, MOUSE_BUTTON_LEFT, false)
	_assert(view.bag.pending != null and is_equal_approx(view.bag.pending.rotation, deg_to_rad(angle)), "拖拽松手应保留预览角度开始物理落下")
	await _settle(view)
	_assert(session.bag.count_item("W04") == 2 and BagLayout.valid("E09", session.bag.instances), "第二件谷物落稳后入包，轮廓合法且与第一件独立")

	# 6C: UI 列表滚动（含滚到顶部边界不穿透）+ 顶栏/日志/旅伴面板右键与滚轮屏蔽
	hud.backpack_panel.btn_tab_craft.pressed.emit()
	await _step_frames(4)
	var scroll_pt := hud.backpack_panel.get_list_scroll_global_rect().get_center()
	var dist_ui0 := rig.target_distance
	var yaw_ui0 := rig.target_yaw
	for _i in range(6):
		_push_mouse_button(scroll_pt, MOUSE_BUTTON_WHEEL_DOWN, true)
		_push_mouse_button(scroll_pt, MOUSE_BUTTON_WHEEL_DOWN, false)
		await process_frame
	await _step_frames(2)
	var scrolled_v := hud.backpack_panel.get_list_scroll_vertical()
	_assert(scrolled_v > 0, "背包配方滚动列表应正常响应滚轮下滑（scroll_v=%d）" % scrolled_v)
	_assert(is_equal_approx(rig.target_distance, dist_ui0), "UI 列表滚轮下滑时绝不得缩放世界镜头")

	# 滚回顶并继续上滚 10 格，验证边界不穿透世界镜头
	for _i in range(18):
		_push_mouse_button(scroll_pt, MOUSE_BUTTON_WHEEL_UP, true)
		_push_mouse_button(scroll_pt, MOUSE_BUTTON_WHEEL_UP, false)
		await process_frame
	await _step_frames(2)
	_assert(is_equal_approx(rig.target_distance, dist_ui0), "UI 滚动列表触顶后继续上滚绝不得透传缩放世界镜头")

	# 在顶栏 / 日志栏 / 旅伴栏上右键拖动与滚轮
	for panel in [hud.top_bar, hud.log_panel, hud.companion_panel]:
		var pt: Vector2 = (panel as Control).get_global_rect().get_center()
		_push_mouse_button(pt, MOUSE_BUTTON_RIGHT, true)
		_push_mouse_motion(pt + Vector2(60.0, 20.0), Vector2(60.0, 20.0), MOUSE_BUTTON_MASK_RIGHT)
		_push_mouse_button(pt + Vector2(60.0, 20.0), MOUSE_BUTTON_RIGHT, false)
		_push_mouse_button(pt, MOUSE_BUTTON_WHEEL_DOWN, true)
		_push_mouse_button(pt, MOUSE_BUTTON_WHEEL_DOWN, false)
		await process_frame
	_assert(is_equal_approx(rig.target_yaw, yaw_ui0) and is_equal_approx(rig.target_distance, dist_ui0), "在顶栏/日志/旅伴 UI 上右键拖动与滚轮绝不得影响世界镜头")

	stage.queue_free()
	await _step_frames(3)

	# =========================================================
	# 7. 三档步速 (0.5x / 1.0x / 2.0x) 下零玩法污染对照实验
	# =========================================================
	for spd in [0.5, 1.0, 2.0]:
		var res_ctrl := await _run_isolation_trial(20261299, spd, false)
		var res_cam := await _run_isolation_trial(20261299, spd, true)
		var same_spd := is_equal_approx(float(res_ctrl["time_scale"]), float(res_cam["time_scale"])) and is_equal_approx(float(res_cam["time_scale"]), spd)
		var same_age := int(res_ctrl["age"]) == int(res_cam["age"]) and absf(float(res_ctrl["year_elapsed"]) - float(res_cam["year_elapsed"])) < 0.0001
		var same_dist := absf(float(res_ctrl["distance"]) - float(res_cam["distance"])) < 0.0001
		var same_spawn := int(res_ctrl["spawns"]) == int(res_cam["spawns"]) and absf(float(res_ctrl["spawn_timer"]) - float(res_cam["spawn_timer"])) < 0.0001
		var same_npc := bool(res_ctrl["npc_used"]) == bool(res_cam["npc_used"])
		_assert(same_spd and same_age and same_dist and same_spawn and same_npc, "步速 %.1fx 对照：高强度镜头环绕/俯仰/缩放/回正不得改变步速、年龄进度、资源生成或 NPC 交互次数" % spd)

	print("[CAMERA_ORBIT_SMOKE] passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run_isolation_trial(seed_val: int, speed_scale: float, spam_camera: bool) -> Dictionary:
	var stage := await _spawn_fresh_main(seed_val)
	# 关闭自动墙钟物理步进，确保对照组与实验组严格执行相同的 60 次固定步长 dt=0.05s
	stage.set_physics_process(false)
	var session: JourneySession = stage.get("session")
	var world: TrailWorld = stage.get("world")
	session.start_new_game(seed_val)
	for _i in range(5):
		session.pick_childhood_choice(0)
	session.clock.set_time_scale(speed_scale)
	# 手动注入一位测试旅伴验证 NPC 年交互状态不受镜头干扰
	session.companion = NpcModel.generate("npc_iso", session.age, session.player_stats, "knowledge", session.rules, session.rng)
	session.companion_action_used_this_year = false

	var spawn_count := 0
	session.pickup_spawn_requested.connect(func(_id: String, _g: bool): spawn_count += 1)

	var wp := Vector2(880.0, 520.0)
	for step_i in range(60):
		if spam_camera:
			if step_i % 6 == 0:
				_push_mouse_button(wp, MOUSE_BUTTON_RIGHT, true)
				_push_mouse_motion(wp, Vector2(30.0, 12.0), MOUSE_BUTTON_MASK_RIGHT)
				_push_mouse_button(wp, MOUSE_BUTTON_RIGHT, false)
			if step_i % 9 == 0:
				_push_mouse_button(wp, MOUSE_BUTTON_WHEEL_UP if (step_i % 18 == 0) else MOUSE_BUTTON_WHEEL_DOWN, true)
				_push_mouse_button(wp, MOUSE_BUTTON_WHEEL_UP if (step_i % 18 == 0) else MOUSE_BUTTON_WHEEL_DOWN, false)
			if step_i == 40:
				_push_mouse_button(wp, MOUSE_BUTTON_MIDDLE, true)
				_push_mouse_button(wp, MOUSE_BUTTON_MIDDLE, false)
		session.tick(0.05)
		world._process(0.05)

	var out := {
		"time_scale": session.clock.time_scale,
		"age": session.age,
		"year_elapsed": session.year_elapsed_sec,
		"distance": session.total_distance_m,
		"spawn_timer": session.pickup_spawn_timer,
		"spawns": spawn_count,
		"npc_used": session.companion_action_used_this_year,
	}
	stage.queue_free()
	await _step_frames(2)
	return out
