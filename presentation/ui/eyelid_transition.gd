class_name EyelidTransition
extends CanvasLayer
## 2 秒第一人称闭眼（黑屏）→ 睁眼（从屏幕中央向外渐亮）休息过场动画

signal midpoint_reached()
signal blink_finished()

const CLOSE_DURATION: float = 0.72
const HOLD_DURATION: float = 0.56
const OPEN_DURATION: float = 0.72
const TOTAL_DURATION: float = CLOSE_DURATION + HOLD_DURATION + OPEN_DURATION # 2.0 秒

const REST_QUOTES: Array[String] = [
	"火光轻轻晃着，远处麦浪沙沙作响。",
	"歇一歇脚，前路还长，不必赶这一程。",
	"风里带着晒干的麦香，夜色慢慢沉了下来。",
	"合上眼的片刻，连鞋底的尘土都轻了些。",
	"柴火噼啪作响，把一路的寒气都烘暖了。",
	"星星一颗颗亮起来，明天又是一段新路。",
	"听着风吹过田埂，心跳也跟着缓了下来。",
	"把行囊枕在身旁，安心睡上一小会儿。",
	"炉火正暖，远处山影融进了晚风里。",
	"闭目养神，等天光微亮再继续往前走。",
	"远山渐渐暗下去，路边野草沾了些微露。",
	"走了这么远，也该让双脚和心事一起歇歇。",
	"晚风吹散了白天的疲惫，只剩淡淡草木香。",
	"火堆慢慢矮了些，炭火却还透着安稳的红光。",
	"闭上眼，好像还能听见白天走过的溪水声。",
	"云层慢慢移过头顶，这一夜很安静。",
	"不必急着看清终点，先好好睡一觉。",
	"麦田在夜里静静伏着，像一片柔软的绒毯。",
	"梦里没有岔路口，只有一阵暖暖的南风。",
	"等下一阵晨风吹来，再起身接着赶路吧。",
]

var _overlay: _EyelidDrawControl
var _center_label: Label
var _active: bool = false
var _elapsed: float = 0.0
var _midpoint_fired: bool = false
var _on_midpoint: Callable = Callable()
var _on_finished: Callable = Callable()
var _close_dur: float = CLOSE_DURATION
var _hold_dur: float = HOLD_DURATION
var _open_dur: float = OPEN_DURATION
var _clear_hold_dur: float = 0.0
var _last_rest_quote_idx: int = -1
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 45
	visible = false
	_rng.randomize()
	_overlay = _EyelidDrawControl.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)

	_center_label = Label.new()
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_center_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	_center_label.add_theme_constant_override("shadow_offset_y", 2)
	_center_label.modulate.a = 0.0
	add_child(_center_label)


func is_playing() -> bool:
	return _active


func _pick_rest_quote() -> String:
	if REST_QUOTES.is_empty():
		return ""
	var idx := _rng.randi_range(0, REST_QUOTES.size() - 1)
	if REST_QUOTES.size() > 1 and idx == _last_rest_quote_idx:
		idx = (idx + 1 + _rng.randi_range(0, REST_QUOTES.size() - 2)) % REST_QUOTES.size()
	_last_rest_quote_idx = idx
	return REST_QUOTES[idx]


func _configure_center_text(text: String, font_size: int, col: Color) -> void:
	if _center_label == null:
		return
	_center_label.text = text
	_center_label.add_theme_font_size_override("font_size", font_size)
	_center_label.add_theme_color_override("font_color", col)
	_center_label.modulate.a = 0.0


func play_rest_blink(on_midpoint: Callable = Callable(), on_finished: Callable = Callable()) -> void:
	_close_dur = CLOSE_DURATION
	_hold_dur = HOLD_DURATION
	_open_dur = OPEN_DURATION
	_clear_hold_dur = 0.0
	_on_midpoint = on_midpoint
	_on_finished = on_finished
	_active = true
	_elapsed = 0.0
	_midpoint_fired = false
	visible = true
	_overlay.openness = 1.0
	_overlay.fade_alpha = 0.0
	_configure_center_text(_pick_rest_quote(), 28, Color(0.96, 0.92, 0.82, 1.0))
	_overlay.queue_redraw()


func play_confession_reveal(on_black_start: Callable = Callable(), on_finished: Callable = Callable()) -> void:
	## 表白闭眼→黑屏居中大字「我爱你」（同步锁结果存档）→较快弯曲眼缝睁开演出（总计约 1.9 秒）
	_close_dur = 0.45
	_hold_dur = 0.65
	_open_dur = 0.65
	_clear_hold_dur = 0.15
	_on_midpoint = on_black_start
	_on_finished = on_finished
	_active = true
	_elapsed = 0.0
	_midpoint_fired = false
	visible = true
	_overlay.openness = 1.0
	_overlay.fade_alpha = 0.0
	_configure_center_text("我爱你", 68, Color(0.99, 0.91, 0.72, 1.0))
	_overlay.queue_redraw()


