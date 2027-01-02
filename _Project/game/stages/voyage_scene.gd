extends StageScene
## 航行场景：自由世界，船有世界位置与旋转，相机跟随
##
## **没有关卡制**：不切场景、不计时、不发奖励。战斗节奏由预设波次驱动，
## 清场自动进下一波（见 `_start_enemies()`），与「关卡」无关。
## 敌人代码在 `_Project/ship/enemy_ship/`，波次配置在
## `_Project/game/stages/waves/` —— 都已经从 `停用文件/` 搬回正式工程，
## 不再是「保留但不挂载」的状态，改动按正式模块对待。
##
## **拼船不在这个场景里**：按 Tab / 点按钮 → 落盘 → 切到 `build.tscn`。
## 拆开的原因是坐标系统一 —— `grid` 的 key 是船体局部格坐标，
## 而拼船的鼠标命中判定要走世界坐标。本场景船会开出去很远，
## 两者永远错开，拼船就拖不动（详见 `build_scene.gd` 文件头）。
##
## 地图比一屏大：相机跟随船，四面墙贴地图边缘而不是屏幕边缘。

## 地图尺寸，单位格。16px 一格 → 120×80 格 = 1920×1280 像素
## 以 (0,0) 为中心，玩家初始布局在原点，所以开局就站在地图正中
const WORLD_CELLS: Vector2i = Vector2i(120, 80)

## 航行的相机缩放。1.6 时视野约 45×25 格，看得清单块模块又不会迷路
const VOYAGE_ZOOM: float = 1.6
## 视角缩放范围与步进（鼠标滚轮 / = - 键）
const ZOOM_MIN: float = 0.8
const ZOOM_MAX: float = 3.2
const ZOOM_STEP: float = 1.12
## 缩放平滑速度（每秒向目标靠拢的比例）
const ZOOM_SMOOTH_SPEED: float = 12.0
## 相机跟随时每秒向目标位置靠拢的比例。1.0 = 硬跟（船永远在正中）
## 给一点缓动，船加速时画面不会硬拽，但也不能太小——
## 太小会让船甩出画面，而玩家会以为是自己操作失误
const CAMERA_FOLLOW_SPEED: float = 8.0

## 星空背景脚本（4 层星盘视差，见 starfield_background.gd）
const STARFIELD_BACKGROUND_SCRIPT := preload("res://_Project/game/starfield_background.gd")
## 暂停菜单（ESC 打开）。战斗中也允许打开；「进入组装」只在非战斗时可用
const PAUSE_MENU_SCRIPT := preload("res://_Project/game/pause_menu.gd")
## 暂停菜单层级：压过 UILayer(10) 与图鉴层(110)，低于胜利层(120) / 死亡层(128)
const PAUSE_MENU_LAYER: int = 115

## 敌人：预设的「波次配置 → 波次状态」机制，本场景挂一个 EnemyManager 节点 +
## 下面三个函数就能跑起来。路径写死在 const 里，与工程其它资源引用同一套约定
const ENEMY_SCENE := preload("res://_Project/ship/enemy_ship/enemy_ship.tscn")
const WAVE_CONFIG_DIR := "res://_Project/game/stages/waves"

## 教程演示波。**不走 `_load_wave_configs()`**：那份扫描只收 `wave_数字.tres`，
## 教程波是单独一条路径，免得混进正常轮次里被反复刷出来
const TUTORIAL_WAVE_PATH := "res://_Project/game/stages/waves/tutorial_wave.tres"

## 每波开刷前的倒计时秒数。**所有开波路径统一走它**：
## 玩家总该有一声「要来了」，而不是清完上一波、下一波直接贴脸
const WAVE_COUNTDOWN_SECONDS: int = 3
## 倒计时每一拍的声音（key 是 sounds 目录下 .wav 的文件名，去扩展名）。
## 三拍各用一个音、越往后越"近"；想换只改这一行，不用碰逻辑
const WAVE_COUNTDOWN_SFX: Array[StringName] = [&"xomax", &"xashix", &"xhayax"]

## BOSS 波与 BOSS 场景。**都不走常规通道**：
## 波次不放进 `_load_wave_configs()`、场景不放进 EnemyManager 的通用敌人场景，
## 打完最后一波正常波次后由 `_request_boss_wave()` 单独请求
const BOSS_WAVE_PATH := "res://_Project/game/stages/waves/boss_wave.tres"
const BOSS_SCENE_PATH := "res://_Project/ship/enemy_ship/boss/boss_ship.tscn"
## BOSS 战 BGM。**用 override**：这段时间不该按玩家血量分档换歌
## 第 5 棒更换：和全局 BGM 统一成 Synthwave Battle Mixed New
const BOSS_BGM := "Synthwave Battle Mixed New"
## 胜利画面的 CanvasLayer 层级：压过场景 UI 与对话框，低于死亡画面
const VICTORY_LAYER: int = 120
## 无尽模式每打完一波，下一波编队数量增加 20%
const ENDLESS_COUNT_GROWTH: float = 0.2

var _started: bool = false
## 星空视差背景节点（懒建一次）
var _starfield_background: CanvasLayer
## 扫出来的预设波次，清场后按顺序循环
var wave_configs: Array[EnemyWaveConfig] = []
## 当前波次下标。**在开波时推进**，沿用旧 BattleState 的约定
var current_wave_index: int = 0
## 当前跑的是不是教程演示波。打完一次就回 false，正常波次接着跑
var _in_tutorial: bool = false

## 倒计时剩余帧数。> 0 时这一波还没真正开刷
var _countdown_frames: int = 0
## 上一次显示过的秒数，用来判断「这一秒要不要换字 + 出音」
var _countdown_shown: int = 0
## 倒计时走完后要开的波
var _pending_wave: EnemyWaveConfig
## 视角缩放目标值（平滑过渡）
var _zoom_target: float = VOYAGE_ZOOM
## 倒计时 UI（懒建，一次就够）
var _countdown_root: Control
var _countdown_label: Label
var _countdown_caption: Label

## 当前请求的是不是 BOSS 波。清场时靠它决定「开下一波」还是「进胜利画面」
var _is_boss_wave: bool = false
## 是否已经进胜利画面：之后这一层只等玩家点按钮
var _is_victory: bool = false
## 胜利画面节点（点“进入无尽模式”时要拆掉）
var _victory_layer: CanvasLayer = null
## 本局科研点是否已经结算过。死亡与 BOSS 通关共用一份，防止重复发奖；
## 进入无尽模式后保持已结算，不重复发放
var _research_settled: bool = false
## 本次胜利发放的科研点，用于胜利画面显示结算
var _last_research_reward: int = 0

## 是否正在战斗中（含开波倒计时与敌人阶段）。战斗期间禁止进组装
var _battle_active: bool = false
## 是否正在显示普通/额外奖励面板。面板进行中禁止进组装、禁止开波
var _is_choosing_buff: bool = false
## 本波清场后是否还欠一次“每 5 波”的额外奖励选择
var _pending_extra_reward: bool = false
## 当前增益面板是普通三选一还是额外奖励
var _buff_choice_is_extra: bool = false
## 波间准备阶段 UI（懒建，一次就够）
var _intermission_root: Control
var _intermission_panel: PanelContainer
var _intermission_title: Label
var _intermission_hint: Label
var _start_wave_button: Button
## 三选一增益 UI（懒建，一次就够）
var _buff_root: Control
var _buff_cards: HBoxContainer
var _buff_content: VBoxContainer
var _buff_title_label: Label
var _buff_hint_label: Label

## 对局内图鉴面板（放在独立高层 CanvasLayer，避免被教程层盖住）
var _codex_panel: CodexPanel = null
## 图鉴是否由本场景暂停了整棵树，关闭时需要对应恢复
var _codex_paused_tree: bool = false
## ESC 暂停菜单（独立高层，自己负责暂停 / 恢复场景树）
var _pause_menu = null

## 商人职业的红色叉形标记管理器（每波开始刷新 3 个）
var _merchant_marks: MerchantMarkManager
## 地图据点管理器：靠近按 E 打开据点组装（会暂停整棵场景树，敌人与子弹停在原地）
var _outpost_manager: OutpostManager

