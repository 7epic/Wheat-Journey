extends SceneTree
## 存档兼容、旧物资与三维布局迁移、倍速偏好保留与损坏拒绝自测

var _passed: int = 0
var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] ", msg)


func _init() -> void:
	var save_path := "res://.dsh-tmp/bag_integration/test_save.json"
	var prefs_path := "res://.dsh-tmp/bag_integration/test_prefs.json"
	var mgr := SaveManager.new(save_path, prefs_path)
	mgr.delete_save()

	# 1. v4 完整往返（含物理背包耐久、pickup_spawn_timer、departed_ids、zero_years 与倍速保留）
	var s1 := JourneySession.new()
	s1.start_new_game(777)
	for _i in range(5):
		s1.pick_childhood_choice(0)
	s1.gold = 37
	s1.pickup_spawn_timer = 1.75
	s1.zero_years["thirst"] = 1
	s1.departed_ids.append("npc_old_1")
	s1.consecutive_campfire_misses = 2
	s1.confession_rejected_this_year = true
	s1.pending_road_event_this_year = true
	s1.bag.try_add_item("E07", 5)
	var sv_res := mgr.save_session(s1, "test_v4")
	_assert(bool(sv_res["ok"]), "v4 存档应成功写入")

	var s2 := JourneySession.new()
	s2.clock.set_time_scale(2.0)
	var ld_res := mgr.load_session(s2)
	_assert(bool(ld_res["ok"]), "v4 读档应成功")
	_assert(s2.is_loaded_from_save, "读档后 is_loaded_from_save 必须为 true（防止 SL 刷物资）")
	_assert(is_equal_approx(s2.clock.time_scale, 2.0), "读档不得重置玩家倍速偏好")
	_assert(s2.gold == 37, "金币应准确恢复")
	_assert(is_equal_approx(s2.pickup_spawn_timer, 1.75), "pickup_spawn_timer 应准确恢复")
	_assert(int(s2.zero_years.get("thirst", 0)) == 1, "zero_years 应准确恢复")
	_assert(s2.departed_ids.has("npc_old_1"), "departed_ids 应准确恢复")
	_assert(s2.consecutive_campfire_misses == 2, "V1.3 consecutive_campfire_misses 应准确恢复")
	_assert(s2.confession_rejected_this_year, "V1.3 confession_rejected_this_year 应准确恢复")
	_assert(s2.pending_road_event_this_year, "V1.3 pending_road_event_this_year 应准确恢复")
	var inst := s2.bag.find_first_instance("E07")
	_assert(not inst.is_empty() and int(inst.get("durability", -1)) == 5, "物理背包物品实例与精确耐久应准确恢复")

	# 2. v1 旧存档迁移 -> v4
	var v1_raw := {
		"schema_version": 1,
		"age": 18,
		"phase": 1,
		"gold": 12,
		"stats": {"knowledge": 45, "vitality": 40, "pragmatism": 35, "talent": 30, "appearance": 28, "kindness": 50},
		"inventory": {"water": 2, "bread": 1},
		"companion": {"id": "npc_legacy", "npc_name": "旧旅伴", "age": 19, "stats": {"knowledge": 50, "morality": 80}},
	}
	var mig1 := SaveSchema.migrate_and_validate(v1_raw)
	_assert(bool(mig1["ok"]) and int(mig1["data"]["schema_version"]) == SaveSchema.CURRENT_VERSION, "v1 存档应无损迁移至当前版本")
	var s3 := JourneySession.new()
	s3.from_save_dict(mig1["data"]["session"])
	_assert(s3.age == 18 and s3.gold == 12, "v1 迁移后年龄与金币应正确")
	_assert(s3.bag.count_item("W01") == 2 and s3.bag.count_item("W04") == 1, "v1 旧物资应映射到 V1.2 物理背包")
	_assert(s3.companion != null and not s3.companion.stats.has("morality"), "迁移旧 NPC 时必须剔除 morality 字段")

	var old := SaveSchema.wrap_session_payload(s1.to_save_dict())
	old.schema_version = 3
	old.session.schema_version = 3
	old.session.bag.erase("layout_version")
	var shoe: Dictionary = old.session.bag.instances[0]
	shoe.erase("position_px")
	shoe.erase("rotation_rad")
	shoe["pos_cm"] = [0, 0, 1]
	shoe["size_cm"] = [20, 8, 16]
	var migrated := SaveSchema.migrate_and_validate(old)
	_assert(migrated.ok and migrated.data.schema_version == 4 and not shoe.has("position_px"), "v3 只读迁移")
	var new_shoe: Dictionary = migrated.data.session.bag.instances[0]
	_assert(new_shoe.uid == shoe.uid and new_shoe.durability == 5 and new_shoe.has("position_px") and not new_shoe.has("pos_cm"), "保留编号耐久并使用二维姿态")
	new_shoe.position_px = [-999, 0]
	_assert(not SaveSchema.migrate_and_validate(migrated.data).ok, "拒绝越界布局")
	new_shoe.position_px = [null, "bad"]
	_assert(not SaveSchema.migrate_and_validate(migrated.data).ok, "拒绝损坏的姿态")

	# 3. 未来版本拒绝
	var future_mig := SaveSchema.migrate_and_validate({"schema_version": 99, "session": {"age": 10, "phase": 1}})
	_assert(not bool(future_mig["ok"]), "高于当前版本的存档应被安全拒绝")

	# 4. 偏好持久化
	mgr.save_preferences({"time_scale": 2.0})
	var prefs := mgr.load_preferences()
	_assert(is_equal_approx(float(prefs.get("time_scale", 1.0)), 2.0), "倍速偏好应持久保存")

	mgr.delete_save()
	print("[SAVE_COMPAT_V4] passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
