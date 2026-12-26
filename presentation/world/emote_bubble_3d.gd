class_name EmoteBubble3D
extends Node3D
## 《麦穗之旅》彩铅绘本风 · 3D 头顶小表情对话框（好/坏两面共 20 款手绘水彩贴纸）
## 玩家、旅伴、奇遇 NPC 与城镇路人通用；从手绘水彩图集按需裁切并静态缓存，零运行时卡顿。

const ATLAS_RES_PATH: String = "res://assets/textures/Code_Generated_Image.png"
const ATLAS_COLS: int = 5
const ATLAS_CELL_SIZE: int = 256

const GOOD_EMOTES: Array[String] = [
	"good_heart",
	"good_happy",
	"good_sparkle",
	"good_music",
	"good_wheat",
	"good_flower",
	"good_tea",
	"good_sun",
	"good_clap",
	"good_love_letter",
]

const BAD_EMOTES: Array[String] = [
	"bad_sweat",
	"bad_cloud",
	"bad_angry",
	"bad_dizzy",
	"bad_hungry",
	"bad_thirsty",
	"bad_shock",
	"bad_question",
	"bad_tear",
	"bad_sigh",
]

## 20 款表情在 5x4 图集中的 (col, row) 坐标
const EMOTE_ATLAS_INDEX: Dictionary = {
	"good_heart": Vector2i(0, 0),
	"good_happy": Vector2i(1, 0),
	"good_sparkle": Vector2i(2, 0),
	"good_music": Vector2i(3, 0),
	"good_wheat": Vector2i(4, 0),
	"good_flower": Vector2i(0, 1),
	"good_tea": Vector2i(1, 1),
	"good_sun": Vector2i(2, 1),
	"good_clap": Vector2i(3, 1),
	"good_love_letter": Vector2i(4, 1),
	"bad_sweat": Vector2i(0, 2),
	"bad_cloud": Vector2i(1, 2),
	"bad_angry": Vector2i(2, 2),
	"bad_dizzy": Vector2i(3, 2),
	"bad_hungry": Vector2i(4, 2),
	"bad_thirsty": Vector2i(0, 3),
	"bad_shock": Vector2i(1, 3),
	"bad_question": Vector2i(2, 3),
	"bad_tear": Vector2i(3, 3),
	"bad_sigh": Vector2i(4, 3),
}

static var _atlas_tex: Texture2D = null
static var _atlas_checked: bool = false
static var _tex_cache: Dictionary = {}

var _sprite: Sprite3D = null
var _base_pos: Vector3 = Vector3(0.0, 2.05, 0.0)
var _elapsed: float = 0.0
var _duration: float = 0.0
var _active: bool = false


func _ready() -> void:
	_ensure_sprite()
	visible = false


func _ensure_sprite() -> void:
	if _sprite != null and is_instance_valid(_sprite):
		return
	_sprite = Sprite3D.new()
	_sprite.name = "EmoteSprite"
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.shaded = false
	_sprite.transparent = true
	_sprite.pixel_size = 0.00285
	_sprite.render_priority = 12
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sprite)


func show_emote(emote_id: String, base_offset: Vector3, duration: float = 2.4) -> void:
	_ensure_sprite()
	var tex: Texture2D = _get_emote_texture(emote_id)
	if tex == null:
		return
	_sprite.texture = tex
	_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_base_pos = base_offset
	position = _base_pos
	scale = Vector3.ONE * 0.01
	_elapsed = 0.0
	_duration = maxf(0.8, duration)
	_active = true
	visible = true


func hide_immediately() -> void:
	_active = false
	visible = false


