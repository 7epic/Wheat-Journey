class_name BagLayout
extends RefCounted
## 同一组凸包用于同步预检、旧档迁移、存档与刚体落稳验收。
## 位置为口沿左上角起算的质心，角度为屏幕平面弧度。

const RULES := BagGeometry.RULES
static var _flat_angles: Dictionary = {}


static func pose(item: Dictionary) -> Transform2D:
	var xy: Array = item.position_px
	return Transform2D(float(item.rotation_rad), Vector2(float(xy[0]), float(xy[1])))


static func write_pose(item: Dictionary, value: Transform2D) -> void:
	item["position_px"] = [value.origin.x, value.origin.y]
	item["rotation_rad"] = value.get_rotation()


static func record(id: String, at: Transform2D) -> Dictionary:
	var shape := BagGeometry.footprint(id)
	return {"shape": shape, "at": at, "bounds": shape.bounds_at(at)}


static func overlaps(left: Dictionary, right: Dictionary) -> bool:
	if not (left.bounds as Rect2).intersects(right.bounds):
		return false
	for a: ConvexPolygonShape2D in left.shape.parts:
		for b: ConvexPolygonShape2D in right.shape.parts:
			var contacts := a.collide_and_get_contacts(left.at, b, right.at)
			for i in range(0, contacts.size(), 2):
				if contacts[i].distance_to(contacts[i + 1]) > RULES.contact_tolerance:
					return true
	return false


static func valid(bag_id: String, items: Array[Dictionary]) -> bool:
	var inside := Rect2(Vector2.ZERO, BagGeometry.bag_size(bag_id)).grow(RULES.contact_tolerance)
	var walls := BagGeometry.walls(bag_id)
	var seen: Dictionary = {}
	var settled: Array[Dictionary] = []
	for item in items:
		var uid := int(item.get("uid", 0))
		if uid <= 0 or seen.has(uid) or BagGeometry.footprint(item.item_id) == null:
			return false
		seen[uid] = true
		if not item.has("position_px") or not item.has("rotation_rad"):
			return false
		var xy: Variant = item.position_px
		if not xy is Array or xy.size() != 2:
			return false
		if not (xy[0] is int or xy[0] is float) or not (xy[1] is int or xy[1] is float):
			return false
		if not (item.rotation_rad is int or item.rotation_rad is float):
			return false
		var at := pose(item)
		if not at.is_finite():
			return false
		var body := record(item.item_id, at)
		if not inside.encloses(body.bounds):
			return false
		for wall: Rect2 in walls.slice(3):
			var rim := wall.grow(-RULES.contact_tolerance)
			if not rim.intersects(body.bounds):
				continue
			var edge := RectangleShape2D.new()
			edge.size = rim.size
			for part: ConvexPolygonShape2D in body.shape.parts:
				if part.collide(at, edge, Transform2D(0, rim.get_center())):
					return false
		for other in settled:
			if overlaps(body, other):
				return false
		settled.append(body)
	return true


# 只供无人拖拽的预检和迁移使用。从袋口向下扫过真实轮廓，用二分逼近首次接触。
# 横向候选由袋口和已放入的轮廓边沿得出，最终位置无格距约束。
static func _sweep(shape: FieldFootprint, at: Transform2D, box: Rect2, others: Array[Dictionary], floor_y: float) -> float:
	var distance := floor_y - (at.origin.y + box.end.y)
	for body in others:
		var bounds: Rect2 = body.bounds
		if bounds.position.x >= at.origin.x + box.end.x or bounds.end.x <= at.origin.x + box.position.x:
			continue
		if bounds.position.y > at.origin.y + box.end.y + distance:
			continue
		for part in shape.parts:
			for base: ConvexPolygonShape2D in body.shape.parts:
				if not part.collide_with_motion(at, Vector2.DOWN * distance, base, body.at, Vector2.ZERO):
					continue
				var low := 0.0
				var high := distance
				while high - low > 0.12:
					var mid := (high + low) * 0.5
					if part.collide_with_motion(at, Vector2.DOWN * mid, base, body.at, Vector2.ZERO):
						high = mid
					else:
						low = mid
				distance = low
				if at.origin.y + distance + box.position.y < 0:
					return -INF
	return at.origin.y + distance - 0.08


static func _flat_angle(shape: FieldFootprint) -> float:
	if not _flat_angles.has(shape.item_id):
		var best := 0.0
		var height := INF
		for i in range(-9, 10):
			var angle := deg_to_rad(i * 10.0)
			var box := shape.bounds_at(Transform2D(angle, Vector2.ZERO))
			if box.size.y < height:
				best = angle
				height = box.size.y
		_flat_angles[shape.item_id] = best
	return _flat_angles[shape.item_id]


static func find_drop(bag_id: String, existing: Array[Dictionary], id: String, preferred: float = 0.0) -> Dictionary:
	var shape := BagGeometry.footprint(id)
	if shape == null:
		return {}
	var others: Array[Dictionary] = []
	for inst in existing:
		if not inst.has("position_px") or BagGeometry.footprint(inst.item_id) == null:
			return {}
		others.append(record(inst.item_id, pose(inst)))
	var size := BagGeometry.bag_size(bag_id)
	var rim := BagGeometry.lip(bag_id) + 1.0
	var best_top := -INF
	var best: Dictionary = {}
	var angles := [preferred, _flat_angle(shape), PI * 0.5, -PI * 0.5, PI, PI * 0.25, -PI * 0.25]
	var checked := {}
	for angle: float in angles:
		if checked.has(angle):
			continue
		checked[angle] = true
		var box := shape.bounds_at(Transform2D(angle, Vector2.ZERO))
		var left := rim - box.position.x
		var right := size.x - rim - box.end.x
		if right < left or size.y < box.size.y:
			continue
		var columns: Array[float] = [left, right, (left + right) * 0.5]
		for body in others:
			var base: Rect2 = body.bounds
			for x: float in [base.end.x - box.position.x + 0.5, base.position.x - box.end.x - 0.5, base.get_center().x]:
				if x > left and x < right and not columns.has(x):
					columns.append(x)
		for x in columns:
			var at := Transform2D(angle, Vector2(x, -box.end.y - 14.0))
			at.origin.y = _sweep(shape, at, box, others, size.y)
			var top := at.origin.y + box.position.y
			if top < 0 or top <= best_top:
				continue
			best_top = top
			best = {"at": at}
			if at.origin.y + box.end.y >= size.y - 0.2:
				return best
		if not best.is_empty():
			return best
	return best
