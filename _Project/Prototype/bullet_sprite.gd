class_name BulletSprite
extends Sprite2D
## 仅在逻辑与画面表现上存在的“舱内子弹”节点
## 仅处理子弹贴图与数据传递，具体行为由 bullet_manager 决定

signal bullet_arrived

## 舱内子弹的当前状态
## 因为只会用于外部获取状态，不参与行为，就直接用枚举标了
enum State {
	WAITING,	# 等待进入木筏，仅用于狼跳时间容错
	ENTERING,	# 正在进入木筏
	PROCESSING,	# 正在木筏中央处理逻辑 
	STAYING,	# 正在木筏中央停留
	LEAVING,	# 正在离开木筏
}

var move_time: float = 1.0
var state: State = State.LEAVING	# 因为最开始是从核心木筏发射出去
var _is_dead := false
var current_raft: Raft

var _movement_tween: Tween
var bullet_data: BulletData


func _ready() -> void:
	if bullet_data != null:
		bullet_data.data_changed.connect(_on_data_changed)


func move_to(target: Vector2) -> void:
	if _movement_tween and _movement_tween.is_valid():
		_movement_tween.kill()
	
	_movement_tween = create_tween()
	_movement_tween.tween_property(self, "position", target, move_time)
	_movement_tween.finished.connect(_on_movement_tween_finished, CONNECT_ONE_SHOT)


func launch() -> void:
	print("Bullet launch! Damage is: %s" % bullet_data.damage)
	die()


func die() -> void:
	if not is_alive():
		return
	_is_dead = true
	
	if is_instance_valid(current_raft):
		if state == State.STAYING:
			current_raft.is_occupied = false
		current_raft = null
	
	bullet_arrived.emit()
	queue_free()


func is_staying() -> bool:
	return state == State.STAYING


func is_alive() -> bool:
	return not _is_dead


## 完成一次移动（通常是走完半格木筏）时触发
func _on_movement_tween_finished() -> void:
	bullet_arrived.emit()


## bullet_data 发生数据更新时触发
## 用于更新子弹的绘制表现
func _on_data_changed() -> void:
	modulate = Color.RED if bullet_data.damage > 1 else Color.WHITE
