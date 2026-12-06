extends StageScene
## 试运行阶段：只验证船的发射表现，不改任何数据
## 不显示候选条、不接受放置输入、不写存档

## 返回按钮在右侧 UI 侧栏里的高度
const BACK_BUTTON_HEIGHT: float = 40.0
## 两个按钮之间的间距
const BUTTON_GAP: float = 8.0
## 相机四周额外留的余量，单位格，让船不会贴着屏幕边
const VIEW_PADDING_CELLS: float = 1.0
## 缩放下限：船撑满视野时最多拉远到这里
const ZOOM_MIN: float = 1.0
## 缩放上限：船很小时最多放大到这里，再大就看不出整条船了
const ZOOM_MAX: float = 8.0

var _started: bool = false

@onready var player_ship: PlayerShip = %PlayerShip
@onready var camera: Camera2D = %Camera2D
@onready var test_fire_button: Button = %TestFireButton
@onready var back_button: Button = %BackButton
@onready var info_panel: VBoxContainer = %InfoPanel
@onready var bounds: Bounds = %Bounds


func _ready() -> void:
	_layout_ui()
	test_fire_button.toggled.connect(_on_test_fire_toggled)
	back_button.pressed.connect(_on_back_pressed)
	
	
func get_camera() -> Camera2D:
	return camera if is_instance_valid(camera) else null
	
	
## 进场初始化放在第一帧：PlayerShip 要先把自己建好（含核心木筏）
## 少了这一段 _start() 永远不会被调用：船只有核心、没有玩家摆的模块，
## 相机不居中、墙不生成、出界矩形是默认值
func _physics_process(_delta: float) -> void:
	if _started:
		return
	_started = true
	_start()
	
	
func _start() -> void:
	player_ship.clear_all_bullets()
	player_ship.reset_to_origin()
	player_ship.is_movement_enabled = false
	
	_restore_layout()
	
	_fit_test_run_camera()
	player_ship.raft_manager.build_links()
	_build_bounds()
	
	# 默认不发弹，由按钮决定
	test_fire_button.button_pressed = false
	set_all_cores_firing(false)
	print("[阶段] 进入试运行")
	
	
## 按 run_data.layout 把玩家木筏摆回来，核心由 initial_layout 生成
func _restore_layout() -> void:
	if run_data == null:
		return
		
	var manager := player_ship.raft_manager
	for placement in run_data.layout:
		if placement == null or placement.config == null:
			continue
		manager.spawn_raft(placement)
		
		
## 统一开关所有核心的发射
func set_all_cores_firing(p_is_firing: bool) -> void:
	for core in player_ship.raft_manager.get_cores():
		core.is_firing = p_is_firing
		
		
## 按船体包围盒算一个刚好装得下的缩放，把整条船摆进游玩区中央
## 固定倍率做不到「不管船多大多小都看得清」：船小的时候画面空旷、
## 模块之间的传递看不清；船大的时候又会出画。所以按包围盒自适应
## 定位走 get_camera_position_for_center()——游玩区由场景节点定义，
## 节点拖到哪船就居中到哪，不用各场景自己算偏移
func _fit_test_run_camera() -> void:
	var camera := get_camera()
	if camera == null:
		return
		
	var rect := _get_ship_bounds()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
		
	var view := get_play_view_size()
	var padding := VIEW_PADDING_CELLS * Raft.CELL_SIZE * 2.0
	var content := rect.size + Vector2(padding, padding)
	
	var fit_zoom := minf(view.x / maxf(content.x, 0.01), view.y / maxf(content.y, 0.01))
	fit_zoom = clampf(fit_zoom, ZOOM_MIN, ZOOM_MAX)
	
	camera.zoom = Vector2.ONE * fit_zoom
	camera.global_position = get_camera_position_for_center(fit_zoom, rect.get_center())
	
	
## 场上所有木筏的世界包围盒，核心永远在所以至少有一格
func _get_ship_bounds() -> Rect2:
	var cells: Array = player_ship.raft_manager.grid.keys()
	if cells.is_empty():
		return Rect2(Vector2.ZERO, Vector2.ZERO)
		
	var min_cell: Vector2i = cells[0]
	var max_cell: Vector2i = cells[0]
	for cell in cells:
		# grid 的 key 从 Dictionary 取出，类型推不出来，必须写显式类型
		var c: Vector2i = cell
		min_cell = Vector2i(mini(min_cell.x, c.x), mini(min_cell.y, c.y))
		max_cell = Vector2i(maxi(max_cell.x, c.x), maxi(max_cell.y, c.y))
		
	var half := Raft.CELL_SIZE * 0.5
	var top_left := Vector2(min_cell) * Raft.CELL_SIZE - Vector2(half, half)
	var bottom_right := Vector2(max_cell) * Raft.CELL_SIZE + Vector2(half, half)
	return Rect2(top_left, bottom_right - top_left)
		
		
## 四面碰撞墙：试运行就是拿来看弹射表现的，没有墙等于弹射根本测不了
## 内表面贴游玩区，出界矩形比墙更大，保证子弹先撞墙再谈出界
func _build_bounds() -> void:
	var play_rect := get_play_area_world_rect()
	bounds.build(play_rect)
	player_ship.bullet_manager.despawn_bounds = get_bullet_despawn_bounds(Bounds.THICKNESS * 2.0)
	
	
func _on_test_fire_toggled(p_is_pressed: bool) -> void:
	if p_is_pressed:
		player_ship.raft_manager.build_links()
	set_all_cores_firing(p_is_pressed)
	
	
## 返回组装界面，不写存档——试运行从不改数据
func _on_back_pressed() -> void:
	finish_phase(&"build")
	
	
## 试发射按钮与返回按钮摆在右侧 UI 侧栏顶部，下方留给信息面板
func _layout_ui() -> void:
	var viewport_height := get_viewport_size_for(1.0).y
	var ui_left := get_ui_panel_left()
	var ui_width := get_ui_panel_width()
	var button_width := maxf(ui_width - 24.0, 0.0)
	
	test_fire_button.position = Vector2(ui_left + 12.0, 12.0)
	test_fire_button.size = Vector2(button_width, BACK_BUTTON_HEIGHT)
	
	back_button.position = Vector2(ui_left + 12.0, 12.0 + BACK_BUTTON_HEIGHT + BUTTON_GAP)
	back_button.size = Vector2(button_width, BACK_BUTTON_HEIGHT)
	
	# 信息面板吃掉两个按钮以下的全部高度
	var panel_top := back_button.position.y + BACK_BUTTON_HEIGHT + BUTTON_GAP
	info_panel.position = Vector2(ui_left + 12.0, panel_top)
	info_panel.size = Vector2(button_width, maxf(viewport_height - panel_top - 12.0, 0.0))