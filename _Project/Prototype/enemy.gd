class_name Enemy
extends Area2D
## 敌人的意思是不是哥们

@export var ship: CoreRaft
@export var behavior: EnemyBehavior
# 下面这俩玩意后面要收进config文件里
@export var move_speed: float = 60.0
@export var attack_range: float = 200.0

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
