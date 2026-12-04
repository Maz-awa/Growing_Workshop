class_name EnemyBehavior
extends Behavior
## 敌人行为基类
## 各个钩子由实际的 EnemyShip 类调用，想获取当前状态直接调取钩子中的 _enemy 参数即可
# 哦对了，钩子的命名直接模仿 unity 就行
# 用 godot 和用 unity 的看完钩子名都释怀了

## 由 _process 函数调用的行为钩子
func _update(_enemy: EnemyShip, _delta: float) -> void:
	pass


## 由 _physics_process 函数调用的行为钩子
func _physics_update(_enemy: EnemyShip, _delta: float) -> void:
	pass
