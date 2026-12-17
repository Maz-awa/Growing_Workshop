extends WaveState
## 第 4 波：普通敌人 + 两侧斜飞的小怪 + 风筝型 kiter（太近就退）

const BASIC_KEY: StringName = &"basic"
const BASIC_COUNT: int = 10
const BASIC_INTERVAL_FRAMES: int = 60
const SPAWN_TOP_INSET: float = 40.0
const BASIC_SPAWN_X_RANGE: float = 200.0

const SMALL_KEY: StringName = &"small"
const SMALL_COUNT_PER_SIDE: int = 4
const SMALL_INTERVAL_FRAMES: int = 12
const SMALL_LEFT_START_FRAME: int = 0
const SMALL_RIGHT_START_FRAME: int = 240
const SMALL_SIDE_OFFSET: float = 60.0
const SMALL_TOP_OFFSET: float = 40.0
const SMALL_TILT_DEGREE: float = 10.0

const KITER_KEY: StringName = &"kiter"
const KITER_COUNT: int = 3
const KITER_INTERVAL_FRAMES: int = 150
const KITER_FIRST_FRAME: int = 180
const KITER_SPAWN_X_RANGE: float = 140.0

const SHIELD_KEY: StringName = &"shield"
const SHIELD_COUNT: int = 2
const SHIELD_FIRST_FRAME: int = 420
const SHIELD_SPAWN_X_RANGE: float = 100.0

var _elapsed_frames: int = 0
var _basic_spawned: int = 0
var _left_spawned: int = 0
var _right_spawned: int = 0
var _kiter_spawned: int = 0
var _shield_spawned: int = 0
var _next_basic_frame: int = 0
var _next_left_frame: int = SMALL_LEFT_START_FRAME
var _next_right_frame: int = SMALL_RIGHT_START_FRAME
var _next_kiter_frame: int = KITER_FIRST_FRAME
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_4"


func _on_enter() -> void:
	_elapsed_frames = 0
	_basic_spawned = 0
	_left_spawned = 0
	_right_spawned = 0
	_kiter_spawned = 0
	_shield_spawned = 0
	_next_basic_frame = 0
	_next_left_frame = SMALL_LEFT_START_FRAME
	_next_right_frame = SMALL_RIGHT_START_FRAME
	_next_kiter_frame = KITER_FIRST_FRAME
	_is_cleared = false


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

	if _kiter_spawned < KITER_COUNT and _elapsed_frames >= _next_kiter_frame:
		_spawn_kiter()
		_kiter_spawned += 1
		_next_kiter_frame += KITER_INTERVAL_FRAMES

	if _shield_spawned < SHIELD_COUNT and _elapsed_frames >= SHIELD_FIRST_FRAME:
		_spawn_shield()
		_shield_spawned += 1

	_elapsed_frames += 1

	if _basic_spawned < BASIC_COUNT:
		return
	if _left_spawned < SMALL_COUNT_PER_SIDE or _right_spawned < SMALL_COUNT_PER_SIDE:
		return
	if _kiter_spawned < KITER_COUNT:
		return
	if _shield_spawned < SHIELD_COUNT:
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
			bounds.position.y + SPAWN_TOP_INSET
		)


func _spawn_small(p_is_left: bool) -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(SMALL_KEY))
	if enemy == null:
		return

	var bounds := manager.get_combat_bounds()
	var spawn_x := bounds.position.x - SMALL_SIDE_OFFSET if p_is_left else bounds.end.x + SMALL_SIDE_OFFSET
	var spawn_y := bounds.position.y + SMALL_TOP_OFFSET

	enemy.position = Vector2(spawn_x, spawn_y)

	var tilt := deg_to_rad(SMALL_TILT_DEGREE)
	var direction := Vector2(cos(tilt), sin(tilt))
	if not p_is_left:
		direction.x = -direction.x
	enemy.extra_data[&"move_direction"] = direction


func _spawn_kiter() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(KITER_KEY))
	if enemy == null:
		return
	var bounds := manager.get_combat_bounds()
	enemy.position = Vector2(
		bounds.get_center().x + randf_range(-KITER_SPAWN_X_RANGE, KITER_SPAWN_X_RANGE),
		bounds.position.y + SPAWN_TOP_INSET
	)


func _spawn_shield() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(SHIELD_KEY))
	if enemy == null:
		return
	var bounds := manager.get_combat_bounds()
	enemy.position = Vector2(
		bounds.get_center().x + randf_range(-SHIELD_SPAWN_X_RANGE, SHIELD_SPAWN_X_RANGE),
		bounds.position.y + SPAWN_TOP_INSET
	)
