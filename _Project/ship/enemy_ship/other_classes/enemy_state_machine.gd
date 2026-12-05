class_name EnemyStateMachine
extends StateMachine

var enemy_ship: EnemyShip


## 只接受敌人状态；用 is 判类型，比沿脚本链比较更硬
func can_handle(next: State) -> bool:
	return next is EnemyState
	
	
func _setup_state(state: State) -> bool:
	var enemy_state := state as EnemyState
	if enemy_state == null or enemy_ship == null:
		return false
	enemy_state.enemy_ship = enemy_ship
	return true
