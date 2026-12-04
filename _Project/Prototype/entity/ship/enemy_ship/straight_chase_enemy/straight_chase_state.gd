extends EnemyState
## 直线冲向目标，进入攻击距离后切到攻击状态

func physics_update(delta: float) -> void:
	var target := ship.get_target_position()

	if ship.global_position.distance_to(target) <= ship.attack_range:
		ship.change_state(AttackState.new(ship))
		return

	ship.global_position = ship.global_position.move_toward(
		target,
		ship.move_speed * delta
	)
