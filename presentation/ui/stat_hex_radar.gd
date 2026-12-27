class_name StatHexRadar
extends Control
## 通用绘本风六维属性雷达图（用于通关结算旅伴六维图与回顾记录）

const AXIS_KEYS: Array[String] = ["knowledge", "physique", "commerce", "will", "charm", "morality"]
const AXIS_NAMES: Array[String] = ["学识", "体质", "经商", "意志", "魅力", "道德"]

var _stats: Dictionary = {}
var max_ref_value: float = 100.0
var fill_color: Color = Color(0.84, 0.59, 0.20, 0.34)
var stroke_color: Color = Color(0.68, 0.40, 0.11, 0.95)
var dot_color: Color = Color(0.74, 0.44, 0.12, 1.0)
var label_font_size: int = 16


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(300.0, 214.0)


func set_stats(p_stats: Dictionary) -> void:
	_stats = p_stats.duplicate(true)
	queue_redraw()


func _draw() -> void:
	if size.x < 120.0 or size.y < 100.0:
		return
	var center := size * 0.5
	var radius := minf(size.x * 0.255, size.y * 0.365)
	if radius < 26.0:
		return

	var max_v := maxf(60.0, max_ref_value)
	for k in AXIS_KEYS:
		max_v = maxf(max_v, float(_stats.get(k, 0)))

	# 1. 浅象牙底六边形 + 4 层同心网格（25% / 50% / 75% / 100%）
	var outer_poly := PackedVector2Array()
	for i in range(6):
		var ang := -PI * 0.5 + float(i) * (TAU / 6.0)
		outer_poly.append(center + Vector2(cos(ang), sin(ang)) * radius)
	draw_colored_polygon(outer_poly, Color(0.996, 0.986, 0.955, 0.78))

	var grid_col := Color(0.62, 0.51, 0.36, 0.30)
	var outer_col := Color(0.68, 0.51, 0.26, 0.68)
	for ring_idx in range(1, 5):
		var frac := float(ring_idx) * 0.25
		var ring_pts := PackedVector2Array()
		for i in range(6):
			var ang := -PI * 0.5 + float(i) * (TAU / 6.0)
			ring_pts.append(center + Vector2(cos(ang), sin(ang)) * (radius * frac))
		ring_pts.append(ring_pts[0])
		draw_polyline(ring_pts, outer_col if ring_idx == 4 else grid_col, 1.6 if ring_idx == 4 else 1.0, true)

	# 2. 六条中心辐射轴线
	for i in range(6):
		var ang := -PI * 0.5 + float(i) * (TAU / 6.0)
		var tip := center + Vector2(cos(ang), sin(ang)) * radius
		draw_line(center, tip, grid_col, 1.0, true)

	# 3. 旅伴六维多边形（柔和暖金水彩填充 + 描边 + 双层高亮顶点）
	var val_pts := PackedVector2Array()
	for i in range(6):
		var ang := -PI * 0.5 + float(i) * (TAU / 6.0)
		var raw_v := float(_stats.get(AXIS_KEYS[i], 0))
		var ratio := clampf(raw_v / max_v, 0.06, 1.0)
		val_pts.append(center + Vector2(cos(ang), sin(ang)) * (radius * ratio))
	draw_colored_polygon(val_pts, fill_color)
	var closed_pts := PackedVector2Array(val_pts)
	closed_pts.append(val_pts[0])
	draw_polyline(closed_pts, stroke_color, 2.4, true)
	for pt in val_pts:
		draw_circle(pt, 5.2, Color(0.995, 0.975, 0.92, 0.96))
		draw_circle(pt, 3.6, dot_color)

	# 4. 外围六项名称与数值标注（名称深棕墨色 + 数值暖琥珀色）
	var title_font := MenuThemeFactory.get_title_font()
	var body_font := MenuThemeFactory.get_body_font()
	var name_col := Color(0.24, 0.17, 0.11, 0.96)
	var val_col := Color(0.62, 0.35, 0.08, 1.0)
	var fsz := label_font_size
	var vsz := maxi(14, fsz - 1)
	for i in range(6):
		var ang := -PI * 0.5 + float(i) * (TAU / 6.0)
		var dir := Vector2(cos(ang), sin(ang))
		var v_int := int(round(float(_stats.get(AXIS_KEYS[i], 0))))
		var nm_txt := AXIS_NAMES[i]
		var val_txt := " %d" % v_int
		var nm_sz := title_font.get_string_size(nm_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
		var val_sz := body_font.get_string_size(val_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, vsz)
		var total_w := nm_sz.x + val_sz.x
		var pad := 16.0 if absf(dir.y) > 0.75 else 14.0
		var pos := center + dir * (radius + pad)
		if absf(dir.x) < 0.25:
			pos.x -= total_w * 0.5
		elif dir.x < 0.0:
			pos.x -= total_w + 4.0
		else:
			pos.x += 4.0
		if dir.y < -0.5:
			pos.y += 1.0
		elif dir.y > 0.5:
			pos.y += nm_sz.y * 0.62
		else:
			pos.y += nm_sz.y * 0.34
		draw_string(title_font, pos, nm_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, name_col)
		draw_string(body_font, Vector2(pos.x + nm_sz.x, pos.y), val_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, vsz, val_col)
