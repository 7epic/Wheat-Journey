class_name CharacterCreationFlow
extends Control
## 《麦穗与爱情》启程三幕独立 UI：人物建档（选性别/输入或随机姓名/展示不可重随六维）→ 童年文字手记模拟 → 十岁启程小结

signal back_to_menu_requested()
signal identity_changed(player_name: String, gender: int)
signal childhood_choice_picked(choice_idx: int)
signal journey_begin_requested()
signal preview_dragged(delta_rad: float)

enum Step {
	IDENTITY = 0,
	CHILDHOOD = 1,
	SUMMARY = 2,
}

const STAT_HINTS: Dictionary = {
	"knowledge": "影响事件洞察与路途应对",
	"physique": "影响体力上限与行路耐力",
	"commerce": "影响城镇交易与议价眼光",
	"will": "影响精神上限与逆境韧性",
	"charm": "影响初见印象与旅伴亲和",
	"morality": "影响善恶抉择与世间口碑",
}

var _session: JourneySession
var _step: Step = Step.IDENTITY
var _name_manually_edited: bool = false
var _dragging_preview: bool = false
var _selected_gender: int = 0
var _childhood_history: Array[String] = []
var _last_stat_snapshot: Dictionary = {}

# 右侧暖纸面板
var _card: PanelContainer
var _title_lbl: Label
var _subtitle_lbl: Label
var _step_identity_box: VBoxContainer
var _step_childhood_box: VBoxContainer
var _step_summary_box: VBoxContainer

# 建档控件
var _btn_male: Button
var _btn_female: Button
var _name_input: LineEdit
var _btn_random_name: Button
var _birth_stats_grid: GridContainer
var _birth_stat_labels: Dictionary = {}

# 童年手记控件
var _round_progress_lbl: Label
var _history_scroll: ScrollContainer
var _history_box: VBoxContainer
var _choices_box: VBoxContainer
var _floating_stats_panel: PanelContainer
var _floating_stat_labels: Dictionary = {}
var _floating_delta_labels: Dictionary = {}

# 启程小结控件
var _summary_body: Label
var _summary_radar: Control
var _summary_footer: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	theme = MenuThemeFactory.build_theme()
	_build_ui()
	visible = false


func begin_flow(p_session: JourneySession) -> void:
	_session = p_session
	_step = Step.IDENTITY
	_name_manually_edited = false
	_childhood_history.clear()
	_last_stat_snapshot = _session.player_stats.duplicate(true)
	_selected_gender = int(_session.player_appearance.get("gender", 0))

	_name_input.text = _session.player_name
	_refresh_gender_buttons()
	_refresh_birth_stats()
	_show_step(Step.IDENTITY)
	visible = true
	_name_input.grab_focus()


func refresh_after_childhood_pick(opt_title: String, opt_desc: String, finished: bool) -> void:
	if _session == null:
		return
	var deltas: Dictionary = {}
	for k in ContentLibrary.PLAYER_STATS:
		var prev_v := int(_last_stat_snapshot.get(k, 0))
		var cur_v := int(_session.player_stats.get(k, 0))
		if cur_v != prev_v:
			deltas[k] = cur_v - prev_v
	_last_stat_snapshot = _session.player_stats.duplicate(true)

	var delta_parts: Array[String] = []
	for k in deltas.keys():
		var dv := int(deltas[k])
		var sign_s := "+%d" % dv if dv > 0 else "%d" % dv
		delta_parts.append("%s %s" % [String(ContentLibrary.STAT_LABELS.get(k, k)), sign_s])
	var delta_txt := ("（%s）" % "、".join(delta_parts)) if not delta_parts.is_empty() else ""
	_childhood_history.append("• %s：%s%s" % [opt_title, opt_desc, delta_txt])
	_refresh_floating_stats(deltas)

	if finished:
		_refresh_summary()
		_show_step(Step.SUMMARY)
	else:
		_refresh_childhood_round()


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	# 左侧 3D 人物展示区支持鼠标左键轻拖水平旋转查看建模
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and mb.position.x < size.x * 0.48:
				_dragging_preview = true
				accept_event()
			elif not mb.pressed and _dragging_preview:
				_dragging_preview = false
				accept_event()
	elif event is InputEventMouseMotion and _dragging_preview:
		var mm := event as InputEventMouseMotion
		preview_dragged.emit(mm.relative.x * 0.012)
		accept_event()


