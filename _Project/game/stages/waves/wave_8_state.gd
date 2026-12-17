extends WaveState
## 第 8 波：BOSS 前的大混战 —— 全类型混合，数量最多

const BASIC_KEY: StringName = &"basic"
const BASIC_COUNT: int = 12
const BASIC_INTERVAL_FRAMES: int = 70
const SPAWN_TOP_INSET: float = 40.0
const BASIC_SPAWN_X_RANGE: float = 220.0

const SMALL_KEY: StringName = &"small"
const SMALL_COUNT_PER_SIDE: int = 4
const SMALL_INTERVAL_FRAMES: int = 10
const SMALL_LEFT_START_FRAME: int = 0
const SMALL_RIGHT_START_FRAME: int = 240
const SMALL_SIDE_OFFSET: float = 60.0
const SMALL_TOP_OFFSET: float = 40.0
const SMALL_TILT_DEGREE: float = 6.0

const BIG_KEY: StringName = &"big"
const BIG_SPAWN_TOP_INSET: float = 20.0
const BIG_SIDE_OFFSET: float = 100.0
const BIG_LEFT_FRAME: int = 0
const BIG_RIGHT_FRAME: int = 360
const BIG_CENTER_FRAME: int = 720

const KITER_KEY: StringName = &"kiter"
const KITER_COUNT: int = 3
const KITER_FIRST_FRAME: int = 120
const KITER_INTERVAL_FRAMES: int = 150
const KITER_SPAWN_X_RANGE: float = 140.0

const SPLITTER_KEY: StringName = &"splitter"
const SPLITTER_COUNT: int = 3
const SPLITTER_FIRST_FRAME: int = 180
const SPLITTER_INTERVAL_FRAMES: int = 240
const SPLITTER_SPAWN_X_RANGE: float = 140.0

const HEALER_KEY: StringName = &"healer"
const HEALER_COUNT: int = 2
const HEALER_FIRST_FRAME: int = 300
const HEALER_INTERVAL_FRAMES: int = 240
const HEALER_SPAWN_X_RANGE: float = 120.0

const SHIELD_KEY: StringName = &"shield"
const SHIELD_COUNT: int = 3
const SHIELD_FIRST_FRAME: int = 180
const SHIELD_INTERVAL_FRAMES: int = 200
const SHIELD_SPAWN_X_RANGE: float = 110.0

const RUSHER_KEY: StringName = &"rusher"
const RUSHER_COUNT: int = 4
const RUSHER_FIRST_FRAME: int = 360
const RUSHER_INTERVAL_FRAMES: int = 120
const RUSHER_SPAWN_X_RANGE: float = 160.0

var _elapsed_frames: int = 0
var _basic_spawned: int = 0
var _left_spawned: int = 0
var _right_spawned: int = 0
var _big_left_spawned: bool = false
var _big_right_spawned: bool = false
var _big_center_spawned: bool = false
var _kiter_spawned: int = 0
var _splitter_spawned: int = 0
var _healer_spawned: int = 0
var _shield_spawned: int = 0
var _rusher_spawned: int = 0
var _next_basic_frame: int = 0
var _next_left_frame: int = SMALL_LEFT_START_FRAME
var _next_right_frame: int = SMALL_RIGHT_START_FRAME
var _next_kiter_frame: int = KITER_FIRST_FRAME
var _next_splitter_frame: int = SPLITTER_FIRST_FRAME
var _next_healer_frame: int = HEALER_FIRST_FRAME
var _next_shield_frame: int = SHIELD_FIRST_FRAME
var _next_rusher_frame: int = RUSHER_FIRST_FRAME
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_8"


