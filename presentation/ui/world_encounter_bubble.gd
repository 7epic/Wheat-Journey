class_name WorldEncounterBubble
extends Control
## 贴身 3D NPC 偶遇气泡与非遮挡轻量站点工具条（替代居中文字大弹窗，把舞台还给 3D 淡入淡出人物与风景！）

signal life_event_option_picked(option_idx: int)
signal life_event_claim_reward(idx: int, direct_consume: bool)
signal life_event_discard_reward(idx: int)
signal life_event_closed()
signal companion_reaction_spoken(speaker_name: String, text: String)

signal station_rest_clicked()
signal station_hangout_clicked(hangout_id: String)
signal station_buy_clicked(item_id: String)
signal station_invite_clicked()
signal station_decline_clicked()
signal station_leave_clicked()
signal craft_requested(recipe_id: String)
signal sell_instance_requested(uid: int)
signal warehouse_deposit_requested(bag_uid: int)
signal warehouse_withdraw_requested(wh_uid: int)
signal warehouse_upgrade_requested()
signal warehouse_toggle_requested()

var _session: JourneySession
var _mode: String = "" # "" | "life_event" | "campfire" | "town"
var _last_event_result: Dictionary = {}
var _confirm_switch: bool = false
var _show_market: bool = false
var _show_hangout: bool = false
var _show_craft: bool = false
var _show_sell: bool = false
var _show_warehouse: bool = false
var _npc_approaching: bool = false
var _npc_label: String = ""

# 1) 贴在 3D 偶遇 NPC / 站点候选人身旁的漫画对话框（带尖角指向说话人头部）+ 玩家回应选项气泡
var npc_bubble: SpeechBubbleCard
var _npc_body: VBoxContainer
var _player_choice_bubble: SpeechBubbleCard
var _player_choice_pos: Vector2 = Vector2.ZERO
var _player_choice_pos_ready: bool = false
var _npc_bubble_pos: Vector2 = Vector2.ZERO
var _npc_bubble_pos_ready: bool = false

# 2) 城镇期间紧凑停靠条
var station_dock: PanelContainer
var _dock_title: Label
var _dock_body: VBoxContainer

# 3) 篝火旁世界锚定悬浮气泡组（制作 / 出售 / 休息 / 离开）与展开子气泡
const CAMPFIRE_PILL_SHADER_PATH := "res://assets/shaders/ui_campfire_pill.gdshader"
var _campfire_cluster: _CampfireArcCluster
var _campfire_pills: Array[Button] = []
var _campfire_sub_bubble: PanelContainer
var _campfire_sub_body: VBoxContainer


class _CampfireArcCluster extends Control:
	## 绕篝火弧形装饰细金丝与微光节点（不拦截鼠标）
	var anchor_points: Array[Vector2] = []
	var place_left: bool = false

	func _draw() -> void:
		if anchor_points.size() < 2:
			return
		var arc_pts := PackedVector2Array()
		var segs := 28
		var p0 := anchor_points[0]
		var p3 := anchor_points[anchor_points.size() - 1]
		var mid_y := (p0.y + p3.y) * 0.5
		var bend_x := -54.0 if place_left else 54.0
		var ctrl := Vector2((p0.x + p3.x) * 0.5 + bend_x, mid_y)
		for i in range(segs + 1):
			var t := float(i) / float(segs)
			var inv := 1.0 - t
			var pt := inv * inv * p0 + 2.0 * inv * t * ctrl + t * t * p3
			arc_pts.append(pt)
		# 柔和外晕金弧 + 极细高光金线
		draw_polyline(arc_pts, Color(0.98, 0.82, 0.48, 0.24), 4.5, true)
		draw_polyline(arc_pts, Color(1.00, 0.92, 0.72, 0.62), 1.4, true)
		for pt in anchor_points:
			var r := 3.6
			var diamond := PackedVector2Array([
				pt + Vector2(0.0, -r),
				pt + Vector2(r, 0.0),
				pt + Vector2(0.0, r),
				pt + Vector2(-r, 0.0),
			])
			draw_colored_polygon(diamond, Color(1.00, 0.90, 0.62, 0.88))
			draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color(0.76, 0.48, 0.20, 0.72), 1.0, true)


func build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	npc_bubble = SpeechBubbleCard.new()
	npc_bubble.name = "NpcSpeechBubble"
	npc_bubble.setup_theme("encounter", "")
	npc_bubble.visible = false
	npc_bubble.bubble_clicked.connect(_on_npc_bubble_clicked)
	add_child(npc_bubble)
	_npc_body = npc_bubble.content_box

	_player_choice_bubble = SpeechBubbleCard.new()
	_player_choice_bubble.name = "EncounterPlayerChoiceBubble"
	_player_choice_bubble.setup_theme("player", "回应")
	_player_choice_bubble.visible = false
	add_child(_player_choice_bubble)

	station_dock = PanelContainer.new()
	station_dock.name = "StationCompactDock"
	station_dock.mouse_filter = Control.MOUSE_FILTER_STOP
	station_dock.position = Vector2(12.0, 114.0)
	station_dock.custom_minimum_size = Vector2(326, 0)
	station_dock.add_theme_stylebox_override("panel", UiThemeHelper.make_panel_style(Color(0.97, 0.94, 0.87, 0.92), 10, 2))
	station_dock.visible = false
	add_child(station_dock)

	var dk_v := VBoxContainer.new()
	dk_v.add_theme_constant_override("separation", 6)
	station_dock.add_child(dk_v)

	_dock_title = UiThemeHelper.style_label(Label.new(), 14, UiThemeHelper.INK_DARK)
	dk_v.add_child(_dock_title)

	_dock_body = VBoxContainer.new()
	_dock_body.add_theme_constant_override("separation", 5)
	dk_v.add_child(_dock_body)

	_campfire_cluster = _CampfireArcCluster.new()
	_campfire_cluster.name = "CampfireBubbleCluster"
	_campfire_cluster.set_anchors_preset(Control.PRESET_FULL_RECT)
	_campfire_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_campfire_cluster.visible = false
	add_child(_campfire_cluster)

	_campfire_sub_bubble = PanelContainer.new()
	_campfire_sub_bubble.name = "CampfireSubBubble"
	_campfire_sub_bubble.mouse_filter = Control.MOUSE_FILTER_STOP
	_campfire_sub_bubble.custom_minimum_size = Vector2(314, 0)
	var sub_style := UiThemeHelper.make_panel_style(Color(0.98, 0.95, 0.89, 0.84), 16, 2)
	sub_style.border_color = Color(0.84, 0.66, 0.38, 0.78)
	_campfire_sub_bubble.add_theme_stylebox_override("panel", sub_style)
	_campfire_sub_bubble.visible = false
	add_child(_campfire_sub_bubble)

	_campfire_sub_body = VBoxContainer.new()
	_campfire_sub_body.add_theme_constant_override("separation", 5)
	_campfire_sub_bubble.add_child(_campfire_sub_body)


var _last_render_stamp: int = -1
var _event_expanded: bool = false
var _event_stage: int = 0 # 0=收起小框 | 1=NPC开口说明 | 2=玩家身边弹选项框 | 3=结果展示
var _last_spoken_comp_reaction: String = ""


func show_mode(kind: String, session: JourneySession) -> void:
	_session = session
	_mode = kind
	_confirm_switch = false
	_show_market = false
	_show_hangout = false
	_show_craft = false
	_show_sell = false
	_show_warehouse = false
	_event_expanded = false
	_event_stage = 0
	_npc_bubble_pos_ready = false
	_player_choice_pos_ready = false
	_last_spoken_comp_reaction = ""
	_last_event_result = session.active_event_result.duplicate(true) if (kind == "life_event" and session != null) else {}
	if not _last_event_result.is_empty():
		_event_expanded = true
		_event_stage = 3
	_last_render_stamp = -1
	visible = (kind in ["life_event", "campfire", "town", "road_candidate"])
	refresh(session)


func close_all() -> void:
	_mode = ""
	_last_event_result.clear()
	_confirm_switch = false
	_show_market = false
	_show_hangout = false
	_show_craft = false
	_show_sell = false
	_show_warehouse = false
	_event_expanded = false
	_event_stage = 0
	_last_spoken_comp_reaction = ""
	_last_render_stamp = -1
	npc_bubble.visible = false
	if _player_choice_bubble != null:
		_player_choice_bubble.visible = false
	station_dock.visible = false
	_campfire_cluster.visible = false
	_campfire_sub_bubble.visible = false
	visible = false


func set_warehouse_open_state(opened: bool) -> void:
	_show_warehouse = opened
	_last_render_stamp = -1
	if _session != null:
		refresh(_session)


func set_life_event_result(res: Dictionary, session: JourneySession) -> void:
	_last_event_result = res.duplicate(true)
	_event_expanded = true
	_event_stage = 3
	_last_render_stamp = -1
	refresh(session)
	var comp_r := String(res.get("companion_reaction", "")).strip_edges()
	if comp_r != "" and comp_r != _last_spoken_comp_reaction and session != null and session.companion != null:
		_last_spoken_comp_reaction = comp_r
		companion_reaction_spoken.emit(session.companion.npc_name, comp_r)


