extends SceneTree
## 主菜单排版（双分辨率无越界）、WheatMenuButton 双行留白、TutorialPanel 与 PauseMenu 正向+边界烟测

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
	var menu_scene := load("res://scenes/ui/main_menu.tscn") as PackedScene
	var pause_scene := load("res://scenes/ui/pause_menu.tscn") as PackedScene
	_check(menu_scene != null and pause_scene != null, "主菜单与暂停菜单场景均可正常加载")

	var canvas := CanvasLayer.new()
	root.add_child(canvas)

	var menu := menu_scene.instantiate() as MainMenu
	var pause := pause_scene.instantiate() as PauseMenu
	var tut := TutorialPanel.new()
	canvas.add_child(menu)
	canvas.add_child(pause)
	canvas.add_child(tut)
	await _wait_frames(3)

	# 1. 无存档与有存档态切换 + 信号触发
	var tut_from_menu := [0]
	menu.tutorial_requested.connect(func(): tut_from_menu[0] += 1)
	menu.refresh_save_state({"exists": false, "valid": false, "ended": false, "reason": "暂无存档"})
	await _wait_frames(2)
	_check(menu._menu_box.get_child_count() == 5, "主菜单包含 5 个核心选项（含旅途教程）")
	_check(menu._btn_continue.disabled, "无存档时继续旅程禁用")
	_check(menu._menu_box.get_child(0) == menu._btn_start, "无存档时开始人生置顶")

	menu.refresh_save_state({"exists": true, "valid": true, "ended": false, "player_name": "江文博", "age": 16, "season": "春"})
	menu.focus_default_button()
	await _wait_frames(2)
	_check(not menu._btn_continue.disabled, "有存档时继续旅程可用")
	_check(menu._menu_box.get_child(0) == menu._btn_continue, "有存档时继续旅程置顶")
	_check(menu._btn_continue.size.y >= 78.0, "双行继续旅程按钮高度充足（%.1f >= 78）" % menu._btn_continue.size.y)
	_check(menu._btn_tutorial.size.y >= 54.0, "单行菜单按钮高度充足（%.1f >= 54）" % menu._btn_tutorial.size.y)
	menu._btn_tutorial.pressed.emit()
	_check(tut_from_menu[0] == 1, "点击主菜单旅途教程按钮触发 tutorial_requested 信号")

	# 2. 双分辨率（1280x720 与 1920x1080）主菜单、教程面板与暂停菜单零越界/零坍缩验证
	for vp in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = vp
		tut.open_panel("main_menu", 0)
		pause.open_pause()
		await _wait_frames(3)
		var canvas_sz: Vector2 = menu.get_viewport().get_visible_rect().size
		var mr: Rect2 = menu._menu_box.get_global_rect()
		_check(mr.position.x >= 0.0 and mr.end.x <= canvas_sz.x * 0.42 and mr.end.y <= canvas_sz.y - 24.0, "%dx%d 主菜单五按钮均在左侧安全区无越界（end=%.0f,%.0f / %.0fx%.0f）" % [vp.x, vp.y, mr.end.x, mr.end.y, canvas_sz.x, canvas_sz.y])
		var tr: Rect2 = tut._paper_panel.get_global_rect()
		_check(tr.size.x >= 600.0 and tr.size.y >= canvas_sz.y - 90.0 and tr.end.x <= canvas_sz.x and tr.end.y <= canvas_sz.y, "%dx%d 教程面板正确铺开无坍缩越界（%.0fx%.0f）" % [vp.x, vp.y, tr.size.x, tr.size.y])
		_check(tut._scroll.size.y >= 300.0, "%dx%d 教程滚动内容区高度正常（%.0f >= 300）" % [vp.x, vp.y, tut._scroll.size.y])
		var pr: Rect2 = pause.get_node("PausePaperPanel").get_global_rect()
		_check(pr.position.y >= 0.0 and pr.end.y <= canvas_sz.y, "%dx%d 暂停菜单纵向居中无越界" % [vp.x, vp.y])

	# 3. 教程页签切换与边界索引夹紧 + 重复关闭防御
	var close_count := [0]
	tut.closed.connect(func(): close_count[0] += 1)
	tut.open_panel("in_game", 99)
	_check(tut._active_tab == 3 and tut.get_origin_mode() == "in_game", "越界页签索引 99 安全夹紧至末页 3")
	tut._switch_tab(-5)
	_check(tut._active_tab == 0, "负页签索引 -5 安全夹紧至首页 0")
	for idx in range(4):
		tut._switch_tab(idx)
		var vis_cnt := 0
		for p in tut._tab_pages:
			if p.visible:
				vis_cnt += 1
		_check(vis_cnt == 1 and tut._tab_pages[idx].visible, "教程切换至页签 %d 时仅显示对应一页" % idx)
	tut.close_panel()
	tut.close_panel()
	_check(not tut.visible and close_count[0] == 1, "关闭教程仅触发一次 closed 信号，重复关闭不重入")

	# 4. 暂停菜单 5 项焦点链与信号验证
	var tut_from_pause := [0]
	pause.tutorial_requested.connect(func(): tut_from_pause[0] += 1)
	pause._btn_tutorial.pressed.emit()
	_check(tut_from_pause[0] == 1, "暂停菜单旅途教程按钮触发 tutorial_requested 信号")
	_check(pause._btn_resume.focus_neighbor_bottom == pause._btn_resume.get_path_to(pause._btn_tutorial), "暂停菜单焦点链：继续旅程 -> 旅途教程")
	_check(pause._btn_tutorial.focus_neighbor_bottom == pause._btn_tutorial.get_path_to(pause._btn_settings), "暂停菜单焦点链：旅途教程 -> 设置")

	print("MENU_TUTORIAL_SMOKE: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame
