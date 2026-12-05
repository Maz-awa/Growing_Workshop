extends EnemyState
## 直线冲向目标，进入攻击距离后切到攻击状态

## 攻击距离属于攻击状态，这里只是提前读一下用来判断何时切换
const ATTACK_CONFIG := preload("res://_Project/ship/enemy_ship/enemies/straight_chase_enemy/attack_config.tres")


func _init() -> void:
	state_name = &"chase"


func _physics_update(delta: float) -> void:
	var enemy_stats := enemy_ship.get_stats()
	if enemy_stats == null:
		return

	var target := enemy_ship.get_target_position()

	if enemy_ship.get_aim_position().distance_to(target) <= ATTACK_CONFIG.attack_range:
		change_state_to(&"attack")
		return

	enemy_ship.global_position = enemy_ship.global_position.move_toward(
		target,
		enemy_stats.move_speed * delta
	)
