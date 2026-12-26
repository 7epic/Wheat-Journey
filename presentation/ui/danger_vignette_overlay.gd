class_name DangerVignetteOverlay
extends ColorRect
## 玩家生存属性过低时，屏幕四周边缘泛红呼吸闪烁提醒（严格不拦截鼠标/键盘事件，支持无 Shader 回退）

const VIGNETTE_SHADER_PATH := "res://assets/shaders/ui_danger_vignette.gdshader"

var _shader_mat: ShaderMaterial = null
var _target_severity: float = 0.0
var _current_severity: float = 0.0
var _is_critical: bool = false
var _pulse_phase: float = 0.0
var _current_pulse: float = 0.0
var _manual_hold: bool = false
var _last_state: Dictionary = {}


func _ready() -> void:
	name = "DangerVignetteOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 50
	color = Color(0.75, 0.08, 0.07, 0.0)
	visible = false

	var sh := ResourceLoader.load(VIGNETTE_SHADER_PATH)
	if sh is Shader:
		_shader_mat = ShaderMaterial.new()
		_shader_mat.shader = sh
		material = _shader_mat
		color = Color(1.0, 1.0, 1.0, 1.0)


func sync_from_session(session: JourneySession) -> void:
	if session == null:
		set_danger_state({"active": false, "severity": 0.0, "is_critical": false, "low_keys": [], "worst_key": ""}, true)
		return
	var suppressed := (
		session.phase == JourneySession.Phase.CHARACTER_CREATION
		or session.phase == JourneySession.Phase.CHILDHOOD
		or session.phase == JourneySession.Phase.ENDED
		or session.clock.has_pause_reason("menu")
		or session.clock.has_pause_reason("pause_menu")
	)
	if suppressed:
		set_danger_state({"active": false, "severity": 0.0, "is_critical": false, "low_keys": [], "worst_key": ""}, true)
		return
	var state := SurvivalSystem.evaluate_danger_state(
		session.survival,
		session.zero_years,
		session.player_stats,
		session.equipment
	)
	set_danger_state(state, false)


func set_danger_state(state: Dictionary, immediate_clear: bool = false) -> void:
	_manual_hold = false
	_last_state = state.duplicate(true)
	_target_severity = clampf(float(state.get("severity", 0.0)), 0.0, 1.0) if bool(state.get("active", false)) else 0.0
	_is_critical = bool(state.get("is_critical", false))
	if immediate_clear and _target_severity <= 0.001:
		_current_severity = 0.0
		_pulse_phase = 0.0
		_current_pulse = 0.0
		visible = false
		_apply_visuals()
	elif _target_severity > 0.001:
		visible = true


func force_visual_sample(severity: float, pulse_val: float, critical: bool = false) -> void:
	## 供实机视觉验收或测试精确锁定某一闪烁相位
	_manual_hold = true
	_target_severity = clampf(severity, 0.0, 1.0)
	_current_severity = _target_severity
	_is_critical = critical
	_current_pulse = clampf(pulse_val, 0.0, 1.0)
	visible = _current_severity > 0.001
	_apply_visuals()


func get_current_severity() -> float:
	return _current_severity


func get_target_severity() -> float:
	return _target_severity


func get_current_pulse() -> float:
	return _current_pulse


func get_last_danger_state() -> Dictionary:
	return _last_state


func _process(delta: float) -> void:
	if _manual_hold:
		return
	if _target_severity <= 0.001 and _current_severity <= 0.002:
		if visible:
			_current_severity = 0.0
			_current_pulse = 0.0
			visible = false
			_apply_visuals()
		return

	var blend_speed := 2.4 if _target_severity > _current_severity else 2.2
	_current_severity = move_toward(_current_severity, _target_severity, delta * blend_speed)

	# 舒缓柔和的呼吸节律：轻度低值约 3.0 秒/次（0.33 Hz），危急/归零态约 1.8 秒/次（0.55 Hz）
	var freq_hz := lerpf(0.32, 0.54, _current_severity)
	if _is_critical:
		freq_hz = maxf(freq_hz, 0.48)
	_pulse_phase = fmod(_pulse_phase + delta * freq_hz * TAU, TAU)
	var base_wave := 0.5 + 0.5 * sin(_pulse_phase)
	# 平滑正弦呼吸曲线（轻微柔和缓入缓出，不再高频急闪）
	_current_pulse = smoothstep(0.0, 1.0, base_wave)

	visible = _current_severity > 0.002
	_apply_visuals()


func _apply_visuals() -> void:
	var intensity: float = clampf(_current_severity * 0.78 + 0.14 * minf(_current_severity * 4.0, 1.0), 0.0, 0.82)
	var reach: float = lerpf(0.095, 0.165, _current_severity)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("intensity", intensity)
		_shader_mat.set_shader_parameter("pulse", _current_pulse)
		_shader_mat.set_shader_parameter("edge_reach", reach)
	else:
		# 无 Shader 回退：边缘警示色（保持低透明度避免遮挡）
		color = Color(0.75, 0.08, 0.07, intensity * lerpf(0.08, 0.18, _current_pulse))
