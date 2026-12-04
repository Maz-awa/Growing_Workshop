class_name BulletSprite
extends Sprite2D
## 仅在逻辑与画面表现上存在的“舱内子弹”节点
## 仅处理子弹贴图与数据传递，具体行为由 bullet_manager 决定

signal bullet_arrived

## 舱内子弹的当前状态
## 因为只会用于外部获取状态，不参与行为，就不用 State 类了
enum BulletState {
	WAITING,	# 等待进入木筏，仅用于狼跳时间容错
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
	OCCUPIED,   # bro 在排队进木筏时等太久急死了
	ABSORBED,   # bro 被木筏吸收了
	EXHAUSTED,  # bro 走到步数上限力尽倒下了
	CLEARED,    # bro 被外部脚本强制大清洗了
}

var move_time: float = 1.0
var state: BulletState = BulletState.LEAVING	# 因为最开始是从核心木筏发射出去
var _is_dead := false
var current_raft: Raft

var bullet_data: BulletData

var _current_move_state := MoveState.new()


func _ready() -> void:
	# 压过木筏贴图，不然拼船阶段后放的木筏会盖住船内子弹
	z_index = 1
	if bullet_data != null:
		bullet_data.data_changed.connect(_on_data_changed)


## 根据参数开始一次新的 MoveState 移动
func move_to(target: Vector2, duration: float = -1.0) -> void:
	_current_move_state.start(position, target, duration if duration > 0.0 else move_time)


## 主要用于更新移动数据
## 后续会把这坨东西连到 _process 里并进行优化，但现在就先这样吧
func _physics_process(_delta: float) -> void:
	if not _current_move_state.is_active:
		return

	_current_move_state.tick()
	position = _current_move_state.get_current_position()

	if _current_move_state.is_finished():
		_current_move_state.stop()
		bullet_arrived.emit()


#func launch() -> void:
	#print("Bullet launch! Damage = %.1f, Buffs = %d" % [bullet_data.get_damage(), bullet_data.buffs.size()])
	#die()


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
	
	if is_instance_valid(current_raft):
		if state == BulletState.STAYING:
			current_raft.is_occupied = false
		current_raft = null
	
	bullet_arrived.emit()
	queue_free()


func is_staying() -> bool:
	return state == BulletState.STAYING


func is_alive() -> bool:
	return not _is_dead


## bullet_data 发生数据更新时触发
## 用于更新子弹的绘制表现
func _on_data_changed() -> void:
	modulate = Color.RED if bullet_data.get_damage() > 1.0 else Color.WHITE
