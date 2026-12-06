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
	
	
## 承受一次伤害，返回实际造成量，用于飘字
## 基类默认不受伤；会掉血的子类覆写它（Ship、Raft）
## 统一在这里开口，子弹命中时才不需要按类型分支
func take_damage(_damage: Damage) -> float:
	return 0.0
	
	
## 一次命中在 p_from 处的反射法线（指向 p_from 一侧的单位向量）
## 默认按圆处理：两个圆相撞，法线就是「自己圆心指向对方圆心」
## 圆心重合时无方向可言，返回零向量，由调用方按销毁处理
## 矩形形状的子类（墙）覆写它，按面朝向给法线
func get_hit_normal(p_from: Vector2) -> Vector2:
	var offset := p_from - global_position
	if offset.is_zero_approx():
		return Vector2.ZERO
	return offset.normalized()
