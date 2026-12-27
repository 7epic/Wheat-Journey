class_name RecordsPanel
extends Control
## 主菜单「回顾记录」弹窗：大画幅书卷纪念版式，左侧历次人生得分列表，右侧双栏完整还原对应结算页

const _StatHexRadar := preload("res://presentation/ui/stat_hex_radar.gd")

signal closed()

var _save_manager: SaveManager
var _records: Array[Dictionary] = []
var _selected_idx: int = -1

var card_panel: PanelContainer
var _summary_lbl: Label
var _list_box: VBoxContainer
var _detail_host: VBoxContainer
var _btn_delete: Button

const EPILOGUE_PARAS: Array[String] = ContentLibrary.VICTORY_EPILOGUE_PARAS


func build(save_manager: SaveManager) -> void:
	_save_manager = save_manager
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.08, 0.06, 0.03, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	card_panel = PanelContainer.new()
	card_panel.name = "RecordsCard"
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.988, 0.968, 0.922, 0.985)
	st.border_color = Color(0.75, 0.57, 0.28, 0.88)
	st.set_border_width_all(2)
	st.border_width_bottom = 3
	st.set_corner_radius_all(20)
	st.shadow_color = Color(0.08, 0.05, 0.02, 0.32)
	st.shadow_size = 24
	st.shadow_offset = Vector2(0, 10)
	st.content_margin_left = 28
	st.content_margin_right = 28
	st.content_margin_top = 22
	st.content_margin_bottom = 22
	card_panel.add_theme_stylebox_override("panel", st)
	center.add_child(card_panel)

	var root_v := VBoxContainer.new()
	root_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_theme_constant_override("separation", 14)
	card_panel.add_child(root_v)

	var title_font := MenuThemeFactory.get_title_font()
	var body_font := MenuThemeFactory.get_body_font()

	# 顶部标题栏
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_v.add_child(header)

	var title := Label.new()
	title.text = "旅途回顾记录"
	title.add_theme_font_override("font", title_font)
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.28, 0.18, 0.08, 1.0))
	header.add_child(title)

	_summary_lbl = Label.new()
	_summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_summary_lbl.add_theme_font_override("font", body_font)
	_summary_lbl.add_theme_font_size_override("font_size", 15)
	_summary_lbl.add_theme_color_override("font_color", Color(0.46, 0.36, 0.24, 0.92))
	header.add_child(_summary_lbl)

	_btn_delete = UiThemeHelper.make_button("删除此条", 104, false)
	_btn_delete.custom_minimum_size = Vector2(104, 38)
	_btn_delete.pressed.connect(_on_delete_selected)
	header.add_child(_btn_delete)

	var btn_close := UiThemeHelper.make_button("返回", 96, true)
	btn_close.custom_minimum_size = Vector2(96, 38)
	btn_close.pressed.connect(close_panel)
	header.add_child(btn_close)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 2)
	sep.color = Color(0.74, 0.58, 0.32, 0.38)
	root_v.add_child(sep)

	# 主体左右分栏：左侧记录列表 + 右侧大画幅完整结算页
	var body_h := HBoxContainer.new()
	body_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_theme_constant_override("separation", 20)
	root_v.add_child(body_h)

	var list_panel := PanelContainer.new()
	list_panel.custom_minimum_size = Vector2(320, 0)
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list_st := StyleBoxFlat.new()
	list_st.bg_color = Color(0.955, 0.925, 0.864, 0.92)
	list_st.border_color = Color(0.72, 0.58, 0.36, 0.55)
	list_st.set_border_width_all(1)
	list_st.set_corner_radius_all(14)
	list_st.content_margin_left = 10
	list_st.content_margin_right = 10
	list_st.content_margin_top = 10
	list_st.content_margin_bottom = 10
	list_panel.add_theme_stylebox_override("panel", list_st)
	body_h.add_child(list_panel)

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_panel.add_child(list_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 10)
	list_scroll.add_child(_list_box)

	var detail_panel := PanelContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var detail_st := StyleBoxFlat.new()
	detail_st.bg_color = Color(0.994, 0.978, 0.942, 0.97)
	detail_st.border_color = Color(0.74, 0.60, 0.36, 0.55)
	detail_st.set_border_width_all(1)
	detail_st.set_corner_radius_all(14)
	detail_st.content_margin_left = 24
	detail_st.content_margin_right = 24
	detail_st.content_margin_top = 18
	detail_st.content_margin_bottom = 18
	detail_panel.add_theme_stylebox_override("panel", detail_st)
	body_h.add_child(detail_panel)

	_detail_host = VBoxContainer.new()
	_detail_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_host.add_theme_constant_override("separation", 12)
	detail_panel.add_child(_detail_host)

	resized.connect(_update_card_size)
	_update_card_size()


