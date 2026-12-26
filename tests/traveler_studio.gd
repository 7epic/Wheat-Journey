extends Node3D
## 仅供 F6 检查角色。复用生产模型、动画、头部转向和服装形态键。
const CLIPS := [
	["待机", "Idle", "Idle", 0.395, -10.0],
	["行走", "Walk", "Walk", 0.47, 0.0],
	["牵手", "HoldHands_Walk_R", "HoldHands_Walk_L", 0.268, 0.0],
	["交谈", "Chat_Talk", "Chat_Talk", 0.49, 0.0],
	["拾取", "Pickup_L", "Pickup_R", 0.46, -8.0],
	["拥抱", "Hug_A", "Hug_B", 0.21, -90.0],
	["席地休息", "SitGround_Rest", "SitGround_Rest", 0.275, 90.0],
]
var actors: Array[CharacterRigView] = []
var camera := Camera3D.new()
var title := Label.new()
var current := 2
var azimuth := 0.0
var pitch := 0.10
var paused := false
var elapsed := 0.0
var length := 0.0


func _ready() -> void:
	var registry := AssetRegistry.new()
	for i in 2:
		var actor := CharacterRigView.new()
		add_child(actor)
		actor.build_from_appearance(registry, {
			"body_type": 1 if i == 0 else 4, "gender": i,
			"face_id": 0 if i == 0 else 15, "hair_id": 5 if i == 0 else 1,
			"outfit_id": 3 if i == 0 else 14}, 24, false)
		actor.set_process(false)
		actor.anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		actors.append(actor)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.38
	add_child(camera)
	camera.make_current()
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(title)
	title.position = Vector2(60, 45)
	title.add_theme_color_override("font_color", Color("#334d45"))
	title.add_theme_font_size_override("font_size", 34)
	var guide := Label.new()
	ui.add_child(guide)
	guide.text = "1 – 7   切换动作       空格   暂停 / 继续       左键拖动   转动视角       滚轮   缩放       R   复位"
	guide.add_theme_color_override("font_color", Color("#4b5048"))
	guide.add_theme_font_size_override("font_size", 23)
	guide.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	guide.grow_horizontal = Control.GROW_DIRECTION_BOTH
	guide.position.y -= 48.0
	select_clip(current)


func select_clip(index: int) -> void:
	current = posmod(index, CLIPS.size())
	var row: Array = CLIPS[current]
	paused = false
	elapsed = 0.0
	for i in 2:
		var c := actors[i]
		var side := 1.0 if i == 0 else -1.0
		c.position.x = -side * float(row[3])
		c.rotation.y = side * deg_to_rad(float(row[4]))
		c.animate_walk_locked(current == 3, c.base_walk_speed_mps)
		c.anim_player.speed_scale = 1.0
		c.anim_player.play(row[1 + i], 0.0)
		c.anim_player.seek(0.0, true)
		c.anim_player.advance(0.0)
		if current == 3:
			c.face_chat_partner(i == 0)
		c._process(0.0)
	length = actors[0].anim_player.current_animation_length
	_refresh()


func _refresh() -> void:
	title.text = "麦穗与爱情    /    %02d    %s%s" % [current + 1, CLIPS[current][0], "   ·   已暂停" if paused else ""]
	_frame_pair()


func _frame_pair() -> void:
	var headroom := maxf(0.0, 2.0 - camera.size) * 0.52
	var drop := 0.0
	var t := elapsed / maxf(0.01, length)
	if current == 6:
		drop = (0.32 + headroom * 0.67) * smoothstep(0.0, 0.27, minf(t, 1.0 - t))
	elif current == 4:
		drop = (0.19 + headroom) * smoothstep(0.02, 0.26, t) * (1.0 - smoothstep(0.32, 0.59, t))
	var focus := Vector3.UP * (0.91 + headroom - drop)
	camera.position = focus + Vector3(sin(azimuth) * cos(pitch), sin(pitch), -cos(azimuth) * cos(pitch)) * 5.0
	camera.look_at(focus)


func _process(delta: float) -> void:
	if paused:
		return
	elapsed += delta
	if elapsed >= length:
		elapsed = fposmod(elapsed, length)
		for i in 2:
			var ap := actors[i].anim_player
			ap.play(CLIPS[current][1 + i], 0.0)
			ap.seek(elapsed, true)
	else:
		for c in actors:
			c.anim_player.advance(delta)
	for c in actors:
		c._process(delta)
	if current in [4, 6]:
		_frame_pair()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_7:
			select_clip(event.keycode - KEY_1)
		elif event.keycode in [KEY_LEFT, KEY_RIGHT]:
			select_clip(current + (1 if event.keycode == KEY_RIGHT else -1))
		elif event.keycode == KEY_SPACE:
			paused = not paused
		elif event.keycode == KEY_R:
			azimuth = 0.0
			pitch = 0.10
			camera.size = 2.38
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		azimuth -= event.relative.x * 0.006
		pitch = clampf(pitch + event.relative.y * 0.005, -0.14, 1.28)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.size = maxf(camera.size * 0.90, 0.78)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.size = minf(camera.size / 0.90, 3.4)
	else:
		return
	_refresh()
