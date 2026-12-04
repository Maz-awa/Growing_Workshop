extends EnemyState
## 直线冲向目标，进入攻击距离后切到攻击状态

# 这里下一个状态是固定的，就单独设一个常量方便看和改
const NEXT_STATE


func _physics_update(delta: float) -> void:
	var target := enemy_ship.get_target_position()

	if enemy_ship.global_position.distance_to(target) <= enemy_ship.attack_range:
		change_state_to(AttackState.new(enemy_ship))
		return

	enemy_ship.global_position = enemy_ship.global_position.move_toward(
		target,
		enemy_ship.move_speed * delta
	)
