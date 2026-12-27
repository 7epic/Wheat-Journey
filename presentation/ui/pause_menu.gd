class_name PauseMenu
extends Control
## 游戏内 ESC 暂停菜单（完全冻结游戏时间，居中双框羊皮纸手账风格 + 四周暗角黑遮罩）

signal resume_requested()
signal save_load_requested()
signal tutorial_requested()
signal settings_requested()
signal return_to_menu_requested()
signal quit_requested()
signal export_fallback_requested()

var _btn_resume: Button
var _btn_save_load: Button
var _btn_tutorial: Button
var _btn_settings: Button
var _btn_menu: Button
var _btn_quit: Button
var _status_bar: PanelContainer
var _status_label: Label
var _card_panel: PanelContainer

var _save_fail_overlay: ColorRect
var _save_fail_msg: Label
var _pending_exit_action: String = "" # "menu" | "quit"


class _PauseBackdrop extends Control:
	## 四周半透明黑遮罩 + 柔和边缘暗角（突出居中暂停卡片，压暗底层画面与气泡）
	func _draw() -> void:
		var sz: Vector2 = size
		if sz.x <= 1.0 or sz.y <= 1.0:
			return
		# 基础半透明暖黑遮罩
		draw_rect(Rect2(Vector2.ZERO, sz), Color(0.05, 0.04, 0.03, 0.56), true)
		# 四周渐变暗角条带（由外向内柔和过渡）
		var steps: int = 8
		var edge_x: float = minf(sz.x * 0.24, 240.0)
		var edge_y: float = minf(sz.y * 0.22, 180.0)
		for i: int in range(steps):
			var t0: float = float(i) / float(steps)
			var t1: float = float(i + 1) / float(steps)
			var falloff: float = (1.0 - t0) * (1.0 - t0)
			var col := Color(0.02, 0.015, 0.01, 0.065 * falloff)
			# 上下暗角
			draw_rect(Rect2(0.0, sz.y * 0.0 + edge_y * t0, sz.x, edge_y * (t1 - t0)), col, true)
			draw_rect(Rect2(0.0, sz.y - edge_y * t1, sz.x, edge_y * (t1 - t0)), col, true)
			# 左右暗角
			draw_rect(Rect2(edge_x * t0, 0.0, edge_x * (t1 - t0), sz.y), col, true)
			draw_rect(Rect2(sz.x - edge_x * t1, 0.0, edge_x * (t1 - t0), sz.y), col, true)


class _CardOrnamentFrame extends Control:
	## 羊皮纸卡片内层烫金细框与四角古典花角装饰
	func _draw() -> void:
		var sz: Vector2 = size
		if sz.x < 40.0 or sz.y < 40.0:
			return
		var pad: float = 11.0
		var inner := Rect2(Vector2(pad, pad), sz - Vector2(pad * 2.0, pad * 2.0))
		var gold_line := Color(0.788, 0.604, 0.290, 0.48)
		var gold_accent := Color(0.788, 0.604, 0.290, 0.82)
		# 细内框线
		draw_rect(inner, gold_line, false, 1.2)
		# 顶部居中小麦菱形装饰点
		var top_mid := Vector2(sz.x * 0.5, pad)
		var dm: PackedVector2Array = PackedVector2Array([
			top_mid + Vector2(0.0, -4.5),
			top_mid + Vector2(5.5, 0.0),
			top_mid + Vector2(0.0, 4.5),
			top_mid + Vector2(-5.5, 0.0),
		])
		draw_colored_polygon(dm, gold_accent)
		# 四角 L 形复古书页角标
		var arm: float = 16.0
		var inset: float = pad + 4.0
		var corners: Array[Vector2] = [
			Vector2(inset, inset),
			Vector2(sz.x - inset, inset),
			Vector2(inset, sz.y - inset),
			Vector2(sz.x - inset, sz.y - inset),
		]
		var dirs: Array[Vector2] = [
			Vector2(1.0, 1.0),
			Vector2(-1.0, 1.0),
			Vector2(1.0, -1.0),
			Vector2(-1.0, -1.0),
		]
		for ci: int in range(4):
			var c: Vector2 = corners[ci]
			var d: Vector2 = dirs[ci]
			draw_line(c, c + Vector2(d.x * arm, 0.0), gold_accent, 1.6, true)
			draw_line(c, c + Vector2(0.0, d.y * arm), gold_accent, 1.6, true)
			draw_circle(c + Vector2(d.x * 4.5, d.y * 4.5), 1.8, gold_accent)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = MenuThemeFactory.build_theme()
	_build_ui()
	visible = false


