extends EnemyStateMachine


const MOVE_STATE := preload("res://停用文件/_Project/ship/enemy_ship/enemies/big_enemy/states/move_state.gd")
const ATTACK_STATE := preload("res://停用文件/_Project/ship/enemy_ship/enemies/big_enemy/states/attack_state.gd")


func _init() -> void:
	initial_state_key = &"move"
	default_state_scripts = [MOVE_STATE, ATTACK_STATE]
