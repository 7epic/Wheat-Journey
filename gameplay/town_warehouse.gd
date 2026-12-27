class_name TownWarehouse
extends RefCounted
## 城镇共享物理仓库（所有城镇互通）：初始 20×20（WH_20），可花费 20 金升级 25×25（WH_25），再花费 30 金升级 30×30（WH_30）

const TIER_DIMS: Array[int] = [20, 25, 30]
const TIER_BAG_IDS: Array[String] = ["WH_20", "WH_25", "WH_30"]
const UPGRADE_COSTS: Array[int] = [20, 30] # 0->1: 20金, 1->2: 30金

var level: int = 0
var container: PhysicalBagContainer = PhysicalBagContainer.new()
var items: Array[Dictionary] = []
var _next_uid: int = 1


func _init() -> void:
	reset()


func reset() -> void:
	level = 0
	_next_uid = 1
	container.reset_as_bag(get_bag_id())
	items = container.instances


func get_grid_dim() -> int:
	return TIER_DIMS[clampi(level, 0, TIER_DIMS.size() - 1)]


func get_bag_id() -> String:
	return TIER_BAG_IDS[clampi(level, 0, TIER_BAG_IDS.size() - 1)]


func can_upgrade() -> bool:
	return level < TIER_DIMS.size() - 1


func get_next_upgrade_cost() -> int:
	if not can_upgrade():
		return 0
	return UPGRADE_COSTS[level]


func get_next_grid_dim() -> int:
	if not can_upgrade():
		return get_grid_dim()
	return TIER_DIMS[level + 1]


func can_store_item(iid: String, drop_rot: float = 0.0) -> bool:
	if iid == "" or not ItemsCatalog.has_item(iid) or BagGeometry.footprint(iid) == null:
		return false
	container.bag_id = get_bag_id()
	return not BagLayout.find_drop(container.bag_id, container.placed(), iid, drop_rot).is_empty()


func try_store_item(bag_inst: Dictionary, drop_pos: Variant = null, drop_rot: float = 0.0) -> Dictionary:
	var iid: String = String(bag_inst.get("item_id", ""))
	if iid == "" or not ItemsCatalog.has_item(iid) or BagGeometry.footprint(iid) == null:
		return {"ok": false, "reason": "无效物品，无法存入仓库。"}
	container.bag_id = get_bag_id()
	var drop := BagLayout.find_drop(container.bag_id, container.placed(), iid, drop_rot)
	if drop.is_empty():
		var dim := get_grid_dim()
		var hint := "，可点击上方扩容升级" if can_upgrade() else "，请先取出或整理"
		return {"ok": false, "reason": "城镇仓库（%d×%d）空间已满%s。" % [dim, dim, hint]}
	var uid: int = _next_uid
	_next_uid += 1
	var entry: Dictionary = {
		"uid": uid,
		"item_id": iid,
		"durability": int(bag_inst.get("durability", 0)),
		"max_durability": int(bag_inst.get("max_durability", 0)),
		"is_gift": bool(bag_inst.get("is_gift", false)),
		"is_personal_shareable": bool(bag_inst.get("is_personal_shareable", false)),
	}
	if drop_pos is Vector2:
		var p: Vector2 = drop_pos as Vector2
		var bsz := BagGeometry.bag_size(container.bag_id)
		if p.x >= 0.0 and p.x <= bsz.x and p.y >= 0.0 and p.y <= bsz.y:
			entry["position_px"] = [p.x, p.y]
			entry["rotation_rad"] = drop_rot
		else:
			BagLayout.write_pose(entry, drop.at)
	else:
		BagLayout.write_pose(entry, drop.at)
	container.instances.append(entry)
	items = container.instances
	return {"ok": true, "entry": entry, "uid": uid}


func find_by_uid(uid: int) -> Dictionary:
	for it: Dictionary in container.instances:
		if int(it.get("uid", -1)) == uid:
			return it
	return {}


func remove_by_uid(uid: int) -> Dictionary:
	for i: int in range(container.instances.size()):
		if int(container.instances[i].get("uid", -1)) == uid:
			var removed: Dictionary = container.instances[i]
			container.instances.remove_at(i)
			items = container.instances
			return removed
	return {}


func upgrade() -> Dictionary:
	if not can_upgrade():
		return {"ok": false, "reason": "仓库已达最大容量（30×30）。"}
	level += 1
	container.bag_id = get_bag_id()
	# 扩容至更大木箱后重新紧凑理顺箱内物件，确保新增空间立刻可用且无悬空
	if not container.instances.is_empty():
		container._pack(container.instances)
	items = container.instances
	return {"ok": true, "level": level, "dim": get_grid_dim(), "bag_id": container.bag_id}


func to_dict() -> Dictionary:
	var arr: Array = []
	for it: Dictionary in container.instances:
		arr.append(it.duplicate(true))
	return {
		"level": level,
		"next_uid": _next_uid,
		"items": arr,
	}


func from_dict(d: Dictionary) -> void:
	reset()
	if d.is_empty():
		return
	level = clampi(int(d.get("level", 0)), 0, TIER_DIMS.size() - 1)
	_next_uid = maxi(1, int(d.get("next_uid", 1)))
	container.bag_id = get_bag_id()
	var raw_items: Array = d.get("items", [])
	for raw in raw_items:
		if not (raw is Dictionary):
			continue
		var it: Dictionary = (raw as Dictionary).duplicate(true)
		var iid: String = String(it.get("item_id", ""))
		if iid == "" or not ItemsCatalog.has_item(iid):
			continue
		var u: int = int(it.get("uid", _next_uid))
		_next_uid = maxi(_next_uid, u + 1)
		it["uid"] = u
		if not it.has("position_px"):
			it["needs_recovery"] = true
		container.instances.append(it)
	items = container.instances
