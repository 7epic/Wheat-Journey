class_name HudTopBar
extends Control
## 分离式半透明 HUD 卡片层：左上固定属性小卡 + 右上「休息」图标按钮 + 底部居中实时生存条

signal pause_toggled()
signal speed_toggled()
signal save_clicked()
signal load_clicked()
signal restart_clicked()
signal camera_recenter_requested()
signal settings_clicked()

var fixed_card: PanelContainer
var settings_card: Control
var survival_card: PanelContainer

var lbl_age_season: Label
var lbl_gold: Label
var lbl_stats: Label
var _stat_labels: Dictionary = {}
var lbl_save_hint: Label
var btn_settings: Button
var btn_pause: Button
var btn_speed: Button
var btn_recenter_cam: Button

var _is_user_paused: bool = false
var bars: Dictionary = {}
var bar_labels: Dictionary = {}


func build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_build_fixed_card()
	_build_rest_icon_button()
	_build_survival_card()


func _build_fixed_card() -> void:
	fixed_card = PastoralCardPanel.new()
	fixed_card.name = "FixedStatsCard"
	fixed_card.mouse_filter = Control.MOUSE_FILTER_STOP
	fixed_card.anchor_left = 0.0
	fixed_card.anchor_right = 0.0
	fixed_card.anchor_top = 0.0
	fixed_card.anchor_bottom = 0.0
	fixed_card.offset_left = 14
	fixed_card.offset_top = 10
	var st := StyleBoxEmpty.new()
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	fixed_card.add_theme_stylebox_override("panel", st)
	add_child(fixed_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	fixed_card.add_child(vbox)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 7)
	head.alignment = BoxContainer.ALIGNMENT_BEGIN
	vbox.add_child(head)

	lbl_age_season = UiThemeHelper.style_label(Label.new(), 13)
	lbl_age_season.visible = false
	head.add_child(lbl_age_season)

	var coin_icon := SurvivalGlyphIcon.new()
	coin_icon.setup("gold", Color(0.84, 0.58, 0.14), Color(0.98, 0.84, 0.42))
	coin_icon.custom_minimum_size = Vector2(20, 20)
	coin_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(coin_icon)

	lbl_gold = UiThemeHelper.style_label(Label.new(), 14, Color(0.56, 0.34, 0.06))
	lbl_gold.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(lbl_gold)

	# 保留兼容引用（隐藏，由下方 3x2 网格展示六项固定属性）
	lbl_stats = UiThemeHelper.style_label(Label.new(), 13, UiThemeHelper.INK_DARK)
	lbl_stats.visible = false
	head.add_child(lbl_stats)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = Color(0.66, 0.53, 0.36, 0.28)
	vbox.add_child(sep)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 3)
	vbox.add_child(grid)

	var stat_defs := [
		["knowledge", "学识"],
		["physique", "体质"],
		["commerce", "经商"],
		["will", "意志"],
		["charm", "魅力"],
		["morality", "道德"],
	]
	for sd in stat_defs:
		var sl := UiThemeHelper.style_label(Label.new(), 12, Color(0.24, 0.18, 0.12, 0.96))
		sl.text = "%s 0" % String(sd[1])
		grid.add_child(sl)
		_stat_labels[String(sd[0])] = sl


func _build_rest_icon_button() -> void:
	var btn := RestIconButton.new()
	btn.name = "HudRestIconBtn"
	btn.anchor_left = 1.0
	btn.anchor_right = 1.0
	btn.anchor_top = 0.0
	btn.anchor_bottom = 0.0
	btn.offset_left = -68
	btn.offset_right = -14
	btn.offset_top = 10
	btn.offset_bottom = 64
	btn.tooltip_text = "休息 / 菜单 (Esc)"
	btn.clicked.connect(func(): settings_clicked.emit())
	add_child(btn)
	settings_card = btn


