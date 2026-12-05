extends WaveState
## 最基础的波次实现：按固定数量、固定间隔刷同一种敌人，刷完等场上清空再结算
## 所有数值都写在状态里，波次配置不参与


## 要刷的敌人在波次配置字典里的 key
const ENEMY_KEY: StringName = &"basic"
## 这一波刷几只
const ENEMY_COUNT: int = 5
## 两只之间的间隔帧数
const SPAWN_INTERVAL_FRAMES: int = 60

var _spawned: int = 0
var _cooldown_frames: int = 0
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"basic"


func _on_enter() -> void:
	_spawned = 0
	_cooldown_frames = 0
	_is_cleared = false


func _physics_update(_delta: float) -> void:
	if _spawned >= ENEMY_COUNT:
		# 全部生成完，等场上清空就宣布本波结束，只发一次
		if not _is_cleared and manager.get_alive_count() == 0:
			_is_cleared = true
			manager.notify_wave_cleared()
		return

	if _cooldown_frames > 0:
		_cooldown_frames -= 1
		return

	manager.spawn_one(manager.get_wave_enemy_config(ENEMY_KEY))
	_spawned += 1
	_cooldown_frames = SPAWN_INTERVAL_FRAMES