@onready var player_ship: PlayerShip = %PlayerShip
@onready var camera: Camera2D = %Camera2D
@onready var bounds: Bounds = %Bounds
## 预设刷怪机制的宿主，挂在场景根下
@onready var enemy_manager: EnemyManager = %EnemyManager
## 通用碰撞解算器。**必须比 PlayerShip / PhysBox 晚跑**，
## 顺序由场景里的 process_physics_priority = 100 保证，不是靠节点顺序
@onready var physics_world: PhysicsWorld = %PhysicsWorld
## 场上的可撞方块。想加第二块就在场景里复制这个节点
@onready var phys_box: PhysBox = %PhysBox
@onready var codex_button: Button = %CodexButton
@onready var assemble_button: Button = %AssembleButton
@onready var save_button: Button = %SaveButton
@onready var status_label: Label = %StatusLabel
@onready var gold_label: Label = %GoldLabel
## 屏幕顶部居中的血量/护甲读数
@onready var health_label: Label = %HealthLabel
## 玩家血条下方的 BOSS 读数，没有 BOSS 时隐藏
@onready var boss_label: Label = %BossHealthLabel


## 只接 UI 按钮。真正的进场初始化在第一次 _physics_process 的 _start() 里，
## 因为那时 PlayerShip 才把自己（含核心木筏）建好
func _ready() -> void:
	assemble_button.pressed.connect(_on_assemble_pressed)
	save_button.pressed.connect(_on_save_pressed)
	codex_button.pressed.connect(_on_codex_pressed)

	# 模块悬停提示（鼠标指向船上模块时显示名字/储能/冷却等状态）
	var tooltip := ModuleTooltip.new()
	var ui_layer := get_node_or_null("UILayer") as CanvasLayer
	if ui_layer != null:
		ui_layer.add_child(tooltip)
	else:
		add_child(tooltip)
	tooltip.setup(player_ship)

	# 对局内图鉴：独立高层（压过教程/常规 UI，低于胜利与死亡层），打开时暂停战斗
	var codex_layer := CanvasLayer.new()
	codex_layer.name = "CodexLayer"
	codex_layer.layer = 110
	codex_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(codex_layer)
	_codex_panel = CodexPanel.new()
	_codex_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	_codex_panel.closed.connect(_on_codex_closed)
	codex_layer.add_child(_codex_panel)

	# ESC 暂停菜单：独立高层（压过图鉴层，低于胜利与死亡层）。
	# 菜单和它的 CanvasLayer 都要 PROCESS_MODE_ALWAYS：打开时整棵树被暂停，
	# 但 ESC 关闭菜单与按钮点击必须继续响应
	var pause_layer := CanvasLayer.new()
	pause_layer.name = "PauseMenuLayer"
	pause_layer.layer = PAUSE_MENU_LAYER
	pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_layer)
	_pause_menu = PAUSE_MENU_SCRIPT.new()
	pause_layer.add_child(_pause_menu)
	_pause_menu.assemble_pressed.connect(_on_pause_assemble_requested)
	_pause_menu.return_title_pressed.connect(_on_pause_return_title_requested)


## 给 UI（喷口按键面板）换算世界坐标用。取不到时返回空，由调用方自己降级
func get_camera() -> Camera2D:
	return camera if is_instance_valid(camera) else null


## 进场初始化放在第一帧：PlayerShip 要先把自己建好（含核心木筏）
func _physics_process(delta: float) -> void:
	if not _started:
		_started = true
		_start()
		return

	# 倒计时要在读输入之前跑：它决定「这一波什么时候真的开刷」
	_tick_countdown()

	# 胜利画面铺满全屏、战场在后面继续跑也没人看见，所以这一层直接停手。
	# ESC 菜单也只在胜利画面出现前开放（见 _unhandled_input）
	if _is_victory:
		return

	_follow_ship(delta)
	_refresh_status_labels()
	_refresh_boss_label()


## 接血量/护甲读数。**只在进场这一拍接一次**：stats 是 PlayerShip 新建的，
## 每次进场景都是新对象，所以既不需要（也不该）手动解绑旧的那份
func _bind_health_hud() -> void:
	if not is_instance_valid(player_ship) or player_ship.stats == null:
		return
	player_ship.stats.hp_changed.connect(_on_health_changed)
	player_ship.stats.shield_changed.connect(_on_health_changed)
	# 玩家死亡 = 本局结束，结算科研点。stats 每次进场新建，所以不需要解绑旧的
	if not player_ship.stats.died.is_connected(_on_player_died):
		player_ship.stats.died.connect(_on_player_died)
	_refresh_health_label()


## 玩家死亡（ShipStats.died）：结算本局科研点。
## 注意 PlayerShip._on_death 也会收到同一个信号并清档；科研进度走
## ResearchManager 的独立文件，不依赖主存档是否还在。
func _on_player_died(_p_death_cause: Variant) -> void:
	_settle_research(false)


## 结算本局科研点。p_boss_killed 只在 BOSS 通关时为 true；教程不计。
func _settle_research(p_boss_killed: bool) -> void:
	if _research_settled:
		return
	_research_settled = true
	if SaveManager.is_tutorial_mode():
		# 教学关不算正式对局，不发放科研点
		_last_research_reward = 0
		return
	var waves := 0
	if run_data != null:
		# wave_index = 已经打完的普通波次数；BOSS 通关时它正好等于全部普通波数
		waves = maxi(run_data.wave_index, 0)
		# 死亡时把“正在进行的这一波普通波”也算进去：
		# 否则死在尚未清掉的第 1 波时 waves=0，若金币也不足 1000，结算奖励就是 0，
		# 看起来就像死亡没有结算科研点。
		if not p_boss_killed and not _is_boss_wave and _battle_active and not _in_tutorial:
			waves = maxi(waves, mini(current_wave_index + 1, wave_configs.size()))
	var reward := ResearchManager.award_run_reward(waves, RunData.gold, p_boss_killed)
	_last_research_reward = reward
	if reward > 0:
		print("[科研] 本局结算：波次 %d，金币 %.0f，击败 BOSS %s → 科研点 +%d"
			% [waves, RunData.gold, str(p_boss_killed), reward])


## 两个信号共用一个回调：读数是一次性拼全的，分开刷只会多写一遍
func _on_health_changed(_current: float, _maximum: float) -> void:
	_refresh_health_label()


## 刷新顶部读数。**取整显示**：血量是 float，带小数既占地方又让人误以为精度有用
func _refresh_health_label() -> void:
	if not is_instance_valid(health_label):
		return
	if not is_instance_valid(player_ship) or player_ship.stats == null:
		return

	var stats := player_ship.stats
	health_label.text = "生命 %d / %d　　护盾 %d / %d" % [
		roundi(stats.hp), roundi(stats.max_hp),
		roundi(stats.shield), roundi(stats.max_shield),
	]


## 左上角两行读数：世界坐标与金币
## **每帧刷新**：金币在航行中一直变（转化模块每物理帧结算），
## 只在切场景时刷新会显示一个过期数字
func _refresh_status_labels() -> void:
	if not is_instance_valid(player_ship) or not is_instance_valid(player_ship.geometry_center):
		return
	if is_instance_valid(status_label):
		var p := player_ship.geometry_center.global_position
		var cell := Vector2i(roundi(p.x / Raft.CELL_SIZE), roundi(p.y / Raft.CELL_SIZE))
		status_label.text = "X %d  Y %d  （格 %d, %d）" % [
			roundi(p.x), roundi(p.y), cell.x, cell.y
		]
	if is_instance_valid(gold_label):
		gold_label.text = "金币 %d" % int(RunData.gold)


## 玩家血条下方的 BOSS 读数。**每帧找一次组**：BOSS 的生死由波次状态管，
## 这里只负责显示、不持有引用（持有的话 BOSS 被 free 之后就是悬空引用）
func _refresh_boss_label() -> void:
	if not is_instance_valid(boss_label):
		return

	var boss := get_tree().get_first_node_in_group(&"entity_boss") as EnemyShip
	if boss == null or not is_instance_valid(boss) or boss.stats == null:
		boss_label.visible = false
		return

	boss_label.visible = true
	boss_label.text = "BOSS　生命 %d / %d　　护甲 %d / %d" % [
		roundi(boss.stats.hp), roundi(boss.stats.max_hp),
		roundi(boss.stats.shield), roundi(boss.stats.max_shield),
	]