func _build_ui() -> void:
	var backdrop := _PauseBackdrop.new()
	backdrop.name = "PauseBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card_panel = PanelContainer.new()
	_card_panel.name = "PausePaperPanel"
	_card_panel.custom_minimum_size = Vector2(420.0, 0.0)
	_card_panel.add_theme_stylebox_override("panel", _make_card_style())
	center.add_child(_card_panel)

	# 叠一层忽略鼠标的内框花纹装饰
	var ornament := _CardOrnamentFrame.new()
	ornament.name = "CardOrnament"
	ornament.set_anchors_preset(Control.PRESET_FULL_RECT)
	ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_panel.add_child(ornament)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	_card_panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	# 顶部眉标 + 主标题
	var eyebrow := Label.new()
	eyebrow.text = "—  麦 穗 之 旅  —"
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.add_theme_font_size_override("font_size", 12)
	eyebrow.add_theme_color_override("font_color", MenuThemeFactory.GOLD_ACCENT)
	col.add_child(eyebrow)

	var ttl := Label.new()
	ttl.text = "旅途暂歇"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	ttl.add_theme_font_size_override("font_size", 34)
	ttl.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	col.add_child(ttl)

	var div := WheatDivider.new()
	col.add_child(div)

	# 当前旅途状态速览条（打开时根据 session 动态刷新）
	_status_bar = PanelContainer.new()
	_status_bar.visible = false
	var st_style := StyleBoxFlat.new()
	st_style.bg_color = Color(0.915, 0.870, 0.785, 0.78)
	st_style.border_color = Color(0.76, 0.65, 0.48, 0.55)
	st_style.set_border_width_all(1)
	st_style.set_corner_radius_all(8)
	st_style.content_margin_left = 14.0
	st_style.content_margin_right = 14.0
	st_style.content_margin_top = 7.0
	st_style.content_margin_bottom = 7.0
	_status_bar.add_theme_stylebox_override("panel", st_style)
	col.add_child(_status_bar)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", MenuThemeFactory.INK_BROWN)
	_status_bar.add_child(_status_label)

	var top_gap := Control.new()
	top_gap.custom_minimum_size = Vector2(0.0, 4.0)
	col.add_child(top_gap)

	# 主按钮：继续旅程
	_btn_resume = _make_menu_button("✦  继续旅程", "primary")
	_btn_resume.pressed.connect(func(): resume_requested.emit())
	col.add_child(_btn_resume)

	# 次级菜单按钮组
	_btn_save_load = _make_menu_button("存档 / 读档", "secondary")
	_btn_save_load.pressed.connect(func(): save_load_requested.emit())
	col.add_child(_btn_save_load)

	_btn_tutorial = _make_menu_button("旅途教程", "secondary")
	_btn_tutorial.pressed.connect(func(): tutorial_requested.emit())
	col.add_child(_btn_tutorial)

	_btn_settings = _make_menu_button("游戏设置", "secondary")
	_btn_settings.pressed.connect(func(): settings_requested.emit())
	col.add_child(_btn_settings)

	_btn_menu = _make_menu_button("返回主菜单", "secondary")
	_btn_menu.pressed.connect(func(): return_to_menu_requested.emit())
	col.add_child(_btn_menu)

	# 细分隔线隔开退出操作
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0.0, 1.0)
	sep.color = Color(0.725, 0.655, 0.545, 0.42)
	col.add_child(sep)

	_btn_quit = _make_menu_button("退出游戏", "danger")
	_btn_quit.pressed.connect(func(): quit_requested.emit())
	col.add_child(_btn_quit)

	# 底部按键提示
	var hint := Label.new()
	hint.text = "时间已暂停 · 按 ESC 键继续旅程"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
	col.add_child(hint)

	# 键盘焦点链
	var btns: Array[Control] = [_btn_resume, _btn_save_load, _btn_tutorial, _btn_settings, _btn_menu, _btn_quit]
	for i: int in range(btns.size()):
		btns[i].focus_neighbor_top = btns[i].get_path_to(btns[(i - 1 + btns.size()) % btns.size()])
		btns[i].focus_neighbor_bottom = btns[i].get_path_to(btns[(i + 1) % btns.size()])

	_build_save_fail_dialog()


