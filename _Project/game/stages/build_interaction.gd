class_name BuildInteraction
extends Node2D
## 组装阶段唯一的输入读入口：拿起、拖拽、松手落位、旋转、拆除
##
## 与 BuildScene 的分工：
##   BuildScene   —— 候选数据、背包槽显示、相机、存档、游玩区判定
##   本脚本       —— 读输入、持物状态、端口连通校验、浮空模块清理
##
## 为什么判定叫「端口连通」而不是「有邻居」：
## 有邻居只保证格子相邻。玩家可以在远离核心的地方先摆两块、再拆掉中间那块，
## 剩下的两块彼此相邻却谁也没连到核心，仍被判合法——这就是浮空模块。
## 这里改成从目标格沿「端口互补」的边做 BFS，能走到核心才允许放下。

## 拿起的来源：背包槽 / 板上已有的模块
enum Source { BAG, BOARD }

## 与 project.godot 里注册的 candidate_1~3 对应
## 背包会一直增长，超出这个数的只能点选，按数字键没有对应的 action
const HOTKEY_COUNT: int = 3

## 拖不动时的整体染色，直接乘在模块上
const BAD_TINT := Color(1.0, 0.35, 0.35)
## 目标格：能放 / 不能放
const OK_FILL := Color(1.0, 1.0, 1.0, 0.15)
const OK_LINE := Color(1.0, 1.0, 1.0, 0.9)
const BAD_FILL := Color(1.0, 0.35, 0.35, 0.15)
const BAD_LINE := Color(1.0, 0.35, 0.35, 0.9)
## 失败时把「这块能连成的整片区域」画出来，玩家才看得出是方向不对还是离核心太远
const REGION_FILL := Color(0.35, 1.0, 0.5, 0.16)
const REGION_LINE := Color(0.35, 1.0, 0.5, 0.5)

var is_holding: bool = false
## 手上这一块的配置与朝向
var held_config: RaftConfig
var held_source: int = Source.BAG
## BAG 来源时它在 candidates / bag_rots 里的下标，-1 表示无效
## 同类型合并显示后，这个下标是该类里的**第一块**，由 get_bag_slot_at() 换算好返回
## 从它拿走一块不影响同类的其它块，所以 held_index 只管一块的增删
var held_index: int = -1
## BOARD 来源时它原来的格子
var held_origin_cell: Vector2i = Vector2i.ZERO
var held_rot: int = Direction.UP
## 跟随鼠标的模块实例，BAG 与 BOARD 两种来源共用
var drag_preview: Raft

## BuildScene 进场初始化完成后打开，之前一律不读输入
var _active: bool = false
## 最近一次连通扫描能走到的格子（含起点），失败时画成绿区
var _region: Dictionary = {}
## 目标格与它的可放性，每帧刷新
var _target_cell: Vector2i = Vector2i.ZERO
var _target_ok: bool = false
## 上一帧的鼠标按键状态，用来判「刚按下 / 刚松手」的边沿
## Godot 4.7 的 Input 没有 is_mouse_button_just_pressed/released，只能自己记账
## 缺了它会出事：落位那一帧左键还按着，下一帧就会被当成新的一次「按下」，
## 刚放下的模块立刻又被拿起来，玩家看到的是「放不下去」
var _prev_left_down: bool = false
var _prev_right_down: bool = false

## 父节点是 BuildScene。这里刻意不写类型：
## BuildScene 会引用 BuildInteraction，两边都写 class_name 会形成循环类型依赖
## 动态访问的都是稳定的对外方法（candidates / bag_rots / is_in_bag_area 等）
@onready var scene = get_parent()


func _physics_process(_delta: float) -> void:
	if not _active:
		return
		
	if is_holding:
		_update_holding()
	else:
		_update_idle()
		
	_prev_left_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_prev_right_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		
		
## 由 BuildScene 在恢复布局、算好相机之后调用
func on_start() -> void:
	_active = true
	queue_redraw()
	
	
# ---- 未持物：选候选、旋转、拿起、右键拆除 ----

func _update_idle() -> void:
	# 未持物时 ui_accept 才是出战；持物时它是「顺时针转一档」，见 _update_holding
	if Input.is_action_just_pressed(&"ui_accept"):
		scene.go_battle()
		return
		
	if Input.is_action_just_pressed(&"rotate_left"):
		rotate_all(-1)
	elif Input.is_action_just_pressed(&"rotate_right"):
		rotate_all(1)
		
	# 数字键直接选槽，但只检查真正注册过的 action
	# 走 slot_first_index 而不是直接拿 i：同类型合并显示后，前几个候选可能是同一类，
	# 那样按 1/2/3 会全都落在同一个槽上，玩家会以为按键失灵
	for i in mini(scene.slot_first_index.size(), HOTKEY_COUNT):
		if Input.is_action_just_pressed(StringName("candidate_%d" % (i + 1))):
			scene.set_selected(scene.slot_first_index[i])
			break
			
	_target_cell = scene.world_to_cell(scene.get_global_mouse_position())
	
	# 只用边沿：按住不放不能重复触发，否则落位后鼠标停在那里会立刻把模块又捡起来
	var left_down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var right_down := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if left_down and not _prev_left_down:
		_begin_hold()
	elif right_down and not _prev_right_down:
		_remove_at(_target_cell)
		
		
## 按下即拿起。落点只有两种：背包槽，或板上已有的模块
## 空白处不进入持物流程——不存在「空持有」这种状态
func _begin_hold() -> void:
	var screen := get_viewport().get_mouse_position()
	
	if scene.is_in_bag_area(screen):
		var index: int = scene.get_bag_slot_at(screen)
		if index < 0:
			return
		held_config = scene.candidates[index]
		held_rot = scene.bag_rots[index]
		held_source = Source.BAG
		held_index = index
		scene.set_selected(index)
		_start_hold()
		return
		
	var raft: Raft = _manager().get_raft(_target_cell)
	if raft == null or not is_instance_valid(raft):
		return
	# 核心不能拿起：它既是整条船的基准，也没有配置以外的意义
	if raft.config != null and raft.config.auto_tick:
		return
		
	held_config = raft.config
	held_rot = raft.raft_rot
	held_source = Source.BOARD
	held_origin_cell = _target_cell
	held_index = -1
	# 配置与朝向都已经拿到，原实例不需要了；remove_raft 会摘表并销毁
	_manager().remove_raft(_target_cell)
	_start_hold()
	
	
func _start_hold() -> void:
	is_holding = true
	_create_preview()
	_update_preview()
	
	
# ---- 持物中：跟随、旋转、松手判定 ----

func _update_holding() -> void:
	# 持物时 ui_accept 与 rotate_right 等价：只转一档，不做出战
	# 这样左手空格、右手鼠标也能转，不会误触发出战
	if Input.is_action_just_pressed(&"rotate_left"):
		rotate_all(-1)
	elif Input.is_action_just_pressed(&"rotate_right") or Input.is_action_just_pressed(&"ui_accept"):
		rotate_all(1)
		
	_update_preview()
	queue_redraw()
	
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_end_hold()
		
		
## 每帧刷新目标格、可放性、预览位置与染色
func _update_preview() -> void:
	_target_cell = scene.world_to_cell(scene.get_global_mouse_position())
	_target_ok = _can_attach(_target_cell, held_config, held_rot)
	
	if drag_preview != null and is_instance_valid(drag_preview):
		drag_preview.position = Vector2(_target_cell) * Raft.CELL_SIZE
		drag_preview.raft_rot = held_rot
		drag_preview.modulate = Color.WHITE if _target_ok else BAD_TINT
		
		
## 松手：只有「回背包」和「连接」两种结果，不做任何隐式吸附
func _end_hold() -> void:
	var screen := get_viewport().get_mouse_position()
	
	if scene.is_in_bag_area(screen):
		_return_to_bag()
	elif _can_attach(_target_cell, held_config, held_rot):
		_place_at(_target_cell)
	else:
		_return_to_bag()
		
	_release_hold()
	
	
func _place_at(p_cell: Vector2i) -> void:
	if held_config == null:
		_return_to_bag()
		return
		
	var raft: Raft = scene.instantiate_prefab(held_config)
	if raft == null:
		push_error("模块 %s 没有预制体，RaftManager 也没有兜底场景" % held_config.display_name)
		_return_to_bag()
		return
		
	raft.config = held_config
	raft.raft_rot = held_rot
	_manager().place_raft(raft, p_cell)
	
	# 背包来源要把这一块从包里摘掉；板上来源前面已经 remove 过了，不用再动
	if held_source == Source.BAG:
		scene.take_candidate(held_index)
		
	scene.refit_camera()
	AudioManager.play_sfx(&"wow", -12.0)
	
	
## 放回背包：
##   BAG  来源 —— 只是归位，朝向跟着转过的角度走，来回拖动不丢旋转
##   BOARD 来源 —— 等同一次拆除，配置与朝向回到背包
func _return_to_bag() -> void:
	if held_config == null:
		return
		
	if held_source == Source.BAG:
		# 背包里同类模块合并成一槽，只画一份朝向：
		# 转过的角度要同步到这一类的每一块，否则放回后槽里显示的仍是老朝向
		scene.set_config_rot(held_config, held_rot)
		scene.refresh_bag_display()
		return
		
	scene.add_candidate(held_config, held_rot)
	AudioManager.play_sfx(&"oh_yeah", -12.0)
	
	
