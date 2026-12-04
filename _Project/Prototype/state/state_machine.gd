class_name StateMachine
extends State
## 状态机基类
## 本身也是 State，可以被父状态机整体当作一个状态切换

var _current: State
## 不合规的状态被拒绝时，改切到这个状态；为空则保持原状态
var fallback_state: State


## 切换状态
func change_state(next: State) -> void:
	if not can_handle(next):
		push_warning("StateMachine 不接受状态：%s" % next)
		if fallback_state == null:
			return
		next = fallback_state

	if _current == next:
		return

	if _current != null:
		_current.on_exit()

	_current = next

	if _current != null:
		_current.on_enter()


## 子类覆写：本状态机接受哪些状态
func can_handle(_next: State) -> bool:
	return true


func get_current_state() -> State:
	return _current


func on_enter() -> void:
	if _current != null:
		_current.on_enter()


func on_exit() -> void:
	if _current != null:
		_current.on_exit()


func logic_update() -> void:
	if _current != null:
		_current.logic_update()


func physics_update(delta: float) -> void:
	if _current != null:
		_current.physics_update(delta)
