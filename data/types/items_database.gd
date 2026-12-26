class_name ItemsDatabase
extends Resource
## 物品与配方配置总表（静态配置层，单一真相源）

@export var items: Array[ItemDef] = []
@export var recipes: Array[RecipeDef] = []

var _item_index: Dictionary = {}
var _recipe_index: Dictionary = {}


func _ensure_indexed() -> void:
	if _item_index.is_empty() and not items.is_empty():
		for it in items:
			if it != null and not it.id.is_empty():
				_item_index[it.id] = it
	if _recipe_index.is_empty() and not recipes.is_empty():
		for r in recipes:
			if r != null and not r.id.is_empty():
				_recipe_index[r.id] = r


func get_item(item_id: String) -> ItemDef:
	_ensure_indexed()
	return _item_index.get(item_id, null)


func get_recipe(recipe_id: String) -> RecipeDef:
	_ensure_indexed()
	return _recipe_index.get(recipe_id, null)


func get_road_spawn_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for it in items:
		if it != null and it.road_spawn:
			out.append(it.id)
	return out


func get_road_food_water_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for it in items:
		if it != null and it.road_food_water:
			out.append(it.id)
	return out


func get_npc_shareable_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for it in items:
		if it != null and it.npc_shareable:
			out.append(it.id)
	return out


func get_market_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for it in items:
		if it != null and it.market_sellable:
			out.append(it.id)
	return out


func get_equipment_slots() -> PackedStringArray:
	return PackedStringArray(["hat", "coat", "pants", "shoes", "bag", "tool"])


func get_slot_label(slot: String) -> String:
	match slot:
		"hat": return "帽子"
		"coat": return "外套"
		"pants": return "下装"
		"shoes": return "鞋履"
		"bag": return "背包"
		"tool": return "工具"
		_: return slot
