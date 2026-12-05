extends EnemyStateMachine
## big_enemy 的状态机：先向下移动，停下后进入环形攻击


const MOVE_STATE := preload("res://_Project/ship/enemy_ship/enemies/big_enemy/states/move_state.gd")
const ATTACK_STATE := preload("res://_Project/ship/enemy_ship/enemies/big_enemy/states/attack_state.gd")


func _init() -> void:
	initial_state_key = &"move"
	default_state_scripts = [MOVE_STATE, ATTACK_STATE]