func _build_survival_card() -> void:
	survival_card = PastoralCardPanel.new()
	survival_card.name = "BottomSurvivalCard"
	survival_card.mouse_filter = Control.MOUSE_FILTER_STOP
	survival_card.anchor_left = 0.5
	survival_card.anchor_right = 0.5
	survival_card.anchor_top = 1.0
	survival_card.anchor_bottom = 1.0
	survival_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	survival_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	survival_card.offset_bottom = -12
	var st := StyleBoxEmpty.new()
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	survival_card.add_theme_stylebox_override("panel", st)
	add_child(survival_card)

	var outer_row := HBoxContainer.new()
	outer_row.add_theme_constant_override("separation", 16)
	outer_row.alignment = BoxContainer.ALIGNMENT_CENTER
	survival_card.add_child(outer_row)

	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 7)
	outer_row.add_child(left_col)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(1, 46)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.color = Color(0.64, 0.50, 0.32, 0.30)
	outer_row.add_child(divider)

	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 7)
	outer_row.add_child(right_col)

	# [key, label, base_color, highlight_color, column_container]
	var defs := [
		["thirst", "饮水", Color(0.24, 0.54, 0.78), Color(0.46, 0.75, 0.92), left_col],
		["stamina", "体力", Color(0.28, 0.58, 0.34), Color(0.52, 0.79, 0.50), left_col],
		["hunger", "饱腹", Color(0.80, 0.49, 0.18), Color(0.95, 0.72, 0.36), right_col],
		["spirit", "精神", Color(0.49, 0.39, 0.70), Color(0.71, 0.61, 0.89), right_col],
	]
	for d in defs:
		var key := String(d[0])
		var title := String(d[1])
		var c_base: Color = d[2]
		var c_hi: Color = d[3]
		var col_box: VBoxContainer = d[4]

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		col_box.add_child(row)

		var icon := SurvivalGlyphIcon.new()
		icon.setup(key, c_base, c_hi)
		icon.custom_minimum_size = Vector2(22, 22)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)

		var lbl := UiThemeHelper.style_label(Label.new(), 12, Color(0.23, 0.16, 0.10, 0.96))
		lbl.text = title
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.custom_minimum_size = Vector2(36, 0)
		row.add_child(lbl)

		var pb := PastoralStatusBar.new()
		pb.setup_colors(c_base, c_hi)
		pb.min_value = 0.0
		pb.max_value = 100.0
		pb.value = 100.0
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(108, 12)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pb)

		var val_lbl := UiThemeHelper.style_label(Label.new(), 11, Color(0.40, 0.31, 0.22, 0.94))
		val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.custom_minimum_size = Vector2(62, 0)
		row.add_child(val_lbl)

		bars[key] = pb
		bar_labels[key] = val_lbl


func get_blocking_panels() -> Array[Control]:
	var res: Array[Control] = []
	for p in [fixed_card, settings_card, survival_card]:
		if p != null and p.visible:
			res.append(p)
	return res


func show_save_hint(_text: String) -> void:
	pass


func refresh(session: JourneySession) -> void:
	if session == null or lbl_gold == null:
		return
	lbl_age_season.visible = false
	lbl_gold.text = "金币 %d" % session.gold

	var st := session.player_stats
	var k_val := int(st.get("knowledge", 0))
	var p_val := int(st.get("physique", 0))
	var c_val := int(st.get("commerce", 0))
	var w_val := int(st.get("will", 0))
	var ch_val := int(st.get("charm", 0))
	var m_val := int(st.get("morality", 0))

	lbl_stats.text = "学识 %d   体质 %d   经商 %d   意志 %d   魅力 %d   道德 %d" % [
		k_val, p_val, c_val, w_val, ch_val, m_val
	]
	if _stat_labels.has("knowledge"):
		(_stat_labels["knowledge"] as Label).text = "学识 %d" % k_val
		(_stat_labels["physique"] as Label).text = "体质 %d" % p_val
		(_stat_labels["commerce"] as Label).text = "经商 %d" % c_val
		(_stat_labels["will"] as Label).text = "意志 %d" % w_val
		(_stat_labels["charm"] as Label).text = "魅力 %d" % ch_val
		(_stat_labels["morality"] as Label).text = "道德 %d" % m_val

	var maxv := SurvivalSystem.get_max_values(session.player_stats, session.equipment)
	var limit := SurvivalSystem.get_death_limit_years(session.player_stats)
	var danger := SurvivalSystem.evaluate_danger_state(session.survival, session.zero_years, session.player_stats, session.equipment)
	var low_keys: Array = danger.get("low_keys", [])
	for k in SurvivalSystem.STATUS_KEYS:
		var pb: ProgressBar = bars[k]
		var vl: Label = bar_labels[k]
		var cur := float(session.survival.get(k, 0.0))
		var mx := float(maxv.get(k, 100.0))
		pb.max_value = mx
		pb.value = cur
		var zy := int(session.zero_years.get(k, 0))
		var is_danger := zy > 0 or low_keys.has(k)
		if pb is PastoralStatusBar:
			(pb as PastoralStatusBar).set_danger(is_danger)
		if zy > 0:
			vl.text = "%.0f/%.0f [归零%d/%d]" % [cur, mx, zy, limit]
			vl.add_theme_color_override("font_color", Color(0.78, 0.18, 0.15))
		elif low_keys.has(k):
			var ratio := cur / maxf(mx, 1.0)
			var tag := "[危]" if ratio <= SurvivalSystem.CRITICAL_RATIO else "[低]"
			vl.text = "%.0f/%.0f %s" % [cur, mx, tag]
			vl.add_theme_color_override("font_color", Color(0.80, 0.20, 0.16))
		else:
			vl.text = "%.0f/%.0f" % [cur, mx]
			vl.add_theme_color_override("font_color", Color(0.40, 0.31, 0.22, 0.94))


