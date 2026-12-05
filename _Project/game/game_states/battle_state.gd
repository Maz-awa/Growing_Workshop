extends GameState
## 战斗阶段：核心开火，清完一波后先停一会儿再进拼船

## 进入战斗到开始刷怪之间的间隔帧数，给「关卡开始」表现留时间
const WAVE_START_DELAY_FRAMES: int = 60
## 波次清空到开始过场之间的间隔帧数，给「关卡完成」表现留时间
const WAVE_CLEAR_DELAY_FRAMES: int = 90

## 距离开始刷怪还剩下的帧数
var _wave_start_frames: int = 0
## 距离开始过场还剩下的帧数
var _wave_clear_frames: int = 0


func _init() -> void:
	state_name = &"battle"


func _on_enter() -> void:
	# 从拼船切回来时清掉残留子弹，避免拼船阶段留下的旧子弹继续飞
	if is_instance_valid(sandbox.player_ship):
		sandbox.player_ship.clear_all_bullets()
		sandbox.player_ship.is_movement_enabled = true

	sandbox.apply_battle_camera()
	sandbox.set_all_cores_firing(true)

	if not sandbox.enemy_manager.wave_cleared.is_connected(_on_wave_cleared):
		sandbox.enemy_manager.wave_cleared.connect(_on_wave_cleared)

	_wave_start_frames = WAVE_START_DELAY_FRAMES
	_wave_clear_frames = 0
	print("[阶段] 进入战斗，%.1f 秒后开始刷怪" % (WAVE_START_DELAY_FRAMES / 60.0))
	AudioManager.play_sfx(&"xomajirimanbox", -6.0)


func _on_exit() -> void:
	sandbox.set_all_cores_firing(false)

	if sandbox.enemy_manager.wave_cleared.is_connected(_on_wave_cleared):
		sandbox.enemy_manager.wave_cleared.disconnect(_on_wave_cleared)
	sandbox.enemy_manager.clear_all()


func _physics_update(_delta: float) -> void:
	# 关卡开始前的准备期
	if _wave_start_frames > 0:
		_wave_start_frames -= 1
		if _wave_start_frames == 0:
			_start_current_wave()
		return

	# 关卡完成后的收尾期
	if _wave_clear_frames <= 0:
		return

	_wave_clear_frames -= 1
	if _wave_clear_frames > 0:
		return

	sandbox.change_phase_with_transition(&"build")


## 从 Sandbox 扫描到的波次列表里取本波并启动
## 下标由 Sandbox 维护，波次全部打完后回绕到第一个
## 列表为空时退回 EnemyManager 的默认刷怪流程，保证没有波次资源也能跑
func _start_current_wave() -> void:
	if sandbox.wave_configs.is_empty():
		push_warning("没有扫描到任何 wave_数字 波次配置，退回默认刷怪流程")
		sandbox.enemy_manager.start_wave()
		return

	var wave_count := sandbox.wave_configs.size()
	var index := sandbox.current_wave_index % wave_count
	print("[阶段] 开始第 %d 波（共 %d 个波次配置）" % [index + 1, wave_count])
	sandbox.enemy_manager.start_wave(sandbox.wave_configs[index])


func _on_wave_cleared() -> void:
	print("[阶段] 本波清空，%.1f 秒后进入拼船" % (WAVE_CLEAR_DELAY_FRAMES / 60.0))
	_wave_clear_frames = WAVE_CLEAR_DELAY_FRAMES
	AudioManager.play_sfx(&"xwashaimanbox", -6.0)

	# 指向下一波，用完就回到第一个循环
	var wave_count := sandbox.wave_configs.size()
	if wave_count > 0:
		sandbox.current_wave_index = (sandbox.current_wave_index + 1) % wave_count
