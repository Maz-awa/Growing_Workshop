class_name State
extends RefCounted
## 所有状态的基类
## 子类只覆写带下划线的钩子，其余逻辑由本类统一处理

## 管理本状态的状态机，由状态机在注册时注入
var state_machine: StateMachine
## 本状态是否仍然有效。on_enter 时置 true，on_exit 时置 false
var is_alive := false
## 状态在状态机里的注册键，由状态自己在 _init 里声明
## 留空表示不参与目录自动注册
var state_name: StringName = &""


## 请求状态机按 key 切换到对应状态
func change_state_to(state_key: StringName) -> void:
	if state_machine == null:
		push_warning("State 没有绑定状态机，无法切换")
		return
	state_machine.change_state_by_key(state_key)
	
	
func on_enter() -> void:
	is_alive = true
	_on_enter()
	
	
func on_exit() -> void:
	_on_exit()
	is_alive = false
	
	
func update(delta: float) -> void:
	if not is_alive:
		return
	_update(delta)
	
	
func physics_update(delta: float) -> void:
	if not is_alive:
		return
	_physics_update(delta)
	
	
func _on_enter() -> void:
	pass
	
	
func _on_exit() -> void:
	pass
	
	
func _update(_delta: float) -> void:
	pass
	
	
func _physics_update(_delta: float) -> void:
	pass
