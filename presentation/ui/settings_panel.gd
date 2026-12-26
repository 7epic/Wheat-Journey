class_name SettingsPanel
extends Control
## 《麦穗与爱情》独立可实例化设置界面（左侧 41% 暖米色半透明信纸面板，保留右侧真实 3D 麦田景观）

signal closed()
signal settings_applied(snapshot: Dictionary)
signal continue_requested()
signal return_to_menu_requested()
signal save_imported(summary: Dictionary)

const TAB_NAMES: Array[String] = ["画面", "声音", "操作", "存档"]
const DISPLAY_MODE_LABELS: Array[String] = ["窗口", "无边框全屏", "全屏"]
const QUALITY_LABELS: Array[String] = ["低", "中（推荐）", "高", "极高", "自定义"]
const MSAA_LABELS: Array[String] = ["关闭", "2× MSAA", "4× MSAA", "8× MSAA"]
const SHADOW_QUALITY_LABELS: Array[String] = ["低（1024）", "中（2048）", "高（2048 柔化）", "极高（4096）"]
const SHADOW_CASCADE_LABELS: Array[String] = ["2 级联（省性能）", "4 级联（细腻）"]
const SSAO_LABELS: Array[String] = ["关闭", "半分辨率（推荐）", "全分辨率"]
const FPS_LABELS: Array[String] = ["30 FPS", "60 FPS", "120 FPS", "不限"]

var _settings: GameSettings
var _save_manager: SaveManager
var _camera_rig: CameraRig
var _sun_light: DirectionalLight3D
var _world_env: WorldEnvironment
var _context_mode: String = "main_menu" # "main_menu" | "in_game"

var _committed_snapshot: Dictionary = {}
var _draft: Dictionary = {}
var _resolutions: Array[Vector2i] = []
var _active_tab: int = 0
var _syncing_ui: bool = false

var _paper_panel: PanelContainer
var _tab_buttons: Array[Button] = []
var _tab_containers: Array[VBoxContainer] = []
var _scroll: ScrollContainer
var _status_label: Label

# 画面控件
var _opt_display_mode: OptionButton
var _opt_resolution: OptionButton
var _opt_quality: OptionButton
var _sld_render_scale: HSlider
var _lbl_render_scale_val: Label
var _opt_msaa: OptionButton
var _opt_shadow_quality: OptionButton
var _opt_shadow_cascades: OptionButton
var _sld_shadow_dist: HSlider
var _lbl_shadow_dist_val: Label
var _opt_ssao: OptionButton
var _opt_fps: OptionButton
var _chk_vsync: CheckBox

# 声音控件
var _sld_master: HSlider
var _lbl_master_val: Label
var _sld_music: HSlider
var _lbl_music_val: Label
var _sld_ambient: HSlider
var _lbl_ambient_val: Label
var _sld_sfx: HSlider
var _lbl_sfx_val: Label
var _lbl_audio_note: Label

# 操作控件
var _sld_rot_sens: HSlider
var _lbl_rot_val: Label
var _sld_zoom_sens: HSlider
var _lbl_zoom_val: Label
var _chk_invert_y: CheckBox

# 存档控件
var _lbl_save_status: Label
var _btn_save_continue: Button
var _btn_save_export: Button
var _btn_save_import: Button
var _btn_save_return_menu: Button

# 底部按钮
var _btn_apply: Button
var _btn_cancel: Button
var _btn_defaults: Button

# 15 秒显示确认弹窗
var _display_confirm_overlay: ColorRect
var _display_confirm_label: Label
var _display_keep_btn: Button
var _display_revert_btn: Button
var _display_confirm_timer: float = 0.0
var _display_confirm_active: bool = false
var _pre_display_snapshot: Dictionary = {}

# 导入覆盖二次确认弹窗
var _import_confirm_overlay: ColorRect
var _import_confirm_label: Label
var _pending_import_path: String = ""

# 文件对话框
var _file_dialog: FileDialog
var _file_dialog_mode: String = "" # "export" | "import"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = MenuThemeFactory.build_theme()
	_build_ui()
	visible = false


func setup(p_settings: GameSettings, p_save_manager: SaveManager, p_camera_rig: CameraRig = null, p_sun: DirectionalLight3D = null, p_world_env: WorldEnvironment = null) -> void:
	_settings = p_settings
	_save_manager = p_save_manager
	_camera_rig = p_camera_rig
	_sun_light = p_sun
	_world_env = p_world_env


func open_panel(context_mode: String = "main_menu", initial_tab: int = 0) -> void:
	_context_mode = context_mode
	if _settings == null:
		_settings = GameSettings.new()
	_committed_snapshot = _settings.snapshot()
	_draft = _committed_snapshot.duplicate(true)
	_refresh_resolutions()
	_sync_controls_from_draft()
	_refresh_save_tab()
	_switch_tab(clampi(initial_tab, 0, TAB_NAMES.size() - 1))
	_set_status("")
	visible = true
	if _tab_buttons.size() > _active_tab:
		_tab_buttons[_active_tab].grab_focus()


