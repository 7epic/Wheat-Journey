class_name ItemsCatalog
extends RefCounted
## V1.2 道具、三档物理背包、38配方与四季资源生成单一真相源只读门面

const ITEMS_JSON_PATH := "res://data/items_v12.json"
const RECIPES_JSON_PATH := "res://data/recipes_v12.json"

const GIFT_CATEGORIES: Array[String] = ["food_drink", "plant", "material", "craft", "equipment"]
const GIFT_CATEGORY_NAMES: Dictionary = {
	"food_drink": "饮食",
	"plant": "植物",
	"material": "材料",
	"craft": "工艺品",
	"equipment": "装备",
}

const TOOL_NODES: Dictionary = {
	"NODE_W": {
		"id": "NODE_W",
		"name": "木材节点",
		"basic_tool": "T03",
		"basic_yield": [{"item_id": "M06", "qty": 1}],
		"adv_tool": "",
		"adv_yield": [],
		"bonus_item": "",
		"bonus_prob": 0.0,
	},
	"NODE_A": {
		"id": "NODE_A",
		"name": "动物素材节点",
		"basic_tool": "T03",
		"basic_yield": [{"item_id": "M04", "qty": 1}],
		"adv_tool": "",
		"adv_yield": [],
		"bonus_item": "M05",
		"bonus_prob": 0.30,
	},
	"NODE_C": {
		"id": "NODE_C",
		"name": "黏土节点",
		"basic_tool": "T05",
		"basic_yield": [{"item_id": "M09", "qty": 2}],
		"adv_tool": "",
		"adv_yield": [],
		"bonus_item": "",
		"bonus_prob": 0.0,
	},
}

static var _loaded: bool = false
static var _items: Dictionary = {}
static var _bags: Dictionary = {}
static var _season_group_weights: Array = []
static var _drop_pools: Dictionary = {}
static var _recipes: Array = []
static var _recipes_by_id: Dictionary = {}
static var _points_per_year: int = 5
static var _pickup_energy_cost: int = 1
static var _fifth_point_group_weights: Dictionary = {"food_drink": 70, "plant": 13, "material": 14, "tool_node": 0, "paper": 3}
static var _fifth_point_food_multipliers: Dictionary = {"W03": 2.4, "W08": 3.5, "W09": 2.4}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var f_items := FileAccess.open(ITEMS_JSON_PATH, FileAccess.READ)
	if f_items != null:
		var parsed: Variant = JSON.parse_string(f_items.get_as_text())
		if parsed is Dictionary:
			_items = parsed.get("items", {})
			_bags = parsed.get("bags", {})
			_season_group_weights = parsed.get("season_group_weights", [])
			_drop_pools = parsed.get("drop_pools", {})
			_points_per_year = int(parsed.get("points_per_year", 5))
			_pickup_energy_cost = int(parsed.get("pickup_energy_cost", 1))
			if parsed.has("fifth_point_group_weights"):
				_fifth_point_group_weights = parsed.get("fifth_point_group_weights", _fifth_point_group_weights)
			if parsed.has("fifth_point_food_multipliers"):
				_fifth_point_food_multipliers = parsed.get("fifth_point_food_multipliers", _fifth_point_food_multipliers)
	var f_rec := FileAccess.open(RECIPES_JSON_PATH, FileAccess.READ)
	if f_rec != null:
		var parsed_r: Variant = JSON.parse_string(f_rec.get_as_text())
		if parsed_r is Dictionary:
			_recipes = parsed_r.get("recipes", [])
			_recipes_by_id.clear()
			for r in _recipes:
				if r is Dictionary and r.has("id"):
					if not r.has("inputs") and r.has("ingredients"):
						r["inputs"] = r["ingredients"]
					_recipes_by_id[String(r["id"])] = r


static func get_all_items() -> Dictionary:
	_ensure_loaded()
	return _items


static func get_item(item_id: String) -> Dictionary:
	_ensure_loaded()
	return _items.get(item_id, {})


static func has_item(item_id: String) -> bool:
	_ensure_loaded()
	return _items.has(item_id)


static func get_item_name(item_id: String) -> String:
	var d := get_item(item_id)
	return String(d.get("name", item_id))


static func get_item_size_cm(item_id: String) -> Vector3:
	var d := get_item(item_id)
	var arr: Array = d.get("size_cm", [8.0, 8.0, 8.0])
	if arr.size() >= 3:
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3(8.0, 8.0, 8.0)


static func get_item_volume_cm3(item_id: String) -> float:
	var sz := get_item_size_cm(item_id)
	return sz.x * sz.y * sz.z


static func is_consumable(item_id: String) -> bool:
	var d := get_item(item_id)
	return float(d.get("thirst", 0.0)) > 0.0 or float(d.get("hunger", 0.0)) > 0.0 or float(d.get("stamina", 0.0)) > 0.0 or float(d.get("spirit", 0.0)) > 0.0


static func is_equipment(item_id: String) -> bool:
	var d := get_item(item_id)
	return String(d.get("slot", "")) != ""


