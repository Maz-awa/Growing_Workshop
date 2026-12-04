class_name EnemyStateMachine
extends StateMachine

var enemy_ship: EnemyShip


func _init(p_enemy_ship: EnemyShip, initial: State = null) -> void:
	enemy_ship = p_enemy_ship
	allowed_state_script = preload("res://_Project/Prototype/ship/enemy_ship/enemy_state.gd")
	_current = initial
