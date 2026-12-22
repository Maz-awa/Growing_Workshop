extends EnemyState
## 风筝型：和玩家保持距离（太近就退、太远就靠近一点），定时三连发


const KEEP_DISTANCE: float = 120.0
## 距离差缓冲带，避免在临界点上来回抖
const DISTANCE_BUFFER: float = 40.0
const RETREAT_SPEED: float = 110.0
const APPROACH_SPEED: float = 90.0
const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres")
## 相邻两发之间的角度偏移，度
const SPREAD_DEGREE: float = 8.0
const SPREAD_OFFSETS: Array[float] = [-SPREAD_DEGREE, 0.0, SPREAD_DEGREE]
## 取瞄准点用的半径，只影响朝向，不影响落点
const AIM_RADIUS: float = 100.0


func _init() -> void:
	state_name = &"kiter"


## 距离小于 KEEP_DISTANCE 就沿反方向退，超过 KEEP_DISTANCE + 60 再靠近；
## 中间留出 60 的缓冲带，避免在临界距离上来回抖
func _physics_update(delta: float) -> void:
	var target_pos := enemy_ship.get_target_position()
	var to_target := target_pos - enemy_ship.global_position
	var distance := to_target.length()

	if distance > 0.001:
		var direction := to_target / distance
		if distance < KEEP_DISTANCE:
			enemy_ship.global_position -= direction * RETREAT_SPEED * delta
		elif distance > KEEP_DISTANCE + DISTANCE_BUFFER:
			enemy_ship.global_position += direction * APPROACH_SPEED * delta

	# 退到战斗区边界就停住，别退出去白送
	var bounds: Rect2 = enemy_ship.extra_data.get(&"play_bounds", Rect2())
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		enemy_ship.global_position = enemy_ship.global_position.clamp(bounds.position, bounds.end)


func _attack() -> void:
	_fire_spread(enemy_ship.get_target_position())


func _fire_spread(p_target_pos: Vector2) -> void:
	var origin := enemy_ship.global_position
	var base_angle := (p_target_pos - origin).angle()
	for offset_degree in SPREAD_OFFSETS:
		var aim := origin + Vector2.from_angle(base_angle + deg_to_rad(offset_degree)) * AIM_RADIUS
		enemy_ship.fire_at(aim, BULLET_DATA)