class RestIconButton extends Control:
	## 右上角手绘风「休息」圆形徽章图标（弯月与星芒），按下触发与 ESC 等效的菜单/收起操作
	signal clicked()

	var _hovered: bool = false
	var _pressed: bool = false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func():
			_hovered = true
			queue_redraw()
		)
		mouse_exited.connect(func():
			_hovered = false
			_pressed = false
			queue_redraw()
		)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_pressed = true
					queue_redraw()
					accept_event()
				else:
					var was_pressed := _pressed
					_pressed = false
					queue_redraw()
					if was_pressed and Rect2(Vector2.ZERO, size).has_point(mb.position):
						clicked.emit()
					accept_event()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 3.0
		var press_y := 1.2 if _pressed else 0.0
		var center := c + Vector2(0.0, press_y)

		# 柔和底投影
		draw_circle(center + Vector2(0.0, 2.2), r, Color(0.14, 0.09, 0.04, 0.24))

		# 半透明羊皮纸玻璃圆底
		var bg := Color(0.97, 0.92, 0.80, 0.82) if _hovered else Color(0.95, 0.90, 0.78, 0.68)
		if _pressed:
			bg = Color(0.91, 0.83, 0.66, 0.86)
		draw_circle(center, r, bg)

		# 顶部高光弧与古铜描边
		draw_arc(center, r - 1.5, PI * 1.12, PI * 1.88, 28, Color(1.0, 0.98, 0.92, 0.55), 1.6, true)
		var rim := Color(0.72, 0.50, 0.16, 0.92) if _hovered else Color(0.56, 0.42, 0.26, 0.72)
		draw_arc(center, r, 0.0, TAU, 48, rim, 1.8, true)
		draw_arc(center, r - 4.2, 0.0, TAU, 40, Color(0.68, 0.52, 0.30, 0.28), 1.0, true)

		# 居中绘制「弯月 + 双星」休息图标（由两圆精确交点构成严格简单多边形，避免三角剖分自交）
		var icon_col := Color(0.32, 0.21, 0.10, 0.96) if not _hovered else Color(0.54, 0.32, 0.06, 1.0)
		var moon_center := center + Vector2(-1.5, 0.5)
		var outer_r := r * 0.48
		var inner_r := outer_r * 0.82
		var cut_offset := Vector2(outer_r * 0.46, -outer_r * 0.24)
		var moon_pts := _build_crescent_polygon(moon_center, outer_r, cut_offset, inner_r, 24)
		if moon_pts.size() >= 3:
			draw_colored_polygon(moon_pts, icon_col)

		# 右上两颗小星芒（点缀静谧小憩氛围）
		_draw_star(center + Vector2(r * 0.30, -r * 0.28), r * 0.18, icon_col)
		_draw_star(center + Vector2(r * 0.46, -r * 0.04), r * 0.11, Color(icon_col.r, icon_col.g, icon_col.b, 0.75))

	static func _build_crescent_polygon(outer_c: Vector2, outer_r: float, cut_offset: Vector2, inner_r: float, steps: int = 24) -> PackedVector2Array:
		var pts := PackedVector2Array()
		var d := cut_offset.length()
		if outer_r <= 0.01 or inner_r <= 0.01 or d <= absf(outer_r - inner_r) + 0.001 or d >= outer_r + inner_r - 0.001:
			return pts
		var a := (outer_r * outer_r - inner_r * inner_r + d * d) / (2.0 * d)
		var h_sq := maxf(0.0, outer_r * outer_r - a * a)
		if h_sq <= 0.0001:
			return pts
		var h := sqrt(h_sq)
		var theta0 := atan2(cut_offset.y, cut_offset.x)
		var phi1 := atan2(h, a)
		var phi2 := atan2(h, a - d)
		var outer_start := theta0 + phi1
		var outer_end := theta0 + TAU - phi1
		var inner_start := theta0 + TAU - phi2
		var inner_end := theta0 + phi2
		var inner_c := outer_c + cut_offset
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var ang := lerpf(outer_start, outer_end, t)
			pts.append(outer_c + Vector2(cos(ang), sin(ang)) * outer_r)
		for i in range(1, steps):
			var t := float(i) / float(steps)
			var ang := lerpf(inner_start, inner_end, t)
			pts.append(inner_c + Vector2(cos(ang), sin(ang)) * inner_r)
		return pts

	func _draw_star(pos: Vector2, rad: float, col: Color) -> void:
		var inner := rad * 0.30
		var pts := PackedVector2Array([
			pos + Vector2(0.0, -rad),
			pos + Vector2(inner, -inner),
			pos + Vector2(rad, 0.0),
			pos + Vector2(inner, inner),
			pos + Vector2(0.0, rad),
			pos + Vector2(-inner, inner),
			pos + Vector2(-rad, 0.0),
			pos + Vector2(-inner, -inner),
		])
		draw_colored_polygon(pts, col)