## 进场初始化，顺序不能乱：
## 恢复布局 → 灌键位 → 建连接图 → 算几何中心 → 摆回存档位置 → 纠出生点
## → 建边界与物理 → 接敌人 → 开核心 → 相机 → 参照物 → 落盘
## **落盘必须最后**：前面任何一个字段没就位，存下去的就是半成品
func _start() -> void:
	player_ship.clear_all_bullets()
	# 血量/护甲读数要在这里接：_ready 时 PlayerShip 的 stats 还没建
	_bind_health_hud()
	player_ship.is_movement_enabled = true
	player_ship.move_bounds = get_play_bounds()
	# 本场景船是自由的：位置与旋转都由物理积分决定。
	# **朝向从存档恢复**：不恢复的话读档后船永远朝上，
	# 而位置是按「旋转后的核心位置」算的，两者不一致会让船整体偏出去
	player_ship.rotation = run_data.ship_rotation if run_data != null else 0.0
	player_ship.velocity = Vector2.ZERO
	player_ship.angular_velocity = 0.0

	_restore_layout()

	# 新移动系统使用固定 WASD，不再恢复旧的推进器按键与未绑定标记

	player_ship.raft_manager.build_links()
	# ⚠️ **必须显式再调一次 refresh_physics**：build_links() 开头有
	# `if not _links_dirty: return`，一旦它提前返回，几何中心就还是初始的
	# Vector2.ZERO，下面按它不是按真实中心算 —— 船会偏几十像素，**不报错**
	player_ship.raft_manager.refresh_physics()
	player_ship.geometry_center.position = player_ship.raft_manager.ship_bounds_center

	# 把船摆回存档里的世界位置，锚点是**核心中心**而不是包围盒中心。
	#
	# 公式：world_core = global_position + core_local.rotated(rotation)
	#       → global_position = core_position - core_local.rotated(rotation)
	#
	# ⚠️ **必须先设好 rotation 再算这一行**。漏掉 `.rotated(rotation)`
	# 的症状是「船朝上时读档正常，转过之后读档位置偏几十像素」，且不报错
	#
	# ⚠️ **顺序不能颠倒**：core_local 要等布局摆完、`refresh_physics()` 跑完才有值。
	# 反过来用的是空布局的 ZERO，船会被摆到存档位置上但核心不在那儿
	if run_data != null:
		var core_local := player_ship.raft_manager.get_core_center()
		player_ship.global_position = (
			run_data.core_position - core_local.rotated(player_ship.rotation)
		)
		player_ship.velocity = Vector2.ZERO
		player_ship.angular_velocity = 0.0

	# 存档里的位置可能是非法的（旧版本存的、或上次飞出地图时存的）。
	# 边界碰撞接管之后没有 clamp 兜底了，船一旦出生在墙外就**永远出不来**，
	# 因为它只检测「移动中撞墙」，出生就穿在墙里不会被检出。
	# 这里一次性推回场内，正常存档不会触发
	player_ship.correct_spawn_inside_bounds()

	# 墙贴地图边缘，不是屏幕边缘。这是弹射唯一的反射面，
	# 也是「船开不出去」的物理表达
	bounds.build(get_play_area_world_rect())
	player_ship.bullet_manager.despawn_bounds = get_bullet_despawn_bounds(Bounds.THICKNESS * 2.0)

	# 通用刚体碰撞：边界静态体 + 参与解算的动态体
	#
	# ⚠️ **两者是两个独立系统，不要合并**：
	# `bounds` 贴地图边缘（±960）只服务子弹；`physics_world` 贴 move_bounds（±912）
	# 只服务刚体。原本它们就相差 play_area_margin = 48px，一直互不干涉
	#
	# ⚠️ **body 必须显式登记**：PhysicsWorld 不自动扫描子节点，
	# 漏登记就是「明显不碰撞」，比静默猜错好排查
	physics_world.set_bounds(player_ship.move_bounds)
	# ⚠️ 用 `assign()` 而不是直接赋数组字面量：`bodies` 是 `Array[Node2D]`，
	# 直接赋一个无类型字面量会抛「Trying to assign an array of type Array to
	# Array[Node2D]」，且是运行时错误不是编译错误，很难定位
	physics_world.bodies.assign([player_ship, phys_box])

	# 敌人：预设波次从这里开始跑。**必须先于核心发射接上**：
	# 发射侧现在有「场上没有敌人就不出弹」这一道门（Raft._has_enemy），
	# 敌人生成器就绪之前，船体的弹只是空转
	_start_enemies()

	# 核心开局就发射。没有关卡也就没有「开战」这一刻，
	# 玩家摆好船就该看到弹药在动
	set_all_cores_firing(true)

	camera.zoom = Vector2.ONE * VOYAGE_ZOOM
	_zoom_target = VOYAGE_ZOOM
	camera.global_position = player_ship.geometry_center.global_position

	_build_starfield_background()

	_refresh_status_labels()

	# **进场落盘一次**：位置、朝向、布局此刻都已就位，存下来的是「刚进场的事实」。
	# 这是崩溃 / 强杀场景下唯一留存的进度——那种退出拿不到
	# NOTIFICATION_WM_CLOSE_REQUEST，Sandbox 也就没机会调 save_now()
	# ⚠️ 必须放在最后：前面任何一个字段没就位，存下去的就是半成品
	save_now()

	print("[航行] 进入自由航行，地图 %d×%d 格" % [WORLD_CELLS.x, WORLD_CELLS.y])


## 接上预设刷怪机制：灌参数 → 扫波次 → 开第一波
##
## 三个注入缺一不可，少任何一个都「不报错、只是行为不对」：
##   `target_entity`   敌人靠它瞄准（`EnemyShip.get_target_position`），
##                     空指针时敌人会对自己的位置开枪
##   `play_bounds`     小型敌人靠它判「飞出作战区」，不给就永远不消失
##   `despawn_bounds`  敌人子弹的出界矩形，不给就在场外越积越多
func _start_enemies() -> void:
	if not is_instance_valid(enemy_manager):
		return

	enemy_manager.enemy_scene = ENEMY_SCENE
	enemy_manager.boss_scene = load(BOSS_SCENE_PATH) as PackedScene
	enemy_manager.target_entity = player_ship
	enemy_manager.play_bounds = get_play_bounds()
	enemy_manager.despawn_bounds = get_bullet_despawn_bounds(Bounds.THICKNESS * 2.0)
	_sync_enemy_view_half_size(VOYAGE_ZOOM)

	# 商人标记管理器：非商人职业下 refresh 会直接清空
	if _merchant_marks == null or not is_instance_valid(_merchant_marks):
		_merchant_marks = MerchantMarkManager.new()
		add_child(_merchant_marks)
	_merchant_marks.setup(
		player_ship,
		get_play_area_world_rect().grow(-60.0)
	)

	# 地图据点：固定位置、靠近后按 E 交互。管理器只画图标与提示，
	# 真正的叠加式组装由 Sandbox.open_outpost_build() 负责。
	if _outpost_manager == null or not is_instance_valid(_outpost_manager):
		_outpost_manager = OutpostManager.new()
		add_child(_outpost_manager)
	_outpost_manager.setup(player_ship, self)

	wave_configs = _load_wave_configs()

	# 信号先接上：教程波与正常波都要靠它推进
	enemy_manager.wave_cleared.connect(_on_wave_cleared)
	current_wave_index = clampi(
		run_data.wave_index if run_data != null else 0, 0, wave_configs.size()
	)

	# 教程期间**只有讲到「开打」那一步才刷演示靶**：
	# 提前放出来，玩家刚装上武器就把它打掉了，而「绑键 / 把船开动」还没讲完。
	# 对话句号由教程自己维护（见 Sandbox.TUTORIAL_LINES），这里只读进度
	if run_data != null and not run_data.tutorial_done:
		if run_data.tutorial_step == Sandbox.TUTORIAL_FIGHT_STEP:
			_start_tutorial()
		return

	if wave_configs.is_empty():
		push_warning("航行：%s 下没有波次配置，场上不会有敌人" % WAVE_CONFIG_DIR)
		return

	# 无尽模式：从存档恢复后直接进入下一波准备，不重走普通波次
	if run_data != null and run_data.endless_mode:
		_begin_intermission(false)
		return

	# 开战前是波间准备状态：可以进组装（不限时），点「开始第 1 波」才开打
	_begin_intermission(false)


## 教程读完：把正常波次接上，不用等玩家再切一次场景
func begin_normal_waves() -> void:
	# 教程期间可能还留着演示靶的倒计时或场上靶子（例如玩家中途跳过教程）：
	# 必须先取消待刷波并清掉演示靶，否则残留的 _countdown_frames 归零后会在
	# 波间准备面板上自己开一波（表现为「第一波没点开始就开打」）
	if _in_tutorial and is_instance_valid(enemy_manager):
		enemy_manager.clear_all()
	_cancel_pending_wave()
	_in_tutorial = false
	if wave_configs.is_empty():
		return
	current_wave_index = clampi(
		run_data.wave_index if run_data != null else 0, 0, wave_configs.size()
	)
	_begin_intermission(false)


