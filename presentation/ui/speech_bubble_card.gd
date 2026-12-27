class_name SpeechBubbleCard
extends Control
## 简洁现代牧歌风对话框气泡（毛玻璃暖象牙底、细微双层柔影、左侧色标名牌与一体平滑尖尾）

enum TailSide {
	LEFT = 0,
	RIGHT = 1,
	BOTTOM = 2,
	NONE = 3,
}

signal bubble_clicked()

const TAIL_LEN: float = 11.0
const TAIL_HALF_W: float = 6.5
const CORNER_R: float = 15.0
const PAD_X: float = 18.0
const PAD_Y: float = 13.0

var speaker_theme: String = "npc" # "npc" | "player" | "encounter"
var tail_side: TailSide = TailSide.LEFT
var tail_anchor_ratio: float = 0.50 # 0.22..0.78 沿对应边指向说话人嘴/头方向
var click_passthrough_bg: bool = false

var speaker_badge: Label
var _header_row: HBoxContainer
var _accent_bar: ColorRect
var _header_divider: ColorRect
var content_box: VBoxContainer
var _inner_margin: MarginContainer
var _inner_vbox: VBoxContainer
var _updating_size: bool = false

var _pop_progress: float = 1.0
var _pop_active: bool = false
var _last_usec: int = 0
var _dimmed: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_inner()


func _build_inner() -> void:
	if _inner_margin != null:
		return
	_inner_margin = MarginContainer.new()
	_inner_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_inner_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_inner_margin)

	_inner_vbox = VBoxContainer.new()
	_inner_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_inner_vbox.add_theme_constant_override("separation", 7)
	_inner_vbox.sort_children.connect(_on_content_sorted)
	_inner_margin.add_child(_inner_vbox)
	var vbox := _inner_vbox

	# 极简名牌行：3px 竖向主题色标 + 标题字体说话人名
	_header_row = HBoxContainer.new()
	_header_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_header_row.add_theme_constant_override("separation", 8)
	_header_row.visible = false
	vbox.add_child(_header_row)

	_accent_bar = ColorRect.new()
	_accent_bar.custom_minimum_size = Vector2(3, 18)
	_accent_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_row.add_child(_accent_bar)

	speaker_badge = Label.new()
	speaker_badge.name = "SpeakerBadge"
	speaker_badge.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	speaker_badge.add_theme_font_size_override("font_size", 18)
	speaker_badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speaker_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speaker_badge.visible = false
	_header_row.add_child(speaker_badge)

	# 极细淡雅分隔线
	_header_divider = ColorRect.new()
	_header_divider.custom_minimum_size = Vector2(0, 1)
	_header_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_divider.visible = false
	vbox.add_child(_header_divider)

	content_box = VBoxContainer.new()
	content_box.name = "ContentBox"
	content_box.mouse_filter = Control.MOUSE_FILTER_PASS
	content_box.add_theme_constant_override("separation", 7)
	vbox.add_child(content_box)

	_apply_theme_colors()
	_sync_margins()


func setup_theme(p_theme: String, speaker_name: String = "") -> void:
	_build_inner()
	speaker_theme = p_theme
	var has_name := speaker_name != ""
	speaker_badge.text = speaker_name
	speaker_badge.visible = has_name
	if _header_row != null:
		_header_row.visible = has_name
	if _header_divider != null:
		_header_divider.visible = has_name
	_apply_theme_colors()
	queue_redraw()


func set_tail(side: TailSide, ratio: float = 0.50) -> void:
	_build_inner()
	var side_changed := (tail_side != side)
	var ratio_changed := (absf(tail_anchor_ratio - ratio) > 0.01)
	tail_side = side
	tail_anchor_ratio = clampf(ratio, 0.22, 0.78)
	if side_changed:
		_sync_margins()
		fit_to_width(_target_width)
	elif ratio_changed:
		pivot_offset = _compute_pivot()
		queue_redraw()


func set_dimmed(dim: bool) -> void:
	if _dimmed == dim:
		return
	_dimmed = dim
	modulate = Color(0.96, 0.95, 0.93, 0.80) if dim else Color.WHITE
	queue_redraw()


