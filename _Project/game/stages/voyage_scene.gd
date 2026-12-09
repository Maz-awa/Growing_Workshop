extends StageScene
## 航行场景：自由世界，船有世界位置与旋转，相机跟随
##
## **没有关卡制**：不刷怪、不计时、不发奖励、不切回组装。
## 敌人代码全部还在，已移到工程内的 `停用文件/` 目录
## （`ship/enemy_ship/`、`game/states/`、`game/waves/`、`game/data/`）。
## ⚠️ **只是「没有场景挂载它」，不是「被引擎屏蔽」**：那些脚本照常编译、
## `class_name` 已全局注册、`load()` 正常，接力时直接调即可，不必先挪文件。
## 代价是本目录若出语法错，整个项目的脚本加载都会失败。
## 接回来：在这里加一个 `EnemyManager` 节点 + `start_wave()`，其余不用动。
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
## 相机跟随时每秒向目标位置靠拢的比例。1.0 = 硬跟（船永远在正中）
## 给一点缓动，船加速时画面不会硬拽，但也不能太小——
## 太小会让船甩出画面，而玩家会以为是自己操作失误
const CAMERA_FOLLOW_SPEED: float = 8.0

## 参照物间距，单位格。10 格 = 160px，航行缩放 1.6 下屏幕上约 100px
const LANDMARK_STEP_CELLS: int = 10
## 参照物贴图。项目里目前只有 icon.svg 一张图，先用它
const LANDMARK_TEXTURE := preload("res://_Project/Arts/icon.svg")
const LANDMARK_SCALE: float = 2.2
## 循环使用的颜色，靠颜色区分「第几圈」
## **固定颜色、固定位置、无随机**：随机地形每次都不同，那就不是参照物而是噪音
const LANDMARK_COLORS: Array[Color] = [
	Color(0.35, 0.75, 1.0, 0.35),
	Color(0.45, 0.95, 0.65, 0.35),
	Color(1.0, 0.85, 0.35, 0.35),
	Color(0.95, 0.5, 0.85, 0.35),
]

var _started: bool = false
## 地图参照物，只为「只建一次」这个判据存在
var _landmarks: Array[Sprite2D] = []

@onready var player_ship: PlayerShip = %PlayerShip
@onready var camera: Camera2D = %Camera2D
@onready var bounds: Bounds = %Bounds
## 通用碰撞解算器。**必须比 PlayerShip / PhysBox 晚跑**，
## 顺序由场景里的 process_physics_priority = 100 保证，不是靠节点顺序
@onready var physics_world: PhysicsWorld = %PhysicsWorld
## 场上的可撞方块。想加第二块就在场景里复制这个节点
@onready var phys_box: PhysBox = %PhysBox
@onready var assemble_button: Button = %AssembleButton
@onready var save_button: Button = %SaveButton
@onready var status_label: Label = %StatusLabel
@onready var gold_label: Label = %GoldLabel


func _ready() -> void:
	assemble_button.pressed.connect(_on_assemble_pressed)
	save_button.pressed.connect(_on_save_pressed)


func get_camera() -> Camera2D:
	return camera if is_instance_valid(camera) else null


## 进场初始化放在第一帧：PlayerShip 要先把自己建好（含核心木筏）
func _physics_process(delta: float) -> void:
	if not _started:
		_started = true
		_start()
		return

	# Tab / Esc 都能进组装。航行没有侧栏按钮以外的键盘入口时，
	# 鼠标在船区时够不着按钮
	if Input.is_action_just_pressed(&"ui_cancel"):
		_on_assemble_pressed()
		return

	_follow_ship(delta)
	_refresh_status_labels()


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


