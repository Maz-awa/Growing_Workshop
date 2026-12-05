extends WaveState
## 波次 5：三种敌人同时推进
## - basic：每 1.5 秒一只，共 10 只
## - small：每 0.8 秒一只，左右交替生成，共 20 只
## - big：第 6 秒从屏幕正上方落下一只


const BASIC_KEY: StringName = &"basic"
const BASIC_COUNT: int = 10
const BASIC_INTERVAL_FRAMES: int = 90
const BASIC_SPAWN_Y: float = -600.0
const BASIC_SPAWN_X_RANGE: float = 200.0

const SMALL_KEY: StringName = &"small"
const SMALL_COUNT: int = 20
const SMALL_INTERVAL_FRAMES: int = 48
const SMALL_SIDE_OFFSET: float = 60.0
const SMALL_TOP_OFFSET: float = 80.0
const SMALL_TILT_DEGREE: float = 30.0

const BIG_KEY: StringName = &"big"
const BIG_SPAWN_FRAME: int = 360
const BIG_SPAWN_Y: float = -600.0

var _elapsed_frames: int = 0
var _basic_spawned: int = 0
var _small_spawned: int = 0
var _big_spawned: bool = false
var _next_basic_frame: int = 0
var _next_small_frame: int = 0
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_5"


func _on_enter() -> void:
	_elapsed_frames = 0
	_basic_spawned = 0
	_small_spawned = 0
	_big_spawned = false
	_next_basic_frame = 0
	_next_small_frame = 0
	_is_cleared = false


func _physics_update(_delta: float) -> void:
	if _basic_spawned < BASIC_COUNT and _elapsed_frames >= _next_basic_frame:
		_spawn_basic()
		_basic_spawned += 1
		_next_basic_frame += BASIC_INTERVAL_FRAMES

	if _small_spawned < SMALL_COUNT and _elapsed_frames >= _next_small_frame:
		# 偶数只从左侧，奇数只从右侧
		_spawn_small(_small_spawned % 2 == 0)
		_small_spawned += 1
		_next_small_frame += SMALL_INTERVAL_FRAMES

	if not _big_spawned and _elapsed_frames >= BIG_SPAWN_FRAME:
		_spawn_big()
		_big_spawned = true

	_elapsed_frames += 1

	if _basic_spawned < BASIC_COUNT or _small_spawned < SMALL_COUNT or not _big_spawned:
		return

	if not _is_cleared and manager.get_alive_count() == 0:
		_is_cleared = true
		manager.notify_wave_cleared()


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


## 从屏幕正上方落下一只
func _spawn_big() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(BIG_KEY))
	if enemy != null:
		enemy.position = Vector2(0.0, BIG_SPAWN_Y)