func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	if _elapsed >= _duration:
		_active = false
		visible = false
		return

	var pop_t: float = clampf(_elapsed / 0.22, 0.0, 1.0)
	var sc: float = 1.0
	if pop_t < 1.0:
		# 弹性过冲弹出（0 -> 1.18 -> 1.0）
		var inv: float = 1.0 - pop_t
		sc = 1.0 + 0.18 * sin(pop_t * PI) - inv * inv * inv
		sc = maxf(0.02, sc)

	var rem: float = _duration - _elapsed
	var fade_a: float = 1.0
	var lift_y: float = 0.0
	if rem < 0.28:
		var ft: float = clampf(rem / 0.28, 0.0, 1.0)
		fade_a = ft * ft
		lift_y = (1.0 - ft) * 0.14
		sc *= lerpf(0.82, 1.0, ft)

	var bob_y: float = sin(_elapsed * 4.4) * 0.032
	position = _base_pos + Vector3(0.0, bob_y + lift_y, 0.0)
	scale = Vector3.ONE * sc
	if _sprite != null:
		_sprite.rotation.z = sin(_elapsed * 3.8) * 0.052
		_sprite.modulate = Color(1.0, 1.0, 1.0, fade_a)


static func pick_good_emote(prefer: String = "") -> String:
	if prefer != "" and GOOD_EMOTES.has(prefer):
		return prefer
	return GOOD_EMOTES[randi() % GOOD_EMOTES.size()]


static func pick_bad_emote(prefer: String = "") -> String:
	if prefer != "" and BAD_EMOTES.has(prefer):
		return prefer
	return BAD_EMOTES[randi() % BAD_EMOTES.size()]


static func infer_emote_from_text(text: String, default_good: bool = true) -> String:
	## 按中文台词关键词自动分辨 20 款正面/负面手绘表情包
	var t: String = text
	for kw in ["气", "怒", "烦", "讨厌", "哼", "滚", "混蛋", "别碰", "放开", "不准"]:
		if t.find(kw) != -1:
			return "bad_angry"
	for kw in ["惊", "天哪", "不会吧", "吓", "居然", "竟然", "糟糕", "坏了", "不好了"]:
		if t.find(kw) != -1:
			return "bad_shock"
	for kw in ["？", "?", "什么", "怎么", "为什么", "疑惑", "奇怪", "哪里", "谁"]:
		if t.find(kw) != -1:
			return "bad_question"
	for kw in ["渴", "缺水", "喝水", "水壶", "干"]:
		if t.find(kw) != -1:
			return "bad_thirsty"
	for kw in ["饿", "肚子", "没吃", "吃不饱", "粮"]:
		if t.find(kw) != -1:
			return "bad_hungry"
	for kw in ["晕", "累", "病", "伤", "疼", "痛", "倒", "撑不住", "透支"]:
		if t.find(kw) != -1:
			return "bad_dizzy"
	for kw in ["哭", "泪", "难过", "伤心", "委屈", "舍不得", "离别", "别走"]:
		if t.find(kw) != -1:
			return "bad_tear"
	for kw in ["叹气", "唉", "无奈", "算了", "可惜", "遗憾", "失望", "罢了"]:
		if t.find(kw) != -1:
			return "bad_sigh"
	for kw in ["没钱", "不够", "窘", "尴尬", "急", "难办", "冷汗", "汗"]:
		if t.find(kw) != -1:
			return "bad_sweat"
	for kw in ["拒绝", "再见", "保重", "后会有期", "抱歉", "对不起", "失败", "丢", "亏"]:
		if t.find(kw) != -1:
			return "bad_cloud"

	for kw in ["信", "表白", "定情", "告白", "思念", "写给你"]:
		if t.find(kw) != -1:
			return "good_love_letter"
	for kw in ["喜欢", "爱", "心动", "牵手", "拥抱", "摸头", "陪你", "一起走", "暖心", "温暖", "谢谢", "感谢"]:
		if t.find(kw) != -1:
			return "good_heart"
	for kw in ["麦", "丰收", "麦穗", "收成", "稻"]:
		if t.find(kw) != -1:
			return "good_wheat"
	for kw in ["花", "春天", "香", "芬芳", "送你"]:
		if t.find(kw) != -1:
			return "good_flower"
	for kw in ["茶", "休息", "篝火", "歇", "暖和", "热乎", "喝一杯"]:
		if t.find(kw) != -1:
			return "good_tea"
	for kw in ["阳光", "晴朗", "好天气", "温暖", "清晨", "朝气"]:
		if t.find(kw) != -1:
			return "good_sun"
	for kw in ["太棒", "厉害", "佩服", "恭喜", "鼓掌", "成交", "完美", "赞"]:
		if t.find(kw) != -1:
			return "good_clap"
	for kw in ["赚", "金币", "宝贝", "稀有", "收获", "好东西", "发财"]:
		if t.find(kw) != -1:
			return "good_sparkle"
	for kw in ["歌", "哼", "风景", "微风", "惬意", "悠闲", "热闹", "来瞧瞧"]:
		if t.find(kw) != -1:
			return "good_music"
	for kw in ["哈哈", "开心", "高兴", "微笑", "笑", "太好了", "不错", "真好", "欢迎", "顺路"]:
		if t.find(kw) != -1:
			return "good_happy"
	return pick_good_emote("") if default_good else pick_bad_emote("")


