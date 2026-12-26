class_name CustomCursorManager
extends RefCounted
## 游戏自定义大号手绘风鼠标指针管理器：
## - DEFAULT：美观大号暖象牙鎏金指针
## - GRAB / GRABBING：悬停/拖拽路边采集物时的抓手（QQ农场手感）
## - TALK：悬停旅伴或偶遇 NPC 时的「···」对话气泡指针

enum Mode {
	DEFAULT = 0,
	GRAB = 1,
	GRABBING = 2,
	TALK = 3,
}

const OUT_SIZE: int = 44
const SS: int = 2 # 2× 超采样抗锯齿绘制后高质量降采样

var _textures: Dictionary = {}
var _hotspots: Dictionary = {}
var _current_mode: int = -1
var _ready_done: bool = false


func init_cursors() -> void:
	if _ready_done:
		return
	_ready_done = true
	if DisplayServer.get_name() == "headless":
		return
	_textures[Mode.DEFAULT] = _build_pointer_texture()
	_hotspots[Mode.DEFAULT] = Vector2(5, 4)

	_textures[Mode.GRAB] = _build_grab_hand_texture(false)
	_hotspots[Mode.GRAB] = Vector2(22, 18)

	_textures[Mode.GRABBING] = _build_grab_hand_texture(true)
	_hotspots[Mode.GRABBING] = Vector2(22, 20)

	_textures[Mode.TALK] = _build_talk_bubble_texture()
	_hotspots[Mode.TALK] = Vector2(9, 37)

	# 按钮悬停也保持大号美观手绘指针（避免切回系统小箭头）
	Input.set_custom_mouse_cursor(_textures[Mode.DEFAULT], Input.CURSOR_POINTING_HAND, _hotspots[Mode.DEFAULT])
	set_mode(Mode.DEFAULT)


func set_mode(mode: Mode) -> void:
	if not _ready_done:
		init_cursors()
	if DisplayServer.get_name() == "headless":
		return
	if _current_mode == int(mode):
		return
	_current_mode = int(mode)
	var tex: Texture2D = _textures.get(mode, null)
	var hot: Vector2 = _hotspots.get(mode, Vector2.ZERO)
	if tex != null:
		Input.set_custom_mouse_cursor(tex, Input.CURSOR_ARROW, hot)
		Input.set_custom_mouse_cursor(tex, Input.CURSOR_POINTING_HAND, hot)


func _finalize(img: Image) -> ImageTexture:
	img.resize(OUT_SIZE, OUT_SIZE, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)


static func _new_canvas() -> Image:
	var sz := OUT_SIZE * SS
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


static func _blend_px(img: Image, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height() or col.a <= 0.001:
		return
	var dst := img.get_pixel(x, y)
	var a := col.a
	var out_a := a + dst.a * (1.0 - a)
	if out_a <= 0.0001:
		return
	var r := (col.r * a + dst.r * dst.a * (1.0 - a)) / out_a
	var g := (col.g * a + dst.g * dst.a * (1.0 - a)) / out_a
	var b := (col.b * a + dst.b * dst.a * (1.0 - a)) / out_a
	img.set_pixel(x, y, Color(r, g, b, out_a))


static func _fill_circle(img: Image, cx: float, cy: float, rad: float, col: Color) -> void:
	var x0 := maxi(0, int(floor(cx - rad - 1.5)))
	var x1 := mini(img.get_width() - 1, int(ceil(cx + rad + 1.5)))
	var y0 := maxi(0, int(floor(cy - rad - 1.5)))
	var y1 := mini(img.get_height() - 1, int(ceil(cy + rad + 1.5)))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy).length()
			if d <= rad + 0.8:
				var cov := clampf((rad + 0.8 - d) / 1.4, 0.0, 1.0)
				_blend_px(img, x, y, Color(col.r, col.g, col.b, col.a * cov))


static func _fill_capsule(img: Image, a: Vector2, b: Vector2, rad: float, col: Color) -> void:
	var min_x := maxi(0, int(floor(minf(a.x, b.x) - rad - 1.5)))
	var max_x := mini(img.get_width() - 1, int(ceil(maxf(a.x, b.x) + rad + 1.5)))
	var min_y := maxi(0, int(floor(minf(a.y, b.y) - rad - 1.5)))
	var max_y := mini(img.get_height() - 1, int(ceil(maxf(a.y, b.y) + rad + 1.5)))
	var ab := b - a
	var ab_len2 := maxf(0.0001, ab.length_squared())
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var t := clampf((p - a).dot(ab) / ab_len2, 0.0, 1.0)
			var d := (p - (a + ab * t)).length()
			if d <= rad + 0.8:
				var cov := clampf((rad + 0.8 - d) / 1.4, 0.0, 1.0)
				_blend_px(img, x, y, Color(col.r, col.g, col.b, col.a * cov))


static func _point_in_poly(p: Vector2, poly: PackedVector2Array) -> bool:
	var inside := false
	var n := poly.size()
	var j := n - 1
	for i in range(n):
		var pi := poly[i]
		var pj := poly[j]
		if ((pi.y > p.y) != (pj.y > p.y)) and (p.x < (pj.x - pi.x) * (p.y - pi.y) / (pj.y - pi.y + 0.00001) + pi.x):
			inside = not inside
		j = i
	return inside


static func _fill_poly(img: Image, poly: PackedVector2Array, col: Color) -> void:
	var min_x := img.get_width()
	var max_x := 0
	var min_y := img.get_height()
	var max_y := 0
	for p in poly:
		min_x = mini(min_x, int(floor(p.x)) - 1)
		max_x = maxi(max_x, int(ceil(p.x)) + 1)
		min_y = mini(min_y, int(floor(p.y)) - 1)
		max_y = maxi(max_y, int(ceil(p.y)) + 1)
	min_x = maxi(0, min_x)
	max_x = mini(img.get_width() - 1, max_x)
	min_y = maxi(0, min_y)
	max_y = mini(img.get_height() - 1, max_y)
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			if _point_in_poly(Vector2(float(x) + 0.5, float(y) + 0.5), poly):
				_blend_px(img, x, y, col)


static func _stroke_poly(img: Image, poly: PackedVector2Array, rad: float, col: Color) -> void:
	var n := poly.size()
	for i in range(n):
		_fill_capsule(img, poly[i], poly[(i + 1) % n], rad, col)


func _build_pointer_texture() -> ImageTexture:
	## 美观大号暖象牙鎏金手绘指针（带柔和投影、深古铜外描边与麦金内高光）
	var img := _new_canvas()
	var tip := Vector2(10.0, 8.0)
	var poly := PackedVector2Array([
		tip,
		Vector2(14.0, 72.0),
		Vector2(30.0, 56.0),
		Vector2(44.0, 78.0),
		Vector2(54.0, 72.0),
		Vector2(40.0, 50.0),
		Vector2(62.0, 46.0),
	])
	var sh := PackedVector2Array()
	for p in poly:
		sh.append(p + Vector2(3.0, 5.0))
	_fill_poly(img, sh, Color(0.10, 0.06, 0.02, 0.28))
	_stroke_poly(img, sh, 2.2, Color(0.10, 0.06, 0.02, 0.18))

	# 主体暖象牙填充 + 右半面柔和麦金立体折面
	_fill_poly(img, poly, Color(0.99, 0.96, 0.88, 1.0))
	var facet := PackedVector2Array([
		tip,
		Vector2(30.0, 56.0),
		Vector2(40.0, 50.0),
		Vector2(62.0, 46.0),
	])
	_fill_poly(img, facet, Color(0.95, 0.84, 0.58, 0.72))

	# 古铜轮廓描边 + 尖端亮金点缀
	_stroke_poly(img, poly, 2.8, Color(0.28, 0.18, 0.09, 0.96))
	_fill_circle(img, tip.x + 2.0, tip.y + 3.0, 2.4, Color(1.0, 0.99, 0.94, 0.9))
	return _finalize(img)


