extends WaveState
## 第 3 波：两只 big 开场 + 普通敌人 + 快速贴近的 rusher 敌人

const BIG_KEY: StringName = &"big"
const BIG_SPAWN_X: float = 160.0
const SPAWN_TOP_INSET: float = 40.0
const BIG_SPAWN_TOP_INSET: float = 20.0

const BASIC_KEY: StringName = &"basic"
const BASIC_COUNT: int = 5
const BASIC_INTERVAL_FRAMES: int = 60
const BASIC_SPAWN_X_RANGE: float = 200.0

const RUSHER_KEY: StringName = &"rusher"
const RUSHER_COUNT: int = 3
const RUSHER_INTERVAL_FRAMES: int = 90
## big 出场后等多少帧才开始刷 basic，120 帧 = 2 秒
const BIG_LEAD_FRAMES: int = 120
## rusher 比 basic 晚一点出场
const RUSHER_LEAD_FRAMES: int = 240
const RUSHER_SPAWN_X_RANGE: float = 160.0

var _big_spawned: bool = false
var _basic_spawned: int = 0
var _rusher_spawned: int = 0
var _delay_frames: int = 0
var _elapsed_frames: int = 0
var _next_basic_frame: int = 0
var _next_rusher_frame: int = RUSHER_LEAD_FRAMES
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_3"


func _on_enter() -> void:
	_big_spawned = false
	_basic_spawned = 0
	_rusher_spawned = 0
	_delay_frames = BIG_LEAD_FRAMES
	_elapsed_frames = 0
	_next_basic_frame = 0
	_next_rusher_frame = RUSHER_LEAD_FRAMES
	_is_cleared = false


func _physics_update(_delta: float) -> void:
	if not _big_spawned:
		_spawn_big(-BIG_SPAWN_X)
		_spawn_big(BIG_SPAWN_X)
		_big_spawned = true
		return

	if _delay_frames > 0:
		_delay_frames -= 1
		return

	if _basic_spawned < BASIC_COUNT and _elapsed_frames >= _next_basic_frame:
		_spawn_basic()
		_basic_spawned += 1
		_next_basic_frame += BASIC_INTERVAL_FRAMES

	if _rusher_spawned < RUSHER_COUNT and _elapsed_frames >= _next_rusher_frame:
		_spawn_rusher()
		_rusher_spawned += 1
		_next_rusher_frame += RUSHER_INTERVAL_FRAMES

	_elapsed_frames += 1

	if _basic_spawned < BASIC_COUNT or _rusher_spawned < RUSHER_COUNT:
		return
	if not _is_cleared and manager.get_alive_count() == 0:
		_is_cleared = true
		manager.notify_wave_cleared()


func _spawn_big(p_x: float) -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(BIG_KEY))
	if enemy != null:
		var bounds := manager.get_combat_bounds()
		enemy.position = Vector2(bounds.get_center().x + p_x, bounds.position.y + BIG_SPAWN_TOP_INSET)


func _spawn_basic() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(BASIC_KEY))
	if enemy != null:
		var bounds := manager.get_combat_bounds()
		enemy.position = Vector2(
			bounds.get_center().x + randf_range(-BASIC_SPAWN_X_RANGE, BASIC_SPAWN_X_RANGE),
			bounds.position.y + SPAWN_TOP_INSET
		)


func _spawn_rusher() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(RUSHER_KEY))
	if enemy != null:
		var bounds := manager.get_combat_bounds()
		enemy.position = Vector2(
			bounds.get_center().x + randf_range(-RUSHER_SPAWN_X_RANGE, RUSHER_SPAWN_X_RANGE),
			bounds.position.y + SPAWN_TOP_INSET
		)
