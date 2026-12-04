extends EnemyState
## 直线冲向目标，进入攻击距离后切到攻击状态


func _init() -> void:
	state_name = &"chase"


func _physics_update(delta: float) -> void:
	var enemy_stats := enemy_ship.get_stats()
	if enemy_stats == null:
		return

	var target := enemy_ship.get_target_position()

	if enemy_ship.get_aim_position().distance_to(target) <= enemy_stats.attack_range:
		change_state_to(&"attack")
		return

	enemy_ship.global_position = enemy_ship.global_position.move_toward(
		target,
		enemy_stats.move_speed * delta
	)