func _build_ui() -> void:
	# 左侧底部提示：支持旋转查看 3D 人物
	var drag_hint := Label.new()
	drag_hint.name = "PreviewDragHint"
	drag_hint.anchor_left = 0.0
	drag_hint.anchor_top = 1.0
	drag_hint.anchor_right = 0.45
	drag_hint.anchor_bottom = 1.0
	drag_hint.offset_left = 40.0
	drag_hint.offset_top = -46.0
	drag_hint.offset_bottom = -16.0
	drag_hint.text = "按住左侧空白处左右拖动，可旋转查看人物建模"
	drag_hint.add_theme_font_size_override("font_size", 18)
	drag_hint.add_theme_color_override("font_color", Color(0.96, 0.94, 0.89, 0.92))
	drag_hint.add_theme_color_override("font_shadow_color", Color(0.12, 0.10, 0.08, 0.65))
	drag_hint.add_theme_constant_override("shadow_offset_x", 1)
	drag_hint.add_theme_constant_override("shadow_offset_y", 1)
	drag_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(drag_hint)

	# 童年模拟期间左侧轻量实时属性卡
	_floating_stats_panel = PanelContainer.new()
	_floating_stats_panel.name = "FloatingStatsPanel"
	_floating_stats_panel.anchor_left = 0.0
	_floating_stats_panel.anchor_top = 1.0
	_floating_stats_panel.anchor_right = 0.0
	_floating_stats_panel.anchor_bottom = 1.0
	_floating_stats_panel.offset_left = 36.0
	_floating_stats_panel.offset_top = -268.0
	_floating_stats_panel.offset_right = 478.0
	_floating_stats_panel.offset_bottom = -58.0
	_floating_stats_panel.add_theme_stylebox_override("panel", MenuThemeFactory.make_paper_style(0.88, 6, 1))
	_floating_stats_panel.visible = false
	add_child(_floating_stats_panel)

	var f_col := VBoxContainer.new()
	f_col.add_theme_constant_override("separation", 8)
	_floating_stats_panel.add_child(f_col)

	var f_ttl := Label.new()
	f_ttl.text = "当前天资"
	f_ttl.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	f_ttl.add_theme_font_size_override("font_size", 22)
	f_ttl.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	f_col.add_child(f_ttl)

	var f_grid := GridContainer.new()
	f_grid.columns = 3
	f_grid.add_theme_constant_override("h_separation", 16)
	f_grid.add_theme_constant_override("v_separation", 8)
	f_col.add_child(f_grid)

	for k in ContentLibrary.PLAYER_STATS:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		var l_val := Label.new()
		l_val.text = "%s 0" % String(ContentLibrary.STAT_LABELS.get(k, k))
		l_val.add_theme_font_size_override("font_size", 19)
		cell.add_child(l_val)
		var l_del := Label.new()
		l_del.text = ""
		l_del.add_theme_font_size_override("font_size", 18)
		l_del.add_theme_color_override("font_color", MenuThemeFactory.GOLD_ACCENT)
		cell.add_child(l_del)
		f_grid.add_child(cell)
		_floating_stat_labels[k] = l_val
		_floating_delta_labels[k] = l_del

	# 右侧 48% 暖米色信纸档案与手记主卡
	_card = PanelContainer.new()
	_card.name = "CreationCard"
	_card.anchor_left = 0.50
	_card.anchor_top = 0.0
	_card.anchor_right = 1.0
	_card.anchor_bottom = 1.0
	_card.offset_left = 0.0
	_card.offset_top = 34.0
	_card.offset_right = -38.0
	_card.offset_bottom = -34.0
	_card.add_theme_stylebox_override("panel", MenuThemeFactory.make_paper_style(0.94, 6, 1, MenuThemeFactory.BORDER_FINE))
	add_child(_card)

	var main_col := VBoxContainer.new()
	main_col.add_theme_constant_override("separation", 12)
	_card.add_child(main_col)

	_title_lbl = Label.new()
	_title_lbl.text = "人生初页"
	_title_lbl.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	_title_lbl.add_theme_font_size_override("font_size", 42)
	_title_lbl.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	main_col.add_child(_title_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.text = "在踏上十岁麦田路之前，先定下这一世的姓名与模样。"
	_subtitle_lbl.add_theme_font_size_override("font_size", 20)
	_subtitle_lbl.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
	main_col.add_child(_subtitle_lbl)

	main_col.add_child(HSeparator.new())

	_build_identity_step(main_col)
	_build_childhood_step(main_col)
	_build_summary_step(main_col)


func _build_identity_step(parent: VBoxContainer) -> void:
	_step_identity_box = VBoxContainer.new()
	_step_identity_box.name = "StepIdentity"
	_step_identity_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step_identity_box.add_theme_constant_override("separation", 16)
	parent.add_child(_step_identity_box)

	# 性别选择
	var g_row := HBoxContainer.new()
	g_row.add_theme_constant_override("separation", 12)
	_step_identity_box.add_child(g_row)

	var g_lbl := Label.new()
	g_lbl.text = "性别"
	g_lbl.custom_minimum_size = Vector2(84.0, 0.0)
	g_lbl.add_theme_font_size_override("font_size", 22)
	g_row.add_child(g_lbl)

	_btn_male = Button.new()
	_btn_male.name = "GenderMaleBtn"
	_btn_male.text = "男"
	_btn_male.custom_minimum_size = Vector2(116.0, 44.0)
	_btn_male.pressed.connect(func(): _on_gender_picked(0))
	g_row.add_child(_btn_male)

	_btn_female = Button.new()
	_btn_female.name = "GenderFemaleBtn"
	_btn_female.text = "女"
	_btn_female.custom_minimum_size = Vector2(116.0, 44.0)
	_btn_female.pressed.connect(func(): _on_gender_picked(1))
	g_row.add_child(_btn_female)

	# 姓名输入 + 随机姓名按钮
	var n_row := HBoxContainer.new()
	n_row.add_theme_constant_override("separation", 10)
	_step_identity_box.add_child(n_row)

	var n_lbl := Label.new()
	n_lbl.text = "姓名"
	n_lbl.custom_minimum_size = Vector2(84.0, 0.0)
	n_lbl.add_theme_font_size_override("font_size", 22)
	n_row.add_child(n_lbl)

	_name_input = LineEdit.new()
	_name_input.name = "PlayerNameInput"
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.custom_minimum_size = Vector2(200.0, 46.0)
	_name_input.max_length = 12
	_name_input.placeholder_text = "输入姓名或点击右侧随机"
	_name_input.text_changed.connect(func(new_txt: String):
		_name_manually_edited = true
		if _session != null:
			_session.set_player_identity(new_txt, _selected_gender)
			identity_changed.emit(_session.player_name, _selected_gender)
	)
	n_row.add_child(_name_input)

	_btn_random_name = Button.new()
	_btn_random_name.name = "RandomNameBtn"
	_btn_random_name.text = "随机姓名"
	_btn_random_name.custom_minimum_size = Vector2(126.0, 46.0)
	_btn_random_name.pressed.connect(_on_random_name_pressed)
	n_row.add_child(_btn_random_name)

	_step_identity_box.add_child(HSeparator.new())

	# 初始出生天资展示（天命固定，不可重随）
	var stat_head := Label.new()
	stat_head.text = "初始天资（此生天命，不可重随）"
	stat_head.add_theme_font_size_override("font_size", 21)
	stat_head.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	_step_identity_box.add_child(stat_head)

	_birth_stats_grid = GridContainer.new()
	_birth_stats_grid.columns = 2
	_birth_stats_grid.add_theme_constant_override("h_separation", 18)
	_birth_stats_grid.add_theme_constant_override("v_separation", 10)
	_step_identity_box.add_child(_birth_stats_grid)

	for k in ContentLibrary.PLAYER_STATS:
		var item := VBoxContainer.new()
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.add_theme_constant_override("separation", 2)
		var l_top := Label.new()
		l_top.add_theme_font_size_override("font_size", 21)
		l_top.add_theme_color_override("font_color", MenuThemeFactory.INK_BROWN)
		item.add_child(l_top)
		var l_hint := Label.new()
		l_hint.text = String(STAT_HINTS.get(k, ""))
		l_hint.add_theme_font_size_override("font_size", 17)
		l_hint.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
		item.add_child(l_hint)
		_birth_stats_grid.add_child(item)
		_birth_stat_labels[k] = l_top

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step_identity_box.add_child(sp)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	_step_identity_box.add_child(foot)

	var back_btn := Button.new()
	back_btn.name = "BackToMenuBtn"
	back_btn.text = "返回主菜单"
	back_btn.custom_minimum_size = Vector2(148.0, 48.0)
	back_btn.pressed.connect(func(): back_to_menu_requested.emit())
	foot.add_child(back_btn)

	var fsp := Control.new()
	fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(fsp)

	var next_btn := Button.new()
	next_btn.name = "BeginChildhoodBtn"
	next_btn.text = "步入童年"
	next_btn.custom_minimum_size = Vector2(168.0, 48.0)
	next_btn.add_theme_stylebox_override("normal", MenuThemeFactory.make_flat_button_style(Color(0.92, 0.83, 0.64, 0.96), MenuThemeFactory.GOLD_ACCENT, 1, 4))
	next_btn.pressed.connect(_on_begin_childhood_pressed)
	foot.add_child(next_btn)


func _build_childhood_step(parent: VBoxContainer) -> void:
	_step_childhood_box = VBoxContainer.new()
	_step_childhood_box.name = "StepChildhood"
	_step_childhood_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step_childhood_box.add_theme_constant_override("separation", 16)
	_step_childhood_box.visible = false
	parent.add_child(_step_childhood_box)

	_round_progress_lbl = Label.new()
	_round_progress_lbl.add_theme_font_size_override("font_size", 23)
	_round_progress_lbl.add_theme_color_override("font_color", MenuThemeFactory.SAGE_GREEN)
	_step_childhood_box.add_child(_round_progress_lbl)

	# 成长手记履历区（控制纵向占比，避免出现大片空白）
	_history_scroll = ScrollContainer.new()
	_history_scroll.custom_minimum_size = Vector2(0.0, 110.0)
	_history_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_history_scroll.size_flags_stretch_ratio = 0.85
	_history_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_step_childhood_box.add_child(_history_scroll)

	_history_box = VBoxContainer.new()
	_history_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history_box.add_theme_constant_override("separation", 12)
	_history_scroll.add_child(_history_box)

	_step_childhood_box.add_child(HSeparator.new())

	var prompt_lbl := Label.new()
	prompt_lbl.text = "这段时光里，你更常做些什么？"
	prompt_lbl.add_theme_font_size_override("font_size", 24)
	prompt_lbl.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	_step_childhood_box.add_child(prompt_lbl)

	_choices_box = VBoxContainer.new()
	_choices_box.name = "ChildhoodChoices"
	_choices_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_choices_box.size_flags_stretch_ratio = 1.65
	_choices_box.add_theme_constant_override("separation", 16)
	_step_childhood_box.add_child(_choices_box)


func _build_summary_step(parent: VBoxContainer) -> void:
	_step_summary_box = VBoxContainer.new()
	_step_summary_box.name = "StepSummary"
	_step_summary_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step_summary_box.add_theme_constant_override("separation", 18)
	_step_summary_box.visible = false
	parent.add_child(_step_summary_box)

	_summary_body = Label.new()
	_summary_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_body.add_theme_font_size_override("font_size", 22)
	_summary_body.add_theme_color_override("font_color", MenuThemeFactory.INK_BROWN)
	_step_summary_box.add_child(_summary_body)

	var radar_wrap := CenterContainer.new()
	radar_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step_summary_box.add_child(radar_wrap)

	_summary_radar = HexStatRadar.new()
	_summary_radar.name = "FinalStatsHexRadar"
	_summary_radar.custom_minimum_size = Vector2(400.0, 286.0)
	radar_wrap.add_child(_summary_radar)

	_summary_footer = Label.new()
	_summary_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_footer.add_theme_font_size_override("font_size", 20)
	_summary_footer.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
	_step_summary_box.add_child(_summary_footer)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step_summary_box.add_child(sp)

	var start_road_btn := Button.new()
	start_road_btn.name = "StepOntoRoadBtn"
	start_road_btn.text = "背上行囊，踏上麦田路"
	start_road_btn.custom_minimum_size = Vector2(280.0, 58.0)
	start_road_btn.add_theme_font_size_override("font_size", 24)
	start_road_btn.add_theme_stylebox_override("normal", MenuThemeFactory.make_flat_button_style(Color(0.92, 0.83, 0.64, 0.96), MenuThemeFactory.GOLD_ACCENT, 1, 4))
	start_road_btn.pressed.connect(func(): journey_begin_requested.emit())
	_step_summary_box.add_child(start_road_btn)


func _show_step(step: Step) -> void:
	_step = step
	_step_identity_box.visible = (step == Step.IDENTITY)
	_step_childhood_box.visible = (step == Step.CHILDHOOD)
	_step_summary_box.visible = (step == Step.SUMMARY)
	_floating_stats_panel.visible = (step == Step.CHILDHOOD)

	match step:
		Step.IDENTITY:
			_title_lbl.text = "人生初页"
			_subtitle_lbl.text = "在踏上十岁麦田路之前，先定下这一世的姓名与模样。"
		Step.CHILDHOOD:
			_title_lbl.text = "童年手记"
			_subtitle_lbl.text = "%s 的成长片段，每一次偏好都在悄悄塑造十岁启程时的你。" % _session.player_name
		Step.SUMMARY:
			_title_lbl.text = "十岁启程"
			_subtitle_lbl.text = "行囊已经系好，前方的麦田小路正等着你迈出第一步。"


func _on_gender_picked(g: int) -> void:
	_selected_gender = 1 if g == 1 else 0
	if _session != null:
		if not _name_manually_edited:
			var new_name := _session.roll_random_player_name(_selected_gender)
			_name_input.text = new_name
		_session.set_player_identity(_name_input.text, _selected_gender)
		identity_changed.emit(_session.player_name, _selected_gender)
	_refresh_gender_buttons()


func _on_random_name_pressed() -> void:
	if _session == null:
		return
	_name_manually_edited = false
	var nm := _session.roll_random_player_name(_selected_gender)
	_name_input.text = nm
	_session.set_player_identity(nm, _selected_gender)
	identity_changed.emit(_session.player_name, _selected_gender)


func _on_begin_childhood_pressed() -> void:
	if _session == null:
		return
	var nm := _name_input.text.strip_edges()
	if nm == "":
		nm = _session.roll_random_player_name(_selected_gender)
		_name_input.text = nm
	_session.set_player_identity(nm, _selected_gender)
	_session.confirm_character_creation(false)
	_last_stat_snapshot = _session.player_stats.duplicate(true)
	_refresh_floating_stats({})
	_refresh_childhood_round()
	_show_step(Step.CHILDHOOD)


func _refresh_gender_buttons() -> void:
	var active_sb := MenuThemeFactory.make_flat_button_style(Color(0.92, 0.83, 0.64, 0.96), MenuThemeFactory.GOLD_ACCENT, 2, 4)
	var idle_sb := MenuThemeFactory.make_flat_button_style(Color(0.955, 0.925, 0.865, 0.85), MenuThemeFactory.BORDER_FINE, 1, 4)
	_btn_male.add_theme_stylebox_override("normal", active_sb if _selected_gender == 0 else idle_sb)
	_btn_female.add_theme_stylebox_override("normal", active_sb if _selected_gender == 1 else idle_sb)


func _refresh_birth_stats() -> void:
	if _session == null:
		return
	for k in ContentLibrary.PLAYER_STATS:
		var lbl := _birth_stat_labels.get(k) as Label
		if lbl != null:
			var v := int(_session.player_stats.get(k, 0))
			lbl.text = "%s：%d" % [String(ContentLibrary.STAT_LABELS.get(k, k)), v]


func _refresh_floating_stats(deltas: Dictionary) -> void:
	if _session == null:
		return
	for k in ContentLibrary.PLAYER_STATS:
		var lbl := _floating_stat_labels.get(k) as Label
		var dlbl := _floating_delta_labels.get(k) as Label
		if lbl != null:
			lbl.text = "%s %d" % [String(ContentLibrary.STAT_LABELS.get(k, k)), int(_session.player_stats.get(k, 0))]
		if dlbl != null:
			var dv := int(deltas.get(k, 0))
			if dv > 0:
				dlbl.text = "+%d" % dv
				dlbl.add_theme_color_override("font_color", MenuThemeFactory.SAGE_GREEN)
			elif dv < 0:
				dlbl.text = "%d" % dv
				dlbl.add_theme_color_override("font_color", MenuThemeFactory.DANGER_RUST)
			else:
				dlbl.text = ""


func _refresh_childhood_round() -> void:
	if _session == null:
		return
	var cur := _session.childhood_round + 1
	var total := _session.rules.childhood_rounds
	_round_progress_lbl.text = "童年成长手记  ·  第 %d / %d 段" % [cur, total]

	for c in _history_box.get_children():
		c.queue_free()
	if _childhood_history.is_empty():
		var intro := Label.new()
		intro.text = "十岁前的记忆还是一张空白信纸，你的每一次选择都会留在这里。"
		intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		intro.add_theme_font_size_override("font_size", 21)
		intro.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
		_history_box.add_child(intro)
	else:
		for line in _childhood_history:
			var l := Label.new()
			l.text = line
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_font_size_override("font_size", 21)
			l.add_theme_color_override("font_color", MenuThemeFactory.INK_BROWN)
			_history_box.add_child(l)

	for c in _choices_box.get_children():
		c.queue_free()

	for i in range(_session.childhood_current_choices.size()):
		var ch: Dictionary = _session.childhood_current_choices[i]
		var btn := Button.new()
		btn.name = "ChildhoodChoice_%d" % i
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 96.0)
		btn.add_theme_font_size_override("font_size", 21)
		var ch_text := String(ch.get("text", ch.get("title", ch.get("name", "成长选择"))))
		var ch_desc := String(ch.get("desc", ch.get("description", "")))
		btn.text = "%s\n%s" % [ch_text, ch_desc] if (ch_desc != "" and ch_desc != ch_text) else ch_text
		var idx := i
		btn.pressed.connect(func(): childhood_choice_picked.emit(idx))
		_choices_box.add_child(btn)


