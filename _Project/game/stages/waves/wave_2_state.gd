extends WaveState
## 第 2 波：普通敌人 + 快速左右横跳的 dash 敌人

const BASIC_KEY: StringName = &"basic"
const BASIC_COUNT: int = 4
const BASIC_INTERVAL_FRAMES: int = 60
const BASIC_SPAWN_TOP_INSET: float = 40.0
const BASIC_SPAWN_X_RANGE: float = 200.0

const DASH_KEY: StringName = &"dash"
const DASH_COUNT: int = 3
const DASH_INTERVAL_FRAMES: int = 90
## 第一只 dash 的出场帧，先让 basic 打头阵
const DASH_FIRST_FRAME: int = 120
const DASH_SPAWN_Y_OFFSET: float = -150.0
## dash 刷在游玩区左右边界内侧多少
const DASH_SIDE_OFFSET: float = 60.0

var _elapsed_frames: int = 0
var _basic_spawned: int = 0
var _dash_spawned: int = 0
var _next_basic_frame: int = 0
var _next_dash_frame: int = DASH_FIRST_FRAME
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_2"


func _on_enter() -> void:
	_elapsed_frames = 0
	_basic_spawned = 0
	_dash_spawned = 0
	_next_basic_frame = 0
	_next_dash_frame = DASH_FIRST_FRAME
	_is_cleared = false


func _physics_update(_delta: float) -> void:
	if _basic_spawned < BASIC_COUNT and _elapsed_frames >= _next_basic_frame:
		_spawn_basic()
		_basic_spawned += 1
		_next_basic_frame += BASIC_INTERVAL_FRAMES

	if _dash_spawned < DASH_COUNT and _elapsed_frames >= _next_dash_frame:
		_spawn_dash()
		_dash_spawned += 1
		_next_dash_frame += DASH_INTERVAL_FRAMES

	_elapsed_frames += 1

	if _basic_spawned < BASIC_COUNT or _dash_spawned < DASH_COUNT:
		return
	if not _is_cleared and manager.get_alive_count() == 0:
		_is_cleared = true
		manager.notify_wave_cleared()


func _spawn_basic() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(BASIC_KEY))
	if enemy != null:
		var bounds := manager.get_combat_bounds()
		enemy.position = Vector2(
			bounds.get_center().x + randf_range(-BASIC_SPAWN_X_RANGE, BASIC_SPAWN_X_RANGE),
			bounds.position.y + BASIC_SPAWN_TOP_INSET
		)


func _spawn_dash() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(DASH_KEY))
	if enemy == null:
		return
	var bounds := manager.get_combat_bounds()
	var side_left := _dash_spawned % 2 == 0
	var spawn_x := bounds.position.x + DASH_SIDE_OFFSET if side_left else bounds.end.x - DASH_SIDE_OFFSET
	enemy.position = Vector2(spawn_x, bounds.get_center().y + DASH_SPAWN_Y_OFFSET)
