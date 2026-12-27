class_name WheatMenuButton
extends BaseButton
## 主菜单专用五态文字按钮：普通深棕绿 / 悬停 140ms 细金线与麦穗纹样自左展开 / 按下微缩 / 键盘焦点细金描边 / 禁用保持可读

@export var label_text: String = "按钮":
	set(v):
		label_text = v
		queue_redraw()

@export var hint_text: String = "":
	set(v):
		hint_text = v
		queue_redraw()

@export var is_primary: bool = false:
	set(v):
		is_primary = v
		queue_redraw()

@export var font_size: int = 28:
	set(v):
		font_size = v
		_update_min_size()
		queue_redraw()

var _hover_progress: float = 0.0
var _press_scale: float = 1.0
var _tween: Tween = null


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_update_min_size()
	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))
	focus_entered.connect(_on_focus_changed.bind(true))
	focus_exited.connect(_on_focus_changed.bind(false))
	button_down.connect(_on_press_changed.bind(true))
	button_up.connect(_on_press_changed.bind(false))


func _update_min_size() -> void:
	var font := MenuThemeFactory.get_title_font()
	var sub_font := MenuThemeFactory.get_body_font()
	var main_h := font.get_height(font_size) if font != null else float(font_size) * 1.25
	if hint_text != "" and not disabled:
		var hint_size := maxi(16, int(round(float(font_size) * 0.58)))
		var sub_h := sub_font.get_height(hint_size) if sub_font != null else float(hint_size) * 1.25
		var total_h := ceilf(main_h + 10.0 + sub_h) + 28.0
		custom_minimum_size = Vector2(320.0, maxf(78.0, total_h))
	else:
		var total_h := ceilf(main_h) + 24.0
		custom_minimum_size = Vector2(320.0, maxf(54.0, total_h))


func set_menu_state(p_text: String, p_disabled: bool = false, p_hint: String = "", p_primary: bool = false) -> void:
	label_text = p_text
	disabled = p_disabled
	hint_text = p_hint
	is_primary = p_primary
	mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
	if disabled:
		_hover_progress = 0.0
		_press_scale = 1.0
	_update_min_size()
	queue_redraw()


func _on_hover_changed(entered: bool) -> void:
	if disabled:
		return
	_animate_hover(1.0 if (entered or has_focus()) else 0.0)


func _on_focus_changed(focused: bool) -> void:
	if disabled:
		return
	_animate_hover(1.0 if (focused or is_hovered()) else 0.0)
	queue_redraw()


func _on_press_changed(is_down: bool) -> void:
	if disabled:
		return
	var target := 0.965 if is_down else 1.0
	var tw := create_tween()
	tw.tween_method(func(v: float):
		_press_scale = v
		queue_redraw()
	, _press_scale, target, 0.08)


func _animate_hover(target: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_OUT)
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.tween_method(func(v: float):
		_hover_progress = v
		queue_redraw()
	, _hover_progress, target, 0.14)


