class_name TutorialPanel
extends Control
## 独立暖纸风格「旅途教程」面板（支持从主菜单与局内暂停菜单随时打开，4 分类清晰速览全部核心操作与玩法机制）

signal closed()

const TAB_TITLES: Array[String] = ["操作与镜头", "背包与采集", "生存与站点", "旅伴与终局"]

var _paper_panel: PanelContainer
var _scroll: ScrollContainer
var _tab_buttons: Array[Button] = []
var _tab_pages: Array[VBoxContainer] = []
var _btn_close: Button
var _active_tab: int = 0
var _origin_mode: String = "main_menu"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = MenuThemeFactory.build_theme()
	_build_ui()
	visible = false


func _gui_input(event: InputEvent) -> void:
	# 滚轮与点击严格停留在教程层，不穿透到背景 3D 相机
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			accept_event()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.12, 0.10, 0.07, 0.16)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	# 左侧 50% 暖米色信纸面板（右侧完整保留 3D 麦田行路风景，适配 1280x720 与 1920x1080）
	_paper_panel = PanelContainer.new()
	_paper_panel.name = "TutorialPaperPanel"
	_paper_panel.anchor_left = 0.0
	_paper_panel.anchor_top = 0.0
	_paper_panel.anchor_right = 0.50
	_paper_panel.anchor_bottom = 1.0
	_paper_panel.offset_left = 40.0
	_paper_panel.offset_top = 36.0
	_paper_panel.offset_right = 0.0
	_paper_panel.offset_bottom = -36.0
	_paper_panel.custom_minimum_size = Vector2(620.0, 0.0)
	_paper_panel.add_theme_stylebox_override("panel", MenuThemeFactory.make_paper_style(0.95, 8, 1, MenuThemeFactory.BORDER_FINE))
	add_child(_paper_panel)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 14)
	_paper_panel.add_child(root_box)

	var header := Label.new()
	header.name = "TutorialTitle"
	header.text = "旅途教程"
	header.add_theme_font_override("font", MenuThemeFactory.get_title_font())
	header.add_theme_font_size_override("font_size", 40)
	header.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
	root_box.add_child(header)

	var sub := Label.new()
	sub.text = "沿麦田一路向前，在行走、拾荒与相遇中走完自己的一生"
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
	root_box.add_child(sub)

	var tab_row := HBoxContainer.new()
	tab_row.name = "TutorialTabs"
	tab_row.add_theme_constant_override("separation", 10)
	root_box.add_child(tab_row)

	for i in range(TAB_TITLES.size()):
		var tb := Button.new()
		tb.name = "TutTab_%d" % i
		tb.text = TAB_TITLES[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(124.0, 44.0)
		tb.add_theme_font_size_override("font_size", 20)
		var idx := i
		tb.pressed.connect(func(): _switch_tab(idx))
		tab_row.add_child(tb)
		_tab_buttons.append(tb)

	root_box.add_child(HSeparator.new())

	_scroll = ScrollContainer.new()
	_scroll.name = "TutorialScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_box.add_child(_scroll)

	var host := VBoxContainer.new()
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.add_theme_constant_override("separation", 14)
	_scroll.add_child(host)

	_tab_pages.append(_build_page(host, [
		["拾取与就地补给", "点击路边发光的物资即可停步捡起，也可以直接拖进右下角背包。\n按住 Shift 点击路边的清水或食物，能当场饮用或吃下，不占背包空间。"],
		["整理背包与使用", "在背包里按住左键拖拽物品，拖动时滚动滚轮可旋转摆位。\n右键点击物品可食用、穿戴、在城镇出售，或拆解已损坏的装备。"],
		["自由视角与回正", "在画面空白处按住右键拖动可环绕观察沿途风景，滚轮缩放远近。\n按 R、Home、鼠标中键，或点击顶栏「回正」即可让镜头平滑归位。"],
		["节奏与存读档", "顶栏可随时暂停、切换行路移速（慢走 / 正常 / 快走），也支持多槽位手动「存档」与「读档」。\n按 ESC 可打开暂停菜单或关闭当前界面。"],
	]))

	_tab_pages.append(_build_page(host, [
		["敞口物理背包", "背包没有固定格子，物品会真实堆叠并受重力影响——转动角度、错落摆放能装下更多东西。\n装得太满时，多出的物资可能会从袋口或边缘滑落，记得适时整理或换更大的包。"],
		["工具采集与制作", "路边的木材、动物素材与黏土需要穿戴对应工具才能采集，每次采集会消耗工具耐久。\n在篝火或城镇的「制作」面板里，可以查看所需材料、学识门槛与成品售价，把基础材料做成器物或工具；每次制作会消耗 2 点饱腹与 1 点体力。"],
		["衣物穿戴与修整", "点击背包右上角「穿戴」可管理帽子、外套、裤子、鞋子与工具。\n长途跋涉会逐渐磨损衣物与背包；耐久耗尽的装备不会凭空消失，可在站点拆解回收材料。"],
	]))

	_tab_pages.append(_build_page(host, [
		["饮水、饱腹、体力与精神", "赶路会持续消耗四项状态：夏日更易口渴，冬寒更耗体力，备好合季衣物与补给能走得更稳。\n若某项状态长期见底，随时可能体力不支倒在路上。"],
		["行善与绝处逢生", "旅途中做出的每一次善意抉择都会积累道德。\n万一陷入绝境倒下，平时积下的善缘或许会引来路过的好心旅人出手相助，帮你稳住状态，你也可以趁此邀请对方同行。"],
		["篝火与沿途城镇", "路边燃起篝火时，点击即可走过去歇脚、制作物资，也有机会结识有缘的旅人。\n行至沿途城镇时，可进旅店休息并迎来季节更替，或在集市买卖、四处闲逛寻觅志同道合的伙伴。"],
	]))

	_tab_pages.append(_build_page(host, [
		["与旅伴相处", "结伴同行后，直接点击身旁的旅伴即可打开互动：聊聊近况、做出亲密动作，或打开对方的随身背包。\n在背包界面中，可以直接把物品从自己包里拖给对方作为礼物，或从对方包里拿取所需物资。"],
		["心意、牵手与主动搭话", "投其所好的礼物、贴心的对话与完成对方的小心愿，都能让彼此渐渐走近；牵手之后两人便会一路并肩拉手前行。\n即便你许久没主动开口，旅伴也会在路上主动找你搭话。"],
		["离别挽留与麦穗之约", "天下没有不散的筵席，当旅伴提出道别时，你可以选择开口挽留——彼此情谊越深，对方留下再陪你走一程的机会就越大。\n在「动作」中向心仪的旅伴「郑重表白」，若对方欣然应允，便会携手迎来属于你们的终局。"],
	]))

	root_box.add_child(HSeparator.new())

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 12)
	root_box.add_child(footer)

	var hint := Label.new()
	hint.text = "按 ESC 亦可随时关闭"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_font_size_override("font_size", 17)
	hint.add_theme_color_override("font_color", MenuThemeFactory.INK_MUTED)
	footer.add_child(hint)

	_btn_close = Button.new()
	_btn_close.name = "CloseTutorialBtn"
	_btn_close.text = "我知道了"
	_btn_close.custom_minimum_size = Vector2(144.0, 46.0)
	_btn_close.add_theme_font_size_override("font_size", 20)
	_btn_close.add_theme_stylebox_override("normal", MenuThemeFactory.make_flat_button_style(Color(0.92, 0.83, 0.64, 0.96), MenuThemeFactory.GOLD_ACCENT, 1, 4))
	_btn_close.pressed.connect(close_panel)
	footer.add_child(_btn_close)

	_switch_tab(0)