func close_without_apply() -> void:
	if _display_confirm_active:
		_revert_display_change()
	if _settings != null and not _committed_snapshot.is_empty():
		_settings.load_from_dict(_committed_snapshot)
		_settings.apply_to_engine(get_viewport(), _camera_rig, false, _sun_light, _world_env)
	_close_import_confirm()
	visible = false
	closed.emit()


func is_subdialog_open() -> bool:
	return (
		_display_confirm_active
		or (_import_confirm_overlay != null and _import_confirm_overlay.visible)
		or (_file_dialog != null and _file_dialog.visible)
	)


func handle_escape() -> bool:
	if not visible:
		return false
	if _display_confirm_active:
		_revert_display_change()
		return true
	if _import_confirm_overlay != null and _import_confirm_overlay.visible:
		_close_import_confirm()
		return true
	if _file_dialog != null and _file_dialog.visible:
		_file_dialog.hide()
		return true
	close_without_apply()
	return true


func _process(delta: float) -> void:
	if _display_confirm_active:
		_display_confirm_timer -= delta
		var secs := maxi(0, int(ceil(_display_confirm_timer)))
		_display_confirm_label.text = "画面显示模式或分辨率已更改。\n是否在 %d 秒内保留当前设置？未确认将自动恢复。" % secs
		if _display_confirm_timer <= 0.0:
			_revert_display_change()


func _gui_input(event: InputEvent) -> void:
	# 滚轮与点击严格停留在设置层，不穿透到背景 3D 相机
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			accept_event()


func _build_ui() -> void:
	# 极淡左侧柔光，右侧完整保留 3D 麦田道路
	var subtle_bg := ColorRect.new()
	subtle_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	subtle_bg.color = Color(0.12, 0.10, 0.07, 0.10)
	subtle_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(subtle_bg)

	# 左侧 41% 暖米色半透明信纸面板（适配 1280x720 与 1920x1080）
	_paper_panel = PanelContainer.new()
	_paper_panel.name = "SettingsPaperPanel"
	_paper_panel.anchor_left = 0.0
	_paper_panel.anchor_top = 0.0
	_paper_panel.anchor_right = 0.42
	_paper_panel.anchor_bottom = 1.0
	_paper_panel.offset_left = 36.0
	_paper_panel.offset_top = 34.0
	_paper_panel.offset_right = 0.0
	_paper_panel.offset_bottom = -34.0
	_paper_panel.custom_minimum_size = Vector2(520.0, 0.0)
	_paper_panel.add_theme_stylebox_override("panel", MenuThemeFactory.make_paper_style(0.93, 6, 1, MenuThemeFactory.BORDER_FINE))
	add_child(_paper_panel)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 14)
	_paper_panel.add_child(root_box)

	# 标题
	var header := Label.new()
	header.name = "SettingsTitle"
	header.text = "设置"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	header.add_theme_font_size_override("font_size", 36)
	header.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	root_box.add_child(header)

	# 分类标签栏
	var tab_row := HBoxContainer.new()
	tab_row.name = "CategoryTabs"
	tab_row.add_theme_constant_override("separation", 10)
	root_box.add_child(tab_row)

	for i in range(TAB_NAMES.size()):
		var tb := Button.new()
		tb.name = "Tab_%d" % i
		tb.text = TAB_NAMES[i]
		tb.custom_minimum_size = Vector2(96.0, 42.0)
		tb.add_theme_font_size_override("font_size", 21)
		var idx := i
		tb.pressed.connect(func(): _switch_tab(idx))
		tab_row.add_child(tb)
		_tab_buttons.append(tb)

	root_box.add_child(HSeparator.new())

	# 滚轮内容区（只滚设置项，不改变背景相机）
	_scroll = ScrollContainer.new()
	_scroll.name = "SettingsScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_box.add_child(_scroll)

	var content_host := VBoxContainer.new()
	content_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_host.add_theme_constant_override("separation", 10)
	_scroll.add_child(content_host)

	_tab_containers.append(_build_display_tab(content_host))
	_tab_containers.append(_build_audio_tab(content_host))
	_tab_containers.append(_build_controls_tab(content_host))
	_tab_containers.append(_build_save_tab(content_host))

	# 状态提示行
	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = ""
	_status_label.add_theme_font_size_override("font_size", 17)
	_status_label.add_theme_color_override("font_color", MenuThemeFactory.SAGE_GREEN)
	root_box.add_child(_status_label)

	root_box.add_child(HSeparator.new())

	# 底部「应用」「取消」「恢复默认」
	var footer := HBoxContainer.new()
	footer.name = "FooterButtons"
	footer.add_theme_constant_override("separation", 12)
	root_box.add_child(footer)

	_btn_apply = Button.new()
	_btn_apply.name = "ApplyButton"
	_btn_apply.text = "应用"
	_btn_apply.custom_minimum_size = Vector2(108.0, 40.0)
	_btn_apply.add_theme_stylebox_override("normal", MenuThemeFactory.make_flat_button_style(Color(0.92, 0.83, 0.64, 0.95), MenuThemeFactory.GOLD_ACCENT, 1, 4))
	_btn_apply.pressed.connect(_on_apply_pressed)
	footer.add_child(_btn_apply)

	_btn_cancel = Button.new()
	_btn_cancel.name = "CancelButton"
	_btn_cancel.text = "取消"
	_btn_cancel.custom_minimum_size = Vector2(100.0, 40.0)
	_btn_cancel.pressed.connect(close_without_apply)
	footer.add_child(_btn_cancel)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(sp)

	_btn_defaults = Button.new()
	_btn_defaults.name = "RestoreDefaultsButton"
	_btn_defaults.text = "恢复默认"
	_btn_defaults.custom_minimum_size = Vector2(114.0, 40.0)
	_btn_defaults.pressed.connect(_on_restore_defaults_pressed)
	footer.add_child(_btn_defaults)

	_build_display_confirm_dialog()
	_build_import_confirm_dialog()
	_build_file_dialog()