func is_life_event_focused() -> bool:
	var any_vis := (npc_bubble != null and npc_bubble.visible) or (_player_choice_bubble != null and _player_choice_bubble.visible)
	return visible and any_vis and _mode == "life_event" and _event_expanded


func focus_or_expand() -> void:
	if not visible:
		return
	move_to_front()
	if _mode == "life_event" and not _npc_approaching and not _event_expanded:
		_event_expanded = true
		_event_stage = 1
		_last_render_stamp = -1
		refresh(_session)
		npc_bubble.play_pop_in()


func advance_event_to_choices() -> void:
	if _mode == "life_event" and _event_expanded and _event_stage == 1 and _last_event_result.is_empty():
		_event_stage = 2
		_player_choice_pos_ready = false
		_last_render_stamp = -1
		refresh(_session)
		_player_choice_bubble.play_pop_in()


func _on_npc_bubble_clicked() -> void:
	if _mode == "life_event" and not _npc_approaching:
		if not _event_expanded:
			focus_or_expand()
		elif _event_stage == 1 and _last_event_result.is_empty():
			advance_event_to_choices()


func collapse_life_event() -> void:
	if _mode == "life_event" and _event_expanded and _last_event_result.is_empty():
		_event_expanded = false
		_event_stage = 0
		_last_render_stamp = -1
		refresh(_session)


func is_point_inside(screen_pos: Vector2) -> bool:
	if not visible:
		return false
	if npc_bubble.visible and npc_bubble.get_bubble_global_rect().has_point(screen_pos):
		return true
	if _player_choice_bubble != null and _player_choice_bubble.visible and _player_choice_bubble.get_bubble_global_rect().has_point(screen_pos):
		return true
	if station_dock.visible and station_dock.get_global_rect().has_point(screen_pos):
		return true
	if _campfire_sub_bubble.visible and _campfire_sub_bubble.get_global_rect().has_point(screen_pos):
		return true
	if _campfire_cluster.visible:
		for pill in _campfire_pills:
			if is_instance_valid(pill) and pill.visible and pill.get_global_rect().has_point(screen_pos):
				return true
	return false


func update_anchor(enc_anchor: Dictionary, vp_size: Vector2, right_limit_x: float, player_anchor: Dictionary = {}, bag_top_y: float = 1080.0) -> void:
	if not visible:
		return
	if station_dock.visible:
		var dmin := station_dock.get_combined_minimum_size()
		var dock_min_w := 600.0 if (_show_craft or _show_warehouse) else 268.0
		var max_dock_w := maxf(268.0, right_limit_x - 28.0)
		station_dock.size = Vector2(minf(maxf(dmin.x, dock_min_w), max_dock_w), minf(dmin.y, maxf(240.0, vp_size.y - 116.0)))

	var cf_union := Rect2()
	if _campfire_cluster.visible and not _campfire_pills.is_empty():
		var is_town_arc := (_mode == "town")
		var default_anchor := Vector2(right_limit_x * 0.44, vp_size.y * 0.48)
		if is_town_arc and bool(player_anchor.get("visible", false)):
			default_anchor = player_anchor.get("pos", default_anchor)
		var cf_pos: Vector2 = default_anchor if is_town_arc else enc_anchor.get("campfire_pos", default_anchor)
		var pill_count := _campfire_pills.size()
		var pill_w := 126.0 if is_town_arc else 114.0
		var pill_h := 38.0 if is_town_arc else 42.0
		var step_y := 45.0 if is_town_arc else 50.0
		var total_h := float(maxi(0, pill_count - 1)) * step_y + pill_h
		var base_y := clampf(cf_pos.y - total_h * 0.5, 96.0, maxf(96.0, vp_size.y - total_h - 24.0))
		var cf_eff_right := (vp_size.x - 18.0) if (base_y + total_h <= bag_top_y - 14.0) else (right_limit_x - 16.0)
		var wide_sub_open := _campfire_sub_bubble.visible and (_show_craft or _show_warehouse)
		# 城镇 7 颗胶囊放于主角左侧空道，避开右侧旅伴剪影与旅伴气泡；篝火沿火堆右侧排布
		var place_left := is_town_arc or (cf_pos.x + pill_w + 80.0 > cf_eff_right)
		var base_x := (cf_pos.x - pill_w - 64.0) if is_town_arc else ((cf_pos.x - pill_w - 42.0) if place_left else (cf_pos.x + 54.0))
		if is_town_arc and wide_sub_open:
			var sub_w_est := 620.0 if _show_craft else 610.0
			base_x = maxf(base_x, 18.0 + sub_w_est + 18.0)
		base_x = clampf(base_x, 18.0, maxf(18.0, cf_eff_right - pill_w - 6.0))
		var arc_anchors: Array[Vector2] = []
		for i in range(pill_count):
			var pill := _campfire_pills[i]
			if not is_instance_valid(pill):
				continue
			pill.size = Vector2(pill_w, pill_h)
			var t_norm := (float(i) / maxf(1.0, float(pill_count - 1))) * 2.0 - 1.0
			var curve_dx := (1.0 - t_norm * t_norm) * 24.0 - 18.0
			if place_left:
				curve_dx = -curve_dx
			var px := clampf(base_x + curve_dx, 14.0, maxf(14.0, cf_eff_right - pill_w - 6.0))
			var py := clampf(base_y + float(i) * step_y, 94.0, maxf(94.0, vp_size.y - pill_h - 14.0))
			pill.position = Vector2(px, py)
			var pr := Rect2(pill.position, pill.size)
			cf_union = pr if not cf_union.has_area() else cf_union.merge(pr)
			var ax := (px + pill_w + 5.0) if place_left else (px - 5.0)
			arc_anchors.append(Vector2(ax, py + pill_h * 0.5))
		_campfire_cluster.anchor_points = arc_anchors
		_campfire_cluster.place_left = place_left
		_campfire_cluster.queue_redraw()
		if _campfire_sub_bubble.visible:
			var smin := _campfire_sub_bubble.get_combined_minimum_size()
			var wide_sub := _show_craft or _show_warehouse
			var want_w := 620.0 if _show_craft else (610.0 if _show_warehouse else (304.0 if _show_market else 276.0))
			var max_w := maxf(268.0, right_limit_x - 28.0)
			var ssz := Vector2(minf(maxf(smin.x, want_w), max_w), minf(smin.y, maxf(240.0, vp_size.y - 128.0)))
			_campfire_sub_bubble.size = ssz
			var sy := clampf(base_y - (26.0 if wide_sub else 6.0), 96.0, maxf(96.0, vp_size.y - ssz.y - 16.0))
			var sub_eff_right := (vp_size.x - 16.0) if (sy + ssz.y <= bag_top_y - 14.0) else (right_limit_x - 14.0)
			var sx := 18.0 if wide_sub else ((base_x - ssz.x - 18.0) if place_left else (base_x + pill_w + 22.0))
			if sx + ssz.x > sub_eff_right:
				sx = base_x - ssz.x - 18.0
			sx = clampf(sx, 14.0, maxf(14.0, sub_eff_right - ssz.x))
			_campfire_sub_bubble.position = Vector2(sx, sy)
			var sr := Rect2(_campfire_sub_bubble.position, _campfire_sub_bubble.size)
			cf_union = sr if not cf_union.has_area() else cf_union.merge(sr)

	if not npc_bubble.visible:
		return
	var has_npc := bool(enc_anchor.get("has_npc", false))
	var ready := bool(enc_anchor.get("npc_ready", true))
	var approaching := has_npc and not ready
	var nname := String(enc_anchor.get("npc_name", ""))
	if approaching != _npc_approaching or nname != _npc_label:
		_npc_approaching = approaching
		_npc_label = nname
		refresh(_session)

	var sz := npc_bubble.size
	var left_min := 346.0 if station_dock.visible else 18.0
	var tx := (left_min + right_limit_x - sz.x) * 0.5
	var ty := 116.0
	var tail_s := SpeechBubbleCard.TailSide.BOTTOM
	var tail_r := 0.50
	var cf_guard := cf_union.grow(14.0) if cf_union.has_area() else Rect2()
	if has_npc and bool(enc_anchor.get("visible", false)):
		var sp: Vector2 = enc_anchor.get("pos", Vector2(tx, ty))
		var eff_right := (vp_size.x - 18.0) if (sp.y - sz.y * 0.54 + sz.y <= bag_top_y - 14.0) else (right_limit_x - 14.0)
		var cand_list: Array[Dictionary] = []

		# 候选位 1 & 2：若旁边有篝火胶囊，优先向远离篝火的一侧展开；否则优先右侧
		var prefer_left := cf_guard.has_area() and sp.x <= cf_guard.get_center().x
		var side_order := [false, true] if prefer_left else [true, false]
		for put_right in side_order:
			var cx := (sp.x + 14.0) if put_right else (sp.x - sz.x - 14.0)
			if cx >= left_min and cx + sz.x <= eff_right:
				var cy := clampf((sp.y - sz.y - 10.0) if approaching else (sp.y - sz.y * 0.58), 110.0, maxf(110.0, vp_size.y - sz.y - 18.0))
				var ctr := clampf((sp.y - cy) / maxf(sz.y, 1.0), 0.24, 0.76)
				cand_list.append({
					"pos": Vector2(cx, cy),
					"tail": SpeechBubbleCard.TailSide.LEFT if put_right else SpeechBubbleCard.TailSide.RIGHT,
					"ratio": ctr,
				})

		# 候选位 3：正上方（底尖尾直指 NPC 头顶，避开左右两侧篝火按钮）
		var top_y := clampf(sp.y - sz.y - 16.0, 110.0, maxf(110.0, vp_size.y - sz.y - 18.0))
		var top_x := clampf(sp.x - sz.x * 0.5, left_min, maxf(left_min, eff_right - sz.x))
		cand_list.append({
			"pos": Vector2(top_x, top_y),
			"tail": SpeechBubbleCard.TailSide.BOTTOM,
			"ratio": clampf((sp.x - top_x) / maxf(sz.x, 1.0), 0.22, 0.78),
		})

		# 候选位 4：贴在篝火胶囊组正左方或正上方（保证彻底零重叠）
		if cf_guard.has_area():
			var fl_x := clampf(cf_guard.position.x - sz.x - 6.0, left_min, maxf(left_min, eff_right - sz.x))
			var fl_y := clampf(sp.y - sz.y * 0.55, 110.0, maxf(110.0, vp_size.y - sz.y - 18.0))
			if fl_x + sz.x <= cf_guard.position.x:
				cand_list.append({
					"pos": Vector2(fl_x, fl_y),
					"tail": SpeechBubbleCard.TailSide.BOTTOM if sp.y > fl_y + sz.y else (SpeechBubbleCard.TailSide.LEFT if sp.x < fl_x else SpeechBubbleCard.TailSide.RIGHT),
					"ratio": clampf((sp.x - fl_x) / maxf(sz.x, 1.0), 0.22, 0.78),
				})
			var fa_y := cf_guard.position.y - sz.y - 6.0
			if fa_y >= 110.0:
				var fa_x := clampf(sp.x - sz.x * 0.45, left_min, maxf(left_min, eff_right - sz.x))
				cand_list.append({
					"pos": Vector2(fa_x, fa_y),
					"tail": SpeechBubbleCard.TailSide.BOTTOM,
					"ratio": clampf((sp.x - fa_x) / maxf(sz.x, 1.0), 0.22, 0.78),
				})

		# 选取第一个与篝火胶囊完全零重叠的候选项；若都碰则选重叠面积最小项
		var picked: Dictionary = {}
		var best_overlap := INF
		for cand in cand_list:
			var r_try := Rect2(cand["pos"] as Vector2, sz)
			var ov_area := 0.0
			if cf_guard.has_area() and r_try.intersects(cf_guard):
				var inter := r_try.intersection(cf_guard)
				ov_area = inter.size.x * inter.size.y
			if ov_area <= 0.1:
				picked = cand
				break
			if ov_area < best_overlap:
				best_overlap = ov_area
				picked = cand

		if not picked.is_empty():
			var ppos: Vector2 = picked["pos"]
			tx = ppos.x
			ty = ppos.y
			tail_s = picked["tail"]
			tail_r = float(picked["ratio"])
	else:
		tx = clampf(tx, left_min, maxf(left_min, right_limit_x - sz.x - 14.0))
		ty = clampf(ty, 110.0, maxf(110.0, vp_size.y - sz.y - 18.0))
	npc_bubble.set_tail(tail_s, tail_r)
	var target_npc := Vector2(tx, ty)
	if not _npc_bubble_pos_ready:
		_npc_bubble_pos = target_npc
		_npc_bubble_pos_ready = true
	elif _npc_bubble_pos.distance_to(target_npc) > 2.5:
		_npc_bubble_pos = _npc_bubble_pos.lerp(target_npc, 0.24)
	npc_bubble.position = _npc_bubble_pos.round()

	# 阶段 2 玩家回应选项气泡：贴在 3D 玩家头旁（带尖尾指向玩家头部）且自动避开 NPC 气泡
	if _player_choice_bubble != null and _player_choice_bubble.visible:
		var psz := _player_choice_bubble.size
		var p_sp: Vector2 = player_anchor.get("pos", Vector2(vp_size.x * 0.44, vp_size.y * 0.56)) if bool(player_anchor.get("visible", false)) else Vector2(vp_size.x * 0.44, vp_size.y * 0.56)
		var prefer_left := (npc_bubble.position.x + sz.x * 0.5 >= p_sp.x)
		var put_right_p := not prefer_left
		if put_right_p and p_sp.x + 14.0 + psz.x > right_limit_x - 14.0:
			put_right_p = false
		elif (not put_right_p) and p_sp.x - 14.0 - psz.x < 16.0:
			put_right_p = true
		var ptx := (p_sp.x + 14.0) if put_right_p else (p_sp.x - 14.0 - psz.x)
		ptx = clampf(ptx, 16.0, maxf(16.0, right_limit_x - psz.x - 14.0))
		var pty := clampf(p_sp.y - psz.y * 0.48, 108.0, maxf(108.0, vp_size.y - psz.y - 18.0))
		var rn := Rect2(npc_bubble.position, npc_bubble.size).grow(8.0)
		if rn.intersects(Rect2(Vector2(ptx, pty), psz)):
			var below_y := rn.end.y + 10.0
			if below_y + psz.y <= vp_size.y - 14.0:
				pty = below_y
		var p_tail_r := clampf((p_sp.y - pty) / maxf(psz.y, 1.0), 0.24, 0.76)
		_player_choice_bubble.set_tail(SpeechBubbleCard.TailSide.LEFT if put_right_p else SpeechBubbleCard.TailSide.RIGHT, p_tail_r)
		var target_p := Vector2(ptx, pty)
		if not _player_choice_pos_ready:
			_player_choice_pos = target_p
			_player_choice_pos_ready = true
		elif _player_choice_pos.distance_to(target_p) > 2.5:
			_player_choice_pos = _player_choice_pos.lerp(target_p, 0.24)
		_player_choice_bubble.position = _player_choice_pos.round()


func refresh(session: JourneySession) -> void:
	_session = session
	if session == null or _mode == "":
		npc_bubble.visible = false
		station_dock.visible = false
		_campfire_cluster.visible = false
		_campfire_sub_bubble.visible = false
		visible = false
		return
	visible = true
	var cand_id := session.station_candidate.id if session.station_candidate != null else ""
	var ev_id := String(session.active_event.get("id", ""))
	var res_desc := String((_last_event_result if not _last_event_result.is_empty() else session.active_event_result).get("outcome_desc", ""))
	var rem_tenth := int(round(session.get_active_event_remaining_years() * 10.0)) if _mode == "life_event" else 0
	var wh_cnt: int = session.warehouse.items.size() if session.warehouse != null else 0
	var wh_tier: int = session.warehouse.level if session.warehouse != null else 0
	var bag_sig: Array[String] = []
	for bi in session.bag.instances:
		bag_sig.append("%d:%s:%d" % [int(bi.get("uid", -1)), String(bi.get("item_id", "")), int(bi.get("durability", -1))])
	var stamp := hash([
		_mode, _npc_approaching, _npc_label, _confirm_switch, _show_market, _show_hangout, _show_craft, _show_sell, _show_warehouse, _event_expanded, _event_stage,
		rem_tenth, session.phase, session.gold, session.station_rest_used, session.station_hangout_used,
		session.station_type, cand_id, ev_id, res_desc, session.pending_event_rewards.size(),
		bag_sig, session.equipment.hash(), wh_cnt, wh_tier
	])
	if stamp == _last_render_stamp:
		return
	_last_render_stamp = stamp

	npc_bubble.clear_content()
	if _player_choice_bubble != null:
		_player_choice_bubble.clear_content()
		_player_choice_bubble.visible = false
	_clear(_dock_body)
	_clear(_campfire_cluster)
	_clear(_campfire_sub_body)
	_campfire_pills.clear()

	if _mode == "life_event":
		station_dock.visible = false
		_campfire_cluster.visible = false
		_campfire_sub_bubble.visible = false
		npc_bubble.visible = true
		if _npc_approaching:
			npc_bubble.setup_theme("encounter", _npc_label if _npc_label != "" else "路遇旅人")
			npc_bubble.set_dimmed(false)
			var ap_l := UiThemeHelper.style_label(Label.new(), 13, UiThemeHelper.INK_MUTED)
			ap_l.text = "正朝你走近，似乎有话要说……"
			_npc_body.add_child(ap_l)
			npc_bubble.fit_to_width(248.0)
		else:
			_render_life_event_bubble(session)
	elif _mode == "campfire":
		station_dock.visible = false
		_campfire_cluster.visible = true
		_render_campfire_bubbles(session)
		if session.station_candidate != null:
			npc_bubble.visible = true
			if _npc_approaching:
				npc_bubble.setup_theme("npc", session.station_candidate.npc_name)
				npc_bubble.set_dimmed(false)
				var ap_c := UiThemeHelper.style_label(Label.new(), 13, UiThemeHelper.INK_MUTED)
				ap_c.text = "正朝篝火缓步走来……"
				_npc_body.add_child(ap_c)
				npc_bubble.fit_to_width(236.0)
			else:
				_render_candidate_bubble(session)
		else:
			npc_bubble.visible = false
	elif _mode == "town":
		station_dock.visible = false
		_campfire_cluster.visible = true
		_render_town_bubbles(session)
		if session.station_candidate != null:
			npc_bubble.visible = true
			if _npc_approaching:
				npc_bubble.setup_theme("npc", session.station_candidate.npc_name)
				npc_bubble.set_dimmed(false)
				var ap_t := UiThemeHelper.style_label(Label.new(), 13, UiThemeHelper.INK_MUTED)
				ap_t.text = "正缓步走来……"
				_npc_body.add_child(ap_t)
				npc_bubble.fit_to_width(236.0)
			else:
				_render_candidate_bubble(session)
		else:
			npc_bubble.visible = false
	elif _mode == "road_candidate":
		station_dock.visible = false
		_campfire_cluster.visible = false
		_campfire_sub_bubble.visible = false
		if session.station_candidate != null:
			npc_bubble.visible = true
			if _npc_approaching:
				npc_bubble.setup_theme("npc", session.station_candidate.npc_name)
				npc_bubble.set_dimmed(false)
				var ap_r := UiThemeHelper.style_label(Label.new(), 13, UiThemeHelper.INK_MUTED)
				ap_r.text = "迎面走来，似乎想与你打个招呼……"
				_npc_body.add_child(ap_r)
				npc_bubble.fit_to_width(248.0)
			else:
				_render_candidate_bubble(session)
		else:
			close_all()
			return
	station_dock.size = Vector2(326.0, 0.0)
	station_dock.call_deferred("reset_size")


func _render_life_event_bubble(session: JourneySession) -> void:
	var ev: Dictionary = session.active_event
	var rem_yr := session.get_active_event_remaining_years()
	var title_txt := String(ev.get("title", "路途见闻"))
	var speaker_hdr := (_npc_label if _npc_label != "" else "路遇旅人") + " · " + title_txt
	if rem_yr > 0.01:
		speaker_hdr += "（%.1f年）" % rem_yr
	npc_bubble.setup_theme("encounter", speaker_hdr)
	var res := _last_event_result if not _last_event_result.is_empty() else session.active_event_result

	if res.is_empty() and not _event_expanded:
		npc_bubble.set_dimmed(false)
		var btn_open := UiThemeHelper.make_button("上前搭话（0.1×缓速）", 210, true)
		btn_open.pressed.connect(func(): focus_or_expand())
		_npc_body.add_child(btn_open)
		npc_bubble.fit_to_width(268.0)
		return

	if res.is_empty():
		var desc := UiThemeHelper.style_label(Label.new(), 14, UiThemeHelper.INK_DARK)
		desc.text = "「%s」" % String(ev.get("desc", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_npc_body.add_child(desc)

		if _event_stage <= 1:
			# 第 1 框：NPC 先开口说明情况，点「回应 / 决定 ▸」或点击气泡再在玩家身边弹出选项框
			npc_bubble.set_dimmed(false)
			var row_next := HBoxContainer.new()
			row_next.alignment = BoxContainer.ALIGNMENT_END
			row_next.add_theme_constant_override("separation", 8)
			var btn_fold1 := UiThemeHelper.make_button("收起", 74, false)
			btn_fold1.pressed.connect(func(): collapse_life_event())
			var btn_next := UiThemeHelper.make_button("回应 / 决定 ▸", 132, true)
			btn_next.pressed.connect(func(): advance_event_to_choices())
			row_next.add_child(btn_fold1)
			row_next.add_child(btn_next)
			_npc_body.add_child(row_next)
			npc_bubble.fit_to_width(356.0)
			_player_choice_bubble.visible = false
		else:
			# 第 2 框：NPC 气泡柔化留在 NPC 身旁，玩家回应选项框弹在 3D 玩家身旁
			npc_bubble.set_dimmed(true)
			npc_bubble.fit_to_width(332.0)

			var p_nm := session.player_name if session.player_name.strip_edges() != "" else "我"
			_player_choice_bubble.setup_theme("player", "%s 的选择" % p_nm)
			_player_choice_bubble.set_dimmed(false)
			var options: Array = ev.get("options", [])
			for i in range(options.size()):
				var opt: Dictionary = options[i]
				var chk: Dictionary = LifeEventSystem.can_choose_option(session, opt)
				var ok := bool(chk["ok"])
				var txt := "%s. %s" % [String(opt.get("key", "")), String(opt.get("label", ""))]
				if not ok:
					txt += " [%s]" % String(chk.get("reason", ""))
				var btn := UiThemeHelper.make_button(txt, 286, ok)
				btn.disabled = not ok
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				var idx := i
				btn.pressed.connect(func(): life_event_option_picked.emit(idx))
				_player_choice_bubble.content_box.add_child(btn)

			var btn_fold := UiThemeHelper.make_button("收起（恢复正常流速）", 180, false)
			btn_fold.pressed.connect(func(): collapse_life_event())
			_player_choice_bubble.content_box.add_child(btn_fold)
			_player_choice_bubble.fit_to_width(386.0)
			_player_choice_bubble.visible = true
	else:
		npc_bubble.set_dimmed(false)
		_player_choice_bubble.visible = false
		var out_l := UiThemeHelper.style_label(Label.new(), 14, UiThemeHelper.INK_DARK)
		out_l.text = String(res.get("outcome_desc", ""))
		out_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_npc_body.add_child(out_l)

		if not session.pending_event_rewards.is_empty():
			var tip := UiThemeHelper.style_label(Label.new(), 12, Color(0.68, 0.36, 0.08))
			tip.text = "路旁赠礼可装入背包或当场食用："
			_npc_body.add_child(tip)
			for i in range(session.pending_event_rewards.size()):
				var iid := session.pending_event_rewards[i]
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 4)
				var nl := UiThemeHelper.style_label(Label.new(), 12)
				nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				nl.text = ItemsCatalog.get_item_name(iid)
				row.add_child(nl)
				var idx := i
				var fits := session.bag.can_fit_item(iid)
				var b_put := UiThemeHelper.make_button("装包", 52, fits)
				b_put.disabled = not fits
				b_put.pressed.connect(func(): life_event_claim_reward.emit(idx, false))
				row.add_child(b_put)
				if ItemsCatalog.is_consumable(iid):
					var b_eat := UiThemeHelper.make_button("食用", 52, true)
					b_eat.pressed.connect(func(): life_event_claim_reward.emit(idx, true))
					row.add_child(b_eat)
				var b_drop := UiThemeHelper.make_button("舍弃", 46)
				b_drop.pressed.connect(func(): life_event_discard_reward.emit(idx))
				row.add_child(b_drop)
				_npc_body.add_child(row)

		var b_go := UiThemeHelper.make_button("道别前行" if session.pending_event_rewards.is_empty() else "舍弃余物并前行", 148, true)
		b_go.pressed.connect(func(): life_event_closed.emit())
		_npc_body.add_child(b_go)
		npc_bubble.fit_to_width(356.0)


func _render_candidate_bubble(session: JourneySession) -> void:
	var cand := session.station_candidate
	npc_bubble.setup_theme("npc", "%s（%d岁）" % [cand.npc_name, cand.age])
	npc_bubble.set_dimmed(false)
	if _confirm_switch and session.companion != null:
		var msg := UiThemeHelper.style_label(Label.new(), 13, UiThemeHelper.INK_DARK)
		msg.text = "邀请 %s 成功将与现旅伴 %s 永久道别，确定邀请吗？" % [cand.npc_name, session.companion.npc_name]
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_npc_body.add_child(msg)
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 6)
		var b_no := UiThemeHelper.make_button("再想想", 100)
		b_no.pressed.connect(func():
			_confirm_switch = false
			refresh(session)
		)
		var b_yes := UiThemeHelper.make_button("确认邀请", 110, true)
		b_yes.pressed.connect(func():
			_confirm_switch = false
			station_invite_clicked.emit()
		)
		r.add_child(b_no)
		r.add_child(b_yes)
		_npc_body.add_child(r)
		npc_bubble.fit_to_width(344.0)
		return

	for hint in cand.initial_hints:
		var hl := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_DARK)
		hl.text = "· " + String(hint)
		hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_npc_body.add_child(hl)
	var revealed_traits: Array[Dictionary] = cand.get_revealed_trait_entries()
	for tr_item in revealed_traits:
		var tl := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_DARK)
		tl.text = "· 性格印象：「%s」——%s" % [String(tr_item.get("name", "")), String(tr_item.get("desc", ""))]
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_npc_body.add_child(tl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var inv_lbl := "更换旅伴并邀请" if session.companion != null else "邀请结伴同行"
	var b_inv := UiThemeHelper.make_button(inv_lbl, 146, not session.companion_action_used_this_year)
	b_inv.disabled = session.companion_action_used_this_year
	b_inv.pressed.connect(func():
		if session.companion != null:
			_confirm_switch = true
			refresh(session)
		else:
			station_invite_clicked.emit()
	)
	var b_dec := UiThemeHelper.make_button("礼貌婉拒", 96)
	b_dec.pressed.connect(func(): station_decline_clicked.emit())
	row.add_child(b_inv)
	row.add_child(b_dec)
	_npc_body.add_child(row)
	npc_bubble.fit_to_width(344.0)


func _render_station_dock(session: JourneySession, is_town: bool) -> void:
	_dock_title.text = "沿途城镇" if is_town else "路边篝火"

	# 制作 / 出售（篝火按：制作 → 出售 → 休息 → 离开）
	var b_craft := UiThemeHelper.make_button("制作", 246 if not is_town else 118, _show_craft)
	b_craft.pressed.connect(func():
		_show_craft = not _show_craft
		_show_sell = false
		_show_market = false
		_show_hangout = false
		_show_warehouse = false
		refresh(session)
	)
	var b_sell := UiThemeHelper.make_button("出售", 246 if not is_town else 118, _show_sell)
	b_sell.pressed.connect(func():
		_show_sell = not _show_sell
		_show_craft = false
		_show_market = false
		_show_hangout = false
		_show_warehouse = false
		refresh(session)
	)
	var rest_lbl := ("旅店休息（%d金 · 换季）" % session.rules.town_rest_cost) if is_town else "休息"
	var b_rest := UiThemeHelper.make_button(rest_lbl, 246, not session.station_rest_used)
	b_rest.disabled = session.station_rest_used or (is_town and session.gold < session.rules.town_rest_cost)
	b_rest.pressed.connect(func(): station_rest_clicked.emit())

	if is_town:
		_dock_body.add_child(b_rest)
		var row_cs := HBoxContainer.new()
		row_cs.add_theme_constant_override("separation", 6)
		row_cs.add_child(b_craft)
		row_cs.add_child(b_sell)
		_dock_body.add_child(row_cs)
	else:
		_dock_body.add_child(b_craft)
		_dock_body.add_child(b_rest)

	if is_town:
		var row_t := HBoxContainer.new()
		row_t.add_theme_constant_override("separation", 6)
		var b_hg := UiThemeHelper.make_button("闲逛（%d金）" % session.rules.town_hangout_cost, 118, not session.station_hangout_used)
		b_hg.disabled = session.station_hangout_used or session.gold < session.rules.town_hangout_cost
		b_hg.pressed.connect(func():
			_show_hangout = not _show_hangout
			_show_market = false
			_show_craft = false
			_show_sell = false
			_show_warehouse = false
			refresh(session)
		)
		var b_mk := UiThemeHelper.make_button("集市货摊", 118, _show_market)
		b_mk.pressed.connect(func():
			_show_market = not _show_market
			_show_hangout = false
			_show_craft = false
			_show_sell = false
			_show_warehouse = false
			refresh(session)
		)
		row_t.add_child(b_hg)
		row_t.add_child(b_mk)
		_dock_body.add_child(row_t)

		var wh_dim := session.warehouse.get_grid_dim() if session.warehouse != null else 20
		var wh_cnt := session.warehouse.items.size() if session.warehouse != null else 0
		var b_wh := UiThemeHelper.make_button("城镇仓库（%d×%d · %d件）" % [wh_dim, wh_dim, wh_cnt], 246, _show_warehouse)
		b_wh.pressed.connect(func():
			_show_warehouse = not _show_warehouse
			_show_market = false
			_show_hangout = false
			_show_craft = false
			_show_sell = false
			refresh(session)
		)
		_dock_body.add_child(b_wh)

	if _show_craft:
		_render_craft_sublist(session)
	if _show_sell:
		_render_sell_sublist(session)
	if is_town and _show_warehouse:
		_render_warehouse_sublist(session)

	if is_town and _show_hangout and not session.station_hangout_used:
		for h in ContentLibrary.get_town_hangouts():
			var hid := String(h["id"])
			var bh := UiThemeHelper.make_button("前往 · " + String(h["name"]), 246, true)
			bh.alignment = HORIZONTAL_ALIGNMENT_LEFT
			bh.pressed.connect(func():
				_show_hangout = false
				station_hangout_clicked.emit(hid)
			)
			_dock_body.add_child(bh)

	if is_town and _show_market:
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(246, 200)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var ml := VBoxContainer.new()
		ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ml.add_theme_constant_override("separation", 4)
		sc.add_child(ml)
		_dock_body.add_child(sc)
		var keys := session.station_market_stock.keys()
		keys.sort()
		for iid_v in keys:
			var iid := String(iid_v)
			var stock := int(session.station_market_stock.get(iid, 0))
			if stock <= 0:
				continue
			var spec := ItemsCatalog.get_item(iid)
			var price := int(spec.get("buy", 0))
			var chk := Validators.can_buy_item(session, iid)
			var mr := HBoxContainer.new()
			mr.add_theme_constant_override("separation", 4)
			var nl := UiThemeHelper.style_label(Label.new(), 11)
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nl.text = "%s (%d金·余%d)" % [ItemsCatalog.get_item_name(iid), price, stock]
			mr.add_child(nl)
			var bb := UiThemeHelper.make_button("买", 44, bool(chk["ok"]))
			bb.disabled = not bool(chk["ok"])
			var id_cap := iid
			bb.pressed.connect(func(): station_buy_clicked.emit(id_cap))
			mr.add_child(bb)
			ml.add_child(mr)

	var b_leave := UiThemeHelper.make_button("离开" if not is_town else "整装启程，离开城镇", 246, true)
	b_leave.pressed.connect(func(): station_leave_clicked.emit())
	_dock_body.add_child(b_leave)


func _make_pill_bubble(label_text: String, theme_key: String, active: bool = false, is_disabled: bool = false) -> Button:
	## 半透明渐变琉璃胶囊按钮（支持 4 组和谐主题色 + 顶部微光高光 + 鎏金细边 + 柔和文字外描边）
	var palettes := {
		"craft":     [Color(1.00, 0.96, 0.85, 0.68), Color(0.92, 0.69, 0.36, 0.50), Color(1.00, 0.91, 0.66, 0.92), Color(0.76, 0.49, 0.22, 0.70)],
		"sell":      [Color(1.00, 0.97, 0.88, 0.68), Color(0.88, 0.74, 0.39, 0.48), Color(1.00, 0.92, 0.68, 0.90), Color(0.72, 0.55, 0.24, 0.68)],
		"rest":      [Color(0.93, 0.98, 0.95, 0.66), Color(0.57, 0.78, 0.67, 0.48), Color(0.89, 0.96, 0.90, 0.90), Color(0.42, 0.60, 0.50, 0.68)],
		"market":    [Color(1.00, 0.95, 0.86, 0.68), Color(0.93, 0.67, 0.42, 0.48), Color(1.00, 0.90, 0.70, 0.90), Color(0.75, 0.48, 0.25, 0.68)],
		"warehouse": [Color(0.92, 0.96, 0.99, 0.68), Color(0.56, 0.72, 0.86, 0.48), Color(0.88, 0.95, 1.00, 0.90), Color(0.38, 0.54, 0.68, 0.68)],
		"hangout":   [Color(0.99, 0.94, 0.96, 0.68), Color(0.85, 0.64, 0.74, 0.48), Color(0.99, 0.90, 0.93, 0.90), Color(0.66, 0.45, 0.55, 0.68)],
		"leave":     [Color(0.96, 0.94, 0.90, 0.62), Color(0.74, 0.69, 0.63, 0.46), Color(0.95, 0.91, 0.84, 0.86), Color(0.56, 0.49, 0.42, 0.64)],
	}
	var pal: Array = palettes.get(theme_key, palettes["craft"])

	var b := Button.new()
	b.text = label_text
	b.disabled = is_disabled
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_ARROW if is_disabled else Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", UiThemeHelper.scaled_font_size(14))
	b.add_theme_color_override("font_color", Color(0.20, 0.13, 0.07, 1.0))
	b.add_theme_color_override("font_hover_color", Color(0.16, 0.09, 0.04, 1.0))
	b.add_theme_color_override("font_pressed_color", Color(0.16, 0.09, 0.04, 1.0))
	b.add_theme_color_override("font_disabled_color", Color(0.36, 0.32, 0.28, 0.74))
	b.add_theme_color_override("font_outline_color", Color(1.00, 0.97, 0.91, 0.76))
	b.add_theme_constant_override("outline_size", 3)

	var sh := ResourceLoader.load(CAMPFIRE_PILL_SHADER_PATH)
	if sh is Shader:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 14
		empty.content_margin_right = 14
		empty.content_margin_top = 6
		empty.content_margin_bottom = 6
		b.add_theme_stylebox_override("normal", empty)
		b.add_theme_stylebox_override("hover", empty)
		b.add_theme_stylebox_override("pressed", empty)
		b.add_theme_stylebox_override("disabled", empty)
		b.add_theme_stylebox_override("focus", empty)

		var glass := ColorRect.new()
		glass.name = "GlassBackdrop"
		glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glass.show_behind_parent = true
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("rect_size", Vector2(114.0, 42.0))
		sm.set_shader_parameter("col_top_left", pal[0])
		sm.set_shader_parameter("col_bottom_right", pal[1])
		sm.set_shader_parameter("border_bright", pal[2])
		sm.set_shader_parameter("border_warm", pal[3])
		sm.set_shader_parameter("active_mix", 1.0 if active else 0.0)
		sm.set_shader_parameter("disabled_mix", 1.0 if is_disabled else 0.0)
		sm.set_shader_parameter("hover_mix", 0.0)
		glass.material = sm
		b.add_child(glass)
		b.resized.connect(func():
			sm.set_shader_parameter("rect_size", b.size)
		)
		if not is_disabled:
			b.mouse_entered.connect(func(): sm.set_shader_parameter("hover_mix", 1.0))
			b.mouse_exited.connect(func(): sm.set_shader_parameter("hover_mix", 0.0))
	else:
		# 无 Shader 回退：半透明暖纸圆角胶囊
		var st := StyleBoxFlat.new()
		st.bg_color = Color((pal[0] as Color).r, (pal[0] as Color).g, (pal[0] as Color).b, 0.72 if not active else 0.86)
		st.border_color = pal[2]
		st.set_border_width_all(2)
		st.set_corner_radius_all(20)
		st.content_margin_left = 14
		st.content_margin_right = 14
		st.content_margin_top = 6
		st.content_margin_bottom = 6
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_stylebox_override("pressed", st)
		b.add_theme_stylebox_override("disabled", st)
	return b


func _render_campfire_bubbles(session: JourneySession) -> void:
	## 贴在 3D 篝火旁的 3 颗半透明渐变圆角悬浮气泡：制作 / 休息 / 离开（篝火不提供出售）
	_show_sell = false
	var b_craft := _make_pill_bubble("制作", "craft", _show_craft, false)
	b_craft.pressed.connect(func():
		_show_craft = not _show_craft
		refresh(session)
	)
	var b_rest := _make_pill_bubble("休息", "rest", false, session.station_rest_used)
	b_rest.pressed.connect(func(): station_rest_clicked.emit())
	var b_leave := _make_pill_bubble("离开", "leave", false, false)
	b_leave.pressed.connect(func(): station_leave_clicked.emit())

	for pill in [b_craft, b_rest, b_leave]:
		_campfire_cluster.add_child(pill)
		_campfire_pills.append(pill)

	if _show_craft:
		_campfire_sub_bubble.visible = true
		_campfire_sub_bubble.custom_minimum_size = Vector2(620, 0)
		var hdr_row := HBoxContainer.new()
		hdr_row.add_theme_constant_override("separation", 8)
		var hdr := UiThemeHelper.style_label(Label.new(), 15, UiThemeHelper.INK_DARK)
		hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pk := int(session.player_stats.get("knowledge", 0))
		var ch := int(round(session.rules.craft_hunger_cost))
		var cs := int(round(session.rules.craft_stamina_cost))
		hdr.text = "篝火制作 · 当前学识 %d · 每次饱腹-%d / 体力-%d" % [pk, ch, cs]
		hdr_row.add_child(hdr)
		var btn_x := UiThemeHelper.make_button("×", 28)
		btn_x.pressed.connect(func():
			_show_craft = false
			refresh(session)
		)
		hdr_row.add_child(btn_x)
		_campfire_sub_body.add_child(hdr_row)
		_render_craft_sublist(session, _campfire_sub_body)
	else:
		_campfire_sub_bubble.visible = false


func _render_town_bubbles(session: JourneySession) -> void:
	## 沿途城镇：沿用篝火同款半透明渐变琉璃弧形胶囊群 + 轻量悬浮子气泡，替代突兀的左侧大框
	var rest_cost := session.rules.town_rest_cost
	var rest_disabled := session.station_rest_used or session.gold < rest_cost
	var b_rest := _make_pill_bubble("旅店·%d金" % rest_cost, "rest", false, rest_disabled)
	b_rest.tooltip_text = "旅店休息（%d金 · 换季并恢复状态）" % rest_cost
	b_rest.pressed.connect(func(): station_rest_clicked.emit())

	var b_market := _make_pill_bubble("集市货摊", "market", _show_market, false)
	b_market.pressed.connect(func():
		_show_market = not _show_market
		_show_warehouse = false
		_show_hangout = false
		_show_craft = false
		_show_sell = false
		refresh(session)
	)

	var wh_dim: int = session.warehouse.get_grid_dim() if session.warehouse != null else 20
	var wh_cnt: int = session.warehouse.items.size() if session.warehouse != null else 0
	var b_wh := _make_pill_bubble("城镇仓库", "warehouse", _show_warehouse, false)
	b_wh.tooltip_text = "全镇共享物理仓库（%d×%d · 已存 %d 件），紧靠背包左侧直接拖拽存取" % [wh_dim, wh_dim, wh_cnt]
	b_wh.pressed.connect(func():
		_show_market = false
		_show_hangout = false
		_show_craft = false
		_show_sell = false
		warehouse_toggle_requested.emit()
		refresh(session)
	)

	var hg_cost := session.rules.town_hangout_cost
	var hg_disabled := session.station_hangout_used or session.gold < hg_cost
	var b_hg := _make_pill_bubble("闲逛·%d金" % hg_cost, "hangout", _show_hangout, hg_disabled)
	b_hg.pressed.connect(func():
		_show_hangout = not _show_hangout
		_show_market = false
		_show_warehouse = false
		_show_craft = false
		_show_sell = false
		refresh(session)
	)

	var b_craft := _make_pill_bubble("制作", "craft", _show_craft, false)
	b_craft.pressed.connect(func():
		_show_craft = not _show_craft
		_show_sell = false
		_show_market = false
		_show_hangout = false
		_show_warehouse = false
		refresh(session)
	)

	var b_sell := _make_pill_bubble("出售", "sell", _show_sell, false)
	b_sell.pressed.connect(func():
		_show_sell = not _show_sell
		_show_craft = false
		_show_market = false
		_show_hangout = false
		_show_warehouse = false
		refresh(session)
	)

	var b_leave := _make_pill_bubble("离开城镇", "leave", false, false)
	b_leave.pressed.connect(func(): station_leave_clicked.emit())

	for pill in [b_rest, b_market, b_wh, b_hg, b_craft, b_sell, b_leave]:
		_campfire_cluster.add_child(pill)
		_campfire_pills.append(pill)

	# 悬浮子气泡：展开对应功能，带右上角关闭钮
	if _show_craft:
		_campfire_sub_bubble.visible = true
		_campfire_sub_bubble.custom_minimum_size = Vector2(620, 0)
		var ch_t := int(round(session.rules.craft_hunger_cost))
		var cs_t := int(round(session.rules.craft_stamina_cost))
		_add_sub_bubble_header("城镇制作 · 当前学识 %d · 每次饱腹-%d / 体力-%d" % [
			int(session.player_stats.get("knowledge", 0)), ch_t, cs_t
		], func():
			_show_craft = false
			refresh(session)
		)
		_render_craft_sublist(session, _campfire_sub_body)
	elif _show_sell:
		_campfire_sub_bubble.visible = true
		_campfire_sub_bubble.custom_minimum_size = Vector2(276, 0)
		_add_sub_bubble_header("出售物品", func():
			_show_sell = false
			refresh(session)
		)
		_render_sell_sublist(session, _campfire_sub_body)
	elif _show_hangout and not session.station_hangout_used:
		_campfire_sub_bubble.visible = true
		_campfire_sub_bubble.custom_minimum_size = Vector2(276, 0)
		_add_sub_bubble_header("城镇闲逛（%d金）" % hg_cost, func():
			_show_hangout = false
			refresh(session)
		)
		for h in ContentLibrary.get_town_hangouts():
			var hid := String(h["id"])
			var bh := UiThemeHelper.make_button("前往 · " + String(h["name"]), 244, true)
			bh.alignment = HORIZONTAL_ALIGNMENT_LEFT
			bh.pressed.connect(func():
				_show_hangout = false
				station_hangout_clicked.emit(hid)
			)
			_campfire_sub_body.add_child(bh)
	elif _show_market:
		_campfire_sub_bubble.visible = true
		_campfire_sub_bubble.custom_minimum_size = Vector2(304, 0)
		_add_sub_bubble_header("集市货摊 · 金币 %d" % session.gold, func():
			_show_market = false
			refresh(session)
		)
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(276, 250)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var ml := VBoxContainer.new()
		ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ml.add_theme_constant_override("separation", 5)
		sc.add_child(ml)
		_campfire_sub_body.add_child(sc)
		var keys := session.station_market_stock.keys()
		keys.sort()
		var any_stock := false
		for iid_v in keys:
			var iid := String(iid_v)
			var stock := int(session.station_market_stock.get(iid, 0))
			if stock <= 0:
				continue
			any_stock = true
			var spec := ItemsCatalog.get_item(iid)
			var price := int(spec.get("buy", 0))
			var chk := Validators.can_buy_item(session, iid)
			var mr := HBoxContainer.new()
			mr.add_theme_constant_override("separation", 6)
			var nl := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_DARK)
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nl.text = "%s（%d金 · 余%d）" % [ItemsCatalog.get_item_name(iid), price, stock]
			mr.add_child(nl)
			var bb := UiThemeHelper.make_button("买", 46, bool(chk["ok"]))
			bb.disabled = not bool(chk["ok"])
			var id_cap := iid
			bb.pressed.connect(func(): station_buy_clicked.emit(id_cap))
			mr.add_child(bb)
			ml.add_child(mr)
		if not any_stock:
			var empty_m := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_MUTED)
			empty_m.text = "今日货摊已售罄"
			ml.add_child(empty_m)
	else:
		_campfire_sub_bubble.visible = false


