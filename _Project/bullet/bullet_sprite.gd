class_name BulletSprite
extends Sprite2D
## 舱内子弹：纯数据与表现载体
## 每物理帧由 BulletManager 调 tick() 前进一次，本身不参与任何逻辑判断


## tick 的返回值，由 manager 消费
enum Event {
	MOVING,		# 还在走
	ARRIVED,	# 走完了当前这一段
}

## 舱内子弹的当前状态
enum BulletState {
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
var state: BulletState = BulletState.LEAVING
## 当前所在格
var cell: Vector2i = Vector2i.ZERO
## 正在前往的格
var target_cell: Vector2i = Vector2i.ZERO
## 当前移动方向，世界方向
var dir: int = Direction.UP
## 已经走过的格数
var step_count: int = 0
## 停留剩余帧数
var stay_frames_left: int = 0
## 当前所在木筏
var current_raft: Raft
## 木筏处理后是否允许继续
var is_passable: bool = true

var bullet_data: BulletData

## 木筏请求生成的子弹，交接时才由 manager 取走
var pending_spawns: Array[Dictionary] = []

var _is_dead := false
var _current_move_state := MoveState.new()


func _ready() -> void:
	if bullet_data != null:
		bullet_data.data_changed.connect(_on_data_changed)


## 开始一段移动
func start_move(p_target: Vector2, p_duration: float = -1.0) -> void:
	_current_move_state.start(position, p_target, p_duration if p_duration > 0.0 else move_time)


## 前进一个物理帧，返回这段移动是否走完
func tick() -> Event:
	if not _current_move_state.is_active:
		return Event.MOVING

	_current_move_state.tick()
	position = _current_move_state.get_current_position()

	if _current_move_state.is_finished():
		_current_move_state.stop()
		return Event.ARRIVED

	return Event.MOVING


## 给当前 BulletSprite 宰了
## 要记得传 DeathCause 的参数，不然视效会失效
## （这里其实是一个谐音冷笑话）
func die(death_cause: DeathCause = DeathCause.UNKNOWN) -> void:
	if death_cause == DeathCause.UNKNOWN:
		push_warning("喂喂喂，为什么这里会有一个不知道自己 DeathCause 的 BulletSprite 啊")
		death_cause = DeathCause.CLEARED

	if not is_alive():
		return

	_is_dead = true
	current_raft = null
	queue_free()


func is_alive() -> bool:
	return not _is_dead


## bullet_data 发生数据更新时触发
## 用于更新子弹的绘制表现
func _on_data_changed() -> void:
	modulate = Color.RED if bullet_data.get_damage() > 1.0 else Color.WHITE
