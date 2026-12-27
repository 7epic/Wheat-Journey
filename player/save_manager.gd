class_name SaveManager
extends RefCounted
## 玩家离线存档与偏好设置管理器（原子写入 .tmp + 重命名，支持测试目录注入）

const LEGACY_SAVE_PATH: String = "user://wheat_love_save.json"
const DEFAULT_SAVE_PATH: String = "user://wheat_love_save_v4.json"
const DEFAULT_PREFS_PATH: String = "user://wheat_love_prefs.json"
const DEFAULT_RECORDS_PATH: String = "user://wheat_love_records.json"
const MANUAL_SLOT_COUNT: int = 6
const MAX_ENDING_RECORDS: int = 50

var save_path: String = DEFAULT_SAVE_PATH
var prefs_path: String = DEFAULT_PREFS_PATH
var records_path: String = DEFAULT_RECORDS_PATH


func _init(p_save_path: String = DEFAULT_SAVE_PATH, p_prefs_path: String = DEFAULT_PREFS_PATH, p_records_path: String = DEFAULT_RECORDS_PATH) -> void:
	save_path = p_save_path
	prefs_path = p_prefs_path
	records_path = p_records_path


func _read_path() -> String:
	if save_path == DEFAULT_SAVE_PATH and not FileAccess.file_exists(save_path):
		return LEGACY_SAVE_PATH
	return save_path


func get_slot_path(slot_id: int) -> String:
	if slot_id <= 0:
		return save_path
	var base_dir := save_path.get_base_dir()
	return "%s/wheat_love_slot_%d.json" % [base_dir, slot_id]


func _slot_read_path(slot_id: int) -> String:
	if slot_id <= 0:
		return _read_path()
	return get_slot_path(slot_id)


func has_slot(slot_id: int) -> bool:
	return FileAccess.file_exists(_slot_read_path(slot_id))


func has_save() -> bool:
	return FileAccess.file_exists(_read_path())


func has_any_save() -> bool:
	if has_slot(0):
		return true
	for i in range(1, MANUAL_SLOT_COUNT + 1):
		if has_slot(i):
			return true
	return false


func save_to_slot(slot_id: int, session: JourneySession, reason: String = "manual") -> Dictionary:
	if session == null:
		return {"ok": false, "reason": "当前无进行中的旅程。"}
	if session.clock.has_pause_reason("drag"):
		return {"ok": false, "reason": "请先放下手中物品再存档。"}
	var target_path := get_slot_path(slot_id)
	var payload := SaveSchema.wrap_session_payload(session.to_save_dict(), reason)
	var res := _write_json_atomic(target_path, payload)
	if bool(res.get("ok", false)):
		res["slot_id"] = slot_id
	return res


func load_from_slot(slot_id: int, session: JourneySession) -> Dictionary:
	var rpath := _slot_read_path(slot_id)
	if not FileAccess.file_exists(rpath):
		return {"ok": false, "reason": "该存档位为空"}
	var read_res := _read_json(rpath)
	if not bool(read_res["ok"]):
		return read_res
	var mig := SaveSchema.migrate_and_validate(read_res["data"])
	if not bool(mig["ok"]):
		return mig
	var valid_data: Dictionary = mig["data"]
	session.from_save_dict(valid_data["session"])
	return {
		"ok": true, "reason": "", "slot_id": slot_id,
		"schema_version": int(valid_data.schema_version),
		"legacy_layout": int(read_res.data.get("schema_version", 1)) < SaveSchema.CURRENT_VERSION,
	}


func delete_slot(slot_id: int) -> void:
	var p := get_slot_path(slot_id)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	if slot_id <= 0 and save_path == DEFAULT_SAVE_PATH and FileAccess.file_exists(LEGACY_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LEGACY_SAVE_PATH))


