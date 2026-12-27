class_name BagInteraction
extends Node
## 协调主场景输入、两套独立刚体世界和玩法事务。落稳前来源保留所有权。
var session: JourneySession
var world: TrailWorld
var hud: GameHud
var panel: BackpackPanel
var view: PhysicalBagView
var busy := false
var _source: Node3D
var _source_id := ""
var _cargo: Array[String] = []
var _pending: Array[Dictionary] = []
var _rescue := -1
var _transaction: BagTransaction
var _npc: FieldBag
var _player_done := false
var _npc_done := false
var _snapshot: Dictionary
var _snapshot_uids: Array[int] = []
var _arranging := false
var _auto_rewards := 0
var _visual_pickup_played := false
var _cross_drag_ghost: TextureRect
var _cross_drag_item_id: String = ""
var _press_pos: Vector2 = Vector2.ZERO
var _press_moved: bool = false


func setup(s: JourneySession, gui: GameHud, trail: TrailWorld) -> void:
	session = s
	hud = gui
	world = trail
	panel = gui.backpack_panel
	view = panel.plane_canvas
	view.drag_started.connect(_start_arrange)
	view.finished.connect(_settled)
	view.rolled_back.connect(_failed)
	view.piece_spilled.connect(_on_piece_spilled)
	world.pickup_requested.connect(pickup)
	session.session_reset.connect(reset)
	hud.rescue_requested.connect(_rescue_item)
	hud.use_instance_requested.connect(func(id: int): run_action(&"use_consumable", [id]))
	hud.equip_instance_requested.connect(func(id: int): run_action(&"equip_item", [id]))
	hud.unequip_slot_requested.connect(func(slot: String): run_action(&"unequip_slot", [slot]))
	hud.sell_instance_requested.connect(func(id: int): run_action(&"sell_bag_item", [id]))
	hud.dismantle_instance_requested.connect(func(id: int): run_action(&"dismantle_bag_item", [id]))
	hud.dismantle_equipped_requested.connect(func(slot: String): run_action(&"dismantle_equipped_slot", [slot]))
	hud.craft_requested.connect(func(id: String): run_action(&"craft_recipe", [id]))
	hud.station_buy_clicked.connect(func(id: String): run_action(&"buy_station_item", [id]))
	hud.gift_picked.connect(func(id: int): run_action(&"companion_gift", [id]))
	hud.take_item_picked.connect(func(id: int): run_action(&"companion_take_item", [id]))
	hud.life_event_claim_reward.connect(func(i: int, direct: bool): run_action(&"claim_pending_event_reward", [i, direct]))
	hud.life_event_option_picked.connect(_event_option)


func _event_option(index: int) -> void:
	if busy:
		return
	# 先结算一次事件，再逐件尝试实放。未收下的奖励沿用原有事件暂存和直接食用入口。
	var res := session.resolve_life_event_option(index, true)
	if res.ok:
		hud.set_life_event_result(res)
		_auto_rewards = session.pending_event_rewards.size()
		_next_reward()


func _next_reward() -> void:
	while _auto_rewards > 0 and not session.active_event.is_empty():
		_auto_rewards -= 1
		if session.bag.can_fit_item(session.pending_event_rewards[_auto_rewards]):
			run_action(&"claim_pending_event_reward", [_auto_rewards, false])
			return


func _bag_uids(bag_model: PhysicalBagContainer) -> Array[int]:
	var ids: Array[int] = []
	for item in bag_model.instances:
		ids.append(int(item.get("uid", 0)))
	ids.sort()
	return ids


func _start(pause_clock: bool = true) -> void:
	_snapshot = session.bag.to_dict()
	_snapshot_uids = _bag_uids(session.bag)
	_arranging = not pause_clock
	busy = true
	_player_done = false
	_npc_done = true
	if pause_clock:
		session.clock.set_paused("bag_physics", true)
	panel.set_busy(true)


func _start_arrange() -> void:
	# 边境之旅手感：抓起包内物品整理时不暂停行路、不锁面板、不阻挡路边拾取
	pass


var _recent_drop_uids: Dictionary = {}


