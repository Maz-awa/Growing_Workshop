extends EnemyState
## 沿外部指定的方向匀速直线移动，同时朝世界下方定时射击
## 必须先真正进入过战斗区域，之后离开满一定时间才自行消失


## 子弹模板，复用 basic_enemy 那份（自带敌人子弹 type）
const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres")
## 移动速度恒定，像素/秒
const MOVE_SPEED: float = 300.0
## 两发之间的秒数
const SHOOT_INTERVAL: float = 0.2
## 离开战斗区域后还要飞多久才消失，秒
const OFF_SCREEN_LIFETIME: float = 0.5
## 射击方向固定朝世界下方
const SHOOT_AIM_OFFSET: Vector2 = Vector2(0.0, 100.0)

## 外部通过 enemy_ship.extra_data 传移动方向用的 key
const MOVE_DIRECTION_KEY: StringName = &"move_direction"
## 外部通过 enemy_ship.extra_data 传战斗区域用的 key
const PLAY_BOUNDS_KEY: StringName = &"play_bounds"
## 外部没给方向时的默认值
const DEFAULT_MOVE_DIRECTION: Vector2 = Vector2.DOWN

var _shoot_timer: float = 0.0
var _off_screen_time: float = 0.0
## 是否已经进入过战斗区域，没进过就不算出屏
var _has_entered: bool = false


func _init() -> void:
	state_name = &"small"


func _on_enter() -> void:
	_shoot_timer = 0.0
	_off_screen_time = 0.0
	_has_entered = false


func _physics_update(delta: float) -> void:
	# 沿外部指定的方向匀速移动，方向本身在状态生命周期内不改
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


## 从 extra_data 读战斗区域，没给就当作永远在区域内
func _get_play_bounds() -> Rect2:
	var value: Variant = enemy_ship.extra_data.get(PLAY_BOUNDS_KEY)
	if value is Rect2:
		return value
	return Rect2()


## 先进入过战斗区域，再离开满 OFF_SCREEN_LIFETIME 才死
func _update_off_screen(delta: float) -> void:
	var bounds := _get_play_bounds()
	if not bounds.has_area():
		return

	if bounds.has_point(enemy_ship.global_position):
		_has_entered = true
		_off_screen_time = 0.0
		return

	# 还没进来过，不算离开
	if not _has_entered:
		return

	_off_screen_time += delta
	if _off_screen_time < OFF_SCREEN_LIFETIME:
		return

	var stats := enemy_ship.get_stats()
	if stats != null:
		stats.die(ShipStats.DeathCause.LEFT_SCREEN)
