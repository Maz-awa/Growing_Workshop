extends EnemyState


## 子弹模板，复用 basic_enemy 那份（自带敌人子弹 type）
const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres")
## 移动速度恒定，像素/秒
const MOVE_SPEED: float = 200.0
## 每轮连发多少发
const BURST_COUNT: int = 5
## 连发之间的秒数
const BURST_INTERVAL: float = 0.1
## 一轮总时长：5 × 0.1 秒连发 + 1.5 秒冷却
## 从 1.1 抬到 2.0 与另外两种敌人统一节奏，平均 2.5 发/秒
const CYCLE_TIME: float = 1.5
## 离开战斗区域后还要飞多久才消失，秒
const OFF_SCREEN_LIFETIME: float = 0.5

## 外部通过 enemy_ship.extra_data 传移动方向用的 key
const MOVE_DIRECTION_KEY: StringName = &"move_direction"
## 外部通过 enemy_ship.extra_data 传战斗区域用的 key
const PLAY_BOUNDS_KEY: StringName = &"play_bounds"
## 外部没给方向时的默认值
const DEFAULT_MOVE_DIRECTION: Vector2 = Vector2.DOWN

## 当前处在循环的第几秒
var _cycle_time: float = 0.0
## 本轮已经打到第几发
var _fire_index: int = 0
var _off_screen_time: float = 0.0
## 是否已经进入过战斗区域，没进过就不算出屏
var _has_entered: bool = false


func _init() -> void:
	state_name = &"small"
	
	
## 状态实例复用：连发游标、循环计时、出屏计时都要在这里归零
func _on_enter() -> void:
	_cycle_time = 0.0
	_fire_index = 0
	_off_screen_time = 0.0
	_has_entered = false
	
	
## 每帧三件事：沿外部给的方向平移 → 按连发节奏开火 → 判是否已经飞出作战区
## 出屏判定依赖 extra_data 里的 play_bounds，没给就当作永远在区域内（不会自杀）
func _physics_update(delta: float) -> void:
	# 沿外部指定的方向匀速移动，方向本身在状态生命周期内不改
	var direction := _get_move_direction()
	if direction != Vector2.ZERO:
		enemy_ship.global_position += direction.normalized() * MOVE_SPEED * delta
		
	_update_shooting(delta)
	_update_off_screen(delta)
	
	
## 连发 BURST_COUNT 发、每发间隔 BURST_INTERVAL，之后进入冷却，一轮共 CYCLE_TIME
func _update_shooting(delta: float) -> void:
	_cycle_time += delta
	
	# 连发区间内按每个发射点补发，一帧跨过多个点也不会漏
	while _fire_index < BURST_COUNT and _cycle_time >= float(_fire_index) * BURST_INTERVAL:
		enemy_ship.fire_at(enemy_ship.get_target_position(), BULLET_DATA)
		_fire_index += 1
		
	if _cycle_time >= CYCLE_TIME:
		_cycle_time -= CYCLE_TIME
		_fire_index = 0
		
		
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