func _make_row(parent: VBoxContainer, label_text: String, note_text: String = "") -> HBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 3)
	parent.add_child(wrap)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	wrap.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.add_theme_color_override("font_color", MenuThemeFactory.INK_BROWN)
	row.add_child(lbl)

	if note_text != "":
		var note := Label.new()
		note.text = note_text
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_font_size_override("font_size", 16)
		note.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
		wrap.add_child(note)
	return row


func _build_display_tab(host: VBoxContainer) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "TabDisplay"
	box.add_theme_constant_override("separation", 16)
	host.add_child(box)

	var r1 := _make_row(box, "显示模式")
	_opt_display_mode = OptionButton.new()
	_opt_display_mode.custom_minimum_size = Vector2(210.0, 36.0)
	for lbl in DISPLAY_MODE_LABELS:
		_opt_display_mode.add_item(lbl)
	_opt_display_mode.item_selected.connect(func(idx: int):
		if _syncing_ui:
			return
		_draft["display_mode"] = GameSettings.DISPLAY_MODES[idx]
		_opt_resolution.disabled = (_draft["display_mode"] == "borderless")
	)
	r1.add_child(_opt_display_mode)

	var r2 := _make_row(box, "分辨率", "窗口模式下按所选分辨率居中显示；更改显示模式或分辨率后将弹出 15 秒确认")
	_opt_resolution = OptionButton.new()
	_opt_resolution.custom_minimum_size = Vector2(210.0, 36.0)
	_opt_resolution.item_selected.connect(func(idx: int):
		if _syncing_ui or idx < 0 or idx >= _resolutions.size():
			return
		_draft["resolution_w"] = _resolutions[idx].x
		_draft["resolution_h"] = _resolutions[idx].y
	)
	r2.add_child(_opt_resolution)

	var r3 := _make_row(box, "画质预设", "切换预设会同步下方所有细调项；手动调整任意细项会自动切为「自定义」")
	_opt_quality = OptionButton.new()
	_opt_quality.custom_minimum_size = Vector2(210.0, 36.0)
	for q in QUALITY_LABELS:
		_opt_quality.add_item(q)
	_opt_quality.item_selected.connect(func(idx: int):
		if _syncing_ui:
			return
		var preset := GameSettings.QUALITY_PRESETS[idx]
		_draft["quality"] = preset
		if preset != "custom":
			var gfx := GameSettings.get_preset_graphics(preset)
			for k in gfx.keys():
				_draft[k] = gfx[k]
			_sync_controls_from_draft()
	)
	r3.add_child(_opt_quality)

	var r4 := _make_row(box, "帧率上限")
	_opt_fps = OptionButton.new()
	_opt_fps.custom_minimum_size = Vector2(210.0, 36.0)
	for fl in FPS_LABELS:
		_opt_fps.add_item(fl)
	_opt_fps.item_selected.connect(func(idx: int):
		if _syncing_ui:
			return
		_draft["fps_limit"] = GameSettings.FPS_OPTIONS[idx]
	)
	r4.add_child(_opt_fps)

	var r5 := _make_row(box, "垂直同步", "可与帧率上限独立切换，减少画面撕裂")
	_chk_vsync = CheckBox.new()
	_chk_vsync.text = "开启"
	_chk_vsync.toggled.connect(func(on: bool):
		if _syncing_ui:
			return
		_draft["vsync"] = on
		_chk_vsync.text = "开启" if on else "关闭"
	)
	r5.add_child(_chk_vsync)

	box.add_child(HSeparator.new())

	var adv_ttl := Label.new()
	adv_ttl.text = "高级画质微调"
	adv_ttl.add_theme_font_size_override("font_size", 20)
	adv_ttl.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	box.add_child(adv_ttl)

	var rs_pair := _make_slider_row(box, "3D 渲染缩放", 75, 125, 5, "%", "100% 为原生分辨率；125% 超采样较吃显卡，默认建议 100%")
	_sld_render_scale = rs_pair[0]
	_lbl_render_scale_val = rs_pair[1]
	_sld_render_scale.value_changed.connect(func(v: float):
		var iv := int(round(v))
		_lbl_render_scale_val.text = "%d%%" % iv
		if _syncing_ui:
			return
		_draft["render_scale"] = iv
		_mark_custom_quality()
	)

	var r_msaa := _make_row(box, "抗锯齿（MSAA）", "手绘后处理下 2× 或 4× 观感已足够，8× 显存带宽开销较高")
	_opt_msaa = OptionButton.new()
	_opt_msaa.custom_minimum_size = Vector2(210.0, 36.0)
	for ml in MSAA_LABELS:
		_opt_msaa.add_item(ml)
	_opt_msaa.item_selected.connect(func(idx: int):
		if _syncing_ui:
			return
		_draft["msaa_3d"] = GameSettings.MSAA_OPTIONS[idx]
		_mark_custom_quality()
	)
	r_msaa.add_child(_opt_msaa)

	var r_shq := _make_row(box, "软阴影与图集", "调整方向光阴影贴图分辨率与柔化滤波质量")
	_opt_shadow_quality = OptionButton.new()
	_opt_shadow_quality.custom_minimum_size = Vector2(210.0, 36.0)
	for sl in SHADOW_QUALITY_LABELS:
		_opt_shadow_quality.add_item(sl)
	_opt_shadow_quality.item_selected.connect(func(idx: int):
		if _syncing_ui:
			return
		_draft["shadow_quality"] = GameSettings.SHADOW_QUALITY_OPTIONS[idx]
		_mark_custom_quality()
	)
	r_shq.add_child(_opt_shadow_quality)

	var r_shc := _make_row(box, "阴影级联数", "2 级联可明显降低阴影渲染次数，适合近中景路线视角")
	_opt_shadow_cascades = OptionButton.new()
	_opt_shadow_cascades.custom_minimum_size = Vector2(210.0, 36.0)
	for cl in SHADOW_CASCADE_LABELS:
		_opt_shadow_cascades.add_item(cl)
	_opt_shadow_cascades.item_selected.connect(func(idx: int):
		if _syncing_ui:
			return
		_draft["shadow_cascades"] = GameSettings.SHADOW_CASCADE_OPTIONS[idx]
		_mark_custom_quality()
	)
	r_shc.add_child(_opt_shadow_cascades)

	var sd_pair := _make_slider_row(box, "阴影最远距离", 35, 80, 5, "m", "收紧至 50–55m 既省远景阴影，主角附近阴影也更锐利")
	_sld_shadow_dist = sd_pair[0]
	_lbl_shadow_dist_val = sd_pair[1]
	_sld_shadow_dist.value_changed.connect(func(v: float):
		var iv := int(round(v))
		_lbl_shadow_dist_val.text = "%dm" % iv
		if _syncing_ui:
			return
		_draft["shadow_distance"] = iv
		_mark_custom_quality()
	)

	var r_ssao := _make_row(box, "环境光遮蔽（SSAO）", "关闭或半分辨率可显著减负；手绘暗部排线仍保留层次感")
	_opt_ssao = OptionButton.new()
	_opt_ssao.custom_minimum_size = Vector2(210.0, 36.0)
	for sl in SSAO_LABELS:
		_opt_ssao.add_item(sl)
	_opt_ssao.item_selected.connect(func(idx: int):
		if _syncing_ui:
			return
		_draft["ssao_mode"] = GameSettings.SSAO_MODES[idx]
		_mark_custom_quality()
	)
	r_ssao.add_child(_opt_ssao)

	return box