func _release_hold() -> void:
	is_holding = false
	held_config = null
	held_index = -1
	_target_ok = false
	_region.clear()
	_release_preview()
	queue_redraw()
	
	
# ---- 预览实例 ----

func _create_preview() -> void:
	_release_preview()
	if held_config == null:
		return
		
	drag_preview = scene.instantiate_prefab(held_config)
	if drag_preview == null:
		return
		
	# 预览只用来摆样子：不跑行为、不参与任何碰撞查询
	drag_preview.set_physics_process(false)
	drag_preview.collision_layer = 0
	drag_preview.collision_mask = 0
	add_child(drag_preview)
	drag_preview.remove_from_group(&"raft")
	
	drag_preview.apply_config(held_config)
	drag_preview.raft_rot = held_rot
	
	
func _release_preview() -> void:
	if drag_preview != null and is_instance_valid(drag_preview):
		drag_preview.queue_free()
	drag_preview = null
	
	
# ---- 旋转 ----

## Q / E 与两个旋转按钮共用的唯一入口
## step > 0 顺时针，step < 0 逆时针
## 背包里每块的朝向是一起转的：`bag_rots` 是逐项数组，各转一档就等于整体转一档
## 想让某块单独转，把它拖起来转好再放回背包即可
func rotate_all(p_step: int) -> void:
	if p_step == 0:
		return
		
	var delta := Direction.RIGHT if p_step > 0 else Direction.LEFT
	for i in scene.bag_rots.size():
		scene.bag_rots[i] = Direction.dir_rotate(scene.bag_rots[i], delta)
	scene.refresh_bag_display()
	
	if not is_holding:
		return
		
	held_rot = Direction.dir_rotate(held_rot, delta)
	if drag_preview != null and is_instance_valid(drag_preview):
		drag_preview.raft_rot = held_rot
		drag_preview.apply_config(held_config)
		
		
# ---- 连通校验 ----

## 目标格放上 (config, rot) 后能否经端口链走到核心
## 顺带把能走到的整片区域记进 _region，失败时画出来给玩家看
func _can_attach(p_cell: Vector2i, p_config: RaftConfig, p_rot: int) -> bool:
	_region.clear()
	if p_config == null:
		return false
	if not scene.is_inside_play_area(p_cell):
		return false
	if _manager().has_raft(p_cell):
		return false
	return _scan_region(p_cell, p_config, p_rot)
	
	
## 从目标格出发做 BFS，边只走「端口互补」的邻接
## 起点用 (config, rot) 虚拟参与，不真的塞进 RaftManager——
## 塞进去会污染布局，还会被 _save_layout 写进存档
func _scan_region(p_cell: Vector2i, p_config: RaftConfig, p_rot: int) -> bool:
	_region = {p_cell: true}
	var queue: Array[Vector2i] = [p_cell]
	
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		
		var cur_config: RaftConfig = p_config
		var cur_rot: int = p_rot
		if cur != p_cell:
			var node: Raft = _manager().grid.get(cur)
			if node == null or not is_instance_valid(node):
				continue
			# 核心就是 auto_tick 的模块，工程里一直用这个约定区分核心与玩家放的模块
			if node.config != null and node.config.auto_tick:
				return true
			cur_config = node.config
			cur_rot = node.raft_rot
			
		if cur_config == null:
			continue
			
		for dir in Direction.DIRECTIONS:
			var kind := _port_kind(cur_config, cur_rot, dir)
			if kind == PortKind.NONE:
				continue
				
			var next_cell: Vector2i = cur + Vector2i(Direction.dir_to_vec2(dir))
			if _region.has(next_cell):
				continue
				
			var neighbor: Raft = _manager().grid.get(next_cell)
			if neighbor == null or not is_instance_valid(neighbor):
				continue
				
			if not _ports_match(kind, neighbor.get_port_kind(Direction.opposite(dir))):
				continue
				
			_region[next_cell] = true
			queue.append(next_cell)
			
	return false
	
	
## 虚拟落位的模块在某个世界方向上是什么端口
## 与 Raft.get_port_kind 同一套换算，只是手上还没有实例可依赖
func _port_kind(p_config: RaftConfig, p_rot: int, p_world_dir: int) -> int:
	var local_dir := Direction.dir_rotate(p_world_dir, p_rot, true)
	return p_config.get_port_kind(local_dir)
	
	
## 我方在 dir 有口、对方在同一 dir 的反方向有口时，两者是否咬合
## INPUT 只能接 OUTPUT：背对背（两个都是出口）不算连接
func _ports_match(p_a: int, p_b: int) -> bool:
	if p_a == PortKind.NONE or p_b == PortKind.NONE:
		return false
	return p_a != p_b
	
	
# ---- 浮空清理 ----

## 从核心往外做一次可达搜索，返回没走到的所有模块
## 必须从核心出发：从被拆的那块出发会漏掉它下游的整串
func _collect_orphans() -> Array[Raft]:
	var manager := _manager()
	var reachable: Dictionary = {}
	var queue: Array[Raft] = []
	
	for core in manager.get_cores():
		if not is_instance_valid(core):
			continue
		reachable[core.cell] = true
		queue.append(core)
		
	while not queue.is_empty():
		var cur: Raft = queue.pop_front()
		for dir in Direction.DIRECTIONS:
			var kind: int = cur.get_port_kind(dir)
			if kind == PortKind.NONE:
				continue
				
			var next_cell: Vector2i = cur.cell + Vector2i(Direction.dir_to_vec2(dir))
			if reachable.has(next_cell):
				continue
				
			var neighbor: Raft = manager.grid.get(next_cell)
			if neighbor == null or not is_instance_valid(neighbor):
				continue
				
			if not _ports_match(kind, neighbor.get_port_kind(Direction.opposite(dir))):
				continue
				
			reachable[next_cell] = true
			queue.append(neighbor)
			
	var orphans: Array[Raft] = []
	for raft in manager.grid.values():
		if not is_instance_valid(raft):
			continue
		if raft.config != null and raft.config.auto_tick:
			continue
		if not reachable.has(raft.cell):
			orphans.append(raft)
	return orphans
	
	
## 进入组装时跑一次：把与核心断开的模块退回背包
## 存档或旧布局里可能带进浮空模块，这里不报错、不弹窗，直接收拾干净
func cleanup_orphans() -> void:
	var orphans := _collect_orphans()
	for raft in orphans:
		_send_back(raft)
	if not orphans.is_empty():
		print("[组装] 清理 %d 块浮空模块，已退回背包" % orphans.size())
		
		
## 右键拆除：这块退回背包，顺带把它带断的整串一起退回
## 级联没有「是否值得」的判断，断开的一律退回，不自动重连、不猜玩家意图
func _remove_at(p_cell: Vector2i) -> void:
	var raft: Raft = _manager().get_raft(p_cell)
	if raft == null or not is_instance_valid(raft):
		return
	if raft.config != null and raft.config.auto_tick:
		return
		
	_send_back(raft)
	for orphan in _collect_orphans():
		_send_back(orphan)
		
	scene.refit_camera()
	AudioManager.play_sfx(&"oh_yeah", -12.0)
	
	
## 拆下一块并退回背包。「被拆」与「拖回背包」走同一条路径，结果完全一致
func _send_back(p_raft: Raft) -> void:
	if p_raft == null or not is_instance_valid(p_raft):
		return
	var config := p_raft.config
	var rot := p_raft.raft_rot
	var cell: Vector2i = p_raft.cell
	# 先摘表再回收：queue_free 之后本帧节点还在，但不能再依赖表格
	_manager().remove_raft(cell)
	scene.add_candidate(config, rot)
	
	
# ---- 绘制 ----

func _draw() -> void:
	if not is_holding:
		return
		
	# 失败时把能连成的整片区域画出来：绿色就是「这块只能连到这个孤岛」
	if not _target_ok:
		for key in _region.keys():
			var cell: Vector2i = key
			var rect := Rect2(
				Vector2(cell) * Raft.CELL_SIZE - Vector2.ONE * Raft.CELL_SIZE * 0.5,
				Vector2.ONE * Raft.CELL_SIZE
			)
			draw_rect(rect, REGION_FILL)
			draw_rect(rect, REGION_LINE, false, 1.0)
			
	var center := Vector2(_target_cell) * Raft.CELL_SIZE
	var half := Raft.CELL_SIZE * 0.5
	var target := Rect2(center - Vector2(half, half), Vector2(Raft.CELL_SIZE, Raft.CELL_SIZE))
	
	if _target_ok:
		draw_rect(target, OK_FILL)
		draw_rect(target, OK_LINE, false, 1.5)
	else:
		draw_rect(target, BAD_FILL)
		draw_rect(target, BAD_LINE, false, 1.5)
		
		
func _manager() -> RaftManager:
	return scene.player_ship.raft_manager