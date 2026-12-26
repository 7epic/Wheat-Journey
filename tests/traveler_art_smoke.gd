extends SceneTree
## Godot 4.7.2 --headless --path . --script res://tests/traveler_art_smoke.gd
## 直接使用生产资源和动画播放器，不载入玩家档案。

const DT := 1.0 / 60.0
var failures := 0
var registry: AssetRegistry


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, note: String) -> void:
	if not ok:
		failures += 1
		push_error(note)


func actor(body: int, index: int, age: int = 24) -> CharacterRigView:
	var view := CharacterRigView.new()
	root.add_child(view)
	view.set_process(false)
	var app := {"gender": int(body >= 3), "body_type": body, "face_id": index,
		"hair_id": index % 10, "outfit_id": index}
	view.build_from_appearance(registry, app, age, false)
	check(view.uses_p2_modular and view.anim_player != null, "modular body %d" % body)
	view.anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return view


func sample(c: CharacterRigView, clip: String, proportion: float) -> void:
	var anim := c.anim_player
	anim.play(clip, 0.0)
	anim.seek(anim.get_animation(clip).length * proportion, true)
	anim.advance(0.0)
	c._process(0.0)


func weight(mesh: MeshInstance3D, key: String) -> float:
	var i := mesh.find_blend_shape_by_name(key)
	return mesh.get_blend_shape_value(i) if i >= 0 else -1.0


func joint(c: CharacterRigView, bone: String) -> Transform3D:
	return c._skeleton.get_bone_global_pose(c._skeleton.find_bone(bone))


func verify_poses(c: CharacterRigView) -> void:
	check(c._skeleton.get_bone_count() == 73, "skeleton compatibility")
	check(c.anim_player.get_animation_list().size() >= 21, "clips missing")
	sample(c, "SitBack_Rest", 0.5)
	check(absf(joint(c, "Hips").origin.y - 0.512) < 0.005, "bench seat")
	check(weight(c._outfit_mesh, "sit") > 0.99, "bench drape")
	sample(c, "SitGround_Rest", 0.5)
	check(absf(joint(c, "Hips").origin.y - 0.102) < 0.005, "ground seat")
	check(weight(c._outfit_mesh, "ground") > 0.99 and weight(c._outfit_mesh, "sit") == 0.0, "ground drape")
	for side in ["L", "R"]:
		sample(c, "Pickup_" + side, 0.295)
		check(weight(c._outfit_mesh, "crouch") > 0.99, "crouch fold")
		var height := c.get_hand_world_pos(side == "R").y
		check(height > 0.1 and height < 0.34, "pickup palm %s %s" % [side, height])
	sample(c, "Hug_A", 0.5)
	check(weight(c._face_mesh, "blink") > 0.95, "eyes closed during hug")
	sample(c, "Idle", 0.0)
	check(weight(c._face_mesh, "blink") < 0.01, "eyes reopen")
	for key in ["ground", "sit", "crouch", "stride_L", "stride_R", "reach"]:
		check(weight(c._outfit_mesh, key) == 0.0, "stuck fold " + key)
	for right in [true, false]:
		c.animate_walk_locked(true, 1.16)
		c.play_one_shot("Chat_Talk", 0.0)
		c.face_chat_partner(right)
		var min_knee := 10.0
		var max_knee := -10.0
		var voice := 0.0
		for i in 65:
			c.anim_player.advance(DT)
			c._process(DT)
			var z := joint(c, "Shin.R").origin.z
			min_knee = minf(z, min_knee)
			max_knee = maxf(z, max_knee)
			voice = maxf(voice, weight(c._face_mesh, "speak"))
			if i == 39:
				var forward := joint(c, "Head").basis * Vector3.FORWARD
				check(forward.x * (1.0 if right else -1.0) > 0.43, "face toward companion")
		check(max_knee - min_knee > 0.17, "legs must move during chat")
		check(voice > 0.3, "speech must animate the mouth")
		c.clear_one_shot()
		c.animate_walk_locked(false, 0.0)
		c.anim_player.advance(0.3)
		c._process(0.3)
		check(weight(c._face_mesh, "speak") == 0.0 and not c._motion.walking_gesture, "speech reset")
	check(c.play_one_shot("Missing_Clip") == 0.0 and not c.is_playing_one_shot(), "missing clip must not block walking")


func run() -> void:
	registry = AssetRegistry.new()
	check(registry.traveler_shader != null, "missing shader")
	for i in 20:
		var body := i % 3 + (3 if i >= 10 else 0)
		var c := actor(body, i)
		for mesh in [c._hair_mesh, c._outfit_mesh, c._face_mesh]:
			check(mesh != null and mesh.mesh != null, "missing mesh %d" % i)
			var material := mesh.get_active_material(0) as ShaderMaterial
			check(material != null and material.shader == registry.traveler_shader, "lost paint %d" % i)
		check(c._shader_mats.has("Mat_Coat") and c._shader_mats.has("Mat_Pants"), "separate cloth dyes")
		if i in [0, 1, 2, 10, 11, 12]:
			verify_poses(c)
		if i == 0:
			c.apply_equipment_visuals({"pants":{"item_id":"E06","durability":1}})
			var coat := c._shader_mats["Mat_Coat"][0] as ShaderMaterial
			var pants := c._shader_mats["Mat_Pants"][0] as ShaderMaterial
			check(coat.get_shader_parameter("albedo_tint") != pants.get_shader_parameter("albedo_tint"), "separate dye update")
			c.apply_equipment_visuals({})
			check(pants.get_shader_parameter("albedo_tint") == Color.WHITE, "restore painted cloth")
			for age in [12, 24, 40, 70, 24]:
				c.apply_age(age)
				sample(c, "Idle", 0.32)
				check(joint(c, "Head").is_finite(), "age pose %d" % age)
				check((weight(c._face_mesh, "age_elder") > 0.5) == (age >= 50), "age reset")
		c.queue_free()
		await process_frame
	var extreme := actor(50, 99)
	check(extreme._body_type == 5, "clamp invalid body")
	extreme.queue_free()
	registry.traveler_shader = null
	var legacy := actor(1, 0)
	check(not legacy.anim_player.has_animation("SitGround_Rest"), "disabled shader uses original GLB")
	sample(legacy, "Walk", 0.2)
	legacy.queue_free()
	await process_frame
	print("Traveler art | 6 bodies, 20 faces, 20 hair, 20 outfits | errors ", failures)
	quit(1 if failures else 0)
