extends EnemyState
## 冲脸型：一直贴近玩家（不再在远处停下），近了以后打单发瞄准弹


const MOVE_SPEED: float = 130.0
## 离目标多近就不再往前顶（再近会压住核心）
const STOP_DISTANCE: float = 80.0
const ATTACK_INTERVAL: float = 1.5
const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres")

var _attack_timer: float


func _init() -> void:
	state_name = &"rusher"


func _on_enter() -> void:
	_attack_timer = 0.8


func _physics_update(delta: float) -> void:
	var target_pos := enemy_ship.get_target_position()
	var to_target := target_pos - enemy_ship.global_position
	if to_target.length() > STOP_DISTANCE:
		enemy_ship.global_position += to_target.normalized() * MOVE_SPEED * delta

	_attack_timer -= delta
	if _attack_timer <= 0.0:
		enemy_ship.fire_at(target_pos, BULLET_DATA)
		_attack_timer = ATTACK_INTERVAL
