class_name State
extends RefCounted
## 所有状态的基类
## 具体接口由子类体系自己定义（敌人状态和木筏状态的宿主参数不同）


func on_enter() -> void:
	pass


func on_exit() -> void:
	pass


func logic_update() -> void:
	pass


func physics_update(_delta: float) -> void:
	pass
