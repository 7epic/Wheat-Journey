class_name WorldDialogueDirector
extends Control
## 贴身 3D 人物逐框漫画对话编排器：
## 1) 旅伴主动对话：旅伴先弹开口框 -> 玩家身边弹回应选项框 -> 玩家说出所选台词 -> 旅伴身边逐框弹出回复
## 2) 送礼 / 拿取 / 亲密动作 / 道别 / 事件旅伴反应：直接从 3D 旅伴身旁弹出带尖角对话框，不再只藏在左下角日志

signal chat_option_committed(topic_idx: int, option_idx: int)
signal conversation_closed()

enum ChatStage {
	IDLE = 0,
	NPC_OPEN = 1,       # 旅伴先说话，等待玩家点「回应」
	PLAYER_CHOOSE = 2,  # 玩家身旁弹出 3 个回应选项供选择
	POST_EXCHANGE = 3,  # 玩家先说所选台词，随后旅伴逐框弹出回复
}

var _session: JourneySession
var _stage: ChatStage = ChatStage.IDLE
var _topic_idx: int = 0
var _topic_data: Dictionary = {}

# 两只独立贴身漫画对话框（一只贴旅伴，一只贴玩家，自动防重叠）
var npc_card: SpeechBubbleCard
var player_card: SpeechBubbleCard

# 逐框播放队列：[{ "speaker": "player"|"npc", "name": String, "text": String, "duration": float }]
var _queue: Array[Dictionary] = []
var _current_line: Dictionary = {}
var _line_timer: float = 0.0
var _last_usec: int = 0

var _npc_pos: Vector2 = Vector2.ZERO
var _npc_pos_ready: bool = false
var _npc_anchor_kind: String = "companion"
var _last_enc_pos: Vector2 = Vector2.ZERO
var _has_last_enc_pos: bool = false
var _player_pos: Vector2 = Vector2.ZERO
var _player_pos_ready: bool = false
var _last_vp_size: Vector2 = Vector2(1920, 1080)
var _last_right_limit: float = 1440.0


func build() -> void:
	name = "WorldDialogueDirector"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	npc_card = SpeechBubbleCard.new()
	npc_card.name = "NpcSpeechCard"
	npc_card.visible = false
	npc_card.bubble_clicked.connect(_on_npc_card_clicked)
	add_child(npc_card)

	player_card = SpeechBubbleCard.new()
	player_card.name = "PlayerSpeechCard"
	player_card.visible = false
	player_card.bubble_clicked.connect(_on_player_card_clicked)
	add_child(player_card)


func is_interactive_choice_open() -> bool:
	## 旅伴正在等玩家阅读开口话或选择回应选项（且气泡实际可见）-> 触发 0.1× 全局缓速
	var any_card_vis := (npc_card != null and npc_card.visible) or (player_card != null and player_card.visible)
	return visible and any_card_vis and (_stage == ChatStage.NPC_OPEN or _stage == ChatStage.PLAYER_CHOOSE)


func is_chat_active() -> bool:
	return visible and _stage != ChatStage.IDLE


func is_point_inside(screen_pos: Vector2) -> bool:
	if not visible:
		return false
	if npc_card != null and npc_card.visible and npc_card.get_bubble_global_rect().has_point(screen_pos):
		return true
	if player_card != null and player_card.visible and player_card.get_bubble_global_rect().has_point(screen_pos):
		return true
	return false


func start_companion_chat(session: JourneySession, topic_idx: int) -> void:
	if session == null or session.companion == null:
		return
	_session = session
	_topic_idx = topic_idx
	var topics := ContentLibrary.get_chat_topics()
	_topic_data = (topics[clampi(topic_idx, 0, topics.size() - 1)] as Dictionary).duplicate(true)
	_queue.clear()
	_current_line.clear()
	_line_timer = 0.0
	_npc_pos_ready = false
	_player_pos_ready = false
	_stage = ChatStage.NPC_OPEN
	visible = true

	_render_npc_opening()