func _update_card_size() -> void:
	if card_panel == null:
		return
	var vp := Vector2(1920.0, 1080.0)
	if is_inside_tree() and get_viewport() != null:
		vp = get_viewport().get_visible_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = Vector2(1920.0, 1080.0)
	var w := clampf(vp.x * 0.88, minf(vp.x - 36.0, 1100.0), vp.x - 36.0)
	var h := clampf(vp.y * 0.88, minf(vp.y - 32.0, 660.0), vp.y - 32.0)
	card_panel.custom_minimum_size = Vector2(w, h)


func open_panel() -> void:
	_update_card_size()
	_reload_records()
	visible = true


func close_panel() -> void:
	visible = false
	closed.emit()


func _reload_records() -> void:
	_records = _save_manager.load_ending_records() if _save_manager != null else []
	if _records.is_empty():
		_selected_idx = -1
	else:
		_selected_idx = clampi(_selected_idx if _selected_idx >= 0 else 0, 0, _records.size() - 1)
	_render_all()


func _render_all() -> void:
	for c in _list_box.get_children():
		c.queue_free()

	if _records.is_empty():
		_summary_lbl.text = "暂无已完成的旅途记录"
		_btn_delete.visible = false
		_render_empty_detail()
		return

	var best_score := 0.0
	for r in _records:
		best_score = maxf(best_score, float(r.get("final_score", 0.0)))
	_summary_lbl.text = "共 %d 段人生  ·  最高评分 %.1f" % [_records.size(), best_score]
	_btn_delete.visible = true

	var body_font := MenuThemeFactory.get_body_font()
	for i in range(_records.size()):
		var r: Dictionary = _records[i]
		var is_sel := (i == _selected_idx)
		var is_win := bool(r.get("victory", false))
		var score_v := float(r.get("final_score", 0.0))
		var t_str := String(r.get("title", "旅途终点"))
		var comp_nm := String(r.get("companion_name", "")).strip_edges()
		var age_v := int(r.get("age", 0))
		var saved_at := String(r.get("saved_at", ""))

		var row_btn := Button.new()
		row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var line1 := "%s  ·  %.1f 分" % [t_str, score_v]
		var meta_parts: Array[String] = []
		if comp_nm != "":
			meta_parts.append(comp_nm)
		if age_v > 0:
			meta_parts.append("%d岁" % age_v)
		if saved_at != "":
			meta_parts.append(saved_at)
		var line2 := " · ".join(meta_parts)
		row_btn.text = line1 + ("\n" + line2 if line2 != "" else "")
		row_btn.add_theme_font_override("font", body_font)
		row_btn.add_theme_font_size_override("font_size", 14)
		row_btn.add_theme_color_override("font_color", Color(0.50, 0.28, 0.06) if is_win else UiThemeHelper.INK_DARK)
		row_btn.add_theme_color_override("font_hover_color", Color(0.36, 0.18, 0.04) if is_win else UiThemeHelper.INK_DARK)

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.955, 0.868, 0.675, 0.96) if is_sel else Color(0.988, 0.968, 0.928, 0.84)
		sb.border_color = Color(0.74, 0.50, 0.18, 0.94) if is_sel else Color(0.64, 0.52, 0.36, 0.44)
		sb.set_border_width_all(2 if is_sel else 1)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		row_btn.add_theme_stylebox_override("normal", sb)
		var sb_hover := sb.duplicate() as StyleBoxFlat
		sb_hover.bg_color = Color(0.975, 0.905, 0.748, 0.98)
		row_btn.add_theme_stylebox_override("hover", sb_hover)
		row_btn.add_theme_stylebox_override("pressed", sb)
		row_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

		var idx := i
		row_btn.pressed.connect(func():
			_selected_idx = idx
			_render_all()
		)
		_list_box.add_child(row_btn)

	_render_selected_detail()


