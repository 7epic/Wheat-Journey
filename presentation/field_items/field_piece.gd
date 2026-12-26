class_name FieldPiece
extends RigidBody2D

var spec: FieldFootprint
var uid: int = 0
var show_shapes := false

static var _synth_textures: Dictionary = {}

static func picture(shape: FieldFootprint) -> Sprite2D:
	if shape == null:
		return null
	if not shape.image_path.is_empty() and ResourceLoader.exists(shape.image_path):
		var sprite := Sprite2D.new()
		sprite.texture = load(shape.image_path) as Texture2D
		sprite.centered = false
		sprite.offset = -shape.anchor_px
		sprite.scale = Vector2.ONE * shape.sprite_scale
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		return sprite
	var tex := _get_or_build_synth_texture(shape)
	if tex == null:
		return null
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.centered = false
	sp.offset = -shape.anchor_px
	sp.scale = Vector2.ONE * shape.sprite_scale
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return sp


static func _get_or_build_synth_texture(shape: FieldFootprint) -> ImageTexture:
	var id := shape.item_id
	if _synth_textures.has(id):
		return _synth_textures[id] as ImageTexture
	var w := maxi(24, int(round(shape.visible_size.x)))
	var h := maxi(24, int(round(shape.visible_size.y)))
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5

	var base_col := Color(0.62, 0.78, 0.88, 1.0)
	var belly_col := Color(0.90, 0.94, 0.96, 1.0)
	var edge_col := Color(0.24, 0.34, 0.42, 1.0)
	var accent_col := Color(0.32, 0.48, 0.62, 1.0)
	if id == "W14":
		base_col = Color(0.84, 0.54, 0.24, 1.0)
		belly_col = Color(0.94, 0.76, 0.46, 1.0)
		edge_col = Color(0.42, 0.22, 0.10, 1.0)
		accent_col = Color(0.55, 0.26, 0.11, 1.0)
	elif id == "W15":
		base_col = Color(0.76, 0.58, 0.42, 1.0)
		belly_col = Color(0.96, 0.91, 0.76, 1.0)
		edge_col = Color(0.38, 0.26, 0.18, 1.0)
		accent_col = Color(0.42, 0.66, 0.34, 1.0)
	elif id == "W16":
		base_col = Color(0.74, 0.46, 0.22, 1.0)
		belly_col = Color(0.88, 0.66, 0.36, 1.0)
		edge_col = Color(0.36, 0.20, 0.10, 1.0)
		accent_col = Color(0.52, 0.28, 0.12, 1.0)

	for py in range(h):
		for px in range(w):
			var pt := Vector2(float(px) - cx, float(py) - cy)
			var inside := false
			for part in shape.parts:
				if Geometry2D.is_point_in_polygon(pt, part.points):
					inside = true
					break
			if not inside:
				continue
			var nx := pt.x / maxf(1.0, cx)
			var ny := pt.y / maxf(1.0, cy)
			var col := base_col
			if id == "W15":
				# 陶碗鱼汤：上半奶白汤面+葱花，下半暖陶碗
				if ny < -0.05:
					col = belly_col.lerp(Color(0.90, 0.82, 0.62, 1.0), clampf(absf(nx) * 0.5, 0.0, 1.0))
					if sin(nx * 14.0) * cos(ny * 18.0) > 0.72:
						col = accent_col
				else:
					col = base_col.lerp(edge_col, clampf((ny + 0.05) * 0.45, 0.0, 0.6))
			else:
				# 鱼形渐层：背部深色、腹部浅色、眼睛与烤纹/烟熏纹
				var t_belly := clampf((ny + 0.35) * 0.9, 0.0, 1.0)
				col = base_col.lerp(belly_col, t_belly * 0.75)
				if nx < -0.45:
					col = col.lerp(accent_col, 0.45)
				if id == "W14" and absf(sin((nx * 6.5 + ny * 2.0) * PI)) < 0.14 and nx > -0.35 and nx < 0.55:
					col = col.lerp(edge_col, 0.55)
				if id == "W16" and absf(ny) < 0.12 and nx > -0.4 and nx < 0.65:
					col = col.lerp(edge_col, 0.35)
				var eye_d := Vector2(nx - 0.58, ny + 0.14).length()
				if eye_d < 0.12:
					col = Color(0.14, 0.16, 0.18, 1.0) if eye_d < 0.07 else Color(0.96, 0.95, 0.90, 1.0)
			# 柔和手绘轮廓描边
			var near_edge := false
			for off in [Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
				var ok := false
				for part in shape.parts:
					if Geometry2D.is_point_in_polygon(pt + off, part.points):
						ok = true
						break
				if not ok:
					near_edge = true
					break
			if near_edge:
				col = col.lerp(edge_col, 0.72)
			img.set_pixel(px, py, col)

	var tex := ImageTexture.create_from_image(img)
	_synth_textures[id] = tex
	return tex


func build(shape: FieldFootprint) -> bool:
	if shape == null or shape.parts.is_empty():
		return false
	var sprite := picture(shape)
	if sprite == null:
		return false
	spec = shape
	add_child(sprite)
	sprite.show_behind_parent = true
	var total_area := 0.0
	for part in spec.parts:
		var collider := CollisionShape2D.new()
		collider.shape = part
		add_child(collider)
		total_area += _polygon_area(part.points)
	# 按轮廓面积分配合理质量，避免轻草枝与重石料等质量产生跷跷板抽搐
	mass = clampf(total_area / 3600.0, 0.35, 3.0)
	continuous_cd = RigidBody2D.CCD_MODE_DISABLED
	center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector2.ZERO
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = BagGeometry.RULES.friction
	physics_material_override.bounce = 0.06
	linear_damp = BagGeometry.RULES.linear_damping
	angular_damp = BagGeometry.RULES.angular_damping
	return true


static func _polygon_area(pts: PackedVector2Array) -> float:
	var n := pts.size()
	if n < 3:
		return 0.0
	var acc := 0.0
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		acc += a.x * b.y - b.x * a.y
	return absf(acc) * 0.5


func contains_point(point: Vector2) -> bool:
	var local := transform.affine_inverse() * point
	for part in spec.parts:
		if Geometry2D.is_point_in_polygon(local, part.points):
			return true
	return false


func _draw() -> void:
	if show_shapes:
		for part in spec.parts:
			var line := part.points
			line.append(line[0])
			draw_polyline(line, Color("94ffe4"), 1.2, true)
