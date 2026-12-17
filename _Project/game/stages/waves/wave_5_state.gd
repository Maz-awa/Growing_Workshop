extends WaveState
## 第 5 波：大杂烩 —— 普通 + 两侧小怪 + 两只 big + 分裂体 + 治疗者 + 盾卫

const BASIC_KEY: StringName = &"basic"
const BASIC_COUNT: int = 10
const BASIC_INTERVAL_FRAMES: int = 90
const SPAWN_TOP_INSET: float = 40.0
const BASIC_SPAWN_X_RANGE: float = 200.0

const SMALL_KEY: StringName = &"small"
const SMALL_START_FRAME: int = 240
const SMALL_END_FRAME: int = 660
const SMALL_INTERVAL_FRAMES: int = 60
const SMALL_SIDE_OFFSET: float = 60.0
const SMALL_TOP_OFFSET: float = 40.0
const SMALL_TILT_DEGREE: float = 5.0

const BIG_KEY: StringName = &"big"
const BIG_SPAWN_TOP_INSET: float = 20.0
const BIG_LEFT_FRAME: int = 0
const BIG_RIGHT_FRAME: int = 540
const BIG_SIDE_OFFSET: float = 80.0

const SPLITTER_KEY: StringName = &"splitter"
const SPLITTER_COUNT: int = 3
const SPLITTER_FIRST_FRAME: int = 120
const SPLITTER_INTERVAL_FRAMES: int = 300
const SPLITTER_SPAWN_X_RANGE: float = 120.0

const HEALER_KEY: StringName = &"healer"
const HEALER_COUNT: int = 1
const HEALER_FIRST_FRAME: int = 360

const SHIELD_KEY: StringName = &"shield"
const SHIELD_COUNT: int = 3
const SHIELD_FIRST_FRAME: int = 240
const SHIELD_INTERVAL_FRAMES: int = 300
const SHIELD_SPAWN_X_RANGE: float = 110.0

var _elapsed_frames: int = 0
var _basic_spawned: int = 0
var _small_spawned: int = 0
var _big_left_spawned: bool = false
var _big_right_spawned: bool = false
var _splitter_spawned: int = 0
var _healer_spawned: int = 0
var _shield_spawned: int = 0
var _next_basic_frame: int = 0
var _next_small_frame: int = SMALL_START_FRAME
var _next_splitter_frame: int = SPLITTER_FIRST_FRAME
var _next_shield_frame: int = SHIELD_FIRST_FRAME
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_5"


func _on_enter() -> void:
	_elapsed_frames = 0
	_basic_spawned = 0
	_small_spawned = 0
	_big_left_spawned = false
	_big_right_spawned = false
	_splitter_spawned = 0
	_healer_spawned = 0
	_shield_spawned = 0
	_next_basic_frame = 0
	_next_small_frame = SMALL_START_FRAME
	_next_splitter_frame = SPLITTER_FIRST_FRAME
	_next_shield_frame = SHIELD_FIRST_FRAME
	_is_cleared = false


func _physics_update(_delta: float) -> void:
	if _basic_spawned < BASIC_COUNT and _elapsed_frames >= _next_basic_frame:
		_spawn_basic()
		_basic_spawned += 1
		_next_basic_frame += BASIC_INTERVAL_FRAMES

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

	if _splitter_spawned < SPLITTER_COUNT and _elapsed_frames >= _next_splitter_frame:
		_spawn_splitter()
		_splitter_spawned += 1
		_next_splitter_frame += SPLITTER_INTERVAL_FRAMES

	if _healer_spawned < HEALER_COUNT and _elapsed_frames >= HEALER_FIRST_FRAME:
		_spawn_healer()
		_healer_spawned += 1

	if _shield_spawned < SHIELD_COUNT and _elapsed_frames >= _next_shield_frame:
		_spawn_shield()
		_shield_spawned += 1
		_next_shield_frame += SHIELD_INTERVAL_FRAMES

	_elapsed_frames += 1

	if _basic_spawned < BASIC_COUNT:
		return
	if not _big_left_spawned or not _big_right_spawned:
		return
	if _elapsed_frames < SMALL_END_FRAME:
		return
	if _splitter_spawned < SPLITTER_COUNT or _healer_spawned < HEALER_COUNT:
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


func _spawn_big(p_is_left: bool) -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(BIG_KEY))
	if enemy == null:
		return

	var bounds := manager.get_combat_bounds()
	var spawn_x := bounds.position.x + BIG_SIDE_OFFSET if p_is_left else bounds.end.x - BIG_SIDE_OFFSET
	enemy.position = Vector2(spawn_x, bounds.position.y + BIG_SPAWN_TOP_INSET)


func _spawn_splitter() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(SPLITTER_KEY))
	if enemy != null:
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
		bounds.get_center().x + randf_range(-120.0, 120.0),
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
