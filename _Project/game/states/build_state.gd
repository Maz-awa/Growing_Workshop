extends GameState
## 拼船阶段：从随机池抽三块木筏，选中后放置
## 木筏的增删全部走 RaftManager，这里只维护候选列表

## 顺时针 90 度一档的朝向序列
const ROT_STEPS: Array[int] = [Direction.UP, Direction.RIGHT, Direction.DOWN, Direction.LEFT]

## 船体锚点所在格，这里的木筏不允许拆除
const ANCHOR_CELL := Vector2i.ZERO
## 拼船可放置范围：左右各 3 格、上下各 5 格
const PLACE_HALF_WIDTH: int = 3
const PLACE_HALF_HEIGHT: int = 4
## 每次进拼船抽几块木筏
const CANDIDATE_COUNT: int = 3

## 当前预览的朝向
var _preview_rot: int = Direction.UP
## 本波抽到的候选配置，允许重复
var _candidates: Array[RaftConfig] = []
## 当前选中的候选下标，-1 表示没有
var _selected_index: int = -1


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
	sandbox.test_fire_button.button_pressed = false
	sandbox.show_test_fire_switch()
	sandbox.is_preview_visible = true
	_preview_rot = Direction.UP

	if not sandbox.candidate_selected.is_connected(_on_candidate_selected):
		sandbox.candidate_selected.connect(_on_candidate_selected)

	_draw_candidates()
	print("[阶段] 进入拼船，抽到 %d 块木筏" % _candidates.size())


func _on_exit() -> void:
	sandbox.hide_test_fire_switch()
	sandbox.set_all_cores_firing(true)
	sandbox.is_preview_visible = false
	sandbox.hide_build_preview()
	sandbox.queue_redraw()

	if sandbox.candidate_selected.is_connected(_on_candidate_selected):
		sandbox.candidate_selected.disconnect(_on_candidate_selected)

	sandbox.hide_candidates()
	_candidates.clear()
	_selected_index = -1


func _physics_update(_delta: float) -> void:
	if Input.is_action_just_pressed(&"ui_accept"):
		sandbox.change_phase_with_transition(&"battle")
		return

	if Input.is_action_just_pressed(&"rotate_left"):
		_rotate_preview(-1)
	elif Input.is_action_just_pressed(&"rotate_right"):
		_rotate_preview(1)

	for i in _candidates.size():
		var action := StringName("candidate_%d" % (i + 1))
		if Input.is_action_just_pressed(action):
			_select_candidate(i)
			break

	var cell := sandbox.world_to_cell(sandbox.get_global_mouse_position())

	var preview_config: RaftConfig = null
	if _selected_index >= 0 and _selected_index < _candidates.size():
		preview_config = _candidates[_selected_index]
	sandbox.set_build_preview(cell, preview_config, _preview_rot)

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_try_place(cell)
	elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_try_remove(cell)


## 从随机池抽 CANDIDATE_COUNT 块，允许重复
func _draw_candidates() -> void:
	_candidates.clear()

	var pool := sandbox.raft_configs
	for _i in CANDIDATE_COUNT:
		if pool.is_empty():
			break
		_candidates.append(pool[randi() % pool.size()])

	_selected_index = 0 if not _candidates.is_empty() else -1
	sandbox.show_candidates(_candidates, _selected_index)


func _select_candidate(p_index: int) -> void:
	if p_index < 0 or p_index >= _candidates.size():
		return

	_selected_index = p_index
	sandbox.show_candidates(_candidates, _selected_index)


## 放下一块后把它从候选里去掉，选中项顺延
func _consume_selected() -> void:
	if _selected_index < 0 or _selected_index >= _candidates.size():
		return

	_candidates.remove_at(_selected_index)
	_selected_index = mini(_selected_index, _candidates.size() - 1)
	sandbox.show_candidates(_candidates, _selected_index)


func _on_candidate_selected(p_index: int) -> void:
	_select_candidate(p_index)


func _rotate_preview(p_steps: int) -> void:
	var index := ROT_STEPS.find(_preview_rot)
	_preview_rot = ROT_STEPS[(index + p_steps + ROT_STEPS.size()) % ROT_STEPS.size()]


## 木筏必须贴着已有木筏放，不能悬空
func _try_place(cell: Vector2i) -> void:
	if _selected_index < 0 or _selected_index >= _candidates.size():
		return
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

	raft.config = _candidates[_selected_index]
	raft.raft_rot = _preview_rot
	sandbox.raft_manager.place_raft(raft, cell)
	_consume_selected()
	AudioManager.play_sfx(&"wow", -12.0)


## 锚点格是整条船的基准，拆了之后木筏的格子坐标全乱
## 拆下来的木筏会变回候选，允许玩家反悔重放
func _try_remove(cell: Vector2i) -> void:
	if cell == ANCHOR_CELL:
		return

	var raft := sandbox.raft_manager.remove_raft(cell)
	if raft == null:
		return

	_candidates.append(raft.config)
	_selected_index = _candidates.size() - 1
	sandbox.show_candidates(_candidates, _selected_index)
	AudioManager.play_sfx(&"oh_yeah", -12.0)


func _has_neighbor(cell: Vector2i) -> bool:
	for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		if sandbox.raft_manager.has_raft(cell + offset):
			return true
	return false
