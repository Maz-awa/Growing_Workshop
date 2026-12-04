class_name Sandbox
extends Node2D
## 原型沙盒，负责创建阶段状态机并给状态提供船体引用

## 黑屏过场的单程时长，秒
const TRANSITION_TIME: float = 1.2

## 游玩区占视口宽度的比例，右侧剩下的部分留给 UI
@export_range(0.3, 0.9, 0.01) var play_area_ratio: float = 0.6
## 游玩区左、上、下三边向内收的像素，避免贴着屏幕边缘
@export var play_area_margin: float = 48.0
## 战斗阶段的相机参数
@export var battle_camera_position: Vector2 = Vector2(377.0, -200.0)
@export var battle_camera_zoom: Vector2 = Vector2(1.0, 1.0)
## 拼船阶段的相机参数
@export var build_camera_position: Vector2 = Vector2(150.0, 0.0)
@export var build_camera_zoom: Vector2 = Vector2(2.0, 2.0)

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
	ui_panel.anchor_left = play_area_ratio
	player_ship.move_bounds = get_play_bounds()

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


## 按视口、战斗相机和游玩区比例算出玩家可移动的世界矩形
## 左、上、下三边内收 play_area_margin，右边止步于 play_area_ratio
## 视口尺寸取 project.godot 的配置值，headless 下 get_viewport_rect() 不可靠
func get_play_bounds() -> Rect2:
	var viewport_size := Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	) / battle_camera_zoom
	var full_min := battle_camera_position - viewport_size * 0.5

	var left := full_min.x + play_area_margin
	var top := full_min.y + play_area_margin
	var right := full_min.x + viewport_size.x * play_area_ratio
	var bottom := full_min.y + viewport_size.y - play_area_margin

	return Rect2(left, top, right - left, bottom - top)


## 统一开关所有核心的发射
func set_all_cores_firing(p_is_firing: bool) -> void:
	for core in raft_manager.get_cores():
		core.is_firing = p_is_firing


## 切到战斗阶段的相机
func apply_battle_camera() -> void:
	_set_camera(battle_camera_position, battle_camera_zoom)


## 切到拼船阶段的相机
func apply_build_camera() -> void:
	_set_camera(build_camera_position, build_camera_zoom)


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


func _set_camera(p_position: Vector2, p_zoom: Vector2) -> void:
	camera.global_position = p_position
	camera.zoom = p_zoom


func _create_phase_machine() -> GameStateMachine:
	var machine := GameStateMachine.new()
	machine.sandbox = self

	machine.register_states_from_dir()
	machine.on_enter()

	if machine.initial_state_key != &"":
		machine.change_state_by_key(machine.initial_state_key)

	return machine
