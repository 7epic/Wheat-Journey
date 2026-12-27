class_name PhysicalBagContainer
extends RefCounted
## 玩家与旅伴各持有独立的二维布局。UID 在持有者的同一背包生命周期内唯一。

var bag_id: String = "E09"
var bag_durability: int = 36
var bag_max_durability: int = 36
var instances: Array[Dictionary] = []
var _next_uid: int = 1


func reset_as_bag(p_bag_id: String = "E09", p_durability: int = -1) -> void:
	bag_id = p_bag_id
	var spec := ItemsCatalog.get_item(bag_id)
	bag_max_durability = int(spec.get("dur", 36))
	bag_durability = bag_max_durability if p_durability < 0 else clampi(p_durability, 0, bag_max_durability)
	instances.clear()
	_next_uid = 1


func get_inner_cm() -> Vector3:
	return ItemsCatalog.get_bag_inner_cm(bag_id)


func is_broken() -> bool:
	return bag_durability <= 0


func is_empty() -> bool:
	return instances.is_empty()


func count_item(item_id: String) -> int:
	var n: int = 0
	for inst in instances:
		if String(inst.get("item_id", "")) == item_id:
			n += 1
	return n


func get_item_counts() -> Dictionary:
	var counts: Dictionary = {}
	for inst in instances:
		var iid := String(inst.get("item_id", ""))
		counts[iid] = int(counts.get(iid, 0)) + 1
	return counts


func find_instance_by_uid(uid: int) -> Dictionary:
	for inst in instances:
		if int(inst.get("uid", -1)) == uid:
			return inst
	return {}


func find_first_instance(item_id: String, min_durability: int = -1) -> Dictionary:
	for inst in instances:
		if String(inst.get("item_id", "")) != item_id:
			continue
		if min_durability >= 0 and int(inst.get("durability", 0)) < min_durability:
			continue
		return inst
	return {}


func make_instance_dict(item_id: String, durability: int = -1, is_gift: bool = false, is_personal_shareable: bool = false) -> Dictionary:
	var spec := ItemsCatalog.get_item(item_id)
	var max_dur: int = int(spec.get("dur", 0))
	var dur: int = max_dur if durability < 0 else clampi(durability, 0, max_dur)
	var uid := _next_uid
	_next_uid += 1
	return {
		"uid": uid,
		"item_id": item_id,
		"durability": dur,
		"max_durability": max_dur,
		"is_gift": is_gift,
		"is_personal_shareable": is_personal_shareable,
	}


func placed() -> Array[Dictionary]:
	return instances.filter(func(item: Dictionary) -> bool: return item.has("position_px"))


func needs_recovery() -> bool:
	return instances.any(func(item: Dictionary) -> bool: return not item.has("position_px"))


func has_fit_space(item_id: String, preferred_rad: float = 0.0) -> bool:
	if is_broken() or needs_recovery() or not ItemsCatalog.has_item(item_id) or BagGeometry.footprint(item_id) == null:
		return false
	return not BagLayout.find_drop(bag_id, placed(), item_id, preferred_rad).is_empty()


func can_fit_item(item_id: String) -> bool:
	# 付费/制作/取货/卸装备等高价值事务必须严格预检真实容积，禁止满包扣费后滚落吞物
	return has_fit_space(item_id, 0.0)


func can_fit_after_removing(remove_reqs: Array, add_item_ids: Array[String]) -> bool:
	if is_broken() and not add_item_ids.is_empty():
		return false
	if needs_recovery() and not add_item_ids.is_empty():
		return false
	var sim: Array[Dictionary] = []
	for inst in placed():
		sim.append(inst.duplicate(true))
	for req in remove_reqs:
		var req_id := String(req.get("item_id", ""))
		var req_uid := int(req.get("uid", -1))
		var qty := int(req.get("qty", 1))
		for _q in range(qty):
			var index := sim.find_custom(func(item: Dictionary) -> bool:
				return String(item.get("item_id", "")) == req_id and (req_uid <= 0 or int(item.get("uid", -1)) == req_uid)
			)
			if index < 0:
				return false
			sim.remove_at(index)
	for add_id in add_item_ids:
		if not ItemsCatalog.has_item(add_id) or BagGeometry.footprint(add_id) == null:
			return false
		var drop := BagLayout.find_drop(bag_id, sim, add_id, 0.0)
		if drop.is_empty():
			return false
		var fake_inst := {"uid": -1, "item_id": add_id}
		BagLayout.write_pose(fake_inst, drop.at)
		sim.append(fake_inst)
	return true


