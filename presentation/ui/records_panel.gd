class_name RecordsPanel
extends Control
## 主菜单「回顾记录」弹窗：左侧历次人生得分列表，右侧完整还原对应结算页

signal closed()

var _save_manager: SaveManager
var _records: Array[Dictionary] = []
var _selected_idx: int = -1

var _summary_lbl: Label
var _list_box: VBoxContainer
var _detail_box: VBoxContainer
var _detail_scroll: ScrollContainer
var _btn_delete: Button

const EPILOGUE_PARAS: Array[String] = [
	"游戏中的评分系统衡量着你的感情，你和旅伴都有各项属性，一切似乎都可以被量化，甚至包括爱。",
	"可退出游戏，回到日常生活，当我们望向一个人时，也总会想到对方的财富、相貌、身材，乃至性格与内在。我们有意无意地量化、比较，试图寻找属于自己的最优解。",
	"我无法断言，这样的审视是否玷污了神圣而抽象的爱情。毕竟生活中还有柴米油盐，正如游戏里的生存压力，有时也会压得我们喘不过气。爱情，也并非人生的全部。",
	"但我可以肯定的是，麦穗理论或许能够推算出最优解，却永远无法告诉你，哪一支麦穗最爱你，又有哪一支是你最爱的。",
	"那个最高的得分，代表的就是你最爱的人生旅伴吗？",
	"条件最好的那个人，就是你最珍视的那支麦穗吗？",
	"或许再试玩几次，你就能刷新纪录。",
	"可惜，人生没有试玩。",
]


func build(save_manager: SaveManager) -> void:
	_save_manager = save_manager
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.10, 0.08, 0.05, 0.56)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(960, 650)
	var st := UiThemeHelper.make_panel_style(Color(0.988, 0.966, 0.916, 0.97), 16, 2)
	st.content_margin_left = 22
	st.content_margin_right = 22
	st.content_margin_top = 18
	st.content_margin_bottom = 18
	card.add_theme_stylebox_override("panel", st)
	center.add_child(card)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	card.add_child(root_v)

	# 顶部标题栏
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_v.add_child(header)

	var title := UiThemeHelper.style_label(Label.new(), 20, UiThemeHelper.INK_DARK)
	title.text = "旅途回顾记录"
	header.add_child(title)

	_summary_lbl = UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_MUTED)
	_summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_summary_lbl)

	_btn_delete = UiThemeHelper.make_button("删除此条", 86, false)
	_btn_delete.pressed.connect(_on_delete_selected)
	header.add_child(_btn_delete)

	var btn_close := UiThemeHelper.make_button("返回", 82, true)
	btn_close.pressed.connect(close_panel)
	header.add_child(btn_close)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = Color(0.64, 0.50, 0.32, 0.34)
	root_v.add_child(sep)

	# 主体左右分栏：左侧记录列表 + 右侧完整结算页
	var body_h := HBoxContainer.new()
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_theme_constant_override("separation", 16)
	root_v.add_child(body_h)

	var list_panel := PanelContainer.new()
	list_panel.custom_minimum_size = Vector2(300, 0)
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list_st := UiThemeHelper.make_panel_style(Color(0.958, 0.928, 0.866, 0.90), 10, 1)
	list_st.content_margin_left = 8
	list_st.content_margin_right = 8
	list_st.content_margin_top = 8
	list_st.content_margin_bottom = 8
	list_panel.add_theme_stylebox_override("panel", list_st)
	body_h.add_child(list_panel)

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_panel.add_child(list_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	list_scroll.add_child(_list_box)

	var detail_panel := PanelContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var detail_st := UiThemeHelper.make_panel_style(Color(0.992, 0.976, 0.936, 0.95), 10, 1)
	detail_st.content_margin_left = 18
	detail_st.content_margin_right = 18
	detail_st.content_margin_top = 14
	detail_st.content_margin_bottom = 14
	detail_panel.add_theme_stylebox_override("panel", detail_st)
	body_h.add_child(detail_panel)

	_detail_scroll = ScrollContainer.new()
	_detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_panel.add_child(_detail_scroll)

	_detail_box = VBoxContainer.new()
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_box.add_theme_constant_override("separation", 10)
	_detail_scroll.add_child(_detail_box)


func open_panel() -> void:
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
	_summary_lbl.text = "共 %d 段人生 · 最高评分 %.1f" % [_records.size(), best_score]
	_btn_delete.visible = true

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
		row_btn.add_theme_font_size_override("font_size", UiThemeHelper.scaled_font_size(12))
		row_btn.add_theme_color_override("font_color", Color(0.50, 0.28, 0.06) if is_win else UiThemeHelper.INK_DARK)

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.95, 0.86, 0.66, 0.92) if is_sel else Color(0.985, 0.964, 0.922, 0.78)
		sb.border_color = Color(0.74, 0.50, 0.18, 0.90) if is_sel else Color(0.62, 0.49, 0.34, 0.42)
		sb.set_border_width_all(2 if is_sel else 1)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		row_btn.add_theme_stylebox_override("normal", sb)
		var sb_hover := sb.duplicate() as StyleBoxFlat
		sb_hover.bg_color = Color(0.97, 0.90, 0.74, 0.96)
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


