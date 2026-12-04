class_name EnemyStateMachine
extends StateMachine

var ship: EnemyShip


func _init(p_ship: EnemyShip, initial: State = null) -> void:
	ship = p_ship
	allowed_state_script = preload("res://_Project/Prototype/entity/ship/enemy_ship/enemy_state.gd")
	_current = initial