func _add_sub_bubble_header(title_text: String, on_close: Callable) -> void:
	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 8)
	var hdr := UiThemeHelper.style_label(Label.new(), 14, UiThemeHelper.INK_DARK)
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.text = title_text
	hdr_row.add_child(hdr)
	var btn_x := UiThemeHelper.make_button("×", 28)
	btn_x.pressed.connect(on_close)
	hdr_row.add_child(btn_x)
	_campfire_sub_body.add_child(hdr_row)


static func _format_craft_item_effect(spec: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var dur := int(spec.get("dur", 0))
	if dur > 0:
		var unit := "次" if String(spec.get("dur_unit", "")) == "uses" else "年"
		parts.append("耐久 %d%s" % [dur, unit])
	if float(spec.get("stamina_max", 0.0)) > 0.0:
		parts.append("体力上限+%d" % int(spec.get("stamina_max", 0.0)))
	if float(spec.get("winter_mit", 0.0)) > 0.0:
		parts.append("御寒-%d%%" % int(round(float(spec.get("winter_mit", 0.0)) * 100.0)))
	if float(spec.get("stamina_red", 0.0)) > 0.0:
		parts.append("体力消耗-%d%%" % int(round(float(spec.get("stamina_red", 0.0)) * 100.0)))
	if String(spec.get("node", "")) != "":
		parts.append("采集:%s" % String(spec.get("node", "")))
	if not parts.is_empty():
		return " · ".join(parts)
	var d := String(spec.get("desc", ""))
	if d.begins_with("见装备工具"):
		return String(spec.get("cat_cn", "装备"))
	return d


func _render_craft_sublist(session: JourneySession, target_parent: VBoxContainer = null) -> void:
	var parent_box := target_parent if target_parent != null else _dock_body
	var player_k := int(session.player_stats.get("knowledge", 0))
	var bag_counts: Dictionary = session.bag.get_item_counts()

	# 优先把当前可制作的配方排到最前，其次是学识达标的配方，减少来回翻找
	var entries: Array[Dictionary] = []
	for rec_v in ItemsCatalog.get_recipes():
		var rec: Dictionary = rec_v
		var rid := String(rec.get("id", ""))
		if rid == "":
			continue
		var chk := Validators.can_craft(session, rid)
		var min_k := int(rec.get("min_knowledge", 0))
		var rank := 0 if bool(chk.get("ok", false)) else (1 if player_k >= min_k else 2)
		entries.append({"rec": rec, "rid": rid, "chk": chk, "rank": rank, "min_k": min_k})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["rank"]) != int(b["rank"]):
			return int(a["rank"]) < int(b["rank"])
		return int(a["min_k"]) < int(b["min_k"])
	)

	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(588, 390)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	sc.add_child(grid)
	parent_box.add_child(sc)

	for entry in entries:
		var rec: Dictionary = entry["rec"]
		var rid: String = entry["rid"]
		var chk: Dictionary = entry["chk"]
		var can_make := bool(chk.get("ok", false))
		var out_id := String(rec.get("output_id", ""))
		var out_qty := int(rec.get("output_qty", 1))
		var spec := ItemsCatalog.get_item(out_id)
		var out_name := ItemsCatalog.get_item_name(out_id) + (" ×%d" % out_qty if out_qty > 1 else "")
		var sell_gold := int(spec.get("sell", 0))
		var min_k := int(rec.get("min_knowledge", 0))
		var k_ok := player_k >= min_k

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_bg := Color(0.99, 0.96, 0.88, 0.96) if can_make else Color(0.95, 0.93, 0.87, 0.84)
		var card_st := UiThemeHelper.make_panel_style(card_bg, 10, 1)
		card_st.border_color = Color(0.68, 0.45, 0.22, 0.85) if can_make else Color(0.58, 0.50, 0.38, 0.48)
		card_st.content_margin_left = 10
		card_st.content_margin_right = 10
		card_st.content_margin_top = 8
		card_st.content_margin_bottom = 8
		card.add_theme_stylebox_override("panel", card_st)
		grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		# 顶行：成品图标 + 名称/售价金币 + 制作按钮
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		cv.add_child(top)

		var fp := BagGeometry.footprint(out_id)
		if fp != null and ResourceLoader.exists(fp.image_path):
			var icon := TextureRect.new()
			icon.texture = load(fp.image_path) as Texture2D
			icon.custom_minimum_size = Vector2(36, 36)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			top.add_child(icon)

		var title_v := VBoxContainer.new()
		title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_v.add_theme_constant_override("separation", 2)
		top.add_child(title_v)

		var nl := UiThemeHelper.style_label(Label.new(), 14, UiThemeHelper.INK_DARK)
		nl.text = out_name
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_v.add_child(nl)

		var meta_row := HBoxContainer.new()
		meta_row.add_theme_constant_override("separation", 8)
		title_v.add_child(meta_row)

		var gl := UiThemeHelper.style_label(Label.new(), 12, Color(0.68, 0.40, 0.08))
		gl.text = "售价 %d 金" % sell_gold
		meta_row.add_child(gl)

		var kl := UiThemeHelper.style_label(Label.new(), 12, Color(0.24, 0.48, 0.24) if k_ok else Color(0.72, 0.24, 0.18))
		kl.text = ("学识 ≥ %d" % min_k) if min_k > 0 else "学识无要求"
		meta_row.add_child(kl)

		var bc := UiThemeHelper.make_button("制作", 56, can_make)
		bc.disabled = not can_make
		bc.tooltip_text = String(chk.get("reason", ""))
		var r_cap := rid
		bc.pressed.connect(func(): craft_requested.emit(r_cap))
		top.add_child(bc)

		# 配方原料行（逐项显示 拥有/需要）
		var ing_parts: PackedStringArray = PackedStringArray()
		for req in rec.get("inputs", []):
			var req_id := String(req.get("item_id", ""))
			var req_qty := int(req.get("qty", 1))
			var have_qty := int(bag_counts.get(req_id, 0))
			ing_parts.append("%s %d/%d" % [ItemsCatalog.get_item_name(req_id), have_qty, req_qty])
		var il := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_DARK)
		il.text = "配方：" + "  +  ".join(ing_parts)
		il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(il)

		# 成品用途/属性摘要
		var eff_txt := _format_craft_item_effect(spec)
		if eff_txt != "":
			var el := UiThemeHelper.style_label(Label.new(), 11, UiThemeHelper.INK_MUTED)
			el.text = eff_txt
			el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cv.add_child(el)