func _clear_detail() -> void:
	for c in _detail_host.get_children():
		c.queue_free()


func _render_empty_detail() -> void:
	_clear_detail()
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_host.add_child(center)
	var lbl := Label.new()
	lbl.text = "还没有已完成的旅途记录。\n\n完成一次人生结算（牵手定情或走到旅途终点）后，\n系统会自动将结算页收藏在这里，方便随时回看。"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size = Vector2(540, 0)
	lbl.add_theme_font_override("font", MenuThemeFactory.get_body_font())
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_constant_override("line_spacing", 6)
	lbl.add_theme_color_override("font_color", UiThemeHelper.INK_MUTED)
	center.add_child(lbl)


func _render_selected_detail() -> void:
	_clear_detail()
	if _selected_idx < 0 or _selected_idx >= _records.size():
		_render_empty_detail()
		return
	var ed: Dictionary = _records[_selected_idx]
	var is_victory: bool = bool(ed.get("victory", false))
	var title_font := MenuThemeFactory.get_title_font()
	var body_font := MenuThemeFactory.get_body_font()

	# 顶部眉题：居中标题 + 旅人元信息 + 结局导语
	var top_v := VBoxContainer.new()
	top_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_v.add_theme_constant_override("separation", 5)
	_detail_host.add_child(top_v)

	var title_lbl := Label.new()
	title_lbl.text = String(ed.get("title", "旅途终点"))
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.add_theme_font_override("font", title_font)
	title_lbl.add_theme_font_size_override("font_size", 30)
	title_lbl.add_theme_color_override("font_color", Color(0.32, 0.19, 0.07, 1.0) if is_victory else Color(0.32, 0.25, 0.19, 1.0))
	top_v.add_child(title_lbl)

	var meta_bits: Array[String] = []
	var pname := String(ed.get("player_name", "")).strip_edges()
	if pname != "":
		meta_bits.append("旅人：%s" % pname)
	var comp_nm := String(ed.get("companion_name", "")).strip_edges()
	if comp_nm != "":
		meta_bits.append("旅伴：%s" % comp_nm)
	var age_v := int(ed.get("age", 0))
	if age_v > 0:
		meta_bits.append("%d 岁" % age_v)
	var saved_at := String(ed.get("saved_at", ""))
	if saved_at != "":
		meta_bits.append(saved_at)
	if not meta_bits.is_empty():
		var meta_lbl := Label.new()
		meta_lbl.text = "  ·  ".join(meta_bits)
		meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		meta_lbl.add_theme_font_override("font", body_font)
		meta_lbl.add_theme_font_size_override("font_size", 14)
		meta_lbl.add_theme_color_override("font_color", Color(0.48, 0.39, 0.28, 0.92))
		top_v.add_child(meta_lbl)

	var body_txt := String(ed.get("body", String(ed.get("reason", ""))))
	if body_txt.strip_edges() != "":
		var body_lbl := Label.new()
		body_lbl.text = body_txt
		body_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body_lbl.add_theme_font_override("font", body_font)
		body_lbl.add_theme_font_size_override("font_size", 17)
		body_lbl.add_theme_color_override("font_color", Color(0.36, 0.28, 0.19, 0.96))
		top_v.add_child(body_lbl)

	var top_div := ColorRect.new()
	top_div.custom_minimum_size = Vector2(0, 1)
	top_div.color = Color(0.74, 0.58, 0.32, 0.34)
	_detail_host.add_child(top_div)

	if is_victory:
		# 双栏纪念书卷：左栏（43%）评分 + 旅伴六维雷达图 + 口碑余韵 + 同行档案；右栏（57%）通关寄语信笺
		var spread := HBoxContainer.new()
		spread.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
		spread.add_theme_constant_override("separation", 20)
		_detail_host.add_child(spread)

		var left_scroll := ScrollContainer.new()
		left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		left_scroll.size_flags_stretch_ratio = 0.43
		left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		spread.add_child(left_scroll)

		var left_col := VBoxContainer.new()
		left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left_col.add_theme_constant_override("separation", 12)
		left_scroll.add_child(left_col)

		# 评分徽章卡
		var score_card := PanelContainer.new()
		var sc_st := StyleBoxFlat.new()
		sc_st.bg_color = Color(0.992, 0.968, 0.905, 0.98)
		sc_st.border_color = Color(0.78, 0.60, 0.28, 0.82)
		sc_st.set_border_width_all(1)
		sc_st.border_width_top = 4
		sc_st.border_width_bottom = 2
		sc_st.set_corner_radius_all(12)
		sc_st.content_margin_left = 18
		sc_st.content_margin_right = 18
		sc_st.content_margin_top = 10
		sc_st.content_margin_bottom = 10
		score_card.add_theme_stylebox_override("panel", sc_st)
		left_col.add_child(score_card)

		var sc_v := VBoxContainer.new()
		sc_v.add_theme_constant_override("separation", 4)
		score_card.add_child(sc_v)

		var sc_row := HBoxContainer.new()
		sc_row.alignment = BoxContainer.ALIGNMENT_CENTER
		sc_row.add_theme_constant_override("separation", 8)
		sc_v.add_child(sc_row)

		var sc_tag := Label.new()
		sc_tag.text = "旅途最终评分"
		sc_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sc_tag.add_theme_font_override("font", title_font)
		sc_tag.add_theme_font_size_override("font_size", 17)
		sc_tag.add_theme_color_override("font_color", Color(0.56, 0.39, 0.16, 0.96))
		sc_row.add_child(sc_tag)

		var sc_num := Label.new()
		sc_num.text = "%.1f" % float(ed.get("final_score", 0.0))
		sc_num.add_theme_font_override("font", title_font)
		sc_num.add_theme_font_size_override("font_size", 36)
		sc_num.add_theme_color_override("font_color", Color(0.66, 0.38, 0.08, 1.0))
		sc_row.add_child(sc_num)

		var sc_den := Label.new()
		sc_den.text = "/ 100.0"
		sc_den.size_flags_vertical = Control.SIZE_SHRINK_END
		sc_den.add_theme_font_override("font", body_font)
		sc_den.add_theme_font_size_override("font_size", 16)
		sc_den.add_theme_color_override("font_color", Color(0.55, 0.44, 0.30, 0.90))
		sc_row.add_child(sc_den)

		if ed.has("partner_attr_score"):
			var sc_break := Label.new()
			sc_break.text = "基础分 %.2f  ×  对象属性分 %.1f" % [
				float(ed.get("base_score", 0.0)),
				float(ed.get("partner_attr_score", 0.0)),
			]
			sc_break.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sc_break.add_theme_font_override("font", body_font)
			sc_break.add_theme_font_size_override("font_size", 14)
			sc_break.add_theme_color_override("font_color", Color(0.45, 0.36, 0.24, 0.94))
			sc_v.add_child(sc_break)

		# 旅伴六维属性雷达图卡
		var rec_comp_stats: Variant = ed.get("companion_stats", null)
		if rec_comp_stats is Dictionary and not (rec_comp_stats as Dictionary).is_empty():
			var r_panel := PanelContainer.new()
			var r_st := StyleBoxFlat.new()
			r_st.bg_color = Color(0.990, 0.974, 0.930, 0.98)
			r_st.border_color = Color(0.76, 0.60, 0.34, 0.72)
			r_st.set_border_width_all(1)
			r_st.border_width_bottom = 2
			r_st.set_corner_radius_all(12)
			r_st.content_margin_left = 12
			r_st.content_margin_right = 12
			r_st.content_margin_top = 10
			r_st.content_margin_bottom = 10
			r_panel.add_theme_stylebox_override("panel", r_st)
			left_col.add_child(r_panel)

			var rv := VBoxContainer.new()
			rv.add_theme_constant_override("separation", 4)
			r_panel.add_child(rv)

			var r_title := Label.new()
			var r_cnm := comp_nm if comp_nm != "" else "旅伴"
			r_title.text = "%s · 六维属性" % r_cnm
			r_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			r_title.add_theme_font_override("font", title_font)
			r_title.add_theme_font_size_override("font_size", 17)
			r_title.add_theme_color_override("font_color", Color(0.46, 0.30, 0.12, 1.0))
			rv.add_child(r_title)

			var r_radar: Control = _StatHexRadar.new()
			r_radar.name = "RecordCompanionHexRadar"
			r_radar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r_radar.custom_minimum_size = Vector2(340.0, 224.0)
			r_radar.set("label_font_size", 15)
			r_radar.call("set_stats", rec_comp_stats as Dictionary)
			rv.add_child(r_radar)

		_append_moral_and_archive(left_col, ed, title_font, body_font)

		# 右栏：精装通关寄语信笺（全 7 段完整舒展）
		var right_scroll := ScrollContainer.new()
		right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right_scroll.size_flags_stretch_ratio = 0.57
		right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		spread.add_child(right_scroll)

		var ep_panel := PanelContainer.new()
		ep_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ep_st := StyleBoxFlat.new()
		ep_st.bg_color = Color(0.988, 0.958, 0.892, 0.98)
		ep_st.border_color = Color(0.76, 0.58, 0.28, 0.78)
		ep_st.border_width_left = 4
		ep_st.border_width_right = 1
		ep_st.border_width_top = 1
		ep_st.border_width_bottom = 2
		ep_st.set_corner_radius_all(14)
		ep_st.content_margin_left = 26
		ep_st.content_margin_right = 24
		ep_st.content_margin_top = 20
		ep_st.content_margin_bottom = 20
		ep_panel.add_theme_stylebox_override("panel", ep_st)
		right_scroll.add_child(ep_panel)

		var ep_v := VBoxContainer.new()
		ep_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ep_v.add_theme_constant_override("separation", 12)
		ep_panel.add_child(ep_v)

		for i in range(EPILOGUE_PARAS.size()):
			var is_first: bool = (i == 0)
			var is_last: bool = (i == EPILOGUE_PARAS.size() - 1)
			var el := Label.new()
			el.text = EPILOGUE_PARAS[i]
			el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			el.add_theme_font_override("font", title_font if (is_first or is_last) else body_font)
			el.add_theme_font_size_override("font_size", 22 if is_first else (21 if is_last else 17))
			el.add_theme_constant_override("line_spacing", 6)
			el.add_theme_color_override("font_color", Color(0.52, 0.28, 0.08, 1.0) if (is_first or is_last) else Color(0.22, 0.17, 0.12, 1.0))
			if is_last:
				el.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			ep_v.add_child(el)
	else:
		var single_scroll := ScrollContainer.new()
		single_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		single_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		single_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_detail_host.add_child(single_scroll)

		var sv := VBoxContainer.new()
		sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sv.add_theme_constant_override("separation", 14)
		single_scroll.add_child(sv)

		_append_moral_and_archive(sv, ed, title_font, body_font)

		var end_lbl := Label.new()
		end_lbl.text = "终局年龄：%d 岁  ·  最终评分：0.0" % age_v
		end_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		end_lbl.add_theme_font_override("font", body_font)
		end_lbl.add_theme_font_size_override("font_size", 17)
		end_lbl.add_theme_color_override("font_color", UiThemeHelper.INK_MUTED)
		sv.add_child(end_lbl)