static func is_bag(item_id: String) -> bool:
	var d := get_item(item_id)
	return String(d.get("slot", "")) == "bag"


static func is_warehouse_bag(bag_id: String) -> bool:
	return bag_id == "WH_20" or bag_id == "WH_25" or bag_id == "WH_30"


static func get_bag_spec(bag_id: String) -> Dictionary:
	_ensure_loaded()
	if bag_id == "WH_20":
		return {"inner_x_cm": 48.0, "inner_y_cm": 44.0, "inner_z_cm": 30.0, "mouth_x_cm": 48.0}
	if bag_id == "WH_25":
		return {"inner_x_cm": 56.0, "inner_y_cm": 52.0, "inner_z_cm": 30.0, "mouth_x_cm": 56.0}
	if bag_id == "WH_30":
		return {"inner_x_cm": 64.0, "inner_y_cm": 60.0, "inner_z_cm": 30.0, "mouth_x_cm": 64.0}
	return _bags.get(bag_id, _bags.get("E09", {}))


static func get_bag_inner_cm(bag_id: String) -> Vector3:
	var b := get_bag_spec(bag_id)
	return Vector3(
		float(b.get("inner_x_cm", 30.0)),
		float(b.get("inner_y_cm", 29.0)),
		float(b.get("inner_z_cm", 19.0))
	)


static func get_recipes() -> Array:
	_ensure_loaded()
	return _recipes


static func get_recipe(recipe_id: String) -> Dictionary:
	_ensure_loaded()
	return _recipes_by_id.get(recipe_id, {})


static func get_season_group_weights(season_idx: int) -> Dictionary:
	_ensure_loaded()
	if _season_group_weights.is_empty():
		return {"food_drink": 28, "plant": 26, "material": 28, "tool_node": 12, "paper": 6}
	return _season_group_weights[clampi(season_idx, 0, _season_group_weights.size() - 1)]


static func get_drop_pool(group_key: String) -> Array:
	_ensure_loaded()
	return _drop_pools.get(group_key, [])


static func get_points_per_year() -> int:
	_ensure_loaded()
	return maxi(1, _points_per_year)


static func get_pickup_energy_cost() -> int:
	_ensure_loaded()
	return maxi(0, _pickup_energy_cost)


static func get_fifth_point_group_weights() -> Dictionary:
	_ensure_loaded()
	return _fifth_point_group_weights


static func get_fifth_point_food_multipliers() -> Dictionary:
	_ensure_loaded()
	return _fifth_point_food_multipliers


static func get_item_size_bu(item_id: String) -> Vector2:
	var d := get_item(item_id)
	var arr: Array = d.get("size_bu", [])
	if arr.size() >= 2:
		return Vector2(float(arr[0]), float(arr[1]))
	var cm := get_item_size_cm(item_id)
	return Vector2(cm.x * 10.0, cm.y * 10.0)


static func get_item_poly_norm(item_id: String) -> Array:
	var d := get_item(item_id)
	return d.get("poly_norm", [])


static func get_item_habitat(item_id: String) -> String:
	if item_id == "NODE_C":
		return "bank"
	if is_tool_node(item_id):
		return "roadside"
	var d := get_item(item_id)
	return String(d.get("habitat", ""))


static func is_tool_node(id: String) -> bool:
	return TOOL_NODES.has(id)


static func get_tool_node(node_id: String) -> Dictionary:
	return TOOL_NODES.get(node_id, {})


static func can_tool_harvest_node(tool_id: String, node_id: String) -> bool:
	var node := get_tool_node(node_id)
	if node.is_empty():
		return false
	return tool_id == String(node.get("basic_tool", "")) or (String(node.get("adv_tool", "")) != "" and tool_id == String(node.get("adv_tool", "")))


static func roll_tool_node_yield(tool_id: String, node_id: String, rng: RandomNumberGenerator) -> Array:
	var node := get_tool_node(node_id)
	if node.is_empty():
		return []
	var out: Array = []
	if tool_id == String(node.get("adv_tool", "")) and not (node.get("adv_yield", []) as Array).is_empty():
		for e in node["adv_yield"]:
			out.append(e.duplicate())
	elif tool_id == String(node.get("basic_tool", "")):
		for e in node["basic_yield"]:
			out.append(e.duplicate())
	else:
		return []
	var bonus_id: String = String(node.get("bonus_item", ""))
	var bonus_prob: float = float(node.get("bonus_prob", 0.0))
	if bonus_id != "" and bonus_prob > 0.0 and rng.randf() < bonus_prob:
		out.append({"item_id": bonus_id, "qty": 1})
	return out


static func get_sell_price_for_instance(item_id: String, durability: int) -> int:
	## 耐久0不可作为完好交易物；旧件卖价=floor(新件卖价*剩余耐久/满耐久)
	var d := get_item(item_id)
	if d.is_empty():
		return 0
	var base_sell: int = int(d.get("sell", 0))
	var max_dur: int = int(d.get("dur", 0))
	if max_dur <= 0:
		return base_sell
	if durability <= 0:
		return 0
	return int(floor(float(base_sell) * float(durability) / float(max_dur)))