## 教程走到「开打」这一步：现在才放演示靶
## **由 Sandbox 调**，而不是场景自己在 `_start_enemies()` 里刷：
## 提前放出来，玩家刚装上武器就把靶子打没了，后面「绑键 / 挪船」两步还没讲完
func begin_tutorial_fight() -> void:
	if _in_tutorial:
		return
	_start_tutorial()


## 开教程演示波，返回是否真的开起来了（配置缺失时返回 false）
##
## **素材缺失不该把新档卡死**：直接记成「已看完教程」并退回正常波次，
## 玩家照样能玩，只是少了引导
func _start_tutorial() -> bool:
	var wave := load(TUTORIAL_WAVE_PATH) as EnemyWaveConfig
	if wave == null:
		push_warning("航行：缺少教程波配置 %s，跳过教程" % TUTORIAL_WAVE_PATH)
		run_data.tutorial_done = true
		return false

	_request_wave(wave, true)
	return true


## 清场 → 开下一波；打完最后一波正常波次就进 BOSS 关
##
## **波次进度不存档**：它是「这一局的战斗节奏」，不是玩家的资产。
## 存了反而会出现「读档进 5 波、而船还是空壳」这种错位，所以每次进场景都从第一波开始
func _on_wave_cleared() -> void:
	# 敌人全灭：把场上所有子弹一起清掉（玩家弹、敌人弹、舱内动画弹）
	if is_instance_valid(player_ship):
		player_ship.clear_all_bullets()

	# 每经过一波（含教程波/BOSS 波），玩家护盾自动回满
	if is_instance_valid(player_ship) and player_ship.stats != null:
		player_ship.stats.restore_shield_fraction(1.0)

	# 教程波打完：通知教程中枢、然后按对话进度决定要不要接正常波次
	if _in_tutorial:
		_in_tutorial = false
		# 演示靶清完 = 教程这一波结束：必须退出战斗态，否则「组装」按钮会一直
		# 被 _battle_active 禁用，接下一句“再次打开商店”时玩家根本进不了组装界面
		_battle_active = false
		_refresh_assemble_button()
		# 告诉教程中枢「演示靶清完了」，对话据此自动翻到下一句
		if sandbox != null and sandbox.has_method("notify_tutorial_wave_cleared"):
			sandbox.notify_tutorial_wave_cleared()
		# **不在这里置 tutorial_done**：教程进度由对话决定。
		# 对话已经读完才轮到这里；没读完就先空场，读完时 Sandbox 会调 begin_normal_waves()
		if run_data.tutorial_done:
			begin_normal_waves()
		return

	# 无尽模式：每一波清场后继续下一波，敌人数量逐波变多
	if run_data != null and run_data.endless_mode:
		var endless_cleared_number := _current_wave_number()
		_apply_wave_clear_bonuses(endless_cleared_number)
		run_data.endless_wave += 1
		run_data.roll_shop_offers(raft_configs)
		run_data.currentShopRefreshCost = RunData.SHOP_REFRESH_BASE_COST
		save_now()
		_begin_intermission(true, endless_cleared_number % 5 == 0)
		return

	# BOSS 倒下 = 通关。**不再开下一波**，直接进胜利画面
	if _is_boss_wave:
		var boss_wave_number := wave_configs.size() + 1
		_apply_wave_clear_bonuses(boss_wave_number)
		_is_boss_wave = false
		_show_victory()
		return

	if wave_configs.is_empty():
		return

	# 清场：进波间准备 + 普通三选一（每 5 波再额外三选一）。波次进度落盘，
	# 从组装回来会接着打下一波（不会回到第 1 波）
	var cleared_wave_number := current_wave_index + 1
	_apply_wave_clear_bonuses(cleared_wave_number)
	current_wave_index += 1
	if run_data != null:
		run_data.wave_index = current_wave_index
		# 每次正常波次清场免费自动刷新商店货架（不增加手动刷新次数 X）。
		# 买走的一格会置空，这里一并补满 6 格，玩家进组装打开商店就是新货
		run_data.roll_shop_offers(raft_configs)
		run_data.currentShopRefreshCost = RunData.SHOP_REFRESH_BASE_COST
		save_now()
	_begin_intermission(true, cleared_wave_number % 5 == 0)


## 通过波次后的职业/传家宝奖励：领航员/懒惰金币、采血包回血。
## 只在正常波次与 Boss 波结算；教程波不调用（教程没有职业）。
func _apply_wave_clear_bonuses(p_wave_number: int) -> void:
	RunData.current_wave_number = p_wave_number
	# 波次结束就清掉未拾取的商人标记；下一波开始时再随机刷满 3 个
	if _merchant_marks != null and is_instance_valid(_merchant_marks):
		_merchant_marks.clear_marks()
	var bonus_gold := RunModifiers.wave_clear_gold(p_wave_number)
	if bonus_gold > 0:
		RunData.add_gold(float(bonus_gold))
	var heal_fraction := RunModifiers.wave_clear_heal_fraction()
	if heal_fraction > 0.0 and is_instance_valid(player_ship) and player_ship.stats != null:
		player_ship.stats.heal_fraction(heal_fraction)
	# 摸金上校：通过波次有概率获得一件已解锁且尚未携带的传家宝
	_grant_gold_colonel_heirloom(p_wave_number)


## 摸金上校：概率 = 波次数 × 7.5%；候选只取科研已解锁且当前未携带的传家宝
func _grant_gold_colonel_heirloom(p_wave_number: int) -> void:
	var chance := RunModifiers.gold_colonel_heirloom_chance(p_wave_number)
	if chance <= 0.0:
		return
	var candidates: Array[String] = []
	for heirloom_id in ResearchManager.get_owned_heirlooms():
		if not RunData.carried_heirlooms.has(heirloom_id):
			candidates.append(heirloom_id)
	if candidates.is_empty():
		return
	if randf() >= chance:
		return
	var chosen: String = candidates[randi() % candidates.size()]
	RunData.carried_heirlooms.append(chosen)
	var cfg := ResearchManager.get_heirloom(chosen)
	var display_name := cfg.display_name if cfg != null else chosen
	print("[摸金上校] 通过第 %d 波，获得传家宝：%s" % [p_wave_number, display_name])
	# 充能力场等会改上限的传家宝需要立刻同步到当前船
	if is_instance_valid(player_ship):
		player_ship.apply_buff_stats()


## 当前波次号（1-based；Boss 波 = 普通波数 + 1）
## 无尽模式：Boss 之后从普通波数 + 2 开始继续编号，方便沿用生命成长与每 5 波额外奖励
func _current_wave_number() -> int:
	if run_data != null and run_data.endless_mode:
		return wave_configs.size() + 2 + maxi(run_data.endless_wave, 0)
	if _is_boss_wave:
		return wave_configs.size() + 1
	return current_wave_index + 1


## 请求开一波：**先倒计时，不立刻刷**。所有开波路径都走这里，
## 保证「首波 / 清场后 / 教程 / 教程结束」的节奏一致
func _request_wave(p_wave: EnemyWaveConfig, p_is_tutorial: bool = false) -> void:
	if p_wave == null or not is_instance_valid(enemy_manager):
		return

	_pending_wave = p_wave
	_in_tutorial = p_is_tutorial
	_battle_active = true
	_hide_intermission()
	_refresh_assemble_button()
	# 非 BOSS 波且教程已结束：把上一次 BOSS 战残留的曲目收掉
	# （BOSS 战中途切场景回来时靠这条复位；教程期间不能动，那是教程曲）
	if not _is_boss_wave and run_data != null and run_data.tutorial_done:
		AudioManager.clear_bgm_override()
	_countdown_frames = WAVE_COUNTDOWN_SECONDS * Engine.physics_ticks_per_second
	# 置成比最长倒计时还大，第一帧就会因「数字变了」而显示并出音
	_countdown_shown = WAVE_COUNTDOWN_SECONDS + 1
	_show_countdown(WAVE_COUNTDOWN_SECONDS)


## 请求 BOSS 波：换曲 + 标记 + 走统一的倒计时流程
##
## **必须先把 `_is_boss_wave` 置真再调 `_request_wave`**：
## 那个函数会用「不是 BOSS 波」来判断要不要清掉 BOSS 曲
func _request_boss_wave() -> void:
	var wave := load(BOSS_WAVE_PATH) as EnemyWaveConfig
	if wave == null:
		push_warning("航行：缺少 BOSS 波配置 %s" % BOSS_WAVE_PATH)
		return

	_is_boss_wave = true
	AudioManager.set_bgm_override(BOSS_BGM)
	_request_wave(wave)


