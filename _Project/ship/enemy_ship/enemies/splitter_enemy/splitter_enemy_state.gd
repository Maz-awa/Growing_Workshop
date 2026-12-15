extends EnemyState
## 分裂型本体：慢速靠近后停下，定时打两连发（死后分裂由 EnemyManager 按配置处理）


const MOVE_SPEED: float = 55.0
const STOP_DISTANCE: float = 190.0
const ATTACK_INTERVAL: float = 2.4
const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres")
const SPREAD_DEGREE: float = 10.0
const AIM_RADIUS: float = 100.0

var _attack_timer: float


func _init() -> void:
	state_name = &"splitter"


func _on_enter() -> void:
	_attack_timer = ATTACK_INTERVAL


func _physics_update(delta: float) -> void:
	var target_pos := enemy_ship.get_target_position()
	var to_target := target_pos - enemy_ship.global_position
	if to_target.length() > STOP_DISTANCE:
		enemy_ship.global_position += to_target.normalized() * MOVE_SPEED * delta

	_attack_timer -= delta
	if _attack_timer <= 0.0:
		_fire_pair(target_pos)
		_attack_timer = ATTACK_INTERVAL


func _fire_pair(p_target_pos: Vector2) -> void:
	var origin := enemy_ship.global_position
	var base_angle := (p_target_pos - origin).angle()
	for offset_degree in [-SPREAD_DEGREE, SPREAD_DEGREE]:
		var aim := origin + Vector2.from_angle(base_angle + deg_to_rad(offset_degree)) * AIM_RADIUS
		enemy_ship.fire_at(aim, BULLET_DATA)