static func _place(target: String, existing: Array[Dictionary], item: Dictionary, angle: float = 0.0) -> bool:
	var drop := BagLayout.find_drop(target, existing, item.item_id, angle)
	if drop.is_empty():
		var inner := FieldArt.bag_size(target)
		BagLayout.write_pose(item, Transform2D(angle, Vector2(inner.x * 0.5, -12.0)))
	else:
		BagLayout.write_pose(item, drop.at)
	existing.append(item)
	return true


func try_add_item_strict(item_id: String, durability: int = -1, is_gift: bool = false, is_personal_shareable: bool = false, preferred_planar_deg: int = 0) -> Dictionary:
	var check := can_receive(item_id)
	if not check.ok:
		return check
	var angle := deg_to_rad(preferred_planar_deg)
	var drop := BagLayout.find_drop(bag_id, placed(), item_id, angle)
	if drop.is_empty():
		return {"ok": false, "reason": "背包空间不足，放不下「%s」，请先整理或腾出空位。" % ItemsCatalog.get_item_name(item_id)}
	var inst := make_instance_dict(item_id, durability, is_gift, is_personal_shareable)
	BagLayout.write_pose(inst, drop.at)
	instances.append(inst)
	return {"ok": true, "instance": inst}


func try_add_item(item_id: String, durability: int = -1, is_gift: bool = false, is_personal_shareable: bool = false, preferred_planar_deg: int = 0) -> Dictionary:
	var check := can_receive(item_id)
	if not check.ok:
		return check
	var angle := deg_to_rad(preferred_planar_deg)
	var drop := BagLayout.find_drop(bag_id, placed(), item_id, angle)
	var inst := make_instance_dict(item_id, durability, is_gift, is_personal_shareable)
	if drop.is_empty():
		var inner := FieldArt.bag_size(bag_id)
		BagLayout.write_pose(inst, Transform2D(angle, Vector2(inner.x * 0.5, -12.0)))
	else:
		BagLayout.write_pose(inst, drop.at)
	instances.append(inst)
	return {"ok": true, "instance": inst}


func can_receive(id: String) -> Dictionary:
	if is_broken():
		return {"ok": false, "reason": "背包已损坏，请先换包。"}
	if needs_recovery():
		return {"ok": false, "reason": "请先处理旧档中待安放的物品。"}
	if not ItemsCatalog.has_item(id) or BagGeometry.footprint(id) == null:
		return {"ok": false, "reason": "缺少物品轮廓，已保留原物。"}
	return {"ok": true}


# 重排与收取共用此提交点。只认可本次模拟提供的姿态，ID、UID 和耐久由玩法决定。
func accept_poses(poses: Dictionary, incoming: Array[String] = [], rescue_uid: int = -1) -> bool:
	var result := placed()
	if rescue_uid > 0:
		var old := find_instance_by_uid(rescue_uid)
		if old.is_empty() or old.has("position_px"):
			return false
		result.append(old)
	var first_uid := _next_uid
	for id in incoming:
		if not can_receive(id).ok:
			_next_uid = first_uid
			return false
		result.append(make_instance_dict(id))
	_next_uid = first_uid
	if poses.size() != result.size():
		return false
	for item in result:
		var p: Variant = poses.get(int(item.uid))
		if not p is Transform2D or not p.is_finite():
			return false
	for item in result:
		BagLayout.write_pose(item, poses[int(item.uid)])
		if int(item.uid) >= first_uid:
			instances.append(item)
	_next_uid += incoming.size()
	return true