class PastoralCardPanel extends PanelContainer:
	## 绘本羊皮纸双线描边半透明玻璃卡底：柔和投影 + 暖象牙磨砂底 + 古铜内框线 + 四角菱形细点
	var _outer_sb: StyleBoxFlat
	var _inner_sb: StyleBoxFlat

	func _init() -> void:
		_outer_sb = StyleBoxFlat.new()
		_outer_sb.bg_color = Color(0.988, 0.966, 0.916, 0.84)
		_outer_sb.border_color = Color(0.58, 0.44, 0.27, 0.68)
		_outer_sb.border_width_left = 1
		_outer_sb.border_width_right = 1
		_outer_sb.border_width_top = 1
		_outer_sb.border_width_bottom = 2
		_outer_sb.set_corner_radius_all(16)
		_outer_sb.shadow_color = Color(0.14, 0.09, 0.04, 0.18)
		_outer_sb.shadow_size = 12
		_outer_sb.shadow_offset = Vector2(0, 4)

		_inner_sb = StyleBoxFlat.new()
		_inner_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		_inner_sb.border_color = Color(0.76, 0.63, 0.42, 0.36)
		_inner_sb.set_border_width_all(1)
		_inner_sb.set_corner_radius_all(12)

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		if rect.size.x < 12.0 or rect.size.y < 12.0:
			return
		draw_style_box(_outer_sb, rect)
		draw_style_box(_inner_sb, rect.grow(-4.0))
		# 顶部暖日光玻璃高光线
		draw_line(
			Vector2(16.0, 2.0),
			Vector2(size.x - 16.0, 2.0),
			Color(1.0, 0.99, 0.95, 0.72),
			1.5,
			true
		)
		# 四角精致古铜菱形装饰点
		var pip_col := Color(0.68, 0.53, 0.31, 0.58)
		var inset := 8.5
		for pt in [
			Vector2(inset, inset),
			Vector2(size.x - inset, inset),
			Vector2(inset, size.y - inset),
			Vector2(size.x - inset, size.y - inset),
		]:
			var r := 2.0
			draw_colored_polygon(PackedVector2Array([
				pt + Vector2(0.0, -r),
				pt + Vector2(r, 0.0),
				pt + Vector2(0.0, r),
				pt + Vector2(-r, 0.0),
			]), pip_col)


