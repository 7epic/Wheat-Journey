extends SceneTree
## Render + real input routing through the viewport. No save access.
const TEST_SCENE = preload("res://scenes/field_items.tscn")
var screen
var bag: FieldBag
var ctrl: PickupController
var failures := 0
var path := "res://.dsh-tmp/prop_atelier/"
var pilot := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, msg: String) -> void:
	print("OK " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(key: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(path + key + ".png") == OK, "render " + key + " " + str(image.get_size()))

func click(at: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = root.get_final_transform() * at
	ev.global_position = ev.position
	ev.button_index = button
	ev.pressed = pressed
	root.push_input(ev)

func motion(at: Vector2, down := false) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = root.get_final_transform() * at
	ev.global_position = ev.position
	if down: ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(ev)

func wait_bag() -> void:
	for i in 330:
		await physics_frame
		if not bag.busy():
			return

func find_item(id: String) -> Dictionary:
	for p in ctrl.active_pickups:
		if p.id == id:
			return p
	return {}

func aim(p: Dictionary) -> Vector2:
	var v := p.node.get_meta("field_visual") as MeshInstance3D
	return ctrl.camera.unproject_position(v.to_global(v.get_aabb().get_center()))

func _run() -> void:
	if "--bag-integration" in OS.get_cmdline_user_args():
		path = "res://.dsh-tmp/bag_integration/visit/"
	pilot = "--pilot" in OS.get_cmdline_user_args()
	if "--small" in OS.get_cmdline_user_args():
		root.size = Vector2i(1280,720)
		path += "proof_720/"
	else:
		root.size = Vector2i(1920,1080)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	screen = TEST_SCENE.instantiate()
	root.add_child(screen)
	bag = screen.bag
	ctrl = screen.world.pickup_ctrl
	await _frames(12)
	await _shot("road")
	var player: Vector3 = screen.world.player_rig.global_position
	for entry in ctrl.active_pickups:
		var point := aim(entry)
		var match_id: String = ctrl._pick_under_mouse(point, player).get("id","")
		check(match_id == entry.id, "%s centre %s hits %s" % [entry.id,point,match_id])
		check(ctrl._pick_under_mouse(point, player + Vector3(0,0,24)).get("id","") == entry.id, "no distance limit")
	check(ctrl._pick_under_mouse(Vector2(959,115),player).is_empty(), "sky miss")
	var water := find_item("W01")
	var original := aim(water)
	click(original,true)
	motion(bag.position + Vector2(64,46),true)
	click(bag.position + Vector2(64,46),false)
	screen._cancel_drag()
	check(not bag.busy() and bag.bodies.is_empty() and water.node.visible and water.node.position == water.origin, "cancel drop restores source")
	var ids := ["M02","W02","W01","P09","M01"]
	var columns := [0.22,0.22,0.78,0.45,0.55]
	for i in ids.size():
		var p := find_item(ids[i])
		if p.is_empty():
			check(false, "missing " + ids[i])
			continue
		var point := aim(p)
		click(point,true)
		check(not ctrl.dragged_pickup.is_empty() and ctrl.dragged_pickup.id == ids[i], "picked " + ids[i])
		if ctrl.dragged_pickup.is_empty():
			continue
		var end := bag.position + Vector2(bag.inner.x * columns[i],55)
		motion(point.lerp(end,0.5),true)
		await _frames(1)
		motion(end,true)
		if i == 2:
			await _frames(2)
			await _shot("transfer")
		click(end,false)
		await _frames(1)
		check(bag.busy(), "started drop")
		click(point,true)
		click(point,false)
		await wait_bag()
		check(bag.bodies.size() == i + 1 and ctrl.active_pickups.size() == 4 - i, "one transfer " + ids[i])
	await _frames(3)
	await _shot("stack")
	bag.debug_shapes(true)
	await _frames(2)
	await _shot("collision")
	bag.debug_shapes(false)
	if not bag.bodies.is_empty():
		var body := bag.bodies.back() as FieldPiece
		var vertices := body.spec.parts[0].points
		var point := body.to_global((vertices[0] + vertices[1] + vertices[2]) / 3)
		var distance: float = screen.world.camera_rig.target_distance
		var angle := body.rotation
		var pos := body.position
		click(point,true)
		check(bag.held == body, "drag visible piece")
		motion(point-Vector2(20,85),true)
		for i in 3: click(point-Vector2(20,85),true,MOUSE_BUTTON_WHEEL_UP)
		await _frames(25)
		print("MOVE ", pos, " -> ", body.position, " TURN ", angle, " -> ", body.rotation)
		check(absf(angle_difference(body.rotation,angle)) > 0.09 and body.position.distance_to(pos) > 20, "free move and rotate")
		check(is_equal_approx(screen.world.camera_rig.target_distance,distance),"no camera zoom")
		click(point-Vector2(20,85),false)
		await wait_bag()
		check(not bag.busy(), "settled after drag")
	screen.change_page(0)
	await _frames(2)
	check(ctrl.active_pickups.size() == 5, "reset no duplicates")
	if not pilot:
		for i in range(1,6):
			screen.change_page(1)
			await _frames(4)
			await _shot("group_" + str(i))
			for p in ctrl.active_pickups.duplicate():
				var sample := aim(p)
				var picked := ctrl._pick_under_mouse(sample,screen.world.player_rig.global_position)
				check(picked.get("id","") == p.id, "AIM %s %s hits %s" % [p.id, sample, picked.get("id","-")])
				if ItemsCatalog.is_tool_node(p.id):
					var before_nodes := ctrl.active_pickups.map(func(entry: Dictionary): return entry.node)
					click(sample,true)
					click(sample,false)
					await _frames(2)
					check(find_item(p.id).is_empty(), "consumed " + p.id)
					var yield_id: String = ItemsCatalog.get_tool_node(p.id).basic_yield[0].item_id
					check(not find_item(yield_id).is_empty(),"produced " + yield_id)
					await _shot("yield_" + p.id)
					var products := 0
					for drop in ctrl.active_pickups:
						if drop.node in before_nodes or drop.id != yield_id:
							continue
						products += 1
						var landed := ctrl._pick_under_mouse(aim(drop), screen.world.player_rig.global_position)
						check(landed.get("node") == drop.node, "distinct product " + yield_id)
					var rule := ItemsCatalog.get_tool_node(p.id)
					var expected: int = rule.basic_yield[0].qty if rule.adv_yield.is_empty() else rule.adv_yield[0].qty
					check(products == expected, "configured yield " + p.id)
	screen.change_page(0 if pilot else 1)
	screen.session.clock.set_paused("study",false)
	await _frames(34)
	await _shot("walking")
	check(screen.world.visual_z < -29.4, "default camera in motion")
	if not pilot:
		screen.session.clock.set_paused("study",true)
		for id in ["E09", "E11"]:
			screen.set_bag(id)
			bag = screen.bag
			await _frames(3)
			check(bag.offer("W08" if id == "E09" else "C02", bag.inner.x * 0.48), "tier test " + id)
			await wait_bag()
			check(bag.offer("M05" if id == "E09" else "T05", bag.inner.x * 0.58, -0.36), "tier mixed " + id)
			await wait_bag()
			check(bag.bodies.size() == 2 and not bag.has_penetration(), "tier stack " + id)
			await _frames(2)
			await _shot(id)
	screen.queue_free()
	await _frames(2)
	if "--main" in OS.get_cmdline_user_args():
		await _main_road()
	if "--plates" in OS.get_cmdline_user_args():
		var plate := preload("res://tools/prop_atelier/plate.gd")
		var catalog_ids := ItemsCatalog.get_all_items().keys()
		var start := 0
		for i in 3:
			var end: int = [22,49,65][i]
			var sheet := plate.page(catalog_ids.slice(start,end), ["饮食与植物","材料与工艺","装备与工具"][i], i+1)
			root.add_child(sheet)
			await _frames(2)
			await _shot("plate_%d" % (i+1))
			sheet.queue_free()
			start = end
	print("VISIT failures=", failures)
	quit(1 if failures else 0)


func _main_road() -> void:
	var game := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	# Use a disposable session and direct any automatic writes to the test directory.
	game.save_manager = SaveManager.new(path+"session.json", path+"preferences.json")
	root.add_child(game)
	game.set_physics_process(false)
	game.session.start_new_game(2297)
	for _i in 5:
		game.session.pick_childhood_choice(0)
	game.session.clock.set_time_scale(1.0)
	await _frames(116)
	game.session.clock.set_paused("capture", true)
	await _frames(3)
	await _shot("main_hud")
	ctrl = game.world.pickup_ctrl
	var p := find_item("W01")
	var hit := aim(p)
	var before: int = game.session.bag.count_item("W01")
	click(hit, true)
	click(hit, false)
	bag = game.hud.backpack_panel.plane_canvas.bag
	await wait_bag()
	check(find_item("W01").is_empty() and game.session.bag.count_item("W01") == before + 1, "real main single click")
	game.queue_free()
	await _frames(2)