func show_companion_reaction(speaker_name: String, narrative: String, extra_clue: String = "") -> void:
	## 送礼 / 拿取 / 亲密动作 / 事件旅伴反应：直接从旅伴身边逐框弹出说话气泡
	var clean := narrative.strip_edges()
	if clean == "":
		return
	if extra_clue.strip_edges() != "":
		clean += "\n" + extra_clue.strip_edges()
	show_world_speech("npc", speaker_name, clean, "companion", true)


func show_world_speech(speaker: String, speaker_name: String, narrative: String, anchor_kind: String = "companion", replace_existing: bool = false) -> void:
	## 通用人物头顶气泡：支持主角、同行旅伴、以及路边/篝火/城镇偶遇 NPC
	var clean := narrative.strip_edges()
	if clean == "":
		return
	if _stage == ChatStage.NPC_OPEN or _stage == ChatStage.PLAYER_CHOOSE:
		return
	var lines := _split_into_beats(clean)
	if lines.is_empty():
		return
	var sp := "player" if speaker == "player" else "npc"
	var ak := anchor_kind if anchor_kind != "" else ("player" if sp == "player" else "companion")
	var already_playing := (visible and _stage == ChatStage.POST_EXCHANGE and not _current_line.is_empty())
	if replace_existing or not already_playing:
		_queue.clear()
	for ln in lines:
		_queue.append({
			"speaker": sp,
			"name": speaker_name,
			"text": ln,
			"anchor_kind": ak,
			"duration": clampf(2.6 + float(ln.length()) * 0.075, 3.2, 6.2),
		})
	_stage = ChatStage.POST_EXCHANGE
	visible = true
	if replace_existing or not already_playing:
		_npc_pos_ready = false
		_player_pos_ready = false
		_pop_next_queued_beat()


func on_chat_result_received(chosen_label: String, res: Dictionary, session: JourneySession) -> void:
	## 玩家选定回应后：先在玩家身旁弹所选台词框，随后逐框在旅伴身旁弹出回复框
	_session = session
	_queue.clear()
	var player_nm := session.player_name if (session != null and session.player_name.strip_edges() != "") else "我"
	var comp_nm := session.companion.npc_name if (session != null and session.companion != null) else "旅伴"

	if chosen_label.strip_edges() != "":
		_queue.append({
			"speaker": "player",
			"name": player_nm,
			"text": "「%s」" % chosen_label.strip_edges(),
			"duration": clampf(1.4 + float(chosen_label.length()) * 0.045, 1.8, 3.2),
		})

	var reply := String(res.get("narrative", "")).strip_edges()
	var beats := _split_into_beats(reply)
	var tier := String(res.get("tier_label", ""))
	for i in range(beats.size()):
		var tag := (" · %s" % tier) if (i == 0 and tier != "") else ""
		_queue.append({
			"speaker": "npc",
			"name": comp_nm + tag,
			"text": beats[i],
			"duration": clampf(2.8 + float(beats[i].length()) * 0.075, 3.6, 6.2),
		})

	_stage = ChatStage.POST_EXCHANGE
	visible = true
	_pop_next_queued_beat()


func cancel_interactive_chat() -> void:
	if _stage == ChatStage.NPC_OPEN or _stage == ChatStage.PLAYER_CHOOSE:
		close_all()


func close_all() -> void:
	var was_open := visible or _stage != ChatStage.IDLE
	_stage = ChatStage.IDLE
	_queue.clear()
	_current_line.clear()
	_line_timer = 0.0
	if npc_card != null:
		npc_card.visible = false
	if player_card != null:
		player_card.visible = false
	visible = false
	if was_open:
		conversation_closed.emit()


func advance_opening_to_choices() -> void:
	if _stage != ChatStage.NPC_OPEN:
		return
	_stage = ChatStage.PLAYER_CHOOSE
	_render_player_choices()


