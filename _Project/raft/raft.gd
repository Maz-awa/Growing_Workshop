class_name Raft
extends Entity
## 木筏的基类
## 行为与表现全部由 RaftConfig 决定
## auto_tick 决定「要不要自己定时产出」，is_core 决定「是不是船体核心」，两者独立
## 核心是 is_core = true 的那一种，同时也是 auto_tick = true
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
## 推进器喷口：喷口形状（喷管 / 凹槽）现在画在贴图里（`_Project/Arts/rafts/*_thruster_raft.png`），
## 这里只画喷焰。喷焰根部宽度与喷口厚度同比例；同时决定静止短焰的宽度
const NOZZLE_THICK_RATIO: float = 0.2

## ---- 炮塔（底座之上可旋转的部件，见 RaftConfig.has_turret）----
## 炮口到模块中心的距离占格子的比例（0.5 格 = 8 世界像素），
## 与占位炮塔的炮口位置（raft_turret.gd 的 BARREL_TIP）对齐
const TURRET_MUZZLE_OFFSET_RATIO: float = 0.5
## 炮塔与目标方向夹角小于这个值才开火（弧度，约 3°）。
## 炮塔朝哪、子弹就往哪飞：还在转的时候不开火，等下一颗弹药 / 下一帧再试，
## 否则会出现「炮管还朝左、子弹已经朝右飞」的错位
const TURRET_AIM_TOLERANCE: float = 0.0524
## 通用炮塔基础散射（度，± 范围）：除速射炮（自带 ±10° 散布）与近防炮
## （自带 50°→10° 收束散射）外，所有炮塔武器开火都叠加这 ±5° 随机偏角。
## 火雨覆盖炮的落点本身已是半径 120px 随机，不走这条基础散射
const TURRET_SPREAD_DEG: float = 5.0
## 激光炮：光束脚本与最大长度（世界像素）。激光不是 Bullet，不经过 BulletManager，
## 也不吃弹药链的伤害倍数，伤害在发射瞬间由激光模块按「每 1 能量折算多少伤害」算好后传进来
const LASER_BEAM_SCRIPT_PATH: String = "res://_Project/bullet/actual/laser_beam.gd"
const LASER_BEAM_LENGTH: float = 1200.0
## 超级武器·五芒激光阵：持续旋转光束的脚本路径
const ROTATING_LASER_SCRIPT_PATH: String = "res://_Project/bullet/actual/rotating_laser_array.gd"

## ---- 喷口动画（纯表现，不进物理）----
## 火焰长度占格子比例（推力满时）。**取 0.8 不是 1.1**：
## 超过 1 格会盖住相邻模块，1×1 推进器密集排布时糊成一片橙色
const FLAME_LENGTH_RATIO: float = 0.8
## 火焰抖动的基频（Hz）与幅度（占长度比例）
## 18Hz 是「火苗窜动」的观感下限，再低就像在做慢动作
const FLAME_FLICKER_HZ: float = 18.0
const FLAME_FLICKER_AMPLITUDE: float = 0.22
## 火焰尖端横向摆动的幅度（占长度比例）
const FLAME_SWAY_AMPLITUDE: float = 0.12
## 外焰偏红、内焰偏白黄，两层叠出温度梯度
const FLAME_COLOR_OUTER := Color(1.0, 0.42, 0.10, 0.55)
const FLAME_COLOR_INNER := Color(1.0, 0.86, 0.38, 0.90)
## 静止（不喷火）时也画一簇短焰：玩家反馈「图标要一眼看出是发动机喷口」，
## 只靠贴图上的喷管不够。短、半透明、慢呼吸，读作待机而不是在出力
const FLAME_IDLE_LENGTH_RATIO: float = 0.34
const FLAME_IDLE_BREATH_HZ: float = 1.2
const FLAME_IDLE_BREATH_AMPLITUDE: float = 0.16
const FLAME_IDLE_SWAY_HZ: float = 1.6
const FLAME_IDLE_SWAY_AMPLITUDE: float = 0.08
const FLAME_COLOR_IDLE_OUTER := Color(1.0, 0.45, 0.14, 0.42)
const FLAME_COLOR_IDLE_INNER := Color(1.0, 0.80, 0.36, 0.62)
## 多格推进器（大推进器 2×2）贴图上画了 3 个喷口，喷焰也跟着分 3 簇：
## 簇间距占格子比例、单簇底宽相对单喷口缩窄的比例
const FLAME_COUNT_LARGE: int = 3
const FLAME_SPACING_RATIO: float = 0.5
const FLAME_LARGE_BASE_SCALE: float = 0.62
## 静止态每隔几帧重绘一次。静止短焰的呼吸约 1.2Hz，60fps 采样属于 50 倍过采样，
## 6 帧（10fps）下一个周期仍有 8 个采样点，看不出台阶，重绘量降到 1/6
const NOZZLE_IDLE_REDRAW_EVERY: int = 6


# ---- 静态几何：不依赖实例，拼船校验拿虚拟落位直接算 ----
#
# 全静态是因为这些公式的调用方常常还没有木筏实例：
# BuildInteraction 判「能不能放」时手上只有一个 (config, rot)，没有节点。
# 写进实例方法就只能先造一个假木筏，那是自找的麻烦。

## 旋转后的尺寸。非正方形转 90° 要交换长短边
static func rotated_size(p_size: Vector2i, p_rot: int) -> Vector2i:
	if p_rot == Direction.UP or p_rot == Direction.DOWN:
		return p_size
	return Vector2i(p_size.y, p_size.x)
	
	
## 木筏在世界里的中心坐标
## 尺寸自己先过 rotated_size：非正方形转 90° 后占的是 h×w，
## 传未旋转的 size 会让中心偏到旁边半格去，只有正方形恰好看不出来
## 1×1 时 (size - ONE) 是零，退化成 Vector2(cell) * CELL_SIZE，与旧版逐位相等
func get_center() -> Vector2:
	var size := rotated_size(get_size(), raft_rot)
	return Vector2(cell) * CELL_SIZE + Vector2(size - Vector2i.ONE) * CELL_SIZE * 0.5
	
	
## 占用的全部格子，锚点是旋转后包围盒的左上格
static func occupied_cells(p_cell: Vector2i, p_size: Vector2i, p_rot: int) -> Array[Vector2i]:
	var size := rotated_size(p_size, p_rot)
	var result: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			result.append(p_cell + Vector2i(x, y))
	return result
	
	
## 第 seg 个面段在本地方向下的格偏移，未旋转
## 索引沿边界**顺时针绕行**：UP 西→东、RIGHT 北→南、DOWN 东→西、LEFT 南→北。
## 这个约定不是为了好看，是为了旋转时索引不动：
## 顺转 90° 只是边换到下一条，seg 保持原值，
## 换成「所有边都从左往右数」的直觉写法，旋转时一半的边索引会反转，
## 那时 can_exit 里就得多一个「这条边是横是竖、转了几档」的分支，
## 错了以后表现为「某些模块转一下就不通」，且不报错
static func segment_local_cell(p_local_dir: int, p_seg: int, p_size: Vector2i) -> Vector2i:
	match p_local_dir:
		Direction.UP:
			return Vector2i(p_seg, 0)
		Direction.RIGHT:
			return Vector2i(p_size.x - 1, p_seg)
		Direction.DOWN:
			return Vector2i(p_size.x - 1 - p_seg, p_size.y - 1)
		Direction.LEFT:
			return Vector2i(0, p_size.y - 1 - p_seg)
	return Vector2i.ZERO
	
	
## 未旋转的本地格偏移 → 旋转后的相对格偏移
## 必须按 size 算而不是只看 rot：w×h 的网格转 90° 会变成 h×w，
## 漏掉换边这一步，非正方形模块的 DOWN / LEFT 面段会算到格子外面去
## 旋转数学只在这里写一份，占位、面段、邻格三处都调它
static func rotate_cell_offset(p_local: Vector2i, p_rot: int, p_size: Vector2i) -> Vector2i:
	match p_rot:
		Direction.RIGHT:
			return Vector2i(p_size.y - 1 - p_local.y, p_local.x)
		Direction.DOWN:
			return Vector2i(p_size.x - 1 - p_local.x, p_size.y - 1 - p_local.y)
		Direction.LEFT:
			return Vector2i(p_local.y, p_size.x - 1 - p_local.x)
	return p_local
	
	
## 第 seg 个面段所在的世界格。建图和拼船校验都用它，保证算出来的格子一致
static func segment_world_cell(p_cell: Vector2i, p_size: Vector2i, p_rot: int,
		p_world_dir: int, p_seg: int) -> Vector2i:
	var local_dir := Direction.dir_rotate(p_world_dir, p_rot, true)
	var local := segment_local_cell(local_dir, p_seg, p_size)
	return p_cell + rotate_cell_offset(local, p_rot, p_size)


## 木筏所使用的配置文件
@export var config: RaftConfig
## 木筏的船体内坐标，**锚点**：旋转后包围盒的左上格
## 1×1 时它同时是唯一那格与矩形的左上角，语义与旧版完全一致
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
		# 组装时转模块（Q/E）：炮塔默认「朝底座前方」（本地 UP 的世界方向），跟着回正；
		# 航行中炮塔由 _tick_turret() 自己追目标，不经过这个 setter
		if is_node_ready() and _turret_node != null and config != null and config.has_turret:
			turret_angle = global_rotation - PI * 0.5
			_turret_node.global_rotation = turret_angle
			
## 是否允许发射，只对 auto_tick 的配置有效（核心与弹射模块都受它管）
var is_firing: bool = true

## **总闸**：为 false 时整个模块不跑任何逻辑（不造弹、不转发、不结算、不烧燃料）
##
## 与 `is_firing` 的分工：
##   `is_firing` 只停「定时产出」，被动模块（转化 / 护盾）照常处理流进来的弹药；
##   这一个把 `_physics_process` 整段拦住，覆盖**全部**模块。
##
## 组装时关掉它：玩家一边拼船一边有模块在结算金币 / 推船 / 消费弹药，
## 拼出来的东西跟放下去的瞬间对不上，而界面上看不出任何异常。
## 停在 `_physics_process` 入口而不是逐个模块加判断：漏一个模块就是它还在偷偷跑。
var logic_enabled: bool = true
## 行为，State 子类（状态机或单个状态），config 没配时为空
var behavior: State
## 表现状态，不经过状态机，直接持有
var visual_state: RaftVisualState

## 模块默认弹药存放上限（输入队列 + 滞留输出）；实际值由 RaftConfig.ammo_capacity 覆盖
## 传送带在各自配置里设为 1，其余模块默认 3
const MAX_INBOX: int = 3
## 弹药最多经过的加工类模块数量；进入第 6 个加工模块时直接销毁
const MAX_PROCESSED_MODULES: int = 5
## 滞留输出的重试模式：全部可用出口（复制）/ 单个指定出口
const RETAIN_MODE_ALL: int = 0
const RETAIN_MODE_SINGLE: int = 1

## 被动模块（auto_tick = false）两次输出之间的最小间隔，单位为秒
## 被动模块收到就转发，同一帧进来多颗会一起冲出去：动画叠成一片、
## 音效叠成一团糊音，看着听着都分不出到底打了几发。
## 限成每 0.1 秒触发一次，队列照收，只是排得慢一点——
## 上游是核心的产出节拍（每 0.5 秒一颗，合 2 颗/秒），远低于 10 颗/秒，
## 所以限流不会让被动模块积压，只是把同一帧的爆发摊开
const PASSIVE_INTERVAL: float = 0.1

