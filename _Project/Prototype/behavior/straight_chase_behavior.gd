class_name StraightChaseBehavior
extends EnemyBehavior
## 直线冲向船体，进入攻击距离后停下

func _physics_update(enemy: EnemyShip, delta: float) -> void:
	var target := enemy.get_target_position()
	if enemy.global_position.distance_to(target) <= enemy.attack_range:
		return

	enemy.global_position = enemy.global_position.move_toward(
		target,
		enemy.move_speed * delta
	)