func _render_sell_sublist(session: JourneySession, target_parent: VBoxContainer = null) -> void:
	var parent_box := target_parent if target_parent != null else _dock_body
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(246, 180)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var sl := VBoxContainer.new()
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.add_theme_constant_override("separation", 4)
	sc.add_child(sl)
	parent_box.add_child(sc)
	var any_sell := false
	for inst in session.bag.instances:
		var uid := int(inst.get("uid", -1))
		var chk := Validators.can_sell_instance(session, uid)
		if not bool(chk["ok"]):
			continue
		any_sell = true
		var iid := String(inst.get("item_id", ""))
		var price := int(chk.get("price", 0))
		var mr := HBoxContainer.new()
		mr.add_theme_constant_override("separation", 4)
		var nl := UiThemeHelper.style_label(Label.new(), 11)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.text = "%s (+%d金)" % [ItemsCatalog.get_item_name(iid), price]
		mr.add_child(nl)
		var bs := UiThemeHelper.make_button("卖", 44, true)
		var u_cap := uid
		bs.pressed.connect(func(): sell_instance_requested.emit(u_cap))
		mr.add_child(bs)
		sl.add_child(mr)
	if not any_sell:
		var empty_l := UiThemeHelper.style_label(Label.new(), 11, UiThemeHelper.INK_MUTED)
		empty_l.text = "当前背包内暂无可出售物品（也可直接右键包内物品出售）。"
		empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sl.add_child(empty_l)