func next_uid() -> int:
	return _next_uid


func remove_instance_by_uid(uid: int) -> Dictionary:
	for i in range(instances.size()):
		if int(instances[i].get("uid", -1)) == uid:
			var removed := instances[i]
			instances.remove_at(i)
			return removed
	return {}


func remove_first_item(item_id: String, min_durability: int = -1) -> Dictionary:
	for i in range(instances.size()):
		var inst := instances[i]
		if String(inst.get("item_id", "")) != item_id:
			continue
		if min_durability >= 0 and int(inst.get("durability", 0)) < min_durability:
			continue
		instances.remove_at(i)
		return inst
	return {}


func plan_swap(new_bag_id: String, new_durability: int = -1, from_uid: int = -1) -> Dictionary:
	if not ItemsCatalog.is_bag(new_bag_id):
		return {"ok": false, "reason": "目标不是合法背包。"}
	var trial := PhysicalBagContainer.new()
	trial.reset_as_bag(new_bag_id, new_durability)
	trial._next_uid = _next_uid
	var stock := instances.duplicate(true)
	if from_uid > 0:
		var index := stock.find_custom(func(item: Dictionary) -> bool: return int(item.uid) == from_uid and item.item_id == new_bag_id)
		if index < 0:
			return {"ok": false, "reason": "未找到要换上的背包。"}
		stock.remove_at(index)
	# 必须连同折叠后的旧包一起放下。新包只有在所有权能完整转移时才可换上。
	stock.append(trial.make_instance_dict(bag_id, bag_durability))
	trial._pack(stock)
	if trial.needs_recovery() or not BagLayout.valid(new_bag_id, trial.instances):
		return {"ok": false, "reason": "新背包装不下全部物品和折好的旧包。"}
	return {"ok": true, "old_bag_id": bag_id, "old_durability": bag_durability, "bag": trial}


func try_swap_bag(new_bag_id: String, new_durability: int = -1, from_uid: int = -1) -> Dictionary:
	var plan := plan_swap(new_bag_id, new_durability, from_uid)
	if plan.ok:
		from_dict(plan.bag.to_dict())
	return plan


# 仅换包或迁移旧布局时允许重新试放。旧物确实放不下时保留原实例，明确列出，禁止继续入包。
func _pack(stock: Array[Dictionary]) -> void:
	var trial := stock.duplicate()
	trial.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left := BagGeometry.footprint(a.item_id)
		var right := BagGeometry.footprint(b.item_id)
		if left == null or right == null:
			return left != null
		return left.visible_size.length_squared() > right.visible_size.length_squared()
	)
	var settled: Array[Dictionary] = []
	for item in trial:
		var angle := float(item.get("rotation_rad", deg_to_rad(float(item.get("planar_angle_deg", 0)))))
		for key in ["pos_cm", "size_cm", "rot_idx", "planar_angle_deg", "position_px", "rotation_rad"]:
			item.erase(key)
		_place(bag_id, settled, item, angle)
	instances = stock


func to_dict() -> Dictionary:
	return {
		"layout_version": 2,
		"bag_id": bag_id,
		"bag_durability": bag_durability,
		"bag_max_durability": bag_max_durability,
		"next_uid": _next_uid,
		"instances": instances.duplicate(true),
	}


func from_dict(d: Dictionary) -> void:
	var id := str(d.get("bag_id", "E09"))
	reset_as_bag(id if ItemsCatalog.is_bag(id) else "E09", int(d.get("bag_durability", -1)))
	_next_uid = maxi(1, int(d.get("next_uid", 1)))
	var seen := {}
	for raw in d.get("instances", []):
		if not raw is Dictionary or not raw.has("item_id"):
			continue
		var item: Dictionary = raw.duplicate(true)
		var uid := int(item.get("uid", 0))
		if uid <= 0 or seen.has(uid):
			uid = _next_uid
		item.uid = uid
		seen[uid] = true
		_next_uid = maxi(_next_uid, uid + 1)
		instances.append(item)
	if int(d.get("layout_version", 0)) != 2:
		_pack(instances)
