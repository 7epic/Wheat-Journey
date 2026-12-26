class_name UiThemeHelper
extends RefCounted
## 统一简洁牧歌风半透明 UI 样式系统（暖象牙玻璃底板、细微立体按压按钮、胶囊进度条）

const PAPER_BG: Color = Color(0.985, 0.962, 0.918, 0.72)
const PAPER_GLASS: Color = Color(0.988, 0.968, 0.928, 0.64)
const PAPER_ALT: Color = Color(0.965, 0.932, 0.862, 0.76)
const BORDER_BROWN: Color = Color(0.56, 0.43, 0.28, 0.58)
const INK_DARK: Color = Color(0.17, 0.12, 0.08, 1.0)
const INK_MUTED: Color = Color(0.38, 0.30, 0.22, 0.94)
const ACCENT_AMBER: Color = Color(0.84, 0.56, 0.20, 1.0)
const ACCENT_SAGE: Color = Color(0.28, 0.52, 0.35, 1.0)
const UI_FONT_SCALE: float = 1.42
const UI_FONT_MIN_PX: int = 16


static func scaled_font_size(base_size: int) -> int:
	return maxi(UI_FONT_MIN_PX, int(round(float(base_size) * UI_FONT_SCALE)))


static func make_panel_style(bg: Color = PAPER_BG, radius: int = 14, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = BORDER_BROWN
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = maxi(border_w, 2)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.08, 0.05, 0.02, 0.14)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func make_glass_panel_style(alpha: float = 0.64, radius: int = 14) -> StyleBoxFlat:
	var sb := make_panel_style(Color(0.988, 0.968, 0.928, alpha), radius, 1)
	sb.border_color = Color(0.64, 0.52, 0.36, 0.56)
	return sb


static func style_label(lbl: Label, size: int = 14, col: Color = INK_DARK) -> Label:
	lbl.add_theme_font_size_override("font_size", scaled_font_size(size))
	lbl.add_theme_color_override("font_color", col)
	return lbl


static func make_button(text: String, min_w: float = 0.0, accent: bool = false) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if min_w > 0.0:
		btn.custom_minimum_size = Vector2(round(min_w * 1.15), 36)
	else:
		btn.custom_minimum_size = Vector2(0, 36)
	btn.add_theme_font_size_override("font_size", scaled_font_size(13))
	btn.add_theme_color_override("font_color", INK_DARK)
	btn.add_theme_color_override("font_hover_color", Color(0.12, 0.08, 0.04, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.12, 0.08, 0.04, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.55, 0.50, 0.45, 0.78))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.95, 0.83, 0.56, 0.90) if accent else Color(0.985, 0.962, 0.916, 0.76)
	normal.border_color = Color(0.72, 0.50, 0.20, 0.78) if accent else Color(0.58, 0.46, 0.32, 0.52)
	normal.border_width_left = 1
	normal.border_width_right = 1
	normal.border_width_top = 1
	normal.border_width_bottom = 2
	normal.set_corner_radius_all(10)
	normal.shadow_color = Color(0.10, 0.06, 0.02, 0.10)
	normal.shadow_size = 4
	normal.shadow_offset = Vector2(0, 2)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.98, 0.87, 0.60, 0.96) if accent else Color(0.995, 0.98, 0.945, 0.94)
	hover.border_color = Color(0.78, 0.54, 0.18, 0.92) if accent else Color(0.68, 0.52, 0.30, 0.78)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.88, 0.74, 0.46, 0.96) if accent else Color(0.92, 0.87, 0.78, 0.92)
	pressed.border_width_bottom = 1
	pressed.shadow_size = 1

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.88, 0.85, 0.80, 0.48)
	disabled.border_color = Color(0.62, 0.56, 0.48, 0.32)
	disabled.shadow_size = 0

	var focus := StyleBoxEmpty.new()

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", focus)
	return btn


static func make_bar(fill_color: Color, max_val: float = 100.0) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = max_val
	pb.value = max_val
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(92, 13)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.28, 0.22, 0.15, 0.20)
	bg.border_color = Color(0.56, 0.45, 0.30, 0.28)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(7)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_color
	fg.set_corner_radius_all(7)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb
