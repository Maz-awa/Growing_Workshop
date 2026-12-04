class_name Sandbox
extends Node2D
## 原型沙盒，负责创建阶段状态机并给状态提供船体引用

## 黑屏过场的单程时长，秒
const TRANSITION_TIME: float = 1.2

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

## 拼船阶段的鼠标格子预览
var preview_cell: Vector2i = Vector2i.ZERO
var is_preview_visible: bool = false

var _is_transitioning := false

@onready var player_ship: PlayerShip = $PlayerShip
@onready var raft_manager: RaftManager = $PlayerShip/RaftManager
@onready var enemy_manager: EnemyManager = $EnemyManager
@onready var camera: Camera2D = $Camera2D
@onready var fade_rect: ColorRect = $FadeLayer/FadeRect
@onready var ui_panel: ColorRect = $UILayer/UIPanel


func _ready() -> void:
	ui_panel.anchor_left = _get_play_area_screen_ratio()
	player_ship.move_bounds = get_play_bounds()
	player_ship.bullet_manager.despawn_bounds = get_battle_view_bounds()
	enemy_manager.despawn_bounds = get_battle_view_bounds()

	phase_machine = _create_phase_machine()


func _physics_process(delta: float) -> void:
	if phase_machine != null:
		phase_machine.physics_update(delta)


func _draw() -> void:
	if not is_preview_visible:
		return

	var half := Raft.CELL_SIZE * 0.5
	var center := Vector2(preview_cell) * Raft.CELL_SIZE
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


## 游玩区在屏幕宽度上占的比例，用作 UI 面板的左锚点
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


func _create_phase_machine() -> GameStateMachine:
	var machine := GameStateMachine.new()
	machine.sandbox = self

	machine.register_states_from_dir()
	machine.on_enter()

	if machine.initial_state_key != &"":
		machine.change_state_by_key(machine.initial_state_key)

	return machine
