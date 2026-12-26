extends SceneTree
## 最小启动烟雾测试：验证 res://scenes/main.tscn 无报错加载、核心 3D 节点就绪，支持 -- --capture 截屏自验。

var _checks := 0
var _failed := 0
var _capture_path := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			_capture_path = arg.substr("--capture=".length())
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS | " + label)
	else:
		_failed += 1
		push_error("FAIL | " + label)


func _run() -> void:
	if not _capture_path.is_empty():
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1280, 720)
	var packed := load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "主场景 main.tscn 可正常加载")
	if packed == null:
		quit(1)
		return
	var stage := packed.instantiate()
	root.add_child(stage)
	current_scene = stage
	await process_frame
	await process_frame

	var cam := stage.get_node_or_null("Camera3D") as Camera3D
	var sun := stage.get_node_or_null("Sun") as DirectionalLight3D
	var env := stage.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var ground := stage.get_node_or_null("Ground") as StaticBody3D
	_check(cam != null and cam.current, "3D 相机就绪且处于激活状态")
	_check(sun != null and sun.shadow_enabled, "主方向光就绪且开启阴影")
	_check(env != null and env.environment != null, "3D 环境与天空盒配置就绪")
	_check(ground != null, "基础地面碰撞体就绪")

	if not _capture_path.is_empty():
		DirAccess.make_dir_recursive_absolute(_capture_path.get_base_dir())
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		_check(img.save_png(_capture_path) == OK, "真机 3D 启动画面导出成功")

	stage.queue_free()
	await process_frame
	print("BOOT SMOKE | checks=%d failed=%d" % [_checks, _failed])
	quit(0 if _failed == 0 else 1)
