extends EnemyState
## 原地发射子弹，超距或失去目标时切回追击

var _cooldown_frames: int


func _init() -> void:
	state_name = &"attack"


func _on_enter() -> void:
	# 状态实例复用，每次进入都要清掉上一轮残留的冷却
	_cooldown_frames = 0


func _physics_update(_delta: float) -> void:
	if enemy_ship.target_entity == null:
		change_state_to(&"chase")
		return

	var enemy_stats := enemy_ship.get_stats()
	if enemy_stats == null:
		return

	var target := enemy_ship.get_target_position()

	if enemy_ship.get_aim_position().distance_to(target) > enemy_stats.attack_range:
		change_state_to(&"chase")
		return

	if _cooldown_frames > 0:
		_cooldown_frames -= 1
		return

	enemy_ship.fire_at(target)
	_cooldown_frames = enemy_stats.attack_interval_frames