func _on_piece_spilled(uid: int, item_id: String) -> void:
	## 塞满溢出或被拖出袋外丢弃：刚投放后因满包滚落且有旅伴时，优先触发旅伴「顺手帮你拿」；否则移除并轻提示
	if session == null:
		return
	var spilled_dur: int = -1
	for i in range(session.bag.instances.size() - 1, -1, -1):
		if int(session.bag.instances[i].get("uid", -1)) == uid:
			spilled_dur = int(session.bag.instances[i].get("durability", -1))
			session.bag.instances.remove_at(i)
			break
	var dropped_at_ms: int = int(_recent_drop_uids.get(uid, -1))
	_recent_drop_uids.erase(uid)
	var is_overflow_drop: bool = dropped_at_ms >= 0 and (Time.get_ticks_msec() - dropped_at_ms <= 3200)
	if is_overflow_drop and item_id != "" and session.companion != null and session.npc_director != null:
		var assist: Dictionary = session.npc_director.try_assist_full_bag(session, item_id, spilled_dur)
		if bool(assist.get("ok", false)):
			session.emit_npc_behavior_bubble("NPC_ASSIST_FULL", String(assist["line"]), assist)
			InventoryCraftSystem.sync_bag_slot_mirror(session)
			if view != null:
				view.sync_signature(session.bag)
				view.defer_bind = true
			session.state_changed.emit()
			if view != null:
				view.defer_bind = false
			panel.feedback("行囊已满，%s帮你接住了「%s」。" % [session.companion.npc_name, ItemsCatalog.get_item_name(item_id)])
			return
	InventoryCraftSystem.sync_bag_slot_mirror(session)
	if view != null:
		view.sync_signature(session.bag)
		view.defer_bind = true
	session.state_changed.emit()
	if view != null:
		view.defer_bind = false
	if item_id != "":
		session._play_audio_commit("commit.item_fall", "spill_%d_%s" % [uid, item_id])
		panel.feedback("「%s」从行囊滑落了出来。" % ItemsCatalog.get_item_name(item_id))


func _sync_freefall_poses() -> void:
	if session == null or view == null or view.bag == null:
		return
	var poses := view.bag.poses()
	for inst in session.bag.instances:
		var uid := int(inst.get("uid", -1))
		if poses.has(uid):
			var t: Transform2D = poses[uid]
			inst["position_px"] = [t.origin.x, t.origin.y]
			inst["rotation_rad"] = t.get_rotation()
			inst.erase("needs_recovery")
	view.sync_signature(session.bag)


func settle_migrated() -> void:
	# 敞口背包已移除落稳检测，不再强行锁定或回滚
	_sync_freefall_poses()


func release_held_piece() -> void:
	_hide_cross_drag_ghost()
	if view != null and view.bag != null and view.bag.held != null:
		view.bag.release()
	if hud != null and hud.companion_bubble != null:
		var nv := hud.companion_bubble.get_npc_bag_view()
		if nv != null and nv.bag != null and nv.bag.held != null:
			nv.bag.release()
			hud.companion_bubble.rebind_npc_bag()
	if hud != null and hud.warehouse_panel != null and hud.warehouse_panel.plane_canvas != null:
		var wv: PhysicalBagView = hud.warehouse_panel.plane_canvas
		if wv.bag != null and wv.bag.held != null:
			wv.bag.release()
			hud.warehouse_panel.sync_poses_to_model()


func _show_cross_drag_ghost(item_id: String, screen_pos: Vector2, rot_rad: float = 0.0) -> void:
	if hud == null or hud.root == null or item_id == "":
		_hide_cross_drag_ghost()
		return
	if _cross_drag_ghost == null:
		_cross_drag_ghost = TextureRect.new()
		_cross_drag_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cross_drag_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_cross_drag_ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_cross_drag_ghost.modulate = Color(1.0, 1.0, 1.0, 0.90)
		_cross_drag_ghost.z_index = 90
		hud.root.add_child(_cross_drag_ghost)
	if _cross_drag_item_id != item_id:
		_cross_drag_item_id = item_id
		var fp := BagGeometry.footprint(item_id)
		var tex: Texture2D = null
		if fp != null and fp.image_path != "" and ResourceLoader.exists(fp.image_path):
			tex = load(fp.image_path) as Texture2D
		elif fp != null:
			var pic: Sprite2D = FieldPiece.picture(fp)
			if pic != null:
				tex = pic.texture
				pic.queue_free()
		if tex != null and fp != null:
			_cross_drag_ghost.texture = tex
			var sz := (tex.get_size() * fp.sprite_scale * 0.65).clamp(Vector2(36, 36), Vector2(128, 128))
			_cross_drag_ghost.size = sz
			_cross_drag_ghost.pivot_offset = sz * 0.5
		else:
			_hide_cross_drag_ghost()
			return
	_cross_drag_ghost.visible = true
	_cross_drag_ghost.position = screen_pos - _cross_drag_ghost.size * 0.5
	_cross_drag_ghost.rotation = rot_rad
	_cross_drag_ghost.move_to_front()