func clear_content() -> void:
	_build_inner()
	for c in content_box.get_children().duplicate():
		content_box.remove_child(c)
		c.queue_free()


func play_pop_in() -> void:
	_pop_progress = 0.0
	_pop_active = true
	_last_usec = Time.get_ticks_usec()
	_update_pop_visual()


var _target_width: float = 340.0
var _sync_retries: int = 0


func fit_to_width(target_w: float) -> Vector2:
	_build_inner()
	_sync_margins()
	_target_width = target_w
	_sync_retries = 0
	var extra_x := TAIL_LEN if (tail_side == TailSide.LEFT or tail_side == TailSide.RIGHT) else 0.0
	var inner_w := maxf(120.0, target_w - PAD_X * 2.0)
	var max_child_w := inner_w
	for c in content_box.get_children():
		if c is Button:
			var btn := c as Button
			if btn.autowrap_mode != TextServer.AUTOWRAP_OFF:
				btn.custom_minimum_size.x = maxf(btn.custom_minimum_size.x, inner_w)
			max_child_w = maxf(max_child_w, btn.custom_minimum_size.x)
		elif c is Control:
			var ctrl := c as Control
			if not (ctrl is Label):
				max_child_w = maxf(max_child_w, ctrl.get_combined_minimum_size().x)

	var actual_inner_w := maxf(inner_w, max_child_w)
	if speaker_badge != null and speaker_badge.visible:
		speaker_badge.custom_minimum_size = Vector2(maxf(80.0, actual_inner_w - 14.0), 0.0)
		speaker_badge.size.x = maxf(80.0, actual_inner_w - 14.0)
	for c in content_box.get_children():
		if c is Label and (c as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
			var lbl := c as Label
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.custom_minimum_size = Vector2(actual_inner_w, 0.0)
			lbl.size.x = actual_inner_w
		elif c is Button:
			var btn := c as Button
			if btn.autowrap_mode != TextServer.AUTOWRAP_OFF:
				btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn.custom_minimum_size.x = actual_inner_w
				btn.size.x = actual_inner_w

	var w := actual_inner_w + PAD_X * 2.0 + extra_x
	_target_width = w - extra_x
	var est_h := _compute_content_height(actual_inner_w)
	custom_minimum_size = Vector2(w, est_h)
	size = Vector2(w, est_h)
	_inner_margin.size = Vector2(w, est_h)
	pivot_offset = _compute_pivot()
	queue_redraw()
	call_deferred("_sync_fitted_height")
	return size


static func _measure_wrapped_text_height(text: String, font: Font, font_size: int, max_width: float, line_spacing: float = 3.0) -> float:
	if font == null or text == "":
		return float(maxi(20, font_size + 4))
	var para := TextParagraph.new()
	para.width = maxf(40.0, max_width)
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_GRAPHEME_BOUND | TextServer.BREAK_TRIM_EDGE_SPACES
	para.add_string(text, font, font_size)
	var line_cnt := maxi(1, para.get_line_count())
	var h := para.get_size().y
	if line_cnt > 1:
		h += float(line_cnt - 1) * maxf(0.0, line_spacing)
	return ceilf(h)


func _compute_content_height(inner_w: float) -> float:
	var h := PAD_Y * 2.0 + (TAIL_LEN if tail_side == TailSide.BOTTOM else 0.0)
	if speaker_badge != null and speaker_badge.visible:
		var sf := speaker_badge.get_theme_font("font")
		var sfsz := speaker_badge.get_theme_font_size("font_size")
		var sb_w := maxf(80.0, inner_w - 14.0)
		var sh := _measure_wrapped_text_height(speaker_badge.text, sf, sfsz, sb_w, float(speaker_badge.get_theme_constant("line_spacing")))
		h += maxf(24.0, sh) + 15.0
	var visible_children: Array[Control] = []
	for c in content_box.get_children():
		if c is Control and (c as Control).visible:
			visible_children.append(c as Control)
	for i in range(visible_children.size()):
		var ctrl := visible_children[i]
		if ctrl is Label:
			var lbl := ctrl as Label
			if lbl.autowrap_mode != TextServer.AUTOWRAP_OFF:
				var f := lbl.get_theme_font("font")
				var fsz := lbl.get_theme_font_size("font_size")
				var lsp := float(lbl.get_theme_constant("line_spacing"))
				h += _measure_wrapped_text_height(lbl.text, f, fsz, inner_w, lsp)
			else:
				h += maxf(20.0, lbl.get_combined_minimum_size().y)
		elif ctrl is Button:
			var btn := ctrl as Button
			var bh := 36.0
			if btn.autowrap_mode != TextServer.AUTOWRAP_OFF:
				var bf := btn.get_theme_font("font")
				var bfsz := btn.get_theme_font_size("font_size")
				var sb := btn.get_theme_stylebox("normal")
				var pad_x := (sb.content_margin_left + sb.content_margin_right) if sb != null else 28.0
				var pad_y := (sb.content_margin_top + sb.content_margin_bottom) if sb != null else 12.0
				var b_text_h := _measure_wrapped_text_height(btn.text, bf, bfsz, maxf(60.0, inner_w - pad_x), 2.0)
				bh = maxf(bh, b_text_h + pad_y + 4.0)
			else:
				bh = maxf(bh, btn.get_combined_minimum_size().y)
			h += bh
		else:
			h += maxf(24.0, ctrl.get_combined_minimum_size().y)
		if i < visible_children.size() - 1:
			h += 7.0
	return maxf(66.0, ceilf(h) + 6.0)


func _on_content_sorted() -> void:
	if _updating_size or not is_inside_tree() or not visible:
		return
	call_deferred("_sync_fitted_height")


func _sync_fitted_height() -> void:
	if _updating_size or not is_inside_tree() or _inner_margin == null:
		return
	_updating_size = true
	var extra_x := TAIL_LEN if (tail_side == TailSide.LEFT or tail_side == TailSide.RIGHT) else 0.0
	var inner_w := maxf(120.0, _target_width - PAD_X * 2.0)
	var w := maxf(_target_width + extra_x, size.x)
	_inner_margin.size.x = w
	var est_h := _compute_content_height(inner_w)
	var actual_bottom := est_h
	var has_stale_label := false
	if visible and _inner_vbox != null:
		var mb := float(_inner_margin.get_theme_constant("margin_bottom"))
		var base_y := _inner_vbox.position.y + content_box.position.y
		for c in content_box.get_children():
			if c is Control and (c as Control).visible:
				var ctrl := c as Control
				if ctrl is Label and (ctrl as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
					var lbl := ctrl as Label
					var expected_h := _measure_wrapped_text_height(
						lbl.text,
						lbl.get_theme_font("font"),
						lbl.get_theme_font_size("font_size"),
						inner_w,
						float(lbl.get_theme_constant("line_spacing"))
					)
					# 过滤 Godot 首帧尚未按目标宽度换行时的单字宽虚高（如 44 字排成 44 行）
					if lbl.size.y > expected_h * 1.85 + 48.0:
						has_stale_label = true
						continue
				actual_bottom = maxf(actual_bottom, base_y + ctrl.position.y + ctrl.size.y + mb + 2.0)
	var final_h := ceilf(maxf(est_h, actual_bottom))
	custom_minimum_size = Vector2(w, final_h)
	size = Vector2(w, final_h)
	_inner_margin.size = Vector2(w, final_h)
	pivot_offset = _compute_pivot()
	queue_redraw()
	_updating_size = false
	if (not visible or has_stale_label) and _sync_retries < 4:
		_sync_retries += 1
		call_deferred("_sync_fitted_height")


func get_bubble_global_rect() -> Rect2:
	return get_global_rect()


func _apply_theme_colors() -> void:
	if speaker_badge == null:
		return
	var accent: Color
	var div_col: Color
	match speaker_theme:
		"player":
			accent = Color(0.24, 0.50, 0.36, 1.0)
			div_col = Color(0.32, 0.56, 0.42, 0.24)
		"encounter":
			accent = Color(0.70, 0.40, 0.16, 1.0)
			div_col = Color(0.66, 0.44, 0.22, 0.24)
		_:
			accent = Color(0.66, 0.44, 0.16, 1.0)
			div_col = Color(0.62, 0.46, 0.24, 0.24)
	speaker_badge.add_theme_color_override("font_color", accent)
	if _accent_bar != null:
		_accent_bar.color = accent
	if _header_divider != null:
		_header_divider.color = div_col


func _sync_margins() -> void:
	if _inner_margin == null:
		return
	var ml := int(PAD_X) + (int(TAIL_LEN) if tail_side == TailSide.LEFT else 0)
	var mr := int(PAD_X) + (int(TAIL_LEN) if tail_side == TailSide.RIGHT else 0)
	var mt := int(PAD_Y)
	var mb := int(PAD_Y) + (int(TAIL_LEN) if tail_side == TailSide.BOTTOM else 0)
	_inner_margin.add_theme_constant_override("margin_left", ml)
	_inner_margin.add_theme_constant_override("margin_right", mr)
	_inner_margin.add_theme_constant_override("margin_top", mt)
	_inner_margin.add_theme_constant_override("margin_bottom", mb)


func _compute_pivot() -> Vector2:
	match tail_side:
		TailSide.LEFT:
			return Vector2(0.0, size.y * tail_anchor_ratio)
		TailSide.RIGHT:
			return Vector2(size.x, size.y * tail_anchor_ratio)
		TailSide.BOTTOM:
			return Vector2(size.x * tail_anchor_ratio, size.y)
		_:
			return size * 0.5


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			bubble_clicked.emit()
			if not click_passthrough_bg:
				accept_event()


func _process(_delta: float) -> void:
	if not _pop_active:
		return
	var now_usec := Time.get_ticks_usec()
	var real_dt := 0.016 if _last_usec <= 0 else clampf(float(now_usec - _last_usec) / 1000000.0, 0.004, 0.08)
	_last_usec = now_usec
	_pop_progress = minf(1.0, _pop_progress + real_dt / 0.17)
	_update_pop_visual()
	if _pop_progress >= 1.0:
		_pop_active = false


func _update_pop_visual() -> void:
	pivot_offset = _compute_pivot()
	var t := _pop_progress
	var c1 := 1.45
	var c3 := c1 + 1.0
	var eased := 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)
	var sc := lerpf(0.84, 1.0, eased)
	scale = Vector2(sc, sc)
	var base_a := 0.80 if _dimmed else 1.0
	modulate.a = clampf(t * 2.6, 0.0, 1.0) * base_a


func _get_body_rect() -> Rect2:
	var x0 := TAIL_LEN if tail_side == TailSide.LEFT else 2.0
	var y0 := 2.0
	var x1 := size.x - (TAIL_LEN if tail_side == TailSide.RIGHT else 2.0)
	var y1 := size.y - (TAIL_LEN if tail_side == TailSide.BOTTOM else 2.0)
	return Rect2(Vector2(x0, y0), Vector2(maxf(24.0, x1 - x0), maxf(24.0, y1 - y0)))


func _build_speech_polygon(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var rad := minf(CORNER_R, minf(r.size.x * 0.45, r.size.y * 0.45))
	var arc_segs := 7

	_append_arc(pts, Vector2(r.position.x + rad, r.position.y + rad), rad, PI, PI * 1.5, arc_segs)
	_append_arc(pts, Vector2(r.end.x - rad, r.position.y + rad), rad, PI * 1.5, TAU, arc_segs)

	if tail_side == TailSide.RIGHT:
		var ty := clampf(r.position.y + r.size.y * tail_anchor_ratio, r.position.y + rad + TAIL_HALF_W, r.end.y - rad - TAIL_HALF_W)
		pts.append(Vector2(r.end.x, ty - TAIL_HALF_W))
		pts.append(Vector2(r.end.x + TAIL_LEN - 1.5, ty + 1.5))
		pts.append(Vector2(r.end.x, ty + TAIL_HALF_W))

	_append_arc(pts, Vector2(r.end.x - rad, r.end.y - rad), rad, 0.0, PI * 0.5, arc_segs)

	if tail_side == TailSide.BOTTOM:
		var tx := clampf(r.position.x + r.size.x * tail_anchor_ratio, r.position.x + rad + TAIL_HALF_W, r.end.x - rad - TAIL_HALF_W)
		pts.append(Vector2(tx + TAIL_HALF_W, r.end.y))
		pts.append(Vector2(tx - 1.5, r.end.y + TAIL_LEN - 1.5))
		pts.append(Vector2(tx - TAIL_HALF_W, r.end.y))

	_append_arc(pts, Vector2(r.position.x + rad, r.end.y - rad), rad, PI * 0.5, PI, arc_segs)

	if tail_side == TailSide.LEFT:
		var ty := clampf(r.position.y + r.size.y * tail_anchor_ratio, r.position.y + rad + TAIL_HALF_W, r.end.y - rad - TAIL_HALF_W)
		pts.append(Vector2(r.position.x, ty + TAIL_HALF_W))
		pts.append(Vector2(r.position.x - TAIL_LEN + 1.5, ty + 1.5))
		pts.append(Vector2(r.position.x, ty - TAIL_HALF_W))

	return pts


static func _append_arc(pts: PackedVector2Array, center: Vector2, rad: float, a0: float, a1: float, segs: int) -> void:
	for i in range(segs + 1):
		var a := lerpf(a0, a1, float(i) / float(segs))
		pts.append(center + Vector2(cos(a), sin(a)) * rad)


func _draw() -> void:
	if size.x < 16.0 or size.y < 16.0:
		return
	var body := _get_body_rect()
	var poly := _build_speech_polygon(body)
	if poly.size() < 3:
		return

	# 轻盈半透明毛玻璃配色：旅伴暖象牙金 / 玩家清透玉青 / 偶遇柔暖杏纸
	var fill_col: Color
	var border_col: Color
	var sheen_col: Color
	match speaker_theme:
		"player":
			fill_col = Color(0.95, 0.985, 0.965, 0.86)
			border_col = Color(0.36, 0.58, 0.45, 0.72)
			sheen_col = Color(1.0, 1.0, 1.0, 0.58)
		"encounter":
			fill_col = Color(0.99, 0.965, 0.915, 0.87)
			border_col = Color(0.72, 0.48, 0.24, 0.72)
			sheen_col = Color(1.0, 0.99, 0.94, 0.60)
		_:
			fill_col = Color(0.99, 0.97, 0.925, 0.88)
			border_col = Color(0.68, 0.50, 0.28, 0.72)
			sheen_col = Color(1.0, 0.99, 0.95, 0.62)

	# 1. 双层柔和环境投影（近实远虚，营造轻盈悬浮层次）
	var far_shadow := PackedVector2Array()
	var near_shadow := PackedVector2Array()
	for p in poly:
		far_shadow.append(p + Vector2(0.0, 5.5))
		near_shadow.append(p + Vector2(0.0, 2.0))
	draw_colored_polygon(far_shadow, Color(0.10, 0.07, 0.03, 0.09))
	draw_colored_polygon(near_shadow, Color(0.12, 0.08, 0.04, 0.14))

	# 2. 半透明象牙玻璃主体
	draw_colored_polygon(poly, fill_col)

	# 3. 顶部纤细晨光高光线
	var top_a := Vector2(body.position.x + CORNER_R, body.position.y + 1.8)
	var top_b := Vector2(body.end.x - CORNER_R, body.position.y + 1.8)
	if top_b.x > top_a.x:
		draw_line(top_a, top_b, sheen_col, 1.4, true)

	# 4. 极细无缝外描边（1.35px，干练不厚重）
	var loop := poly.duplicate()
	loop.append(poly[0])
	draw_polyline(loop, border_col, 1.35, true)
