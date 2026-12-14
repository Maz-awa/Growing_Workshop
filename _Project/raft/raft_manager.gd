class_name RaftManager
extends Node2D
## 木筏的登记与查询，木筏的增删都走这里
## 其他节点不要再自己维护格子表，要查木筏就调这里的方法

## 默认木筏场景，RaftPlacement 没指定 scene 时用它
@export var raft_scene: PackedScene
## 初始船体布局，按顺序生成
@export var initial_layout: Array[RaftPlacement] = []

## 格子坐标 -> 木筏。多格木筏占的**每一格都指向同一个实例**
## 只用于 O(1) 的单格查询（点哪块拿到哪块）。遍历不要走它，走 get_rafts()：
## 5×5 模块在 grid 里占 25 个条目，直接 values() 会把同一块数 25 次
var grid: Dictionary[Vector2i, Raft] = {}

## ---- 能源系统：电线与电网 ----
## 电线占用的格子（格心口径，与木筏同一坐标系）。**一格只能有一根线**
## 电线必须从发电机或已有电线上长出来、不能压在模块上，所以两条线不会交叉
var wire_cells: Dictionary[Vector2i, bool] = {}
## 每个电线格所属网络是否带电（给绘制用）。由 _update_power() 写入
var wire_powered: Dictionary[Vector2i, bool] = {}

## HUD 用的汇总（由 _update_power() 写入）：全船总发电 / 总耗电 / 断电模块数 / 过载网络数
var _power_supply: float = 0.0
var _power_demand: float = 0.0
var _power_unpowered: int = 0
var _power_overloaded: int = 0
var _power_has_generator: bool = false

## 电线绘制颜色：通电（青）/ 断电（暗红）
const WIRE_ON_COLOR := Color(0.4, 0.85, 1.0, 0.95)
const WIRE_OFF_COLOR := Color(0.85, 0.3, 0.3, 0.7)
const WIRE_WIDTH: float = 3.0

## 连接图是否需要重建
## 每次摆放/拆除只置这个标记，不实际建图——
## 建图要遍历全船格子并做方向匹配，每放一块都跑一遍毫无意义。
## 由场景在**进场时**（`_start()`）与**切走前**各建一次。
##
## ⚠️ **只置标记不建图，就得有人负责建**：漏了的话模块 `logic_enabled` 是 true
## 在跑，但 `outputs` 与 `connected_inputs` 全空 → 弹药不流动、金币不涨、
## 推进器没能量，表现成「什么都没启动」而**不报错**
var _links_dirty: bool = true

## 全船总质量，单位「格」。**一格一质量**：5×5 模块算 25，不是 1 块
var ship_mass: float = 0.0

## 质心，**RaftManager 局部坐标**。与 Raft.get_center() 同一量纲，
## 两者相减就是力臂，不需要任何坐标系换算
var ship_centroid: Vector2 = Vector2.ZERO

## 船体格子的**几何中心**（包围盒中点），RaftManager 局部坐标
## 与 `ship_centroid` **不是一回事**，别混用：
##   质心 = 按格子左下角做质量加权平均 → 给物理算力臂
##   几何中心 = 包围盒的直接中点 → 给相机跟随、存档锚点
## 两者只在「船是矩形且密度均匀」时才相等。L 形船质心会偏，
## 但相机要的是「让整条船装进画面」，所以看包围盒中心
var ship_bounds_center: Vector2 = Vector2.ZERO

## 转动惯量 I = Σ m·r²。二维里它是**标量**，没有张量
##
## ⚠️ **这是裸值，没有乘 `inertia_scale`**。两处用法口径不同，必须分开：
##   推进器 / 调试力矩 → `ship_inertia * inertia_scale`（乘了才看得见角加速度）
##   边界碰撞冲量     → **`ship_inertia` 裸值**
## 碰撞那边误乘 0.01 会让线速度几乎不减少（100px/s 撞墙 Δv 只剩 0.5 而不是 35），
## 转动反而更大，症状是「撞墙后没减速却疯狂自转」，**且不报错**
var ship_inertia: float = 0.0