func _hide_cross_drag_ghost() -> void:
	if _cross_drag_ghost != null:
		_cross_drag_ghost.visible = false
	_cross_drag_item_id = ""


func input(event: InputEvent) -> bool:
	if world != null and world.is_campfire_approaching():
		return false
	if event is InputEventMouseButton:
		var mb_track := event as InputEventMouseButton
		if mb_track.button_index == MOUSE_BUTTON_LEFT and mb_track.pressed:
			_press_pos = mb_track.position
			_press_moved = false
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).position.distance_to(_press_pos) > 8.0:
			_press_moved = true
	var npc_bag_open: bool = (hud != null and hud.companion_bubble != null and hud.companion_bubble.is_npc_bag_open())
	var npc_view: PhysicalBagView = hud.companion_bubble.get_npc_bag_view() if npc_bag_open else null
	var wh_open: bool = (hud != null and hud.is_warehouse_open())
	var wh_view: PhysicalBagView = hud.warehouse_panel.plane_canvas if (wh_open and hud.warehouse_panel != null) else null
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if wh_view != null and wh_view.bag != null and wh_view.bag.held != null:
			release_held_piece()
			view.preview({}, Vector2.ZERO)
			hud.warehouse_panel.set_drag_hint("")
			return true
		if npc_view != null and npc_view.bag != null and npc_view.bag.held != null:
			release_held_piece()
			view.preview({}, Vector2.ZERO)
			hud.companion_bubble.set_npc_bag_hint("")
			return true
		if busy or world.is_dragging_pickup():
			cancel()
			return true

	# W1. 正在从左侧城镇物理仓库拖动物品 -> 拖入右侧玩家背包即可取出
	if wh_view != null and wh_view.bag != null and wh_view.bag.held != null:
		var wh_held_uid: int = wh_view.bag.held.uid
		var wh_entry: Dictionary = session.warehouse.find_by_uid(wh_held_uid) if (session != null and session.warehouse != null) else {}
		var wh_held_id: String = String(wh_entry.get("item_id", ""))
		var wh_rect: Rect2 = hud.warehouse_panel.get_global_rect()
		var player_rect: Rect2 = panel.get_global_rect()
		if event is InputEventMouseMotion:
			var pos: Vector2 = (event as InputEventMouseMotion).position
			wh_view.steer(event)
			if not wh_rect.has_point(pos):
				_show_cross_drag_ghost(wh_held_id, pos, wh_view.bag.held.rotation)
			else:
				_hide_cross_drag_ghost()
			if player_rect.has_point(pos):
				view.preview({"item_id": wh_held_id, "planar_angle_deg": rad_to_deg(wh_view.bag.held.rotation)}, pos)
				hud.warehouse_panel.set_drag_hint("松开左键取出「%s」放入背包" % ItemsCatalog.get_item_name(wh_held_id))
			else:
				view.preview({}, Vector2.ZERO)
				hud.warehouse_panel.set_drag_hint("拖到右侧背包松开即可取出，或在箱内自由摆放")
			return true
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
				_hide_cross_drag_ghost()
				view.preview({}, Vector2.ZERO)
				hud.warehouse_panel.set_drag_hint("")
				var is_quick_click: bool = (not _press_moved and wh_rect.has_point(mb.position))
				if player_rect.has_point(mb.position) or is_quick_click:
					var drop_rot: float = wh_view.bag.held.rotation
					wh_view.bag.drag(wh_view.bag.inner * 0.5)
					wh_view.bag.release()
					_transfer_warehouse_to_bag(wh_held_uid, drop_rot)
					return true
				wh_view.steer(event)
				hud.warehouse_panel.sync_poses_to_model()
				return true
			wh_view.steer(event)
			return true
		return false

	# A. 正在从 NPC 背包拖出物品 -> 拖入右侧玩家背包即可拿取（每次最多拿取 1 件）
	if npc_view != null and npc_view.bag != null and npc_view.bag.held != null:
		var held_uid: int = npc_view.bag.held.uid
		var npc_inst := session.companion.bag.find_instance_by_uid(held_uid) if (session != null and session.companion != null) else {}
		var held_id := String(npc_inst.get("item_id", ""))
		var npc_rect := hud.companion_bubble.get_npc_bag_global_rect()
		var player_rect := panel.get_global_rect()
		if event is InputEventMouseMotion:
			var pos := (event as InputEventMouseMotion).position
			npc_view.steer(event)
			if not npc_rect.has_point(pos):
				_show_cross_drag_ghost(held_id, pos, npc_view.bag.held.rotation)
			else:
				_hide_cross_drag_ghost()
			if player_rect.has_point(pos):
				view.preview({"item_id": held_id, "planar_angle_deg": rad_to_deg(npc_view.bag.held.rotation)}, pos)
				hud.companion_bubble.set_npc_bag_hint("松开左键拿取「%s」" % ItemsCatalog.get_item_name(held_id))
			else:
				view.preview({}, Vector2.ZERO)
				hud.companion_bubble.set_npc_bag_hint("拖到右侧你的背包中松开即可拿取")
			return true
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
				_hide_cross_drag_ghost()
				view.preview({}, Vector2.ZERO)
				hud.companion_bubble.set_npc_bag_hint("")
				npc_view.bag.release()
				if player_rect.has_point(mb.position):
					var chk := Validators.can_take_npc_item(session, held_uid)
					if bool(chk.get("ok", false)):
						run_action(&"companion_take_item", [held_uid])
						hud.close_companion_bubble()
					else:
						hud.companion_bubble.rebind_npc_bag()
						panel.feedback(String(chk.get("reason", "该物品不可拿取。")))
				else:
					hud.companion_bubble.rebind_npc_bag()
				return true
			npc_view.steer(event)
			return true
		return false

	# B. 正在从玩家右侧背包拖动物品 -> 拖入左侧城镇仓库存入，或拖入 NPC 背包赠送
	if view != null and view.bag != null and view.bag.held != null:
		if wh_open and wh_view != null:
			var held_uid: int = view.bag.held.uid
			var p_inst: Dictionary = session.bag.find_instance_by_uid(held_uid) if session != null else {}
			var held_id: String = String(p_inst.get("item_id", ""))
			var wh_rect: Rect2 = hud.warehouse_panel.get_global_rect()
			var player_rect: Rect2 = panel.get_global_rect()
			if event is InputEventMouseMotion:
				var pos: Vector2 = (event as InputEventMouseMotion).position
				if not player_rect.has_point(pos):
					_show_cross_drag_ghost(held_id, pos, view.bag.held.rotation)
				else:
					_hide_cross_drag_ghost()
				if wh_rect.has_point(pos):
					hud.warehouse_panel.set_item_drag_preview({"item_id": held_id, "planar_angle_deg": rad_to_deg(view.bag.held.rotation)}, pos)
					hud.warehouse_panel.set_drag_hint("松开左键将「%s」存入城镇仓库" % ItemsCatalog.get_item_name(held_id))
				else:
					hud.warehouse_panel.set_item_drag_preview({}, Vector2.ZERO)
					hud.warehouse_panel.set_drag_hint("")
			elif event is InputEventMouseButton:
				var mb: InputEventMouseButton = event as InputEventMouseButton
				if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
					_hide_cross_drag_ghost()
					hud.warehouse_panel.set_item_drag_preview({}, Vector2.ZERO)
					hud.warehouse_panel.set_drag_hint("")
					var is_quick_click: bool = (not _press_moved and player_rect.has_point(mb.position))
					if wh_rect.has_point(mb.position) or is_quick_click:
						var drop_rot: float = view.bag.held.rotation
						view.bag.drag(view.bag.inner * 0.5)
						view.bag.release()
						_transfer_bag_to_warehouse(held_uid, drop_rot)
						return true
		elif npc_bag_open:
			var held_uid: int = view.bag.held.uid
			var p_inst := session.bag.find_instance_by_uid(held_uid) if session != null else {}
			var held_id := String(p_inst.get("item_id", ""))
			var npc_rect := hud.companion_bubble.get_npc_bag_global_rect()
			var player_rect := panel.get_global_rect()
			if event is InputEventMouseMotion:
				var pos := (event as InputEventMouseMotion).position
				if not player_rect.has_point(pos):
					_show_cross_drag_ghost(held_id, pos, view.bag.held.rotation)
				else:
					_hide_cross_drag_ghost()
				if npc_rect.has_point(pos):
					hud.companion_bubble.set_npc_bag_drag_preview({"item_id": held_id, "planar_angle_deg": rad_to_deg(view.bag.held.rotation)}, pos)
					hud.companion_bubble.set_npc_bag_hint("松开左键赠送「%s」给 %s" % [ItemsCatalog.get_item_name(held_id), session.companion.npc_name])
				else:
					hud.companion_bubble.set_npc_bag_drag_preview({}, Vector2.ZERO)
					hud.companion_bubble.set_npc_bag_hint("")
			elif event is InputEventMouseButton:
				var mb := event as InputEventMouseButton
				if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
					_hide_cross_drag_ghost()
					hud.companion_bubble.set_npc_bag_drag_preview({}, Vector2.ZERO)
					hud.companion_bubble.set_npc_bag_hint("")
					if npc_rect.has_point(mb.position):
						var chk := Validators.can_gift_instance(session, held_uid)
						# 先把物理刚体安全拉回袋内再松手，防止从袋侧滑落误触发丢弃
						view.bag.drag(view.bag.inner * 0.5)
						view.bag.release()
						if bool(chk.get("ok", false)):
							run_action(&"companion_gift", [held_uid])
							hud.close_companion_bubble()
						else:
							panel.feedback(String(chk.get("reason", "无法赠送该物品。")))
						return true
		view.steer(event)
		return event is InputEventMouse
	if busy:
		view.steer(event)
		return event is InputEventMouse or event is InputEventKey
	return false