func get_slot_summary(slot_id: int) -> Dictionary:
	var is_auto := (slot_id <= 0)
	var rpath := _slot_read_path(slot_id)
	if not FileAccess.file_exists(rpath):
		return {
			"slot_id": slot_id, "is_autosave": is_auto, "exists": false, "valid": false,
			"ended": false, "age": 0, "season": "", "player_name": "", "companion_name": "",
			"gold": 0, "location": "", "saved_at": "", "reason": "空存档位",
		}
	var read_res := _read_json(rpath)
	if not bool(read_res["ok"]):
		return {
			"slot_id": slot_id, "is_autosave": is_auto, "exists": true, "valid": false,
			"ended": false, "age": 0, "season": "", "player_name": "", "companion_name": "",
			"gold": 0, "location": "", "saved_at": "", "reason": "存档已损坏",
		}
	var mig := SaveSchema.migrate_and_validate(read_res["data"])
	if not bool(mig["ok"]):
		return {
			"slot_id": slot_id, "is_autosave": is_auto, "exists": true, "valid": false,
			"ended": false, "age": 0, "season": "", "player_name": "", "companion_name": "",
			"gold": 0, "location": "", "saved_at": "", "reason": String(mig.get("reason", "存档不兼容")),
		}
	var sess: Dictionary = mig["data"]["session"]
	var age_val := int(sess.get("age", 10))
	var phase_val := int(sess.get("phase", 0))
	var ended := (phase_val == JourneySession.Phase.ENDED)
	var seasons := ["春", "夏", "秋", "冬"]
	var fallback_season := int((maxi(age_val, 10) - 10) / 2) % 4
	var season_idx := clampi(int(sess.get("season_idx", fallback_season)), 0, 3)
	var pname := String(sess.get("player_name", "")).strip_edges()
	var comp_d: Variant = sess.get("companion", null)
	var cname := String(comp_d.get("npc_name", "")) if (comp_d is Dictionary) else ""
	var gold_val := int(sess.get("gold", 0))
	var st_type := String(sess.get("station_type", ""))
	var loc := "旅途中"
	if ended:
		loc = "已抵达终点"
	elif phase_val == JourneySession.Phase.STATION:
		loc = "沿途城镇" if st_type == "town" else "路边篝火"
	return {
		"slot_id": slot_id,
		"is_autosave": is_auto,
		"exists": true,
		"valid": true,
		"ended": ended,
		"age": age_val,
		"season": seasons[season_idx],
		"player_name": pname,
		"companion_name": cname,
		"gold": gold_val,
		"location": loc,
		"phase": phase_val,
		"saved_at": String(mig["data"].get("saved_at", "")),
		"reason": "该存档已抵达终点" if ended else "",
	}


func list_all_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append(get_slot_summary(0))
	for i in range(1, MANUAL_SLOT_COUNT + 1):
		out.append(get_slot_summary(i))
	return out


func save_session(session: JourneySession, reason: String = "autosave") -> Dictionary:
	return save_to_slot(0, session, reason)


func load_session(session: JourneySession) -> Dictionary:
	return load_from_slot(0, session)


func delete_save() -> void:
	delete_slot(0)


func get_save_summary() -> Dictionary:
	var best := get_slot_summary(0)
	if bool(best.get("valid", false)) and not bool(best.get("ended", false)):
		return best
	for i in range(1, MANUAL_SLOT_COUNT + 1):
		var s := get_slot_summary(i)
		if bool(s.get("valid", false)) and not bool(s.get("ended", false)):
			return s
	return best


func export_save_to_path(dest_abs_path: String) -> Dictionary:
	var summary: Dictionary = get_save_summary()
	var slot_id: int = int(summary.get("slot_id", 0))
	if not has_slot(slot_id):
		if has_save():
			slot_id = 0
		else:
			return {"ok": false, "reason": "当前没有可导出的存档"}
	var read_res: Dictionary = _read_json(_slot_read_path(slot_id))
	if not bool(read_res["ok"]):
		return {"ok": false, "reason": "读取现有存档失败"}
	var mig: Dictionary = SaveSchema.migrate_and_validate(read_res["data"])
	if not bool(mig["ok"]):
		return {"ok": false, "reason": "现有存档校验失败，无法导出"}
	return _write_json_atomic(dest_abs_path, mig["data"])


