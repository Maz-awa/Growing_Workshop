class_name EnemyState
extends State
## 敌人状态基类

var enemy_ship: EnemyShip


func _init(p_enemy_ship: EnemyShip) -> void:
	enemy_ship = p_enemy_ship