func _append_moral_and_archive(parent_v: VBoxContainer, ed: Dictionary, title_font: Font, body_font: Font) -> void:
	var moral_ep: Dictionary = ed.get("moral_epilogue", {}) as Dictionary
	if not moral_ep.is_empty() and String(moral_ep.get("body", "")) != "":
		var m_panel := PanelContainer.new()
		var m_st := StyleBoxFlat.new()
		m_st.bg_color = Color(0.952, 0.932, 0.876, 0.94)
		m_st.border_color = Color(0.56, 0.64, 0.48, 0.72)
		m_st.border_width_left = 4
		m_st.border_width_right = 1
		m_st.border_width_top = 1
		m_st.border_width_bottom = 1
		m_st.set_corner_radius_all(10)
		m_st.content_margin_left = 14
		m_st.content_margin_right = 14
		m_st.content_margin_top = 10
		m_st.content_margin_bottom = 10
		m_panel.add_theme_stylebox_override("panel", m_st)
		var mv := VBoxContainer.new()
		mv.add_theme_constant_override("separation", 4)
		m_panel.add_child(mv)
		var mt := Label.new()
		mt.text = String(moral_ep.get("title", "口碑余韵"))
		mt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mt.add_theme_font_override("font", title_font)
		mt.add_theme_font_size_override("font_size", 16)
		mt.add_theme_color_override("font_color", Color(0.32, 0.44, 0.28, 1.0))
		mv.add_child(mt)
		var mb := Label.new()
		mb.text = String(moral_ep.get("body", ""))
		mb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mb.add_theme_font_override("font", body_font)
		mb.add_theme_font_size_override("font_size", 14)
		mb.add_theme_constant_override("line_spacing", 4)
		mb.add_theme_color_override("font_color", UiThemeHelper.INK_DARK)
		mv.add_child(mb)
		parent_v.add_child(m_panel)

	var arch: Dictionary = ed.get("archive", {}) as Dictionary
	var arch_paras: Array = arch.get("paragraphs", []) as Array
	if not arch_paras.is_empty():
		var a_panel := PanelContainer.new()
		var a_st := StyleBoxFlat.new()
		a_st.bg_color = Color(0.968, 0.946, 0.896, 0.95)
		a_st.border_color = Color(0.72, 0.58, 0.36, 0.56)
		a_st.set_border_width_all(1)
		a_st.set_corner_radius_all(10)
		a_st.content_margin_left = 14
		a_st.content_margin_right = 14
		a_st.content_margin_top = 10
		a_st.content_margin_bottom = 10
		a_panel.add_theme_stylebox_override("panel", a_st)
		var av := VBoxContainer.new()
		av.add_theme_constant_override("separation", 6)
		a_panel.add_child(av)
		var at := Label.new()
		at.text = String(arch.get("title", "同行档案"))
		at.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		at.add_theme_font_override("font", title_font)
		at.add_theme_font_size_override("font_size", 16)
		at.add_theme_color_override("font_color", Color(0.55, 0.34, 0.10, 1.0))
		av.add_child(at)
		for p in arch_paras:
			var pl := Label.new()
			pl.text = String(p)
			pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pl.add_theme_font_override("font", body_font)
			pl.add_theme_font_size_override("font_size", 14)
			pl.add_theme_constant_override("line_spacing", 4)
			pl.add_theme_color_override("font_color", UiThemeHelper.INK_DARK)
			av.add_child(pl)
		parent_v.add_child(a_panel)


func _on_delete_selected() -> void:
	if _save_manager == null or _selected_idx < 0 or _selected_idx >= _records.size():
		return
	var rid := String(_records[_selected_idx].get("record_id", ""))
	if rid != "":
		_save_manager.delete_ending_record(rid)
	_reload_records()