## 敌人的分组名，EnemyShip 在 `_on_ready` 里加的就是它
## 场上有没有敌人全靠这个组判断：没有敌人就不发射真实子弹（见 `_launch_cooled`）
const ENEMY_GROUP: StringName = &"entity_enemy"

## 世界方向出口 -> RaftLink，进入战斗时由 RaftManager.build_links() 建好
var outputs: Dictionary = {}
## 哪些输入面段已经接上上游，key = Vector2i(世界方向, 面段)
## 由 RaftManager.build_links() 唯一写入，绘制时只读
var connected_inputs: Dictionary = {}
## 是否隐藏未连接的输入口
## **组装场景必须 false**（全部显示，玩家要看着接口拼船）；
## **航行场景由 build_links() 置 true**（在跑，死口不该显示）
var hide_unconnected_inputs: bool = false
## 收到的上行数据。被动模块按节拍取走转发；节拍模块把它当自身的弹药队列
var inbox: Array[Dictionary] = []
## 已经在本模块确认进入、但还在飞行中的弹药预约数（目标端计数）
var _reserved_incoming: int = 0
## 按输入口拆分的预约数（融合器这类分口容量模块用）
var _reserved_incoming_by_dir: Dictionary = {}
## 已加工、但所有目标都满而滞留在本模块的输出弹药
var _retained_output: Array[Dictionary] = []

## 推进器未配按键时的红色外沿标记，由 ThrusterKeyPanel 每帧刷新
## **画外沿不整体染色**：整体染色会和 9 种模块类型色抢位置，
## 玩家会看不出这到底是什么模块。外沿描边不动内部
var key_unbound: bool = false

## 喷口动画的时钟（秒），累积真实时间
## **必须自己累加并每帧 `queue_redraw()`**：`_draw()` 不会自己刷新，
## 光改这个值而不请求重绘，火焰会定格成一张静态三角
var _nozzle_time: float = 0.0

## 上一次绘制「持有弹药」标记时的数量，用来避免每帧无意义重绘
var _shown_ammo_count: int = -1

## 物理悬空标记（方案 22.4 S7）：拆掉中间块后与核心断开的模块
## 只影响显示，**不影响质量与推力**——加 `if is_orphan: skip` 会让
## 「拆错了船反而更轻更灵活」，错误状态有奖励是设计事故
## 由 `BuildInteraction.refresh_orphan_marks()` 唯一写入，**改标记必须 queue_redraw()**
var is_orphan: bool = false

var _bullet_manager: BulletManager
## 帧调度队列：{ data, link, out_dir, frames_left }，到 0 就交给下游
var _outbox: Array[Dictionary] = []
## 到下一次自动产出还剩的帧数
var _tick_left: int = 0
## 一拍的时长（帧）
var _interval_frames: int = 1

## 到下一次允许被动输出还剩的帧数
## 与 _tick_left 分开计：那个是「主动节拍」的倒计时，这个是「被动转发」的限流。
## 一个模块只可能是其中一种（auto_tick 决定），两套计时不会同时起作用
var _passive_left: int = 0
## 被动输出间隔的帧长，按 PASSIVE_INTERVAL 换算
var _passive_interval_frames: int = 1

## 到下一次允许发射还剩的帧数
## 现在所有武器都从炮塔开火，一块模块共用 Direction.NONE 一个档位；
## 字典仍按档位存，是为了将来若有模块要拆档位（多炮口）时判定逻辑不用重写
## key 是冷却档位：武器开火 / launch_at 用 Direction.NONE
var _fire_left: Dictionary = {}
## 发射节拍的帧长，按 config.fire_interval 换算，换配置时刷新
var _fire_interval_frames: int = 1

@onready var _body: Sprite2D = $Body
@onready var _center_sprite: Sprite2D = $Center

## 炮塔当前的世界朝向（弧度，0 = 朝右，+X）。只有 `config.has_turret` 的模块会
## 转动它；**独立于底座朝向**——船体旋转时炮塔保持世界空间里的瞄准方向
var turret_angle: float = 0.0
## 预制体里的 `Turret` 子节点（炮塔的可旋转部件）；非武器模块没有这个节点，为 null
var _turret_node: Node2D = null
## 炮塔瞄准覆盖（近防炮用）：true 时 `_turret_target_angle()` 直接返回这里记录的角度，
## 不按「左键 / 最近敌人 / 回正」三选一。目标消失时必须由调用方传 false 清掉
var _turret_override_enabled: bool = false
var _turret_override_angle: float = 0.0
## 生命哀叹者等模块给相邻攻击模块叠加的单发固定伤害
var flat_damage_bonus: float = 0.0
## 核电池等模块给相邻攻击模块的伤害光环，key = 来源模块实例 id
var _damage_aura_bonuses: Dictionary = {}
## 反转等模块锁定目标的优先覆写
var _fixed_turret_target: Node2D = null


## 建实例：按 cell 定位到矩形中心 → 算节拍 → 建表现与行为 → 按尺寸换命中面
## **根节点 modulate 保持白色**：Area2D 的调制会向下乘给 Body/Center，颜色由各自管
func _ready() -> void:
	if config == null:
		config = DEFAULT_CONFIG
		
	_apply_texture()
	
	# 定位到矩形中心。1×1 时与旧的 Vector2(cell) * CELL_SIZE 相等，
	# 所以现有全部模块的位置逐像素不变
	position = get_center()
	# 根节点保持白色：Area2D.modulate 会向下乘到 Body/Center 全部子节点，
	# 各处颜色由自己管，根节点不染
	modulate = Color.WHITE
	
	add_to_group(&"raft")
	
	_refresh_interval_frames()
	
	_refresh_center_sprite()
	_init_turret()
	_create_visual_state()
	
	behavior = _create_behavior()
	
	_refresh_hit_shape()
	refresh_visuals()
	
	super()
	
	
## 每帧顺序固定，不能调换：
## 喷口动画（纯表现，过闸之前）→ 逻辑总闸 → 行为/表现 → 出队 → 入队 → 节拍 → 冷却 → 子类钩子
## **喷口动画故意放在总闸之前**：组装期整块停逻辑，但那正是玩家要看喷口朝向的时候
func _physics_process(delta: float) -> void:
	# 喷口动画**故意放在总闸之前**：它是纯表现，不属于「模块运行」。
	# 放闸后就只有航行期才动，而组装期正是玩家要看清喷口朝哪边的时候
	_tick_nozzle_anim(delta)

	# ⚠️ **组装期总闸**，拦住下面全部逻辑。
	# 少拦一处（比如只拦 _tick_interval）就会漏掉被动模块的结算与推力消费
	if not logic_enabled:
		return

	# 炮塔转向放在各模块行为/开火之前：同一帧里开火用的就是这一帧最新的炮塔朝向
	_tick_turret(delta)

	if behavior != null:
		behavior.physics_update(delta)
		
	if visual_state != null:
		visual_state.physics_update(delta)
		
	_tick_outbox()
	_retry_retained_outputs()
	_drain_inbox()
	_tick_interval()
	
	# 发射冷却在这里递减，而不是在发射入口里靠时间戳算：
	# 工程约定时间一律用整数帧，帧计数天然与物理帧同步，不会因掉帧漂移
	# 唯一的写入点是 `_begin_launch()` 的 `_fire_left[p_slot] = _fire_interval_frames`
	_tick_fire_cooldowns()

	_on_physics_update(delta)
	_tick_held_ammo_visual()


## 发射冷却倒计时。按档位（现在只有 NONE）各自递减，互不抢占
## 单独成函数而不是留在 `_physics_process` 里内联：那段主流程已经够长
func _tick_fire_cooldowns() -> void:
	for slot in _fire_left:
		var left: int = _fire_left[slot]
		if left > 0:
			_fire_left[slot] = left - 1
	
	
## 子类加自己的每帧逻辑就覆写这里，不要覆写 _physics_process
## 默认不做事；自动节拍已经由 _tick_interval() 统一驱动
func _on_physics_update(_delta: float) -> void:
	pass


## 传送带等模块持有弹药时，数量变化才请求重绘
func _tick_held_ammo_visual() -> void:
	if config == null or not config.show_held_ammo:
		return
	var held := get_stored_ammo_count()
	if held == _shown_ammo_count:
		return
	_shown_ammo_count = held
	queue_redraw()


## 取当前持有的第一颗弹药，用于给传送带上的弹药标记取色
func _get_first_held_ammo() -> BulletData:
	if not inbox.is_empty():
		var inbox_entry: Dictionary = inbox[0]
		return inbox_entry.get("data") as BulletData
	if not _retained_output.is_empty():
		var retained_entry: Dictionary = _retained_output[0]
		return retained_entry.get("data") as BulletData
	return null


## 喷口动画的驱动。**纯表现，不碰物理也不读逻辑状态机**
##
## ⚠️ **只有推进器才推进时钟并请求重绘**：`_draw()` 里画的是全量端口三角，
## 整条船几十块每帧 `queue_redraw()` 等于每帧重算一遍所有几何。
## 非推进器一块都不重绘，开销为零
##
## ⚠️ **静止态分频重绘**（方案「物理模拟性能方案」§4.2）：静止短焰呼吸约 1.2Hz，
## 60fps 采样是 50 倍过采样，而每帧重绘付的是**全量端口三角**的重传代价
## （为了一小簇喷焰）。10fps（每 6 帧一次）下一个呼吸周期仍有 8 个采样点，
## 看不出台阶；出力态照旧每帧，火焰抖动不受影响。
## **时钟仍然每帧累加**：分的是重绘频率不是相位，否则动画会一顿一顿地走
func _tick_nozzle_anim(delta: float) -> void:
	var state := _current_state()
	if not (state is ThrusterState):
		return
	_nozzle_time += delta
	if (state as ThrusterState).is_burning() \
			or Engine.get_physics_frames() % NOZZLE_IDLE_REDRAW_EVERY == 0:
		queue_redraw()
		
		
## 换配置后刷新全部表现，拼船预览会调
func apply_config(p_config: RaftConfig) -> void:

	config = p_config
	_refresh_interval_frames()
	_apply_texture()
	_refresh_center_sprite()
	# 换配置可能换了尺寸，命中面要跟着换。放在 refresh_visuals 之前，
	# 保证重建出来的画面和命中面同一次刷新到位
	_refresh_hit_shape()
	_shown_ammo_count = -1
	refresh_visuals()
	
	
## 按 config 把两个节拍都换算成帧数，换配置或初始时调
## 逻辑节拍 run_interval 管链内进出，发射节拍 fire_interval 管射出船体，
## 两套独立计数，互不影响
func _refresh_interval_frames() -> void:
	# 被动输出间隔是常量，与 config 无关，所以放在空判断之前算
	_passive_interval_frames = maxi(int(round(PASSIVE_INTERVAL * Engine.physics_ticks_per_second)), 1)
	_passive_left = 0
	if config == null:
		_interval_frames = _passive_interval_frames
		_fire_interval_frames = _passive_interval_frames
		return
	# 所有模块的所有输出通道都有 0.1s 下限，配置写更小也无效：
	# 被动通道由 _drain_inbox 直接按 _passive_interval_frames 限流；
	# 主动通道（auto_tick）走 _interval_frames，射出船体走 _fire_interval_frames，
	# 这两条以前只兜到 1 帧，配成 0.01s 就会每帧触发，
	# 动画和音效叠成一团糊音，还会让上游 2 颗/秒的产量瞬间冲出去
	# 生产模块（generates_ammo）的生产速度受“生产加速”额外奖励影响
	var production_scale := RunBuffs.production_speed_multiplier() if config.generates_ammo else 1.0
	var production_interval := config.run_interval / maxf(production_scale, 0.01)
	_interval_frames = maxi(
		int(round(production_interval * Engine.physics_ticks_per_second)),
		_passive_interval_frames
	)
	_tick_left = _interval_frames
	_fire_interval_frames = _compute_fire_interval_frames()
	_fire_left.clear()