func _transfer_bag_to_warehouse(bag_uid: int, drop_rot: float) -> void:
	if session == null or session.warehouse == null:
		return
	if session.phase != JourneySession.Phase.STATION or session.station_type != "town":
		return
	_sync_freefall_poses()
	if hud != null and hud.warehouse_panel != null:
		hud.warehouse_panel.sync_poses_to_model()
	var inst: Dictionary = session.bag.find_instance_by_uid(bag_uid)
	if inst.is_empty():
		return
	var iid: String = String(inst.get("item_id", ""))
	var store_res: Dictionary = session.warehouse.try_store_item(inst, null, drop_rot)
	if not bool(store_res.get("ok", false)):
		panel.feedback(String(store_res.get("reason", "存入仓库失败。")))
		return
	var entry_dict: Dictionary = store_res.get("entry", {}) as Dictionary
	var wh_uid: int = int(store_res.get("uid", entry_dict.get("uid", -1)))
	session.bag.remove_instance_by_uid(bag_uid)
	InventoryCraftSystem.sync_bag_slot_mirror(session)
	session.append_log("已将「%s」存入城镇共享仓库。" % ItemsCatalog.get_item_name(iid))
	if view != null and view.bag != null:
		view.bag.remove_piece(bag_uid)
		if view.selected_uid == bag_uid:
			view.selected_uid = -1
		view.show_motion(not view.bag.bodies.is_empty())
		view.sync_signature(session.bag)
	var wh_view: PhysicalBagView = hud.warehouse_panel.plane_canvas if (hud != null and hud.warehouse_panel != null) else null
	if wh_view != null and wh_view.bag != null:
		if wh_uid > 0:
			entry_dict["position_px"] = [wh_view.bag.inner.x * 0.5, -12.0]
			entry_dict["rotation_rad"] = drop_rot
			entry_dict.erase("needs_recovery")
			wh_view.drop_freefall(iid, wh_uid, drop_rot)
			wh_view.sync_signature(session.warehouse.container)
		else:
			wh_view.bind(session.warehouse.container, true)
	if view != null:
		view.defer_bind = true
	if wh_view != null:
		wh_view.defer_bind = true
	if hud != null and hud.warehouse_panel != null:
		hud.warehouse_panel.refresh(session, false)
	session.state_changed.emit()
	if view != null:
		view.defer_bind = false
	if wh_view != null:
		wh_view.defer_bind = false


