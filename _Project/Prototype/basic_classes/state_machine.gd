class_name StateMachine
extends State
## 状态机基类
## 本身也是 State，可以被父状态机整体当作一个状态切换
## 实函数在这里处理转发与生命周期；子类覆写 _xxx 钩子

var _current: State
## 状态注册表：key -> State 实例
var _state_registry: Dictionary = {}
## 不合规的状态被拒绝时，改切到这个状态；为空则保持原状态
var fallback_state: State
## 允许管理的状态基类脚本；为空表示不限制
var allowed_state_script: Script


## 注册一个可切换的状态
func register_state(state_key: StringName, state: State) -> void:
	_state_registry[state_key] = state
	state.state_machine = self


## 按 key 切换状态
func change_state_by_key(state_key: StringName) -> void:
	var next: State = _state_registry.get(state_key)
	if next == null:
		push_warning("StateMachine 未注册状态：%s" % state_key)
		return
	change_state(next)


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
		_current.state_machine = self
		_current.on_enter()


## 强制重新进入当前状态（先 exit 再 enter），用于重置状态内部数据
func restart_state() -> void:
	if _current == null:
		return
	_current.on_exit()
	_current.on_enter()


## 默认实现：判断 next 是否继承自 allowed_state_script
## 子类可以覆写成更精确的判断（比如用 is 直接判类型）
func can_handle(next: State) -> bool:
	if allowed_state_script == null:
		return true

	var script: Script = next.get_script()
	while script != null:
		if script == allowed_state_script:
			return true
		script = script.get_base_script()

	return false


func get_current_state() -> State:
	return _current


func on_enter() -> void:
	super()
	if _current != null:
		_current.on_enter()


func on_exit() -> void:
	if _current != null:
		_current.on_exit()
	super()


func update(delta: float) -> void:
	if not is_alive:
		return

	super(delta)

	if _current != null:
		_current.update(delta)


func physics_update(delta: float) -> void:
	if not is_alive:
		return

	super(delta)

	if _current != null:
		_current.physics_update(delta)
