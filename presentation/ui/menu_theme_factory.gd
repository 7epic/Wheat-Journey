class_name MenuThemeFactory
extends RefCounted
## 主菜单、设置与启程序幕统一视觉 Theme 构建器（低饱和暖米白/浅金/草木绿/深棕灰 + 免费系统中文书法/宋体栈）

const CREAM_BG := Color(0.961, 0.937, 0.886, 0.92)       # #F5EFE2 柔暖米白信纸
const CREAM_SOLID := Color(0.961, 0.937, 0.886, 0.97)
const CREAM_HOVER := Color(0.985, 0.965, 0.918, 0.96)
const CREAM_ALT := Color(0.922, 0.886, 0.816, 0.90)
const GOLD_ACCENT := Color(0.788, 0.604, 0.290, 1.0)     # #C99A4A 浅金
const GOLD_SOFT := Color(0.847, 0.706, 0.435, 0.42)
const SAGE_GREEN := Color(0.369, 0.478, 0.345, 1.0)      # #5E7A58 草木绿
const INK_PRIMARY := Color(0.184, 0.220, 0.165, 1.0)     # 深棕绿主文字
const INK_BROWN := Color(0.243, 0.204, 0.173, 1.0)       # #3E342C 深棕灰
const INK_MUTED := Color(0.490, 0.443, 0.388, 1.0)       # 次级说明/禁用文字
const INK_DISABLED := Color(0.545, 0.502, 0.447, 0.82)
const BORDER_FINE := Color(0.725, 0.655, 0.545, 0.88)    # 细暖褐信纸边线
const DANGER_RUST := Color(0.690, 0.310, 0.240, 1.0)

static var _cached_theme: Theme = null
static var _cached_title_font: Font = null
static var _cached_body_font: Font = null


static func get_title_font() -> Font:
	if _cached_title_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray([
			"LXGW WenKai",
			"KaiTi",
			"STKaiti",
			"FangSong",
			"SimSun",
			"Microsoft YaHei",
		])
		sf.font_weight = 500
		sf.antialiasing = TextServer.FONT_ANTIALIASING_LCD
		sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_cached_title_font = sf
	return _cached_title_font


static func get_body_font() -> Font:
	if _cached_body_font == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray([
			"LXGW WenKai",
			"STZhongsong",
			"Songti SC",
			"Microsoft YaHei",
			"KaiTi",
		])
		sf.font_weight = 400
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_cached_body_font = sf
	return _cached_body_font


static func make_paper_style(alpha: float = 0.92, radius: int = 6, border_w: int = 1, border_col: Color = BORDER_FINE) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(CREAM_BG.r, CREAM_BG.g, CREAM_BG.b, alpha)
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	sb.shadow_color = Color(0.18, 0.14, 0.10, 0.14)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 3)
	return sb


static func make_flat_button_style(bg: Color, border: Color, border_w: int = 1, radius: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	return sb


static func make_focus_style(radius: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(GOLD_ACCENT.r, GOLD_ACCENT.g, GOLD_ACCENT.b, 0.08)
	sb.border_color = GOLD_ACCENT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


static func build_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	var t := Theme.new()
	t.default_font = get_body_font()
	t.default_font_size = 20

	# Label
	t.set_color("font_color", "Label", INK_BROWN)

	# PanelContainer（信纸底）
	t.set_stylebox("panel", "PanelContainer", make_paper_style(0.92, 6, 1))

	# Button（轻量纸面按钮，禁用胶囊和厚边框）
	t.set_color("font_color", "Button", INK_PRIMARY)
	t.set_color("font_hover_color", "Button", Color(0.48, 0.34, 0.13, 1.0))
	t.set_color("font_pressed_color", "Button", INK_BROWN)
	t.set_color("font_focus_color", "Button", INK_PRIMARY)
	t.set_color("font_disabled_color", "Button", INK_DISABLED)
	t.set_stylebox("normal", "Button", make_flat_button_style(Color(0.955, 0.925, 0.865, 0.85), BORDER_FINE, 1, 4))
	t.set_stylebox("hover", "Button", make_flat_button_style(CREAM_HOVER, GOLD_ACCENT, 1, 4))
	t.set_stylebox("pressed", "Button", make_flat_button_style(CREAM_ALT, GOLD_ACCENT, 1, 4))
	t.set_stylebox("disabled", "Button", make_flat_button_style(Color(0.91, 0.88, 0.83, 0.55), Color(0.76, 0.72, 0.65, 0.55), 1, 4))
	t.set_stylebox("focus", "Button", make_focus_style(4))

	# OptionButton
	t.set_color("font_color", "OptionButton", INK_BROWN)
	t.set_color("font_hover_color", "OptionButton", INK_PRIMARY)
	t.set_color("font_disabled_color", "OptionButton", INK_DISABLED)
	t.set_stylebox("normal", "OptionButton", make_flat_button_style(Color(0.97, 0.95, 0.90, 0.95), BORDER_FINE, 1, 4))
	t.set_stylebox("hover", "OptionButton", make_flat_button_style(CREAM_HOVER, GOLD_ACCENT, 1, 4))
	t.set_stylebox("pressed", "OptionButton", make_flat_button_style(CREAM_ALT, GOLD_ACCENT, 1, 4))
	t.set_stylebox("focus", "OptionButton", make_focus_style(4))

	# PopupMenu
	t.set_color("font_color", "PopupMenu", INK_BROWN)
	t.set_color("font_hover_color", "PopupMenu", INK_PRIMARY)
	t.set_stylebox("panel", "PopupMenu", make_paper_style(0.98, 4, 1))
	t.set_stylebox("hover", "PopupMenu", make_flat_button_style(Color(0.92, 0.85, 0.70, 0.70), GOLD_ACCENT, 1, 3))

	# LineEdit
	t.set_color("font_color", "LineEdit", INK_BROWN)
	t.set_color("font_placeholder_color", "LineEdit", INK_MUTED)
	t.set_color("caret_color", "LineEdit", GOLD_ACCENT)
	t.set_stylebox("normal", "LineEdit", make_flat_button_style(Color(0.985, 0.972, 0.942, 0.98), BORDER_FINE, 1, 4))
	t.set_stylebox("focus", "LineEdit", make_flat_button_style(Color(0.995, 0.985, 0.960, 1.0), GOLD_ACCENT, 2, 4))

	# CheckButton / CheckBox
	t.set_color("font_color", "CheckBox", INK_BROWN)
	t.set_color("font_hover_color", "CheckBox", INK_PRIMARY)
	t.set_color("font_disabled_color", "CheckBox", INK_DISABLED)
	t.set_stylebox("focus", "CheckBox", make_focus_style(4))

	# HSlider
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color(0.81, 0.75, 0.65, 0.85)
	rail.set_corner_radius_all(3)
	rail.content_margin_top = 3
	rail.content_margin_bottom = 3
	var fill := StyleBoxFlat.new()
	fill.bg_color = GOLD_ACCENT
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", rail)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)

	# HSeparator
	var sep := StyleBoxLine.new()
	sep.color = Color(BORDER_FINE.r, BORDER_FINE.g, BORDER_FINE.b, 0.55)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)

	_cached_theme = t
	return t