## 碰撞用的合并矩形，**本地空间**（相对本节点原点）
## 由 `refresh_physics()` 按「相邻同类格子贪心合并」烘焙，只在布局变更时重算
## **不参与任何视觉表现**，只有 PlayerShip 的碰撞接口读它（get_collision_polys_world）
##
## 为什么合并而不是逐块：20 格船能压成 1~4 个矩形，SAT 的候选轴从 80 条降到 16 条。
## 而矩形并集对格子船是**精确解**——凸包会把凹口填掉，
## 表现为「L 形船在离墙一段距离处就停住，像撞到看不见的东西」
var ship_hull_rects: Array[Rect2] = []

## 动作名 → 该键下所有推进器的合推力，**RaftManager 局部坐标**（方案 21.8 P7）
## **只给界面看，不进物理**：物理每帧走 collect_thrust()，因为推力随能量逐帧变
## 组装期算一次即可——船体模块不会损坏，布局在阶段内不变
var thrust_by_key: Dictionary[StringName, Vector2] = {}

## 动作名 → 该键下的净力矩。配平的核心反馈：非零就说明这个键会让船自旋
var torque_by_key: Dictionary[StringName, float] = {}


## 惯量折算系数：把 `Σ r²`（像素²×格）折算到 `thrust_power` 那套单位去
##
## 不加它会怎样：`ship_inertia` 单格船是 0、5 格船是 1024、25 格船是 20000+，
## 而 `thrust_power` 只有 60。直接 `torque / inertia` 得到的角加速度小到看不见，
## 表现为「推进器配好了、能量也烧了、船就是不转」——**且不报错**。
## 反过来在 PlayerShip 里再乘一个系数，就变成两个旋钮互相抵消，永远调不出手感。
## 所以折算只在这一处做
@export var inertia_scale: float = 0.01


## 汇总全船推进器的合力与合力矩，都在 **RaftManager 局部坐标系**里
## 由 PlayerShip 每帧调一次（推力随按键与能量逐帧变，不能烘焙）
##
## **坐标系是这里唯一容易错的地方，三层要分清**：
## ① `get_thrust_local()` 返回的是 **Raft 本地**方向（由 nozzle_face 决定）
## ② RaftManager 空间 = Raft 本地方向 **按 raft_rot 转一次**
##    —— 与 `_draw()` 用 `dir_rotate(local_dir, raft_rot)` 画端口三角是同一套约定
## ③ 世界空间 = ② 再按船的 `rotation` 转一次，**这一步由 PlayerShip 做**，不在这里做
##
## 漏掉 ② 的症状：模块本身的朝向（raft_rot）完全不起作用，
## 2×2 转 90° 后喷口画在下面、推力却还朝原来的方向，**且不报错**
##
## **力矩不额外旋转**：二维叉积是旋转不变量，只要力与力臂在同一空间即可。
## 这里力与力臂都在 RaftManager 空间，直接算就对
func collect_thrust() -> Array:
	var force := Vector2.ZERO
	var torque := 0.0

	for raft in get_rafts():
		# 没通电的推进器不出力（is_burning() 也判了供电，这里再挡一道省去取状态）
		if not raft.operates():
			continue
		var state := raft._current_state()
		if not (state is ThrusterState):
			continue
		var t := state as ThrusterState
		if not t.is_burning():
			continue

		# ② Raft 本地 → RaftManager 空间：按模块自己的 raft_rot 转
		var f := t.get_thrust_local().rotated(raft.rotation) * t.get_thrust_ratio()
		# 力臂用**模块中心**，不用喷口气：二维推力沿法线，
		# 作用点沿这条线移动不改变 τ。1×1 与 2×2 走同一公式，没有特例
		var r := t.get_pivot_local() - ship_centroid
		force += f
		# 二维叉积 τ = r × F = r.x*F.y - r.y*F.x。
		# **不要写成 F.x*r.y - F.y*r.x**：那是本式的相反数，
		# 表现为「按右键船往左转、按左键往右转」——方向全反但幅度正确，
		# 很容易被误认为「手感奇怪」而不是符号错误
		torque += r.x * f.y - r.y * f.x

	return [force, torque]


## 烘焙「每个键最多能出多大力、多少力矩」，只给界面显示用（方案 21.8 P7）
##
## **与 collect_thrust() 的分工**：那个是物理，每帧跑，因为推力随能量逐帧变；
## 这个是诊断，布局与键位不变就不用重算。两者**共用同一套坐标系约定**：
## ① get_thrust_local() 是 Raft 本地 → ② 按 raft_rot 转一次 → RaftManager 空间。
## 漏掉 ② 会让模块自己的朝向不起作用，与 collect_thrust() 的错误症状完全一样
##
## **用满推力，不乘 get_thrust_ratio()**：这是本节唯一的陷阱。组装期没人按键，
## ratio 恒为 0，乘上去会烘出一张全零表——**不报错**，只在试运行界面显示「按了没力」。
## 这里要回答的是「这个键配得对不对」，不是「此刻还剩多少油」
##
## **累积不是赋值**：`= get(...) + f`。写成直接赋值会让同一个键下只剩最后一块推进器
## 生效，而力偶（前后对喷 = 原地自转）正是靠累积才自然出现的，代码一行都不用为它特判
func bake_key_vectors() -> void:
	thrust_by_key.clear()
	torque_by_key.clear()
	
	# 自己算一次质量/质心，不依赖 build_links() 是否已经跑过：
	# 键位可以在面板里改而布局没变（不触发 build_links），那时质心还是旧值。
	# 幂等且只遍历格子表，不在热路径上
	refresh_physics()
	
	for raft in get_thrusters():
		var t := raft._current_state() as ThrusterState
		if t == null or t.key_action == &"":
			continue
			
		var f := t.get_thrust_local().rotated(raft.rotation)
		# 力臂用模块中心，与 collect_thrust() 同一处
		var r := t.get_pivot_local() - ship_centroid
		
		thrust_by_key[t.key_action] = thrust_by_key.get(t.key_action, Vector2.ZERO) + f
		torque_by_key[t.key_action] = torque_by_key.get(t.key_action, 0.0) \
			+ (r.x * f.y - r.y * f.x)


## 标记连接图失效，下次进战斗时会重建
func mark_links_dirty() -> void:
	_links_dirty = true


## 建立全部舱内连接，进入战斗或开启试运行时调一次
## 规则：A 的某个面段是出口 + 该面段正对的邻格 B 在反方向对应面段是入口 = 一条 A → B 连接
## 面段级而不是边级：一条 5 格宽的边可能一半接上了、一半悬空，
## 把整条边当成一个整体就分不出哪几段真的通了
## 已经建过且布局没变时直接返回，重复调用不产生开销
func build_links() -> void:
	if not _links_dirty:
		return
	_links_dirty = false
	
	_validate_ports()
	refresh_physics()
	
	for raft in get_rafts():
		raft.outputs.clear()
		# 建图前先把上次的结果抹掉：拆了模块重连时，
		# 旧的输入登记会让已经断开的口继续显示
		raft.connected_inputs.clear()
		raft.hide_unconnected_inputs = true
		
	for raft in get_rafts():
		for out_dir in Direction.DIRECTIONS:
			for seg in raft.get_segment_count(out_dir):
				if raft.get_segment_kind(out_dir, seg) != PortKind.OUTPUT:
					continue
					
				var neighbor_cell := raft.get_segment_neighbor_cell(out_dir, seg)
				var neighbor: Raft = grid.get(neighbor_cell)
				if neighbor == null or not is_instance_valid(neighbor) or neighbor == raft:
					continue
					
# 邻方这一面必须是入口才算接上，背对背（两个出口）不算连接。
				# 段号不能拿 out_dir 的 seg 直接问邻方：两块尺寸不同时段号不对齐，
				# 5 格宽的第 3 段可能正对一块 1×1（它只有第 0 段）。
				# 所以用邻格反查它在对面那条边上是第几段
				var in_seg := neighbor.get_segment_facing(Direction.opposite(out_dir), neighbor_cell)
				if in_seg < 0:
					continue
				var in_dir := Direction.opposite(out_dir)
				if neighbor.get_segment_kind(in_dir, in_seg) != PortKind.INPUT:
					continue
					
				raft.outputs[Vector2i(out_dir, seg)] = RaftLink.new(raft, out_dir, neighbor)
				# 同一条连接从下游视角记一笔，供 _draw 判断这个输入口要不要画
				neighbor.connected_inputs[Vector2i(in_dir, in_seg)] = true
				
	# 隐藏标记刚变了，端口三角要立刻重画，不能等下一次旋转或换配置
	for raft in get_rafts():
		raft.queue_redraw()
		
	# 顺带烘一次按键推力表（P7）。挂在这里而不是单独找调用点：
	# 布局变更本来就靠 _links_dirty 这个脏标记驱动，复用同一套机制不引入新状态
	bake_key_vectors()
		
		
## 建图前把显然配错的模块报出来
## 不阻断：接力项目里让模块能放下去、只报警，比直接崩掉更合适
func _validate_ports() -> void:
	for raft in get_rafts():
		if raft.config == null:
			continue
		# 发电机不参与弹药链路，配置没有端口是正常的（validate_ports 内部也放行）
		if raft.config.is_generator:
			continue
		for message in raft.config.validate_ports():
			push_warning("木筏配置有问题 —— " + message)
			
			
## 清空全部连接，拆改布局前调
## 输入口的隐藏状态也一起还原：连接图没了，就没有「未连接」这个概念
func clear_links() -> void:
	for raft in get_rafts():
		raft.outputs.clear()
		raft.connected_inputs.clear()
		raft.hide_unconnected_inputs = false
		raft.queue_redraw()
	_links_dirty = true


## 按初始布局摆好整条船
## 先 rebuild 把场景里预置的木筏收进表，再生成配置里的
func build_initial_layout() -> void:
	rebuild()
	
	for placement in initial_layout:
		spawn_raft(placement)
		
		
## 取一个放置项对应的木筏场景
## 优先级：放置项显式指定的 scene > 配置自带预制体 > 全局兜底 raft_scene
## 「配置自带预制体」是常态，另两个只在老布局与兜底时用得上
func get_scene_for(p_placement: RaftPlacement) -> PackedScene:
	if p_placement == null:
		return raft_scene
	if p_placement.scene != null:
		return p_placement.scene
	if p_placement.config != null and p_placement.config.prefab_scene != null:
		return p_placement.config.prefab_scene
	return raft_scene
	
	
## 按一条摆放信息生成木筏并登记
func spawn_raft(p_placement: RaftPlacement) -> Raft:
	if p_placement == null:
		return null
		
	var scene := get_scene_for(p_placement)
	if scene == null:
		push_error("RaftManager 没有配置木筏场景")
		return null
		
	var raft := scene.instantiate() as Raft
	if raft == null:
		push_error("木筏场景的根节点不是 Raft")
		return null
		
	if p_placement.config != null:
		raft.config = p_placement.config
	raft.raft_rot = p_placement.raft_rot
	
	place_raft(raft, p_placement.cell)
	
	return raft
	
	
## 场上所有木筏，每块恰好一次
## **不要用 grid.values() 代替**：多格模块在 grid 里占多格，同一块会被数 N 次。
## 5×5 数 25 次的后果不是性能问题，是存档把同一模块写 25 条、读档变成 25 块重叠模块，
## 而且全程不报错，只是船凭空变重
## 子节点天然唯一，所以直接从场景树取，不另维护一份清单表——
## 那份表会在 place/remove/rebuild 三处都要同步，漏一处就是脏数据
func get_rafts() -> Array[Raft]:
	var result: Array[Raft] = []
	for child in get_children():
		if child is Raft and is_instance_valid(child):
			result.append(child as Raft)
	return result


## 收集场上所有核心木筏
## 判 is_core 而不是 auto_tick：弹射模块也会主动定时输出，
## 但它是普通模块，不能当成连通性搜索的根、也不能被当成可开关射击的核心
func get_cores() -> Array[Raft]:
	var cores: Array[Raft] = []
	
	for raft in get_rafts():
		if raft.config != null and raft.config.is_core:
			cores.append(raft)
			
	return cores


## 核心木筏的中心，**RaftManager 局部坐标**
## 船在世界里的位置就锚在这一点上（存档的 `core_position`）
##
## **为什么用核心而不是 `ship_bounds_center` 作锚点**：
## 包围盒中心会随布局漂移——船头多接一格，中心就跳 8px。
## 读档时「先摆位置、再挂模块」，包围盒在这两个时刻并不相同，
## 结果就是读档后整条船偏移，且不报错
##
## 核心理论上恒在且只有一块（`initial_layout` 保证），但**不能假设**：
## 布局被改坏时这里返回 ZERO 也比崩掉好，调用方负责兜底
func get_core_center() -> Vector2:
	var cores := get_cores()
	if cores.is_empty():
		return Vector2.ZERO
	return cores[0].get_center()
	
	
## 收集场上所有会主动定时输出的木筏（核心 + 弹射这类模块）
## 与 get_cores() 的区别：这里判 auto_tick，是「要开关射速」的范围；
## get_cores() 判 is_core，是「连通性根 / 不可拆 / 不进存档」的范围
## 两者不能合并——弹射既是自动输出，又要能被拆能存档
func get_tickers() -> Array[Raft]:
	var tickers: Array[Raft] = []
	
	for raft in get_rafts():
		if raft.config != null and raft.config.auto_tick:
			tickers.append(raft)
			
	return tickers


## 收集场上所有推进器
## 判 `is ThrusterState` 而不是查 config 字段：「是不是推进器」是**类**的问题，
## 做成字段就得每处问 `config.is_thruster()`，而那正是本轮要消掉的分叉。
## 将来加第三种推进器（比如 3×1 侧推）只需再写一个数据子类，这里一行都不用改
func get_thrusters() -> Array[Raft]:
	var thrusters: Array[Raft] = []
	
	for raft in get_rafts():
		var state := raft._current_state()
		if state is ThrusterState:
			thrusters.append(raft)
			
	return thrusters


## 一次算出三样：总质量、质心、转动惯量。方案 23.5 P3
##
## **必须按格子算，不能按模块算**：一块 5×5 是一个模块但占 25 格，
## 按模块算会把它当成质量 1，船体瞬间轻 25 倍，而且全程不报错，
## 只表现为「大模块越多船越灵活」这种反直觉手感
##
## 这里用 grid.keys() 而不是 get_rafts()：grid 每个格子条目恰好一次，
## 正好就是「一格一质量」要的东西。这是第二个允许用 grid.keys() 的地方
## （另一个是包围盒）
func refresh_physics() -> void:
	var cells := grid.keys()
	
	ship_mass = 0.0
	ship_centroid = Vector2.ZERO
	ship_bounds_center = Vector2.ZERO
	
	# 第一遍：总质量、质心（质量加权平均）、包围盒
	var min_cell := Vector2i.ZERO
	var max_cell := Vector2i.ZERO
	for i in cells.size():
		var c: Vector2i = cells[i]
		# 包围盒顺手在这里算：本来就要遍历全表，不另起一遍
		if i == 0:
			min_cell = c
			max_cell = c
		else:
			min_cell = Vector2i(mini(min_cell.x, c.x), mini(min_cell.y, c.y))
			max_cell = Vector2i(maxi(max_cell.x, c.x), maxi(max_cell.y, c.y))
		ship_mass += 1.0
		# 用格子的左下角而不是格心：质心是相对量，
		# 整体平移半个格对力臂没有影响，少一次 0.5 的加法也少一处口算
		ship_centroid += Vector2(c) * Raft.CELL_SIZE
	if ship_mass > 0.0:
		ship_centroid /= ship_mass
		# 包围盒中点。一格占 [c-0.5, c+0.5] 个格宽，所以包围盒中点就是 (min+max)/2
		# **这里和质心一样用左下角口径**：两者都偏移半格，相减时抵消，
		# 相机与存档都只用它的相对位置，绝对值不重要
		ship_bounds_center = Vector2(min_cell + max_cell) * 0.5 * Raft.CELL_SIZE
	
	# 第二遍：转动惯量 I = Σ m·r²
	# 必须等质心算完才能算，所以是两遍遍历而不是一遍
	ship_inertia = 0.0
	for cell in cells:
		var c: Vector2i = cell
		var r := Vector2(c) * Raft.CELL_SIZE - ship_centroid
		ship_inertia += r.length_squared()

	# 第三遍：边界碰撞用的合并矩形
	_bake_hull_rects(cells)


## 把整套格子贪心合并成若干轴对齐矩形，供边界碰撞查询
##
## **必须吃 `grid.keys()` 的格子表，不能吃 `get_rafts()`**：
## 5×5 模块在 grid 里有 25 个条目、在 get_rafts() 里只算 1 块。
## 传错了合并出来的形状只有 1/25 大小，船会大半个身子插进墙里，**且不报错**
##
## **坐标口径是格心**：一格占 `[c*CELL-8, c*CELL+8]`，与 Raft.get_center() 一致。
## ⚠️ 不要复用上面 `min_cell` 那套「左下角」口径，两者差半格 = 8 px，
## 症状是「船停在离墙面 8px 处」或嵌进墙 8px
func _bake_hull_rects(p_cells: Array) -> void:
	ship_hull_rects.clear()
	if p_cells.is_empty():
		return

	# 行优先贪心：从最左下的空格开始，先向右吃到头，再整段向下吃到头
	var visited: Dictionary[Vector2i, bool] = {}
	# **必须按 y 再按 x 排序**：贪心依赖「先扫到的一定是这块的左下角」，
	# 不排序会让同一个形状随 grid 的哈希顺序变来变去——不报错，
	# 只是每次进游戏合并出的矩形数不同，卡顿点随机
	var sorted: Array[Vector2i] = []
	for cell in p_cells:
		sorted.append(cell as Vector2i)
	sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)

	for cell in sorted:
		var c: Vector2i = cell
		if visited.has(c):
			continue

		# ① 向右扩：同一行上连续占用且未访问的最远 x
		var x1 := c.x
		while grid.has(Vector2i(x1 + 1, c.y)) \
				and not visited.has(Vector2i(x1 + 1, c.y)):
			x1 += 1

		# ② 向下扩：[x0, x1] 整段都占用且未访问才吃下一行，否则停
		var y1 := c.y
		while true:
			var row_ok := true
			for x in range(c.x, x1 + 1):
				var probe := Vector2i(x, y1 + 1)
				# ⚠️ 必须同时判「已访问」：只判 grid.has 会让一块
				# 已被上层矩形吃掉的格子再次进入新矩形，
				# 同一处接触被解算两次 → 冲量翻倍 → 撞墙后被弹飞很远
				if not grid.has(probe) or visited.has(probe):
					row_ok = false
					break
			if not row_ok:
				break
			y1 += 1

		# ③ 整片标记已访问
		for y in range(c.y, y1 + 1):
			for x in range(c.x, x1 + 1):
				visited[Vector2i(x, y)] = true

		# ④ 输出矩形。格心口径：(x0..x1) 的中心与跨度
		var size := Vector2(x1 - c.x + 1, y1 - c.y + 1) * Raft.CELL_SIZE
		var center := Vector2((c.x + x1) * 0.5, (c.y + y1) * 0.5) * Raft.CELL_SIZE
		ship_hull_rects.append(Rect2(center - size * 0.5, size))


## 从自己的子树里重建格子表
func rebuild() -> void:
	grid.clear()
	
	for raft in get_rafts():
		_register_cells(raft)
		
	_update_power()
		
		
## 把一块木筏登记到它占的每一格上
## 多格模块的每一格都指向同一实例，这样玩家点模块的任意一格都能拿到它
func _register_cells(raft: Raft) -> void:
	if not is_instance_valid(raft) or raft.config == null:
		return
	for cell_pos in Raft.occupied_cells(raft.cell, raft.config.size, raft.raft_rot):
		grid[cell_pos] = raft
		
		
## 把一块木筏从它占的每一格上擦掉
## 不能只擦 raft.cell：多格模块如果只擦锚点格，剩下的格子会残留指向已释放节点的悬空引用
func _unregister_cells(raft: Raft) -> void:
	if not is_instance_valid(raft):
		return
	# 用 grid 全表扫而不是按 occupied_cells 算：拆的时候配置可能已经变了，
	# 现算的格子集合未必等于当初登记的那批，扫一遍最稳，而且这操作不在热路径上
	for cell_pos in grid.keys():
		if grid[cell_pos] == raft:
			grid.erase(cell_pos)
			
			
func get_raft(cell: Vector2i) -> Raft:
	return grid.get(cell)


func has_raft(cell: Vector2i) -> bool:
	return grid.has(cell)
	
	
## 这一片格子是否全空。放置多格模块前必须整片判，不能只判锚点格
func is_area_free(p_cells: Array[Vector2i]) -> bool:
	for cell_pos in p_cells:
		if grid.has(cell_pos):
			return false
	return true
	
	
## 登记木筏并挂到自己下面
## 进树后 Raft._ready 会自己按 cell 摆位置
func place_raft(raft: Raft, cell: Vector2i) -> void:
	raft.cell = cell
	add_child(raft)
	# owner 指向船根，木筏里的 % 唯名访问才能解析到 BulletManager 等节点
	raft.owner = get_parent()
	_register_cells(raft)
	# 布局变了，连接图作废。这里只置标记不重建——
	# 拼船阶段每放一块就全船重建一遍完全是浪费，等进战斗时统一建一次
	_links_dirty = true
	raft.outputs.clear()
	# 布局变了，电网跟着重算（新模块接通电线就立刻有电 / 拆走模块线路就断）
	_update_power()
	
	
## 注销并销毁木筏，返回被删的节点供调用方回收它的配置
func remove_raft(cell: Vector2i) -> Raft:
	var raft: Raft = grid.get(cell)
	if raft == null:
		return null
		
	_unregister_cells(raft)
	# 被拆的木筏可能还是别人的下游，先断开所有指向它的连接
	_drop_links_to(raft)
	_links_dirty = true
	raft.queue_free()
	_update_power()
	return raft
	
	
## 断开所有指向 p_target 的连接，避免下游悬空
func _drop_links_to(p_target: Raft) -> void:
	for raft in get_rafts():
		for key in raft.outputs.keys():
			var link: RaftLink = raft.outputs[key]
			if link != null and link.to == p_target:
				raft.outputs.erase(key)


# ---- 能源系统：电线操作 ----

func has_wire(cell: Vector2i) -> bool:
	return wire_cells.has(cell)


## 这一片格子里是否有电线（放模块时不能压线）
func has_wire_in(p_cells: Array[Vector2i]) -> bool:
	for cell_pos in p_cells:
		if wire_cells.has(cell_pos):
			return true
	return false


func get_wire_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for c in wire_cells:
		result.append(c as Vector2i)
	return result


## 用一整份电线格表替换当前电线（读档时用）
func set_wire_cells(p_cells: Array) -> void:
	wire_cells.clear()
	for raw in p_cells:
		if raw is Vector2i:
			var cell: Vector2i = raw
			if not grid.has(cell):
				wire_cells[cell] = true
	_update_power()
	queue_redraw()


## 放一格电线。模块上 / 已有电线处不能放，返回是否放成
func add_wire(cell: Vector2i) -> bool:
	if wire_cells.has(cell) or grid.has(cell):
		return false
	wire_cells[cell] = true
	_update_power()
	queue_redraw()
	return true


func remove_wire(cell: Vector2i) -> bool:
	if not wire_cells.has(cell):
		return false
	wire_cells.erase(cell)
	_update_power()
	queue_redraw()
	return true


func clear_wires() -> void:
	if wire_cells.is_empty():
		return
	wire_cells.clear()
	_update_power()
	queue_redraw()


## HUD 用的电力汇总
func get_power_summary() -> Dictionary:
	return {
		"supply": _power_supply,
		"demand": _power_demand,
		"unpowered": _power_unpowered,
		"overloaded": _power_overloaded,
		"has_wire": not wire_cells.is_empty(),
		"has_generator": _power_has_generator,
	}


## 重新结算整张电网：哪些线带电、哪些模块有电
##
## 规则（与交接文档一致）：
## - 节点 = 全部电线格 + 发电机占的格；四向相邻才连通
## - 每个连通分量 = 一张电网：发电量 supply = 网内所有发电机 power_output 之和
## - 耗电 = 与网内任一电线格四向相邻的耗电模块的 power_draw 之和（多格模块只算一次）
## - 供电条件：supply > 0 且 demand <= supply；不满足则整张网断电（过载）
## - 耗电模块只要挨着任意一张带电的网就算有电
## - 核心与发电机永远算有电；没有挨着电线的耗电模块一律断电
func _update_power() -> void:
	wire_powered.clear()
	_power_overloaded = 0

	# ① 收集当前登记的模块（从 grid 反查，queue_free 中的旧节点不算）
	var rafts: Array[Raft] = []
	var seen_ids: Dictionary = {}
	for c in grid:
		var r: Raft = grid[c]
		if r == null or not is_instance_valid(r):
			continue
		var rid := r.get_instance_id()
		if seen_ids.has(rid):
			continue
		seen_ids[rid] = true
		rafts.append(r)

	# ② 发电机的占格集合 + 全船总发电 / 总耗电
	var gen_cells: Dictionary[Vector2i, bool] = {}
	var supply_total := 0.0
	var demand_total := 0.0
	for r in rafts:
		if r.config == null:
			continue
		if r.config.is_generator:
			supply_total += r.config.power_output
			for c in Raft.occupied_cells(r.cell, r.config.size, r.raft_rot):
				gen_cells[c] = true
		elif not r.config.is_core:
			demand_total += r.config.power_draw

	# ③ 网络节点 = 电线格 ∪ 发电机格
	var net: Dictionary[Vector2i, bool] = {}
	for c in wire_cells:
		net[c] = true
	for c in gen_cells:
		net[c] = true

	# ④ 逐张网 BFS。同一张网内每台发电机只计一次功率
	var visited: Dictionary[Vector2i, bool] = {}
	var powered_ids: Dictionary = {}     # 耗电模块 instance_id -> true（通电）
	for start in net:
		if visited.has(start):
			continue
		var queue: Array[Vector2i] = [start]
		visited[start] = true
		var comp_wire: Array[Vector2i] = []
		var comp_consumers: Dictionary = {}  # id -> true（本网内的耗电模块）
		var comp_gens: Dictionary = {}       # id -> true
		var supply := 0.0
		var demand := 0.0
		var head := 0
		while head < queue.size():
			var cell: Vector2i = queue[head]
			head += 1
			if wire_cells.has(cell):
				comp_wire.append(cell)
			if gen_cells.has(cell):
				var g: Raft = grid.get(cell)
				if g != null and g.config != null and g.config.is_generator:
					var gid := g.get_instance_id()
					if not comp_gens.has(gid):
						comp_gens[gid] = true
						supply += g.config.power_output
			# 四向邻居：网络格继续走，耗电模块记进本网
			for dir in Direction.DIRECTIONS:
				var n: Vector2i = cell + Vector2i(Direction.dir_to_vec2(dir))
				if net.has(n) and not visited.has(n):
					visited[n] = true
					queue.append(n)
				var nr: Raft = grid.get(n)
				if nr == null or nr.config == null or nr.config.is_core or nr.config.is_generator:
					continue
				var nid := nr.get_instance_id()
				if not comp_consumers.has(nid):
					comp_consumers[nid] = true
					demand += nr.config.power_draw
		var alive := supply > 0.0 and demand <= supply + 0.0001
		if supply > 0.0 and demand > supply + 0.0001:
			_power_overloaded += 1
		for cell in comp_wire:
			wire_powered[cell] = alive
		if alive:
			for id in comp_consumers:
				powered_ids[id] = true

	# ⑤ 写回每块模块的供电状态
	var unpowered := 0
	for r in rafts:
		if r.config == null:
			continue
		if r.config.is_core or r.config.is_generator:
			r.set_powered(true)
			continue
		var on := powered_ids.has(r.get_instance_id())
		r.set_powered(on)
		if not on:
			unpowered += 1

	_power_supply = supply_total
	_power_demand = demand_total
	_power_unpowered = unpowered
	_power_has_generator = supply_total > 0.0
	queue_redraw()


## 画电线：先于子节点（模块）绘制，所以线在模块下面
## 通电的线青色、断电的线暗红；挨着模块的格画半截接头到模块边上
func _draw() -> void:
	if wire_cells.is_empty():
		return
	var half_cell := Raft.CELL_SIZE * 0.5
	for c in wire_cells:
		var cell: Vector2i = c
		var center := Vector2(cell) * Raft.CELL_SIZE
		var on: bool = wire_powered.get(cell, false)
		var color := WIRE_ON_COLOR if on else WIRE_OFF_COLOR
		for dir in Direction.DIRECTIONS:
			var n: Vector2i = cell + Vector2i(Direction.dir_to_vec2(dir))
			if wire_cells.has(n):
				draw_line(center, Vector2(n) * Raft.CELL_SIZE, color, WIRE_WIDTH)
			elif grid.has(n):
				var r: Raft = grid[n]
				if r != null and is_instance_valid(r):
					var step := Vector2(Direction.dir_to_vec2(dir))
					draw_line(center, center + step * half_cell, color, WIRE_WIDTH)
		draw_circle(center, 2.2, color)
