class_name Sandbox
extends Node2D
## 原型沙盒，负责创建阶段状态机并给状态提供船体引用

## 拼船候选被点击时发出，参数是候选下标
signal candidate_selected(index: int)

## 黑屏过场的单程时长，秒
const TRANSITION_TIME: float = 1.2
## 随机池扫描目录，只放非核心的木筏配置
const RAFT_CONFIG_DIR := "res://_Project/raft/rafts"
## 波次配置扫描目录，只认 wave_数字 这种命名的文件
const WAVE_CONFIG_DIR := "res://_Project/game/waves"
## 拼船预览用的木筏场景
const PREVIEW_RAFT_SCENE := preload("res://_Project/raft/raft.tscn")
## 右侧候选条的高度
const CANDIDATE_BAR_HEIGHT: float = 100.0
## 右侧玩家血量条的高度
const HP_BAR_HEIGHT: float = 24.0
## 单根条的厚度
const BAR_HEIGHT: float = 10.0
## 护盾条与本体条之间的间距
const BAR_GAP: float = 4.0

## 游玩区宽高比（宽 / 高），高度取满视口，宽度由它算出
@export_range(0.3, 2.0, 0.01) var play_area_aspect: float = 0.9
## 游玩区四边各自向内收的像素
@export var play_area_margin: float = 48.0
## 战斗阶段的相机缩放，位置由它和宽高比自动算出
@export var battle_camera_zoom: float = 1.0
## 战斗时 (0,0) 距离游玩区底边的像素，玩家在下方迎击
@export var battle_player_bottom_offset: float = 80.0
## 拼船阶段的相机缩放
@export var build_camera_zoom: float = 4.0

var phase_machine: GameStateMachine
## 从 RAFT_CONFIG_DIR 扫出来的全部木筏配置，拼船随机池从这里抽
var raft_configs: Array[RaftConfig] = []
## 从 WAVE_CONFIG_DIR 扫出来的波次配置，按文件名末尾数字升序
var wave_configs: Array[EnemyWaveConfig] = []
## 下一波要用的下标，波次全部打完后回绕到 0
var current_wave_index: int = 0

## 拼船阶段的鼠标格子预览
var preview_cell: Vector2i = Vector2i.ZERO
var is_preview_visible: bool = false
## 拼船预览用的木筏实例，和真实木筏共用同一套显示逻辑
var preview_raft: Raft

var _is_transitioning := false

@onready var player_ship: PlayerShip = %PlayerShip
@onready var raft_manager: RaftManager = %PlayerShip.raft_manager
@onready var enemy_manager: EnemyManager = %EnemyManager
@onready var camera: Camera2D = $Camera2D
@onready var fade_rect: ColorRect = $FadeLayer/FadeRect
@onready var ui_sprite: Sprite2D = $UILayer/UISprite
@onready var candidate_bar: HBoxContainer = $UILayer/CandidateBar
@onready var test_fire_button: Button = $UILayer/TestFireButton
@onready var health_bar: Control = $UILayer/HealthBar
@onready var shield_bar: ColorRect = $UILayer/HealthBar/ShieldBar
@onready var body_bar: ColorRect = $UILayer/HealthBar/BodyBar


func _ready() -> void:
	_load_raft_configs()
	_load_wave_configs()
	_update_ui_layout()
	
	test_fire_button.toggled.connect(_on_test_fire_toggled)
	
	if is_instance_valid(player_ship):
		player_ship.stats.hp_changed.connect(_on_player_hp_changed)
		player_ship.stats.shield_changed.connect(_on_player_shield_changed)
		
	player_ship.move_bounds = get_play_bounds()
	player_ship.bullet_manager.despawn_bounds = get_battle_view_bounds()
	enemy_manager.despawn_bounds = get_battle_view_bounds()
	enemy_manager.play_bounds = get_play_bounds()
	
	phase_machine = _create_phase_machine()
	
	
func _physics_process(delta: float) -> void:
	if phase_machine != null:
		phase_machine.physics_update(delta)
		
		
