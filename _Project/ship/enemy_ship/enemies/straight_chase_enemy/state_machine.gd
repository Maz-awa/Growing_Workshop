extends EnemyStateMachine
## 直线追击 + 远程攻击的敌人状态机


const CHASE_STATE := preload("res://_Project/ship/enemy_ship/enemies/straight_chase_enemy/states/straight_chase_state.gd")
const ATTACK_STATE := preload("res://_Project/ship/enemy_ship/enemies/straight_chase_enemy/states/attack_state.gd")


func _init() -> void:
	initial_state_key = &"chase"
	default_state_scripts = [CHASE_STATE, ATTACK_STATE]
