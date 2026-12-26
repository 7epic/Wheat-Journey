extends SceneTree
## 仅验证独立预览场景的切换、暂停、循环与观察控制。
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func verify(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)


func run() -> void:
	const OUT := "res://.dsh-tmp/traveler_studio/"
	var stage = load("res://scenes/travelers.tscn").instantiate()
	root.add_child(stage)
	stage.set_process(false)
	var visual := DisplayServer.get_name() != "headless"
	if visual:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var key := InputEventKey.new()
	key.pressed = true
	for i in 7:
		key.keycode = KEY_1 + i
		stage._unhandled_input(key)
		verify(stage.current == i and stage.length > 0.0, "select %d" % (i+1))
		stage._process(stage.length * (0.29 if i == 4 else 0.51))
		key.keycode = KEY_SPACE
		stage._unhandled_input(key)
		verify(stage.paused, "pause")
		var before: float = stage.elapsed
		stage._process(0.2)
		verify(before == stage.elapsed, "paused clock")
		for j in 2:
			verify(stage.actors[j].anim_player.current_animation == stage.CLIPS[i][j + 1], "pose mismatch")
		print(i+1, " ", stage.actors[0].anim_player.current_animation, " ", stage.actors[1].anim_player.current_animation)
		if visual:
			for frame in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			verify(root.get_texture().get_image().save_png(OUT + "screen_%d.png" % (i+1)) == OK, "capture")
		stage._unhandled_input(key)
		stage._process(stage.length * 0.89)
		verify(stage.elapsed < stage.length, "loop")
	key.keycode = KEY_RIGHT
	stage._unhandled_input(key)
	verify(stage.current == 0, "wrap last to first")
	key.keycode = KEY_LEFT
	stage._unhandled_input(key)
	verify(stage.current == 6, "wrap first to last")
	var start: float = stage.camera.size
	var mouse := InputEventMouseButton.new()
	mouse.pressed = true
	mouse.button_index = MOUSE_BUTTON_WHEEL_UP
	for i in 30:
		stage._unhandled_input(mouse)
	verify(stage.camera.size < start and stage.camera.size > 0.5, "zoom limit")
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(340, 810)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	stage._unhandled_input(drag)
	verify(stage.azimuth != 0 and stage.pitch < PI * 0.5, "orbit")
	key.keycode = KEY_R
	stage._unhandled_input(key)
	verify(is_equal_approx(stage.camera.size, start) and stage.azimuth == 0, "reset")
	stage.queue_free()
	await process_frame
	print("Studio checks | errors ", failures)
	quit(1 if failures else 0)
