extends SceneTree
## 用实际道路、日光和游戏相机验证角色。移除主控后只使用内存会话。
const STEP := 1.0 / 60.0
var world: TrailWorld
var game: JourneySession
var cam: Camera3D
var hero: CharacterRigView
var friend: CharacterRigView
var failed := false
const OUT := "res://.dsh-tmp/traveler_studio/"

func _initialize() -> void:
	call_deferred("run")

func tick(n: int) -> void:
	for i in n:
		world._process(STEP)
		for c in [hero, friend]:
			c.anim_player.advance(STEP)
			c._process(STEP)

func snap(title: String, offset := Vector3.ZERO, h := 0.94) -> void:
	var saved := cam.global_transform
	if offset != Vector3.ZERO:
		var target: Vector3 = (hero.global_position + friend.global_position) * 0.5 + Vector3.UP * h
		cam.global_position = target + offset
		cam.look_at(target)
	print(title, " ", hero.anim_player.current_animation, " ", friend.anim_player.current_animation, " ", hero.position, " ", friend.position)
	if DisplayServer.get_name() != "headless":
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		if im.save_png(OUT + title + ".png") != OK:
			failed = true
	cam.global_transform = saved

func run() -> void:
	# 只载入主场景的 3D 节点。在实例化之前剥离菜单控制器，避免读取档案或启动 UI。
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var src := FileAccess.get_file_as_string("res://scenes/main.tscn")
	var copy := FileAccess.open(OUT + "stage.tscn", FileAccess.WRITE)
	for line in src.split("\n"):
		if not line.contains("res://presentation/main_controller.gd") and not line.contains("ExtResource(\"1_main\")"):
			copy.store_line(line)
	copy.close()
	var scene := load(OUT + "stage.tscn").instantiate() as Node3D
	root.add_child(scene)
	cam = scene.get_node("Camera3D")
	game = JourneySession.new()
	game.start_new_game(20261226)
	game.phase = JourneySession.Phase.WALKING
	game._sync_clock_pause_for_phase()
	game.age = 24
	game.player_appearance = {"gender":0, "body_type":1, "face_id":0, "hair_id":5, "outfit_id":3}
	var other := NpcModel.generate("review_companion", 24, game.player_stats, "charm", game.rules, game.rng)
	other.joined_age = 20
	other.age = 24
	other.appearance = {"gender":1, "body_type":4, "face_id":15, "hair_id":1, "outfit_id":14}
	other.is_holding_hands = true
	game.companion = other
	world = TrailWorld.new()
	scene.add_child(world)
	world.setup(game, cam, scene.get_node("Sun"), scene.get_node("WorldEnvironment"))
	hero = world.player_rig
	friend = world.companion_rig
	world.set_process(false)
	for a in [hero, friend]:
		a.set_process(false)
		a.anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if "--reel" in OS.get_cmdline_user_args():
		await record(other)
		scene.queue_free()
		await process_frame
		quit(1 if failed else 0)
		return
	tick(65)
	await snap("walking")
	var front := -hero.global_basis.z.normalized()
	await snap("portrait", front * 1.21 + Vector3.UP * 0.09, 1.35)
	var peak := 0.0
	var minimum := 100.0
	for i in 720:
		tick(1)
		var gap := hero.get_hand_world_pos(true).distance_to(friend.get_hand_world_pos(false))
		peak = maxf(peak, gap)
		minimum = minf(minimum, gap)
		if i == 430:
			await snap("hands", Vector3(1.12, 0.36, -1.63), 0.93)
			await snap("grip", Vector3(-0.42, -0.02, -0.74), 0.88)
	print("720-frame palm range ", minimum, " - ", peak)
	if peak > 0.045:
		failed = true
	other.is_holding_hands = false
	tick(40)
	world.choreographer.start_companion_interaction("sit_back", {"success":true}, hero, friend)
	tick(75)
	if hero.anim_player.current_animation != "SitGround_Rest":
		failed = true
	await snap("rest")
	await snap("rest_side", Vector3(0.55, 0.10, 2.0), 0.70)
	tick(95)
	world.choreographer.start_companion_interaction("hug", {"success":true}, hero, friend)
	tick(48)
	await snap("hug", Vector3(0.15, 0.4, 1.9), 1.14)
	await snap("hug_back", Vector3(-0.39, 0.56, -1.9), 1.19)
	tick(75)
	world.choreographer.start_companion_interaction("chat", {"success":true}, hero, friend)
	tick(40)
	await snap("chat")
	await snap("chat_near", Vector3(-0.42, 0.15, -1.67), 1.3)
	tick(88)
	world.play_roadside_pickup_visual("W02", hero.to_global(Vector3(0.45, 0.0, -0.28)), false)
	tick(18)
	await snap("pickup", Vector3(1.55, 0.32, -1.78), 0.80)
	tick(68)
	var cf := world.road_streamer.spawn_roadside_campfire(world.get_travel_z() - 1.6)
	world.start_campfire_approach()
	tick(420)
	var to_fire: Vector3 = cf.global_position - (hero.global_position + friend.global_position) * 0.5
	to_fire.y = 0
	to_fire = to_fire.normalized()
	if hero.anim_player.current_animation != "SitBack_Rest" or not hero.is_seated_hold():
		failed = true
	await snap("bench", to_fire.rotated(Vector3.UP, 0.48) * 1.61 + Vector3.UP * 0.36, 0.78)
	await snap("camp", to_fire * 2.7 + Vector3.UP * 1.15, 0.66)
	scene.queue_free()
	await process_frame
	print("World review ", "FAILED" if failed else "PASSED")
	quit(1 if failed else 0)