## 请求一轮无尽波：复用最后一波的全类型混编，由 EnemyManager.wave_count_scale 放大数量
func _request_endless_wave() -> void:
	if wave_configs.is_empty():
		return
	_is_boss_wave = false
	_request_wave(wave_configs[wave_configs.size() - 1])


## 倒计时推进。减到 0 才真的 `start_wave`
func _tick_countdown() -> void:
	if _countdown_frames <= 0:
		return

	_countdown_frames -= 1
	var seconds_left := int(ceil(float(_countdown_frames) / float(Engine.physics_ticks_per_second)))
	if seconds_left != _countdown_shown:
		_countdown_shown = seconds_left
		if seconds_left > 0:
			_show_countdown(seconds_left)
		else:
			_hide_countdown()

	if _countdown_frames <= 0:
		_start_pending_wave()


## 显示倒计时：大号数字 + 一行说明，每换一次数字出一次音
func _show_countdown(p_seconds: int) -> void:
	_build_countdown_ui()
	if _countdown_root == null:
		return

	_countdown_label.text = str(p_seconds)
	_countdown_caption.text = "演示靶即将出现" if _in_tutorial \
		else ("BOSS 奈亚拉托提普 来袭" if _is_boss_wave \
			else "第 %d 波敌人来袭" % (current_wave_index + 1))
	_countdown_root.visible = true
	UiAnim.pulse(_countdown_label, 1.18, 0.16)

	# 序号越往后越"近"：第一拍最轻，最后一拍最重
	var index := clampi(WAVE_COUNTDOWN_SECONDS - p_seconds, 0, WAVE_COUNTDOWN_SFX.size() - 1)
	AudioManager.play_sfx(WAVE_COUNTDOWN_SFX[index], -6.0)


func _hide_countdown() -> void:
	if _countdown_root != null and is_instance_valid(_countdown_root):
		_countdown_root.visible = false


## 倒计时结束：真正开波
func _start_pending_wave() -> void:
	_hide_countdown()
	if _pending_wave == null:
		return
	# 本波号供击杀金币/商人标记等奖励读取；教程波没有职业也不会有这些奖励
	RunData.current_wave_number = _current_wave_number()
	# 生命哀叹者等“本波次内永久增伤”只持续当前波，下一波开始清空
	if player_ship != null and player_ship.raft_manager != null:
		for raft in player_ship.raft_manager.get_rafts():
			if raft != null and is_instance_valid(raft):
				raft.reset_wave_scoped_bonuses()
	# 随机奖励装置：如果本波还没发过免费刷新（例如没有经过波间准备直接开波），这里补发一次
	_grant_random_reward_free_refreshes(RunData.current_wave_number)
	if _merchant_marks != null and is_instance_valid(_merchant_marks):
		_merchant_marks.refresh_for_wave()
	# 无尽模式：敌人编队数量随已通过的无尽波次数逐波放大
	if run_data != null and run_data.endless_mode:
		enemy_manager.wave_count_scale = 1.0 + float(maxi(run_data.endless_wave, 0)) * ENDLESS_COUNT_GROWTH
	else:
		enemy_manager.wave_count_scale = 1.0
	enemy_manager.start_wave(_pending_wave)
	_pending_wave = null


## 随机奖励装置：每波次开始时按当前金币每 200 金币 +1 次免费刷新。
## 每波只发一次（由 run_data.free_refresh_granted_wave 去重），波间准备阶段就发，
## 这样玩家在开打前的商店里就能用；同时兼容不经准备直接开波的路径。
func _grant_random_reward_free_refreshes(p_wave_number: int) -> void:
	if run_data == null or p_wave_number <= 0:
		return
	if run_data.free_refresh_granted_wave == p_wave_number:
		return
	var free_refreshes := RunModifiers.free_shop_refreshes_on_wave_start(RunData.gold)
	if free_refreshes <= 0:
		return
	run_data.shop_free_refreshes = maxi(run_data.shop_free_refreshes, 0) + free_refreshes
	run_data.free_refresh_granted_wave = p_wave_number
	print("[随机奖励装置] 第 %d 波开始，免费刷新 +%d（当前 %d）"
		% [p_wave_number, free_refreshes, run_data.shop_free_refreshes])


## 搭倒计时 UI。**放在上半屏**：屏幕正中间是玩家的船，挡住会看不见自己在干嘛
func _build_countdown_ui() -> void:
	if _countdown_root != null and is_instance_valid(_countdown_root):
		return

	var ui := get_node_or_null(^"UILayer") as CanvasLayer
	if ui == null:
		return

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 整体上移 180px，避开船体
	center.offset_top = -180.0
	center.offset_bottom = -180.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(center)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(box)

	_countdown_label = Label.new()
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.add_theme_font_size_override("font_size", 72)
	_countdown_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	_countdown_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.95))
	_countdown_label.add_theme_constant_override("outline_size", 8)
	_countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_countdown_label)

	_countdown_caption = Label.new()
	_countdown_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_caption.add_theme_font_size_override("font_size", 20)
	_countdown_caption.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	_countdown_caption.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.9))
	_countdown_caption.add_theme_constant_override("outline_size", 5)
	_countdown_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_countdown_caption)

	_countdown_root = center
	_countdown_root.visible = false


## 通关：铺一层胜利画面，显示科研点结算，并让玩家选择回主菜单或进入无尽模式
##
## **不暂停整棵树**：背景是不透明的，战场在后面继续跑也看不见；
## 暂停反而要额外给本节点开 PROCESS_MODE_ALWAYS 才收得到按钮事件，
## 而那样 `_physics_process` 也会跟着跑，还得再加一道 `_is_victory` 判断——
## 现在这道判断在 `_physics_process` 开头已经有了
func _show_victory() -> void:
	if _is_victory:
		return
	_is_victory = true
	# 击败 BOSS 通关也结算科研点（击败 BOSS +200，结算倍率 ×2）
	_settle_research(true)

	player_ship.is_movement_enabled = false
	player_ship.velocity = Vector2.ZERO
	set_all_cores_firing(false)

	_build_victory_ui()


func _build_victory_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "VictoryLayer"
	layer.layer = VICTORY_LAYER
	add_child(layer)
	_victory_layer = layer

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.05, 0.08, 0.92)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 拦住背后的鼠标点击，但按钮在更上层，仍能正常接收
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(backdrop)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)

	var title := Label.new()
	title.text = "VICTORY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
	title.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.95))
	title.add_theme_constant_override("outline_size", 8)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "你击败了奈亚拉托提普"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 22)
	subtitle.add_theme_color_override("font_color", Color(0.9, 0.92, 1.0))
	subtitle.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.9))
	subtitle.add_theme_constant_override("outline_size", 5)
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(subtitle)

	var research_label := Label.new()
	research_label.text = "本局科研点 +%d　　当前科研点 %d" % [
		maxi(_last_research_reward, 0),
		ResearchManager.get_points(),
	]
	research_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	research_label.add_theme_font_size_override("font_size", 24)
	research_label.add_theme_color_override("font_color", Color(0.55, 0.95, 0.75))
	research_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.9))
	research_label.add_theme_constant_override("outline_size", 4)
	research_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(research_label)

	var hint := Label.new()
	hint.text = "科研点已结算；通关后可回主菜单，或继续挑战敌人越来越多的无尽模式"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.75, 0.78, 0.88))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(hint)

	var button_row := HBoxContainer.new()
	button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	button_row.add_theme_constant_override("separation", 24)
	button_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(button_row)

	var menu_button := Button.new()
	menu_button.text = "回到主菜单"
	menu_button.custom_minimum_size = Vector2(220.0, 52.0)
	menu_button.focus_mode = Control.FOCUS_ALL
	menu_button.add_theme_font_size_override("font_size", 22)
	menu_button.pressed.connect(_on_victory_menu_pressed)
	button_row.add_child(menu_button)

	var endless_button := Button.new()
	endless_button.text = "进入无尽模式"
	endless_button.custom_minimum_size = Vector2(220.0, 52.0)
	endless_button.focus_mode = Control.FOCUS_ALL
	endless_button.add_theme_font_size_override("font_size", 22)
	endless_button.pressed.connect(_on_victory_endless_pressed)
	button_row.add_child(endless_button)


## 胜利后回主菜单：这个正常通关的运行已经结束，清掉主存档
func _on_victory_menu_pressed() -> void:
	SaveManager.clear()
	var error := get_tree().change_scene_to_file(PlayerShip.TITLE_SCENE)
	if error != OK:
		push_error("胜利后返回主界面失败（%s），错误码 %d" % [PlayerShip.TITLE_SCENE, error])


