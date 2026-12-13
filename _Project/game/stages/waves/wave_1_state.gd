extends WaveState

const ENEMY_KEY: StringName = &"basic"
## 这一波刷几只
const ENEMY_COUNT: int = 3
## 两只之间的间隔帧数
const SPAWN_INTERVAL_FRAMES: int = 60
## 生成横线，战斗区域上边界是 -568，再往上一点就完全在屏幕外
const SPAWN_Y: float = -600.0
## 横向随机范围
const SPAWN_X_RANGE: float = 200.0

var _spawned: int = 0
var _cooldown_frames: int = 0
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_1"
	
	
## 状态实例复用：已刷数、冷却、清场标记全部归零
func _on_enter() -> void:
	_spawned = 0
	_cooldown_frames = 0
	_is_cleared = false
	
	
## 按 SPAWN_INTERVAL_FRAMES 一只一只刷，刷满后等场上清空再宣布本波结束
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
		
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(ENEMY_KEY))
	if enemy != null:
		enemy.position = Vector2(
			randf_range(-SPAWN_X_RANGE, SPAWN_X_RANGE),
			SPAWN_Y
		)
		
	_spawned += 1
	_cooldown_frames = SPAWN_INTERVAL_FRAMES
