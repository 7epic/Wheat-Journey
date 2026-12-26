extends RefCounted
## Catalogue proof only. Never part of the physics container.
const INK := Color("36271d")
const GOLD := Color("a35a27")
const PAPER := Color("f3e6c9")
const SHADE := Color("e6d2a9")

static func _label(host: Control, at: Vector2, width: float, value: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = align
	label.position = at
	label.size.x = width
	UiThemeHelper.style_label(label, size, color)
	host.add_child(label)


static func page(ids: Array, title: String, number: int) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = PAPER
	bg.size = Vector2(1920,1080)
	var head := ColorRect.new()
	head.color = Color("264a42")
	head.size = Vector2(1920,106)
	bg.add_child(head)
	_label(head, Vector2(71,21), 800, "麦穗与爱情    /    " + title, 39, PAPER)
	_label(head, Vector2(1158,34), 690, "随行物图录     ·     0%d  /  03" % number, 24, Color("ffda94"), HORIZONTAL_ALIGNMENT_RIGHT)
	var cols := 8 if ids.size() <= 24 else 9
	var rows := 2 if ids.size() <= 16 else 3
	var width := 1820.0 / cols
	var height := 925.0 / rows
	for i in ids.size():
		var key: String = ids[i]
		var x := 50.0 + (i % cols) * width
		var y := 127.0 + floorf(float(i) / cols) * height
		var spec := FieldArt.footprint(key)
		var sprite := Sprite2D.new()
		sprite.texture = load(spec.image_path)
		var extent := maxf(spec.visible_size.x, spec.visible_size.y)
		var target := (118.0 + extent * 0.232) * (1.16 if rows == 2 else 1.0)
		sprite.scale = Vector2.ONE * spec.sprite_scale * target / extent
		sprite.position = Vector2(x+width/2, y+height*.407)
		bg.add_child(sprite)
		_label(bg, Vector2(x, y+height*.751), width, ItemsCatalog.get_item_name(key), 21, INK, HORIZONTAL_ALIGNMENT_CENTER)
		_label(bg, Vector2(x, y+height*.751+34), width, key, 18, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
		if i >= cols:
			var rule := ColorRect.new()
			rule.position = Vector2(x+12,y+5)
			rule.size = Vector2(width-24,2)
			rule.color = SHADE
			bg.add_child(rule)
	return bg