func _build_page(host: VBoxContainer, cards: Array) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 14)
	host.add_child(page)
	for entry in cards:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_style := MenuThemeFactory.make_paper_style(0.84, 6, 1, Color(0.76, 0.70, 0.59, 0.78))
		card_style.content_margin_left = 18.0
		card_style.content_margin_right = 18.0
		card_style.content_margin_top = 14.0
		card_style.content_margin_bottom = 14.0
		card.add_theme_stylebox_override("panel", card_style)

		var inner := VBoxContainer.new()
		inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.add_theme_constant_override("separation", 8)
		card.add_child(inner)

		var ttl := Label.new()
		ttl.text = String(entry[0])
		ttl.add_theme_font_override("font", MenuThemeFactory.get_title_font())
		ttl.add_theme_font_size_override("font_size", 24)
		ttl.add_theme_color_override("font_color", MenuThemeFactory.INK_PRIMARY)
		inner.add_child(ttl)

		var body := Label.new()
		body.text = String(entry[1])
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_theme_font_size_override("font_size", 19)
		body.add_theme_color_override("font_color", MenuThemeFactory.INK_BROWN)
		inner.add_child(body)

		page.add_child(card)
	return page


func _switch_tab(idx: int) -> void:
	_active_tab = clampi(idx, 0, _tab_pages.size() - 1)
	if _scroll != null:
		_scroll.scroll_vertical = 0
	for i in range(_tab_pages.size()):
		_tab_pages[i].visible = (i == _active_tab)
		var tb := _tab_buttons[i]
		if i == _active_tab:
			tb.add_theme_stylebox_override("normal", MenuThemeFactory.make_flat_button_style(Color(0.93, 0.85, 0.68, 0.96), MenuThemeFactory.GOLD_ACCENT, 1, 4))
		else:
			tb.remove_theme_stylebox_override("normal")


func open_panel(origin_mode: String = "main_menu", tab_idx: int = 0) -> void:
	_origin_mode = origin_mode
	_switch_tab(tab_idx)
	visible = true
	if _btn_close != null:
		_btn_close.grab_focus()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func get_origin_mode() -> String:
	return _origin_mode
