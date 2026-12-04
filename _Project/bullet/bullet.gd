class_name Bullet
extends Entity
## 真实的子弹，可以打到玩家或者敌人的那种真实的子弹
## 命中判定走形状扫掠，不用 area_entered 信号，避免高速穿过目标

var data: BulletData = BulletData.new()	# new 一个测试下
## 弧度制的飞行角度
## 虽然但是我是文盲搞不懂弧度，后面所有涉及到弧度的东西大概率都是 ai 帮忙搞的
var angle: float = -PI / 2.0

## 子弹的碰撞箱
## 虽然但是圆形的碰撞箱是不是应该叫碰撞桶
## 头脑风暴.gif
@onready var hit_shape: CollisionShape2D = $CollisionShape2D


func _on_ready() -> void:
	if data == null:
		push_error("bro 试图创造一个没用 BulletData 的棍母 Bullet")


func _physics_process(delta: float) -> void:
	var displacement := Vector2.from_angle(angle) * data.move_speed * delta
	var hit := _sweep(displacement)

	if hit.is_empty():
		position += displacement
		return

	# 停在碰撞发生前的位置上，再结算伤害
	position += displacement * float(hit["fraction"])
	_on_hit(hit["collider"] as Entity)


## 沿本帧位移扫掠，返回第一个需要交互的碰撞结果；没有就返回空字典
## cast_motion 给出「撞到之前能走多远」，再在那个位置用 intersect_shape 查出是谁
## 扫到不该交互的东西就排除它重新扫，所以不会被友军挡住
func _sweep(p_displacement: Vector2) -> Dictionary:
	var space_state := get_world_2d().direct_space_state
	var start_transform := hit_shape.global_transform

	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = hit_shape.shape
	params.collide_with_areas = true
	params.collide_with_bodies = false
	params.collision_mask = collision_mask

	var exclude_rids: Array[RID] = [get_rid()]

	while true:
		params.transform = start_transform
		params.motion = p_displacement
		params.exclude = exclude_rids

		var fractions := space_state.cast_motion(params)
		if fractions.size() < 2 or fractions[0] >= 1.0:
			return {}

		params.transform = start_transform.translated(p_displacement * fractions[1])
		params.motion = Vector2.ZERO

		var hits := space_state.intersect_shape(params, 8)
		if hits.is_empty():
			return {}

		for hit in hits:
			var collider: Object = hit["collider"]
			if collider is Entity and _can_interact_with(collider as Entity):
				return {"collider": collider, "fraction": fractions[0]}

			exclude_rids.append(hit["rid"] as RID)

	return {}


## 这颗子弹是否应该与目标实体发生交互
## 子类覆写它来支持特殊规则（子弹打子弹、穿过友军木筏等）
func _can_interact_with(p_entity: Entity) -> bool:
	if p_entity is Ship:
		return (p_entity as Ship).faction != data.faction
	return false


## 命中结算，子类可以覆写来加特殊效果
func _on_hit(p_entity: Entity) -> void:
	if p_entity is Ship:
		(p_entity as Ship).take_damage(data.get_damage())

	die()


## 初始化时用
func setup(p_data: BulletData, p_angle: float, p_position: Vector2) -> void:
	data = p_data
	angle = p_angle
	position = p_position


func die() -> void:
	queue_free()