static func _clear(container: Node) -> void:
	for c in container.get_children().duplicate():
		container.remove_child(c)
		c.queue_free()


func _render_warehouse_sublist(session: JourneySession, target_parent: VBoxContainer = null) -> void:
	if session == null or session.warehouse == null:
		return
	var parent_box := target_parent if target_parent != null else _dock_body
	var wh: TownWarehouse = session.warehouse
	var dim: int = wh.get_grid_dim()
	var item_cnt: int = wh.container.instances.size()

	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 8)
	parent_box.add_child(wrap)

	# 顶栏：容量信息 + 升级扩容按钮（20x20 -> 25x25 20金 -> 30x30 30金）
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	wrap.add_child(head)

	var info_lbl := UiThemeHelper.style_label(Label.new(), 13, UiThemeHelper.INK_DARK)
	info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_lbl.text = "全镇共享仓库 · %d×%d（已存 %d 件）" % [dim, dim, item_cnt]
	head.add_child(info_lbl)

	if wh.can_upgrade():
		var next_d := wh.get_next_grid_dim()
		var cost := wh.get_next_upgrade_cost()
		var can_pay := session.gold >= cost
		var btn_up := UiThemeHelper.make_button("扩容 %d×%d（%d金）" % [next_d, next_d, cost], 150, can_pay)
		btn_up.disabled = not can_pay
		btn_up.pressed.connect(func(): warehouse_upgrade_requested.emit())
		head.add_child(btn_up)
	else:
		var max_lbl := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.ACCENT_SAGE)
		max_lbl.text = "已满级 30×30"
		head.add_child(max_lbl)

	# 主体：左侧 20×20 / 25×25 / 30×30 可视化网格 + 右侧存入/取出清单
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 10)
	wrap.add_child(split)

	var grid_view := _WarehouseGridCanvas.new()
	grid_view.custom_minimum_size = Vector2(270, 270)
	grid_view.setup(wh)
	grid_view.item_clicked.connect(func(wh_uid: int): warehouse_withdraw_requested.emit(wh_uid))
	split.add_child(grid_view)

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 6)
	split.add_child(right_col)

	# 1. 背包 -> 仓库（存入）
	var dep_hdr := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_MUTED)
	dep_hdr.text = "背包物品（点击存入仓库）"
	right_col.add_child(dep_hdr)

	var sc_bag := ScrollContainer.new()
	sc_bag.custom_minimum_size = Vector2(290, 118)
	sc_bag.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bag_list := VBoxContainer.new()
	bag_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_list.add_theme_constant_override("separation", 4)
	sc_bag.add_child(bag_list)
	right_col.add_child(sc_bag)

	if session.bag.instances.is_empty():
		var el := UiThemeHelper.style_label(Label.new(), 11, UiThemeHelper.INK_MUTED)
		el.text = "当前背包为空。"
		bag_list.add_child(el)
	else:
		for inst in session.bag.instances:
			var buid := int(inst.get("uid", -1))
			var iid := String(inst.get("item_id", ""))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var nl := UiThemeHelper.style_label(Label.new(), 11)
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nl.text = ItemsCatalog.get_item_name(iid)
			row.add_child(nl)
			var bd := UiThemeHelper.make_button("存入", 52, true)
			var cap_buid := buid
			bd.pressed.connect(func(): warehouse_deposit_requested.emit(cap_buid))
			row.add_child(bd)
			bag_list.add_child(row)

	# 2. 仓库 -> 背包（取出）
	var wd_hdr := UiThemeHelper.style_label(Label.new(), 12, UiThemeHelper.INK_MUTED)
	wd_hdr.text = "仓库物品（点击取出，全镇共享）"
	right_col.add_child(wd_hdr)

	var sc_wh := ScrollContainer.new()
	sc_wh.custom_minimum_size = Vector2(290, 118)
	sc_wh.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var wh_list := VBoxContainer.new()
	wh_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wh_list.add_theme_constant_override("separation", 4)
	sc_wh.add_child(wh_list)
	right_col.add_child(sc_wh)

	if wh.items.is_empty():
		var wl := UiThemeHelper.style_label(Label.new(), 11, UiThemeHelper.INK_MUTED)
		wl.text = "仓库暂无存货，可将多余物资暂存于此。"
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wh_list.add_child(wl)
	else:
		for entry in wh.items:
			var wuid := int(entry.get("uid", -1))
			var iid := String(entry.get("item_id", ""))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var nl := UiThemeHelper.style_label(Label.new(), 11)
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nl.text = "%s (%d×%d)" % [ItemsCatalog.get_item_name(iid), int(entry.get("gw", 1)), int(entry.get("gh", 1))]
			row.add_child(nl)
			var bw := UiThemeHelper.make_button("取出", 52, false)
			var cap_wuid := wuid
			bw.pressed.connect(func(): warehouse_withdraw_requested.emit(cap_wuid))
			row.add_child(bw)
			wh_list.add_child(row)


