class_name FieldFootprint
extends Resource
## 坐标原点为图上质心。顶点已按背包逻辑像素缩放，不能再乘 sprite_scale。

@export var item_id: String
@export_file("*.png") var image_path: String
@export var anchor_px: Vector2
@export var visible_size: Vector2
@export var sprite_scale: float
@export var parts: Array[ConvexPolygonShape2D] = []

func bounds_at(pose: Transform2D) -> Rect2:
	var bounds := Rect2(pose * parts[0].points[0], Vector2.ZERO)
	for part in parts:
		for point in part.points:
			bounds = bounds.expand(pose * point)
	return bounds