class SurvivalGlyphIcon extends Control:
	## 手绘绘本风状态小徽章：水滴（饮水）/ 麦穗（饱腹）/ 嫩叶（体力）/ 星芒（精神）/ 金币
	var _kind: String = "thirst"
	var _base_col: Color = Color(0.24, 0.54, 0.78)
	var _hi_col: Color = Color(0.46, 0.75, 0.92)

	func setup(kind: String, base_col: Color, hi_col: Color) -> void:
		_kind = kind
		_base_col = base_col
		_hi_col = hi_col
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 1.0
		if r < 4.0:
			return
		# 暖奶油圆形徽章底与淡彩环框
		draw_circle(c, r, Color(0.995, 0.982, 0.945, 0.92))
		draw_arc(c, r, 0.0, TAU, 28, Color(_base_col.r, _base_col.g, _base_col.b, 0.42), 1.3, true)

		match _kind:
			"thirst":
				# 清透水滴 + 弧形高光
				var drop := PackedVector2Array([
					c + Vector2(0.0, -r * 0.62),
					c + Vector2(r * 0.36, -r * 0.06),
					c + Vector2(r * 0.44, r * 0.24),
					c + Vector2(r * 0.26, r * 0.50),
					c + Vector2(0.0, r * 0.56),
					c + Vector2(-r * 0.26, r * 0.50),
					c + Vector2(-r * 0.44, r * 0.24),
					c + Vector2(-r * 0.36, -r * 0.06),
				])
				draw_colored_polygon(drop, _base_col)
				draw_circle(c + Vector2(-r * 0.13, r * 0.14), r * 0.14, Color(1.0, 1.0, 1.0, 0.58))
			"hunger":
				# 麦穗（斜向茎干 + 三对饱满麦粒）
				var stem_a := c + Vector2(-r * 0.38, r * 0.48)
				var stem_b := c + Vector2(r * 0.38, -r * 0.46)
				draw_line(stem_a, stem_b, _base_col, 1.5, true)
				for i in range(3):
					var t := 0.28 + float(i) * 0.24
					var p := stem_a.lerp(stem_b, t)
					draw_circle(p + Vector2(-r * 0.18, -r * 0.10), r * 0.17, _hi_col)
					draw_circle(p + Vector2(r * 0.16, r * 0.12), r * 0.17, _base_col)
				draw_circle(stem_b, r * 0.15, _hi_col)
			"stamina":
				# 嫩绿新叶 + 叶脉
				var leaf := PackedVector2Array([
					c + Vector2(r * 0.46, -r * 0.48),
					c + Vector2(r * 0.40, r * 0.10),
					c + Vector2(r * 0.06, r * 0.44),
					c + Vector2(-r * 0.44, r * 0.44),
					c + Vector2(-r * 0.40, -r * 0.08),
					c + Vector2(-r * 0.04, -r * 0.44),
				])
				draw_colored_polygon(leaf, _base_col)
				draw_line(c + Vector2(-r * 0.40, r * 0.40), c + Vector2(r * 0.32, -r * 0.34), Color(0.96, 0.99, 0.92, 0.72), 1.3, true)
			"spirit":
				# 四角柔光星芒 + 右上小星点
				var sr := r * 0.56
				var si := sr * 0.28
				var star := PackedVector2Array([
					c + Vector2(0.0, -sr),
					c + Vector2(si, -si),
					c + Vector2(sr, 0.0),
					c + Vector2(si, si),
					c + Vector2(0.0, sr),
					c + Vector2(-si, si),
					c + Vector2(-sr, 0.0),
					c + Vector2(-si, -si),
				])
				draw_colored_polygon(star, _base_col)
				draw_circle(c, sr * 0.22, _hi_col)
				draw_circle(c + Vector2(r * 0.38, -r * 0.36), r * 0.11, _hi_col)
			"gold":
				# 暖金浮雕钱币
				draw_circle(c, r * 0.62, _base_col)
				draw_circle(c + Vector2(-r * 0.06, -r * 0.06), r * 0.48, _hi_col)
				var dr := r * 0.24
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(0.0, -dr),
					c + Vector2(dr, 0.0),
					c + Vector2(0.0, dr),
					c + Vector2(-dr, 0.0),
				]), Color(0.68, 0.42, 0.06, 0.85))