func _start() -> void:
	player_ship.clear_all_bullets()
	player_ship.is_movement_enabled = true
	player_ship.move_bounds = get_play_bounds()
	# 本场景船是自由的：位置与旋转都由物理积分决定。
	# **朝向从存档恢复**：不恢复的话读档后船永远朝上，
	# 而位置是按「旋转后的核心位置」算的，两者不一致会让船整体偏出去
	player_ship.rotation = run_data.ship_rotation if run_data != null else 0.0
	player_ship.velocity = Vector2.ZERO
	player_ship.angular_velocity = 0.0

	_restore_layout()

	# 键位必须在木筏全部摆好之后灌，调早了实例还不存在，一格都灌不上
	if run_data != null:
		ThrusterKeyPanel.apply_saved_keys(player_ship.raft_manager, run_data.thruster_keys)
		ThrusterKeyPanel.refresh_marks_impl(player_ship.raft_manager)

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

	# 核心开局就发射。没有关卡也就没有「开战」这一刻，
	# 玩家摆好船就该看到弹药在动
	set_all_cores_firing(true)

	camera.zoom = Vector2.ONE * VOYAGE_ZOOM
	camera.global_position = player_ship.geometry_center.global_position

	_build_landmarks()

	_refresh_status_labels()

	# **进场落盘一次**：位置、朝向、布局此刻都已就位，存下来的是「刚进场的事实」。
	# 这是崩溃 / 强杀场景下唯一留存的进度——那种退出拿不到
	# NOTIFICATION_WM_CLOSE_REQUEST，Sandbox 也就没机会调 save_now()
	# ⚠️ 必须放在最后：前面任何一个字段没就位，存下去的就是半成品
	save_now()

	print("[航行] 进入自由航行，地图 %d×%d 格" % [WORLD_CELLS.x, WORLD_CELLS.y])


## 按固定格子网格摆一圈参照物贴图。空地上开船，没有参照物就感觉不到在动
##
## ⚠️ **挂在 World 根下、PlayerShip 之外**：挂在船下会跟着船一起动，
## 参照物本身变成静止，等于没有
## ⚠️ **不给 CollisionShape2D、不换成 Area2D**：Sprite2D 不参与物理，
## 换成 Area2D 会让子弹被一片看不见的东西挡住
func _build_landmarks() -> void:
	if not _landmarks.is_empty():
		return

	var half := WORLD_CELLS / 2
	var gx := -half.x
	while gx <= half.x:
		var gy := -half.y
		while gy <= half.y:
			# 开局视野里不放，免得盖住核心与推进器
			if absi(gx) <= LANDMARK_STEP_CELLS and absi(gy) <= LANDMARK_STEP_CELLS:
				gy += LANDMARK_STEP_CELLS
				continue

			var sprite := Sprite2D.new()
			sprite.texture = LANDMARK_TEXTURE
			sprite.scale = Vector2.ONE * LANDMARK_SCALE
			var ring := (absi(gx) / LANDMARK_STEP_CELLS + absi(gy) / LANDMARK_STEP_CELLS)
			sprite.modulate = LANDMARK_COLORS[ring % LANDMARK_COLORS.size()]
			# 世界坐标：格坐标 × 16。放在 PlayerShip 之外，不随船移动
			sprite.position = Vector2(gx, gy) * Raft.CELL_SIZE
			# 压在船与墙下面，不当视觉主体
			sprite.z_index = -10
			add_child(sprite)
			_landmarks.append(sprite)
			gy += LANDMARK_STEP_CELLS
		gx += LANDMARK_STEP_CELLS


## 按 run_data.layout 把玩家木筏摆回来，核心由 initial_layout 生成
func _restore_layout() -> void:
	if run_data == null:
		return
	var manager := player_ship.raft_manager
	for placement in run_data.layout:
		if placement == null or placement.config == null:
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


## 进组装：**先落盘再切场景**。
## 位置必须在这里写下来——组装场景会把船归零，不存就丢了世界坐标
func _on_assemble_pressed() -> void:
	save_now()
	request_scene(&"build")


## 手动存档按钮
func _on_save_pressed() -> void:
	save_now()
	_refresh_status_labels()
	_flash_button(save_button, "已存档")


## 存档统一入口。进组装、按存档按钮、离开场景、退出游戏都走它
## **只在这里写 core_position / ship_rotation**：位置朝向是「此刻的事实」，
## 散着写会有一处漏掉
func save_now() -> void:
	if run_data == null or not is_instance_valid(player_ship):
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