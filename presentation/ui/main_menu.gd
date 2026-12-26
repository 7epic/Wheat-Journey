class_name MainMenu
extends Control
## 《麦穗与爱情》独立可实例化主菜单（左 35% 极淡米白渐变衬底 + 右 65% 完整 3D 麦田行路景观）

signal start_new_life_requested()
signal continue_journey_requested()
signal tutorial_requested()
signal records_requested()
signal settings_requested()
signal quit_requested()

var _veil: TextureRect
var _title_label: Label
var _divider: WheatDivider
var _menu_box: VBoxContainer
var _btn_start: WheatMenuButton
var _btn_continue: WheatMenuButton
var _btn_tutorial: WheatMenuButton
var _btn_records: WheatMenuButton
var _btn_settings: WheatMenuButton
var _btn_quit: WheatMenuButton
var _key_hint: Label

var _confirm_overlay: ColorRect
var _confirm_panel: PanelContainer
var _confirm_msg: Label
var _confirm_yes: Button
var _confirm_no: Button

var _has_active_save: bool = false
var _save_summary: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	theme = MenuThemeFactory.build_theme()
	_build_ui()
	refresh_save_state({"exists": false, "valid": false, "ended": false, "reason": "暂无存档"})


func _build_ui() -> void:
	# 1. 左侧约 35% 极淡柔暖米白渐变衬底（不罩暗全屏，右侧 65% 完全留给 3D 麦田行路景观）
	_veil = TextureRect.new()
	_veil.name = "LeftCreamVeil"
	_veil.anchor_left = 0.0
	_veil.anchor_top = 0.0
	_veil.anchor_right = 0.44
	_veil.anchor_bottom = 1.0
	_veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_veil.stretch_mode = TextureRect.STRETCH_SCALE
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.56, 0.82, 1.0])
	grad.colors = PackedColorArray([
		Color(0.961, 0.937, 0.886, 0.88),
		Color(0.961, 0.937, 0.886, 0.68),
		Color(0.961, 0.937, 0.886, 0.22),
		Color(0.961, 0.937, 0.886, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.0, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 16
	_veil.texture = tex
	add_child(_veil)

	# 2. 左侧 35% 主内容容器
	var left_margin := MarginContainer.new()
	left_margin.name = "LeftContentMargin"
	left_margin.anchor_left = 0.0
	left_margin.anchor_top = 0.0
	left_margin.anchor_right = 0.35
	left_margin.anchor_bottom = 1.0
	left_margin.add_theme_constant_override("margin_left", 92)
	left_margin.add_theme_constant_override("margin_right", 28)
	left_margin.add_theme_constant_override("margin_top", 84)
	left_margin.add_theme_constant_override("margin_bottom", 48)
	left_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left_margin)

	var col := VBoxContainer.new()
	col.name = "MainColumn"
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_margin.add_child(col)

	# 游戏标题（1920x1080 下 64px，不加虚构宣传文案）
	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.text = "麦穗之旅"
	_title_label.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	_title_label.add_theme_font_size_override("font_size", 64)
	_title_label.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	col.add_child(_title_label)

	# 标题下短麦穗装饰纹样
	_divider = WheatDivider.new()
	_divider.name = "TitleDivider"
	col.add_child(_divider)

	var top_spacer := Control.new()
	top_spacer.custom_minimum_size = Vector2(0.0, 28.0)
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_spacer.size_flags_stretch_ratio = 0.50
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top_spacer)

	# 竖排菜单列表（28px，收紧按钮宽度避免焦点框探入风景，间距舒展均匀铺开）
	_menu_box = VBoxContainer.new()
	_menu_box.name = "MenuButtons"
	_menu_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_menu_box.add_theme_constant_override("separation", 22)
	col.add_child(_menu_box)

	_btn_start = WheatMenuButton.new()
	_btn_start.name = "StartButton"
	_btn_start.font_size = 28
	_btn_start.pressed.connect(_on_start_pressed)
	_menu_box.add_child(_btn_start)

	_btn_continue = WheatMenuButton.new()
	_btn_continue.name = "ContinueButton"
	_btn_continue.font_size = 28
	_btn_continue.pressed.connect(func(): continue_journey_requested.emit())
	_menu_box.add_child(_btn_continue)

	_btn_tutorial = WheatMenuButton.new()
	_btn_tutorial.name = "TutorialButton"
	_btn_tutorial.font_size = 28
	_btn_tutorial.set_menu_state("旅途教程", false, "", false)
	_btn_tutorial.pressed.connect(func(): tutorial_requested.emit())
	_menu_box.add_child(_btn_tutorial)

	_btn_records = WheatMenuButton.new()
	_btn_records.name = "RecordsButton"
	_btn_records.font_size = 28
	_btn_records.set_menu_state("回顾记录", false, "", false)
	_btn_records.pressed.connect(func(): records_requested.emit())
	_menu_box.add_child(_btn_records)

	_btn_settings = WheatMenuButton.new()
	_btn_settings.name = "SettingsButton"
	_btn_settings.font_size = 28
	_btn_settings.set_menu_state("设置", false, "", false)
	_btn_settings.pressed.connect(func(): settings_requested.emit())
	_menu_box.add_child(_btn_settings)

	_btn_quit = WheatMenuButton.new()
	_btn_quit.name = "QuitButton"
	_btn_quit.font_size = 28
	_btn_quit.set_menu_state("退出", false, "", false)
	_btn_quit.pressed.connect(func(): quit_requested.emit())
	_menu_box.add_child(_btn_quit)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.size_flags_stretch_ratio = 0.85
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(spacer)

	_key_hint = Label.new()
	_key_hint.name = "KeyHintLabel"
	_key_hint.text = "↑↓ 选择  ·  Enter 确认"
	_key_hint.add_theme_font_size_override("font_size", 18)
	_key_hint.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
	col.add_child(_key_hint)

	# 多槽位存读档下开始新的人生不会覆盖手动存档，不再弹出覆盖确认


func refresh_save_state(summary: Dictionary) -> void:
	_save_summary = summary.duplicate(true)
	var valid := bool(summary.get("valid", false))
	var ended := bool(summary.get("ended", false))
	_has_active_save = valid and not ended

	if _has_active_save:
		var pname := String(summary.get("player_name", "")).strip_edges()
		var age_v := int(summary.get("age", 10))
		var season_v := String(summary.get("season", "春"))
		var sub := ("%s · %d岁 · %s" % [pname, age_v, season_v]) if pname != "" else ("%d岁 · %s" % [age_v, season_v])
		_btn_continue.set_menu_state("继续旅程", false, sub, true)
		_btn_start.set_menu_state("开始人生", false, "", false)
		# 有存档时「继续旅程」置顶为主要按钮
		_menu_box.move_child(_btn_continue, 0)
		_menu_box.move_child(_btn_start, 1)
	else:
		var reason := String(summary.get("reason", "暂无存档"))
		if reason == "":
			reason = "暂无存档"
		_btn_start.set_menu_state("开始人生", false, "", true)
		_btn_continue.set_menu_state("继续旅程", true, reason, false)
		_menu_box.move_child(_btn_start, 0)
		_menu_box.move_child(_btn_continue, 1)

	_wire_focus_chain()


func _wire_focus_chain() -> void:
	var active: Array[Control] = []
	for c in _menu_box.get_children():
		if c is BaseButton and not (c as BaseButton).disabled:
			active.append(c as Control)
	for i in range(active.size()):
		var cur := active[i]
		var prev := active[(i - 1 + active.size()) % active.size()]
		var nxt := active[(i + 1) % active.size()]
		cur.focus_neighbor_top = cur.get_path_to(prev)
		cur.focus_neighbor_bottom = cur.get_path_to(nxt)


func focus_default_button() -> void:
	if _has_active_save and not _btn_continue.disabled:
		_btn_continue.grab_focus()
	else:
		_btn_start.grab_focus()


func is_confirm_open() -> bool:
	return _confirm_overlay != null and _confirm_overlay.visible


func close_confirm() -> void:
	if _confirm_overlay != null:
		_confirm_overlay.visible = false
	focus_default_button()


func _on_start_pressed() -> void:
	start_new_life_requested.emit()
