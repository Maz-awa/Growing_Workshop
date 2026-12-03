class_name Enemy
extends Area2D
## 敌人的意思是不是哥们

var hp: float = 3.0

## 敌人的碰撞箱
## 因为 bullet.gd 里已经玩过了“圆形的碰撞箱是不是应该叫碰撞桶”这个梗，这里就不玩了
@onready var hit_shape: CollisionShape2D = $CollisionShape2D


func take_damage(amount: float) -> void:
	hp -= amount
	if hp <= 0.0:
		die()


func die() -> void:
	queue_free()
