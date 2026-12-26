class_name RecipeDef
extends Resource
## 制作配方静态定义（稳定 ID，关联物品 ID）

@export var id: String = ""
@export var display_name: String = ""
@export var output_item_id: String = ""
@export var output_qty: int = 1
@export var ingredients: Dictionary = {} # { item_id: int_qty }
@export var requires_campfire: bool = false
@export var uses_tool: bool = true
@export var description: String = ""
