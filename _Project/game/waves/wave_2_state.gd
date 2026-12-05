extends WaveState
## 波次 2：5 只 basic，配置和节奏跟波次 1 一样


const ENEMY_KEY: StringName = &"basic"
const ENEMY_COUNT: int = 5
const SPAWN_INTERVAL_FRAMES: int = 60
const SPAWN_Y: float = -600.0
const SPAWN_X_RANGE: float = 200.0

var _spawned: int = 0
var _cooldown_frames: int = 0
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_2"


func _on_enter() -> void:
	_spawned = 0
	_cooldown_frames = 0
	_is_cleared = false


func _physics_update(_delta: float) -> void:
	if _spawned >= ENEMY_COUNT:
		if not _is_cleared and manager.get_alive_count() == 0:
			_is_cleared = true
			manager.notify_wave_cleared()
		return

	if _cooldown_frames > 0:
		_cooldown_frames -= 1
		return

	var enemy := manager.spawn_one(manager.get_wave_enemy_config(ENEMY_KEY))
	if enemy != null:
		enemy.position = Vector2(
			randf_range(-SPAWN_X_RANGE, SPAWN_X_RANGE),
			SPAWN_Y
		)

	_spawned += 1
	_cooldown_frames = SPAWN_INTERVAL_FRAMES
