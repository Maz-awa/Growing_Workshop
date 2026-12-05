class_name Bullet
extends Entity
## 真实的子弹，可以打到玩家或者敌人的那种真实的子弹
## 命中判定走形状扫掠，不用 area_entered 信号，避免高速穿过目标
## 移动方式由 BulletType 指定的状态机决定；没配状态机时退回内置直线

const DEFAULT_BULLET_TYPE_PATH := "res://_Project/bullet/basic_buffs/basic_bullet_type.tres"
## 子弹类型没配状态机脚本时用的默认状态机
const DEFAULT_STATE_MACHINE_PATH := "res://_Project/bullet/actual/bullet_state_machine.gd"

var data: BulletData = BulletData.new()	# new 一个测试下
## 弧度制的飞行角度
## 虽然但是我是文盲搞不懂弧度，后面所有涉及到弧度的东西大概率都是 ai 帮忙搞的
var angle: float = -PI / 2.0
## 移动行为，State 子类（状态机或单个状态）；为空时走内置 move_straight
var behavior: State
## 飞出这个矩形就销毁，由 BulletManager 注入
var despawn_bounds: Rect2 = Rect2()
## 已经命中过的目标 RID，打穿型子弹不重复打同一个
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
		
	# 渲染颜色由类型决定，先用 modulate 占位
	modulate = data.bullet_type.modulate
	
	# 整体缩放，贴图和碰撞箱一起变
	if not is_equal_approx(data.bullet_type.scale, 1.0):
		var type_scale := data.bullet_type.scale
		scale = Vector2(type_scale, type_scale)
		
	# 速度倍率乘到自己的数据上，data 是这颗子弹独占的
	if not is_equal_approx(data.bullet_type.speed_ratio, 1.0):
		data.move_speed *= data.bullet_type.speed_ratio
		
	behavior = _create_behavior()
	
	
func _physics_process(delta: float) -> void:
	# 飞出屏幕直接销毁，避免在摄像机范围外继续参与判定
	if despawn_bounds.has_area() and not despawn_bounds.has_point(global_position):
		die()
		return
		
	if behavior != null:
		behavior.physics_update(delta)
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
		# 打穿型子弹已经打过的目标不再交互，避免同一颗子弹反复扣血
		if _hit_rids.has(p_entity.get_rid()):
			return false
		return (p_entity as Ship).faction != data.faction
	return false
	
	
## 命中结算，子类可以覆写来加特殊效果
func _on_hit(p_entity: Entity) -> void:
	if p_entity is Ship:
		var damage := data.get_damage()
		var applied := (p_entity as Ship).take_damage(damage)
		_show_damage_number(global_position, applied)
		_hit_rids.append(p_entity.get_rid())
		
	AudioManager.play_sfx(&"xmanbox2", -12.0)
	
	# 打穿型子弹不销毁，继续往前飞；普通子弹打中就死
	if data.bullet_type == null or data.bullet_type.is_destroy_on_hit:
		die()
		
		
## 在命中位置飘出一个伤害数字，0.5 秒内上飘并淡出
## 显示的是 take_damage 返回的实际伤害总和，护盾溢出打到本体时也只算一次
func _show_damage_number(p_position: Vector2, p_amount: float) -> void:
	if p_amount <= 0.0:
		return
		
	var parent := get_tree().current_scene
	if parent == null:
		return
		
	var container := Node2D.new()
	container.position = p_position
	container.z_index = 4000
	
	var label := Label.new()
	label.text = "%.2f" % p_amount
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(1.0, 1.0, 0.4))
	container.add_child(label)
	
	parent.add_child(container)
	
	var tween := container.create_tween()
	tween.set_parallel(true)
	tween.tween_property(container, "position:y", p_position.y - 24.0, 0.5)
	tween.tween_property(container, "modulate:a", 0.0, 0.5)
	tween.chain().tween_callback(container.queue_free)
	
	
## 初始化时用
func setup(p_data: BulletData, p_angle: float, p_position: Vector2) -> void:
	data = p_data
	angle = p_angle
	position = p_position
	
	
func die() -> void:
	queue_free()
	
	
## 按子弹类型建移动行为（状态机或单个状态）
## 类型没配 behavior_script 时用默认的 bullet_state_machine
## 只有连默认都拿不到时，才退回内置直线
func _create_behavior() -> State:
	var bullet_type := data.bullet_type
	if bullet_type == null:
		return null
		
	var script := bullet_type.behavior_script
	if script == null:
		script = load(DEFAULT_STATE_MACHINE_PATH) as Script
		
	if script == null:
		return null
		
	var behavior := script.new() as State
	if behavior == null:
		push_error("BulletType.behavior_script 不是 State 子类")
		return null
		
	# 注入子弹引用
	if behavior is BulletStateMachine:
		(behavior as BulletStateMachine).bullet = self
	elif behavior is BulletState:
		(behavior as BulletState).bullet = self
		
	# 状态机要注册子状态
	if behavior is StateMachine:
		(behavior as StateMachine).state_scripts = bullet_type.state_scripts
		
	behavior.on_enter()
	
	return behavior