func _transfer_warehouse_to_bag(wh_uid: int, drop_rot: float) -> void:
	if session == null or session.warehouse == null:
		return
	if session.phase != JourneySession.Phase.STATION or session.station_type != "town":
		return
	_sync_freefall_poses()
	if hud != null and hud.warehouse_panel != null:
		hud.warehouse_panel.sync_poses_to_model()
	var entry: Dictionary = session.warehouse.find_by_uid(wh_uid)
	if entry.is_empty():
		return
	var iid: String = String(entry.get("item_id", ""))
	var add_res: Dictionary = session.bag.try_add_item_strict(
		iid,
		int(entry.get("durability", -1)),
		bool(entry.get("is_gift", false)),
		bool(entry.get("is_personal_shareable", false)),
		int(round(rad_to_deg(drop_rot)))
	)
	if not bool(add_res.get("ok", false)):
		panel.feedback(String(add_res.get("reason", "背包空间不足，无法取出该物品。")))
		if hud != null and hud.warehouse_panel != null:
			hud.warehouse_panel.refresh(session, false)
		return
	var inst_dict: Dictionary = add_res.get("instance", {}) as Dictionary
	var new_uid: int = int(inst_dict.get("uid", add_res.get("uid", -1)))
	session.warehouse.remove_by_uid(wh_uid)
	InventoryCraftSystem.sync_bag_slot_mirror(session)
	session.append_log("已从城镇共享仓库取出「%s」放入背包。" % ItemsCatalog.get_item_name(iid))
	var wh_view: PhysicalBagView = hud.warehouse_panel.plane_canvas if (hud != null and hud.warehouse_panel != null) else null
	if wh_view != null and wh_view.bag != null:
		wh_view.bag.remove_piece(wh_uid)
		wh_view.show_motion(not wh_view.bag.bodies.is_empty())
		wh_view.sync_signature(session.warehouse.container)
	if view != null and view.bag != null:
		if new_uid > 0:
			inst_dict["position_px"] = [view.bag.inner.x * 0.5, -12.0]
			inst_dict["rotation_rad"] = drop_rot
			inst_dict.erase("needs_recovery")
			view.drop_freefall(iid, new_uid, drop_rot)
			view.selected_uid = new_uid
			view.sync_signature(session.bag)
		else:
			view.bind(session.bag, true)
	if view != null:
		view.defer_bind = true
	if wh_view != null:
		wh_view.defer_bind = true
	if hud != null and hud.warehouse_panel != null:
		hud.warehouse_panel.refresh(session, false)
	session.state_changed.emit()
	if view != null:
		view.defer_bind = false
	if wh_view != null:
		wh_view.defer_bind = false


