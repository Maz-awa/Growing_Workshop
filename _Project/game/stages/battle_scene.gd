extends StageScene
## 战斗阶段：刷怪、计时、血量显示
## 不碰拼船与试发射；波次清空后发 phase_finished → build

## 进入战斗到开始刷怪之间的间隔帧数，给「关卡开始」表现留时间
const WAVE_START_DELAY_FRAMES: int = 60
## 波次清空到开始过场之间的间隔帧数，给「关卡完成」表现留时间
const WAVE_CLEAR_DELAY_FRAMES: int = 90

## 玩家数据条的宽度，占游玩区宽度的比例
const HP_BAR_WIDTH_RATIO: float = 0.35
## 玩家数据条距屏幕左边与下边的像素
const HP_BAR_MARGIN: float = 12.0
## 单根条的厚度
const BAR_HEIGHT: float = 10.0
## 护盾条与本体条之间的间距
const BAR_GAP: float = 4.0

## 距离开始刷怪还剩下的帧数
var _wave_start_frames: int = 0
## 距离开始过场还剩下的帧数
var _wave_clear_frames: int = 0
var _started: bool = false

@onready var player_ship: PlayerShip = %PlayerShip
@onready var enemy_manager: EnemyManager = %EnemyManager
@onready var health_bar: Control = %HealthBar
@onready var shield_bar: ColorRect = %ShieldBar
@onready var body_bar: ColorRect = %BodyBar
@onready var info_panel: VBoxContainer = %InfoPanel
@onready var camera: Camera2D = %Camera2D
@onready var bounds: Bounds = %Bounds


func _ready() -> void:
	_layout_ui()
	
	player_ship.stats.hp_changed.connect(_on_player_stat_changed)
	player_ship.stats.shield_changed.connect(_on_player_stat_changed)
	
	player_ship.move_bounds = get_play_bounds()
	enemy_manager.play_bounds = get_play_bounds()
	
	enemy_manager.wave_cleared.connect(_on_wave_cleared)
	
	
## 进场初始化放在第一帧做：_ready 时 PlayerShip 自己的 _ready 可能还没跑完
func _start() -> void:
	# 战斗场景是全新实例，PlayerShip 的 initial_layout 只生成了核心
	# 玩家在组装阶段摆的木筏必须从 RunData 补回来，否则进战斗只剩一个核心
	_restore_layout()
	
	# 拼船阶段只做了标记，这里才真正建一次连接图
	# 布局没变时 build_links() 内部会直接返回，重复进战斗不产生开销
	# 注意顺序：必须先摆完木筏再建图，不然新摆的木筏接不上
	player_ship.raft_manager.build_links()
	
	# 从拼船切过来时清掉残留子弹，避免拼船阶段留下的旧子弹继续飞
	player_ship.clear_all_bullets()
	player_ship.is_movement_enabled = true
	
	apply_battle_camera()
	_build_bounds()
	set_all_cores_firing(true)
	
	_wave_start_frames = WAVE_START_DELAY_FRAMES
	_wave_clear_frames = 0
	print("[阶段] 进入战斗，%.1f 秒后开始刷怪" % (WAVE_START_DELAY_FRAMES / 60.0))
	AudioManager.play_sfx(&"xomajirimanbox", -6.0)
	
	
## 按 run_data.layout 把玩家木筏摆回来，核心由 initial_layout 生成
func _restore_layout() -> void:
	if run_data == null:
		return
		
	var manager := player_ship.raft_manager
	for placement in run_data.layout:
		if placement == null or placement.config == null:
			continue
		manager.spawn_raft(placement)
	
	
func get_camera() -> Camera2D:
	return camera if is_instance_valid(camera) else null
	
	
func _physics_process(_delta: float) -> void:
	if not _started:
		_started = true
		_start()
		return
		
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
		
	# 这里已经是本场景的最后一帧，finish_phase 之后场景就被卸载了
	_grant_reward_and_save()
	finish_phase(&"build")
	
	
## 四面碰撞墙：内表面贴游玩区，外表面再往外长
## 这是弹射唯一的反射面。没有它，ricochet_left > 0 的子弹会一路飞出屏幕直接销毁，
## 弹射次数成了死数据
## 出界矩形必须比墙更大，否则子弹在撞墙那一帧就被判出界销毁了
func _build_bounds() -> void:
	var play_rect := get_play_area_world_rect()
	bounds.build(play_rect)
	
	# 出界矩形刚好包住墙外表面即可。用对角线长度会大到让敌人在屏幕外活很久
	var despawn := get_bullet_despawn_bounds(Bounds.THICKNESS * 2.0)
	player_ship.bullet_manager.despawn_bounds = despawn
	enemy_manager.despawn_bounds = despawn
	
	
## 统一开关所有核心的发射
func set_all_cores_firing(p_is_firing: bool) -> void:
	for core in player_ship.raft_manager.get_cores():
		core.is_firing = p_is_firing
		
		
## 从扫描到的波次列表里取本波并启动
## 取完立刻把下标推到下一个，波次全部用完就回绕到第一个
## 列表为空时退回 EnemyManager 的默认刷怪流程，保证没有波次资源也能跑
func _start_current_wave() -> void:
	if wave_configs.is_empty():
		push_warning("没有扫描到任何 wave_数字 波次配置，退回默认刷怪流程")
		enemy_manager.start_wave()
		return
		
	var wave_count := wave_configs.size()
	var index := run_data.wave_index % wave_count
	run_data.wave_index = (index + 1) % wave_count
	
	print("[阶段] 开始第 %d 波（共 %d 个波次配置）" % [index + 1, wave_count])
	enemy_manager.start_wave(wave_configs[index])
	
	