class PastoralStatusBar extends ProgressBar:
	## 绘本琉璃胶囊进度条：柔和插值、双层水彩光泽、刻度细线、末端微光与低值呼吸告警
	var _base_col: Color = Color(0.24, 0.54, 0.78)
	var _hi_col: Color = Color(0.46, 0.75, 0.92)
	var _display_ratio: float = 1.0
	var _has_init_ratio: bool = false
	var _danger: bool = false
	var _pulse_t: float = 0.0

	var _track_sb: StyleBoxFlat
	var _fill_sb: StyleBoxFlat
	var _sheen_sb: StyleBoxFlat

	func _init() -> void:
		_track_sb = StyleBoxFlat.new()
		_track_sb.bg_color = Color(0.32, 0.24, 0.16, 0.16)
		_track_sb.border_color = Color(0.56, 0.44, 0.28, 0.38)
		_track_sb.set_border_width_all(1)
		_track_sb.set_corner_radius_all(6)

		_fill_sb = StyleBoxFlat.new()
		_fill_sb.set_corner_radius_all(5)

		_sheen_sb = StyleBoxFlat.new()
		_sheen_sb.set_corner_radius_all(3)

	func _ready() -> void:
		add_theme_stylebox_override("background", StyleBoxEmpty.new())
		add_theme_stylebox_override("fill", StyleBoxEmpty.new())
		value_changed.connect(func(_v: float):
			var target := _target_ratio()
			if not _has_init_ratio:
				_display_ratio = target
				_has_init_ratio = true
			queue_redraw()
		)

	func setup_colors(base_col: Color, hi_col: Color) -> void:
		_base_col = base_col
		_hi_col = hi_col
		queue_redraw()

	func set_danger(is_danger: bool) -> void:
		if _danger != is_danger:
			_danger = is_danger
			queue_redraw()

	func _target_ratio() -> float:
		var span := maxf(max_value - min_value, 0.001)
		return clampf((value - min_value) / span, 0.0, 1.0)

	func _process(delta: float) -> void:
		var target := _target_ratio()
		var dirty := false
		if not _has_init_ratio:
			_display_ratio = target
			_has_init_ratio = true
			dirty = true
		elif absf(_display_ratio - target) > 0.0015:
			_display_ratio = lerpf(_display_ratio, target, clampf(delta * 10.0, 0.0, 1.0))
			dirty = true
		if _danger:
			_pulse_t += delta * 4.4
			dirty = true
		if dirty:
			queue_redraw()

	func _draw() -> void:
		if size.x < 6.0 or size.y < 4.0:
			return
		var h := size.y
		var rad := int(round(h * 0.5))
		_track_sb.set_corner_radius_all(rad)
		draw_style_box(_track_sb, Rect2(Vector2.ZERO, size))

		# 槽内上方细微内阴影
		draw_line(
			Vector2(rad, 1.5),
			Vector2(size.x - rad, 1.5),
			Color(0.24, 0.17, 0.10, 0.14),
			1.0,
			true
		)

		var ratio := clampf(_display_ratio, 0.0, 1.0)
		var inner_pad := 1.5
		var inner_w := maxf(0.0, size.x - inner_pad * 2.0)
		var inner_h := maxf(2.0, h - inner_pad * 2.0)
		var fill_w := inner_w * ratio
		if fill_w >= 2.0:
			var c_base := _base_col
			var c_hi := _hi_col
			if _danger:
				var pulse := 0.5 + 0.5 * sin(_pulse_t)
				c_base = Color(0.78, 0.22, 0.18).lerp(Color(0.92, 0.34, 0.26), pulse * 0.65)
				c_hi = Color(0.94, 0.44, 0.36).lerp(Color(1.0, 0.66, 0.54), pulse * 0.65)
			var fill_rad := int(minf(inner_h * 0.5, fill_w * 0.5))
			_fill_sb.bg_color = c_base
			_fill_sb.set_corner_radius_all(fill_rad)
			draw_style_box(_fill_sb, Rect2(inner_pad, inner_pad, fill_w, inner_h))

			# 上半层柔和受光水彩高光带
			if fill_w >= 6.0:
				var sheen_h := maxf(2.0, inner_h * 0.44)
				_sheen_sb.bg_color = Color(c_hi.r, c_hi.g, c_hi.b, 0.62)
				_sheen_sb.set_corner_radius_all(int(minf(sheen_h * 0.5, (fill_w - 2.0) * 0.5)))
				draw_style_box(_sheen_sb, Rect2(inner_pad + 1.0, inner_pad + 0.8, fill_w - 2.0, sheen_h))

			# 进度末端微光点缀
			if fill_w >= 8.0 and ratio < 0.99:
				var tip_x := inner_pad + fill_w - minf(3.0, inner_h * 0.35)
				draw_circle(Vector2(tip_x, h * 0.5), inner_h * 0.24, Color(1.0, 0.98, 0.92, 0.52))

		# 25% / 50% / 75% 极细刻度线，方便一眼估读余量
		for q: float in [0.25, 0.50, 0.75]:
			var tx: float = inner_pad + inner_w * q
			draw_line(
				Vector2(tx, inner_pad + 1.0),
				Vector2(tx, h - inner_pad - 1.0),
				Color(1.0, 0.97, 0.90, 0.24),
				1.0,
				false
			)