func _make_slider_row(parent: VBoxContainer, label_text: String, min_v: float, max_v: float, step_v: float, suffix: String = "", note_text: String = "") -> Array:
	var row := _make_row(parent, label_text, note_text)
	var sld := HSlider.new()
	sld.min_value = min_v
	sld.max_value = max_v
	sld.step = step_v
	sld.custom_minimum_size = Vector2(180.0, 28.0)
	row.add_child(sld)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(64.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 19)
	val_lbl.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	val_lbl.text = "%d%s" % [int(min_v), suffix]
	row.add_child(val_lbl)
	return [sld, val_lbl]


func _build_audio_tab(host: VBoxContainer) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "TabAudio"
	box.add_theme_constant_override("separation", 16)
	host.add_child(box)

	var m_pair := _make_slider_row(box, "主音量", 0, 100, 1, "%", "调至 0% 即完全静音（接入 Master 音频总线）")
	_sld_master = m_pair[0]
	_lbl_master_val = m_pair[1]
	_sld_master.value_changed.connect(func(v: float):
		var iv := int(round(v))
		_lbl_master_val.text = "静音" if iv <= 0 else "%d%%" % iv
		if _syncing_ui:
			return
		_draft["master_volume"] = iv
		# 实时试听主音量（取消时会回退）
		GameSettings._apply_bus_volume("Master", iv)
	)

	var has_sub_audio := GameSettings.has_audio_assets()
	var sub_note := "" if has_sub_audio else "待音频资源与对应 AudioBus 接入后启用"

	var mu_pair := _make_slider_row(box, "背景音乐", 0, 100, 1, "%", sub_note)
	_sld_music = mu_pair[0]
	_lbl_music_val = mu_pair[1]
	_sld_music.editable = has_sub_audio and GameSettings.has_audio_bus("Music")
	_sld_music.value_changed.connect(func(v: float):
		var iv := int(round(v))
		_lbl_music_val.text = "静音" if iv <= 0 else "%d%%" % iv
		if _syncing_ui:
			return
		_draft["music_volume"] = iv
		GameSettings._apply_bus_volume("Music", iv)
	)

	var am_pair := _make_slider_row(box, "环境音", 0, 100, 1, "%", sub_note)
	_sld_ambient = am_pair[0]
	_lbl_ambient_val = am_pair[1]
	_sld_ambient.editable = has_sub_audio and (GameSettings.has_audio_bus("Ambience") or GameSettings.has_audio_bus("Ambient"))
	_sld_ambient.value_changed.connect(func(v: float):
		var iv := int(round(v))
		_lbl_ambient_val.text = "静音" if iv <= 0 else "%d%%" % iv
		if _syncing_ui:
			return
		_draft["ambient_volume"] = iv
		if GameSettings.has_audio_bus("Ambience"):
			GameSettings._apply_bus_volume("Ambience", iv)
		elif GameSettings.has_audio_bus("Ambient"):
			GameSettings._apply_bus_volume("Ambient", iv)
	)

	var sf_pair := _make_slider_row(box, "音效", 0, 100, 1, "%", sub_note)
	_sld_sfx = sf_pair[0]
	_lbl_sfx_val = sf_pair[1]
	_sld_sfx.editable = has_sub_audio and GameSettings.has_audio_bus("SFX")
	_sld_sfx.value_changed.connect(func(v: float):
		var iv := int(round(v))
		_lbl_sfx_val.text = "静音" if iv <= 0 else "%d%%" % iv
		if _syncing_ui:
			return
		_draft["sfx_volume"] = iv
		GameSettings._apply_bus_volume("SFX", iv)
		GameSettings._apply_bus_volume("UI", iv)
	)

	_lbl_audio_note = Label.new()
	_lbl_audio_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_audio_note.add_theme_font_size_override("font_size", 17)
	_lbl_audio_note.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
	_lbl_audio_note.text = "当前版本尚未接入背景音乐、环境音与音效资源，对应分轨已保持灰显状态；主音量已接入引擎 Master 总线。" if not has_sub_audio else "所有音频总线已就绪。"
	box.add_child(_lbl_audio_note)

	return box