func _make_card_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.968, 0.946, 0.896, 0.985)
	sb.border_color = Color(0.71, 0.59, 0.41, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color(0.03, 0.02, 0.01, 0.46)
	sb.shadow_size = 28
	sb.shadow_offset = Vector2(0.0, 10.0)
	return sb


func _make_btn_style(bg: Color, border: Color, border_w: int = 1, radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb


func _make_menu_button(label_text: String, kind: String) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0.0, 48.0 if kind == "primary" else 44.0)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	btn.add_theme_font_size_override("font_size", 21 if kind == "primary" else 19)

	if kind == "primary":
		var n := _make_btn_style(Color(0.91, 0.80, 0.56, 0.98), Color(0.72, 0.53, 0.24, 0.95), 2, 9)
		var h := _make_btn_style(Color(0.95, 0.85, 0.62, 1.0), Color(0.80, 0.60, 0.26, 1.0), 2, 9)
		var p := _make_btn_style(Color(0.84, 0.72, 0.48, 1.0), Color(0.65, 0.47, 0.20, 1.0), 2, 9)
		btn.add_theme_stylebox_override("normal", n)
		btn.add_theme_stylebox_override("hover", h)
		btn.add_theme_stylebox_override("pressed", p)
		btn.add_theme_stylebox_override("focus", h)
		btn.add_theme_color_override("font_color", Color(0.18, 0.14, 0.08, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(0.14, 0.10, 0.05, 1.0))
		btn.add_theme_color_override("font_focus_color", Color(0.14, 0.10, 0.05, 1.0))
		btn.add_theme_color_override("font_pressed_color", Color(0.18, 0.14, 0.08, 1.0))
	elif kind == "danger":
		var n := _make_btn_style(Color(0.96, 0.92, 0.88, 0.72), Color(0.74, 0.46, 0.39, 0.55), 1, 8)
		var h := _make_btn_style(Color(0.95, 0.86, 0.82, 0.94), MenuThemeFactory.DANGER_RUST, 1, 8)
		var p := _make_btn_style(Color(0.90, 0.78, 0.73, 0.98), MenuThemeFactory.DANGER_RUST, 1, 8)
		btn.add_theme_stylebox_override("normal", n)
		btn.add_theme_stylebox_override("hover", h)
		btn.add_theme_stylebox_override("pressed", p)
		btn.add_theme_stylebox_override("focus", h)
		btn.add_theme_color_override("font_color", MenuThemeFactory.DANGER_RUST)
		btn.add_theme_color_override("font_hover_color", Color(0.58, 0.22, 0.16, 1.0))
		btn.add_theme_color_override("font_focus_color", Color(0.58, 0.22, 0.16, 1.0))
		btn.add_theme_color_override("font_pressed_color", Color(0.52, 0.18, 0.13, 1.0))
	else:
		var n := _make_btn_style(Color(0.985, 0.968, 0.930, 0.86), Color(0.75, 0.67, 0.54, 0.65), 1, 8)
		var h := _make_btn_style(Color(0.96, 0.91, 0.80, 0.98), MenuThemeFactory.GOLD_ACCENT, 1, 8)
		var p := _make_btn_style(Color(0.91, 0.85, 0.72, 1.0), MenuThemeFactory.GOLD_ACCENT, 1, 8)
		btn.add_theme_stylebox_override("normal", n)
		btn.add_theme_stylebox_override("hover", h)
		btn.add_theme_stylebox_override("pressed", p)
		btn.add_theme_stylebox_override("focus", h)
		btn.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
		btn.add_theme_color_override("font_hover_color", Color(0.16, 0.14, 0.09, 1.0))
		btn.add_theme_color_override("font_focus_color", Color(0.16, 0.14, 0.09, 1.0))
		btn.add_theme_color_override("font_pressed_color", Color(0.16, 0.14, 0.09, 1.0))

	return btn


func _build_save_fail_dialog() -> void:
	_save_fail_overlay = ColorRect.new()
	_save_fail_overlay.name = "SaveFailOverlay"
	_save_fail_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_save_fail_overlay.color = Color(0.08, 0.06, 0.04, 0.55)
	_save_fail_overlay.visible = false
	_save_fail_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_save_fail_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_save_fail_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460.0, 0.0)
	panel.add_theme_stylebox_override("panel", MenuThemeFactory.make_paper_style(0.98, 10, 2, MenuThemeFactory.DANGER_RUST))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	var ttl := Label.new()
	ttl.text = "未能完成自动存档"
	ttl.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	ttl.add_theme_font_size_override("font_size", 26)
	ttl.add_theme_color_override("font_color", MenuThemeFactory.DANGER_RUST)
	box.add_child(ttl)

	_save_fail_msg = Label.new()
	_save_fail_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_fail_msg.text = "当前进度未能成功写入磁盘。建议先前往设置导出存档，避免进度丢失。"
	box.add_child(_save_fail_msg)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)

	var cancel_btn := Button.new()
	cancel_btn.text = "留在旅途"
	cancel_btn.pressed.connect(func():
		_save_fail_overlay.visible = false
		_pending_exit_action = ""
	)
	row.add_child(cancel_btn)

	var export_btn := Button.new()
	export_btn.text = "去导出存档"
	export_btn.add_theme_stylebox_override("normal", MenuThemeFactory.make_flat_button_style(Color(0.92, 0.83, 0.64, 0.96), MenuThemeFactory.GOLD_ACCENT, 1, 4))
	export_btn.pressed.connect(func():
		_save_fail_overlay.visible = false
		_pending_exit_action = ""
		export_fallback_requested.emit()
	)
	row.add_child(export_btn)


