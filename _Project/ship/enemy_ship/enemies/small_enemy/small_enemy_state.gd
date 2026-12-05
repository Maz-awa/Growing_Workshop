extends EnemyState
## 沿外部指定的方向持续直线移动，同时朝世界下方定时射击
## 飞出战斗区域后继续飞 1 秒再自行消失


## 子弹模板，复用 basic_enemy 那份（自带敌人子弹 type）
const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres")
## 移动速度，像素/秒
const MOVE_SPEED: float = 200.0
## 两发之间的秒数
const SHOOT_INTERVAL: float = 0.2
## 飞出战斗区域后还要飞多久才消失，秒
const OFF_SCREEN_LIFETIME: float = 1.0
## 射击方向固定朝世界下方
const SHOOT_AIM_OFFSET: Vector2 = Vector2(0.0, 100.0)
## 外部通过 enemy_ship.extra_data 传移动方向用的 key
const MOVE_DIRECTION_KEY: StringName = &"move_direction"
## 外部没给方向时的默认值
const DEFAULT_MOVE_DIRECTION: Vector2 = Vector2.DOWN

var _shoot_timer: float = 0.0
var _off_screen_time: float = 0.0


func _init() -> void:
	state_name = &"small"


func _on_enter() -> void:
	_shoot_timer = 0.0
	_off_screen_time = 0.0


func _physics_update(delta: float) -> void:
	# 沿外部指定的方向持续移动，方向本身在状态生命周期内不改
	var direction := _get_move_direction()
	if direction != Vector2.ZERO:
		enemy_ship.global_position += direction.normalized() * MOVE_SPEED * delta

	# 朝世界下方定时射击
	_shoot_timer -= delta
	if _shoot_timer <= 0.0:
		enemy_ship.fire_at(enemy_ship.global_position + SHOOT_AIM_OFFSET, BULLET_DATA)
		_shoot_timer = SHOOT_INTERVAL

	_update_off_screen(delta)


## 从 extra_data 读移动方向，没给或类型不对就用默认值
func _get_move_direction() -> Vector2:
	var value: Variant = enemy_ship.extra_data.get(MOVE_DIRECTION_KEY)
	if value is Vector2:
		return value
	return DEFAULT_MOVE_DIRECTION


## 飞出战斗区域后开始计时，够时长就自行消失
func _update_off_screen(delta: float) -> void:
	var bounds := enemy_ship.despawn_bounds
	if not bounds.has_area() or bounds.has_point(enemy_ship.global_position):
		_off_screen_time = 0.0
		return

	_off_screen_time += delta
	if _off_screen_time < OFF_SCREEN_LIFETIME:
		return

	var stats := enemy_ship.get_stats()
	if stats != null:
		stats.die(ShipStats.DeathCause.LEFT_SCREEN)
