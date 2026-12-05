class_name BulletSprite
extends Sprite2D
## 舱内子弹：纯数据与表现载体
## 每物理帧由 BulletManager 调 tick() 前进一次，本身不参与任何逻辑判断


## 死亡表现持续帧数
const DEATH_FRAMES: int = 6
## 舱内子弹的默认初始寿命（格），由 BulletManager.initial_life 覆盖
const DEFAULT_LIFE: int = 16

## tick 的返回值，由 manager 消费
enum Event {
	MOVING,				# 还在走 / 还在播死亡表现
	ARRIVED,			# 走完了当前这一段
	DEATH_FINISHED,		# 死亡表现播完，可以回池
}

## 舱内子弹的当前状态
enum Phase {
	ENTERING,	# 正在进入木筏
	PROCESSING,	# 正在木筏中央处理逻辑
	STAYING,	# 正在木筏中央停留
	LEAVING,	# 正在离开木筏
}

## 舱内子弹的死亡方式
enum DeathCause {
	UNKNOWN = -1,	# bro 不知道自己怎么死的
	LAUNCHED,   # bro 化身成为了真实子弹
	BLOCKED,    # bro 被木筏禁止进入了
	OCCUPIED,   # bro 想进的木筏中心被别人占着
	ABSORBED,   # bro 被木筏吸收了
	EXHAUSTED,  # bro 走到步数上限力尽倒下了
	HANDOVER,   # bro 正常走完一格，把活交给了下一颗
	CLEARED,    # bro 被外部脚本强制大清洗了
}

## 单段移动的时长（半格），单位为秒
var move_time: float = 1.0
## 当前状态
var state: Phase = Phase.LEAVING
## 当前所在格
var cell: Vector2i = Vector2i.ZERO
## 正在前往的格
var target_cell: Vector2i = Vector2i.ZERO
## 当前移动方向，世界方向
var dir: int = Direction.UP
## 已经走过的格数
var step_count: int = 0
## 剩余寿命（格），每离开一格减 1，归零后在下一个木筏中心判死
var life_left: int = DEFAULT_LIFE
## 停留剩余帧数
var stay_frames_left: int = 0
## 当前所在木筏
var current_raft: Raft
## 木筏处理后是否允许继续
var is_passable: bool = true

## 是否正在播放死亡表现
var is_dying: bool = false
## 死亡表现剩余帧数
var dying_frames_left: int = 0

var bullet_data: BulletData

## 木筏请求生成的子弹，交接时才由 manager 取走
var pending_spawns: Array[Dictionary] = []

var _is_dead := false
var _current_move_state := MoveState.new()


## 开始一段移动
func start_move(p_target: Vector2, p_duration: float = -1.0) -> void:
	_current_move_state.start(position, p_target, p_duration if p_duration > 0.0 else move_time)
	
	
## 前进一个物理帧
func tick() -> Event:
	if is_dying:
		dying_frames_left -= 1
		if dying_frames_left <= 0:
			return Event.DEATH_FINISHED
		return Event.MOVING
		
	if not _current_move_state.is_active:
		return Event.MOVING
		
	_current_move_state.tick()
	position = _current_move_state.get_current_position()
	
	if _current_move_state.is_finished():
		_current_move_state.stop()
		return Event.ARRIVED
		
	return Event.MOVING
	
	
## 标记死亡并开始播放死亡表现，真正的回收由 manager 在 DEATH_FINISHED 后做
## 要记得传 DeathCause 的参数，不然视效会失效
func die(death_cause: DeathCause = DeathCause.UNKNOWN) -> void:
	if death_cause == DeathCause.UNKNOWN:
		push_warning("喂喂喂，为什么这里会有一个不知道自己 DeathCause 的 BulletSprite 啊")
		death_cause = DeathCause.CLEARED
		
	if not is_alive():
		return
		
	_is_dead = true
	is_dying = true
	dying_frames_left = DEATH_FRAMES
	current_raft = null
	_current_move_state.stop()
	
	
func is_alive() -> bool:
	return not _is_dead
	
	
## 绑定子弹数据，负责切换 data_changed 的连接
func bind_data(p_data: BulletData) -> void:
	if bullet_data != null and bullet_data.data_changed.is_connected(_on_data_changed):
		bullet_data.data_changed.disconnect(_on_data_changed)
		
	bullet_data = p_data
	
	if bullet_data != null:
		bullet_data.data_changed.connect(_on_data_changed)
		_on_data_changed()
		
		
## 回池前把全部业务字段和视觉状态复原
## 池化之后 _ready 不会重跑，所以这里必须列全
func reset_for_reuse() -> void:
	state = Phase.LEAVING
	cell = Vector2i.ZERO
	target_cell = Vector2i.ZERO
	dir = Direction.UP
	step_count = 0
	life_left = DEFAULT_LIFE
	stay_frames_left = 0
	current_raft = null
	is_passable = true
	is_dying = false
	dying_frames_left = 0
	_is_dead = false
	move_time = 1.0
	position = Vector2.ZERO
	modulate = Color.WHITE
	visible = true
	pending_spawns.clear()
	_current_move_state.stop()
	bind_data(null)
	
	
## bullet_data 发生数据更新时触发
## 用于更新子弹的绘制表现
func _on_data_changed() -> void:
	var type_modulate := Color.WHITE
	if bullet_data.bullet_type != null:
		type_modulate = bullet_data.bullet_type.modulate
		
	modulate = type_modulate
