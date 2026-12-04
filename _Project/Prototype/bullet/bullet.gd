class_name Bullet
extends Entity
## 真实的子弹，可以打到玩家或者敌人的那种真实的子弹
## 真实子弹是这个游戏里最真实的子弹


var data: BulletData = BulletData.new()	# new 一个测试下
## 弧度制的飞行角度
## 虽然但是我是文盲搞不懂弧度，后面所有涉及到弧度的东西大概率都是 ai 帮忙搞的
var angle: float = -PI / 2.0

## 子弹的碰撞箱
## 虽然但是圆形的碰撞箱是不是应该叫碰撞桶
## 头脑风暴.gif
@onready var hit_shape: CollisionShape2D = $CollisionShape2D


func _on_ready() -> void:
	# 和舱内子弹保持同一层，飞出船体后仍压在木筏贴图之上
	z_index = 1
	entity_entered.connect(_on_entity_entered)
	if data == null:
		push_error("bro 试图创造一个没用 BulletData 的棍母 Bullet")


func _physics_process(delta: float) -> void:
	position += Vector2.from_angle(angle) * data.move_speed * delta


## 初始化时用
func setup(p_data: BulletData, p_angle: float, p_position: Vector2) -> void:
	data = p_data
	angle = p_angle
	position = p_position


func die() -> void:
	queue_free()


func _on_entity_entered(entity: Entity) -> void:
	if entity is not Ship:
		return
	
	var ship := entity as Ship
	
	if data.faction != BulletData.Factions.NO_FACTION:
		if ship.faction == data.faction:
			return
	
	ship.take_damage(data.get_damage())
	die()