## 胜利后进入无尽模式：保留当前船与资源，拆掉胜利层并进入无尽波间准备
func _on_victory_endless_pressed() -> void:
	if not _is_victory:
		return
	_is_victory = false
	if _victory_layer != null and is_instance_valid(_victory_layer):
		_victory_layer.visible = false
		_victory_layer.queue_free()
	_victory_layer = null
	_is_boss_wave = false
	# 离开 Boss 通关状态后恢复普通战斗曲
	AudioManager.clear_bgm_override()
	if run_data == null:
		return
	run_data.endless_mode = true
	run_data.endless_wave = 0
	if is_instance_valid(player_ship):
		player_ship.is_movement_enabled = true
		player_ship.velocity = Vector2.ZERO
		player_ship.angular_velocity = 0.0
		set_all_cores_firing(true)
	# 重新开放波间准备：可以进组装，准备好再点「开始无尽第 1 波」
	_begin_intermission(false)
	save_now()



## ESC 打开菜单（**战斗中也可以**）；其余是视角缩放：
## 鼠标滚轮上下，或键盘 = / -（小键盘 + / - 也可）
##
## 打开菜单走 `_unhandled_input` 而不是在 `_physics_process` 里轮询按键：
## 菜单打开后整棵树暂停，本节点收不到输入；ESC 关闭由菜单自己处理并吃掉事件，
## 解暂停后同一帧不会再触发这里把菜单打开（否则会关不掉 / 反复开关）
func _unhandled_input(p_event: InputEvent) -> void:
	if _is_victory or not _started:
		return

	if p_event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_open_pause_menu()
		return

	var button := p_event as InputEventMouseButton
	if button != null and button.pressed:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom_target(_zoom_target * ZOOM_STEP)
			get_viewport().set_input_as_handled()
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom_target(_zoom_target / ZOOM_STEP)
			get_viewport().set_input_as_handled()
		return

	var key := p_event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_EQUAL or key.keycode == KEY_KP_ADD:
			_set_zoom_target(_zoom_target * ZOOM_STEP)
			get_viewport().set_input_as_handled()
		elif key.keycode == KEY_MINUS or key.keycode == KEY_KP_SUBTRACT:
			_set_zoom_target(_zoom_target / ZOOM_STEP)
			get_viewport().set_input_as_handled()


func _set_zoom_target(p_zoom: float) -> void:
	_zoom_target = clampf(p_zoom, ZOOM_MIN, ZOOM_MAX)


## 扫 WAVE_CONFIG_DIR，只收 `wave_数字.tres`，按数字升序
##
## 命名规则沿用旧 Sandbox 那一套：名字不对的文件**不会被扫到，也不会报错**。
## 排序要按数字而不是按文件名字符串，否则将来加 `wave_10` 会排在 `wave_2` 前面。
##
## **必须用 ResourceLoader.list_directory 而不是 DirAccess**：导出包里 `.tres` 会被转成
## 二进制并带上 `.remap`，DirAccess 按 `.tres` 过滤会一个都扫不到（导出后没有波次）。
## 序号直接从目录项的文件名取，不依赖 `resource_path`——导出包里它可能指向重映射后的路径。
func _load_wave_configs() -> Array[EnemyWaveConfig]:
	var result: Array[EnemyWaveConfig] = []
	var numbered: Array[Dictionary] = []
	for entry in ResourceLoader.list_directory(WAVE_CONFIG_DIR):
		if entry.ends_with("/"):
			continue
		if entry.begins_with("wave_") and entry.ends_with(".tres"):
			var config := load(WAVE_CONFIG_DIR.path_join(entry)) as EnemyWaveConfig
			if config != null:
				numbered.append({
					"number": _wave_number_of_file_name(entry),
					"config": config,
				})

	numbered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["number"]) < int(b["number"]))
	for item in numbered:
		result.append(item["config"] as EnemyWaveConfig)
	return result


## 从 `wave_3.tres` 里取出 3。取不到就返回 0，排在自然顺序的最前面
func _wave_number_of_file_name(p_file_name: String) -> int:
	return p_file_name.get_basename().trim_prefix("wave_").to_int()


## 星空视差背景：4 层星盘，最底层固定，越靠上随玩家位置移动越多
## （见 starfield_background.gd）。挂在场景根下，不参与物理。
func _build_starfield_background() -> void:
	if is_instance_valid(_starfield_background):
		return
	_starfield_background = STARFIELD_BACKGROUND_SCRIPT.new()
	add_child(_starfield_background)


## 按 run_data.layout 把玩家木筏摆回来，核心由 initial_layout 生成
func _restore_layout() -> void:
	if run_data == null:
		return
	var manager := player_ship.raft_manager
	var installed_counts: Dictionary = {}
	for placement in run_data.layout:
		if placement == null or placement.config == null:
			continue
		# 与组装场景同一套检查：老档不合法（超出安装上限 / 多格重叠）就退回背包
		if not manager.can_restore_placement(placement, installed_counts):
			run_data.bag.append(placement.config)
			continue
		# 航行场景里模块本来就在跑（默认 logic_enabled = true），不用额外覆盖
		manager.spawn_raft(placement)


## 相机向**船体几何中心**靠拢。用指数插值而不是直接赋值：
## 直接赋值在船加速时会有「画面硬拽」的顿感
##
## ⚠️ 跟的是 `geometry_center` 而不是 `player_ship.global_position`：
## 后者是格点原点，船往一边长出去之后它不在视觉中心，越长越偏
func _follow_ship(delta: float) -> void:
	if not is_instance_valid(player_ship):
		return
	var target := player_ship.geometry_center.global_position
	camera.global_position = camera.global_position.lerp(
		target, clampf(CAMERA_FOLLOW_SPEED * delta, 0.0, 1.0)
	)
	var z := lerpf(camera.zoom.x, _zoom_target, clampf(ZOOM_SMOOTH_SPEED * delta, 0.0, 1.0))
	camera.zoom = Vector2.ONE * z
	_sync_enemy_view_half_size(z)


## 把当前可见视野半幅同步给 EnemyManager：战斗区 = 视野 + 外扩，
## 敌人不会跑到屏幕外太远，也不会因为战斗区太小被挤到玩家脸上
func _sync_enemy_view_half_size(p_zoom: float) -> void:
	if not is_instance_valid(enemy_manager):
		return
	enemy_manager.set_view_half_size(get_viewport_size_for(p_zoom) * 0.5)


## 进组装：**先落盘再切场景**。
## 位置必须在这里写下来——组装场景会把船归零，不存就丢了世界坐标
func _on_assemble_pressed() -> void:
	if _is_victory:
		return
	if _battle_active:
		_flash_button(assemble_button, "战斗中不能组装")
		return
	if _is_choosing_buff:
		return
	save_now()
	request_scene(&"build")


# ---- 据点组装 ----

## 据点交互的总门禁。战斗中**允许**进入（这正是据点与右上角组装按钮的区别：
## 据点会暂停整棵树，敌人和子弹停在原地）；但胜利画面、增益选择、教程对话期间不开。
func can_enter_outpost() -> bool:
	if not _started or _is_victory or _is_choosing_buff:
		return false
	if run_data != null and SaveManager.is_tutorial_mode() and not run_data.tutorial_done:
		return false
	if sandbox != null:
		if sandbox.has_method(&"is_outpost_build_open") and sandbox.is_outpost_build_open():
			return false
		if sandbox.has_method(&"is_tutorial_dialog_open") and sandbox.is_tutorial_dialog_open():
			return false
	return true


## OutpostManager 转发过来的交互请求：先落盘，再让 Sandbox 叠加组装界面。
func request_enter_outpost(p_outpost_id: String) -> void:
	if not can_enter_outpost():
		return
	if sandbox == null or not sandbox.has_method(&"open_outpost_build"):
		return
	save_now()
	var title := OutpostManager.get_outpost_name(p_outpost_id)
	if not bool(sandbox.call(&"open_outpost_build", p_outpost_id, title)):
		_flash_button(assemble_button, "无法进入据点")


