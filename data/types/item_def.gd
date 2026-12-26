class_name ItemDef
extends Resource
## 物品/装备静态定义（稳定 ID，禁止在逻辑层硬编码物品属性）

@export var id: String = ""
@export var display_name: String = ""
@export var category: String = "consumable" # consumable | material | gift | equipment
@export var equip_slot: String = "" # "" | hat | coat | pants | shoes | bag | tool
@export var max_durability: int = 0
@export var weight: float = 0.5
@export var price: int = 5
@export var thirst: float = 0.0
@export var hunger: float = 0.0
@export var stamina: float = 0.0
@export var spirit: float = 0.0
@export var gift_tag: String = ""
@export var carry_bonus: float = 0.0
@export var thirst_mitigation: float = 0.0
@export var hunger_mitigation: float = 0.0
@export var stamina_mitigation: float = 0.0
@export var spirit_mitigation: float = 0.0
@export var road_spawn: bool = false
@export var road_food_water: bool = false
@export var npc_shareable: bool = false
@export var market_sellable: bool = false
@export var color: Color = Color(0.85, 0.72, 0.42)
@export var asset_id: String = ""
@export var description: String = ""