func _draw() -> void:
	if not is_preview_visible:
		return
		
	var center := Vector2(preview_cell) * Raft.CELL_SIZE
	var half := Raft.CELL_SIZE * 0.5
	var rect := Rect2(center - Vector2(half, half), Vector2(Raft.CELL_SIZE, Raft.CELL_SIZE))
	
	draw_rect(rect, Color(1.0, 1.0, 1.0, 0.15))
	draw_rect(rect, Color(1.0, 1.0, 1.0, 0.8), false, 1.5)
	
	
## 世界坐标转格子坐标
func world_to_cell(p_position: Vector2) -> Vector2i:
	return Vector2i(
		roundi(p_position.x / Raft.CELL_SIZE),
		roundi(p_position.y / Raft.CELL_SIZE)
	)
	
	
## 游玩区在世界坐标里的矩形
## 高度吃满视口高度，宽度 = 高度 × play_area_aspect，四边再各内收 play_area_margin 像素
func get_play_bounds() -> Rect2:
	var viewport_world := _get_viewport_size_for(battle_camera_zoom)
	var camera_position := _get_camera_position_for(battle_camera_zoom, battle_player_bottom_offset)
	var full_min := camera_position - viewport_world * 0.5
	
	var play_height := viewport_world.y
	var play_width := play_height * play_area_aspect
	var full_rect := Rect2(full_min, Vector2(play_width, play_height))
	
	var margin := Vector2(play_area_margin, play_area_margin)
	var inner_size := Vector2(
		maxf(full_rect.size.x - play_area_margin * 2.0, 0.0),
		maxf(full_rect.size.y - play_area_margin * 2.0, 0.0)
	)
	
	return Rect2(full_rect.position + margin, inner_size)
	
	
## 战斗相机的完整可见区域，子弹飞出这里就销毁
func get_battle_view_bounds() -> Rect2:
	var viewport_world := _get_viewport_size_for(battle_camera_zoom)
	var camera_position := _get_camera_position_for(battle_camera_zoom, battle_player_bottom_offset)
	return Rect2(camera_position - viewport_world * 0.5, viewport_world)
	
	
## 统一开关所有核心的发射
func set_all_cores_firing(p_is_firing: bool) -> void:
	for core in raft_manager.get_cores():
		core.is_firing = p_is_firing
		
		
## 拼船阶段显示试发射开关
func show_test_fire_switch() -> void:
	test_fire_button.visible = true
	
	
## 隐藏试发射开关，并把它复位成关闭（不清场上已有的子弹）
func hide_test_fire_switch() -> void:
	test_fire_button.visible = false
	test_fire_button.button_pressed = false
	
	
## 试发射开关被点击：亮着就让核心照常发弹，熄灭只停发不清理子弹
func _on_test_fire_toggled(p_is_pressed: bool) -> void:
	set_all_cores_firing(p_is_pressed)
	
	
## 战斗阶段显示玩家血量条
func show_health_bar() -> void:
	health_bar.visible = true
	_refresh_player_health()
	
	
## 离开战斗阶段隐藏
func hide_health_bar() -> void:
	health_bar.visible = false
	
	
func _on_player_hp_changed(_current: float, _maximum: float) -> void:
	_refresh_player_health()
	
	
func _on_player_shield_changed(_current: float, _maximum: float) -> void:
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
	
	
## 切到战斗阶段的相机
func apply_battle_camera() -> void:
	_set_camera(battle_camera_zoom, battle_player_bottom_offset)
	
	
## 切到拼船阶段的相机，船居中
func apply_build_camera() -> void:
	var center_offset := _get_viewport_size_for(build_camera_zoom).y * 0.5
	_set_camera(build_camera_zoom, center_offset)
	
	
## 带黑屏过场的阶段切换
## 淡入 → 切阶段（相机和船位在这期间变化）→ 淡出
func change_phase_with_transition(p_key: StringName) -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	
	var tween_in := create_tween()
	tween_in.tween_property(fade_rect, "color:a", 1.0, TRANSITION_TIME)
	await tween_in.finished
	
	phase_machine.change_state_by_key(p_key)
	
	var tween_out := create_tween()
	tween_out.tween_property(fade_rect, "color:a", 0.0, TRANSITION_TIME)
	await tween_out.finished
	
	_is_transitioning = false
	
	