class _WarehouseGridCanvas extends Control:
	## 20×20 / 25×25 / 30×30 城镇共享仓库网格视图（点击格子内物品块可直接取出）
	signal item_clicked(wh_uid: int)

	var _dim: int = 20
	var _entries: Array[Dictionary] = []
	var _hover_uid: int = -1

	func setup(wh: TownWarehouse) -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_dim = wh.get_grid_dim()
		_entries.clear()
		for e in wh.items:
			_entries.append(e.duplicate(true))
		queue_redraw()

	func _get_cell_px() -> float:
		var side := minf(size.x, size.y) - 8.0
		return maxf(4.0, side / float(maxi(1, _dim)))

	func _get_origin() -> Vector2:
		var cpx := _get_cell_px()
		var total := cpx * float(_dim)
		return (size - Vector2(total, total)) * 0.5

	func _hit_entry(pos: Vector2) -> Dictionary:
		var org := _get_origin()
		var cpx := _get_cell_px()
		for e in _entries:
			var r := Rect2(
				org + Vector2(float(int(e.get("gx", 0))) * cpx, float(int(e.get("gy", 0))) * cpx),
				Vector2(float(int(e.get("gw", 1))) * cpx, float(int(e.get("gh", 1))) * cpx)
			)
			if r.has_point(pos):
				return e
		return {}

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var hit := _hit_entry((event as InputEventMouseMotion).position)
			var next_uid := int(hit.get("uid", -1))
			if next_uid != _hover_uid:
				_hover_uid = next_uid
				if next_uid >= 0:
					tooltip_text = "点击取出：%s（%d×%d）" % [
						ItemsCatalog.get_item_name(String(hit.get("item_id", ""))),
						int(hit.get("gw", 1)),
						int(hit.get("gh", 1))
					]
				else:
					tooltip_text = "城镇共享仓库网格（%d×%d）" % [_dim, _dim]
				queue_redraw()
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				var hit := _hit_entry(mb.position)
				if not hit.is_empty():
					item_clicked.emit(int(hit.get("uid", -1)))
					accept_event()

	static func _cat_color(iid: String) -> Color:
		var spec := ItemsCatalog.get_item(iid)
		match String(spec.get("cat", "")):
			"food_drink":
				return Color(0.92, 0.72, 0.36, 0.88)
			"plant":
				return Color(0.56, 0.76, 0.52, 0.88)
			"material":
				return Color(0.78, 0.62, 0.48, 0.88)
			"craft":
				return Color(0.74, 0.62, 0.84, 0.88)
			"equipment":
				return Color(0.52, 0.68, 0.82, 0.88)
			_:
				return Color(0.82, 0.74, 0.60, 0.88)

	func _draw() -> void:
		var org := _get_origin()
		var cpx := _get_cell_px()
		var total := cpx * float(_dim)
		var board := Rect2(org, Vector2(total, total))

		# 暖象牙底板与细网格线
		draw_rect(board.grow(3.0), Color(0.94, 0.89, 0.80, 0.90), true)
		draw_rect(board, Color(0.985, 0.965, 0.92, 0.95), true)
		var line_col := Color(0.62, 0.52, 0.38, 0.22)
		var major_col := Color(0.56, 0.44, 0.30, 0.38)
		for i in range(_dim + 1):
			var col := major_col if (i % 5 == 0) else line_col
			var x := org.x + float(i) * cpx
			var y := org.y + float(i) * cpx
			draw_line(Vector2(x, org.y), Vector2(x, org.y + total), col, 1.0)
			draw_line(Vector2(org.x, y), Vector2(org.x + total, y), col, 1.0)

		# 绘制每个已存物品的占用块
		var font := ThemeDB.fallback_font
		for e in _entries:
			var uid := int(e.get("uid", -1))
			var iid := String(e.get("item_id", ""))
			var r := Rect2(
				org + Vector2(float(int(e.get("gx", 0))) * cpx + 1.0, float(int(e.get("gy", 0))) * cpx + 1.0),
				Vector2(maxf(3.0, float(int(e.get("gw", 1))) * cpx - 2.0), maxf(3.0, float(int(e.get("gh", 1))) * cpx - 2.0))
			)
			var fill := _cat_color(iid)
			if uid == _hover_uid:
				fill = fill.lightened(0.16)
			draw_rect(r, fill, true)
			draw_rect(r, Color(0.32, 0.22, 0.12, 0.85) if uid == _hover_uid else Color(0.42, 0.30, 0.18, 0.65), false, 1.4 if uid == _hover_uid else 1.0)
			if font != null and r.size.x >= 18.0 and r.size.y >= 12.0:
				var nm := ItemsCatalog.get_item_name(iid)
				if nm.length() > 3 and r.size.x < 42.0:
					nm = nm.substr(0, 2)
				draw_string(font, r.position + Vector2(2.0, minf(r.size.y - 2.0, 11.0)), nm, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 4.0, 10, Color(0.16, 0.11, 0.06, 0.95))

		draw_rect(board, Color(0.54, 0.42, 0.26, 0.78), false, 1.5)
