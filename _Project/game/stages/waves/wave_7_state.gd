extends WaveState
## 第 7 波：高速突进 + 分裂体 —— 普通 + 闪避 + 冲撞 + 分裂 + 治疗者 + 盾卫

const BASIC_KEY: StringName = &"basic"
const BASIC_COUNT: int = 12
const BASIC_INTERVAL_FRAMES: int = 75
const SPAWN_TOP_INSET: float = 40.0
const BASIC_SPAWN_X_RANGE: float = 200.0

const DASH_KEY: StringName = &"dash"
const DASH_COUNT: int = 4
const DASH_INTERVAL_FRAMES: int = 90
const DASH_FIRST_FRAME: int = 120
const DASH_SPAWN_Y_OFFSET: float = -150.0
const DASH_SIDE_OFFSET: float = 60.0

const RUSHER_KEY: StringName = &"rusher"
const RUSHER_COUNT: int = 5
const RUSHER_INTERVAL_FRAMES: int = 90
const RUSHER_FIRST_FRAME: int = 240
const RUSHER_SPAWN_X_RANGE: float = 160.0

const SPLITTER_KEY: StringName = &"splitter"
const SPLITTER_COUNT: int = 3
const SPLITTER_FIRST_FRAME: int = 120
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
const SHIELD_INTERVAL_FRAMES: int = 240
const SHIELD_SPAWN_X_RANGE: float = 110.0

var _elapsed_frames: int = 0
var _basic_spawned: int = 0
var _dash_spawned: int = 0
var _rusher_spawned: int = 0
var _splitter_spawned: int = 0
var _healer_spawned: int = 0
var _shield_spawned: int = 0
var _next_basic_frame: int = 0
var _next_dash_frame: int = DASH_FIRST_FRAME
var _next_rusher_frame: int = RUSHER_FIRST_FRAME
var _next_splitter_frame: int = SPLITTER_FIRST_FRAME
var _next_healer_frame: int = HEALER_FIRST_FRAME
var _next_shield_frame: int = SHIELD_FIRST_FRAME
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_7"


func _on_enter() -> void:
	_elapsed_frames = 0
	_basic_spawned = 0
	_dash_spawned = 0
	_rusher_spawned = 0
	_splitter_spawned = 0
	_healer_spawned = 0
	_shield_spawned = 0
	_next_basic_frame = 0
	_next_dash_frame = DASH_FIRST_FRAME
	_next_rusher_frame = RUSHER_FIRST_FRAME
	_next_splitter_frame = SPLITTER_FIRST_FRAME
	_next_healer_frame = HEALER_FIRST_FRAME
	_next_shield_frame = SHIELD_FIRST_FRAME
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

	if _rusher_spawned < RUSHER_COUNT and _elapsed_frames >= _next_rusher_frame:
		_spawn_rusher()
		_rusher_spawned += 1
		_next_rusher_frame += RUSHER_INTERVAL_FRAMES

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

	_elapsed_frames += 1

	if _basic_spawned < BASIC_COUNT:
		return
	if _dash_spawned < DASH_COUNT or _rusher_spawned < RUSHER_COUNT:
		return
	if _splitter_spawned < SPLITTER_COUNT or _healer_spawned < HEALER_COUNT or _shield_spawned < SHIELD_COUNT:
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


func _spawn_dash() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(DASH_KEY))
	if enemy == null:
		return
	var bounds := manager.get_combat_bounds()
	var side_left := _dash_spawned % 2 == 0
	var spawn_x := bounds.position.x + DASH_SIDE_OFFSET if side_left else bounds.end.x - DASH_SIDE_OFFSET
	enemy.position = Vector2(spawn_x, bounds.get_center().y + DASH_SPAWN_Y_OFFSET)


func _spawn_rusher() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(RUSHER_KEY))
	if enemy == null:
		return
	var bounds := manager.get_combat_bounds()
	enemy.position = Vector2(
		bounds.get_center().x + randf_range(-RUSHER_SPAWN_X_RANGE, RUSHER_SPAWN_X_RANGE),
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