func _render_empty_detail() -> void:
	for c in _detail_box.get_children():
		c.queue_free()
	var lbl := UiThemeHelper.style_label(Label.new(), 14, UiThemeHelper.INK_MUTED)
	lbl.text = "还没有已完成的旅途记录。\n\n完成一次人生结算（牵手定情或走到旅途终点）后，系统会自动将结算页收藏在这里，方便随时回看。"
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(lbl)


func _add_para(text: String, col: Color = UiThemeHelper.INK_DARK, sz: int = 14) -> void:
	var l := UiThemeHelper.style_label(Label.new(), sz, col)
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(l)


func _render_selected_detail() -> void:
	for c in _detail_box.get_children():
		c.queue_free()
	if _selected_idx < 0 or _selected_idx >= _records.size():
		_render_empty_detail()
		return
	var ed: Dictionary = _records[_selected_idx]
	_detail_scroll.scroll_vertical = 0

	var title_str := String(ed.get("title", "旅途终点"))
	_add_para(title_str, Color(0.42, 0.24, 0.08), 18)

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
		_add_para(" · ".join(meta_bits), UiThemeHelper.INK_MUTED, 12)

	var body_txt := String(ed.get("body", String(ed.get("reason", ""))))
	if body_txt != "":
		_add_para(body_txt, UiThemeHelper.INK_DARK, 14)

	var moral_ep: Dictionary = ed.get("moral_epilogue", {}) as Dictionary
	if not moral_ep.is_empty() and String(moral_ep.get("body", "")) != "":
		var m_panel := PanelContainer.new()
		m_panel.add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style(UiThemeHelper.PAPER_ALT, 6, 1))
		var mv := VBoxContainer.new()
		mv.add_theme_constant_override("separation", 4)
		m_panel.add_child(mv)
		var mt := UiThemeHelper.style_label(Label.new(), 13, Color(0.46, 0.32, 0.14))
		mt.text = String(moral_ep.get("title", "口碑余韵"))
		mv.add_child(mt)
		var mb := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_DARK)
		mb.text = String(moral_ep.get("body", ""))
		mb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mv.add_child(mb)
		_detail_box.add_child(m_panel)

	if bool(ed.get("victory", false)):
		if ed.has("partner_attr_score"):
			_add_para("最终评分：%.1f / 100.0\n（基础分 %.2f × 对象属性分 %.1f）" % [
				float(ed.get("final_score", 0.0)),
				float(ed.get("base_score", 0.0)),
				float(ed.get("partner_attr_score", 0.0)),
			], Color(0.68, 0.42, 0.08), 16)
		else:
			_add_para("最终评分：%.1f / 100.0" % float(ed.get("final_score", 0.0)), Color(0.68, 0.42, 0.08), 16)

		var arch: Dictionary = ed.get("archive", {}) as Dictionary
		var arch_paras: Array = arch.get("paragraphs", []) as Array
		if not arch_paras.is_empty():
			var a_panel := PanelContainer.new()
			a_panel.add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style(UiThemeHelper.PAPER_ALT, 8, 1))
			var av := VBoxContainer.new()
			av.add_theme_constant_override("separation", 6)
			a_panel.add_child(av)
			var at := UiThemeHelper.style_label(Label.new(), 14, Color(0.55, 0.34, 0.10))
			at.text = String(arch.get("title", "同行档案"))
			at.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			av.add_child(at)
			for p in arch_paras:
				var pl := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_DARK)
				pl.text = String(p)
				pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				av.add_child(pl)
			_detail_box.add_child(a_panel)

		var ep_panel := PanelContainer.new()
		var ep_st: StyleBoxFlat = UiThemeHelper.make_panel_style(Color(0.98, 0.94, 0.85, 0.98), 10, 1)
		ep_st.content_margin_left = 16
		ep_st.content_margin_right = 16
		ep_st.content_margin_top = 12
		ep_st.content_margin_bottom = 12
		ep_panel.add_theme_stylebox_override("panel", ep_st)
		var ep_v := VBoxContainer.new()
		ep_v.add_theme_constant_override("separation", 8)
		ep_panel.add_child(ep_v)
		for i in range(EPILOGUE_PARAS.size()):
			var is_last: bool = (i == EPILOGUE_PARAS.size() - 1)
			var el := UiThemeHelper.style_label(
				Label.new(),
				16 if is_last else 14,
				Color(0.52, 0.28, 0.08) if is_last else UiThemeHelper.INK_DARK
			)
			el.text = EPILOGUE_PARAS[i]
			el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ep_v.add_child(el)
		_detail_box.add_child(ep_panel)
	else:
		_add_para("终局年龄：%d 岁 · 最终评分：0.0" % age_v, UiThemeHelper.INK_MUTED, 14)


func _on_delete_selected() -> void:
	if _save_manager == null or _selected_idx < 0 or _selected_idx >= _records.size():
		return
	var rid := String(_records[_selected_idx].get("record_id", ""))
	if rid != "":
		_save_manager.delete_ending_record(rid)
	_reload_records()
