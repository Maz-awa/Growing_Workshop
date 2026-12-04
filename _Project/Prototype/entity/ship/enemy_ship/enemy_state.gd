class_name EnemyState
extends State
## 敌人状态基类

var ship: EnemyShip


func _init(p_ship: EnemyShip) -> void:
	ship = p_ship
