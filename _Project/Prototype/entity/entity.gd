class_name Entity
extends Area2D
## 攻击计算中可被视作一个单位的节点
## 只提供“可被瞄准的位置”，具体角色由子类定义


signal entity_entered(entity: Entity)


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	_on_ready()


## 子类覆写，不需要调 super
func _on_ready() -> void:
	pass


func _on_area_entered(area: Area2D) -> void:
	if area is Entity:
		entity_entered.emit(area)


## 可以被瞄准的位置
func get_aim_position() -> Vector2:
	return global_position