func _build_controls_tab(host: VBoxContainer) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "TabControls"
	box.add_theme_constant_override("separation", 16)
	host.add_child(box)

	var rot_pair := _make_slider_row(box, "镜头旋转灵敏度", 50, 200, 5, "%")
	_sld_rot_sens = rot_pair[0]
	_lbl_rot_val = rot_pair[1]
	_sld_rot_sens.value_changed.connect(func(v: float):
		var iv := int(round(v))
		_lbl_rot_val.text = "%d%%" % iv
		if not _syncing_ui:
			_draft["camera_rotate_sensitivity"] = iv
	)

	var zoom_pair := _make_slider_row(box, "滚轮缩放灵敏度", 50, 200, 5, "%")
	_sld_zoom_sens = zoom_pair[0]
	_lbl_zoom_val = zoom_pair[1]
	_sld_zoom_sens.value_changed.connect(func(v: float):
		var iv := int(round(v))
		_lbl_zoom_val.text = "%d%%" % iv
		if not _syncing_ui:
			_draft["camera_zoom_sensitivity"] = iv
	)

	var r_inv := _make_row(box, "反转镜头 Y 轴", "开启后右键上下拖动俯仰镜头方向反转")
	_chk_invert_y = CheckBox.new()
	_chk_invert_y.text = "关闭"
	_chk_invert_y.toggled.connect(func(on: bool):
		if _syncing_ui:
			return
		_draft["invert_y"] = on
		_chk_invert_y.text = "开启" if on else "关闭"
	)
	r_inv.add_child(_chk_invert_y)

	box.add_child(HSeparator.new())

	var guide_ttl := Label.new()
	guide_ttl.text = "键鼠操作说明"
	guide_ttl.add_theme_font_size_override("font_size", 20)
	guide_ttl.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	box.add_child(guide_ttl)

	var guide := Label.new()
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.add_theme_font_size_override("font_size", 17)
	guide.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
	guide.text = "• 鼠标左键：拾取路边物品、在背包内抓取与整理摆位\n• 鼠标右键（按住拖动）：360° 旋转世界镜头（不影响背包拖拽）\n• 鼠标滚轮：缩放世界镜头；拖拽物品至背包区时旋转物品角度\n• R / Home：平滑回正镜头视角  ·  ESC：打开/关闭暂停与设置"
	box.add_child(guide)

	return box