## 更新拼船预览：格子、选中木筏、朝向
## UI 相关逻辑都收在 Sandbox 里，阶段状态只管调
## 预览直接用实例化的木筏，和正式摆放共享贴图、通道、箭头那套显示逻辑
func set_build_preview(p_cell: Vector2i, p_config: RaftConfig, p_rot: int) -> void:
	preview_cell = p_cell
	
	if p_config == null:
		if preview_raft != null:
			preview_raft.visible = false
		queue_redraw()
		return
		
	if preview_raft == null:
		preview_raft = PREVIEW_RAFT_SCENE.instantiate() as Raft
		preview_raft.set_physics_process(false)
		preview_raft.modulate = Color(1.0, 1.0, 1.0, 0.5)
		preview_raft.z_index = 5
		add_child(preview_raft)
		
	preview_raft.visible = true
	preview_raft.apply_config(p_config)
	preview_raft.cell = p_cell
	preview_raft.position = Vector2(p_cell) * Raft.CELL_SIZE
	preview_raft.raft_rot = p_rot
	
	queue_redraw()
	
	
## 刷新右侧候选条，p_configs 为空时隐藏
func show_candidates(p_configs: Array[RaftConfig], p_selected: int) -> void:
	for child in candidate_bar.get_children():
		candidate_bar.remove_child(child)
		child.queue_free()
		
	candidate_bar.visible = not p_configs.is_empty()
	
	for i in p_configs.size():
		var config := p_configs[i]
		var button := Button.new()
		button.custom_minimum_size = Vector2(96.0, 96.0)
		button.toggle_mode = true
		button.button_pressed = (i == p_selected)
		button.text = "%d %s" % [i + 1, config.display_name]
		button.icon = config.texture if config.texture != null else Raft.DEFAULT_TEXTURE
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.pressed.connect(_on_candidate_button_pressed.bind(i))
		candidate_bar.add_child(button)
		
		
## 隐藏拼船预览，阶段切走时调
func hide_build_preview() -> void:
	if preview_raft != null:
		preview_raft.visible = false
		
	is_preview_visible = false
	queue_redraw()
	
	
## 隐藏候选条
func hide_candidates() -> void:
	candidate_bar.visible = false
	
	for child in candidate_bar.get_children():
		candidate_bar.remove_child(child)
		child.queue_free()
		
		
## (0,0) 距游玩区底边 p_bottom_offset 像素时的相机位置
## 游玩区从屏幕左边开始，所以相机 x 是「视口世界宽 - 游玩区宽」的一半
func _get_camera_position_for(p_zoom: float, p_bottom_offset: float) -> Vector2:
	var viewport_world := _get_viewport_size_for(p_zoom)
	var play_width := viewport_world.y * play_area_aspect
	return Vector2(
		(viewport_world.x - play_width) * 0.5,
		p_bottom_offset - viewport_world.y * 0.5
	)
	
	
func _set_camera(p_zoom: float, p_bottom_offset: float) -> void:
	camera.zoom = Vector2.ONE * p_zoom
	camera.global_position = _get_camera_position_for(p_zoom, p_bottom_offset)
	
	
## 游玩区在屏幕宽度上占的比例
func _get_play_area_screen_ratio() -> float:
	var viewport_width := float(ProjectSettings.get_setting("display/window/size/viewport_width", 1152))
	if is_zero_approx(viewport_width):
		return 0.5
		
	var play_width := float(ProjectSettings.get_setting("display/window/size/viewport_height", 648)) * play_area_aspect
	return clampf(play_width / viewport_width, 0.0, 1.0)
	
	
## 视口在世界坐标下的尺寸，已考虑指定缩放
## 视口尺寸取 project.godot 的配置值，headless 下 get_viewport_rect() 不可靠
func _get_viewport_size_for(p_zoom: float) -> Vector2:
	return Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	) / maxf(p_zoom, 0.01)
	
	
