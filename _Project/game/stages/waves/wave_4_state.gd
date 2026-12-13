extends WaveState

const BASIC_KEY: StringName = &"basic"
const BASIC_COUNT: int = 10
const BASIC_INTERVAL_FRAMES: int = 60
const BASIC_SPAWN_Y: float = -600.0
const BASIC_SPAWN_X_RANGE: float = 200.0

const SMALL_KEY: StringName = &"small"
const SMALL_COUNT_PER_SIDE: int = 4
const SMALL_INTERVAL_FRAMES: int = 9
## 第一只左右 small 的触发帧：左侧 0 秒，右侧 5 秒
const SMALL_LEFT_START_FRAME: int = 0
const SMALL_RIGHT_START_FRAME: int = 300
## 刷在区域外多远的位置
const SMALL_SIDE_OFFSET: float = 60.0
## 纵向位置：从区域上边界往下这么多，属于「靠上」
const SMALL_TOP_OFFSET: float = 40.0
## 斜飞角度，约 10 度
const SMALL_TILT_DEGREE: float = 10.0

var _elapsed_frames: int = 0
var _basic_spawned: int = 0
var _left_spawned: int = 0
var _right_spawned: int = 0
var _next_basic_frame: int = 0
var _next_left_frame: int = 0
var _next_right_frame: int = 0
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_4"
	
	
## 三条刷怪时间线（basic / 左 small / 右 small）的游标全部复位
func _on_enter() -> void:
	_elapsed_frames = 0
	_basic_spawned = 0
	_left_spawned = 0
	_right_spawned = 0
	_next_basic_frame = 0
	_next_left_frame = SMALL_LEFT_START_FRAME
	_next_right_frame = SMALL_RIGHT_START_FRAME
	_is_cleared = false
	
	
## 三条时间线各自按「下一只的帧号」推进，互不阻塞
## 清场条件要求三条全部刷完，只判 basic 会在一半小怪还没出场时就结束本波
func _physics_update(_delta: float) -> void:
	if _basic_spawned < BASIC_COUNT and _elapsed_frames >= _next_basic_frame:
		_spawn_basic()
		_basic_spawned += 1
		_next_basic_frame += BASIC_INTERVAL_FRAMES
		
	if _left_spawned < SMALL_COUNT_PER_SIDE and _elapsed_frames >= _next_left_frame:
		_spawn_small(true)
		_left_spawned += 1
		_next_left_frame += SMALL_INTERVAL_FRAMES
		
	if _right_spawned < SMALL_COUNT_PER_SIDE and _elapsed_frames >= _next_right_frame:
		_spawn_small(false)
		_right_spawned += 1
		_next_right_frame += SMALL_INTERVAL_FRAMES
		
	_elapsed_frames += 1
	
	if _basic_spawned < BASIC_COUNT:
		return
	if _left_spawned < SMALL_COUNT_PER_SIDE or _right_spawned < SMALL_COUNT_PER_SIDE:
		return
		
	if not _is_cleared and manager.get_alive_count() == 0:
		_is_cleared = true
		manager.notify_wave_cleared()
		
		
## 随机横向位置刷一只 basic
func _spawn_basic() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(BASIC_KEY))
	if enemy != null:
		enemy.position = Vector2(
			randf_range(-BASIC_SPAWN_X_RANGE, BASIC_SPAWN_X_RANGE),
			BASIC_SPAWN_Y
		)
		
		
## p_is_left 为 true 时从左侧刷、向右下飞；false 时从右侧刷、向左下飞
func _spawn_small(p_is_left: bool) -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(SMALL_KEY))
	if enemy == null:
		return
		
	var bounds := manager.play_bounds
	var spawn_x := bounds.position.x - SMALL_SIDE_OFFSET if p_is_left else bounds.end.x + SMALL_SIDE_OFFSET
	var spawn_y := bounds.position.y + SMALL_TOP_OFFSET
	
	enemy.position = Vector2(spawn_x, spawn_y)
	
	# 向右下 / 向左下各偏 30 度
	var tilt := deg_to_rad(SMALL_TILT_DEGREE)
	var direction := Vector2(cos(tilt), sin(tilt))
	if not p_is_left:
		direction.x = -direction.x
	enemy.extra_data[&"move_direction"] = direction
