class_name BuildInteraction
extends Node2D
## 组装阶段唯一的输入读入口：拿起、拖拽、松手落位、旋转、拆除
##
## 与 BuildScene 的分工：
##   BuildScene   —— 候选数据、背包槽显示、相机、存档、游玩区判定
##   本脚本       —— 读输入、持物状态、物理连通校验、浮空模块清理
##
## **放置合法性只看物理相邻（S6 起）**：四连通区域里含核心就能放，不看端口。
## 旧版要求「端口链能走到核心」，那条判据太严——贴着核心但端口不互补的模块
## （哑模块：占负载、算质量、推进器照样能烧燃料，就是不通弹）本该放得下。
## 端口互补的判定挪到了 `RaftManager.build_links()`，那才是它该在的地方。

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

# ---- 拉电线模式 ----

## 拉线模式：左键从发电机格 / 已有电线格拖动布线，右键擦除
## 与持物（is_holding）互斥：切进来时手里有模块会先退回背包
var wire_mode: bool = false
var _wire_dragging: bool = false
## 本次拖动已经铺过的格子（可回走，不重复放；也标记了哪些线是这次新增的）
var _wire_added: Dictionary = {}
## 本次拖动上一次到达的格（贪心布线的起点）
var _wire_prev_cell: Vector2i = Vector2i.ZERO
## 拉线模式下目标格是否可落线（空地在或已有电线即可，模块格不可）
var _wire_target_ok: bool = false
const WIRE_OK_FILL := Color(1.0, 0.85, 0.3, 0.18)
const WIRE_OK_LINE := Color(1.0, 0.85, 0.3, 1.0)

## 父节点是 BuildScene。这里刻意不写类型：
## BuildScene 会引用 BuildInteraction，两边都写 class_name 会形成循环类型依赖
## 动态访问的都是稳定的对外方法（candidates / bag_rots / is_in_bag_area 等）
@onready var scene = get_parent()


func _physics_process(_delta: float) -> void:
	if not _active:
		return
		
	if wire_mode:
		_update_wire_mode()
	elif is_holding:
		_update_holding()
	else:
		_update_idle()
		
	_prev_left_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_prev_right_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)


## 拉线模式开关（由 BuildScene 的按钮 / W 键调用）
func set_wire_mode(p_on: bool) -> void:
	if wire_mode == p_on:
		return
	wire_mode = p_on
	_wire_dragging = false
	_wire_added.clear()
	if wire_mode and is_holding:
		# 拉线时手里不能攥着模块：直接退回背包
		_return_to_bag()
		_release_hold()
	_prev_left_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_prev_right_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	queue_redraw()


func is_wire_mode() -> bool:
	return wire_mode


## 拉线模式每帧：左键起笔 + 拖动贪心布线，右键擦线
func _update_wire_mode() -> void:
	_target_cell = scene.world_to_cell(scene.get_global_mouse_position())
	_wire_target_ok = _wire_can_place(_target_cell) or _manager().has_wire(_target_cell)
	var left_down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var right_down := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	
	if left_down and not _prev_left_down:
		_begin_wire_drag()
	elif left_down and _wire_dragging:
		_wire_grow_to(_target_cell)
	if not left_down and _wire_dragging:
		_wire_dragging = false
		_wire_added.clear()
	if right_down:
		# 右键点/拖擦线：一格一格擦，按住可以连续擦
		_manager().remove_wire(_target_cell)
	queue_redraw()


## 左键起笔：只能从「发电机格」或「已有电线格」出发，保证线是接在发电机上的
func _begin_wire_drag() -> void:
	var cell := _target_cell
	var start_ok := _manager().has_wire(cell)
	if not start_ok:
		var r: Raft = _manager().get_raft(cell)
		start_ok = r != null and r.config != null and r.config.is_generator
	if not start_ok:
		return
	_wire_dragging = true
	_wire_added.clear()
	_wire_prev_cell = cell


## 这一格能不能铺线：不能在模块上；已经存在的旧线也不允许被拖拽覆盖（避免误改原有线路）
func _wire_can_place(p_cell: Vector2i) -> bool:
	if _manager().grid.has(p_cell):
		return false
	if _manager().has_wire(p_cell) and not _wire_added.has(p_cell):
		return false
	return true