static func _ensure_atlas_texture() -> Texture2D:
	if _atlas_checked:
		return _atlas_tex
	_atlas_checked = true
	if ResourceLoader.exists(ATLAS_RES_PATH):
		var loaded: Resource = ResourceLoader.load(ATLAS_RES_PATH)
		if loaded is Texture2D:
			_atlas_tex = loaded as Texture2D
			return _atlas_tex
	# 兼容刚放入 PNG 尚未经过编辑器重新导入的情况：直接从磁盘读取
	var abs_path: String = ProjectSettings.globalize_path(ATLAS_RES_PATH)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.new()
		if img.load(abs_path) == OK:
			_atlas_tex = ImageTexture.create_from_image(img)
			return _atlas_tex
	return null


static func _get_emote_texture(emote_id: String) -> Texture2D:
	var key: String = emote_id
	if not EMOTE_ATLAS_INDEX.has(key):
		key = "good_happy" if emote_id.begins_with("good_") else "bad_cloud"
	if _tex_cache.has(key):
		return _tex_cache[key] as Texture2D

	var atlas: Texture2D = _ensure_atlas_texture()
	if atlas != null:
		var cell: Vector2i = EMOTE_ATLAS_INDEX[key] as Vector2i
		var sub := AtlasTexture.new()
		sub.atlas = atlas
		sub.region = Rect2(
			float(cell.x * ATLAS_CELL_SIZE),
			float(cell.y * ATLAS_CELL_SIZE),
			float(ATLAS_CELL_SIZE),
			float(ATLAS_CELL_SIZE)
		)
		_tex_cache[key] = sub
		return sub

	# 兜底：若本地尚未放置 emotes_atlas.png，生成一枚简洁手绘气泡避免报错或空白
	var fallback_tex: ImageTexture = _build_fallback_bubble(key.begins_with("good_"))
	_tex_cache[key] = fallback_tex
	return fallback_tex


static func _build_fallback_bubble(is_good: bool) -> ImageTexture:
	var sz: int = 128
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var fill_c: Color = Color(0.99, 0.96, 0.89, 1.0) if is_good else Color(0.91, 0.94, 0.98, 1.0)
	var ink_c: Color = Color(0.36, 0.24, 0.16, 1.0)
	var dot_c: Color = Color(0.92, 0.36, 0.34, 1.0) if is_good else Color(0.42, 0.64, 0.88, 1.0)
	for py in range(sz):
		var ny: float = (float(py) + 0.5) * (2.0 / float(sz)) - 1.0
		for px in range(sz):
			var nx: float = (float(px) + 0.5) * (2.0 / float(sz)) - 1.0
			var d: float = Vector2(nx, ny + 0.08).length() - 0.66
			if absf(d) < 0.055:
				img.set_pixel(px, py, ink_c)
			elif d < 0.0:
				if Vector2(nx, ny + 0.08).length() < 0.22:
					img.set_pixel(px, py, dot_c)
				else:
					img.set_pixel(px, py, fill_c)
	return ImageTexture.create_from_image(img)
