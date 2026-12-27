class_name BagTransaction
extends RefCounted
## 用临时会话执行现有校验和结算，刚体通过后才把变化提交给本局。
## 只接收会影响背包的命令。试算不推进本局随机数，不发送本局信号。
const COMMANDS := [
	&"use_consumable", &"equip_item", &"unequip_slot", &"sell_bag_item",
	&"dismantle_bag_item", &"dismantle_equipped_slot", &"craft_recipe", &"buy_station_item",
	&"companion_gift", &"companion_take_item", &"claim_pending_event_reward"
]

var trial: JourneySession
var result: Dictionary
var command: StringName
var _args: Array = []
var changed_player := false
var changed_companion := false
var _before: Dictionary
var _rng_state: int
var _finished := false


func plan(source: JourneySession, action: StringName, args: Array) -> bool:
	if trial != null or not COMMANDS.has(action):
		return false
	command = action
	_args = args.duplicate()
	_before = source.to_save_dict()
	_rng_state = source.rng.state
	trial = JourneySession.new()
	trial.audio_enabled = false
	trial.from_save_dict(_before)
	trial.rng.state = _rng_state
	result = trial.callv(command, args)
	if not result.get("ok", false):
		return false
	changed_player = trial.bag.to_dict() != _before.bag
	changed_companion = trial.companion != null and trial.companion.bag.to_dict() != _before.companion.bag
	return true


func commit(source: JourneySession) -> bool:
	if _finished or not result.get("ok", false) or source.rng.state != _rng_state or source.to_save_dict() != _before:
		return false
	_finished = true
	# 一次执行，保留既有会话、时钟、镜头和信号连接。只提交命令涉及的状态。
	if changed_player:
		source.bag.from_dict(trial.bag.to_dict())
	source.equipment = trial.equipment
	source.survival = trial.survival
	source.zero_years = trial.zero_years
	source.gold = trial.gold
	source.station_market_stock = trial.station_market_stock
	source.pending_event_rewards = trial.pending_event_rewards
	if command in [&"companion_take_item", &"companion_gift"]:
		source.companion = trial.companion
		source.companion_action_used_this_year = trial.companion_action_used_this_year
		source.interacted_with_companion_this_year = trial.interacted_with_companion_this_year
	source.rng.state = trial.rng.state
	source.logs = trial.logs
	if source.logs != _before.logs and not source.logs.is_empty():
		source.log_appended.emit(source.logs.back())
	# 转发交互与获得物品表现信号（trial 为临时沙盒会话，其信号不会传给真实场景）
	match command:
		&"companion_gift":
			source.companion_interaction_performed.emit("gift", result)
		&"companion_take_item":
			source.companion_interaction_performed.emit("take_item", result)
		&"use_consumable":
			source.item_acquired_visual.emit("eat_bag", String(result.get("item_id", "")), true)
		&"claim_pending_event_reward":
			source.item_acquired_visual.emit("event_reward", String(result.get("item_id", "")), bool(result.get("direct_consume", false)))
		&"buy_station_item":
			var buy_id := String(result.get("item_id", _args[0] if _args.size() > 0 else ""))
			source.item_acquired_visual.emit("buy", buy_id, false)
		&"craft_recipe":
			source.item_acquired_visual.emit("craft", String(result.get("output_id", "")), false)
	source.state_changed.emit()
	return true