## 额外奖励改变生产速度/冷却后，重新计算所有节拍
func refresh_run_buff_timings() -> void:
	_refresh_interval_frames()


## 按当前增益 + 职业 + 传家宝实时算一次发射间隔帧数。
## 冷却在每次真正开火时才写，所以商人花费金币、超武数量变化后不需要重建木筏也会生效。
func _compute_fire_interval_frames() -> int:
	if config == null:
		return 1
	var interval := config.fire_interval * RunBuffs.fire_rate_multiplier()
	if RunModifiers.is_weapon_module(config):
		interval *= RunModifiers.weapon_attack_interval_factor()
	# 魔鬼所享与第一类永动机的冷却缩减；只改冷却计时，不改每过 X 秒的 run_interval 周期
	interval *= module_cooldown_multiplier()
	# 冷却下限 1 帧：速射炮满储能 0.05s 一发不能被地板卡到 0.1s
	return maxi(int(round(interval * Engine.physics_ticks_per_second)), 1)


## 模块当前储能（供第一类永动机读取）；没有储能池的模块返回 0
func get_module_energy() -> float:
	var state := _current_state()
	if state == null:
		return 0.0
	return state.get_heirloom_energy()


## 第一类永动机的伤害倍率：按模块当前储能分档
func module_damage_multiplier() -> float:
	if not RunModifiers.has_heirloom(RunModifiers.HEIRLOOM_FIRST_PERPETUAL):
		return 1.0
	var energy := get_module_energy()
	if energy >= 200.0:
		return 1.5
	if energy >= 50.0:
		return 1.05
	return 1.0


## 模块冷却倍率：魔鬼所享 -25%，第一类永动机按当前储能再 -10% / -20%；
## 额外奖励“超频装填”只把攻击类模块的冷却再减半
func module_cooldown_multiplier() -> float:
	var reduction := RunModifiers.devil_feast_cooldown_reduction()
	if RunModifiers.has_heirloom(RunModifiers.HEIRLOOM_FIRST_PERPETUAL):
		var energy := get_module_energy()
		if energy >= 200.0:
			reduction += 0.20
		elif energy >= 100.0:
			reduction += 0.10
	var multiplier := 1.0 - reduction
	# 额外奖励“超频装填”：仅攻击模块的冷却减半（无人机基站也属于武器类）
	if config != null and (config.can_fire or RunModifiers.is_weapon_module(config)):
		multiplier *= RunBuffs.attack_cooldown_multiplier()
	return maxf(0.05, multiplier)


## 生物发电电池等外部给模块加储能；没有储能池的模块忽略
func add_module_energy(p_amount: float) -> void:
	if p_amount <= 0.0:
		return
	var state := _current_state()
	if state != null:
		if state.has_energy_storage():
			p_amount *= RunBuffs.stored_energy_gain_multiplier()
		state.add_heirloom_energy(p_amount)
	
	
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


## 公开版：给光束等外部系统判断这块模块属于哪个阵营（_find_ship 不对外）
func get_owner_ship() -> Ship:
	return _find_ship()
	
	
## 刷新自绘内容，四个方向的端口与箭头都在 _draw() 里画
func refresh_visuals() -> void:
	queue_redraw()
	
	
## 这块木筏的尺寸，配置缺失时按 1×1 兜底
## 兜底是必要的：预制体被单独打开预览时 config 可能是空的，不能因此算出零尺寸
func get_size() -> Vector2i:
	if config == null:
		return Vector2i.ONE
	return config.size
	
	
## 返回世界方向下这个端口是什么类型
## 只回答「这条边上有没有这个类型的口」，不区分面段。
## 需要面段精度的地方（建图、发射、绘制）用 get_segment_kind
func get_port_kind(world_dir: int) -> int:
	if config == null:
		return PortKind.NONE
	var local_dir := Direction.dir_rotate(world_dir, raft_rot, true)
	return config.get_port_kind(local_dir)
	
	
## 世界方向下第 seg 个面段是什么类型
func get_segment_kind(world_dir: int, p_seg: int) -> int:
	if config == null:
		return PortKind.NONE
	var local_dir := Direction.dir_rotate(world_dir, raft_rot, true)
	return config.get_segment_kind(local_dir, p_seg)
	
	
## 世界方向下这条边有几个面段，等于该方向的边长
## UP / DOWN 走宽（旋转后的 x），LEFT / RIGHT 走高（旋转后的 y）
func get_segment_count(world_dir: int) -> int:
	var size := rotated_size(get_size(), raft_rot)
	if world_dir == Direction.UP or world_dir == Direction.DOWN:
		return size.x
	return size.y
	
	
## 世界方向下第 seg 个面段正对的邻格
func get_segment_neighbor_cell(world_dir: int, p_seg: int) -> Vector2i:
	var size := get_size()
	var here := segment_world_cell(cell, size, raft_rot, world_dir, p_seg)
	return here + Vector2i(Direction.dir_to_vec2(world_dir))
	
	
## 第 seg 个出口面段的位置：那格自己的几何中心
## 返回的是 RaftManager 坐标系（既是 Raft 的父坐标系，也是 transit_root 的坐标系）
##
## **子弹出生点与动画起点都取它**，两个值必须逐像素相同，
## 否则看到的是「弹从 A 点出去、动画从 B 点起飞」。
##
## 用「那一格的格心」，不是格边中点也不是整个模块的几何中心：
## - 格边中点会让弹贴在最外沿，视觉上有半格悬在模块外面；
## - 整个模块的几何中心对多格模块来说离出口可能好几格远，
##   5×5 的第 3 段从正中心射出会像从模块内部穿出来；
## - 格心两头都对：1×1 时正好等于模块中心（与改造前逐像素相同，零回归），
##   多格时每个面段各在自己那格的中心（2×1 的两个口相距一格，不叠在一起）
func get_segment_pos(world_dir: int, p_seg: int) -> Vector2:
	var cell_pos := segment_world_cell(cell, get_size(), raft_rot, world_dir, p_seg)
	return Vector2(cell_pos) * CELL_SIZE
	
	
## 格子 p_cell 落在我这条边上时，它是第几段；不在那条边上返回 -1
## p_cell 是「我方那个面段正对的邻格」，而邻方本来就占着那一格，
## 所以它同时也是邻方在这一侧边上的格子，直接拿它算偏移即可，不要再加减方向
##
## **咬合判定必须走它**：两块木筏尺寸不同时，段号根本不对齐。
## 我方 5 格宽的第 3 段正对的是邻格 X，而邻方那块 1×1 只有一个第 0 段，
## 直接拿我方的 seg 去问邻方，会问到一个不存在的面段，
## 结果是「接得上却判成接不上」，且只在两块尺寸不等时才出现
func get_segment_facing(p_world_dir: int, p_cell: Vector2i) -> int:
	var size := rotated_size(get_size(), raft_rot)
	var offset := p_cell - cell
	if offset.x < 0 or offset.y < 0 or offset.x >= size.x or offset.y >= size.y:
		return -1
	# 还要确认这格确实落在这个方向的那条边上，否则算出来的段号没有意义
	match p_world_dir:
		Direction.UP:
			return offset.x if offset.y == 0 else -1
		Direction.DOWN:
			return size.x - 1 - offset.x if offset.y == size.y - 1 else -1
		Direction.RIGHT:
			return offset.y if offset.x == size.x - 1 else -1
		Direction.LEFT:
			return size.y - 1 - offset.y if offset.x == 0 else -1
	return -1
	
	
## 世界方向下是否有准入口
func can_enter(world_dir: int) -> bool:
	return get_port_kind(world_dir) == PortKind.INPUT
	
	
## 世界方向下是否有准出口
func can_exit(world_dir: int) -> bool:
	return get_port_kind(world_dir) == PortKind.OUTPUT
	
	
# ---- 舱内传递：纯逻辑，只有方法调用，不碰物理 ----

## 模块可存放的弹药上限（输入队列 + 滞留输出）
func get_ammo_capacity() -> int:
	if config == null:
		return MAX_INBOX
	return maxi(config.ammo_capacity, 1)


## 当前已经存放在本模块的弹药数
func get_stored_ammo_count() -> int:
	return inbox.size() + _retained_output.size()


## 某个输入口方向下已存放的弹药数（队列里分方向的 + 行为内部按口存的）
func get_stored_ammo_count_for_input(p_in_dir: int) -> int:
	var result := 0
	for entry in inbox:
		if int(entry.get("in_dir", Direction.NONE)) == p_in_dir:
			result += 1
	var state := _current_state()
	if state != null:
		result += state.get_stored_ammo_count_for_input(p_in_dir)
	return result


## 模块行为内部是否已经充满（能量上限 / 内部弹药上限）
func is_state_storage_full() -> bool:
	var state := _current_state()
	return state != null and state.is_storage_full()


## 上游能否再送入一颗：已存放 + 正在飞行中的预约都要占位
func has_incoming_space(p_in_dir: int = Direction.NONE) -> bool:
	if is_state_storage_full():
		return false
	if config != null and config.independent_input_capacity and p_in_dir != Direction.NONE:
		var reserved := int(_reserved_incoming_by_dir.get(p_in_dir, 0))
		return get_stored_ammo_count_for_input(p_in_dir) + reserved < get_ammo_capacity()
	return get_stored_ammo_count() + _reserved_incoming < get_ammo_capacity()


## 在子弹刚开始移动时占用目标的一个名额，避免飞行期间超上限
func try_reserve_incoming(p_in_dir: int = Direction.NONE) -> bool:
	if not has_incoming_space(p_in_dir):
		return false
	_reserved_incoming += 1
	if p_in_dir != Direction.NONE:
		_reserved_incoming_by_dir[p_in_dir] = int(_reserved_incoming_by_dir.get(p_in_dir, 0)) + 1
	return true


func release_incoming_reservation(p_in_dir: int = Direction.NONE) -> void:
	_reserved_incoming = maxi(_reserved_incoming - 1, 0)
	if p_in_dir == Direction.NONE:
		return
	var left := int(_reserved_incoming_by_dir.get(p_in_dir, 0))
	if left <= 1:
		_reserved_incoming_by_dir.erase(p_in_dir)
	else:
		_reserved_incoming_by_dir[p_in_dir] = left - 1


