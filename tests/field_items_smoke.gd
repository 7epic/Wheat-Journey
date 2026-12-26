extends SceneTree
## No player session or filesystem writes. Run with --headless --fixed-fps 60.
const FIVE := ["W01", "W02", "M01", "M02", "P09"]
var failures := 0
var checks := 0
var pilot := false
var accepted := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _settle(bag: FieldBag) -> void:
	for tick in 326:
		await physics_frame
		if not bag.busy():
			return
	check(false, "settle timeout")


func _new_bag(id: String) -> FieldBag:
	var bag := FieldBag.new()
	root.add_child(bag)
	check(bag.setup(id), "bag " + id)
	bag.committed.connect(func(_id: String): accepted += 1)
	return bag


func _run() -> void:
	pilot = "--pilot" in OS.get_cmdline_user_args()
	var entries := FieldArt.BOOK.entries
	var ids := FIVE if pilot else ItemsCatalog.get_all_items().keys()
	var worlds := FIVE.duplicate()
	if not pilot:
		worlds.clear()
		for group in ["food_drink", "plant", "material", "paper", "tool_node"]:
			for row in ItemsCatalog.get_drop_pool(group):
				worlds.append(row.id)
		worlds.append("M06")
		check(worlds.size() == 30 and ids.size() == 65 and entries.size() == 68, "catalog coverage")
	var registry := AssetRegistry.new()
	for id in worlds:
		var obj := registry.instantiate_pickup(id)
		check(obj.has_meta("field_visual"), "painted mesh " + id)
		if obj.has_meta("field_visual"):
			var visual: MeshInstance3D = obj.get_meta("field_visual")
			var mat := visual.get_active_material(0) as StandardMaterial3D
			check(mat != null and mat.albedo_texture != null and mat.vertex_color_use_as_albedo, "color and texture " + id)
			check(absf(visual.get_aabb().position.y) < 0.004, "ground " + id)
		obj.free()
	check(FieldArt.footprint("NODE_W") == null and FieldArt.footprint("?") == null, "no fake inventory IDs")
	for id in ids:
		var spec := FieldArt.footprint(id)
		check(spec != null and spec.item_id == id and spec.parts.size() > 0, "shape " + id)
		if spec == null:
			continue
		var icon := load(spec.image_path) as Texture2D
		check(icon != null and icon.get_image().detect_alpha() != Image.ALPHA_NONE, "transparent " + id)
		var span := ItemsCatalog.get_item_size_cm(id)
		check(absf(maxf(spec.visible_size.x, spec.visible_size.y) - span[span.max_axis_index()] * BagGeometry.RULES.pixels_per_cm) < 0.1, "scale " + id)
		check(not entries[id].has("scene_path") or id in worlds, "no added spawns " + id)
		var bag := _new_bag("E09")
		await physics_frame
		check(bag.offer(id, 150, 0.16), "offer " + id)
		check(not bag.offer(id, 145), "no double offer " + id)
		await _settle(bag)
		check(bag.bodies.size() == 1 and _inside(bag), "single drop " + id)
		if not bag.bodies.is_empty():
			var piece := bag.bodies[0]
			var box := piece.spec.bounds_at(piece.transform)
			check(box.end.y > bag.inner.y - 3.0, "gravity " + id)
		bag.free()
	for id in ["E09","E10","E11"]:
		await _exercise(id)
	if not pilot:
		await _holes_and_capacity()
	print("FIELD_ART | checks=", checks, " failed=", failures, " icons=", ids.size(), " world=", worlds.size())
	quit(1 if failures else 0)


func _inside(bag: FieldBag) -> bool:
	for body in bag.bodies:
		if not Rect2(Vector2.ZERO, bag.inner).grow(1.6).encloses(body.spec.bounds_at(body.transform)):
			return false
	return true


func _exercise(id: String) -> void:
	var bag := _new_bag(id)
	await physics_frame
	bag.toggle_lid()
	check(not bag.offer("W01", 120), "closed")
	bag.toggle_lid()
	check(not bag.offer("NODE_C", 0), "reject node")
	var before := accepted
	var slot := 0
	var stack := ["M02","W02","W01","P09","M01"]
	var columns := [0.22, 0.22, 0.78, 0.45, 0.55]
	for key: String in stack:
		check(bag.offer(key, bag.inner.x * columns[slot]), "stack offer " + key)
		await _settle(bag)
		check(_inside(bag), "no leaks " + key)
		check(not bag.has_penetration(), "no interpenetration " + key)
		slot += 1
	print("STACK ", id, " ", bag.bodies.map(func(b: FieldPiece): return [b.spec.item_id,b.position,snappedf(b.rotation,0.01)]))
	check(accepted - before == bag.bodies.size(), "exactly once")
	check(bag.bodies.size() >= (4 if id == "E09" else 5), "stack size " + id)
	var above := false
	var poses := []
	for piece in bag.bodies:
		above = above or piece.spec.bounds_at(piece.transform).end.y < bag.inner.y - 10
		poses.append(piece.transform)
	check(above, "resting on another piece " + id)
	for _frame in 45:
		await physics_frame
	for i in bag.bodies.size():
		check(bag.bodies[i].transform.is_equal_approx(poses[i]), "at rest " + id)
	if bag.bodies.size() > 0:
		var top := bag.bodies.back() as FieldPiece
		var hull := top.spec.parts[0].points
		var hit := top.transform * ((hull[0] + hull[1] + hull[2]) / 3.0)
		check(bag.grab(hit), "select visible part")
		bag.drag(Vector2(-1000, bag.inner.y * 0.6))
		bag.turn(0.47)
		for tick in 27:
			await physics_frame
		bag.cancel()
		await physics_frame
		await physics_frame
		check(_inside(bag) and not bag.busy(), "cancel fast drag")
		for i in bag.bodies.size():
			check(bag.bodies[i].position.distance_to(poses[i].origin) < 1.5, "snapshot " + id)
	bag.free()


func _holes_and_capacity() -> void:
	var ring := FieldPiece.new()
	check(ring.build(FieldArt.footprint("C02")), "wreath")
	check(not ring.contains_point(Vector2.ZERO), "open centre of wreath")
	ring.free()
	for id in ["C04", "C09", "W01"]:
		var piece := FieldPiece.new()
		piece.build(FieldArt.footprint(id))
		var pixel: Vector2 = {"C04": Vector2(241,110),"C09": Vector2(406,260),"W01": Vector2(372,174)}[id]
		check(not piece.contains_point((pixel - piece.spec.anchor_px) * piece.spec.sprite_scale), "open handle " + id)
		piece.free()
	var bag := _new_bag("E09")
	await physics_frame
	check(bag.offer("E11", 150), "bulky first drop")
	await _settle(bag)
	check(bag.bodies.size() == 1, "first fits")
	var initial := bag.bodies[0].transform
	var start := accepted
	check(bag.offer("E11", 150), "second uses real solver")
	await _settle(bag)
	check(accepted == start and bag.bodies.size() == 1 and bag.bodies[0].transform.is_equal_approx(initial), "overfull rollback")
	check(bag.offer("W01", 100), "can retry")
	bag.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(bag.bodies.size() == 1 and not bag.busy(), "focus loss rollback")
	bag.free()
