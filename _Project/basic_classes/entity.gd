class_name Entity
extends Area2D
## 攻击计算中可被视作一个单位的节点
## 只提供“可被瞄准的位置”，具体角色由子类定义


signal entity_entered(entity: Entity)


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	_on_ready()
	
	
## 用于子类覆写的 _ready 函数接口
func _on_ready() -> void:
	pass
	
	
func _on_area_entered(area: Area2D) -> void:
	if area is Entity:
		entity_entered.emit(area as Entity)
		
		
## 返回自身应当被瞄准的位置
## 后续子类图像/碰撞表现可能与本身的 pos 存在偏移，因此有特殊“被瞄准点”的定义需求时可以覆写此方法
func get_aim_position() -> Vector2:
	return global_position
