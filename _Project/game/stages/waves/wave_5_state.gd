extends WaveState

const BASIC_KEY: StringName = &"basic"
const BASIC_COUNT: int = 10
const BASIC_INTERVAL_FRAMES: int = 90
const BASIC_SPAWN_Y: float = -600.0
const BASIC_SPAWN_X_RANGE: float = 200.0

const SMALL_KEY: StringName = &"small"
## small 只在第 5 秒到第 10 秒之间刷
const SMALL_START_FRAME: int = 300
const SMALL_END_FRAME: int = 600
const SMALL_INTERVAL_FRAMES: int = 48
const SMALL_SIDE_OFFSET: float = 60.0
const SMALL_TOP_OFFSET: float = 40.0
const SMALL_TILT_DEGREE: float = 5.0

const BIG_KEY: StringName = &"big"
const BIG_SPAWN_Y: float = -600.0
## 左、右两只 big 的触发帧
const BIG_LEFT_FRAME: int = 0
const BIG_RIGHT_FRAME: int = 600
## 距离游玩区左右边界内侧多少
const BIG_SIDE_OFFSET: float = 80.0

var _elapsed_frames: int = 0
var _basic_spawned: int = 0
var _small_spawned: int = 0
var _big_left_spawned: bool = false
var _big_right_spawned: bool = false
var _next_basic_frame: int = 0
var _next_small_frame: int = 0
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_5"
	
	
## 状态实例复用：basic 游标、small 游标、左右 big 的出场标记全部复位
func _on_enter() -> void:
	_elapsed_frames = 0
	_basic_spawned = 0
	_small_spawned = 0
	_big_left_spawned = false
	_big_right_spawned = false
	_next_basic_frame = 0
	_next_small_frame = SMALL_START_FRAME
	_is_cleared = false
	
	
## 四条时间线各自推进；清场要等 basic 刷完、两只 big 都出场、small 时间窗也关闭
## small 只活在一个时间窗口内，早关窗口会把后面那批小怪整批漏掉
func _physics_update(_delta: float) -> void:
	if _basic_spawned < BASIC_COUNT and _elapsed_frames >= _next_basic_frame:
		_spawn_basic()
		_basic_spawned += 1
		_next_basic_frame += BASIC_INTERVAL_FRAMES
		
	# small 只在时间窗口内刷，偶数只从左侧、奇数只从右侧
	if _elapsed_frames >= SMALL_START_FRAME and _elapsed_frames < SMALL_END_FRAME:
		if _elapsed_frames >= _next_small_frame:
			_spawn_small(_small_spawned % 2 == 0)
			_small_spawned += 1
			_next_small_frame += SMALL_INTERVAL_FRAMES
			
	if not _big_left_spawned and _elapsed_frames >= BIG_LEFT_FRAME:
		_spawn_big(true)
		_big_left_spawned = true
		
	if not _big_right_spawned and _elapsed_frames >= BIG_RIGHT_FRAME:
		_spawn_big(false)
		_big_right_spawned = true
		
	_elapsed_frames += 1
	
	# basic 刷完、两只 big 都出来、small 时间窗也结束了，才开始判清场
	if _basic_spawned < BASIC_COUNT:
		return
	if not _big_left_spawned or not _big_right_spawned:
		return
	if _elapsed_frames < SMALL_END_FRAME:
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
	
	
## p_is_left 为 true 时靠游玩区左侧，否则靠右侧
func _spawn_big(p_is_left: bool) -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(BIG_KEY))
	if enemy == null:
		return
		
	var bounds := manager.play_bounds
	var spawn_x := bounds.position.x + BIG_SIDE_OFFSET if p_is_left else bounds.end.x - BIG_SIDE_OFFSET
	enemy.position = Vector2(spawn_x, BIG_SPAWN_Y)