func _on_enter() -> void:
	_elapsed_frames = 0
	_basic_spawned = 0
	_left_spawned = 0
	_right_spawned = 0
	_big_left_spawned = false
	_big_right_spawned = false
	_big_center_spawned = false
	_kiter_spawned = 0
	_splitter_spawned = 0
	_healer_spawned = 0
	_shield_spawned = 0
	_rusher_spawned = 0
	_next_basic_frame = 0
	_next_left_frame = SMALL_LEFT_START_FRAME
	_next_right_frame = SMALL_RIGHT_START_FRAME
	_next_kiter_frame = KITER_FIRST_FRAME
	_next_splitter_frame = SPLITTER_FIRST_FRAME
	_next_healer_frame = HEALER_FIRST_FRAME
	_next_shield_frame = SHIELD_FIRST_FRAME
	_next_rusher_frame = RUSHER_FIRST_FRAME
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

	if not _big_left_spawned and _elapsed_frames >= BIG_LEFT_FRAME:
		_spawn_big(true)
		_big_left_spawned = true

	if not _big_right_spawned and _elapsed_frames >= BIG_RIGHT_FRAME:
		_spawn_big(false)
		_big_right_spawned = true

	if not _big_center_spawned and _elapsed_frames >= BIG_CENTER_FRAME:
		_spawn_big_center()
		_big_center_spawned = true

	if _kiter_spawned < KITER_COUNT and _elapsed_frames >= _next_kiter_frame:
		_spawn_kiter()
		_kiter_spawned += 1
		_next_kiter_frame += KITER_INTERVAL_FRAMES

	if _splitter_spawned < SPLITTER_COUNT and _elapsed_frames >= _next_splitter_frame:
		_spawn_splitter()
		_splitter_spawned += 1
		_next_splitter_frame += SPLITTER_INTERVAL_FRAMES

	if _healer_spawned < HEALER_COUNT and _elapsed_frames >= _next_healer_frame:
		_spawn_healer()
		_healer_spawned += 1
		_next_healer_frame += HEALER_INTERVAL_FRAMES

	if _shield_spawned < SHIELD_COUNT and _elapsed_frames >= _next_shield_frame:
		_spawn_shield()
		_shield_spawned += 1
		_next_shield_frame += SHIELD_INTERVAL_FRAMES

	if _rusher_spawned < RUSHER_COUNT and _elapsed_frames >= _next_rusher_frame:
		_spawn_rusher()
		_rusher_spawned += 1
		_next_rusher_frame += RUSHER_INTERVAL_FRAMES

	_elapsed_frames += 1

	if _basic_spawned < BASIC_COUNT:
		return
	if _left_spawned < SMALL_COUNT_PER_SIDE or _right_spawned < SMALL_COUNT_PER_SIDE:
		return
	if not _big_left_spawned or not _big_right_spawned or not _big_center_spawned:
		return
	if _kiter_spawned < KITER_COUNT or _splitter_spawned < SPLITTER_COUNT:
		return
	if _healer_spawned < HEALER_COUNT or _shield_spawned < SHIELD_COUNT or _rusher_spawned < RUSHER_COUNT:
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


func _spawn_big(p_is_left: bool) -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(BIG_KEY))
	if enemy == null:
		return
	var bounds := manager.get_combat_bounds()
	var spawn_x := bounds.position.x + BIG_SIDE_OFFSET if p_is_left else bounds.end.x - BIG_SIDE_OFFSET
	enemy.position = Vector2(spawn_x, bounds.position.y + BIG_SPAWN_TOP_INSET)


func _spawn_big_center() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(BIG_KEY))
	if enemy == null:
		return
	var bounds := manager.get_combat_bounds()
	enemy.position = Vector2(bounds.get_center().x, bounds.position.y + BIG_SPAWN_TOP_INSET)


func _spawn_kiter() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(KITER_KEY))
	if enemy == null:
		return
	var bounds := manager.get_combat_bounds()
	enemy.position = Vector2(
		bounds.get_center().x + randf_range(-KITER_SPAWN_X_RANGE, KITER_SPAWN_X_RANGE),
		bounds.position.y + SPAWN_TOP_INSET
	)


func _spawn_splitter() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(SPLITTER_KEY))
	if enemy == null:
		return
	var bounds := manager.get_combat_bounds()
	enemy.position = Vector2(
		bounds.get_center().x + randf_range(-SPLITTER_SPAWN_X_RANGE, SPLITTER_SPAWN_X_RANGE),
		bounds.position.y + SPAWN_TOP_INSET
	)


func _spawn_healer() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(HEALER_KEY))
	if enemy == null:
		return
	var bounds := manager.get_combat_bounds()
	enemy.position = Vector2(
		bounds.get_center().x + randf_range(-HEALER_SPAWN_X_RANGE, HEALER_SPAWN_X_RANGE),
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


func _spawn_rusher() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(RUSHER_KEY))
	if enemy == null:
		return
	var bounds := manager.get_combat_bounds()
	enemy.position = Vector2(
		bounds.get_center().x + randf_range(-RUSHER_SPAWN_X_RANGE, RUSHER_SPAWN_X_RANGE),
		bounds.position.y + SPAWN_TOP_INSET
	)
