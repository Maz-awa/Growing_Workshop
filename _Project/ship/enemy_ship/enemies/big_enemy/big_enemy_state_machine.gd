extends EnemyStateMachine


const MOVE_STATE := preload("res://_Project/ship/enemy_ship/enemies/big_enemy/states/move_state.gd")
const ATTACK_STATE := preload("res://_Project/ship/enemy_ship/enemies/big_enemy/states/attack_state.gd")


## 两段状态：先 move 压进来，再 attack 原地放环形弹
func _init() -> void:
	initial_state_key = &"move"
	default_state_scripts = [MOVE_STATE, ATTACK_STATE]
