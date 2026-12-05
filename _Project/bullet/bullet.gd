class_name Bullet
extends Entity
## 真实的子弹，可以打到玩家或者敌人的那种真实的子弹
## 命中判定走形状扫掠，不用 area_entered 信号，避免高速穿过目标
## 移动方式由 BulletType 指定的状态机决定；没配状态机时退回内置直线

const DEFAULT_BULLET_TYPE_PATH := "res://_Project/bullet/bullet_types/straight_type.tres"

var data: BulletData = BulletData.new()	# new 一个测试下
## 弧度制的飞行角度
## 虽然但是我是文盲搞不懂弧度，后面所有涉及到弧度的东西大概率都是 ai 帮忙搞的
var angle: float = -PI / 2.0
## 移动状态机，为空时走内置的 move_straight
var state_machine: BulletStateMachine
## 飞出这个矩形就销毁，由 BulletManager 注入
var despawn_bounds: Rect2 = Rect2()

## 剩余穿透次数，0 表示命中即死
var _remaining_pierce: int = 0
## 已经打过的目标 RID，避免穿透弹对同一目标反复结算
var _hit_rids: Array[RID] = []

## 子弹的碰撞箱
## 虽然但是圆形的碰撞箱是不是应该叫碰撞桶
## 头脑风暴.gif
@onready var hit_shape: CollisionShape2D = $CollisionShape2D


func _on_ready() -> void:
	if data == null:
		push_error("bro 试图创造一个没用 BulletData 的棍母 Bullet")
		return

	# 保底类型：木筏正常创建子弹时会附类型，这里只兜住代码里裸 new 的情况
	if data.bullet_type == null:
		data.bullet_type = load(DEFAULT_BULLET_TYPE_PATH) as BulletType

	_remaining_pierce = data.bullet_type.pierce_count
	state_machine = _create_state_machine()


func _physics_process(delta: float) -> void:
	# 飞出屏幕直接销毁，避免在摄像机范围外继续参与判定
	if despawn_bounds.has_area() and not despawn_bounds.has_point(global_position):
		die()
		return

	if state_machine != null:
		state_machine.physics_update(delta)
		return

	move_straight(delta)


## 直线前进一帧，命中就结算
func move_straight(delta: float) -> void:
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
		if _hit_rids.has(p_entity.get_rid()):
			return false
		return (p_entity as Ship).faction != data.faction
	return false


## 命中结算，子类可以覆写来加特殊效果
func _on_hit(p_entity: Entity) -> void:
	if p_entity is Ship:
		var damage := data.get_damage()
		print("[子弹命中] %s → shield=%.2f body=%.2f energy=%.2f" % [
			p_entity.name, damage.shield, damage.body, damage.energy,
		])
		(p_entity as Ship).take_damage(damage)
		_hit_rids.append(p_entity.get_rid())

	AudioManager.play_sfx(&"xmanbox2")

	# 还有穿透次数就继续飞，否则销毁
	if _remaining_pierce == 0:
		die()
		return

	if _remaining_pierce > 0:
		_remaining_pierce -= 1


## 初始化时用
func setup(p_data: BulletData, p_angle: float, p_position: Vector2) -> void:
	data = p_data
	angle = p_angle
	position = p_position


func die() -> void:
	queue_free()


## 按子弹类型建移动状态机；类型或状态机脚本缺失时返回空，由内置直线兜底
func _create_state_machine() -> BulletStateMachine:
	var bullet_type := data.bullet_type
	if bullet_type == null or bullet_type.state_machine_script == null:
		return null

	var machine := bullet_type.state_machine_script.new() as BulletStateMachine
	if machine == null:
		push_error("BulletType.state_machine_script 不是 BulletStateMachine 的子类")
		return null

	machine.bullet = self
	machine.initial_state_key = bullet_type.initial_state_key

	if bullet_type.states_dir_path != "":
		machine.states_dir_path = bullet_type.states_dir_path

	machine.register_states_from_dir()
	machine.on_enter()

	if machine.initial_state_key != &"":
		machine.change_state_by_key(machine.initial_state_key)

	return machine