func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	var total_dur := _close_dur + _hold_dur + _open_dur + _clear_hold_dur
	var text_alpha := 0.0

	if _close_dur > 0.0 and _elapsed < _close_dur:
		var t := clampf(_elapsed / _close_dur, 0.0, 1.0)
		var eased := t * t * (3.0 - 2.0 * t)
		_overlay.openness = 1.0 - eased
		_overlay.fade_alpha = eased * 0.45
		text_alpha = smoothstep(0.55, 1.0, t)
	elif _elapsed < _close_dur + _hold_dur:
		_overlay.openness = 0.0
		_overlay.fade_alpha = 1.0
		text_alpha = 1.0
		if not _midpoint_fired:
			_midpoint_fired = true
			if _on_midpoint.is_valid():
				_on_midpoint.call()
			midpoint_reached.emit()
	elif _elapsed < _close_dur + _hold_dur + _open_dur:
		if not _midpoint_fired:
			_midpoint_fired = true
			if _on_midpoint.is_valid():
				_on_midpoint.call()
			midpoint_reached.emit()
		var t := clampf((_elapsed - _close_dur - _hold_dur) / maxf(_open_dur, 0.01), 0.0, 1.0)
		# 从屏幕正中央柔和向外睁开（ease-out cubic）
		var eased := 1.0 - pow(1.0 - t, 3.0)
		_overlay.openness = eased
		_overlay.fade_alpha = (1.0 - eased) * 0.55
		text_alpha = 1.0 - smoothstep(0.0, 0.42, t)
	elif _elapsed < total_dur:
		_overlay.openness = 1.0
		_overlay.fade_alpha = 0.0
		text_alpha = 0.0
	else:
		_active = false
		_overlay.openness = 1.0
		_overlay.fade_alpha = 0.0
		if _center_label != null:
			_center_label.modulate.a = 0.0
		visible = false
		if _on_finished.is_valid():
			_on_finished.call()
		blink_finished.emit()
		return

	if _center_label != null:
		_center_label.modulate.a = text_alpha
	_overlay.queue_redraw()


class _EyelidDrawControl extends Control:
	var openness: float = 1.0 # 1.0 = 全睁开，0.0 = 全闭黑屏
	var fade_alpha: float = 0.0

	func _draw() -> void:
		var sz := size
		if sz.x <= 1.0 or sz.y <= 1.0:
			return
		var dark := Color(0.02, 0.02, 0.03, 1.0)

		if openness <= 0.002:
			draw_rect(Rect2(Vector2.ZERO, sz), dark, true)
			return

		# 柔和暗角底罩
		if fade_alpha > 0.005:
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.02, 0.03, clampf(fade_alpha, 0.0, 0.92)), true)

		# 眼睑弧线：中央睁开幅度最大，两侧眼角收窄，呈现第一人称从中央亮起的效果
		var half_h := sz.y * 0.5
		var center_gap := half_h * openness * 1.18
		var edge_gap := half_h * openness * 0.62
		var steps := 24

		var top_pts := PackedVector2Array()
		top_pts.append(Vector2(0.0, 0.0))
		top_pts.append(Vector2(sz.x, 0.0))
		for i in range(steps, -1, -1):
			var u := float(i) / float(steps)
			var arch := sin(u * PI)
			var gap := lerpf(edge_gap, center_gap, arch)
			var y := clampf(half_h - gap, 0.0, half_h)
			top_pts.append(Vector2(u * sz.x, y))
		draw_colored_polygon(top_pts, dark)

		var bot_pts := PackedVector2Array()
		bot_pts.append(Vector2(0.0, sz.y))
		bot_pts.append(Vector2(sz.x, sz.y))
		for i in range(steps, -1, -1):
			var u := float(i) / float(steps)
			var arch := sin(u * PI)
			var gap := lerpf(edge_gap, center_gap, arch)
			var y := clampf(half_h + gap, half_h, sz.y)
			bot_pts.append(Vector2(u * sz.x, y))
		draw_colored_polygon(bot_pts, dark)

		# 眼睑边缘柔光羽化带（避免生硬黑条）
		var feather_h := clampf(sz.y * 0.065 * (1.0 - openness * 0.5), 14.0, 68.0)
		for band in range(4):
			var frac := float(band + 1) / 4.0
			var alpha := (1.0 - frac) * 0.42
			var offset := feather_h * frac
			var prev_top := Vector2.ZERO
			var prev_bot := Vector2.ZERO
			for i in range(steps + 1):
				var u := float(i) / float(steps)
				var arch := sin(u * PI)
				var gap := lerpf(edge_gap, center_gap, arch)
				var pt_top := Vector2(u * sz.x, clampf(half_h - gap + offset, 0.0, sz.y))
				var pt_bot := Vector2(u * sz.x, clampf(half_h + gap - offset, 0.0, sz.y))
				if i > 0:
					draw_line(prev_top, pt_top, Color(0.02, 0.02, 0.03, alpha), feather_h * 0.35, true)
					draw_line(prev_bot, pt_bot, Color(0.02, 0.02, 0.03, alpha), feather_h * 0.35, true)
				prev_top = pt_top
				prev_bot = pt_bot