## 按右侧区域的尺寸摆好 UI 背景和候选条
func _update_ui_layout() -> void:
	var viewport_width := float(ProjectSettings.get_setting("display/window/size/viewport_width", 1152))
	var viewport_height := float(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	var play_width := viewport_height * play_area_aspect
	var ui_width := maxf(viewport_width - play_width, 0.0)
	
	ui_sprite.position = Vector2(play_width + ui_width * 0.5, viewport_height * 0.5)
	if ui_sprite.texture != null:
		var texture_size := ui_sprite.texture.get_size()
		if texture_size.x > 0.0 and texture_size.y > 0.0:
			ui_sprite.scale = Vector2(ui_width / texture_size.x, viewport_height / texture_size.y)
			
	candidate_bar.position = Vector2(play_width + 12.0, viewport_height - CANDIDATE_BAR_HEIGHT - 12.0)
	candidate_bar.size = Vector2(maxf(ui_width - 24.0, 0.0), CANDIDATE_BAR_HEIGHT)
	
	test_fire_button.position = Vector2(play_width + 12.0, 12.0)
	test_fire_button.size = Vector2(maxf(ui_width - 24.0, 0.0), 40.0)
	
	# 玩家血量条放在试发射按钮下面，护盾在上、本体在下
	health_bar.position = Vector2(play_width + 12.0, 64.0)
	health_bar.size = Vector2(maxf(ui_width - 24.0, 0.0), HP_BAR_HEIGHT)
	
	shield_bar.position = Vector2(0.0, 0.0)
	body_bar.position = Vector2(0.0, BAR_HEIGHT + BAR_GAP)
	_refresh_player_health()
	
	
## 递归扫描 RAFT_CONFIG_DIR，收集所有非核心的木筏配置进随机池
func _load_raft_configs() -> void:
	raft_configs.clear()
	_scan_raft_configs(RAFT_CONFIG_DIR)
	
	
## 递归扫目录，加载 RaftConfig，排除 is_core 的核心木筏
func _scan_raft_configs(p_dir_path: String) -> void:
	var dir := DirAccess.open(p_dir_path)
	if dir == null:
		push_warning("打不开木筏配置目录: %s" % p_dir_path)
		return
		
	dir.list_dir_begin()
	var file_name := dir.get_next()
	
	while file_name != "":
		if dir.current_is_dir():
			if not file_name.begins_with("."):
				_scan_raft_configs(p_dir_path.path_join(file_name))
		elif file_name.ends_with(".tres"):
			var config := load(p_dir_path.path_join(file_name)) as RaftConfig
			if config != null and not config.is_core:
				raft_configs.append(config)
				
		file_name = dir.get_next()
		
	dir.list_dir_end()
	
	
## 扫描 WAVE_CONFIG_DIR，只收 wave_数字.tres，并按末尾数字升序排好
func _load_wave_configs() -> void:
	wave_configs.clear()
	
	var dir := DirAccess.open(WAVE_CONFIG_DIR)
	if dir == null:
		push_warning("打不开波次配置目录: %s" % WAVE_CONFIG_DIR)
		return
		
	# 编号 -> 配置，最后按编号排序再铺进数组
	var ordered: Dictionary = {}
	
	for file_name in dir.get_files():
		if not file_name.ends_with(".tres"):
			continue
			
		# 只认 wave_数字 这种命名，其它文件一律忽略
		var base_name := file_name.get_basename()
		if not base_name.begins_with("wave_"):
			continue
			
		var number_text := base_name.substr(5)
		if not number_text.is_valid_int():
			continue
			
		var config := load(WAVE_CONFIG_DIR.path_join(file_name)) as EnemyWaveConfig
		if config == null:
			push_warning("波次配置文件不是 EnemyWaveConfig：%s" % file_name)
			continue
			
		var number := int(number_text)
		if ordered.has(number):
			push_warning("波次编号重复，后者覆盖前者：wave_%d" % number)
		ordered[number] = config
		
	var numbers := ordered.keys()
	numbers.sort()
	for number in numbers:
		wave_configs.append(ordered[number])
		
		
func _on_candidate_button_pressed(p_index: int) -> void:
	candidate_selected.emit(p_index)
	
	
func _create_phase_machine() -> GameStateMachine:
	var machine := GameStateMachine.new()
	machine.sandbox = self
	# 阶段机的子状态在这里显式配置，状态机基类不再扫目录
	machine.state_scripts = [
		preload("res://_Project/game/game_states/battle_state.gd"),
		preload("res://_Project/game/game_states/build_state.gd"),
	]
	
	machine.on_enter()
	
	return machine
