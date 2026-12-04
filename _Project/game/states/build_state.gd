extends GameState
## 拼船阶段：鼠标放置木筏、左右键旋转、右键拆除
## 木筏的增删全部走 RaftManager，这里不维护任何格子表

## 顺时针 90 度一档的朝向序列
const ROT_STEPS: Array[int] = [Direction.UP, Direction.RIGHT, Direction.DOWN, Direction.LEFT]

## 船体锚点所在格，这里的木筏不允许拆除
const ANCHOR_CELL := Vector2i.ZERO
## 拼船可放置范围：左右各 3 格、上下各 5 格
const PLACE_HALF_WIDTH: int = 3
const PLACE_HALF_HEIGHT: int = 5

## 当前预览的朝向
var _preview_rot: int = Direction.UP


func _init() -> void:
	state_name = &"build"


func _on_enter() -> void:
	# 进入拼船时清场，敌人打过来的子弹不该穿进拼船阶段
	if is_instance_valid(sandbox.player_ship):
		sandbox.player_ship.clear_all_bullets()
		sandbox.player_ship.reset_to_origin()
		sandbox.player_ship.is_movement_enabled = false

	sandbox.apply_build_camera()
	sandbox.set_all_cores_firing(false)
	sandbox.is_preview_visible = true
	_preview_rot = Direction.UP
	print("[阶段] 进入拼船")


func _on_exit() -> void:
	sandbox.set_all_cores_firing(true)
	sandbox.is_preview_visible = false
	sandbox.queue_redraw()


func _physics_update(_delta: float) -> void:
	if Input.is_action_just_pressed(&"ui_accept"):
		sandbox.change_phase_with_transition(&"battle")
		return

	if Input.is_action_just_pressed(&"rotate_left"):
		_rotate_preview(-1)
	elif Input.is_action_just_pressed(&"rotate_right"):
		_rotate_preview(1)

	var cell := sandbox.world_to_cell(sandbox.get_global_mouse_position())
	sandbox.preview_cell = cell
	sandbox.queue_redraw()

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_try_place(cell)
	elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_try_remove(cell)


func _rotate_preview(p_steps: int) -> void:
	var index := ROT_STEPS.find(_preview_rot)
	_preview_rot = ROT_STEPS[(index + p_steps + ROT_STEPS.size()) % ROT_STEPS.size()]


## 木筏必须贴着已有木筏放，不能悬空
func _try_place(cell: Vector2i) -> void:
	if cell == ANCHOR_CELL:
		return
	if absi(cell.x) > PLACE_HALF_WIDTH or absi(cell.y) > PLACE_HALF_HEIGHT:
		return
	if sandbox.raft_manager.has_raft(cell):
		return
	if not _has_neighbor(cell):
		return

	var scene := sandbox.raft_manager.raft_scene
	if scene == null:
		push_error("RaftManager 没有配置木筏场景")
		return

	var raft := scene.instantiate() as Raft
	if raft == null:
		push_error("木筏场景的根节点不是 Raft")
		return

	raft.raft_rot = _preview_rot
	sandbox.raft_manager.place_raft(raft, cell)


## 锚点格是整条船的基准，拆了之后木筏的格子坐标全乱
func _try_remove(cell: Vector2i) -> void:
	if cell == ANCHOR_CELL:
		return

	sandbox.raft_manager.remove_raft(cell)


func _has_neighbor(cell: Vector2i) -> bool:
	for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		if sandbox.raft_manager.has_raft(cell + offset):
			return true
	return false