## 本波清空：只记倒计时，等倒计时走完、真正要切场景时才发奖励
func _on_wave_cleared() -> void:
	print("[阶段] 本波清空，%.1f 秒后进入拼船" % (WAVE_CLEAR_DELAY_FRAMES / 60.0))
	_wave_clear_frames = WAVE_CLEAR_DELAY_FRAMES
	AudioManager.play_sfx(&"xwashaimanbox", -6.0)
	
	
## 发奖励 → 写进 RunData.bag → 落盘
## 只在 _physics_process 里倒计时归零、紧接 finish_phase 的那一行调用，
## 代码里仅此一处调用点，所以不需要「是否已发过」的标记
## 这个位置也保证了「场景关闭前」：玩家中途退出战斗不会拿到奖励
func _grant_reward_and_save() -> void:
	if run_data == null:
		return
		
	var granted := run_data.grant_wave_reward(raft_configs)
	if granted <= 0:
		push_warning("没有可发的奖励：木筏随机池为空")
		return
		
	# 关卡数在这里 +1：本波确实打完了才走到这行，中途退出不加
	# 下一关的敌人血量与玩家血量都按这个数放大，见 RunData.LEVEL_GROWTH_STEP
	run_data.level += 1
	run_data.refresh_level_scale()
		
	_save_layout()
	SaveManager.write(run_data.to_dict())
	print("[奖励] 本波奖励 %d 块，背包共 %d 块，第 %d 关，难度倍率 %.2f，已存档" % [
		granted, run_data.bag.size(), run_data.level, RunData.level_scale
	])
		
		
## 把场上木筏写回 run_data.layout
## 战斗阶段没人改布局，但存档是整体覆写，不带 layout 会把船清空
func _save_layout() -> void:
	if run_data == null:
		return
		
	# 玩家死亡时 PlayerShip 自己 queue_free 了，但本场景的倒计时还在跑，
	# 走到这里 player_ship 已是 freed 对象，直接取 raft_manager 会报 Invalid access
	# 死后不改 layout 才是对的：留着上一次的布局，胜过写一份空船进存档
	if not is_instance_valid(player_ship):
		return
		
	var manager := player_ship.raft_manager
	run_data.layout.clear()
	for raft in manager.grid.values():
		if not is_instance_valid(raft) or raft.config == null:
			continue
		# 核心由 initial_layout 负责生成，不进存档
		if raft.config.auto_tick:
			continue
		var placement := RaftPlacement.new()
		placement.cell = raft.cell
		placement.raft_rot = raft.raft_rot
		placement.config = raft.config
		run_data.layout.append(placement)
	
	
func _on_player_stat_changed(_current: float, _maximum: float) -> void:
	_refresh_player_health()
	
	
## 按玩家当前护盾与血量刷新两根条
func _refresh_player_health() -> void:
	if not is_instance_valid(player_ship) or player_ship.stats == null:
		shield_bar.size.x = 0.0
		body_bar.size.x = 0.0
		return
		
	var stats := player_ship.stats
	
	var body_ratio := 0.0
	if stats.max_hp > 0.0:
		body_ratio = stats.hp / stats.max_hp
		
	var shield_ratio := 0.0
	if stats.max_shield > 0.0:
		shield_ratio = stats.shield / stats.max_shield
		
	var bar_width := health_bar.size.x
	body_bar.size = Vector2(bar_width * clampf(body_ratio, 0.0, 1.0), BAR_HEIGHT)
	shield_bar.size = Vector2(bar_width * clampf(shield_ratio, 0.0, 1.0), BAR_HEIGHT)
	shield_bar.visible = stats.max_shield > 0.0
	
	
## 玩家数据条摆在屏幕左下角，右侧侧栏整块留给信息面板
## 注意「屏幕左下」不是「游玩区左下」：数据条属于 UI 层，贴屏幕边更符合惯例
func _layout_ui() -> void:
	var viewport_height := get_viewport_size_for(1.0).y
	var play_width := get_play_area_screen_rect().size.x
	var ui_left := get_ui_panel_left()
	var ui_width := get_ui_panel_width()
	var inner_width := maxf(ui_width - 24.0, 0.0)
	
	# 数据条：屏幕左下，宽度按游玩区比例算，不侵入右侧侧栏
	var bar_width := maxf(play_width * HP_BAR_WIDTH_RATIO, 0.0)
	var bar_bottom := viewport_height - HP_BAR_MARGIN
	health_bar.position = Vector2(HP_BAR_MARGIN, bar_bottom - BAR_HEIGHT * 2.0 - BAR_GAP)
	health_bar.size = Vector2(bar_width, BAR_HEIGHT * 2.0 + BAR_GAP)
	
	shield_bar.position = Vector2(0.0, 0.0)
	shield_bar.size = Vector2(bar_width, BAR_HEIGHT)
	body_bar.position = Vector2(0.0, BAR_HEIGHT + BAR_GAP)
	body_bar.size = Vector2(bar_width, BAR_HEIGHT)
	
	# 信息面板独占整个右侧侧栏，后续往里面加标签不用重算位置
	info_panel.position = Vector2(ui_left + HP_BAR_MARGIN, HP_BAR_MARGIN)
	info_panel.size = Vector2(inner_width, maxf(viewport_height - HP_BAR_MARGIN * 2.0, 0.0))
	
	_refresh_player_health()