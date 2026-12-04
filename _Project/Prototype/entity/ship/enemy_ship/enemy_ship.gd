class_name EnemyShip
extends Ship
## 敌人的意思是不是哥们

@export var target_entity: Entity
@export var behavior: EnemyBehavior
# 下面这俩玩意后面要收进config文件里
@export var move_speed: float = 60.0
@export var attack_range: float = 200.0

var target_position: Vector2

## 敌人的碰撞箱
## 因为 bullet.gd 里已经玩过了“圆形的碰撞箱是不是应该叫碰撞桶”这个梗，这里就不玩了
@onready var hit_shape: CollisionShape2D = $CollisionShape2D



func _physics_process(delta: float) -> void:
	target_position = get_target_position()

	if behavior != null:
		behavior._physics_update(self, delta)


## 获得目标实体的瞄准坐标
func get_target_position() -> Vector2:
	if target_entity == null:
		return global_position
	return target_entity.get_aim_position()