func _refresh_journey_summary(session: JourneySession) -> void:
	if _status_bar == null or _status_label == null:
		return
	if session == null:
		_status_bar.visible = false
		return
	var season_names: Array[String] = ["春", "夏", "秋", "冬"]
	var s_idx: int = clampi(session.get_season_index(), 0, 3)
	var season_txt: String = season_names[s_idx] + "季"
	var comp_txt: String = ("同伴：" + session.companion.npc_name) if session.companion != null else "独行旅途"
	_status_label.text = "%d 岁  ·  %s  ·  %d 金币  ·  %s" % [
		session.age,
		season_txt,
		session.gold,
		comp_txt,
	]
	_status_bar.visible = true


func open_pause(session: JourneySession = null) -> void:
	_save_fail_overlay.visible = false
	_refresh_journey_summary(session)
	visible = true
	if _btn_resume != null:
		_btn_resume.grab_focus()


func close_pause() -> void:
	_save_fail_overlay.visible = false
	visible = false


func show_save_failed_prompt(reason: String, action_kind: String) -> void:
	_pending_exit_action = action_kind
	_save_fail_msg.text = "当前进度未能成功写入磁盘（%s）。\n建议先前往「设置 - 存档」导出备份，避免进度静默丢失。" % reason
	_save_fail_overlay.visible = true
