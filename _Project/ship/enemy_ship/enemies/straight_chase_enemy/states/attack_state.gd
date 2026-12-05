extends EnemyState
## 原地发射子弹，超距或失去目标时切回追击
## 攻击参数属于这个状态，不挂在敌人本体上

const ATTACK_CONFIG := preload("res://_Project/ship/enemy_ship/enemies/straight_chase_enemy/attack_config.tres")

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

	var target := enemy_ship.get_target_position()

	if enemy_ship.get_aim_position().distance_to(target) > ATTACK_CONFIG.attack_range:
		change_state_to(&"chase")
		return

	if _cooldown_frames > 0:
		_cooldown_frames -= 1
		return

	enemy_ship.fire_at(target, ATTACK_CONFIG.bullet_data)
	_cooldown_frames = ATTACK_CONFIG.attack_interval_frames