## 上游把数据交进来的唯一入口，由 RaftLink.deliver() 调
## 只做入队，不在这里处理：同一帧进来多颗也不会互相打断，按序排队
func receive_bullet(data: BulletData, in_dir: int) -> bool:
	if data == null:
		return true
	# 这颗弹药到站，释放它在出发时占用的目标名额
	release_incoming_reservation(in_dir)
		
	# 入场方向必须真的是 INPUT；配置/连接错误时退回上游，不静默销毁
	if not can_enter(in_dir):
		push_warning("木筏 %s：世界方向 %s 不是入口，拒绝了上游数据" % [name, Direction.to_str(in_dir)])
		return false
		
	# 能量或内部弹药已满：不接受新弹药，让上游留在滞留队列
	if is_state_storage_full():
		return false
		
	# 先确认存放空间，再计入加工寿命：被退回上游的弹药不能重复计数
	if not has_incoming_space(in_dir):
		return false
		
	# 加工类模块寿命：第 6 个加工模块直接销毁，本题不进入该模块
	if config != null and config.is_processor_module:
		if data.processor_count >= MAX_PROCESSED_MODULES:
			return true
		data.processor_count += 1
		# 额外奖励“加工大师”：每经过一个加工模块，能量 +10%
		var processing_multiplier := RunBuffs.processing_energy_multiplier()
		if processing_multiplier > 1.0:
			data.energy = maxf(
				data.energy * processing_multiplier,
				BulletData.MIN_VALUE
			)
			data.data_changed.emit()
		
	# 推进器把弹药**直接烧成能量，不进 inbox**（方案 21.5）。
	# 放在这里而不是行为脚本里，是为了让下面两条下游通道天然无事可做：
	# _drain_inbox() 不会把燃料当弹药转发出去，_tick_interval() 也不会
	# 在没按键时照烧燃料。若把转换点挪回行为脚本，两个坑会立刻复活，
	# 症状是「燃料凭空消失」
	var state := _current_state()
	if state is ThrusterState:
		(state as ThrusterState).absorb(data)
		return true
		
	# 不在满队列时弹掉最老的：容量由上游预约保证，这里只做防御性拒绝
	inbox.append({"data": data, "in_dir": in_dir})
	if config != null and config.show_held_ammo:
		queue_redraw()
	return true
	
	
## 本模块是否是“需要输出弹药”的模块（能开火 / 生产弹药的不在此列）
func _is_output_capable_module() -> bool:
	if config == null:
		return false
	if config.can_fire or config.generates_ammo:
		return false
	return not get_output_dirs().is_empty()


## 世界方向下当前是否有至少一个出口面段能预约到目标空间
func can_send_to(world_dir: int) -> bool:
	var target_in_dir := Direction.opposite(world_dir)
	for seg in get_output_segments(world_dir):
		var link := outputs.get(Vector2i(world_dir, seg)) as RaftLink
		if link == null or not is_instance_valid(link.to):
			continue
		if link.to.has_incoming_space(target_in_dir):
			return true
	return false


## 所有出口方向是否至少有一个能送出去
func has_any_output_space() -> bool:
	for world_dir in get_output_dirs():
		if can_send_to(world_dir):
			return true
	return false


## 按被动间隔从 inbox 里排一颗出去处理
## 被动模块（auto_tick = false）走这里，节拍模块（auto_tick = true）由 _tick_interval() 驱动
##
## 一次只排一颗、且两次之间至少隔 PASSIVE_INTERVAL：
## 以前是每帧把整个 inbox 取空全转发，同一帧进来几颗就同时冲出去，
## 动画和音效一起炸开，既听不清也看不出打了几发。
## 排队列不清队列：剩下的留在 inbox 里，下一拍继续排。
## 因为被动模块的入队速度（上游 2 颗/秒）远低于 10 颗/秒的排出速度，
## 队列不会因此涨起来，限流只把「同一帧的爆发」摊成「每隔 0.1 秒一颗」
func _drain_inbox() -> void:
	if inbox.is_empty():
		return
		
	# 能量/内部弹药已满：输入队列先不消费，等模块消耗出空间后再继续
	if is_state_storage_full():
		return
		
	if config != null and config.auto_tick:
		return
		
	# 所有输出方向都满：留在本模块 inbox 里，不消费、不重复加工
	if _is_output_capable_module() and not has_any_output_space():
		return
		
	if _passive_left > 0:
		_passive_left -= 1
		return
		
	_passive_left = _passive_interval_frames
	
	# 取出来再处理，避免处理过程中新进的数据被同一拍重复消费
	var entry: Dictionary = inbox.pop_front()
	_process_bullet(entry["data"] as BulletData, entry["in_dir"] as int)
		
		
## 一块木筏对一颗数据的完整处理：先叠自身配置，再按模块类型决定去向
## - 有行为脚本的：交给状态自己处理（攒发 / 装填 / 吸收……）
## - 没有行为脚本的开火武器（普通 / 电磁炮 / 霰弹 / 弹射）：**在这里直接朝目标开火**
##   （第十六次改动删掉了所有武器的输出端，以前它们靠出口→_flush_output 才有机会开火）
## - 其余无行为模块（强化 / 致密化等）：走基类默认，所有出口各送一份
## 状态不调 _send() 也不开火即为吸收——这是唯一表达「吸收」的方式
func _process_bullet(data: BulletData, in_dir: int) -> void:
	_apply_bullet_config(data)
	
	var current_state := _current_state()
	if current_state != null:
		# 额外奖励“充能增效”：带储能池的模块吸收弹药时获得的能量 +50%
		if current_state.has_energy_storage():
			data.energy = maxf(
				data.energy * RunBuffs.stored_energy_gain_multiplier(),
				BulletData.MIN_VALUE
			)
		current_state.output(data, in_dir)
		return
		
	# 开火的三道门（有没有枪 / 有没有敌人 / 炮塔对准没 / 冷却到没）都在 fire_turret 里收口；
	# 没打出去就是作废这一颗——武器已没有输出端，没有别的去向可转交
	if config != null and config.can_fire:
		fire_turret(data)
		
	# 没配行为、也不能开火的模块：所有出口各送一份（武器已无输出端，这里自然什么都不送）
	# 少了这条分支，数据进 inbox 后会凭空消失
	_send_all(data)
		
		
## 根据木筏的 config 数据配置子弹的 data 数据
func _apply_bullet_config(data: BulletData) -> void:
	# 数值直接改在字段上，不再走 buff 列表。
	# 早先这里还有 energy_delta / armor_break_delta 的加算项，
	# 但那两个字段从来没有模块用过，已随字段一起删掉；将来真要加算流派再加回来
	data.energy = maxf(data.energy * config.energy_ratio, BulletData.MIN_VALUE)
	data.armor_break = maxf(data.armor_break * config.armor_break_ratio, BulletData.MIN_VALUE)
	data.move_speed *= config.speed_ratio
	# 弹丸数量至少留 1：减到 0 或负数会让发射端无从下手
	data.pellet_count = maxi(data.pellet_count + config.pellet_count_delta, 1)
	if config.pellet_energy > 0.0:
		data.pellet_energy = config.pellet_energy
	# 弹射次数同样兜住下界：负数会让 Bullet 把它当成「还能弹很久」
	data.ricochet_left = maxi(data.ricochet_left + config.ricochet_delta, 0)
	
	# 类型直接覆盖。颜色不在这里累积——BulletData.get_modulate() 一律显示类型色，
	# 保证「看着什么色就是什么弹」。曾经的累积染色会让霰弹红弹叠成红的追踪弹
	if config.bullet_type != null:
		# 换类型时保留原弹药的标签（霰弹等形态改造不能把灼燃/凋亡等标签洗掉）
		var preserved_flags := data.get_special_flags()
		data.bullet_type = config.bullet_type
		for flag in preserved_flags:
			if not data.special_flags.has(flag):
				data.special_flags.append(flag)
		
	data.data_changed.emit()
	
	
## 尝试往一个世界方向送：只向还有名额的目标面段发货，并在移动开始时就预约目标名额
func _try_send_direction(data: BulletData, world_out_dir: int) -> bool:
	if data == null:
		return false
	var segs := get_output_segments(world_out_dir)
	if segs.is_empty():
		return false
	var sent := false
	var target_in_dir := Direction.opposite(world_out_dir)
	for seg in segs:
		var link := outputs.get(Vector2i(world_out_dir, seg)) as RaftLink
		if link == null or not is_instance_valid(link.to):
			continue
		# 子弹刚开始移动就占用目标一个名额，避免飞行途中目标被其他弹塞满
		if not link.to.try_reserve_incoming(target_in_dir):
			continue
		var copy := data.duplicate(true) as BulletData
		_play_transit(copy, world_out_dir, seg)
		_outbox.append({
			"data": copy,
			"link": link,
			"out_dir": world_out_dir,
			"seg": seg,
			"frames_left": _get_transit_frames(),
			"reserved": true,
		})
		sent = true
	return sent


## 往指定出口送；该方向目标都满时滞留在本模块，等到目标空出再重试
func _send(data: BulletData, world_out_dir: int) -> bool:
	if data == null:
		return false
	if _try_send_direction(data, world_out_dir):
		return true
	_retain_output(data, [world_out_dir], RETAIN_MODE_SINGLE)
	return false


## 按所有出口方向各送一份；至少一个出口成功就正常出弹，全部失败才整体滞留
func _send_all(data: BulletData) -> bool:
	if data == null:
		return false
	var outputs_dirs := get_output_dirs()
	if outputs_dirs.is_empty():
		return false
	var sent := false
	for world_dir in outputs_dirs:
		if _try_send_direction(data, world_dir):
			sent = true
	if not sent:
		_retain_output(data, outputs_dirs, RETAIN_MODE_ALL)
	return sent


## 记录一颗已经加工完、但暂时没有出口可送的数据
func _retain_output(data: BulletData, dirs: Array, mode: int) -> void:
	if data == null:
		return
	_retained_output.append({
		"data": data,
		"dirs": dirs.duplicate(),
		"mode": mode,
	})


## 每物理帧重试滞留弹药：按保存的出口策略寻找空位
func _retry_retained_outputs() -> void:
	if _retained_output.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for entry in _retained_output:
		var data := entry["data"] as BulletData
		var dirs: Array = entry["dirs"] as Array
		var mode := int(entry["mode"])
		var sent := false
		if mode == RETAIN_MODE_ALL:
			for raw_dir in dirs:
				if _try_send_direction(data, int(raw_dir)):
					sent = true
		elif not dirs.is_empty():
			sent = _try_send_direction(data, int(dirs[0]))
		if not sent:
			remaining.append(entry)
	_retained_output = remaining
		
		
## 这条边上有哪几个面段是出口
func get_output_segments(world_dir: int) -> Array[int]:
	var result: Array[int] = []
	if config == null:
		return result
		
	for seg in get_segment_count(world_dir):
		if get_segment_kind(world_dir, seg) == PortKind.OUTPUT:
			result.append(seg)
	return result
	
	
## 所有出口的世界方向（只要该边上有任意出口面段就算）
func get_output_dirs() -> Array[int]:
	var result: Array[int] = []
	for dir in Direction.DIRECTIONS:
		if not get_output_segments(dir).is_empty():
			result.append(dir)
	return result
	
	
## 推进帧队列，到 0 就交付下游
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
		# 返回值不需要处理：送下游或发射成功都是「这条处理完了」，
		# 被发射节拍拦下就是作废这一条，两种情况都是移除，不重排
		_flush_output(entry)
		
		
## 一条出队的数据：只负责把它交给下游（链内传递不受发射节拍管，按帧准时交付）
## 武器的开火已经前移到 `_process_bullet()`（第十六次改动删掉所有武器输出端），
## 这里不再做「开火 / 死口发射」的判断——出口只做链内传递
func _flush_output(entry: Dictionary) -> void:
	var data := entry["data"] as BulletData
	var link := entry["link"] as RaftLink
	var out_dir := entry["out_dir"] as int
	
	if data == null:
		return
		
	# 连接失效或目标到站时因容量变化拒绝接收：退回本模块滞留，避免弹药凭空消失
	if link == null or not link.deliver(data, Direction.opposite(out_dir)):
		_retain_output(data, [out_dir], RETAIN_MODE_SINGLE)
	
	
