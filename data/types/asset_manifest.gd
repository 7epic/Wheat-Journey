class_name AssetManifest
extends Resource
## 弱耦合 3D 资产映射表：按稳定 asset_id 绑定外部场景/网格，缺资产自动回退低模规格

@export var entries: Dictionary = {} # { asset_id: { "scene_path": String, "fallback_shape": String, "color": Color, "scale": Vector3 } }


func get_entry(asset_id: String) -> Dictionary:
	return entries.get(asset_id, {})