func _render_npc_opening() -> void:
	var comp_nm := _session.companion.npc_name if (_session != null and _session.companion != null) else "旅伴"
	var topic_title := String(_topic_data.get("title", "闲聊"))
	npc_card.setup_theme("npc", "%s · %s" % [comp_nm, topic_title])
	npc_card.set_dimmed(false)
	npc_card.clear_content()

	var prompt := String(_topic_data.get("prompt", ""))
	var lbl := UiThemeHelper.style_label(Label.new(), 14, UiThemeHelper.INK_DARK)
	lbl.text = "「%s」" % prompt
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	npc_card.content_box.add_child(lbl)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 8)
	npc_card.content_box.add_child(footer)

	var btn_cancel := UiThemeHelper.make_button("先不聊了", 86, false)
	btn_cancel.pressed.connect(close_all)
	footer.add_child(btn_cancel)

	var btn_reply := UiThemeHelper.make_button("回应 ▸", 94, true)
	btn_reply.pressed.connect(advance_opening_to_choices)
	footer.add_child(btn_reply)

	npc_card.fit_to_width(350.0)
	npc_card.visible = true
	npc_card.play_pop_in()
	player_card.visible = false


func _render_player_choices() -> void:
	# 旅伴的开口框保留在身旁略微柔化，去掉底部按钮避免干扰，方便玩家对照着选回应
	var comp_nm := _session.companion.npc_name if (_session != null and _session.companion != null) else "旅伴"
	var topic_title := String(_topic_data.get("title", "闲聊"))
	npc_card.setup_theme("npc", "%s · %s" % [comp_nm, topic_title])
	npc_card.clear_content()
	var prompt_lbl := UiThemeHelper.style_label(Label.new(), 13, UiThemeHelper.INK_DARK)
	prompt_lbl.text = "「%s」" % String(_topic_data.get("prompt", ""))
	prompt_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	npc_card.content_box.add_child(prompt_lbl)
	npc_card.fit_to_width(324.0)
	npc_card.set_dimmed(true)
	npc_card.visible = true

	# 在玩家身旁弹出玩家回应对话框（淡青玉色，尖尾指向玩家头部）
	var player_nm := _session.player_name if (_session != null and _session.player_name.strip_edges() != "") else "我"
	var cost_txt := CompanionSystem.format_interaction_cost("chat")
	player_card.setup_theme("player", "%s 回应" % player_nm)
	player_card.set_dimmed(false)
	player_card.clear_content()
	if cost_txt != "":
		var cost_lbl := UiThemeHelper.style_label(Label.new(), 11, Color(0.28, 0.46, 0.34, 0.92))
		cost_lbl.text = "消耗：%s" % cost_txt
		player_card.content_box.add_child(cost_lbl)

	var opts := [_topic_data.get("opt_a", {}), _topic_data.get("opt_b", {}), _topic_data.get("opt_c", {})]
	for i in range(3):
		var o: Dictionary = opts[i] as Dictionary
		var raw_label := String(o.get("label", ""))
		var stat_tag := ("（%s）" % ContentLibrary.get_stat_label(String(o["stat"]))) if o.has("stat") else "（倾听）"
		var btn := UiThemeHelper.make_button(raw_label + stat_tag, 300, true)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var idx := i
		var cap_label := raw_label
		btn.pressed.connect(func():
			_on_player_option_selected(idx, cap_label)
		)
		player_card.content_box.add_child(btn)

	var row_back := HBoxContainer.new()
	row_back.alignment = BoxContainer.ALIGNMENT_END
	player_card.content_box.add_child(row_back)
	var btn_close := UiThemeHelper.make_button("先不聊了", 92, false)
	btn_close.pressed.connect(close_all)
	row_back.add_child(btn_close)

	player_card.fit_to_width(390.0)
	player_card.visible = true
	player_card.play_pop_in()