## 据点组装关闭后由 Sandbox 调用：**商店/背包已经落盘，但航行中的旧船还是旧布局**。
## 按 run_data.layout 重建非核心模块，保留核心、血量、敌人、世界子弹和船的坐标。
## 整棵树仍处于暂停，最后一步由 Sandbox 解除暂停。
func on_outpost_build_closed() -> void:
	if run_data == null or not is_instance_valid(player_ship):
		return
	var manager := player_ship.raft_manager

	# 立即摘掉旧模块（不能只 queue_free：本帧还要按新布局生成同位置的模块）
	manager.clear_non_core_rafts()

	var installed_counts: Dictionary = {}
	for placement in run_data.layout:
		if placement == null or placement.config == null:
			continue
		if not manager.can_restore_placement(placement, installed_counts):
			if not placement.config.resource_path.contains("/belt_"):
				run_data.bag.append(placement.config)
			continue
		manager.spawn_raft(placement)

	manager.build_links()
	manager.refresh_physics()
	player_ship.geometry_center.position = manager.ship_bounds_center
	# 新加的模块可能把船撑出移动边界，按包围盒一次性推回场内
	player_ship.correct_spawn_inside_bounds()

	# 叠加期间 AudioManager 跟着组装场景的船（满血）。回航行后重新盯住真正的 stats，
	# 否则 BGM 会一直停在满血档，等下一次掉血才恢复。
	AudioManager.watch_health(player_ship.stats)

	if is_instance_valid(camera):
		camera.global_position = player_ship.geometry_center.global_position
		camera.make_current()

	_refresh_status_labels()
	_refresh_boss_label()
	save_now()


## 打开 ESC 暂停菜单。战斗 / 倒计时 / 三选一奖励期间都能打开，
## 只是「进入组装」按钮在这些状态下置灰（真正的切场景仍由 _on_assemble_pressed 把关）
func _open_pause_menu() -> void:
	if _is_victory or not _started:
		return
	if _pause_menu == null or not is_instance_valid(_pause_menu):
		return
	_pause_menu.open(not _battle_active and not _is_choosing_buff)


## 菜单里点「进入组装」：菜单已关闭并解除暂停，走原来那条「先落盘再切场景」的路
func _on_pause_assemble_requested() -> void:
	_on_assemble_pressed()


## 菜单里点「返回主界面」：
## 普通模式先自动落盘，回标题后还能「读取存档」接着玩；
## 教程模式与组装界面的返回口径一致：清掉教程存档并退出教程模式（主存档不碰）
func _on_pause_return_title_requested() -> void:
	if _is_victory:
		return
	save_now()
	if get_tree().paused:
		get_tree().paused = false
	if SaveManager.is_tutorial_mode():
		SaveManager.clear()
		SaveManager.set_tutorial_mode(false)
	AudioManager.set_bgm_override("")
	AudioManager.stop_bgm()
	var error := get_tree().change_scene_to_file(PlayerShip.TITLE_SCENE)
	if error != OK:
		push_error("航行菜单：返回主界面失败（%s），错误码 %d" % [PlayerShip.TITLE_SCENE, error])


## 手动存档按钮
func _on_save_pressed() -> void:
	save_now()
	_refresh_status_labels()
	_flash_button(save_button, "已存档")


## 打开对局内图鉴：暂停战斗，关闭时恢复
func _on_codex_pressed() -> void:
	if _codex_panel == null or _is_victory:
		return
	_codex_paused_tree = not get_tree().paused
	if _codex_paused_tree:
		get_tree().paused = true
	_codex_panel.open()


func _on_codex_closed() -> void:
	if _codex_paused_tree:
		get_tree().paused = false
	_codex_paused_tree = false


# ---- 波间准备 / 三选一增益 ----

## 进波间准备：停掉战斗标记、显示「开始下一波」面板。
## p_offer_buff 为 true 时先弹普通三选一；p_extra_reward 为 true 时在普通选择后再弹“额外奖励”
func _begin_intermission(p_offer_buff: bool, p_extra_reward: bool = false) -> void:
	_battle_active = false
	_cancel_pending_wave()
	_refresh_assemble_button()
	_pending_extra_reward = p_extra_reward
	# 随机奖励装置：波间准备阶段就按当前金币发放下一波的免费刷新，供开打前商店使用
	_grant_random_reward_free_refreshes(_current_wave_number())
	if p_offer_buff:
		_show_buff_choice(false)
	elif _pending_extra_reward:
		_show_buff_choice(true)
	else:
		_show_intermission()


## 取消尚未真正开打的波（倒计时中 / 待刷）：进波间准备时必须调，
## 否则 _tick_countdown() 会继续走完残留帧数并自动 _start_pending_wave()
func _cancel_pending_wave() -> void:
	_countdown_frames = 0
	_countdown_shown = 0
	_pending_wave = null
	_hide_countdown()


## 增益/额外奖励面板。普通池最多叠 3 层；额外池每条仅一次。
func _show_buff_choice(p_extra: bool = false) -> void:
	_buff_choice_is_extra = p_extra
	_hide_intermission()
	var choices: Array[Dictionary]
	if p_extra:
		choices = RunBuffs.roll_extra_choices()
	else:
		choices = RunBuffs.roll_choices()
	if choices.is_empty():
		if not p_extra and _pending_extra_reward:
			_show_buff_choice(true)
			return
		_pending_extra_reward = false
		_is_choosing_buff = false
		_refresh_assemble_button()
		_show_intermission()
		return
	_is_choosing_buff = true
	_refresh_assemble_button()
	_build_buff_ui()
	if _buff_root == null:
		_is_choosing_buff = false
		_refresh_assemble_button()
		_show_intermission()
		return
	if _buff_title_label != null:
		_buff_title_label.text = "选择额外奖励" if p_extra else "选择一项增益"
	if _buff_hint_label != null:
		if p_extra:
			_buff_hint_label.text = "每 5 波额外一次 · 每条奖励只能选一次"
		else:
			_buff_hint_label.text = "每清完一波可选一次，可叠加（最多 3 层）"
	for child in _buff_cards.get_children():
		child.queue_free()
	for entry in choices:
		_buff_cards.add_child(_make_buff_card(entry))
	_buff_root.visible = true
	UiAnim.pop_in(_buff_content)


func _make_buff_card(p_entry: Dictionary) -> Button:
	var buff_id := p_entry["id"] as StringName
	var stacks := RunBuffs.stack_count(buff_id)
	var button := Button.new()
	button.custom_minimum_size = Vector2(250.0, 190.0)
	button.focus_mode = Control.FOCUS_ALL
	button.pressed.connect(_on_buff_chosen.bind(buff_id))
	button.add_theme_stylebox_override("normal", _make_buff_card_style(Color(0.16, 0.20, 0.28, 0.96), Color(0.42, 0.5, 0.62)))
	button.add_theme_stylebox_override("hover", _make_buff_card_style(Color(0.22, 0.29, 0.39, 0.98), Color(0.62, 0.8, 1.0)))
	button.add_theme_stylebox_override("pressed", _make_buff_card_style(Color(0.13, 0.18, 0.25, 0.98), Color(0.62, 0.8, 1.0)))
	button.add_theme_stylebox_override("focus", _make_buff_card_style(Color(0.2, 0.26, 0.35, 0.0), Color(0.62, 0.8, 1.0)))

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(margin)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)

	var name_label := Label.new()
	if RunBuffs.is_extra_reward(buff_id):
		name_label.text = String(p_entry["name"])
	else:
		name_label.text = "%s　（%d / %d 层）" % [String(p_entry["name"]), stacks, RunBuffs.MAX_STACKS]
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 18)
	name_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(name_label)

	var desc_label := Label.new()
	desc_label.text = String(p_entry["desc"])
	desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 13)
	desc_label.add_theme_color_override("font_color", Color(0.86, 0.9, 1.0))
	desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(desc_label)
	return button


func _make_buff_card_style(p_bg: Color, p_border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = p_bg
	style.border_color = p_border
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


## 玩家选定增益：写入 RunData、刷新玩家船属性（护盾/生命上限）、落盘 → 进波间准备
func _on_buff_chosen(p_id: StringName) -> void:
	if not _is_choosing_buff:
		return
	var was_extra := _buff_choice_is_extra
	_is_choosing_buff = false
	RunData.add_buff(p_id)
	if is_instance_valid(player_ship):
		player_ship.apply_buff_stats()
		# 生产速度/攻击冷却等额外奖励会影响已建好的模块节拍
		if player_ship.raft_manager != null:
			for raft in player_ship.raft_manager.get_rafts():
				if raft != null and is_instance_valid(raft):
					raft.refresh_run_buff_timings()
	save_now()
	if _buff_root != null and is_instance_valid(_buff_root):
		_buff_root.visible = false
	_refresh_assemble_button()
	if was_extra:
		_pending_extra_reward = false
		_show_intermission()
	elif _pending_extra_reward:
		_show_buff_choice(true)
	else:
		_show_intermission()


## 懒建三选一增益面板
func _build_buff_ui() -> void:
	if _buff_root != null and is_instance_valid(_buff_root):
		return
	var ui := get_node_or_null(^"UILayer") as CanvasLayer
	if ui == null:
		return

	_buff_root = Control.new()
	_buff_root.name = "BuffChoiceRoot"
	_buff_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_buff_root.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(_buff_root)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.04, 0.07, 0.72)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_buff_root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buff_root.add_child(center)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 16)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)

	_buff_title_label = Label.new()
	_buff_title_label.text = "选择一项增益"
	_buff_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buff_title_label.add_theme_font_size_override("font_size", 30)
	_buff_title_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82))
	_buff_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_buff_title_label)

	_buff_hint_label = Label.new()
	_buff_hint_label.text = "每清完一波可选一次，可叠加（最多 3 层）"
	_buff_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buff_hint_label.add_theme_font_size_override("font_size", 14)
	_buff_hint_label.add_theme_color_override("font_color", Color(0.75, 0.78, 0.9))
	_buff_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_buff_hint_label)

	_buff_cards = HBoxContainer.new()
	_buff_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_buff_cards.add_theme_constant_override("separation", 18)
	_buff_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_buff_cards)
	_buff_content = column

	_buff_root.visible = false