func pickup(id: String, node: Node3D, direct: bool, degrees: int) -> void:
	## 边境之旅无阻塞拾取（回归单一真相源：统一校验体力、工具耐久、旅伴帮拿/首次品类提示，且同步姿态签名不重置包内刚体）
	if world != null and world.is_campfire_approaching():
		return
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if session.phase != JourneySession.Phase.WALKING or not _on_road(node, id):
		return
	if direct:
		var used := session.pickup_roadside_item(id, true)
		if used.ok:
			world.consume_pickup_node(node)
		else:
			panel.feedback(used.reason)
		return
	if session.bag.is_broken():
		panel.feedback("背包已损坏，请先在篝火或城镇修复/更换背包。")
		return

	var energy_cost := float(ItemsCatalog.get_pickup_energy_cost())
	if energy_cost > 0.0 and float(session.survival.get("stamina", 0.0)) < energy_cost:
		panel.feedback("体力不足（拾取需要至少 %d 点体力），请先食用补给或休息。" % int(energy_cost))
		return

	var cargo: Array[String] = []
	var tool_broken := false
	if ItemsCatalog.is_tool_node(id):
		var tool: Dictionary = session.equipment.get("tool", {})
		var tool_id := str(tool.get("item_id", ""))
		if int(tool.get("durability", 0)) <= 0 or not ItemsCatalog.can_tool_harvest_node(tool_id, id):
			var tnode := ItemsCatalog.get_tool_node(id)
			panel.feedback("请先穿戴完好的「%s」或进阶工具。" % ItemsCatalog.get_item_name(tnode.basic_tool))
			return
		for row in ItemsCatalog.roll_tool_node_yield(tool_id, id, session.rng):
			for _i in int(row.qty):
				cargo.append(String(row.item_id))
		var wear := InventoryCraftSystem.consume_equipped_tool_durability(session)
		tool_broken = bool(wear.get("broken", false))
	else:
		cargo.append(id)

	if cargo.is_empty():
		return

	_sync_freefall_poses()
	var pickup_world_pos := node.global_position
	world.consume_pickup_node(node)
	hud.set_hover_item_name("")
	world.play_roadside_pickup_visual(id, pickup_world_pos, false, cargo)

	if energy_cost > 0.0:
		session.survival["stamina"] = maxf(0.0, float(session.survival.get("stamina", 0.0)) - energy_cost * float(cargo.size()))

	var dropped_names: PackedStringArray = PackedStringArray()
	var assisted_names: PackedStringArray = PackedStringArray()
	var angle_rad := deg_to_rad(degrees)
	for item_id in cargo:
		# 满包时优先由同行旅伴主动接手代背（NPC_ASSIST_FULL，每段限 1 件，下一城镇归还）
		if not session.bag.has_fit_space(item_id, angle_rad) and session.companion != null and session.npc_director != null and session.npc_director.can_assist_full_bag(session, item_id):
			var assist: Dictionary = session.notify_npc_pickup_result(item_id, false, true)
			if bool(assist.get("ok", false)):
				assisted_names.append(ItemsCatalog.get_item_name(item_id))
				continue
		var inst := session.bag.make_instance_dict(item_id)
		var drop_x := (view.bag.inner.x * 0.5) if (view != null and view.bag != null) else 120.0
		inst["position_px"] = [drop_x, -12.0]
		inst["rotation_rad"] = angle_rad
		session.bag.instances.append(inst)
		var new_uid := int(inst["uid"])
		_recent_drop_uids[new_uid] = Time.get_ticks_msec()
		if view != null:
			view.drop_freefall(item_id, new_uid, angle_rad)
			view.selected_uid = new_uid
		dropped_names.append(ItemsCatalog.get_item_name(item_id))
		session.notify_npc_pickup_result(item_id, true, false)

	InventoryCraftSystem.sync_bag_slot_mirror(session)
	if ItemsCatalog.is_tool_node(id):
		var msg := "使用工具采集获得：%s（体力-%d）。" % ["、".join(dropped_names) if not dropped_names.is_empty() else "已由旅伴暂存", int(energy_cost) * cargo.size()]
		if tool_broken:
			msg += "（工具耐久已归零）"
		session.append_log(msg)
	elif not dropped_names.is_empty():
		session.append_log("拾取并投入行囊：「%s」（体力-%d）。" % ["、".join(dropped_names), int(energy_cost) * cargo.size()])
	if not assisted_names.is_empty() and session.companion != null:
		panel.feedback("行囊已满，%s帮你暂存了「%s」。" % [session.companion.npc_name, "、".join(assisted_names)])

	session.roadside_pickup_performed.emit(id, false)
	if view != null:
		view.sync_signature(session.bag)
		view.defer_bind = true
	session.state_changed.emit()
	if view != null:
		view.defer_bind = false


