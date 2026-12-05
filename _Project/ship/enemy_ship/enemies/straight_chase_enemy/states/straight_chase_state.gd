extends EnemyState
## 直线冲向目标，进入攻击距离后切到攻击状态

## 移动速度是状态的职责，不放在敌人配置里
const MOVE_SPEED: float = 60.0
## 进入这个距离就交给攻击状态。两个状态各自持有自己的判断阈值，
## 状态之间不共享配置资源
const ATTACK_RANGE: float = 200.0


func _init() -> void:
	state_name = &"chase"


func _physics_update(delta: float) -> void:
	var target := enemy_ship.get_target_position()

	if enemy_ship.get_aim_position().distance_to(target) <= ATTACK_RANGE:
		change_state_to(&"attack")
		return

	enemy_ship.global_position = enemy_ship.global_position.move_toward(
		target,
		MOVE_SPEED * delta
	)