func _refresh_summary() -> void:
	if _session == null:
		return
	var gender_txt := "女" if int(_session.player_appearance.get("gender", 0)) == 1 else "男"
	_summary_body.text = "旅人：%s（%s，10 岁）\n初始行囊：6 枚金币 · 小布包一只" % [
		_session.player_name,
		gender_txt,
	]
	if _summary_radar != null:
		_summary_radar.set_stats(_session.player_stats)
	if _summary_footer != null:
		_summary_footer.text = "童年记忆已收进心底，现在可以动身了。"


class HexStatRadar extends Control:
	var _stats: Dictionary = {}
	const AXIS_KEYS := ["knowledge", "physique", "commerce", "will", "charm", "morality"]
	const AXIS_NAMES := ["学识", "体质", "经商", "意志", "魅力", "道德"]

	func set_stats(p_stats: Dictionary) -> void:
		_stats = p_stats.duplicate()
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x * 0.30, size.y * 0.36)
		if radius < 24.0:
			return

		# 动态参考上限：至少 75，若某项更高则自动留 10 点余量，避免图形过小或越界
		var max_ref := 75.0
		for k in AXIS_KEYS:
			max_ref = maxf(max_ref, float(_stats.get(k, 0)) + 10.0)
		max_ref = minf(max_ref, 100.0)

		var grid_col := Color(0.58, 0.49, 0.36, 0.34)
		var outer_col := Color(0.54, 0.43, 0.28, 0.62)
		var fill_col := Color(0.84, 0.64, 0.24, 0.36)
		var stroke_col := Color(0.68, 0.43, 0.14, 0.94)
		var dot_col := Color(0.74, 0.46, 0.12, 1.0)
		var label_col := Color(0.24, 0.18, 0.12, 0.96)

		# 1. 同心六边形网格（25% / 50% / 75% / 100%）
		for ring_idx in range(1, 5):
			var frac := float(ring_idx) * 0.25
			var ring_pts := PackedVector2Array()
			for i in range(6):
				var ang := -PI * 0.5 + float(i) * (TAU / 6.0)
				ring_pts.append(center + Vector2(cos(ang), sin(ang)) * (radius * frac))
			ring_pts.append(ring_pts[0])
			draw_polyline(ring_pts, outer_col if ring_idx == 4 else grid_col, 1.6 if ring_idx == 4 else 1.0, true)

		# 2. 六条中心辐射轴线
		for i in range(6):
			var ang := -PI * 0.5 + float(i) * (TAU / 6.0)
			var tip := center + Vector2(cos(ang), sin(ang)) * radius
			draw_line(center, tip, grid_col, 1.0, true)

		# 3. 玩家六维属性多边形
		var val_pts := PackedVector2Array()
		for i in range(6):
			var ang := -PI * 0.5 + float(i) * (TAU / 6.0)
			var v := clampf(float(_stats.get(AXIS_KEYS[i], 0)) / max_ref, 0.08, 1.0)
			val_pts.append(center + Vector2(cos(ang), sin(ang)) * (radius * v))
		draw_colored_polygon(val_pts, fill_col)
		var closed_pts := PackedVector2Array(val_pts)
		closed_pts.append(val_pts[0])
		draw_polyline(closed_pts, stroke_col, 2.4, true)
		for pt in val_pts:
			draw_circle(pt, 4.0, dot_col)

		# 4. 六个顶点外侧属性名与数值标注
		var font := get_theme_default_font()
		var fsize := 17
		for i in range(6):
			var ang := -PI * 0.5 + float(i) * (TAU / 6.0)
			var dir := Vector2(cos(ang), sin(ang))
			var v_int := int(_stats.get(AXIS_KEYS[i], 0))
			var txt := "%s %d" % [AXIS_NAMES[i], v_int]
			var sz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
			var label_pos := center + dir * (radius + 22.0)
			# 水平按左右顶点对齐，垂直按上下顶点微调
			if absf(dir.x) < 0.25:
				label_pos.x -= sz.x * 0.5
			elif dir.x < 0.0:
				label_pos.x -= sz.x + 4.0
			else:
				label_pos.x += 4.0
			if dir.y < -0.5:
				label_pos.y += 2.0
			elif dir.y > 0.5:
				label_pos.y += sz.y * 0.65
			else:
				label_pos.y += sz.y * 0.32
			draw_string(font, label_pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, label_col)
