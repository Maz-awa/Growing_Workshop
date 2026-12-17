extends WaveState

const ENEMY_KEY: StringName = &"basic"
## 这一波刷几只
const ENEMY_COUNT: int = 3
## 两只之间的间隔帧数
const SPAWN_INTERVAL_FRAMES: int = 60
## 生成点距战斗区上边界的内缩量（战斗区以玩家为中心，随玩家移动）
const SPAWN_TOP_INSET: float = 40.0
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
		var bounds := manager.get_combat_bounds()
		enemy.position = Vector2(
			bounds.get_center().x + randf_range(-SPAWN_X_RANGE, SPAWN_X_RANGE),
			bounds.position.y + SPAWN_TOP_INSET
		)
		
	_spawned += 1
	_cooldown_frames = SPAWN_INTERVAL_FRAMES
