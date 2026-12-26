class_name SimulationClock
extends RefCounted
## 固定步长模拟时钟：明确暂停作用域与倍速，互不错杀

const FIXED_DT: float = 1.0 / 60.0
const MAX_STEPS_PER_FRAME: int = 8

var time_scale: float = 1.0
var _accumulator: float = 0.0
var _pause_reasons: Dictionary = {} # { reason_key: true }


func set_paused(reason: String, paused: bool) -> void:
	if paused:
		_pause_reasons[reason] = true
	else:
		_pause_reasons.erase(reason)


func is_paused() -> bool:
	return not _pause_reasons.is_empty()


func has_pause_reason(reason: String) -> bool:
	return _pause_reasons.has(reason)


func get_pause_reasons() -> PackedStringArray:
	var out := PackedStringArray()
	for k in _pause_reasons.keys():
		out.append(str(k))
	return out


func set_time_scale(scale: float) -> void:
	time_scale = clampf(scale, 0.5, 4.0)


func reset() -> void:
	_accumulator = 0.0
	_pause_reasons.clear()
	time_scale = 1.0


## 返回本帧需要推进的固定步数（暂停时返回 0 且不累积残差）
func consume_steps(raw_delta: float) -> int:
	if is_paused() or raw_delta <= 0.0:
		return 0
	_accumulator += raw_delta * time_scale
	var steps := 0
	while _accumulator >= FIXED_DT and steps < MAX_STEPS_PER_FRAME:
		_accumulator -= FIXED_DT
		steps += 1
	if steps == MAX_STEPS_PER_FRAME:
		_accumulator = minf(_accumulator, FIXED_DT)
	return steps


func advance(raw_delta: float) -> float:
	if is_paused() or raw_delta <= 0.0:
		return 0.0
	return raw_delta * time_scale