## 按任意角度发射，用于「朝目标打」这类不走出入口的特例（没有炮塔时的兜底）
## 冷却档位用 Direction.NONE：一块模块的「开火」共用一份冷却
## 出生点只能取模块中心
## 返回这一发是否真的打出去了，炮台据此决定要不要消耗攒的发数
func launch_at(data: BulletData, p_angle: float) -> bool:
	return _launch_cooled(data, p_angle, Direction.NONE, global_position)
	
	
## 发射的真正实现：先过「是不是武器」「场上有没有敌人」「冷却到没到」三道门，
## 再交给 BulletManager。三道门都收在这一处，所有入口都走它（`launch_at` /
## `fire_turret` / `fire_turret_volley`），否则各写一份判断，迟早有一边漏掉
## p_slot 是冷却档位：武器开火传 Direction.NONE（一块模块共用一份冷却）
## p_position 是世界坐标，由调用方按自己的语义给出（炮口 / 模块中心）
##
## **没有敌人就在这一关拦下**（见 `_has_enemy()`）。
func _launch_cooled(data: BulletData, p_angle: float, p_slot: Variant, p_position: Vector2) -> bool:
	if data == null:
		return false

	var bullet_manager := _begin_launch(p_slot)
	if bullet_manager == null:
		return false

	AudioManager.play_sfx(_fire_sfx_key(), -26.0)

	var launched := data.duplicate(true) as BulletData
	_prepare_launched_data(launched)
	bullet_manager.request_launch(
		launched,
		p_angle,
		p_position,
		_weapon_damage_multiplier(),
		_weapon_scatter_multiplier(),
		_extra_projectiles(),
	)
	_notify_adjacent_dashboards(launched.energy * BulletManager.SCATTER_DAMAGE_BONUS * _weapon_damage_multiplier())
	return true


## 发射前给真实子弹打上来源模块标记并叠加来源模块的固定伤害
func _prepare_launched_data(p_data: BulletData) -> void:
	if p_data == null:
		return
	p_data.source_raft_id = get_instance_id()
	p_data.energy += flat_damage_bonus


## 通知相邻的仪表盘模块：这里有一个攻击模块发射了会造成这么多伤害的弹药
func _notify_adjacent_dashboards(p_damage: float) -> void:
	if p_damage <= 0.0:
		return
	for other in get_neighbor_rafts(false, 1):
		if other != null and is_instance_valid(other):
			other.record_neighbor_damage(p_damage)


## 仪表盘接收相邻攻击模块的伤害记录；非仪表盘模块的状态会忽略它
func record_neighbor_damage(p_damage: float) -> void:
	var state := _current_state()
	if state != null and state.has_method(&"record_damage"):
		state.call(&"record_damage", p_damage)


## 攻击命中时通知来源模块（生命哀叹者用）
func on_bullet_hit(p_target: Node2D) -> void:
	var state := _current_state()
	if state != null and state.has_method(&"on_bullet_hit"):
		state.call(&"on_bullet_hit", p_target)


## 这块模块的开火音效 key：配置指定了就用配置，否则回落普通弹音效
func _fire_sfx_key() -> StringName:
	if config != null and not config.fire_sfx.is_empty():
		return config.fire_sfx
	return &"fire_basic"


## 发射前的三道门 + BulletManager 检查，通过后**占用一次冷却**并返回 BulletManager；
## 不通过返回 null 且**不消耗任何状态**（累积型模块下一帧会自己再试，弹药不会消失）。
## 单发（`_launch_cooled`）与齐射（`fire_turret_volley`）都走这里，判断只写一份：
##   1. 只有武器类模块能射出真实子弹（见 RaftConfig.can_fire）。核心虽然没有枪，
##      它照样会造弹、弹药照样在链内流动，只是永远走不到这里
##   2. 场上没有敌人就不发射。**放在冷却判断之前**：被敌人缺席拦下不算一次发射，
##      敌人一出现就该立刻能打，而不是先白等一个 fire_interval
##   3. 这个档位还在冷却就拒绝发射
##   4. 找不到 BulletManager（预览实例没有所属的船）也不算一次发射
func _begin_launch(p_slot: Variant) -> BulletManager:
	if config == null or not config.can_fire:
		return null
	if not _has_enemy():
		return null
	if int(_fire_left.get(p_slot, 0)) > 0:
		return null
	var bullet_manager := _get_bullet_manager()
	if bullet_manager == null:
		# 预览实例（背包槽 / 拖拽预览）没有所属的船，本来就没有 BulletManager，
		# 这是正常情况、不该报错；真船上的模块取不到才是接线或配置错了
		if _find_ship() != null:
			push_error("木筏 %s 找不到 BulletManager，无法发射" % name)
		return null

	# 真的打出去了才进入冷却。找不到 BulletManager 不算一次发射，
	# 否则配置一错就会静默地少打，还查不出原因。冷却按当前修正实时计算
	_fire_left[p_slot] = _compute_fire_interval_frames()
	_notify_adjacent_attack()
	return bullet_manager