## 通过 -- --reel 输出按 30 帧/秒采样的无界面动作回放。
func record(other: NpcModel) -> void:
	var folder := ProjectSettings.globalize_path(OUT + "frames")
	DirAccess.make_dir_recursive_absolute(folder)
	tick(44)
	for i in 6:
		await process_frame
	for i in 402:
		match i:
			174:
				other.is_holding_hands = false
			191:
				world.choreographer.start_companion_interaction("chat", {"success":true}, hero, friend)
			241:
				world.play_roadside_pickup_visual("W02", hero.to_global(Vector3(0.45, 0.0, -0.28)), false)
			278:
				world.choreographer.start_companion_interaction("hug", {"success":true}, hero, friend)
			329:
				world.choreographer.start_companion_interaction("sit_back", {"success":true}, hero, friend)
		tick(2)
		var saved := cam.global_transform
		var center: Vector3 = (hero.global_position + friend.global_position) * 0.5
		var pos := Vector3.ZERO
		var h := 0.93
		if i >= 329:
			pos = Vector3(0.58, 0.42, 2.38)
			h = 0.78
		elif i >= 278:
			h = 1.03
			pos = Vector3(0.23, 0.3, 2.13)
		elif i >= 241:
			h = 0.84
			pos = Vector3(1.65, 0.33, -1.92)
		elif i >= 174:
			h = 1.25
			pos = Vector3(-0.41, 0.18, -1.86)
		elif i >= 121:
			h = 1.28
			pos = -hero.global_basis.z * 1.39 + Vector3.UP * 0.08
		elif i >= 63:
			var angle := 0.8 * (1.0 - smoothstep(63.0, 120.0, i))
			pos = (-hero.global_basis.z).rotated(Vector3.UP, -angle) * 2.53 + Vector3.UP * 0.28
		if pos != Vector3.ZERO:
			cam.global_position = center + pos + Vector3.UP * h
			cam.look_at(center + Vector3.UP * h)
		await process_frame
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		if im.save_jpg(folder.path_join("%04d.jpg" % (i+1)), 0.97) != OK:
			failed = true
			return
		if i % 30 == 0:
			print("frame ", i, " ", im.get_size(), " ", hero.anim_player.current_animation)
		cam.global_transform = saved
	print("Recorded 402 frames")
