class_name StateMachine
extends State
## 状态机基类
## 本身也是 State，可以被父状态机整体当作一个状态切换
## 实函数在这里处理转发与生命周期；子类覆写 _xxx 钩子

## 不合规的状态被拒绝时，改切到这个状态；为空则保持原状态
var fallback_state: State
## 允许管理的状态基类脚本；为空表示不限制
var allowed_state_script: Script
## 状态脚本所在子目录，相对本状态机脚本所在目录；子类可在扫描前改
var states_dir_path: String = "states"
## 默认进入状态的 key 值名称
var initial_state_key: StringName = &""
## 外部配置的子状态脚本，非空时优先于 default_state_scripts
var state_scripts: Array[Script] = []
## 子类在 _init 里填的默认子状态脚本
var default_state_scripts: Array[Script] = []

var _current: State
## 状态注册表：key -> State 实例
var _state_registry: Dictionary = {}
## 已经处理过的脚本路径，避免重复扫描时反复 load
var _scanned_script_paths: Dictionary = {}


# ---- 覆写 State 的生命周期 ----

func on_enter() -> void:
	super()

	_register_state_scripts()

	if _current != null:
		_current.on_enter()
		return

	if initial_state_key != &"":
		change_state_by_key(initial_state_key)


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


# ---- public 方法 ----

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


## 按 key 切换状态
func change_state_by_key(state_key: StringName) -> void:
	var next: State = _state_registry.get(StringName(state_key))
	if next == null:
		push_warning("StateMachine 未注册状态：%s" % state_key)
		return
	change_state(next)


func get_current_state() -> State:
	return _current


## 注册一个可切换的状态
func register_state(state_key: StringName, state: State) -> void:
	state.state_machine = self
	# 先注入依赖再入表，注入失败的状态不允许被切换过去
	if not _setup_state(state):
		push_error("状态依赖注入失败，注册被拒绝：%s" % state_key)
		return
	# 统一转成 StringName，避免调用方传 String 时字典查不到
	_state_registry[StringName(state_key)] = state


## 从一个状态脚本实例化并注册，key 用脚本自己声明的 state_name
func register_state_from_script(p_script: Script) -> void:
	if p_script == null:
		return

	var state := p_script.new() as State
	if state == null:
		push_error("状态脚本不是 State 子类：%s" % p_script.resource_path)
		return

	if state.state_name == &"":
		push_error("状态脚本没有声明 state_name：%s" % p_script.resource_path)
		return

	if _state_registry.has(state.state_name):
		return

	register_state(state.state_name, state)


## 遍历 states_dir_path 下的脚本并自动注册
## 必须显式调用：状态的宿主依赖就位之后、首次切换之前
## 不放进 _init，因为那时宿主和 states_dir_path 都还没就位
func register_states_from_dir() -> void:
	var script := get_script() as Script
	if script == null:
		push_error("StateMachine 没有脚本，无法推断 states 目录")
		return

	var dir_path := script.resource_path.get_base_dir().path_join(states_dir_path)
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_error("状态目录打不开：%s" % dir_path)
		return

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			_try_register_state_from_file(dir_path.path_join(file_name))
		file_name = dir.get_next()
	dir.list_dir_end()


## 强制重新进入当前状态（先 exit 再 enter），用于重置状态内部数据
func restart_state() -> void:
	if _current == null:
		return
	_current.on_exit()
	_current.on_enter()


# ---- private 方法 ----

## 把外部配置的子状态脚本（或子类默认的）注册进表
## 外部 state_scripts 非空时优先，否则用 default_state_scripts
func _register_state_scripts() -> void:
	var scripts := state_scripts
	if scripts.is_empty():
		scripts = default_state_scripts

	for script in scripts:
		register_state_from_script(script)


## 状态注册时的依赖注入钩子
## 基类不假设状态一定需要宿主；哪套状态体系要传什么，就由那套的基类覆写
## 返回 false 表示拒绝注册该状态
func _setup_state(_state: State) -> bool:
	return true


## 从一个脚本文件构造并注册状态
## 状态必须能被无参构造，依赖由 _setup_state 在注册时注入
func _try_register_state_from_file(script_path: String) -> void:
	var ext := script_path.get_extension()
	# 导出后脚本可能是 .gd，也可能是 .gdc
	if ext != "gd" and ext != "gdc":
		return
	if _scanned_script_paths.has(script_path):
		return
	_scanned_script_paths[script_path] = true

	var res := load(script_path)
	if res == null:
		push_warning("状态脚本加载失败：%s" % script_path)
		return
	if not (res is GDScript):
		return

	var gd := res as GDScript
	if not gd.can_instantiate():
		return

	var instance: Object = gd.new()
	if instance == null:
		push_warning("状态脚本无法无参构造，依赖请由 _setup_state 注入：%s" % script_path)
		return
	if not (instance is State):
		return

	var state := instance as State
	if state.state_name == &"":
		push_warning("状态脚本没有声明 state_name，已跳过：%s" % script_path)
		return
	if _state_registry.has(state.state_name):
		push_warning("state_name 重复，已跳过：%s（%s）" % [state.state_name, script_path])
		return
	if not can_handle(state):
		return

	register_state(state.state_name, state)
