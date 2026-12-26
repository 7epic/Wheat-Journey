class_name WheatDivider
extends Control
## 标题下方短麦穗装饰线（低饱和浅金细线 + 右侧麦穗纹样）


func _ready() -> void:
	custom_minimum_size = Vector2(320.0, 22.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var col := MenuThemeFactory.GOLD_ACCENT
	var soft := Color(col.r, col.g, col.b, 0.55)
	var mid_y := size.y * 0.52
	var end_x := minf(size.x - 16.0, 310.0)
	# 柔和细弯茎线
	draw_line(Vector2(2.0, mid_y + 2.0), Vector2(end_x * 0.55, mid_y - 1.5), soft, 1.3, true)
	draw_line(Vector2(end_x * 0.55, mid_y - 1.5), Vector2(end_x - 36.0, mid_y + 0.5), col, 1.4, true)
	# 末端麦穗谷粒
	var ear_start := end_x - 36.0
	for i in range(6):
		var t := float(i) / 5.0
		var gx := ear_start + float(i) * 5.6
		var gy := mid_y + 0.5 - t * 3.0
		draw_line(Vector2(gx, gy), Vector2(gx + 5.0, gy - 4.2), col, 1.4, true)
		draw_line(Vector2(gx, gy), Vector2(gx + 4.5, gy + 3.6), col, 1.3, true)
	# 细麦芒
	draw_line(Vector2(end_x - 3.0, mid_y - 2.5), Vector2(end_x + 10.0, mid_y - 7.5), soft, 1.0, true)
	draw_line(Vector2(end_x - 1.0, mid_y - 1.0), Vector2(end_x + 12.0, mid_y - 2.5), soft, 1.0, true)