var _pending_chosen_label: String = ""


func _on_player_option_selected(option_idx: int, chosen_label: String) -> void:
	_pending_chosen_label = chosen_label
	# 立即退出交互选择态并隐藏选择框：若 companion_chat 成功则由 on_chat_result_received 接管，若被拒绝也不会卡死 0.1× 缓速
	_stage = ChatStage.IDLE
	visible = false
	npc_card.visible = false
	player_card.visible = false
	chat_option_committed.emit(_topic_idx, option_idx)


func get_last_chosen_label() -> String:
	return _pending_chosen_label


func _pop_next_queued_beat() -> void:
	if _queue.is_empty():
		close_all()
		return
	_current_line = _queue.pop_front()
	_line_timer = float(_current_line.get("duration", 3.6))
	_last_usec = Time.get_ticks_usec()

	var is_player := String(_current_line.get("speaker", "npc")) == "player"
	var next_ak := String(_current_line.get("anchor_kind", "companion"))
	if not is_player and next_ak != _npc_anchor_kind:
		_npc_anchor_kind = next_ak
		_npc_pos_ready = false
	var card: SpeechBubbleCard = player_card if is_player else npc_card
	var other: SpeechBubbleCard = npc_card if is_player else player_card

	# 前一句可淡去隐藏，保持画面干净、一次只聚焦当前开口的人（一个框一个框弹）
	other.visible = false
	card.setup_theme("player" if is_player else "npc", String(_current_line.get("name", "")))
	card.set_dimmed(false)
	card.clear_content()

	var body := UiThemeHelper.style_label(Label.new(), 14, UiThemeHelper.INK_DARK)
	body.text = String(_current_line.get("text", ""))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.content_box.add_child(body)

	var hint := UiThemeHelper.style_label(Label.new(), 11, UiThemeHelper.INK_MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.text = "点击继续 ▸" if not _queue.is_empty() else "点击收起"
	card.content_box.add_child(hint)

	card.fit_to_width(340.0)
	card.visible = true
	card.play_pop_in()


func _on_npc_card_clicked() -> void:
	if _stage == ChatStage.NPC_OPEN:
		advance_opening_to_choices()
	elif _stage == ChatStage.POST_EXCHANGE:
		_pop_next_queued_beat()


func _on_player_card_clicked() -> void:
	if _stage == ChatStage.POST_EXCHANGE:
		_pop_next_queued_beat()


func _process(_delta: float) -> void:
	if _stage != ChatStage.POST_EXCHANGE or not visible:
		return
	var now_usec := Time.get_ticks_usec()
	var real_dt := 0.016 if _last_usec <= 0 else clampf(float(now_usec - _last_usec) / 1000000.0, 0.004, 0.1)
	_last_usec = now_usec
	_line_timer -= real_dt
	if _line_timer <= 0.0:
		_pop_next_queued_beat()


func update_anchors(player_anchor: Dictionary, comp_anchor: Dictionary, vp_size: Vector2, right_limit_x: float, bag_top_y: float = 1080.0, enc_anchor: Dictionary = {}) -> void:
	_last_vp_size = vp_size
	_last_right_limit = right_limit_x
	if bool(enc_anchor.get("visible", false)):
		_last_enc_pos = enc_anchor.get("pos", _last_enc_pos)
		_has_last_enc_pos = true
	if not visible:
		return

	var p_sp: Vector2 = player_anchor.get("pos", Vector2(vp_size.x * 0.42, vp_size.y * 0.56)) if bool(player_anchor.get("visible", false)) else Vector2(vp_size.x * 0.42, vp_size.y * 0.56)
	var c_sp: Vector2
	if _npc_anchor_kind == "encounter":
		if bool(enc_anchor.get("visible", false)):
			c_sp = enc_anchor.get("pos", Vector2(vp_size.x * 0.56, vp_size.y * 0.50))
		elif _has_last_enc_pos:
			c_sp = _last_enc_pos
		else:
			c_sp = Vector2(p_sp.x + 110.0, p_sp.y - 16.0)
	else:
		c_sp = comp_anchor.get("pos", Vector2(vp_size.x * 0.54, vp_size.y * 0.52)) if bool(comp_anchor.get("visible", false)) else Vector2(vp_size.x * 0.54, vp_size.y * 0.52)

	var both_vis := npc_card.visible and player_card.visible
	var comp_on_right := (c_sp.x >= p_sp.x)

	if npc_card.visible:
		# 旅伴默认往外侧（通常是右侧，背包上方开阔天空）舒展，绝不压住身旁的主角
		var pos_n := _place_card_near_head(npc_card, c_sp, comp_on_right, vp_size, right_limit_x, bag_top_y, 114.0)
		if not _npc_pos_ready:
			_npc_pos = pos_n
			_npc_pos_ready = true
		elif _npc_pos.distance_to(pos_n) > 2.5:
			_npc_pos = _npc_pos.lerp(pos_n, 0.24)
		npc_card.position = _npc_pos.round()

	if player_card.visible:
		# 玩家默认往外侧（通常是左侧）舒展，与旅伴左右对称展开对话
		var pos_p := _place_card_near_head(player_card, p_sp, not comp_on_right, vp_size, right_limit_x, bag_top_y, 114.0)
		if both_vis:
			var rn := Rect2(npc_card.position, npc_card.size).grow(8.0)
			var rp := Rect2(pos_p, player_card.size)
			if rn.intersects(rp):
				var alt_y := clampf(rn.end.y + 10.0, 114.0, maxf(114.0, vp_size.y - player_card.size.y - 16.0))
				if alt_y + player_card.size.y <= vp_size.y - 14.0 and absf(alt_y - pos_p.y) < 300.0:
					pos_p.y = alt_y
		if not _player_pos_ready:
			_player_pos = pos_p
			_player_pos_ready = true
		elif _player_pos.distance_to(pos_p) > 2.5:
			_player_pos = _player_pos.lerp(pos_p, 0.24)
		player_card.position = _player_pos.round()


func _place_card_near_head(card: SpeechBubbleCard, head_sp: Vector2, prefer_right: bool, vp_size: Vector2, right_limit_x: float, bag_top_y: float, min_y: float) -> Vector2:
	var sz := card.size
	var gap := 16.0
	# 气泡略向上抬到头侧（贴合「从嘴/头旁冒出」的漫画观感）
	var ty := clampf(head_sp.y - sz.y * 0.68, min_y, maxf(min_y, vp_size.y - sz.y - 18.0))
	# 若气泡底边完全在右下角背包面板上方，则右侧可使用整屏宽度，不必被背包左缘硬挤到主角身上
	var eff_right := (vp_size.x - 18.0) if (ty + sz.y <= bag_top_y - 14.0) else (right_limit_x - 14.0)

	var put_right := prefer_right
	if put_right and head_sp.x + gap + sz.x > eff_right:
		put_right = false
	elif (not put_right) and head_sp.x - gap - sz.x < 18.0:
		put_right = true

	var tx := (head_sp.x + gap) if put_right else (head_sp.x - gap - sz.x)
	tx = clampf(tx, 18.0, maxf(18.0, eff_right - sz.x))

	var tail_ratio := clampf((head_sp.y - ty) / maxf(sz.y, 1.0), 0.24, 0.78)
	card.set_tail(SpeechBubbleCard.TailSide.LEFT if put_right else SpeechBubbleCard.TailSide.RIGHT, tail_ratio)
	return Vector2(tx, ty)


static func _split_into_beats(raw: String) -> Array[String]:
	var out: Array[String] = []
	for seg in raw.split("\n", false):
		var s := seg.strip_edges()
		if s != "":
			out.append(s)
	return out