func _build_save_tab(host: VBoxContainer) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "TabSave"
	box.add_theme_constant_override("separation", 14)
	host.add_child(box)

	_lbl_save_status = Label.new()
	_lbl_save_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_save_status.add_theme_font_size_override("font_size", 18)
	_lbl_save_status.add_theme_color_override("font_color", MenuThemeFactory.INK_BROWN)
	box.add_child(_lbl_save_status)

	_btn_save_continue = Button.new()
	_btn_save_continue.name = "SaveTabContinueBtn"
	_btn_save_continue.text = "继续旅程"
	_btn_save_continue.custom_minimum_size = Vector2(220.0, 40.0)
	_btn_save_continue.pressed.connect(func(): continue_requested.emit())
	box.add_child(_btn_save_continue)

	_btn_save_export = Button.new()
	_btn_save_export.name = "SaveTabExportBtn"
	_btn_save_export.text = "导出存档（JSON）"
	_btn_save_export.custom_minimum_size = Vector2(220.0, 40.0)
	_btn_save_export.pressed.connect(_on_export_save_pressed)
	box.add_child(_btn_save_export)

	_btn_save_import = Button.new()
	_btn_save_import.name = "SaveTabImportBtn"
	_btn_save_import.text = "导入存档（JSON）"
	_btn_save_import.custom_minimum_size = Vector2(220.0, 40.0)
	_btn_save_import.pressed.connect(_on_import_save_pressed)
	box.add_child(_btn_save_import)

	_btn_save_return_menu = Button.new()
	_btn_save_return_menu.name = "SaveTabReturnMenuBtn"
	_btn_save_return_menu.text = "保存并返回主菜单"
	_btn_save_return_menu.custom_minimum_size = Vector2(220.0, 40.0)
	_btn_save_return_menu.pressed.connect(func(): return_to_menu_requested.emit())
	box.add_child(_btn_save_return_menu)

	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 16)
	note.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
	note.text = "导入存档前会先校验结构合法性，若将覆盖当前进度会先二次确认。返回主菜单仅提交已确定事务，不保存未完成的拖拽操作。"
	box.add_child(note)

	return box


func _build_display_confirm_dialog() -> void:
	_display_confirm_overlay = ColorRect.new()
	_display_confirm_overlay.name = "DisplayConfirmOverlay"
	_display_confirm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_display_confirm_overlay.color = Color(0.14, 0.12, 0.09, 0.42)
	_display_confirm_overlay.visible = false
	_display_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_display_confirm_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_display_confirm_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460.0, 0.0)
	panel.add_theme_stylebox_override("panel", MenuThemeFactory.make_paper_style(0.98, 6, 1, MenuThemeFactory.GOLD_ACCENT))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	var ttl := Label.new()
	ttl.text = "确认画面更改"
	ttl.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	ttl.add_theme_font_size_override("font_size", 27)
	ttl.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	box.add_child(ttl)

	_display_confirm_label = Label.new()
	_display_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_display_confirm_label.add_theme_font_size_override("font_size", 19)
	box.add_child(_display_confirm_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)

	_display_revert_btn = Button.new()
	_display_revert_btn.text = "立即恢复"
	_display_revert_btn.custom_minimum_size = Vector2(106.0, 38.0)
	_display_revert_btn.pressed.connect(_revert_display_change)
	row.add_child(_display_revert_btn)

	_display_keep_btn = Button.new()
	_display_keep_btn.text = "保留更改"
	_display_keep_btn.custom_minimum_size = Vector2(106.0, 38.0)
	_display_keep_btn.add_theme_stylebox_override("normal", MenuThemeFactory.make_flat_button_style(Color(0.92, 0.83, 0.64, 0.96), MenuThemeFactory.GOLD_ACCENT, 1, 4))
	_display_keep_btn.pressed.connect(_confirm_display_change)
	row.add_child(_display_keep_btn)


func _build_import_confirm_dialog() -> void:
	_import_confirm_overlay = ColorRect.new()
	_import_confirm_overlay.name = "ImportConfirmOverlay"
	_import_confirm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_import_confirm_overlay.color = Color(0.14, 0.12, 0.09, 0.42)
	_import_confirm_overlay.visible = false
	_import_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_import_confirm_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_import_confirm_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440.0, 0.0)
	panel.add_theme_stylebox_override("panel", MenuThemeFactory.make_paper_style(0.98, 6, 1, MenuThemeFactory.GOLD_ACCENT))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	var ttl := Label.new()
	ttl.text = "确认覆盖现有存档？"
	ttl.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	ttl.add_theme_font_size_override("font_size", 26)
	box.add_child(ttl)

	_import_confirm_label = Label.new()
	_import_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_import_confirm_label.text = "导入所选存档将替换当前已有旅途存档，是否确认？"
	box.add_child(_import_confirm_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)

	var cancel_btn := Button.new()
	cancel_btn.text = "取消"
	cancel_btn.pressed.connect(_close_import_confirm)
	row.add_child(cancel_btn)

	var ok_btn := Button.new()
	ok_btn.text = "确认导入"
	ok_btn.add_theme_stylebox_override("normal", MenuThemeFactory.make_flat_button_style(Color(0.92, 0.83, 0.64, 0.96), MenuThemeFactory.GOLD_ACCENT, 1, 4))
	ok_btn.pressed.connect(func():
		var path := _pending_import_path
		_close_import_confirm()
		_execute_import(path)
	)
	row.add_child(ok_btn)


