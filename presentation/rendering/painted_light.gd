extends CanvasLayer
## 复用相机上的铅笔材质，天光通过深度测试。透明溪流合成后再统一调色。
const PRESET := "res://presentation/rendering/painted_light.tres"
const SKY_SHADER := "res://presentation/rendering/sky_paint.gdshader"

var _paint: ShaderMaterial
var _sky: ShaderMaterial
var _pencil: ShaderMaterial


func setup(road: RoadStreamer) -> void:
	name = "PaintedLight"
	layer = -10
	hide()
	if road == null or not ResourceLoader.exists(PRESET):
		return
	var preset := load(PRESET) as ShaderMaterial
	if preset == null or preset.shader == null or preset.get_shader_parameter("strength") == 0.0:
		return
	_paint = preset.duplicate() as ShaderMaterial
	var surface := ColorRect.new()
	surface.name = "WorldColor"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.material = _paint
	add_child(surface)

	_pencil = road.pencil_post_mat
	var pigment := road.registry.tex_impasto_brush if road.registry != null else null
	if _pencil != null and _pencil.next_pass == null and pigment != null and ResourceLoader.exists(SKY_SHADER):
		_sky = ShaderMaterial.new()
		_sky.shader = load(SKY_SHADER)
		_sky.render_priority = _pencil.render_priority + 1
		_sky.set_shader_parameter("pigment", pigment)
		_sky.set_shader_parameter("brushwork", _paint.get_shader_parameter("brushwork"))
		_sky.set_shader_parameter("intensity", float(_paint.get_shader_parameter("strength")) * float(_paint.get_shader_parameter("skylight")))
	# TrailWorld 在挂载完成后调用 reset_world，首次日照和后续换季走同一入口。
	road.lighting_applied.connect(_set_light)
	set_enabled(true)


func _set_light(season: int, sun_direction: Vector3, twilight: float) -> void:
	_paint.set_shader_parameter("winter", season == 3)
	if _sky != null:
		_sky.set_shader_parameter("winter", season == 3)
		_sky.set_shader_parameter("sun_direction", sun_direction)
		_sky.set_shader_parameter("twilight", twilight)


func set_enabled(enabled: bool) -> void:
	visible = enabled and _paint != null
	if _sky != null:
		_pencil.next_pass = _sky if visible else null


func _exit_tree() -> void:
	set_enabled(false)