func _build_grab_hand_texture(closed: bool) -> ImageTexture:
	## QQ农场风大号可爱手绘抓手（张开待采 / 握紧拖拽）
	var img := _new_canvas()
	var outline := Color(0.26, 0.16, 0.08, 0.98)
	var skin := Color(1.0, 0.92, 0.80, 1.0)
	var shade := Color(0.94, 0.80, 0.62, 1.0)
	var cuff := Color(0.84, 0.58, 0.22, 1.0)
	var shadow := Color(0.10, 0.06, 0.02, 0.24)

	# 1. 柔和底影
	_fill_circle(img, 46.0, 54.0, 22.0, shadow)

	# 2. 四根手指 + 拇指（先画深褐外轮廓，再画暖肤色内芯，形成干净卡通手绘线条）
	var fingers: Array = []
	if not closed:
		fingers = [
			[Vector2(28.0, 44.0), Vector2(24.0, 19.0), 6.2], # 食指
			[Vector2(41.0, 40.0), Vector2(41.0, 13.0), 6.5], # 中指
			[Vector2(54.0, 42.0), Vector2(57.0, 16.0), 6.2], # 无名指
			[Vector2(65.0, 48.0), Vector2(70.0, 27.0), 5.6], # 小指
			[Vector2(24.0, 57.0), Vector2(12.0, 41.0), 6.4], # 大拇指
		]
	else:
		fingers = [
			[Vector2(29.0, 44.0), Vector2(27.0, 31.0), 6.6],
			[Vector2(42.0, 42.0), Vector2(42.0, 28.0), 6.8],
			[Vector2(54.0, 43.0), Vector2(56.0, 30.0), 6.6],
			[Vector2(65.0, 49.0), Vector2(67.0, 38.0), 5.8],
			[Vector2(26.0, 56.0), Vector2(18.0, 46.0), 6.6],
		]

	# 外轮廓层
	for f in fingers:
		_fill_capsule(img, f[0], f[1], float(f[2]) + 3.0, outline)
	_fill_circle(img, 45.0, 54.0, 23.5, outline)
	_fill_capsule(img, Vector2(34.0, 74.0), Vector2(56.0, 74.0), 9.0, outline)

	# 填充层
	_fill_circle(img, 45.0, 54.0, 20.5, skin)
	_fill_circle(img, 48.0, 59.0, 15.0, shade)
	for f in fingers:
		_fill_capsule(img, f[0], f[1], float(f[2]), skin)
	# 掌心柔和弧线与暖金袖口
	_fill_capsule(img, Vector2(35.0, 74.0), Vector2(55.0, 74.0), 6.2, cuff)
	_fill_capsule(img, Vector2(35.0, 54.0), Vector2(54.0, 54.0), 1.8, Color(0.76, 0.56, 0.38, 0.55))
	return _finalize(img)


func _build_talk_bubble_texture() -> ImageTexture:
	## 人物对话气泡指针（圆润暖象牙气泡 + 左下小尖尾 + 三枚琥珀圆点）
	var img := _new_canvas()
	var outline := Color(0.32, 0.20, 0.09, 0.98)
	var fill := Color(0.99, 0.965, 0.90, 1.0)
	var dot_col := Color(0.72, 0.44, 0.14, 1.0)
	var shadow := Color(0.10, 0.06, 0.02, 0.24)

	var tail := PackedVector2Array([
		Vector2(22.0, 56.0),
		Vector2(16.0, 76.0),
		Vector2(38.0, 62.0),
	])
	var tail_sh := PackedVector2Array([
		Vector2(24.0, 59.0),
		Vector2(18.0, 79.0),
		Vector2(40.0, 65.0),
	])

	# 1. 柔和投影
	_fill_capsule(img, Vector2(32.0, 42.0), Vector2(62.0, 42.0), 25.0, shadow)
	_fill_poly(img, tail_sh, shadow)

	# 2. 外描边（圆润药丸气泡 + 左下尖尾）
	_fill_capsule(img, Vector2(30.0, 39.0), Vector2(60.0, 39.0), 25.5, outline)
	_stroke_poly(img, tail, 3.0, outline)
	_fill_poly(img, tail, outline)

	# 3. 暖象牙填充
	_fill_capsule(img, Vector2(30.0, 39.0), Vector2(60.0, 39.0), 22.2, fill)
	var tail_in := PackedVector2Array([
		Vector2(24.5, 54.0),
		Vector2(19.5, 71.0),
		Vector2(36.0, 59.0),
	])
	_fill_poly(img, tail_in, fill)

	# 4. 气泡内三颗清晰的对话点（···）
	_fill_circle(img, 30.0, 39.0, 4.4, dot_col)
	_fill_circle(img, 45.0, 39.0, 4.4, dot_col)
	_fill_circle(img, 60.0, 39.0, 4.4, dot_col)
	return _finalize(img)
