extends WaveState

const BIG_KEY: StringName = &"big"
## big 敌人离中心的横向距离，一左一右各一只
const BIG_SPAWN_X: float = 160.0
## big 的生成纵坐标
const BIG_SPAWN_Y: float = -600.0

## 定时刷的 basic 敌人
const BASIC_KEY: StringName = &"basic"
const BASIC_COUNT: int = 5
const BASIC_INTERVAL_FRAMES: int = 60
const BASIC_SPAWN_Y: float = -600.0
const BASIC_SPAWN_X_RANGE: float = 200.0

## big 出场后等多少帧才开始刷 basic，120 帧 = 2 秒
const BIG_LEAD_FRAMES: int = 120

var _big_spawned: bool = false
var _basic_spawned: int = 0
var _cooldown_frames: int = 0
var _delay_frames: int = 0
var _is_cleared: bool = false


func _init() -> void:
	state_name = &"wave_3"
	
	
## 状态实例复用：big/basic 进度、冷却、开场延迟全部复位
func _on_enter() -> void:
	_big_spawned = false
	_basic_spawned = 0
	_cooldown_frames = 0
	_delay_frames = BIG_LEAD_FRAMES
	_is_cleared = false
	
	
## 开场先摆两只 big，等 BIG_LEAD_FRAMES 再开始刷 basic
## 清场条件是「basic 刷完 + 场上清空」，big 只要出场就计入，不等它死
func _physics_update(_delta: float) -> void:
	# 开场立刻摆两只 big，一左一右
	if not _big_spawned:
		_spawn_big(-BIG_SPAWN_X)
		_spawn_big(BIG_SPAWN_X)
		_big_spawned = true
		return
		
	# big 出场后先等一段时间，再开始刷 basic
	if _delay_frames > 0:
		_delay_frames -= 1
		return
		
	# 按节奏刷 basic
	if _basic_spawned < BASIC_COUNT:
		if _cooldown_frames > 0:
			_cooldown_frames -= 1
		else:
			_spawn_basic()
			_basic_spawned += 1
			_cooldown_frames = BASIC_INTERVAL_FRAMES
			
	# 所有敌人都刷完，等场上清空
	if _basic_spawned >= BASIC_COUNT and not _is_cleared and manager.get_alive_count() == 0:
		_is_cleared = true
		manager.notify_wave_cleared()
		
		
## 在指定横向偏移放一只 big。横坐标由调用方给（一左一右），不随机：
## big 体型大，随机横坐标可能让两只叠在一起
func _spawn_big(p_x: float) -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(BIG_KEY))
	if enemy != null:
		enemy.position = Vector2(p_x, BIG_SPAWN_Y)
		
		
## 随机横向位置刷一只 basic
func _spawn_basic() -> void:
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(BASIC_KEY))
	if enemy != null:
		enemy.position = Vector2(
			randf_range(-BASIC_SPAWN_X_RANGE, BASIC_SPAWN_X_RANGE),
			BASIC_SPAWN_Y
		)
