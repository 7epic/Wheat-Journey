extends SceneTree
## 低生存属性四周泛红闪烁视觉预警正向+边界无头烟测

var _passed: int = 0
var _failed: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] ", msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var sess := JourneySession.new()
	sess.start_new_game(77, false)
	while sess.phase == JourneySession.Phase.CHILDHOOD:
		sess.pick_childhood_choice(0)

	var hud := GameHud.new()
	root.add_child(hud)
	hud.setup(sess)
	await _wait_frames(3)

	var overlay: DangerVignetteOverlay = hud.danger_vignette
	_check(overlay != null, "GameHud 正确挂载 DangerVignetteOverlay")
	_check(overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE, "警示浮层 mouse_filter 为 IGNORE，绝不拦截输入")

	# 1. 健康状态：安全无泛红
	var maxv := SurvivalSystem.get_max_values(sess.player_stats, sess.equipment)
	for k in SurvivalSystem.STATUS_KEYS:
		sess.survival[k] = float(maxv[k]) * 0.80
		sess.zero_years[k] = 0
	hud.refresh_all()
	var st_safe := SurvivalSystem.evaluate_danger_state(sess.survival, sess.zero_years, sess.player_stats, sess.equipment)
	_check(not bool(st_safe["active"]) and is_zero_approx(float(st_safe["severity"])), "四维生存健康时危险度为 0")
	_check(not overlay.visible, "安全状态下泛红浮层保持隐藏")

	# 2. 单项低值（饮水 18/100）：柔和泛红预警 + 顶栏 [低] 标红 + 不拦截中心点击
	sess.survival["thirst"] = 18.0
	hud.refresh_all()
	var st_low := SurvivalSystem.evaluate_danger_state(sess.survival, sess.zero_years, sess.player_stats, sess.equipment)
	_check(bool(st_low["active"]) and String(st_low["worst_key"]) == "thirst" and not bool(st_low["is_critical"]), "饮水 18/100 正确触发温和预警而非危急态")
	_check(float(st_low["severity"]) >= 0.30 and float(st_low["severity"]) <= 0.75, "饮水 18/100 危险强度合理（%.2f）" % float(st_low["severity"]))
	_check(overlay.visible and overlay.get_target_severity() > 0.30, "预警激活后浮层可见且目标强度同步")
	_check(String(hud.top_bar.bar_labels["thirst"].text).contains("[低]"), "顶栏饮水标签同步显示 [低] 提醒")
	_check(not hud.is_mouse_over_ui(Vector2(960.0, 540.0)), "泛红浮层激活时屏幕中央点击不被判定为 UI 遮挡")

	# 3. 舒缓呼吸波形动态变化校验（模拟 3.2 秒完整周期步进）
	var p_min := 1.0
	var p_max := 0.0
	for _i in range(80):
		overlay._process(0.04)
		p_min = minf(p_min, overlay.get_current_pulse())
		p_max = maxf(p_max, overlay.get_current_pulse())
	_check(p_max - p_min >= 0.70, "泛红呼吸波形真实完整周期起伏（min=%.2f, max=%.2f）" % [p_min, p_max])

	# 4. 危急态（体力 6）与双项过低叠加 + 归零年数满分危急态
	sess.survival["stamina"] = 6.0
	hud.refresh_all()
	var st_crit := SurvivalSystem.evaluate_danger_state(sess.survival, sess.zero_years, sess.player_stats, sess.equipment)
	_check(bool(st_crit["is_critical"]) and (st_crit["low_keys"] as Array).size() == 2, "多项低值全部记入 low_keys 且进入危急态")
	_check(float(st_crit["severity"]) > float(st_low["severity"]), "危急/多项低值强度高于单项轻度低值（%.2f > %.2f）" % [float(st_crit["severity"]), float(st_low["severity"])])
	_check(String(hud.top_bar.bar_labels["stamina"].text).contains("[危]"), "顶栏体力危急态同步显示 [危] 提醒")

	sess.survival["hunger"] = 0.0
	sess.zero_years["hunger"] = 1
	hud.refresh_all()
	var st_zero := SurvivalSystem.evaluate_danger_state(sess.survival, sess.zero_years, sess.player_stats, sess.equipment)
	_check(is_equal_approx(float(st_zero["severity"]), 1.0) and bool(st_zero["is_critical"]), "任一属性归零后危险度达到上限 1.0")

	# 5. 状态屏蔽边界：暂停菜单 / 终局 / 童年态立刻隐藏
	sess.clock.set_paused("pause_menu", true)
	hud.refresh_all()
	_check(not overlay.visible and is_zero_approx(overlay.get_current_severity()), "打开 ESC 暂停菜单时立刻静默隐藏泛红浮层")
	sess.clock.set_paused("pause_menu", false)
	hud.refresh_all()
	_check(overlay.visible, "从暂停菜单恢复局内后重新显示预警")

	sess.phase = JourneySession.Phase.ENDED
	hud.refresh_all()
	_check(not overlay.visible, "终局界面禁止残留泛红闪烁")

	# 6. 恢复饮水/饱腹/体力后平滑淡出并隐藏
	sess.phase = JourneySession.Phase.WALKING
	for k in SurvivalSystem.STATUS_KEYS:
		sess.survival[k] = float(maxv[k])
		sess.zero_years[k] = 0
	hud.refresh_all()
	for _i in range(40):
		overlay._process(0.05)
	_check(not overlay.visible and is_zero_approx(overlay.get_current_severity()), "属性恢复健康后泛红平滑淡出并关闭")

	print("DANGER_VIGNETTE_SMOKE: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame
