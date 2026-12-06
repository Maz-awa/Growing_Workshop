class_name Raft
extends Entity
## 木筏的基类
## 行为与表现全部由 RaftConfig 决定，核心木筏也只是配置里 auto_tick = true 的一种
## 本体是 Area2D，只为「被子弹打中」存在；命中面固定 CircleShape2D，不吃缩放

const CELL_SIZE: float = 16.0
const DEFAULT_CONFIG := preload("res://_Project/raft/rafts/basic_raft/basic_raft_config.tres")
## 原型阶段的基础贴图，正式美术资源到位后替换
const DEFAULT_TEXTURE := preload("res://_Project/Arts/icon.svg")
## 默认表现状态脚本
const DEFAULT_VISUAL_STATE_PATH := "res://_Project/raft/visual_states/default_visual_state.gd"

## 端口三角的颜色，进出口共用
const ARROW_COLOR := Color(1.0, 1.0, 1.0, 0.9)
## 三角形边长占格子的比例
const ARROW_SIZE_RATIO: float = 0.3
## 中心盖板占格子的比例，比本体略小一圈
const CENTER_SIZE_RATIO: float = 0.5

## 木筏所使用的配置文件
@export var config: RaftConfig
## 木筏的船体内坐标
@export var cell: Vector2i = Vector2i.ZERO
## 木筏朝向，UP 视作未旋转方向
@export_enum("UP:1", "RIGHT:2", "DOWN:4", "LEFT:8") var raft_rot: int = Direction.UP:
	set(value):
		raft_rot = value
		rotation = _rot_to_angle(value)
		# 中心盖板不跟着木筏转，反向抵消
		if is_node_ready() and _center_sprite != null:
			_center_sprite.rotation = -rotation
		# 端口三角按本地方向画，转向后要重画
		if is_node_ready():
			queue_redraw()
			
## 是否允许发射，只对 auto_tick 的配置有效
var is_firing: bool = true
## 行为，State 子类（状态机或单个状态），config 没配时为空
var behavior: State
## 表现状态，不经过状态机，直接持有
var visual_state: RaftVisualState

## 世界方向出口 -> RaftLink，进入战斗时由 RaftManager.build_links() 建好
var outputs: Dictionary = {}
## 等待处理的上行数据，每物理帧由 _drain_inbox() 取空
var inbox: Array[Dictionary] = []

var _bullet_manager: BulletManager
## 帧调度队列：{ data, link, out_dir, frames_left }，到 0 就交付或发射
var _outbox: Array[Dictionary] = []
## 到下一次自动产出还剩的帧数
var _tick_left: int = 0
## 一拍的时长（帧）
var _interval_frames: int = 1

@onready var _body: Sprite2D = $Body
@onready var _center_sprite: Sprite2D = $Center


func _ready() -> void:
	if config == null:
		config = DEFAULT_CONFIG
		
	_apply_texture()
	
	position = Vector2(cell) * CELL_SIZE
	# 根节点保持白色：Area2D.modulate 会向下乘到 Body/Center 全部子节点，
	# 各处颜色由自己管，根节点不染
	modulate = Color.WHITE
	
	add_to_group(&"raft")
	
	_refresh_interval_frames()
	
	_refresh_center_sprite()
	_create_visual_state()
	
	behavior = _create_behavior()
	
	refresh_visuals()
	
	super()
	
	
func _physics_process(delta: float) -> void:
	if behavior != null:
		behavior.physics_update(delta)
		
	if visual_state != null:
		visual_state.physics_update(delta)
		
	_tick_outbox()
	_drain_inbox()
	_tick_interval()
	
	_on_physics_update(delta)
	
	
## 子类加自己的每帧逻辑就覆写这里，不要覆写 _physics_process
## 默认不做事；自动节拍已经由 _tick_interval() 统一驱动
func _on_physics_update(_delta: float) -> void:
	pass
		
		
## 换配置后刷新全部表现，拼船预览会调
func apply_config(p_config: RaftConfig) -> void:
	config = p_config
	_refresh_interval_frames()
	_apply_texture()
	_refresh_center_sprite()
	refresh_visuals()
	
	
## 按 config.run_interval 换算成帧数，换配置或初始时调
func _refresh_interval_frames() -> void:
	if config == null:
		_interval_frames = 1
		return
	_interval_frames = maxi(int(round(config.run_interval * Engine.physics_ticks_per_second)), 1)
	_tick_left = _interval_frames
	
	
## 模块被打中就等于玩家被打中（7.3.1）
## 伤害不看落点、不看是哪块模块，一律转投所属的船；模块本身没有血量，不掉落不消失
## 覆写 Entity.take_damage()
func take_damage(damage: Damage) -> float:
	var ship := _find_ship()
	if ship == null:
		return 0.0
	return ship.take_damage(damage)
	
	
## 沿父链找所属的船
## 不能用 get_parent()：木筏挂在 RaftManager 下，RaftManager 再挂在 Ship 下，
## 层级是 PlayerShip > RaftManager > Raft，直接父节点是个 Node2D，
## `get_parent() as Ship` 恒为 null，伤害会全部变成 0
func _find_ship() -> Ship:
	var node := get_parent()
	while node != null:
		if node is Ship:
			return node as Ship
		node = node.get_parent()
	return null
	
	
## 刷新自绘内容，四个方向的端口与箭头都在 _draw() 里画
func refresh_visuals() -> void:
	queue_redraw()
	
	
## 返回世界方向下这个端口是什么类型
func get_port_kind(world_dir: int) -> int:
	if config == null:
		return PortKind.NONE
	var local_dir := Direction.dir_rotate(world_dir, raft_rot, true)
	return config.get_port_kind(local_dir)
	
	
## 世界方向下是否有准入口
func can_enter(world_dir: int) -> bool:
	return get_port_kind(world_dir) == PortKind.INPUT
	
	
## 世界方向下是否有准出口
func can_exit(world_dir: int) -> bool:
	return get_port_kind(world_dir) == PortKind.OUTPUT
	
	
# ---- 舱内传递：纯逻辑，只有方法调用，不碰物理 ----

## 上游把数据交进来的唯一入口，由 RaftLink.deliver() 调
## 只做入队，不在这里处理：同一帧进来多颗也不会互相打断，按序排队
func receive_bullet(data: BulletData, in_dir: int) -> void:
	if data == null:
		return
		
	# 入口方向必须真的是 INPUT，否则说明连接图建错了，直接丢弃并报出来
	if not can_enter(in_dir):
		push_warning("木筏 %s：世界方向 %s 不是入口，拒绝了上游数据" % [name, Direction.to_str(in_dir)])
		return
		
	inbox.append({"data": data, "in_dir": in_dir})
	
	
## 每物理帧取空 inbox
## 不受 run_interval 限制：输入照收照处理，节拍只管模块自己的主动产出
func _drain_inbox() -> void:
	if inbox.is_empty():
		return
		
	# 先把队列换出来，避免处理过程中新进的数据在同一帧被重复消费
	var pending := inbox
	inbox = []
	
	for entry in pending:
		var data := entry["data"] as BulletData
		var in_dir := entry["in_dir"] as int
		_process_bullet(data, in_dir)
		
		
## 一块木筏对一颗数据的完整处理：先叠自身配置，再交行为状态决定去向
## 状态不调用 _send() / launch() 即为吸收——这是唯一表达「吸收」的方式
func _process_bullet(data: BulletData, in_dir: int) -> void:
	_apply_bullet_config(data)
	
	var current_state := _current_state()
	if current_state != null:
		current_state.output(data, in_dir)
	else:
		# 没配行为的模块（普通/强化/致密化等）走基类默认：所有出口各送一份
		# 少了这条分支，数据进 inbox 后会凭空消失
		_send_all(data)
		
		
## 根据木筏的 config 数据配置子弹的 data 数据
func _apply_bullet_config(data: BulletData) -> void:
	# 数值直接改在字段上，不再走 buff 列表
	# 先加算再乘算：加算流派的模块仍然能用，且倍率总是作用在「已加过的总量」上，
	# 顺序反过来会让「+0.4 之后再 ×1.2」和「×1.2 之后 +0.4」结果不一致，没法调数值
	data.energy = (data.energy + config.energy_delta) * config.energy_ratio
	data.armor_break = (data.armor_break + config.armor_break_delta) * config.armor_break_ratio
	data.move_speed *= config.speed_ratio
	# 弹丸数量至少留 1：减到 0 或负数会让发射端无从下手
	data.pellet_count = maxi(data.pellet_count + config.pellet_count_delta, 1)
	# 弹射次数同样兜住下界：负数会让 Bullet 把它当成「还能弹很久」
	data.ricochet_left = maxi(data.ricochet_left + config.ricochet_delta, 0)
	
	# 类型直接覆盖。颜色不在这里累积——BulletData.get_modulate() 一律显示类型色，
	# 保证「看着什么色就是什么弹」。曾经的累积染色会让霰弹红弹叠成红的追踪弹
	if config.bullet_type != null:
		data.bullet_type = config.bullet_type
		
	data.data_changed.emit()
	
	
## 把一个数据往某个世界方向送
## 有连接：n 帧后交给下游；无连接：n 帧后发射真实子弹
## 两种去向共用同一个帧队列，不另设计时
func _send(data: BulletData, world_out_dir: int) -> void:
	if data == null:
		return
		
	_play_transit(data, world_out_dir)
	
	var link: RaftLink = outputs.get(world_out_dir)
	_outbox.append({
		"data": data,
		"link": link,
		"out_dir": world_out_dir,
		"frames_left": _get_transit_frames(),
	})
	
	
## 按所有出口方向各送一份
## 基类默认行为，子类在自己的 output() 里可改成指定方向或干脆不调
func _send_all(data: BulletData) -> void:
	var dirs := get_output_dirs()
	if dirs.is_empty():
		return
		
	# 多路输出必须各拿一份深拷贝，否则下游改数值会互相写穿
	for index in dirs.size():
		var copy := data if index == dirs.size() - 1 else data.duplicate(true) as BulletData
		_send(copy, dirs[index])
		
		
## 所有出口的世界方向
func get_output_dirs() -> Array[int]:
	if config == null:
		return []
		
	var result: Array[int] = []
	for local_dir in config.get_dirs_of_kind(PortKind.OUTPUT):
		result.append(Direction.dir_rotate(local_dir, raft_rot))
	return result
	
	
## 推进帧队列，到 0 就执行交付或发射
func _tick_outbox() -> void:
	if _outbox.is_empty():
		return
		
	var finished: Array[Dictionary] = []
	
	for entry in _outbox:
		entry["frames_left"] = (entry["frames_left"] as int) - 1
		if (entry["frames_left"] as int) <= 0:
			finished.append(entry)
			
	for entry in finished:
		_outbox.erase(entry)
		_flush_output(entry)
		
		
## 一条出队的数据：连接还在就交给下游，否则从这一格射出去
func _flush_output(entry: Dictionary) -> void:
	var data := entry["data"] as BulletData
	var link := entry["link"] as RaftLink
	var out_dir := entry["out_dir"] as int
	
	if data == null:
		return
		
	# 连接可能因为下游被拆而失效，此时退回发射，数据不丢
	if link != null and link.deliver(data, Direction.opposite(out_dir)):
		return
		
	launch(data, out_dir)
	
	
## 把数据变成一颗真实子弹射出船体
## 通用方法：子类只调用，不自己实现发射
func launch(data: BulletData, world_out_dir: int) -> void:
	launch_at(data, Direction.dir_to_angle(world_out_dir))
	
	
## 按任意角度发射，用于「朝目标打」这类不走出入口的特例（重炮）
func launch_at(data: BulletData, p_angle: float) -> void:
	if data == null:
		return
		
	var bullet_manager := _get_bullet_manager()
	if bullet_manager == null:
		push_error("木筏 %s 找不到 BulletManager，无法发射" % name)
		return
		
	AudioManager.play_sfx(&"xjimix2", -26.0)
		
	# 船在移动，位置必须在发射这一刻取世界坐标
	bullet_manager.request_launch(
		data.duplicate(true) as BulletData,
		p_angle,
		global_position,
	)
	
	
## 一段连接的动画时长（帧），由 BulletManager 统一提供
func _get_transit_frames() -> int:
	var bullet_manager := _get_bullet_manager()
	if bullet_manager == null:
		return 1
	return maxi(bullet_manager.transit_frames, 1)
	
	
## 播一段纯贴图动画，只做表现，不携带数据
## 挂在船下用局部坐标，船移动时动画跟着走，不会与木筏错位
func _play_transit(data: BulletData, world_out_dir: int) -> void:
	var bullet_manager := _get_bullet_manager()
	if bullet_manager == null:
		return
	bullet_manager.play_transit(self, world_out_dir, data.get_modulate(), _get_transit_frames())
	
	
# ---- 自动节拍 ----

## 按 run_interval 驱动主动产出
## 整拍钳制：上一拍的数据还没走完就不开新拍，宁可少发也不排队堆积
## 「走完」的判据就是帧队列空了，所以钳制不需要额外维护状态
func _tick_interval() -> void:
	if config == null or not config.auto_tick or not is_firing:
		return
		
	if _tick_left > 0:
		_tick_left -= 1
		return
		
	_tick_left = _interval_frames
	
	if not _outbox.is_empty():
		return
		
	_emit_output()
	
	
## 主动产出一拍。默认就是给自己发一颗新数据，按所有出口送出
## 子类可覆写它做别的事（比如炮台只在攒够能量时打炮）
func _emit_output() -> void:
	_send_all(BulletData.new())
	
	
# ↓ 这玩意是ai写的 ↓
## 解析默认出口：配置的 default_out_dir 真的是 OUTPUT 就用它
## 否则报警并回退到 DIRECTIONS 顺序里的第一个出口
## 回退仅用于测试期兜底，正式版应改成配置校验
func _resolve_out_dir() -> int:
	if config == null:
		return Direction.NONE
		
	if config.is_default_out_valid():
		return config.default_out_dir
		
	var dirs := config.get_dirs_of_kind(PortKind.OUTPUT)
	var fallback := dirs[0] if not dirs.is_empty() else Direction.NONE
	
	push_warning("木筏 %s：默认出口 %s 不是出口，已回退为 %s" % [
		name,
		Direction.to_str(config.default_out_dir),
		Direction.to_str(fallback),
	])
	return fallback
	
	
## 把朝向换成贴图旋转角度，UP 为 0
func _rot_to_angle(p_rot: int) -> float:
	return Direction.dir_to_angle(p_rot) - Direction.dir_to_angle(Direction.UP)
	
	
## 背景贴图由预制体的 Body 提供，这里只补兜底与缩放
## 缩放写在 Body 上，本体的 scale 恒为 1：命中面是 CircleShape2D(6.4)，
## 若跟着根节点缩放，会被 0.125 的贴图比例压成 0.8，且随贴图分辨率漂移
## 缩放值统一走 TextureFit.calc_scale_max_side()，不在这里手算比例——
## 手算的地方一多，换贴图分辨率就必然漏改一处，显示就错了
func _apply_texture() -> void:
	if _body == null:
		return
		
	if _body.texture == null:
		_body.texture = DEFAULT_TEXTURE
		
	if _body.texture != null:
		_body.scale = TextureFit.calc_scale_max_side(_body.texture.get_size(), CELL_SIZE)
		
	# 背景不吃类型色，类型色在中心图上，见 _apply_center_tint()
	_body.modulate = Color.WHITE
	
	
## 中心图染上模块类型色
## 中心是模块的身份标识，类型色放这里才不会让整块木筏都变色
## 亮度恒定不随运行状态变：持有中的模块不需要呼吸光之类的反馈
func _apply_center_tint() -> void:
	if _center_sprite == null:
		return
		
	_center_sprite.modulate = config.modulate if config != null else Color.WHITE
	
	
## 四向端口：进出口都画三角，方向相反
## 注意：_draw() 画在自身局部坐标系里，根节点已经按 raft_rot 转过，
## 所以这里用本地方向，用世界方向会变成双重旋转
func _draw() -> void:
	if config == null:
		return
		
	for local_dir in Direction.DIRECTIONS:
		var kind := config.get_port_kind(local_dir)
		if kind == PortKind.NONE:
			continue
		_draw_port_triangle(Direction.dir_to_vec2(local_dir), kind == PortKind.OUTPUT)
		
		
## 端口三角：始终画在本方向那一侧，只有尖端朝向区分进出
## 出口尖端贴格子边缘朝外、根部朝格心；入口反过来，尖端朝格心
## 注意不能用「乘 -1」翻方向向量——那会把入口三角甩到对面去
func _draw_port_triangle(p_dir_vec: Vector2, p_is_output: bool) -> void:
	var arrow_len := CELL_SIZE * ARROW_SIZE_RATIO
	var half_len := arrow_len * 0.5
	# 两个基准点都落在本方向这一侧
	var outer := p_dir_vec * (CELL_SIZE * 0.5)
	var inner := p_dir_vec * (CELL_SIZE * 0.5 - arrow_len)
	
	var tip := outer if p_is_output else inner
	var base := inner if p_is_output else outer
	var perp := Vector2(-p_dir_vec.y, p_dir_vec.x) * half_len
	
	draw_colored_polygon(
		PackedVector2Array([tip, base + perp, base - perp]),
		ARROW_COLOR
	)
		
		
## 中心覆盖层：config.center_texture 可覆盖预制体自带的中心贴图
## 旋转反向抵消父级，保证盖板朝向不跟着木筏转
## 盖板比本体略小一圈（CENTER_SIZE_RATIO），看得出层次又不溢出到邻格
func _refresh_center_sprite() -> void:
	if _center_sprite == null:
		return
		
	# 没配就用预制体自己的贴图，再没有才兜底
	if config != null and config.center_texture != null:
		_center_sprite.texture = config.center_texture
	elif _center_sprite.texture == null:
		_center_sprite.texture = DEFAULT_TEXTURE
		
	if _center_sprite.texture == null:
		return
		
	_center_sprite.rotation = -rotation
	# 缩放必须跟着贴图分辨率算，写死 0.5 只在 128 见方的贴图上碰巧正确
	_center_sprite.scale = TextureFit.calc_scale_max_side(
		_center_sprite.texture.get_size(),
		CELL_SIZE * CENTER_SIZE_RATIO
	)
	# 换过中心图要重新染类型色，否则颜色还是上一张的
	_apply_center_tint()
	
	
## 建表现状态；优先级：config 里配的 > 默认
func _create_visual_state() -> void:
	var script: Script = null
	if config != null:
		script = config.visual_state_script
	if script == null:
		script = load(DEFAULT_VISUAL_STATE_PATH) as Script
		
	if script == null:
		return
		
	var state := script.new() as RaftVisualState
	if state == null:
		push_error("RaftConfig.visual_state_script 不是 RaftVisualState 的子类")
		return
		
	state.raft = self
	state.on_enter()
	visual_state = state
	
	
## 按 config 创建行为（状态机或单个状态）；没配时返回空，木筏只做基础端口路由
func _create_behavior() -> State:
	if config == null or config.behavior_script == null:
		return null
		
	var behavior := config.behavior_script.new() as State
	if behavior == null:
		push_error("RaftConfig.behavior_script 不是 State 子类")
		return null
		
	# 注入木筏引用
	if behavior is RaftStateMachine:
		(behavior as RaftStateMachine).raft = self
	elif behavior is RaftState:
		(behavior as RaftState).raft = self
		
	# 状态机要注册子状态
	if behavior is StateMachine:
		(behavior as StateMachine).state_scripts = config.state_scripts
		
	behavior.on_enter()
	
	return behavior
	
	
## 取当前行为里的 RaftState：状态机取当前子状态，单个状态就是它自己
func _current_state() -> RaftState:
	if behavior is StateMachine:
		return (behavior as StateMachine).get_current_state() as RaftState
	return behavior as RaftState
	
	
## 懒加载子弹管理器，避免在 _ready 阶段依赖节点顺序
func _get_bullet_manager() -> BulletManager:
	if _bullet_manager == null:
		_bullet_manager = %BulletManager as BulletManager
	return _bullet_manager