func _draw() -> void:
	var font := MenuThemeFactory.get_title_font()
	var sub_font := MenuThemeFactory.get_body_font()
	var rect := Rect2(Vector2.ZERO, size)

	# 键盘焦点明确细金描边（不使用厚框或发光）
	if has_focus() and not disabled:
		var focus_rect := Rect2(Vector2(2.0, 2.0), Vector2(size.x - 4.0, size.y - 4.0))
		draw_rect(focus_rect, Color(MenuThemeFactory.GOLD_ACCENT.r, MenuThemeFactory.GOLD_ACCENT.g, MenuThemeFactory.GOLD_ACCENT.b, 0.07), true)
		draw_rect(focus_rect, MenuThemeFactory.GOLD_ACCENT, false, 1.5, true)

	# 按下微缩变换（以左侧中点为基准，保持排版稳重）
	if absf(_press_scale - 1.0) > 0.001:
		draw_set_transform(Vector2(14.0, size.y * 0.5), 0.0, Vector2(_press_scale, _press_scale))
		draw_set_transform(Vector2(14.0 * (1.0 - _press_scale), size.y * 0.5 * (1.0 - _press_scale)), 0.0, Vector2(_press_scale, _press_scale))

	var base_x := 16.0
	var shift_x := _hover_progress * 18.0
	var text_col: Color
	if disabled:
		text_col = MenuThemeFactory.INK_DISABLED
	elif is_primary:
		text_col = MenuThemeFactory.INK_PRIMARY.lerp(Color(0.55, 0.38, 0.14, 1.0), 0.35 + _hover_progress * 0.55)
	else:
		text_col = MenuThemeFactory.INK_PRIMARY.lerp(Color(0.52, 0.36, 0.13, 1.0), _hover_progress * 0.85)

	var main_h := font.get_height(font_size)
	var ascent := font.get_ascent(font_size)
	var has_sub_line := (hint_text != "" and not disabled)
	var hint_size := maxi(16, int(round(float(font_size) * 0.58)))
	var sub_h := sub_font.get_height(hint_size) if has_sub_line else 0.0
	var sub_ascent := sub_font.get_ascent(hint_size) if has_sub_line else 0.0
	var line_gap := 10.0
	var content_h := (main_h + line_gap + sub_h) if has_sub_line else main_h
	var top_y := (size.y - content_h) * 0.5

	# 悬停态自左展开的细小麦穗纹样（与主文字垂直居中对齐）
	if _hover_progress > 0.02 and not disabled:
		var ear_col := Color(MenuThemeFactory.GOLD_ACCENT.r, MenuThemeFactory.GOLD_ACCENT.g, MenuThemeFactory.GOLD_ACCENT.b, _hover_progress)
		var stem_x := base_x + 4.0
		var mid_y := top_y + main_h * 0.50
		draw_line(Vector2(stem_x, mid_y + 8.0), Vector2(stem_x + 2.0, mid_y - 9.0), ear_col, 1.4, true)
		for i in range(3):
			var gy := mid_y + 3.0 - float(i) * 4.5
			draw_line(Vector2(stem_x + 1.0, gy), Vector2(stem_x - 3.5, gy - 3.0), ear_col, 1.3, true)
			draw_line(Vector2(stem_x + 1.0, gy), Vector2(stem_x + 5.5, gy - 3.0), ear_col, 1.3, true)

	# 主按钮文字（上下留白严格对称）
	var text_pos := Vector2(base_x + shift_x, top_y + ascent)
	draw_string(font, text_pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_col)

	var text_w := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

	# 细金色下划线自左展开（位于主字与副字正中空隙，绝不压字或压边框）
	if not disabled:
		var line_prog := maxf(_hover_progress, 0.35 if is_primary else 0.0)
		if line_prog > 0.02:
			var line_y := top_y + main_h + (2.0 if has_sub_line else 3.0)
			var line_w := (text_w + 14.0) * line_prog
			var line_col := Color(MenuThemeFactory.GOLD_ACCENT.r, MenuThemeFactory.GOLD_ACCENT.g, MenuThemeFactory.GOLD_ACCENT.b, 0.45 + 0.55 * _hover_progress)
			draw_line(Vector2(text_pos.x, line_y), Vector2(text_pos.x + line_w, line_y), line_col, 1.6, true)

	# 禁用原因（同行右侧柔和深棕字 + 轻米白背衬保证亮草底可读）或有存档摘要（主按钮下方留白淡字）
	if hint_text != "":
		if disabled:
			var hx := text_pos.x + text_w + 14.0
			var hy := text_pos.y - 2.0
			var hint_sz := sub_font.get_string_size(hint_text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_size)
			var pill_h := sub_font.get_height(hint_size) + 4.0
			var pill_y := hy - sub_font.get_ascent(hint_size) - 2.0
			draw_rect(Rect2(hx - 7.0, pill_y, hint_sz.x + 14.0, pill_h), Color(0.965, 0.942, 0.890, 0.68), true)
			draw_string(sub_font, Vector2(hx, hy), hint_text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_size, Color(0.36, 0.32, 0.27, 0.92))
		else:
			var sub_y := top_y + main_h + line_gap + sub_ascent
			draw_string(sub_font, Vector2(text_pos.x, sub_y), hint_text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_size, MenuThemeFactory.INK_MUTED)