func _build_file_dialog() -> void:
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = false
	_file_dialog.filters = PackedStringArray(["*.json ; 麦穗之旅存档文件"])
	_file_dialog.min_size = Vector2i(620, 420)
	_file_dialog.file_selected.connect(_on_file_selected)
	add_child(_file_dialog)


func _switch_tab(idx: int) -> void:
	_active_tab = idx
	for i in range(_tab_containers.size()):
		_tab_containers[i].visible = (i == idx)
	for i in range(_tab_buttons.size()):
		var active := (i == idx)
		var btn := _tab_buttons[i]
		if active:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.96, 0.93, 0.86, 0.0)
			sb.border_color = MenuThemeFactory.GOLD_ACCENT
			sb.border_width_bottom = 2
			sb.content_margin_left = 10
			sb.content_margin_right = 10
			sb.content_margin_top = 6
			sb.content_margin_bottom = 6
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
		else:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.96, 0.93, 0.86, 0.0)
			sb.border_width_bottom = 0
			sb.content_margin_left = 10
			sb.content_margin_right = 10
			sb.content_margin_top = 6
			sb.content_margin_bottom = 6
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
	if idx == 3:
		_refresh_save_tab()
	_scroll.scroll_vertical = 0


func _refresh_resolutions() -> void:
	_resolutions = GameSettings.get_available_resolutions()
	_syncing_ui = true
	_opt_resolution.clear()
	for r in _resolutions:
		_opt_resolution.add_item("%d × %d" % [r.x, r.y])
	_syncing_ui = false


func _sync_controls_from_draft() -> void:
	_syncing_ui = true
	var dm_idx := GameSettings.DISPLAY_MODES.find(String(_draft.get("display_mode", "windowed")))
	_opt_display_mode.select(maxi(0, dm_idx))
	_opt_resolution.disabled = (String(_draft.get("display_mode", "windowed")) == "borderless")

	var rw := int(_draft.get("resolution_w", 1920))
	var rh := int(_draft.get("resolution_h", 1080))
	var res_idx := 0
	for i in range(_resolutions.size()):
		if _resolutions[i].x == rw and _resolutions[i].y == rh:
			res_idx = i
			break
	if _resolutions.size() > 0:
		_opt_resolution.select(res_idx)

	var q_idx := GameSettings.QUALITY_PRESETS.find(String(_draft.get("quality", "medium")))
	_opt_quality.select(maxi(0, q_idx))

	var rs := int(_draft.get("render_scale", 100))
	_sld_render_scale.value = rs
	_lbl_render_scale_val.text = "%d%%" % rs

	var m_idx := GameSettings.MSAA_OPTIONS.find(int(_draft.get("msaa_3d", 1)))
	_opt_msaa.select(maxi(0, m_idx))

	var sq_idx := GameSettings.SHADOW_QUALITY_OPTIONS.find(String(_draft.get("shadow_quality", "medium")))
	_opt_shadow_quality.select(maxi(0, sq_idx))

	var sc_idx := GameSettings.SHADOW_CASCADE_OPTIONS.find(int(_draft.get("shadow_cascades", 2)))
	_opt_shadow_cascades.select(maxi(0, sc_idx))

	var sd := int(_draft.get("shadow_distance", 55))
	_sld_shadow_dist.value = sd
	_lbl_shadow_dist_val.text = "%dm" % sd

	var ssao_idx := GameSettings.SSAO_MODES.find(String(_draft.get("ssao_mode", "half")))
	_opt_ssao.select(maxi(0, ssao_idx))

	var f_idx := GameSettings.FPS_OPTIONS.find(int(_draft.get("fps_limit", 60)))
	_opt_fps.select(maxi(0, f_idx))

	var vs := bool(_draft.get("vsync", true))
	_chk_vsync.button_pressed = vs
	_chk_vsync.text = "开启" if vs else "关闭"

	var mv := int(_draft.get("master_volume", 100))
	_sld_master.value = mv
	_lbl_master_val.text = "静音" if mv <= 0 else "%d%%" % mv

	_sld_music.value = int(_draft.get("music_volume", 70))
	_lbl_music_val.text = "%d%%" % int(_sld_music.value)
	_sld_ambient.value = int(_draft.get("ambient_volume", 85))
	_lbl_ambient_val.text = "%d%%" % int(_sld_ambient.value)
	_sld_sfx.value = int(_draft.get("sfx_volume", 85))
	_lbl_sfx_val.text = "%d%%" % int(_sld_sfx.value)

	_sld_rot_sens.value = int(_draft.get("camera_rotate_sensitivity", 100))
	_lbl_rot_val.text = "%d%%" % int(_sld_rot_sens.value)
	_sld_zoom_sens.value = int(_draft.get("camera_zoom_sensitivity", 100))
	_lbl_zoom_val.text = "%d%%" % int(_sld_zoom_sens.value)

	var inv := bool(_draft.get("invert_y", false))
	_chk_invert_y.button_pressed = inv
	_chk_invert_y.text = "开启" if inv else "关闭"
	_syncing_ui = false


