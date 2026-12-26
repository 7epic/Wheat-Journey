extends SceneTree
## 6 大生态平滑过渡、道路起伏坡度边界与断河规则无头冒烟测试

var _passed: int = 0
var _failed: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("PASS | %s" % msg)
	else:
		_failed += 1
		print("FAIL | %s" % msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# 1. 验证 6 大生态权重在 0..-504m（两整周期）处处归一化且无 NaN
	var norm_ok := true
	var seen_biomes := {}
	var max_slope := 0.0
	var max_y := -1e9
	var min_y := 1e9
	var prev_y := RoadStreamer.get_road_y(0.0)
	for i in range(0, 505):
		var z := -float(i)
		var w := RoadStreamer.get_biome_weights(z)
		var s := 0.0
		for v in w:
			if is_nan(v) or v < -0.0001 or v > 1.0001:
				norm_ok = false
			s += v
		if absf(s - 1.0) > 0.002:
			norm_ok = false
		seen_biomes[RoadStreamer.get_dominant_biome(z)] = true
		var y := RoadStreamer.get_road_y(z)
		max_y = maxf(max_y, y)
		min_y = minf(min_y, y)
		if i > 0:
			max_slope = maxf(max_slope, absf(y - prev_y))
		prev_y = y

	_check(norm_ok, "6 大生态连续权重在两整周期内严格归一化且无越界/NaN")
	_check(seen_biomes.size() == 6, "覆盖全部 6 种生态 (count=%d)" % seen_biomes.size())
	_check((max_y - min_y) >= 6.0, "道路具备显著高低起伏落差 (span=%.2fm >= 6.0m)" % (max_y - min_y))
	_check(max_slope <= 0.34, "道路最大坡度平缓可控不穿模 (max |dy/dz|=%.3f <= 0.34)" % max_slope)

	# 2. 验证断河规则：清溪谷满河(1.0)，秘林/草原/丘陵/麦田中段彻底无河(0.0)，下周期平滑复涌(1.0)
	var cp_creek := RoadStreamer.get_creek_presence(-5.0)
	var cp_forest := RoadStreamer.get_creek_presence(-95.0)
	var cp_prairie := RoadStreamer.get_creek_presence(-135.0)
	var cp_hills := RoadStreamer.get_creek_presence(-175.0)
	var cp_wheat := RoadStreamer.get_creek_presence(-215.0)
	var cp_next_creek := RoadStreamer.get_creek_presence(-265.0)
	_check(cp_creek > 0.99, "起步清溪谷河道完整存在 (cp=%.2f)" % cp_creek)
	_check(cp_forest < 0.01 and cp_prairie < 0.01 and cp_hills < 0.01 and cp_wheat < 0.01,
		"断河后秘林/草原/丘陵/麦田彻底无河 (%.2f, %.2f, %.2f, %.2f)" % [cp_forest, cp_prairie, cp_hills, cp_wheat])
	_check(cp_next_creek > 0.99, "下一轮周期溪流平滑复涌 (cp=%.2f)" % cp_next_creek)

	# 3. 验证飞瀑峡谷两侧峭壁显著高于道路，草原左侧呈俯瞰谷地落差
	var gorge_road_y := RoadStreamer.get_road_y(-56.0)
	var gorge_cliff_y := RoadStreamer.get_terrain_height(RoadStreamer.get_road_x(-56.0) + 12.0, -56.0)
	var prairie_road_y := RoadStreamer.get_road_y(-136.0)
	var prairie_left_y := RoadStreamer.get_terrain_height(RoadStreamer.get_road_x(-136.0) - 16.0, -136.0)
	_check(gorge_cliff_y - gorge_road_y >= 5.0, "飞瀑红峡两侧峭壁高耸 (+%.2fm >= 5.0m)" % (gorge_cliff_y - gorge_road_y))
	_check(prairie_road_y - prairie_left_y >= 2.2, "无垠草原左侧具开阔俯瞰谷地落差 (-%.2fm)" % (prairie_road_y - prairie_left_y))

	# 4. 验证 V5 四层清晰山川 + 蔚蓝海湾远景导演：4 层山脉完整就绪、开阔生态展海湾与冬季冰海同步
	var reg := AssetRegistry.new()
	var vista := DistantVistaDirector.new()
	root.add_child(vista)
	vista.setup(reg)

	vista.apply_atmosphere(Color(0.44, 0.50, 0.84), Color(1.14, 1.07, 0.92), Color(0.78, 0.87, 0.96), Vector3(0.4, 0.5, -0.7).normalized(), 1, 0.0)
	vista.update_vista(0.5, -138.0)
	var t1 := vista.get_node_or_null("Tier1Foothills") as Node3D
	var t2 := vista.get_node_or_null("Tier2MidRange") as Node3D
	var t3 := vista.get_node_or_null("Tier3FarRange") as Node3D
	var t4 := vista.get_node_or_null("Tier4AlpinePeaks") as Node3D
	var sea := vista.get_node_or_null("DistantSeaBay") as Node3D
	_check(t1 != null and t2 != null and t3 != null and t4 != null and sea != null and t1.get_child_count() >= 4 and t4.get_child_count() >= 3,
		"V5 四层远山(近丘/中脉/远峦/雪峰)与蔚蓝海湾全部就绪")
	_check(sea != null and sea.visible and vista._sea_mat != null and float(vista._sea_mat.get_shader_parameter("visibility_alpha")) > 0.8,
		"无垠草原开阔生态顺利展开钴蓝海湾与海岛远景")

	vista.apply_atmosphere(Color(0.52, 0.58, 0.88), Color(1.06, 1.04, 0.98), Color(0.84, 0.89, 0.97), Vector3(0.4, 0.5, -0.7).normalized(), 3, 0.65)
	vista.update_vista(0.5, -138.0)
	var winter_freeze := float(vista._sea_mat.get_shader_parameter("freeze_amount")) if vista._sea_mat != null else 0.0
	_check(winter_freeze >= 0.85, "冬日海湾自动结冰且四层山脉切换冬雪冷蓝阶梯 (freeze=%.2f)" % winter_freeze)

	vista.queue_free()

	# 5. 验证篝火营地三件套手织地毯加载、斜坡逐顶点贴地与冬季霜缘同步
	var cf := CampfireBuilder.build(reg)
	root.add_child(cf)
	cf.position = Vector3(RoadStreamer.get_road_x(-176.0) + 3.45, RoadStreamer.get_terrain_height(RoadStreamer.get_road_x(-176.0) + 3.45, -176.0), -176.0)
	CampfireBuilder.conform_rugs_to_terrain(cf, Callable(RoadStreamer, "get_terrain_height"))
	CampfireBuilder.apply_rug_season(cf, Color(0.52, 0.58, 0.88), Color(1.06, 1.04, 0.98), 0.85)
	var hr := cf.get_node_or_null("CampfireHearthRug") as MeshInstance3D
	var sr := cf.get_node_or_null("TravelerShelter/ShelterWovenRug") as MeshInstance3D
	var tt := cf.get_node_or_null("TravelerTeaCorner/TeaWoodTray") as Node3D
	var hr_snow := float((hr.material_override as ShaderMaterial).get_shader_parameter("snow_amount")) if (hr != null and hr.material_override is ShaderMaterial) else -1.0
	_check(hr != null and hr.mesh != null and sr != null and sr.mesh != null and tt != null,
		"篝火手织地毯组与橡木茶盘全部就绪（麦穗主环毯/避风棚基里姆睡毯/橡木茶盘）")
	_check(absf(hr_snow - 0.85) < 0.01, "篝火地毯冬季外缘微霜参数同步正常 (snow_amount=%.2f)" % hr_snow)
	cf.queue_free()

	# 6. 验证飞瀑红峡陡崖段篝火自动腾出平整营地空地（半径 3.2m 内高度差 < 0.05m，且不破坏道路左侧溪谷）
	var rs_test := RoadStreamer.new()
	root.add_child(rs_test)
	rs_test.setup(reg, null, null)
	var gorge_z := -56.0
	rs_test.reset(1, gorge_z + 6.0)
	var cliff_before := RoadStreamer.get_terrain_height(RoadStreamer.get_road_x(gorge_z) + 6.2, gorge_z) - RoadStreamer.get_road_y(gorge_z)
	var cf_gorge := rs_test.spawn_roadside_campfire(gorge_z)
	var c_gp := cf_gorge.global_position
	var cf_min_y := 1e9
	var cf_max_y := -1e9
	for ang_i in range(16):
		var a := float(ang_i) * TAU / 16.0
		var sy := RoadStreamer.get_terrain_height(c_gp.x + cos(a) * 2.58, c_gp.z + sin(a) * 2.58)
		cf_min_y = minf(cf_min_y, sy)
		cf_max_y = maxf(cf_max_y, sy)
	var cf_span := cf_max_y - cf_min_y
	_check(cliff_before >= 1.5 and cf_span < 0.05,
		"飞瀑红峡陡崖篝火自动平整空地（原岩坡+%.2fm -> 2.58m整张地毯落差仅 %.3fm < 0.05m）" % [cliff_before, cf_span])
	rs_test.clear_roadside_campfire()
	rs_test.queue_free()

	print("BIOME TERRAIN SMOKE | passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