## 场上最近的敌人（`entity_enemy` 分组），没有就返回空
## 取「最近」而不是「随便一只」：多块模块各朝不同目标打，火力会散成一圈
## 每次发射才查一次组表，不在热路径上：发射本身按 fire_interval 限流，
## 频率远低于物理帧，没必要为它另做一份缓存去同步「敌人何时出现 / 消失」
func _nearest_enemy() -> Node2D:
	if _fixed_turret_target != null:
		if is_instance_valid(_fixed_turret_target) and _fixed_turret_target.is_inside_tree() \
				and _fixed_turret_target.is_in_group(ENEMY_GROUP):
			return _fixed_turret_target
		_fixed_turret_target = null
	var tree := get_tree()
	if tree == null:
		return null

	var nearest: Node2D = null
	var nearest_distance := INF
	for node in tree.get_nodes_in_group(ENEMY_GROUP):
		var enemy := node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		var distance := global_position.distance_squared_to(enemy.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = enemy
	return nearest


## 场上有没有敌人。敌人的唯一登记处是 `entity_enemy` 分组（EnemyShip._on_ready）
func _has_enemy() -> bool:
	return _nearest_enemy() != null


# ======================== 炮塔（底座之上可旋转的部件） ========================
# 武器模块 = 底座（本 Raft 节点：占格、端口、弹药链、外观）+ 炮塔（预制体里的 Turret 子节点）。
# 炮塔朝向独立于底座朝向：船体怎么转、底座朝哪都不影响它，它只认世界空间里的目标。
# 以上所有逻辑在 `Raft` 里，`cannon_state`（重炮）用 `fire_turret()` 走同一套。


## 从预制体里找炮塔节点并初始化朝向。
## 只有 `RaftConfig.has_turret` 的模块有这个节点；其余模块没有 → `_turret_node` 保持 null，
## `_tick_turret()` / `fire_turret()` 靠它走旧逻辑（非武器模块本来也不开火）
func _init_turret() -> void:
	_turret_node = get_node_or_null(^"Turret") as Node2D
	if config == null or not config.has_turret:
		return
	# 静置朝向 = 底座前方（本地 UP 的世界方向）。航行中马上会被 _tick_turret 取代，
	# 组装场景里逻辑停掉，显示的就是这个朝向
	turret_angle = global_rotation - PI * 0.5
	if _turret_node != null:
		_turret_node.global_rotation = turret_angle
		if _turret_node.has_method(&"set_muzzle_offset"):
			_turret_node.call(&"set_muzzle_offset", CELL_SIZE * config.turret_muzzle_ratio)


## 炮口蓄能（激光炮发射前炮口逐渐变亮）：0~1，转发给 Turret 节点自绘
func set_turret_charge(p_ratio: float) -> void:
	if _turret_node != null and _turret_node.has_method(&"set_charge_ratio"):
		_turret_node.call(&"set_charge_ratio", clampf(p_ratio, 0.0, 1.0))


## 激光炮能否开火：有敌人、炮塔已对准目标（不消耗 BulletManager，不开炮弹）
func can_fire_laser() -> bool:
	if config == null or not config.can_fire:
		return false
	if not config.has_turret:
		return false
	if not _has_enemy():
		return false
	return is_turret_aimed()


## 给一次开火角度叠加通用炮塔散射（±p_spread_deg，默认 ±5°）。
## 实际散射角会再乘职业/传家宝的武器散射倍率（亡命之徒按超级武器数量 -5%/个）。
## 只有 category = 武器 的模块吃这个修正；近防炮是自己的 fire_intercept，不走这里。
func _apply_turret_spread(p_angle: float, p_spread_deg: float = TURRET_SPREAD_DEG) -> float:
	var effective := p_spread_deg * _weapon_scatter_multiplier()
	if effective <= 0.0:
		return p_angle
	return p_angle + deg_to_rad(randf_range(-effective, effective))


## 当前模块发射时的总伤害倍率：
## 武器类吃职业/传家宝的武器伤害；所有模块再乘第一类永动机按自身储能的伤害倍率。
func _weapon_damage_multiplier() -> float:
	var weapon_multiplier := 1.0
	if config != null and RunModifiers.is_weapon_module(config):
		weapon_multiplier = RunModifiers.weapon_damage_multiplier()
	var aura := 0.0
	for value in _damage_aura_bonuses.values():
		aura += float(value)
	return weapon_multiplier * module_damage_multiplier() * (1.0 + aura)


## 核电池等模块给自己设置伤害光环。传 0 会移除
func set_damage_aura_bonus(p_source_id: int, p_bonus: float) -> void:
	if p_bonus > 0.0001:
		_damage_aura_bonuses[p_source_id] = p_bonus
	else:
		_damage_aura_bonuses.erase(p_source_id)


## 攻击类模块判定：能开火的基本都算（武器 / 超级武器 / 特殊攻击模块）
func is_attack_module() -> bool:
	return config != null and config.can_fire


## 波次开始时清理“只在本波有效”的累积增伤（生命哀叹者等）
func reset_wave_scoped_bonuses() -> void:
	flat_damage_bonus = 0.0


## 取周围 3x3 格内的模块（p_include_self 决定是否包含自己；按实例去重）
func get_neighbor_rafts(p_include_self: bool = false, p_radius: int = 1) -> Array[Raft]:
	var result: Array[Raft] = []
	var manager := get_parent() as RaftManager
	if manager == null:
		return result
	var seen: Dictionary = {}
	var self_size := config.size if config != null else Vector2i.ONE
	# 多格模块要遍历自己的每个格子，否则 2x2 只按左上角找邻居会漏掉侧边相邻
	for base_cell in occupied_cells(cell, self_size, raft_rot):
		for dx in range(-p_radius, p_radius + 1):
			for dy in range(-p_radius, p_radius + 1):
				var other := manager.grid.get(base_cell + Vector2i(dx, dy)) as Raft
				if other == null or not is_instance_valid(other):
					continue
				var id := other.get_instance_id()
				if seen.has(id):
					continue
				if other == self and not p_include_self:
					continue
				seen[id] = true
				result.append(other)
	return result


## 反转模块锁定目标：目标消失/离开敌人组后自动失效
func set_fixed_turret_target(p_target: Node2D) -> void:
	_fixed_turret_target = p_target


## 当前模块（武器类）的散射倍率；非武器 = 1.0
func _weapon_scatter_multiplier() -> float:
	if config != null and RunModifiers.is_weapon_module(config):
		return RunModifiers.weapon_scatter_multiplier()
	return 1.0


## 子弹袋给出的额外弹丸数（仅武器类模块）
func _extra_projectiles() -> int:
	if config != null and RunModifiers.is_weapon_module(config):
		return RunModifiers.extra_weapon_projectiles()
	return 0


## 激光炮开火：立即沿炮塔朝向 ±5° 散射生成一束激光（穿过光束的敌人受真实伤害）。
## p_damage 由激光模块按能量折算好；返回是否成功生成。
func fire_laser(p_damage: float) -> bool:
	if p_damage <= 0.0:
		return false
	if not can_fire_laser():
		return false
	var beam_script := load(LASER_BEAM_SCRIPT_PATH) as Script
	if beam_script == null:
		return false
	var tree := get_tree()
	var host: Node = null
	if tree != null:
		host = tree.current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return false
	var beam := beam_script.new() as Node2D
	if beam == null:
		return false
	var ship := _find_ship()
	var faction: int = int(ship.faction) if ship != null else int(BulletData.Factions.PLAYER)
	host.add_child(beam)
	# 职业/传家宝的武器伤害加成只作用于激光伤害；散射由 _apply_turret_spread 处理
	beam.call(
		&"setup",
		_turret_muzzle_world(),
		_apply_turret_spread(turret_angle),
		LASER_BEAM_LENGTH,
		p_damage * _weapon_damage_multiplier(),
		faction
	)
	AudioManager.play_sfx(_fire_sfx_key(), -24.0)
	return true


## 超级武器·五芒激光阵开火：以这块模块为中心生成 5 道旋转持续激光。
## 不需要炮塔（has_turret = false，光束从模块中心向外辐射）。
## p_damage_per_second 是每道激光每秒的真实伤害（由模块状态按能量折算好传入）。
func fire_rotating_laser(
		p_damage_per_second: float,
		p_duration: float,
		p_beam_count: int,
		p_rotation_speed: float) -> bool:
	if p_damage_per_second <= 0.0 or p_duration <= 0.0 or p_beam_count <= 0:
		return false
	if config == null or not config.can_fire:
		return false
	if not _has_enemy():
		return false
	var array_script := load(ROTATING_LASER_SCRIPT_PATH) as Script
	if array_script == null:
		return false
	var tree := get_tree()
	var host: Node = null
	if tree != null:
		host = tree.current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return false
	var beam_array := array_script.new() as Node2D
	if beam_array == null:
		return false
	var ship := _find_ship()
	var faction: int = int(ship.faction) if ship != null else int(BulletData.Factions.PLAYER)
	host.add_child(beam_array)
	beam_array.call(
		&"setup",
		self,
		p_damage_per_second,
		p_duration,
		p_beam_count,
		p_rotation_speed,
		faction,
		global_rotation - PI * 0.5,
	)
	AudioManager.play_sfx(_fire_sfx_key(), -20.0)
	_notify_adjacent_attack()
	return true


## 五芒激光阵新模式：生成一个由状态脚本逐发换弹的旋转光束阵列
func spawn_ammo_rotating_laser(
		p_duration: float,
		p_beam_count: int,
		p_rotation_speed: float,
		p_first_data: BulletData = null) -> Node2D:
	if p_duration <= 0.0 or p_beam_count <= 0:
		return null
	if config == null or not config.can_fire:
		return null
	var array_script := load(ROTATING_LASER_SCRIPT_PATH) as Script
	if array_script == null:
		return null
	var tree := get_tree()
	var host: Node = null
	if tree != null:
		host = tree.current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return null
	var beam_array := array_script.new() as Node2D
	if beam_array == null:
		return null
	var ship := _find_ship()
	var faction: int = int(ship.faction) if ship != null else int(BulletData.Factions.PLAYER)
	host.add_child(beam_array)
	beam_array.call(
		&"setup",
		self,
		0.0,
		p_duration,
		p_beam_count,
		p_rotation_speed,
		faction,
		global_rotation - PI * 0.5,
	)
	beam_array.call(&"set_ammo_mode")
	if p_first_data != null:
		beam_array.call(&"set_ammo_data", p_first_data)
	AudioManager.play_sfx(_fire_sfx_key(), -20.0)
	_notify_adjacent_attack()
	return beam_array


## 导弹发射巢这类「打一发少一发」的炮塔：把剩余装填数告诉 Turret 节点
## （Turret 有 `set_rack_remaining` 才会响应——靠 `turret_frames` 切帧显示要少的那一发）
func set_turret_rack_remaining(p_count: int) -> void:
	if _turret_node != null and _turret_node.has_method(&"set_rack_remaining"):
		_turret_node.set_rack_remaining(p_count)


## 每物理帧：炮塔朝目标方向转，受 `turret_turn_speed` 限速。
## 放在 `_physics_process` 里各模块行为之前，保证同一帧里开的火用的是这一帧的炮塔朝向。
## 预览实例（背包槽 / 拖拽预览）不在船上：`_find_ship()` 为空，直接不转
func _tick_turret(delta: float) -> void:
	if _turret_node == null or config == null or not config.has_turret:
		return
	if _find_ship() == null:
		return
	var target := _turret_target_angle()
	var diff := wrapf(target - turret_angle, -PI, PI)
	var max_step := maxf(config.turret_turn_speed, 0.0) * delta
	if absf(diff) <= max_step:
		turret_angle = target
	else:
		turret_angle = wrapf(turret_angle + signf(diff) * max_step, -PI, PI)
	_turret_node.global_rotation = turret_angle


## 炮塔该朝哪（世界角度）：
## 0) 外部覆盖（近防炮拦截来弹）→ 用覆盖角度；
## 1) 按住鼠标左键 = 手动覆盖 → 朝鼠标位置；
## 2) 否则有敌人 → 朝最近的敌人；
## 3) 都没有 → 回正到底座前方（本地 UP 的世界方向），不留在上一次的方向
func _turret_target_angle() -> float:
	if _turret_override_enabled:
		return _turret_override_angle
	if _is_manual_aim():
		var to_mouse := get_global_mouse_position() - global_position
		if to_mouse.length_squared() > 0.0001:
			return to_mouse.angle()
	var enemy := _nearest_enemy()
	if enemy != null:
		return (enemy.global_position - global_position).angle()
	return global_rotation - PI * 0.5


## 手动瞄准：航行中按住鼠标左键。右键已被 `focus_mode`（显示判定点）占用，
## 所以这里用左键；不能用 `InputEventMouseButton` 监听——按住是持续状态，
## 每帧查 `Input.is_mouse_button_pressed` 最简单也最稳
func _is_manual_aim() -> bool:
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


## 设置/清除炮塔瞄准覆盖。近防炮每帧按目标来弹方向调用；
## 没有目标时传 false，炮塔回到默认的「朝最近敌人 / 回正」行为
func set_turret_aim_override(p_enabled: bool, p_angle: float = 0.0) -> void:
	_turret_override_enabled = p_enabled
	if p_enabled:
		_turret_override_angle = p_angle


## 炮口的世界坐标：沿炮塔朝向、距模块中心 `config.turret_muzzle_ratio` 格
## （没配则用 `TURRET_MUZZLE_OFFSET_RATIO` = 0.5；电磁炮线圈更长，配 0.8）
func _turret_muzzle_world() -> Vector2:
	var ratio := TURRET_MUZZLE_OFFSET_RATIO
	if config != null:
		ratio = config.turret_muzzle_ratio
	return global_position + Vector2.from_angle(turret_angle) * CELL_SIZE * ratio


## 炮塔是否已经对准目标（误差在 `TURRET_AIM_TOLERANCE` 内）。
## 没有炮塔 / 非武器模块返回 true（不阻挡任何东西）
func is_turret_aimed() -> bool:
	if config == null or not config.has_turret:
		return true
	var diff := wrapf(_turret_target_angle() - turret_angle, -PI, PI)
	return absf(diff) <= TURRET_AIM_TOLERANCE


## 炮塔开火：沿**炮塔当前朝向**、从**炮口**射出。
## 炮塔还在转（没对准目标）时这一发不发射 → 返回 false；
## 武器已没有输出端，这一颗就作废（攒着发数的模块如重炮/导弹下一帧再试）。
## 没有炮塔的 can_fire 模块（理论上不存在，兜底）走 `launch_at`（模块中心、朝敌人）
## 冷却档位用 Direction.NONE：一块模块的「开火」共用一份冷却
func fire_turret(data: BulletData) -> bool:
	if config == null or not config.can_fire:
		return false
	if not config.has_turret:
		var enemy := _nearest_enemy()
		if enemy == null:
			return false
		return launch_at(
			data,
			_apply_turret_spread((enemy.global_position - global_position).angle())
		)
	if not is_turret_aimed():
		return false
	return _launch_cooled(data, _apply_turret_spread(turret_angle), Direction.NONE, _turret_muzzle_world())


## 炮塔开火（带随机散布）：速射炮每发叠加一个 ±p_spread_deg 的随机偏角，
## 炮弹不再是一条直线。其余检查与 `fire_turret()` 完全一致（瞄准 / 冷却 / 敌人）。
func fire_turret_spread(data: BulletData, p_spread_deg: float) -> bool:
	if config == null or not config.can_fire or not config.has_turret:
		return false
	if not is_turret_aimed():
		return false
	# 速射炮的散布也走武器散射倍率（亡命之徒的超级武器数量修正）
	return _launch_cooled(
		data,
		_apply_turret_spread(turret_angle, p_spread_deg),
		Direction.NONE,
		_turret_muzzle_world()
	)


## 炮塔**齐射**（导弹发射巢）：一次打出多发，共用一次瞄准判定与一份冷却。
## 每发沿炮塔朝向展开扇面（p_spread_deg = 总扩散角，度），并在垂直方向横向错开
## （p_lateral = 相邻两发间距，世界像素）——对应发射巢里并排的几根管。
## 打不出去（没对准 / 没敌人 / 冷却没到 / 没有 BulletManager）时返回 false，
## 调用方把整轮留着下帧再试，发数不会凭空消失
func fire_turret_volley(p_datas: Array[BulletData], p_spread_deg: float = 0.0, p_lateral: float = 0.0) -> bool:
	if config == null or not config.can_fire or not config.has_turret:
		return false
	if p_datas.is_empty():
		return false
	if not is_turret_aimed():
		return false
	var bullet_manager := _begin_launch(Direction.NONE)
	if bullet_manager == null:
		return false

	AudioManager.play_sfx(_fire_sfx_key(), -26.0)

	var count := p_datas.size()
	var step_index := maxf(float(count - 1), 1.0)
	var perp := Vector2.from_angle(turret_angle + PI * 0.5)
	var origin := _turret_muzzle_world()
	for i in count:
		var entry := p_datas[i]
		if entry == null:
			continue
		var k := float(i) - float(count - 1) * 0.5
		var angle := turret_angle + deg_to_rad(p_spread_deg) * (k / step_index)
		# 齐射的扇形扩散之外，每发再叠通用炮塔散射（导弹的 ±5° 随机偏角）
		angle = _apply_turret_spread(angle)
		var pos := origin + perp * (p_lateral * k)
		var launched := entry.duplicate(true) as BulletData
		_prepare_launched_data(launched)
		bullet_manager.request_launch(
			launched,
			angle,
			pos,
			_weapon_damage_multiplier(),
			_weapon_scatter_multiplier(),
			_extra_projectiles()
		)
		_notify_adjacent_dashboards(launched.energy * BulletManager.SCATTER_DAMAGE_BONUS * _weapon_damage_multiplier())
	return true


## 近防炮开火：沿炮塔当前朝向发射一颗拦截弹，p_spread_deg > 0 时叠加 ±p_spread_deg 随机偏角。
## **近防炮不使用通用 TURRET_SPREAD_DEG**：它有自己的 50°→10° 收束散射（由 close_in_state 传入）。
## 不走 `_begin_launch()`（那条路要求场上有敌人、走 BulletManager 的散射加成），
## 拦截弹只需要能撞掉敌方子弹：直接实例化子弹、挂到场景根、加入 world_bullet 组。
## 数据里的 intercept_only 由子弹自己检查（见 Bullet._can_interact_with）
func fire_intercept(p_data: BulletData, p_spread_deg: float = 0.0) -> bool:
	if p_data == null:
		return false
	if config == null or not config.can_fire or not config.has_turret:
		return false
	if not is_turret_aimed():
		return false
	var bullet_scene := load("res://_Project/bullet/actual/bullet.tscn") as PackedScene
	if bullet_scene == null:
		return false
	var bullet := bullet_scene.instantiate() as Bullet
	if bullet == null:
		return false
	var data := p_data.duplicate(true) as BulletData
	var ship := _find_ship()
	if ship != null:
		data.faction = ship.faction
	var muzzle := _turret_muzzle_world()
	var host: Node = null
	var tree := get_tree()
	if tree != null:
		host = tree.current_scene
	if host == null:
		host = get_parent()
	if host == null:
		bullet.free()
		return false
	# 散射只影响这一发的出生朝向，不改变炮塔当前朝向（下一发仍从炮塔朝向再随机）
	var aim_angle := turret_angle
	if p_spread_deg > 0.0:
		aim_angle += deg_to_rad(randf_range(-p_spread_deg, p_spread_deg))
	bullet.setup(data, aim_angle, muzzle)
	bullet.add_to_group(&"world_bullet")
	host.add_child(bullet)
	bullet.global_position = muzzle
	AudioManager.play_sfx(_fire_sfx_key(), -26.0)
	return true


## 攻击事件通知：让相邻的半永动机按自身规则推进周围模块冷却
func _notify_adjacent_attack() -> void:
	for other in get_neighbor_rafts(false, 1):
		if other == null or not is_instance_valid(other):
			continue
		var state := other._current_state()
		if state != null and state.has_method(&"on_adjacent_module_attack"):
			state.call(&"on_adjacent_module_attack", self)


## 给行为状态用：状态在设置自己的冷却之后调用，保证半永动机能加速到这一次冷却
func notify_adjacent_attack() -> void:
	_notify_adjacent_attack()


## 提前推进所有发射档位的冷却（按物理帧取整）
func advance_fire_cooldown(p_seconds: float) -> void:
	if p_seconds <= 0.0:
		return
	var frames := maxi(int(round(p_seconds * Engine.physics_ticks_per_second)), 1)
	for slot in _fire_left:
		var left: int = _fire_left[slot]
		if left > 0:
			_fire_left[slot] = maxi(left - frames, 0)


## 半永动机/时间加速器统一入口：同时推进发射冷却与状态自己的内部冷却
func advance_cooldown(p_seconds: float) -> void:
	if p_seconds <= 0.0:
		return
	advance_fire_cooldown(p_seconds)
	var state := _current_state()
	if state != null:
		state.advance_cooldown(p_seconds)


## 模块状态文本（鼠标悬停 tooltip 用）：基础信息 + 行为状态自己追加的状态行
func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	if config != null:
		lines.append("尺寸：%d×%d　价格：%d" % [config.size.x, config.size.y, int(round(config.price))])
	var has_specific_status := false
	if behavior != null and behavior.has_method(&"get_status_lines"):
		has_specific_status = true
		var extra: Variant = behavior.call(&"get_status_lines")
		if extra is Array:
			for entry in extra:
				lines.append(str(entry))
	# 没有专属行为状态的武器：给出基础发射参数与冷却
	if config != null and not has_specific_status and (config.can_fire or config.has_turret):
		var fps := float(Engine.physics_ticks_per_second)
		var cooldown_left := float(_fire_left.get(Direction.NONE, 0)) / maxf(fps, 1.0)
		lines.append("发射间隔：%.2f 秒　冷却剩余：%.2f 秒" % [config.fire_interval, cooldown_left])
		lines.append("基础每发：能量 1.0×%.2f　破甲 1.0×%.2f　弹速 600×%.2f（发射时再 ×1.5散射加成）" % [config.energy_ratio, config.armor_break_ratio, config.speed_ratio])
		if config.pellet_energy > 0.0:
			lines.append("霰弹：每颗固定 %.2f 能量，按总能量向下取整分装" % config.pellet_energy)
		if config.ricochet_delta != 0:
			lines.append("弹射次数加成：%+d" % config.ricochet_delta)
	return lines


## 面段位置的**世界坐标**版，给发射用
## 船会移动，出生点必须在发射那一刻换算成世界坐标；
## 动画用的是局部版 get_segment_pos（transit_root 与 RaftManager 同坐标系）
func get_segment_world_pos(world_dir: int, p_seg: int) -> Vector2:
	return get_parent().to_global(get_segment_pos(world_dir, p_seg))
	
	
## 一段连接的动画时长（帧），由 BulletManager 统一提供
func _get_transit_frames() -> int:
	var bullet_manager := _get_bullet_manager()
	if bullet_manager == null:
		return 1
	return maxi(bullet_manager.transit_frames, 1)
	
	
## 播一段纯贴图动画，只做表现，不携带数据
## 挂在船下用局部坐标，船移动时动画跟着走，不会与木筏错位
func _play_transit(data: BulletData, world_out_dir: int, p_seg: int) -> void:
	var bullet_manager := _get_bullet_manager()
	if bullet_manager == null:
		return
	bullet_manager.play_transit(self, world_out_dir, p_seg, data.get_modulate(), _get_transit_frames())
	
	
# ---- 自动节拍 ----

## 按 run_interval 驱动主动产出
## 整拍钳制：上一拍的数据还没走完就不开新拍，宁可少发也不排队堆积
## 「走完」的判据就是帧队列空了，所以钳制不需要额外维护状态
##
## 钳制只对核心有意义：核心造弹不消耗队列，不钳就会无限产弹；
## 非核心是一次排一颗，队列本身就限住了产出，钳制只是顺带成立的保险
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
	
	
## 节拍到点时产出一拍
## 只有 generates_ammo 的模块会**新建**弹药；其余模块一律只吐自己 inbox 里已经收到的弹药
##
## 核心与聚能模块没有上游，inbox 恒空，所以它们必须自己造一颗
## 弹射这类模块的上游是核心，弹药是别人给的，它只负责按自己的节拍
## 把攒下的弹药排出去。让它造弹等于凭空多出一条产量，且造出来的弹
## 不经过核心，数值和弹射次数都跟整条链无关
##
## ⚠️ 判据是 generates_ammo 而不是 is_core：聚能模块不是核心（可拆可存），
## 但它必须造弹。用 is_core 会让它走下面「吐 inbox」的分支，
## 而它的 inbox 恒空 → **一颗都不产**，且不报任何错
func _emit_output() -> void:
	# 充能/内部弹药已满的模块不再处理新的输入
	if is_state_storage_full():
		return
	if config != null and config.generates_ammo:
		# 生产模块的存放上限包含滞留在本模块的输出
		if get_stored_ammo_count() >= get_ammo_capacity():
			return
		var data := BulletData.new()
		# 核心自己造的数据不经过 _process_bullet()，要在这里叠一次自身配置，
		# 否则核心配置里的数值（若有）不会作用在这颗弹上
		_apply_bullet_config(data)
		# 三选一增益「能量涌动」：核心与聚能模块的产出能量 +20%
		data.energy *= RunBuffs.energy_multiplier()
		_send_all(data)
		return
		
	# 输出模块在所有出口都满时把弹药留在 inbox 里，等目标空出名额再继续
	if _is_output_capable_module() and not has_any_output_space():
		return
		
	# 非造弹模块：队列里有就排一颗，没有就空一拍
	# 队列是「攒着的弹药」，一次排一颗而不是全部排空，
	# 这样节拍才对弹药有减速作用；全排空等于节拍形同虚设
	if inbox.is_empty():
		return
		
	var entry: Dictionary = inbox.pop_front()
	_process_bullet(entry["data"] as BulletData, entry["in_dir"] as int)
	
	
## 把朝向换成贴图旋转角度，UP 为 0
func _rot_to_angle(p_rot: int) -> float:
	return Direction.dir_to_angle(p_rot) - Direction.dir_to_angle(Direction.UP)
	
	
## 命中面按尺寸调整
## 1×1 保持预制体自带的 CircleShape2D(6.4) 不动：现有 12 个模块的命中手感
## 一个字节都不变，这是整个多格改造里唯一能完全避免回归的做法。
## 多格换成矩形，因为圆形半径按单格推的，5×5 用圆会让子弹从四角穿过去而不判命中
func _refresh_hit_shape() -> void:
	var shape_node := get_node_or_null(^"HitShape") as CollisionShape2D
	if shape_node == null:
		return
		
	var size := get_size()
	if size == Vector2i.ONE:
		return
		
	var rect := RectangleShape2D.new()
	# 0.8 与现有圆的比例一致：直径 12.8 / 格 16
	rect.size = Vector2(size) * CELL_SIZE * 0.8
	# 必须复制一份：Shape2D 是共享资源，直接改预制体里的那个会改到所有同类木筏
	shape_node.shape = rect
	# 矩形以矩形中心为原点，而节点已经定位在中心，所以偏移归零
	shape_node.position = Vector2.ZERO
	
	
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
		# 1×1 走原来的「最长边不超过一格」；多格按整片矩形拉伸填满。
		# 不能等比：预制体自带的是方格贴图，等比缩放只能塞进一格，
		# 2×1 模块就会变成「左边有底图、右边透明」，看着像两块
		var size := get_size()
		if size == Vector2i.ONE:
			_body.scale = TextureFit.calc_scale_max_side(_body.texture.get_size(), CELL_SIZE)
		else:
			_body.scale = TextureFit.calc_scale(
				_body.texture.get_size(), Vector2(size) * CELL_SIZE, false
			)
		
	# 背景不吃类型色，类型色由预制体的 Center 节点自己带，见 _refresh_center_sprite()
	_body.modulate = Color.WHITE
	
	
## 端口三角：每个面段各画一个，进出口尖端朝向相反
## 注意：_draw() 画在自身局部坐标系里，根节点已经按 raft_rot 转过，
## 所以这里用本地方向，用世界方向会变成双重旋转
func _draw() -> void:
	if config == null:
		return
		
	var size := get_size()
	for local_dir in Direction.DIRECTIONS:
		var count := size.x if (local_dir == Direction.UP or local_dir == Direction.DOWN) else size.y
		for seg in count:
			var kind := config.get_segment_kind(local_dir, seg)
			if kind == PortKind.NONE:
				continue
			# 航行期（hide_unconnected_inputs = true），没接上上游的输入口不画：
			# 那是个死口，显示出来只会让人以为那里能接弹。
			# 组装期（false）全部照常画，玩家要看着接口决定往哪拼。
			# 输出口一律照常显示——它没接下游时会把弹射出船体，是真正会用到的口
			# _draw 走本地方向，connected_inputs 记的是世界方向，先转过去
			if kind == PortKind.INPUT and hide_unconnected_inputs:
				var world_dir := Direction.dir_rotate(local_dir, raft_rot)
				if not connected_inputs.has(Vector2i(world_dir, seg)):
					continue
			var offset := segment_local_cell(local_dir, seg, size)
			_draw_port_triangle(local_dir, offset, size, kind == PortKind.OUTPUT)

	_draw_nozzle()
	_draw_held_ammo()

	# 物理悬空：整块叠一层半透明橙（方案 22.4 S7）
	if is_orphan:
		var orphan_half := Vector2(get_size()) * CELL_SIZE * 0.5
		draw_rect(
			Rect2(-orphan_half, orphan_half * 2.0),
			Color(1.0, 0.4, 0.2, 0.35)
		)

	# 推进器未配按键：外沿画红框（方案 21.6）
	# 画外沿而不是整体染色，理由见 key_unbound 字段的注释
	if key_unbound:
		var half := Vector2(get_size()) * CELL_SIZE * 0.5
		draw_rect(
			Rect2(-half - Vector2.ONE * 2.0, half * 2.0 + Vector2.ONE * 4.0),
			Color(1.0, 0.25, 0.25, 0.85), false, 2.0
		)
			
			
## 传送带持有弹药时，在中心画与传递状态同尺寸的小弹药图标
func _draw_held_ammo() -> void:
	if config == null or not config.show_held_ammo or get_stored_ammo_count() <= 0:
		return
	var color := Color(1.0, 0.78, 0.25, 1.0)
	var data := _get_first_held_ammo()
	if data != null:
		color = data.get_modulate()
		color.a = 1.0
	# 与 TransitSprite 使用同一张贴图和同一个 FIT_SIZE：传送带上的持有弹药
	# 必须和端口间飞行的小弹一样大，不再额外画更大的圆形标记
	var tex_size := DEFAULT_TEXTURE.get_size()
	var icon_scale := TextureFit.calc_scale_max_side(tex_size, TransitSprite.FIT_SIZE)
	var draw_size := tex_size * icon_scale
	draw_texture_rect(DEFAULT_TEXTURE, Rect2(-draw_size * 0.5, draw_size), false, color)


## 推进器喷口：只画喷焰（喷口形状 / 喷管画在贴图里，见 `_Project/Arts/rafts/*_thruster_raft.png`）
##
## ⚠️ **喷口不是端口，所以它原先完全不可见**：`nozzle_face` 不进 `ports`，
## `_draw()` 只遍历端口面段画三角，喷口一条线都没画。
## 玩家看不到喷口就不知道这块往哪边推，只能靠试。
##
## 动画分两态（纯表现，不读物理，也不改物理）：
## - **静止**：一簇短的半透明焰在喷口处慢呼吸，读作「这是发动机喷口」
## - **出力**（`is_burning()`）：双层喷焰向外窜，长度随 `_thrust_ratio` 伸缩
##
## 贴图上小推进器 1 个喷口、大推进器 3 个喷口 → 喷焰也按喷口个数分簇。
##
## ⚠️ **不在这里判 `logic_enabled`**：组装期它被关掉，`_physics_update` 不跑，
## `_thrust_ratio` 天然恒 0，于是只画静止短焰不喷长火——正是想要的。
## 反过来这里再加一道闸，航行期某块被单独停掉时喷口就完全不亮了
func _draw_nozzle() -> void:
	var state := _current_state()
	if not (state is ThrusterState):
		return
		
	var t := state as ThrusterState
	var half := Vector2(get_size()) * CELL_SIZE * 0.5
	var dir_vec := Direction.dir_to_vec2(t.nozzle_face)
	var perp := Vector2(-dir_vec.y, dir_vec.x)
	var thick := CELL_SIZE * NOZZLE_THICK_RATIO
	# 喷焰从模块边界往外窜
	var edge := Vector2(dir_vec.x * half.x, dir_vec.y * half.y)
	# 多格推进器（大推进器 2×2）有多个喷口，喷焰分簇并缩窄单簇底宽
	var flame_count := FLAME_COUNT_LARGE if get_size().x >= 2 or get_size().y >= 2 else 1
	var spacing := CELL_SIZE * FLAME_SPACING_RATIO
	var base_half := thick * 0.9
	if flame_count > 1:
		base_half *= FLAME_LARGE_BASE_SCALE
		
	var ratio := t.get_thrust_ratio()
	if t.is_burning():
		# 输出态：两个不同频率叠加，避免看出明显周期
		var flicker := (
			sin(_nozzle_time * TAU * FLAME_FLICKER_HZ) * 0.6
			+ sin(_nozzle_time * TAU * FLAME_FLICKER_HZ * 2.7) * 0.4
		)
		var sway := sin(_nozzle_time * TAU * FLAME_FLICKER_HZ * 0.7) * FLAME_SWAY_AMPLITUDE
		var full_len := CELL_SIZE * FLAME_LENGTH_RATIO * ratio
		# 内焰短、外焰长；抖动只作用于长度，底宽不变，否则火苗会「一胖一瘦」
		var outer_len := full_len * (1.0 + flicker * FLAME_FLICKER_AMPLITUDE)
		var inner_len := outer_len * 0.58
		for i in flame_count:
			_draw_flame_row(i, flame_count, edge, dir_vec, perp, spacing,
					base_half, outer_len, inner_len, sway,
					FLAME_COLOR_OUTER, FLAME_COLOR_INNER)
	else:
		# 静止态：短焰慢呼吸，让喷口一眼可辨
		var breath := 1.0 + sin(_nozzle_time * TAU * FLAME_IDLE_BREATH_HZ) * FLAME_IDLE_BREATH_AMPLITUDE
		var idle_sway := sin(_nozzle_time * TAU * FLAME_IDLE_SWAY_HZ) * FLAME_IDLE_SWAY_AMPLITUDE
		var idle_len := CELL_SIZE * FLAME_IDLE_LENGTH_RATIO * breath
		for i in flame_count:
			_draw_flame_row(i, flame_count, edge, dir_vec, perp, spacing,
					base_half, idle_len, idle_len * 0.6, idle_sway,
					FLAME_COLOR_IDLE_OUTER, FLAME_COLOR_IDLE_INNER)
		
		
## 一簇喷焰（外焰 + 内焰）：多喷口推进器时按 p_count 沿 p_perp 均分排布
func _draw_flame_row(p_index: int, p_count: int, p_edge: Vector2, p_dir: Vector2,
		p_perp: Vector2, p_spacing: float, p_base_half: float, p_outer_len: float,
		p_inner_len: float, p_sway: float, p_outer_color: Color, p_inner_color: Color) -> void:
	var offset := (float(p_index) - float(p_count - 1) * 0.5) * p_spacing
	var base := p_edge + p_perp * offset
	_draw_flame(base, p_dir, p_perp, p_base_half, p_outer_len, p_sway, p_outer_color)
	_draw_flame(base, p_dir, p_perp, p_base_half * 0.62, p_inner_len, p_sway * 0.7, p_inner_color)


## 一枚喷焰：底边贴在喷口边界上，尖端沿 p_dir 外伸并带 p_sway 横摆
## 分出来是因为内外焰只差尺寸与颜色，几何一样
func _draw_flame(p_edge: Vector2, p_dir: Vector2, p_perp: Vector2,
		p_half_width: float, p_len: float, p_sway: float, p_color: Color) -> void:
	if p_len <= 0.5:
		return
	var base_a := p_edge + p_perp * p_half_width
	var base_b := p_edge - p_perp * p_half_width
	var tip := p_edge + p_dir * p_len + p_perp * p_len * p_sway
	draw_colored_polygon(
		PackedVector2Array([base_a, base_b, tip]),
		p_color
	)


## 端口三角：画在指定面段所在那一格的那一侧，只有尖端朝向区分进出
## 出口尖端贴格子边缘朝外、根部朝格心；入口反过来，尖端朝格心
## 注意不能用「乘 -1」翻方向向量——那会把入口三角甩到对面去
func _draw_port_triangle(p_local_dir: int, p_cell_offset: Vector2i, p_size: Vector2i,
		p_is_output: bool) -> void:
	var dir_vec := Direction.dir_to_vec2(p_local_dir)
	var arrow_len := CELL_SIZE * ARROW_SIZE_RATIO
	var half_len := arrow_len * 0.5
	# 面段所在格的中心，相对矩形中心
	var cell_center := (Vector2(p_cell_offset) - Vector2(p_size - Vector2i.ONE) * 0.5) * CELL_SIZE
	# 两个基准点都落在本方向这一侧
	var outer := cell_center + dir_vec * (CELL_SIZE * 0.5)
	var inner := cell_center + dir_vec * (CELL_SIZE * 0.5 - arrow_len)
	
	var tip := outer if p_is_output else inner
	var base := inner if p_is_output else outer
	var perp := Vector2(-dir_vec.y, dir_vec.x) * half_len
	
	draw_colored_polygon(
		PackedVector2Array([tip, base + perp, base - perp]),
		ARROW_COLOR
	)
		
		
## 中心覆盖层：贴图与颜色都取自预制体自带的 Center 节点
## 旋转反向抵消父级，保证盖板朝向不跟着木筏转
## 盖板比本体略小一圈（CENTER_SIZE_RATIO），看得出层次又不溢出到邻格
func _refresh_center_sprite() -> void:
	if _center_sprite == null:
		return
		
	# 贴图与颜色唯一来源是预制体上的 Center 节点，美术换图改色就改 prefab，
	# 代码一律不覆盖它的 modulate——覆盖了美术在场景里调的颜色就白调了。
	# 预制体没贴图时才兜底，避免单独打开一个空壳场景时中心是空白
	if _center_sprite.texture == null:
		_center_sprite.texture = DEFAULT_TEXTURE
		
	if _center_sprite.texture == null:
		return
		
	_center_sprite.rotation = -rotation
	# 缩放必须跟着贴图分辨率算，写死 0.5 只在 128 见方的贴图上碰巧正确
	_center_sprite.scale = TextureFit.calc_scale_max_side(
		_center_sprite.texture.get_size(),
		CELL_SIZE * CENTER_SIZE_RATIO
	)
	# 颜色不在这里赋值：它在 prefab 的 Center 节点上，换贴图不影响
	# 美术已经调好的 modulate
	
	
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
##
## ⚠️ **不要用 `%BulletManager` 直接取**：unique name 是相对 **owner 场景**解析的，
## 而背包槽 / 拖拽预览里的实例挂在 `UILayer` 下、owner 为空、根本不在船的场景树里。
## `%` 查不到不是返回 null 而是抛一条引擎 ERROR（每帧一条，调试器瞬间刷满，
## 开了「错误即中断」就直接把游戏打断）。
## 所以这里先沿父链找所属的船，再在船下按节点名取；没有船就返回空，
## 由调用方决定「没有管理器时该怎么办」
func _get_bullet_manager() -> BulletManager:
	if _bullet_manager != null and is_instance_valid(_bullet_manager):
		return _bullet_manager

	var ship := _find_ship()
	if ship == null:
		return null

	_bullet_manager = ship.get_node_or_null("BulletManager") as BulletManager
	return _bullet_manager