## 懒建波间准备面板（标题 + 提示 + 开始按钮）；开始/挑战按钮走 _on_start_wave_pressed
func _build_intermission_ui() -> void:
	if _intermission_root != null and is_instance_valid(_intermission_root):
		return
	var ui := get_node_or_null(^"UILayer") as CanvasLayer
	if ui == null:
		return

	var center := CenterContainer.new()
	center.name = "IntermissionRoot"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 放在屏幕下方 1/4，避开船体中央区域
	center.offset_top = 220.0
	center.offset_bottom = 220.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(center)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	_intermission_panel = panel

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	_intermission_title = Label.new()
	_intermission_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intermission_title.add_theme_font_size_override("font_size", 26)
	_intermission_title.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	column.add_child(_intermission_title)

	_intermission_hint = Label.new()
	_intermission_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intermission_hint.add_theme_font_size_override("font_size", 14)
	_intermission_hint.add_theme_color_override("font_color", Color(0.85, 0.88, 1.0))
	column.add_child(_intermission_hint)

	_start_wave_button = Button.new()
	_start_wave_button.custom_minimum_size = Vector2(240.0, 44.0)
	_start_wave_button.focus_mode = Control.FOCUS_NONE
	_start_wave_button.pressed.connect(_on_start_wave_pressed)
	column.add_child(_start_wave_button)

	_intermission_root = center
	_intermission_root.visible = false


func _show_intermission() -> void:
	_build_intermission_ui()
	if _intermission_root == null:
		return
	if run_data != null and run_data.endless_mode:
		var next_endless := run_data.endless_wave + 1
		_intermission_title.text = "无尽模式 · 第 %d 波" % next_endless
		_intermission_hint.text = "无尽模式敌人编队数量每波 +20%；可以进组装调整船只（不限时）"
		_start_wave_button.text = "开始无尽第 %d 波" % next_endless
	else:
		var is_boss := current_wave_index >= wave_configs.size()
		_intermission_title.text = "BOSS 奈亚拉托提普 即将来袭" if is_boss \
			else "准备第 %d 波" % (current_wave_index + 1)
		_intermission_hint.text = "可以进组装调整船只（不限时）；准备好后点下面按钮开战"
		_start_wave_button.text = "挑战 BOSS" if is_boss else "开始第 %d 波" % (current_wave_index + 1)
	_intermission_root.visible = true
	UiAnim.pop_in(_intermission_panel)


func _hide_intermission() -> void:
	if _intermission_root != null and is_instance_valid(_intermission_root):
		_intermission_root.visible = false


## 玩家点「开始第 N 波」：把战斗标记置真，关掉准备面板，走正常倒计时开波
func _on_start_wave_pressed() -> void:
	if _battle_active or _is_choosing_buff or _is_victory:
		return
	_hide_intermission()
	_battle_active = true
	_refresh_assemble_button()
	if wave_configs.is_empty():
		return
	if run_data != null and run_data.endless_mode:
		_request_endless_wave()
		return
	if current_wave_index >= wave_configs.size():
		_request_boss_wave()
		return
	_is_boss_wave = false
	_request_wave(wave_configs[current_wave_index])


## 战斗（含倒计时）与增益面板期间禁用组装按钮；两者之间/开战前可用
func _refresh_assemble_button() -> void:
	if is_instance_valid(assemble_button):
		assemble_button.disabled = _battle_active or _is_choosing_buff


## 存档统一入口。进组装、按存档按钮、离开场景、退出游戏都走它
## **只在这里写 core_position / ship_rotation**：位置朝向是「此刻的事实」，
## 散着写会有一处漏掉
func save_now() -> void:
	if run_data == null or not is_instance_valid(player_ship):
		return

	# 已死就别再写回存档。死亡流程已经把档清掉了（这一局作废），
	# 而这时候玩家还停在 YOU DIED 画面上 —— 顺手点窗口 × 就会走到
	# `Sandbox._notification` 的「离开前落盘」，把刚清掉的档又写回去，
	# 表现成「死了但重进游戏船还在」
	if player_ship.stats != null and not player_ship.stats.is_alive():
		return

	_save_layout()

	# 核心的世界位置 = 节点原点 + 核心局部位移（按当前朝向旋转）
	# ⚠️ 两处都不能省：只取 `global_position` 是格子原点，不是核心；
	# 省掉 `.rotated(rotation)` 则船一转位置就存错
	var core_local := player_ship.raft_manager.get_core_center()
	run_data.core_position = player_ship.global_position + core_local.rotated(player_ship.rotation)
	run_data.ship_rotation = player_ship.rotation

	SaveManager.write(run_data.to_dict())


## 把场上木筏写回 run_data.layout
## 走 get_rafts()：多格模块在 grid 里占多格，用 grid.values() 会重复写同一条
func _save_layout() -> void:
	if run_data == null or not is_instance_valid(player_ship):
		return
	run_data.layout.clear()
	for raft in player_ship.raft_manager.get_rafts():
		if not is_instance_valid(raft) or raft.config == null:
			continue
		# 核心由 initial_layout 生成，不进存档
		# 判 is_core：聚能/弹射也定时输出，但它们必须能存进 layout
		if raft.config.is_core:
			continue
		var placement := RaftPlacement.new()
		placement.cell = raft.cell
		placement.raft_rot = raft.raft_rot
		placement.config = raft.config
		run_data.layout.append(placement)


## 统一开关所有主动输出模块的产出（核心 + 聚能 + 弹射这类定时模块）
## 用 get_tickers() 而不是 get_cores()：聚能/弹射不是核心，但它们也会自己发弹
func set_all_cores_firing(p_is_firing: bool) -> void:
	for ticker in player_ship.raft_manager.get_tickers():
		ticker.is_firing = p_is_firing


# ---- 几何：世界矩形 ----

## 航行时整屏都是视野
func get_play_area_screen_rect() -> Rect2:
	return Rect2(Vector2.ZERO, get_viewport_size_for(1.0))


## 地图在世界坐标里的矩形。**这是唯一的权威**
## 覆写基类：基类从 PlayArea 屏幕矩形反算，那套是「单屏」时代的东西，
## 世界里地图比屏幕大，只能由尺寸直接给出
func get_play_area_world_rect() -> Rect2:
	var size := Vector2(WORLD_CELLS) * Raft.CELL_SIZE
	return Rect2(-size * 0.5, size)


## 船能开到哪。四周收紧 play_area_margin，船不会贴着墙卡住
func get_play_bounds() -> Rect2:
	return get_play_area_world_rect().grow(-play_area_margin)


## 这一格是否在地图内。覆写基类：基类的判据是「屏幕游玩区」，
## 相机一跟船走，屏幕坐标与地图就不再有固定关系
func is_inside_play_area(p_cell: Vector2i) -> bool:
	var rect := get_play_area_world_rect()
	var center := Vector2(p_cell) * Raft.CELL_SIZE
	var half := Raft.CELL_SIZE * 0.5
	return (
		center.x - half >= rect.position.x
		and center.x + half <= rect.end.x
		and center.y - half >= rect.position.y
		and center.y + half <= rect.end.y
	)


## 按钮文字临时改一下再改回来。用 await 的计时器，不强依赖进程存活
func _flash_button(p_button: Button, p_text: String) -> void:
	if not is_instance_valid(p_button):
		return
	var original := p_button.get_meta(&"original_text", "") as String
	if original.is_empty():
		original = p_button.text
		p_button.set_meta(&"original_text", original)
	p_button.text = p_text
	await get_tree().create_timer(0.9).timeout
	if is_instance_valid(p_button):
		p_button.text = original