func _on_road(node: Node3D, id: String) -> bool:
	for entry in world.pickup_ctrl.active_pickups:
		if entry.id == id and entry.node == node:
			return true
	return false


func _rescue_item(uid: int) -> void:
	var item := session.bag.find_instance_by_uid(uid)
	if item.is_empty() or item.has("position_px"):
		return
	item["position_px"] = [view.bag.inner.x * 0.5, -12.0]
	item["rotation_rad"] = 0.0
	item.erase("needs_recovery")
	view.drop_freefall(String(item.get("item_id", "")), uid, 0.0)
	view.sync_signature(session.bag)
	session.state_changed.emit()


func _offer_next() -> void:
	var entry: Dictionary = _pending.pop_front()
	view.drop_freefall(String(entry.id), int(entry.uid), float(entry.angle))


func run_action(action: StringName, args: Array) -> void:
	## 敞口自由物理背包：喝水/吃食/穿戴/出售/制作/购买等全部即时生效，彻底移除落稳检测与回滚！
	if session == null or view == null or view.bag == null:
		return
	if world != null and world.is_campfire_approaching():
		return
	if view.bag.closed:
		panel.feedback("请先打开袋口。")
		return
	_sync_freefall_poses()
	var old_bag_id := session.bag.bag_id
	var old_uids := _bag_uids(session.bag)
	var was_year_end := (action in [&"companion_gift", &"companion_take_item"] and session.phase == JourneySession.Phase.YEAR_END)
	# 挂起 view.bind，防止 session.callv 内部同步发出 state_changed 提前 load_pieces 生成第 1 个刚体，
	# 随后本方法再 drop_freefall 生成第 2 个同 UID 重复刚体！
	view.defer_bind = true
	var res: Variant = session.callv(action, args)
	view.defer_bind = false
	if not (res is Dictionary) or not bool((res as Dictionary).get("ok", false)):
		var reason := str((res as Dictionary).get("reason", "无法完成操作。")) if res is Dictionary else "无法完成操作。"
		panel.feedback(reason)
		return
	if session.bag.bag_id != old_bag_id:
		view.bind(session.bag, true)
	else:
		var new_uids := _bag_uids(session.bag)
		var removed_any := false
		for uid in old_uids:
			if not new_uids.has(uid):
				view.bag.remove_piece(uid)
				removed_any = true
				if view.selected_uid == uid:
					view.selected_uid = -1
		if removed_any:
			view.show_motion(not view.bag.bodies.is_empty())
		for inst in session.bag.instances:
			var uid := int(inst.get("uid", -1))
			if uid >= 0 and not old_uids.has(uid):
				inst["position_px"] = [view.bag.inner.x * 0.5, -12.0]
				inst["rotation_rad"] = float(inst.get("rotation_rad", 0.0))
				view.drop_freefall(String(inst.get("item_id", "")), uid, float(inst["rotation_rad"]))
				view.selected_uid = uid
		view.sync_signature(session.bag)
	panel.feedback("")
	if was_year_end:
		session.finish_year_end_prompt()
	hud.refresh_all()
	if _auto_rewards > 0:
		_next_reward()