func _refresh_save_tab() -> void:
	var summary := _save_manager.get_save_summary() if _save_manager != null else {"exists": false, "valid": false, "ended": false}
	var valid := bool(summary.get("valid", false))
	var ended := bool(summary.get("ended", false))
	if valid:
		var pname := String(summary.get("player_name", "")).strip_edges()
		var age_v := int(summary.get("age", 10))
		var season_v := String(summary.get("season", "春"))
		var head := ("%s · " % pname) if pname != "" else ""
		_lbl_save_status.text = "当前存档：%s%d岁 · %s%s" % [head, age_v, season_v, "（已抵达终点）" if ended else ""]
	else:
		_lbl_save_status.text = "当前存档：%s" % String(summary.get("reason", "暂无存档"))

	if _context_mode == "in_game":
		_btn_save_continue.visible = true
		_btn_save_continue.text = "继续当前旅途"
		_btn_save_continue.disabled = false
		_btn_save_return_menu.visible = true
	else:
		_btn_save_continue.visible = true
		_btn_save_continue.text = "继续旅程"
		_btn_save_continue.disabled = (not valid) or ended
		_btn_save_return_menu.visible = false

	_btn_save_export.disabled = not valid
	_btn_save_import.disabled = false


func _on_apply_pressed() -> void:
	if _settings == null:
		return
	var disp_changed := GameSettings.display_changed(_committed_snapshot, _draft)
	if disp_changed:
		_pre_display_snapshot = _committed_snapshot.duplicate(true)
	_settings.load_from_dict(_draft)
	_settings.apply_to_engine(get_viewport(), _camera_rig, true, _sun_light, _world_env)

	if disp_changed:
		_display_confirm_timer = 15.0
		_display_confirm_active = true
		_display_confirm_overlay.visible = true
		_display_keep_btn.grab_focus()
		return

	_commit_and_persist()


func _mark_custom_quality() -> void:
	_draft["quality"] = "custom"
	var custom_idx := GameSettings.QUALITY_PRESETS.find("custom")
	if custom_idx >= 0 and _opt_quality != null:
		_syncing_ui = true
		_opt_quality.select(custom_idx)
		_syncing_ui = false


func _confirm_display_change() -> void:
	_display_confirm_active = false
	_display_confirm_overlay.visible = false
	_commit_and_persist()


func _revert_display_change() -> void:
	_display_confirm_active = false
	_display_confirm_overlay.visible = false
	if not _pre_display_snapshot.is_empty():
		_draft = _pre_display_snapshot.duplicate(true)
		_settings.load_from_dict(_draft)
		_settings.apply_to_engine(get_viewport(), _camera_rig, true, _sun_light, _world_env)
		_sync_controls_from_draft()
		_set_status("未确认显示更改，已自动恢复原画面设置。", false)


func _commit_and_persist() -> void:
	var res := _settings.save_to_disk()
	_committed_snapshot = _settings.snapshot()
	settings_applied.emit(_committed_snapshot)
	if bool(res["ok"]):
		_set_status("设置已应用并保存。", false)
	else:
		_set_status("设置已应用，但写入配置文件失败：" + String(res.get("reason", "")), true)


func _on_restore_defaults_pressed() -> void:
	# 仅还原设置，绝不清除游戏存档
	_draft = GameSettings.make_defaults()
	_sync_controls_from_draft()
	_set_status("已填入默认设置（点击「应用」后生效，不会影响游戏存档）。", false)


func _on_export_save_pressed() -> void:
	_file_dialog_mode = "export"
	_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.title = "导出《麦穗之旅》存档"
	_file_dialog.current_file = "wheat_love_save_export.json"
	_file_dialog.popup_centered()


func _on_import_save_pressed() -> void:
	_file_dialog_mode = "import"
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.title = "选择要导入的存档文件"
	_file_dialog.popup_centered()


func _on_file_selected(path: String) -> void:
	if _save_manager == null:
		return
	if _file_dialog_mode == "export":
		var res := _save_manager.export_save_to_path(path)
		if bool(res["ok"]):
			_set_status("存档已导出至：" + path, false)
		else:
			_set_status("导出失败：" + String(res.get("reason", "")), true)
	elif _file_dialog_mode == "import":
		if _save_manager.has_save():
			_pending_import_path = path
			_import_confirm_label.text = "即将从 %s 导入存档，这会覆盖当前已有进度。是否确认？" % path.get_file()
			_import_confirm_overlay.visible = true
		else:
			_execute_import(path)


func _close_import_confirm() -> void:
	_pending_import_path = ""
	if _import_confirm_overlay != null:
		_import_confirm_overlay.visible = false


func _execute_import(path: String) -> void:
	if _save_manager == null or path == "":
		return
	var res := _save_manager.import_save_from_path(path)
	if bool(res["ok"]):
		_refresh_save_tab()
		save_imported.emit(res.get("summary", {}))
		_set_status("存档校验通过并已导入。", false)
	else:
		_set_status("导入失败：" + String(res.get("reason", "")), true)


func _set_status(msg: String, is_err: bool = false) -> void:
	if _status_label == null:
		return
	_status_label.text = msg
	_status_label.add_theme_color_override("font_color", MenuThemeFactory.DANGER_RUST if is_err else MenuThemeFactory.SAGE_GREEN)