## 从 _wire_prev_cell 向目标格贪心布线：
## 优先走距离大的轴，被模块/旧线挡住就试另一轴，两轴都走不了就停（不能穿物）
## 一次最多走 MAX_WIRE_STEPS 步，防止鼠标甩太远一次铺几百格
func _wire_grow_to(p_target: Vector2i) -> void:
	var manager := _manager()
	var guard := 0
	while _wire_prev_cell != p_target and guard < 128:
		guard += 1
		var cur := _wire_prev_cell
		var dx := p_target.x - cur.x
		var dy := p_target.y - cur.y
		var candidates: Array[Vector2i] = []
		if absi(dx) >= absi(dy):
			if dx != 0:
				candidates.append(cur + Vector2i(signi(dx), 0))
			if dy != 0:
				candidates.append(cur + Vector2i(0, signi(dy)))
		else:
			if dy != 0:
				candidates.append(cur + Vector2i(0, signi(dy)))
			if dx != 0:
				candidates.append(cur + Vector2i(signi(dx), 0))
		var moved := false
		for n in candidates:
			if _wire_can_place(n):
				if not manager.has_wire(n):
					manager.add_wire(n)
				_wire_added[n] = true
				_wire_prev_cell = n
				moved = true
				break
		if not moved:
			break
		
		
## 由 BuildScene 在恢复布局、算好相机之后调用
func on_start() -> void:
	_active = true
	queue_redraw()


## 开关拼船输入。喷口按键面板打开时关掉，否则在面板上点一下
## 后面的场景也在响应，会同时拿起一个模块
## **关掉时要清掉持物**：不清的话下次开面板回来手里还攥着一块，
## 它停在最后一次鼠标位置，看着像凭空多了一块
func set_active(p_active: bool) -> void:
	_active = p_active
	if not p_active:
		_prev_left_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		_prev_right_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		_wire_dragging = false
		_wire_added.clear()
	
	
# ---- 未持物：选候选、旋转、拿起、右键拆除 ----

func _update_idle() -> void:
	# 未持物时 ui_accept 是「退出组装、回到航行」；持物时它是「顺时针转一档」
	# **调 scene 的对外方法，不能调 go_battle()**：那个方法在双场景方案里
	# 已经没有对应物（关卡制删掉后没有战斗阶段可切）。
	# 动态调用不存在的成员返回 null 而不是报错，表现为「按空格没反应」
	if Input.is_action_just_pressed(&"ui_accept") and not _is_tutorial_dialog_open():
		scene.leave_building()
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
	# 判 is_core 而不是 auto_tick：弹射模块也定时输出，但它是可拿起的普通模块
	if raft.config != null and raft.config.is_core:
		return
		
	held_config = raft.config
	held_rot = raft.raft_rot
	held_source = Source.BOARD
	held_origin_cell = _target_cell
	held_index = -1
	# 配置与朝向都已经拿到，原实例不需要了；remove_raft 会摘表并销毁
	_manager().remove_raft(_target_cell)
	# 从中间抽走一块，下游可能立刻悬空。松手时 _release_hold() 还会再算一次，
	# 这里先算是为了**拿起过程中就标橙**：玩家悬着它移动时能看到后果，而不是松手才发现
	refresh_orphan_marks()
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
		# 先设朝向再算位置：get_center() 要用旋转后的尺寸，
		# 反过来（先定位后转）会让非正方形模块在旋转那一刻跳半格
		drag_preview.raft_rot = held_rot
		drag_preview.cell = _target_cell
		drag_preview.position = drag_preview.get_center()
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
	# **组装场景里模块一律不跑**：本场景的 `set_all_rafts_running(false)`
	# 只覆盖进场那一刻已存在的模块，新放上来的这块必须自己带上标记，
	# 否则「组装时模块不跑」只在进场那一瞬间成立，放一块上去就破功
	raft.logic_enabled = false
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
	# 一次拖拽结束就把悬空标记重算一遍（方案 22.4）。
	# 挂在这里而不是 _place_at()：放下会接活一批；**拿起也会**——从中间抽走一块，
	# 下游立刻悬空。两条路最后都经过这里，一个点覆盖齐全，不会漏
	refresh_orphan_marks()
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
	# 与背包槽同理，逻辑总闸也要关：它没有所属的船，取不到 BulletManager
	drag_preview.set_physics_process(false)
	drag_preview.logic_enabled = false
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
	# ⚠️ **只能重建视觉，不能调 refresh_bag_display()**：那个会把 bag_rots
	# 整个重置成 Direction.UP，刚转的朝向立刻被冲掉，且不报错
	scene.rebuild_bag_visuals()
	
	if not is_holding:
		return
		
	held_rot = Direction.dir_rotate(held_rot, delta)
	if drag_preview != null and is_instance_valid(drag_preview):
		drag_preview.raft_rot = held_rot
		drag_preview.apply_config(held_config)
		
		
# ---- 连通校验 ----

## 目标格放上 (config, rot) 后能否合法装上这条船（方案 22.3 S6）
##
## **只看物理相邻，不看端口**。这是与旧实现最大的区别：
## 旧版走端口 BFS，要求「端口链能走到核心」，导致「贴着核心但端口不互补」的模块放不上去。
## 但那类模块是合法的——它物理上装在船上，只是这条链不通弹药
## （「哑模块」：占负载、算质量、推进器照样能烧燃料，就是不通弹）。
##
## 端口互补的判定没有删，它挪到了该在的地方：`RaftManager.build_links()`。
## 那里建的是「弹药流图」，与放置合法性本来就是两件事
func _can_attach(p_cell: Vector2i, p_config: RaftConfig, p_rot: int) -> bool:
	_region.clear()
	if p_config == null:
		return false
		
	# ① 整片占位都要在游玩区内、且全空。只判锚点格会让多格模块的半边悬在区外，
	# 或者压在别的模块上
	var cells := Raft.occupied_cells(p_cell, p_config.size, p_rot)
	for cell_pos in cells:
		if not scene.is_inside_play_area(cell_pos):
			return false
	if not _manager().is_area_free(cells):
		return false
	# 电线占着的格不能放模块：线只能铺在空地上，模块只能放在空地上
	if _manager().has_wire_in(cells):
		return false
		
	# ② 物理连接：四连通区域里含核心即可
	var connected := _is_physically_connected(cells)
	# 把本块占位标出来供 _draw() 用：放不下时画成绿色孤岛，
	# 玩家看到它与核心之间断着，就知道不是朝向错了而是离核心太远。
	# 没有这个提示他会一直转方向
	for cell_pos in cells:
		_region[cell_pos] = true
	return connected
	
	
## 这片格子是否与核心**物理**相连（只看格子相邻，不看端口）
## 起点用虚拟落位参与，不真的塞进 RaftManager——塞进去会污染布局、还会被写进存档
##
## 两个必须踩对的点：
## ① **多格模块要展开全部占位格**。只把 `node.cell`（锚点格）入队的话，
##    5×5 模块只有左上角那格能往外扩，右边下边四格扩不出去 —— 船莫名断开且不报错
## ② **必须按 `get_instance_id()` 去重**。`grid.get()` 对同一实例返回多个条目
##    （每格一条），不去重的话 5×5 会被展开 25 遍
func _is_physically_connected(p_cells: Array[Vector2i]) -> bool:
	var manager := _manager()
	var visited: Dictionary = {}
	for cell_pos in p_cells:
		visited[cell_pos] = true
		
	var queue: Array[Vector2i] = p_cells.duplicate()
	var expanded: Dictionary = {}
	
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		
		var node: Raft = manager.grid.get(cur)
		if node != null and is_instance_valid(node):
			if node.config != null and node.config.is_core:
				return true
			var rid := node.get_instance_id()
			if not expanded.has(rid):
				expanded[rid] = true
				for cell_pos in Raft.occupied_cells(node.cell, node.get_size(), node.raft_rot):
					if not visited.has(cell_pos):
						visited[cell_pos] = true
						queue.append(cell_pos)
						
		for dir in Direction.DIRECTIONS:
			var next_cell := cur + Vector2i(Direction.dir_to_vec2(dir))
			if visited.has(next_cell):
				continue
			if manager.grid.get(next_cell) == null:
				continue
			visited[next_cell] = true
			queue.append(next_cell)
			
	return false
	
	
## 我方有口、对方在同一 dir 的反方向有口时，两者是否咬合
## INPUT 只能接 OUTPUT：背对背（两个都是出口）不算连接
## 全工程唯一的咬合判定，拼船校验与浮空清理都走它，避免两份实现慢慢分叉
func _segments_match(p_a: int, p_b: int) -> bool:
	if p_a == PortKind.NONE or p_b == PortKind.NONE:
		return false
	return p_a != p_b
	
	
# ---- 浮空标记 ----

## 从核心出发做格子 BFS（**不看端口**），返回走不到的所有模块
##
## **S7 把这里从端口 BFS 改成了物理 BFS**。改的原因不是性能，是语义：
## S6 之后「合法」的定义变成「物理上连着船」，那「非法」自然也该是
## 「物理上断开」。若仍按端口判，一块贴着核心但端口不通的**合法**哑模块
## 会被当成悬空 —— 玩家放下去就被标橙，而他其实放对了。
##
## **不要和 `_is_physically_connected()` 抽公共函数**：两者起点语义不同
## （一个是虚拟落位、一个是核心集合），抽出来会变成带 5 个参数的怪物。
## 几十行重复换可读性是划算的
func _collect_orphans() -> Array[Raft]:
	var manager := _manager()
	var visited: Dictionary = {}
	var expanded: Dictionary = {}
	var queue: Array[Vector2i] = []
	
	# 起点是核心占的**每一格**，不是一个
	for core in manager.get_cores():
		for cell_pos in Raft.occupied_cells(core.cell, core.get_size(), core.raft_rot):
			if not visited.has(cell_pos):
				visited[cell_pos] = true
				queue.append(cell_pos)
		expanded[core.get_instance_id()] = true
		
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		
		var node: Raft = manager.grid.get(cur)
		if node != null and is_instance_valid(node):
			var rid := node.get_instance_id()
			if not expanded.has(rid):
				expanded[rid] = true
				for cell_pos in Raft.occupied_cells(node.cell, node.get_size(), node.raft_rot):
					if not visited.has(cell_pos):
						visited[cell_pos] = true
						queue.append(cell_pos)
						
		for dir in Direction.DIRECTIONS:
			var next_cell := cur + Vector2i(Direction.dir_to_vec2(dir))
			if visited.has(next_cell):
				continue
			if manager.grid.get(next_cell) == null:
				continue
			visited[next_cell] = true
			queue.append(next_cell)
			
	var orphans: Array[Raft] = []
	# 判可达性必须按**实例 id**，不能按 raft.cell：
	# 多格模块只有非锚点格接上核心时，visited 里记的是那些邻格，
	# 锚点格本身可能不在里面，按 cell 判会把接好的模块当成悬空扔回背包
	for raft in manager.get_rafts():
		if raft.config != null and raft.config.is_core:
			continue
		if not expanded.has(raft.get_instance_id()):
			orphans.append(raft)
	return orphans
	
	
## 遍历全船打悬空标记，返回悬空列表。**不退回背包、不改布局**
## 每次布局变更后调一次，挂在 `mark_links_dirty()` 旁边
## **只在标记真变了才 queue_redraw()**：否则每次放一块都要重绘全船
func refresh_orphan_marks() -> Array[Raft]:
	var orphans := _collect_orphans()
	var orphan_ids: Dictionary = {}
	for raft in orphans:
		orphan_ids[raft.get_instance_id()] = true
		
	for raft in _manager().get_rafts():
		var want := orphan_ids.has(raft.get_instance_id())
		if raft.is_orphan != want:
			raft.is_orphan = want
			raft.queue_redraw()
	# 顺带同步侧栏按钮（文字带数量、为 0 时禁用）。
	# 挂在这里而不是各调用点：所有布局变更最终都会走到这个函数，一处覆盖齐全
	if scene.has_method("refresh_orphan_ui"):
		scene.refresh_orphan_ui(orphans.size())
	return orphans
	
	
## 一键拆除所有悬空模块（侧栏按钮）
## 按钮常驻但悬空为 0 时禁用；**不做二次确认**——玩家是看到橙标记后主动点的，弹框是纯摩擦
func clear_orphans() -> void:
	var orphans := refresh_orphan_marks()
	if orphans.is_empty():
		return
	for raft in orphans:
		_send_back(raft)
	scene.refit_camera()
	# 拆完要立刻重算：刚被扔回去的模块可能让别的块也悬空了
	refresh_orphan_marks()
	AudioManager.play_sfx(&"oh_yeah", -12.0)
	print("[组装] 一键拆除 %d 块悬空模块" % orphans.size())
	
	
## 场上悬空模块数，给侧栏按钮文字与出战校验用。**只数不标记**，轻量
func orphan_count() -> int:
	return _collect_orphans().size()
	
	
## 进入组装时跑一次：把与核心断开的模块退回背包
## 存档或旧布局里可能带进浮空模块，这里不报错、不弹窗，直接收拾干净
func cleanup_orphans() -> void:
	var orphans := _collect_orphans()
	for raft in orphans:
		_send_back(raft)
	if not orphans.is_empty():
		print("[组装] 清理 %d 块浮空模块，已退回背包" % orphans.size())
		
		
## 右键拆除：**只拆这一块**，不级联、不猜玩家意图（方案 22.4）
##
## **级联在 S7 被删掉了**。旧版拆完会把 `_collect_orphans()` 的结果一起退回，
## 在「连通性决定合法性」的模型下是自洽的，但换成物理连接后它不区分两种情况：
## 拆中间块 → 下游确实悬空（该退）；拆末端块 → 上游仍挨着核心（不该退）。
## 一律退回的后果是「手一抖半个船没了」，箱庭里这比「场上暂时不干净」伤得多
##
## 悬空**不做任何自动处理**：只打橙标记，玩家能接着拼、能拖走、能重接，
## 想清就点侧栏的「清理悬空」。
## **S9 起不再拦出海**：自由世界里没有「出战」这一刻，关掉组装面板就继续航行，
## 悬空模块照样在船上（算质量、可能带推力、只是不通弹药）。
## 挡住的旧做法是「关卡制里出航=进入战斗」时代的产物，那个闸门已无对应动作
func _remove_at(p_cell: Vector2i) -> void:
	var raft: Raft = _manager().get_raft(p_cell)
	if raft == null or not is_instance_valid(raft):
		# 没有模块时，右键点电线 = 擦掉这一格线（拉线模式外也能擦）
		if _manager().has_wire(p_cell):
			_manager().remove_wire(p_cell)
			AudioManager.play_sfx(&"oh_yeah", -12.0)
		return
	if raft.config != null and raft.config.is_core:
		return
		
	_send_back(raft)
	# 拆完立刻重算：这块可能就是下游唯一的物理连接
	refresh_orphan_marks()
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
	if wire_mode:
		_draw_wire_target()
		return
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
		
		
## 拉线模式下的目标格高亮：可落线黄框、不可落红框；正在拖动时把起点到当前格之间的
## 走向用一小段虚线提示（实际落线以真实铺下的格子为准）
func _draw_wire_target() -> void:
	var center := Vector2(_target_cell) * Raft.CELL_SIZE
	var half := Raft.CELL_SIZE * 0.5
	var target := Rect2(center - Vector2(half, half), Vector2(Raft.CELL_SIZE, Raft.CELL_SIZE))
	if _wire_target_ok:
		draw_rect(target, WIRE_OK_FILL)
		draw_rect(target, WIRE_OK_LINE, false, 1.5)
	else:
		draw_rect(target, BAD_FILL)
		draw_rect(target, BAD_LINE, false, 1.5)


## 教程对话框是否开着
## **动态问协调器**：这份状态属于教程（Sandbox），拼船这边不该自己维护一份
## 只在对话框开着时挡住「空手 ui_accept 回航行」——否则翻页会顺手把场景退掉
func _is_tutorial_dialog_open() -> bool:
	var coordinator: Node = scene.sandbox
	if coordinator == null or not coordinator.has_method("is_tutorial_dialog_open"):
		return false
	return bool(coordinator.is_tutorial_dialog_open())


func _manager() -> RaftManager:
	return scene.player_ship.raft_manager