class_name State
extends RefCounted
## 所有状态的基类
## 具体接口由子类体系自己定义（敌人状态和木筏状态的宿主参数不同）
# 状态和状态机的基类代码是ai写的，我不保证没问题
# 好吧我自己手写的代码也不能保证没问题


## 进入此状态时
func on_enter() -> void:
	pass


## 离开此状态时
func on_exit() -> void:
	pass


## 按 process 更新时
func update(_delta: float) -> void:
	pass


## 按 physics_process 更新时
func physics_update(_delta: float) -> void:
	pass
