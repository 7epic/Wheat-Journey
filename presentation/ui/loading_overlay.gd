class_name LoadingOverlay
extends CanvasLayer
## 简洁牧歌风加载过渡画面（手绘风金穗徽记动画 + 暖象牙渐隐遮罩 + 轻盈加载光条）

var _root: Control
var _artwork: Control
var _title_lbl: Label
var _sub_lbl: Label
var _fade_tween: Tween
var _is_showing: bool = false


func _ready() -> void:
	layer = 92
	visible = false

	_root = Control.new()
	_root.name = "LoadingRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var art := LoadingArtwork.new()
	art.name = "LoadingArtwork"
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(art)
	_artwork = art

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(vbox)

	# 为中央动态麦穗徽记预留呼吸空间
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(260, 128)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(spacer)

	_title_lbl = Label.new()
	_title_lbl.text = "麦 穗 之 旅"
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	_title_lbl.add_theme_font_size_override("font_size", 34)
	_title_lbl.add_theme_color_override("font_color", Color(0.24, 0.16, 0.08, 0.96))
	vbox.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.text = "正在铺展沿途风物与麦田路…"
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_lbl.add_theme_font_size_override("font_size", 18)
	_sub_lbl.add_theme_color_override("font_color", Color(0.44, 0.34, 0.22, 0.92))
	vbox.add_child(_sub_lbl)


func show_loading(subtitle: String = "正在铺展沿途风物与麦田路…") -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_is_showing = true
	if _sub_lbl != null:
		_sub_lbl.text = subtitle
	_root.modulate = Color(1.0, 1.0, 1.0, 1.0)
	visible = true
	if _artwork != null:
		_artwork.set_process(true)
		_artwork.queue_redraw()


func hide_loading(fade_sec: float = 0.38) -> void:
	if not visible:
		_is_showing = false
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.set_trans(Tween.TRANS_SINE)
	_fade_tween.set_ease(Tween.EASE_OUT)
	_fade_tween.tween_property(_root, "modulate:a", 0.0, maxf(0.05, fade_sec))
	_fade_tween.finished.connect(func():
		visible = false
		_is_showing = false
		if _artwork != null:
			_artwork.set_process(false)
	)


func is_loading() -> bool:
	return _is_showing


class LoadingArtwork extends Control:
	## 暖象牙晨雾底幕 + 中央手绘麦穗摇曳动效 + 极简流光进度细条
	var _t: float = 0.0

	func _ready() -> void:
		set_process(false)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 10.0 or h < 10.0:
			return

		# 1. 暖象牙与晨光麦田柔和纵向渐变背景
		var top_col := Color(0.97, 0.94, 0.87, 1.0)
		var mid_col := Color(0.95, 0.90, 0.80, 1.0)
		var bot_col := Color(0.90, 0.83, 0.70, 1.0)
		var bands := 18
		for i in range(bands):
			var f0 := float(i) / float(bands)
			var f1 := float(i + 1) / float(bands)
			var col := top_col.lerp(mid_col, f0 * 2.0) if f0 < 0.5 else mid_col.lerp(bot_col, (f0 - 0.5) * 2.0)
			draw_rect(Rect2(0.0, h * f0, w, h * (f1 - f0) + 1.0), col, true)

		# 2. 远处柔和山丘剪影（极简层次）
		var hill_pts := PackedVector2Array()
		hill_pts.append(Vector2(0.0, h))
		var h_steps := 36
		for i in range(h_steps + 1):
			var x := w * (float(i) / float(h_steps))
			var y := h * 0.80 - sin(float(i) * 0.22 + 0.6) * 26.0 - cos(float(i) * 0.11) * 18.0
			hill_pts.append(Vector2(x, y))
		hill_pts.append(Vector2(w, h))
		draw_colored_polygon(hill_pts, Color(0.84, 0.76, 0.62, 0.42))

		# 3. 中央暖金圆环与摇曳麦穗徽记
		var c := Vector2(w * 0.5, h * 0.5 - 52.0)
		var ring_r := 44.0
		draw_circle(c, ring_r, Color(0.99, 0.97, 0.92, 0.72))
		draw_arc(c, ring_r, 0.0, TAU, 56, Color(0.72, 0.52, 0.22, 0.42), 1.5, true)
		var spin_a := _t * 2.1
		draw_arc(c, ring_r, spin_a, spin_a + 1.35, 28, Color(0.84, 0.58, 0.18, 0.92), 2.4, true)

		# 手绘极简麦穗（随风轻晃）
		var sway := sin(_t * 2.4) * 0.09
		var stem_col := Color(0.56, 0.39, 0.16, 0.95)
		var grain_col := Color(0.84, 0.60, 0.20, 0.96)
		var base := c + Vector2(0.0, 24.0)
		var tip := c + Vector2(sin(sway) * 46.0, -24.0)
		draw_line(base, tip, stem_col, 2.2, true)

		for k in range(5):
			var frac := 0.28 + float(k) * 0.15
			var p := base.lerp(tip, frac)
			var g_len := 11.0 - float(k) * 0.8
			for side: float in [-1.0, 1.0]:
				var ang: float = -PI * 0.5 + sway + side * 0.62
				var dir := Vector2(cos(ang), sin(ang))
				var perp := Vector2(-dir.y, dir.x)
				var g_tip := p + dir * g_len
				var mid := p + dir * (g_len * 0.52)
				var poly := PackedVector2Array([
					p,
					mid + perp * 2.8,
					g_tip,
					mid - perp * 2.8,
				])
				draw_colored_polygon(poly, grain_col)

		# 4. 下方极简流光细进度条
		var bar_w := minf(260.0, w * 0.30)
		var bar_y := h * 0.5 + 88.0
		var bar_x := w * 0.5 - bar_w * 0.5
		draw_rect(Rect2(bar_x, bar_y, bar_w, 3.0), Color(0.58, 0.46, 0.30, 0.22), true)
		var seg_w := bar_w * 0.36
		var phase := fmod(_t * 0.85, 1.0)
		var sx := bar_x + (bar_w - seg_w) * (0.5 - 0.5 * cos(phase * TAU))
		draw_rect(Rect2(sx, bar_y, seg_w, 3.0), Color(0.82, 0.56, 0.18, 0.90), true)
