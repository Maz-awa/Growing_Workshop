class_name Sandbox
extends Node2D
## 原型沙盒，负责创建阶段状态机并给状态提供船体引用

var phase_machine: GameStateMachine

## 拼船阶段的鼠标格子预览
var preview_cell: Vector2i = Vector2i.ZERO
var is_preview_visible: bool = false

@onready var player_ship: PlayerShip = $PlayerShip
@onready var raft_manager: RaftManager = $PlayerShip/RaftManager
@onready var enemy_manager: EnemyManager = $EnemyManager


func _ready() -> void:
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


## 统一开关所有核心的发射
func set_all_cores_firing(p_is_firing: bool) -> void:
	for core in raft_manager.get_cores():
		core.is_firing = p_is_firing


func _create_phase_machine() -> GameStateMachine:
	var machine := GameStateMachine.new()
	machine.sandbox = self

	machine.register_states_from_dir()
	machine.on_enter()

	if machine.initial_state_key != &"":
		machine.change_state_by_key(machine.initial_state_key)

	return machine
