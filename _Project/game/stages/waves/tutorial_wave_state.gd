extends WaveState
## 教程演示波：只刷两只不会还手的靶子，全部打掉就算教程结束
##
## **不参与正常波次轮换**：文件名不以 `wave_` 开头，`_load_wave_configs()` 的
## 过滤会跳过它；只由 `VoyageScene` 按固定路径直接加载
##
## 生成点取游玩区中心而不是「玩家当前位置」：教程只在新档开局跑，
## 那时船就在地图中心；按中心放，玩家开着船跑远了也不会突然在脸上刷怪

## 用哪个敌人配置（`tutorial_enemy_config.tres` 里的 key）
const ENEMY_KEY: StringName = &"tutorial"
## 刷几只。**两只就够**：一只演示弹道，两只演示「按住开火会被反打」不存在
const ENEMY_COUNT: int = 2
## 两只之间的间隔帧数
const SPAWN_INTERVAL_FRAMES: int = 90
## 生成点相对游玩区中心的纵向偏移。取 -180 是为了开局就在视野里
const SPAWN_OFFSET_Y: float = -130.0
## 两只的横向错开距离
const SPAWN_OFFSET_X: float = 120.0

var _spawned: int = 0
var _cooldown_frames: int = 0
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"tutorial_wave"


## 状态实例复用：进度的三个字段必须归零，否则第二次进教程会一只都不刷
func _on_enter() -> void:
	_spawned = 0
	_cooldown_frames = 0
	_is_cleared = false


func _physics_update(_delta: float) -> void:
	# 刷满后等场上清空，只宣布一次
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
		var center := manager.get_combat_bounds().get_center()
		# 一左一右交替：第一只在右，第二只在左，玩家左右都得转一下
		var side := 1.0 if _spawned % 2 == 0 else -1.0
		enemy.position = center + Vector2(SPAWN_OFFSET_X * side, SPAWN_OFFSET_Y)

	_spawned += 1
	_cooldown_frames = SPAWN_INTERVAL_FRAMES
