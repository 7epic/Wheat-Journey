class_name BagGeometry
extends RefCounted
## 物理及画面共同读取的袋内逻辑像素与质心。每个 ID 只加载一次凸包资源。
const BOOK: AssetManifest = preload("res://data/field_art.tres")
const RULES: BagPhysicsConfig = preload("res://data/bag_physics.tres")
static var _shapes: Dictionary = {}


static func footprint(id: String) -> FieldFootprint:
	if _shapes.has(id):
		return _shapes[id]
	var path := str(BOOK.get_entry(id).get("body_path", ""))
	if not path.is_empty() and ResourceLoader.exists(path):
		var loaded := load(path) as FieldFootprint
		if loaded != null and loaded.item_id == id and not loaded.parts.is_empty():
			var shape := _fit_footprint_to_v112(loaded, id)
			_shapes[id] = shape
			return shape
	var synth := _build_footprint_from_catalog(id)
	if synth != null:
		_shapes[id] = synth
		return synth
	return null


static func _fit_footprint_to_v112(source: FieldFootprint, id: String) -> FieldFootprint:
	if not ItemsCatalog.has_item(id):
		return source
	var target_bu := ItemsCatalog.get_item_size_bu(id)
	var cur_box := source.bounds_at(Transform2D.IDENTITY)
	if cur_box.size.x <= 1.0 or cur_box.size.y <= 1.0:
		return source
	var cur_max := maxf(cur_box.size.x, cur_box.size.y)
	var tgt_max := maxf(target_bu.x, target_bu.y)
	var ratio := tgt_max / cur_max
	if absf(ratio - 1.0) <= 0.08:
		return source
	var dup := FieldFootprint.new()
	dup.item_id = source.item_id
	dup.image_path = source.image_path
	dup.anchor_px = source.anchor_px
	dup.visible_size = source.visible_size * ratio
	dup.sprite_scale = source.sprite_scale * ratio
	var scaled_parts: Array[ConvexPolygonShape2D] = []
	for part in source.parts:
		var cp := ConvexPolygonShape2D.new()
		var pts := PackedVector2Array()
		for pt in part.points:
			pts.append(pt * ratio)
		cp.points = pts
		scaled_parts.append(cp)
	dup.parts = scaled_parts
	return dup


static func _build_footprint_from_catalog(id: String) -> FieldFootprint:
	if not ItemsCatalog.has_item(id):
		return null
	var sz := ItemsCatalog.get_item_size_bu(id)
	var poly_norm := ItemsCatalog.get_item_poly_norm(id)
	var fp := FieldFootprint.new()
	fp.item_id = id
	fp.image_path = ""
	fp.visible_size = sz
	fp.anchor_px = sz * 0.5
	fp.sprite_scale = 1.0
	var out_parts: Array[ConvexPolygonShape2D] = []
	if not poly_norm.is_empty():
		for part in poly_norm:
			if part is Array and part.size() >= 3:
				var pts := PackedVector2Array()
				for p in part:
					if p is Array and p.size() >= 2:
						pts.append(Vector2(float(p[0]) * sz.x, float(p[1]) * sz.y))
				if pts.size() >= 3:
					var cp := ConvexPolygonShape2D.new()
					cp.points = pts
					out_parts.append(cp)
	if out_parts.is_empty():
		var hw := sz.x * 0.48
		var hh := sz.y * 0.48
		var cp := ConvexPolygonShape2D.new()
		cp.points = PackedVector2Array([
			Vector2(-hw, -hh), Vector2(hw, -hh), Vector2(hw, hh), Vector2(-hw, hh)
		])
		out_parts.append(cp)
	fp.parts = out_parts
	return fp


static func bag_size(id: String) -> Vector2:
	var cm := ItemsCatalog.get_bag_inner_cm(id)
	return Vector2(cm.x, cm.y) * RULES.pixels_per_cm


static func lip(id: String) -> float:
	var spec := ItemsCatalog.get_bag_spec(id)
	var mouth := float(spec.get("mouth_x_cm", spec.get("inner_x_cm", 35.0))) * RULES.pixels_per_cm
	return maxf(0, (bag_size(id).x - mouth) * 0.5)


static func walls(id: String) -> Array[Rect2]:
	var s := bag_size(id)
	var rim := lip(id)
	return [
		Rect2(-24, 0, 24, s.y + 24), Rect2(s.x, 0, 24, s.y + 24),
		Rect2(0, s.y, s.x, 24),
		Rect2(-24, -10, 24 + rim, 25), Rect2(s.x - rim, -10, 24 + rim, 25)
	]