func import_save_from_path(src_abs_path: String) -> Dictionary:
	if not FileAccess.file_exists(src_abs_path):
		return {"ok": false, "reason": "未找到所选存档文件"}
	var read_res := _read_json(src_abs_path)
	if not bool(read_res["ok"]):
		return {"ok": false, "reason": "文件不是有效的 JSON 存档"}
	var mig := SaveSchema.migrate_and_validate(read_res["data"])
	if not bool(mig["ok"]):
		return {"ok": false, "reason": "存档格式校验未通过：" + String(mig.get("reason", ""))}
	var write_res := _write_json_atomic(save_path, mig["data"])
	if not bool(write_res["ok"]):
		return write_res
	return {"ok": true, "reason": "", "summary": get_save_summary()}


func save_preferences(prefs: Dictionary) -> Dictionary:
	var payload := {
		"auto_skip_unused_year_end": bool(prefs.get("auto_skip_unused_year_end", false)),
		"time_scale": float(prefs.get("time_scale", 1.0)),
	}
	return _write_json_atomic(prefs_path, payload)


func load_preferences() -> Dictionary:
	var defaults := {
		"auto_skip_unused_year_end": false,
		"time_scale": 1.0,
	}
	if not FileAccess.file_exists(prefs_path):
		return defaults
	var res := _read_json(prefs_path)
	if not bool(res["ok"]) or not (res["data"] is Dictionary):
		return defaults
	var d: Dictionary = res["data"]
	defaults["auto_skip_unused_year_end"] = bool(d.get("auto_skip_unused_year_end", false))
	defaults["time_scale"] = clampf(float(d.get("time_scale", 1.0)), 0.5, 4.0)
	return defaults


func load_ending_records() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(records_path):
		return out
	var res := _read_json(records_path)
	if not bool(res.get("ok", false)) or not (res.get("data") is Dictionary):
		return out
	var raw_list: Variant = (res["data"] as Dictionary).get("records", [])
	if raw_list is Array:
		for item in raw_list:
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	return out


func save_ending_record(ending_data: Dictionary, player_name: String = "") -> Dictionary:
	if ending_data.is_empty():
		return {"ok": false, "reason": "空结局记录"}
	var records := load_ending_records()
	var entry := ending_data.duplicate(true)
	var dt := Time.get_datetime_dict_from_system()
	var ts_str := "%04d-%02d-%02d %02d:%02d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
	]
	entry["record_id"] = "rec_%d_%d" % [int(Time.get_unix_time_from_system()), records.size()]
	entry["saved_at"] = ts_str
	entry["player_name"] = player_name.strip_edges()
	records.push_front(entry)
	if records.size() > MAX_ENDING_RECORDS:
		records.resize(MAX_ENDING_RECORDS)
	return _write_json_atomic(records_path, {"version": 1, "records": records})


func delete_ending_record(record_id: String) -> Dictionary:
	var records := load_ending_records()
	var filtered: Array[Dictionary] = []
	for r in records:
		if String(r.get("record_id", "")) != record_id:
			filtered.append(r)
	return _write_json_atomic(records_path, {"version": 1, "records": filtered})


func _write_json_atomic(path: String, data: Dictionary) -> Dictionary:
	var abs_path := ProjectSettings.globalize_path(path)
	var parent_dir := abs_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent_dir):
		DirAccess.make_dir_recursive_absolute(parent_dir)

	var tmp_path := path + ".tmp"
	var json_text := JSON.stringify(data, "\t")
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "reason": "无法打开临时存档文件写入：" + tmp_path}
	f.store_string(json_text)
	f.flush()
	f.close()

	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_path)
	var err := DirAccess.rename_absolute(abs_tmp, abs_path)
	if err != OK:
		return {"ok": false, "reason": "原子替换存档文件失败，错误码=%d" % err}
	return {"ok": true, "reason": ""}


func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "reason": "无法读取文件：" + path, "data": {}}
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if parsed == null:
		return {"ok": false, "reason": "JSON 解析失败：" + path, "data": {}}
	return {"ok": true, "reason": "", "data": parsed}