func _npc_settled() -> void:
	if not busy or _transaction == null:
		return
	if not _transaction.trial.companion.bag.accept_poses(_npc.poses()):
		_failed()
		return
	_npc_done = true
	_commit_if_ready()


func _settled() -> void:
	if not busy:
		_sync_freefall_poses()
		return
	if _arranging:
		if _bag_uids(session.bag) != _snapshot_uids:
			_failed()
			return
	elif session.bag.to_dict() != _snapshot:
		_failed()
		return
	if not _pending.is_empty():
		_offer_next()
		return
	var poses := view.bag.poses()
	if _transaction != null:
		if not _transaction.trial.bag.accept_poses(poses):
			_failed()
			return
		_player_done = true
		_commit_if_ready()
		return
	if _source_id != "":
		if not is_instance_valid(_source) or _source.is_queued_for_deletion() or not _on_road(_source, _source_id):
			_failed()
			return
		if _visual_pickup_played:
			world.suppress_next_roadside_pickup_visual()
		var res := session.pickup_roadside_item(_source_id, false, 0, poses, _cargo)
		if not res.ok:
			_failed()
			return
		world.consume_pickup_node(_source)
		view.selected_uid = int(res.instance.uid)
	elif session.bag.accept_poses(poses, [], _rescue):
		session.state_changed.emit()
	else:
		_failed()
		return
	_finish(true)


func _commit_if_ready() -> void:
	if not _player_done or not _npc_done:
		return
	var annual := _transaction.command in [&"companion_gift", &"companion_take_item"] and session.phase == JourneySession.Phase.YEAR_END
	if not _transaction.commit(session):
		_failed()
		return
	_finish(true)
	if annual:
		session.finish_year_end_prompt()


func _failed() -> void:
	if busy:
		_finish(false)


func _finish(ok: bool) -> void:
	busy = false
	_arranging = false
	if not ok and _visual_pickup_played:
		world.cancel_roadside_pickup_visual()
	_visual_pickup_played = false
	if not ok and is_instance_valid(_source):
		_source.show()
	_source = null
	_source_id = ""
	_pending.clear()
	_cargo.clear()
	_transaction = null
	_rescue = -1
	if _npc != null:
		_npc.queue_free()
		_npc = null
	if view.bag.busy():
		view.bag.cancel()
	session.clock.set_paused("bag_physics", false)
	view.bind(session.bag, true)
	panel.set_busy(false)
	hud.refresh_all()
	if not ok:
		_auto_rewards = 0
	elif _auto_rewards > 0:
		_next_reward()


func cancel() -> void:
	_auto_rewards = 0
	release_held_piece()
	world.on_focus_lost()
	hud.set_bag_drag_preview({})
	if busy:
		_failed()
	elif view != null and view.bag != null and view.bag.busy():
		view.bag.cancel()
		view.show_motion(false)


func reset() -> void:
	if view != null:
		view.defer_bind = false
	cancel()
	if view != null:
		view.selected_uid = -1
		view.bind(session.bag, true)
		if view.bag != null and view.bag.closed:
			view.bag.toggle_lid()
	if panel != null:
		panel.reset_for_new_session()
