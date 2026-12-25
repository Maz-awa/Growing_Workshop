class_name Bullet
extends Entity
## 真实的子弹，可以打到玩家或者敌人的那种真实的子弹
## 命中判定走形状扫掠，不用 area_entered 信号，避免高速穿过目标
## 移动方式由 BulletType 指定的状态机决定；没配状态机时退回内置直线

const DEFAULT_BULLET_TYPE_PATH := "res://_Project/bullet/basic_buffs/basic_bullet_type.tres"
## 子弹类型没配状态机脚本时用的默认状态机
const DEFAULT_STATE_MACHINE_PATH := "res://_Project/bullet/states/bullet_state_machine.gd"

## 弹射时对「反射后角度」的随机修正幅度（度），左右各取这么多
## 没有修正时，垂直打墙的子弹会原路弹回，连续弹射永远走同一条线
const RICOCHET_JITTER_DEGREE: float = 20.0

## 溅射伤害的衰减倍率：离爆心最近的其他目标吃直击伤害的 60%，
## 到溅射半径边缘降为 25%（线性衰减）；直接命中的目标不在此列
## 是否溅射由 BulletData.splash_radius 决定（> 0 才触发）
const SPLASH_CENTER_RATIO: float = 0.6
const SPLASH_EDGE_RATIO: float = 0.25
## Critical 标签的独立伤害倍率
const CRITICAL_DAMAGE_MULTIPLIER: float = 2.0
## 爆炸圈表现脚本（纯表现，不参与伤害判定）
const EXPLOSION_RING_PATH: String = "res://_Project/bullet/actual/explosion_ring.gd"
## 大范围冲击波特效（纯表现、无伤害）的脚本路径，由 BulletData.shockwave_radius 触发
const SHOCKWAVE_SCRIPT_PATH: String = "res://_Project/bullet/actual/shockwave.gd"
## 扎根领域脚本路径
const ROOT_FIELD_SCRIPT_PATH: String = "res://_Project/bullet/actual/root_field.gd"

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
## 已存活秒数，超过 MAX_LIFETIME 就强制销毁
var _age: float = 0.0

## 扫掠查询参数与排除表，每颗子弹各持一份复用
## 弹射子弹能在场上活好几秒，每帧新建参数与数组会持续产生堆分配，
## 复用它把每帧的分配降到 0
var _sweep_params := PhysicsShapeQueryParameters2D.new()
var _sweep_exclude: Array[RID] = []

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
		
	# 渲染颜色 = 累积染色 × 类型颜色，多段染色可以共存
	modulate = data.get_modulate()
	
	# 整体缩放，贴图和碰撞箱一起变
	if not is_equal_approx(data.bullet_type.scale, 1.0):
		var type_scale := data.bullet_type.scale
		scale = Vector2(type_scale, type_scale)
	_apply_hitbox_scale()
		
	# 速度倍率乘到自己的数据上，data 是这颗子弹独占的
	if not is_equal_approx(data.bullet_type.speed_ratio, 1.0):
		data.move_speed *= data.bullet_type.speed_ratio
		
	# 伤害/破甲倍率同样在这里乘一次。放在 _on_ready 而不是发射时，
	# 是因为它属于「这颗弹是什么类型」的固有属性：类型一旦换上，
	# 数值就该跟着变，与沿途经过哪些模块无关。
	# 乘完兜一次下界：这是进入场上的最后一道数值关口，之后的弹不再修正
	if not is_equal_approx(data.bullet_type.damage_ratio, 1.0):
		data.energy *= data.bullet_type.damage_ratio
	if not is_equal_approx(data.bullet_type.armor_break_ratio, 1.0):
		data.armor_break *= data.bullet_type.armor_break_ratio
	data.energy = maxf(data.energy, BulletData.MIN_VALUE)
	data.armor_break = maxf(data.armor_break, BulletData.MIN_VALUE)
		
	behavior = _create_behavior()
	
	
## 按 BulletData.hitbox_scale 放大碰撞判定半径；只改碰撞体，不改视觉大小
## 必须复制一份 CircleShape2D：bullet.tscn 里的 shape 是多个子弹共享的资源，
## 直接改 radius 会把全场所有子弹一起变大
func _apply_hitbox_scale() -> void:
	if data == null or is_equal_approx(data.hitbox_scale, 1.0):
		return
	var base_shape := hit_shape.shape as CircleShape2D
	if base_shape == null:
		return
	var scaled_shape := base_shape.duplicate() as CircleShape2D
	if scaled_shape == null:
		return
	scaled_shape.radius = base_shape.radius * maxf(data.hitbox_scale, 0.01)
	hit_shape.shape = scaled_shape
	
	
func _physics_process(delta: float) -> void:
	# 飞出屏幕直接销毁，避免在摄像机范围外继续参与判定
	if despawn_bounds.has_area() and not despawn_bounds.has_point(global_position):
		die()
		return
		
	_age += delta
	if _age >= MAX_LIFETIME:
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
	
	var params := _sweep_params
	params.shape = hit_shape.shape
	params.collide_with_areas = true
	params.collide_with_bodies = false
	params.collision_mask = collision_mask
	
	# 排除表复用同一个数组，只改内容不重新分配
	var exclude_rids := _sweep_exclude
	exclude_rids.clear()
	exclude_rids.append(get_rid())
	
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
	
	
## 这颗子弹是否已经命中过 p_entity
## 打穿型子弹不重复打同一个目标，追踪逻辑据此跳过已命中的目标
func has_hit(p_entity: Entity) -> bool:
	return p_entity != null and _hit_rids.has(p_entity.get_rid())
	
	
## 这颗子弹是否应该与目标实体发生交互
## 子类覆写它来支持特殊规则（子弹打子弹、穿过友军木筏等）
func _can_interact_with(p_entity: Entity) -> bool:
	# 拦截专用弹（近防炮）：不参与任何船/模块/墙的命中判定，
	# 只在 intercept_bullet_state 里主动检测并撞毁敌方子弹
	if data != null and data.intercept_only:
		return false

	# 墙不分阵营：敌我子弹都会弹。它不是船也不是模块，
	# 造伤那一步会自然空转（_apply_damage 开头筛 Ship），只剩弹射
	if p_entity is BoundsWall:
		return true
		
	# 木筏只在「敌方子弹打玩家模块」这条规则里参与判定，且模型里只有玩家有木筏
	if p_entity is Raft:
		return data.faction != BulletData.Factions.PLAYER
		
	if p_entity is Ship:
		# 打穿型子弹已经打过的目标不再交互，避免同一颗子弹反复扣血
		if has_hit(p_entity):
			return false
		return (p_entity as Ship).faction != data.faction
	return false
	
	
## 命中结算：先造伤，再弹射。两步互不读对方的中间结果
func _on_hit(p_entity: Entity) -> void:
	# 定向护盾：敌方子弹打向玩家船/模块时，先看有没有能量盾墙挡在前面
	if _try_energy_wall(p_entity):
		die()
		return

	var normal := p_entity.get_hit_normal(global_position)
	
	var applied := _apply_damage(p_entity)
	_apply_hit_effects(p_entity, applied)
	
	# 溅射：命中点周围的其他敌对目标吃衰减伤害，并画一个扩张渐淡的爆炸圈
	if data.splash_radius > 0.0:
		_explode(p_entity)
	
	# 冲击波特效（纯表现、无伤害）：命中后剧烈发光 + 匀速扩散到全屏
	if data.shockwave_radius > 0.0:
		_spawn_shockwave()
	
	AudioManager.play_sfx(_hit_sfx_key(), _hit_sfx_volume_db())
	
	# 只有打中船才重置索敌。撞墙不重置：墙只是弹射的跳板，
	# 不构成「又打了一轮」，让它在墙上跳一次就忘掉打过的目标，
	# 等于给弹射白送一次回头再打的资格
	_handle_ricochet(normal, p_entity is Ship)


## 尝试用场景中的定向盾墙格挡这颗子弹
## 按目标阵营判定：命中敌船时看敌方盾牌（阵营 != 子弹阵营）……盾牌所属阵营等于被命中目标阵营才生效，
## 即「玩家子弹打敌人 → 敌方定向盾牌挡住」「敌方子弹打玩家 → 玩家能量盾墙挡住」；
## 被挡住后整颗子弹（含溅射）作废，并扣盾量
func _try_energy_wall(p_entity: Entity) -> bool:
	if data == null:
		return false
	var target_faction: int = -1
	if p_entity is Ship:
		target_faction = int((p_entity as Ship).faction)
	elif p_entity is Raft:
		var ship := (p_entity as Raft).get_owner_ship()
		if ship != null:
			target_faction = int(ship.faction)
	else:
		return false
	if target_faction < 0 or target_faction == int(data.faction):
		return false
	var tree := get_tree()
	if tree == null:
		return false
	var travel_dir := Vector2.from_angle(angle)
	for node in tree.get_nodes_in_group(&"energy_wall_panel"):
		if not is_instance_valid(node):
			continue
		if not node.has_method(&"get_owner_faction"):
			continue
		if int(node.call(&"get_owner_faction")) != target_faction:
			continue
		if node.call(&"blocks", global_position, travel_dir):
			node.call(&"absorb", data.energy + data.armor_break)
			AudioManager.play_sfx(&"shield_block", -8.0)
			return true
	return false


## 命中/爆炸音效：按弹种数据挑选；重弹/核弹用更低沉更响的爆炸音
func _hit_sfx_key() -> StringName:
	if data == null:
		return &"hit"
	if data.shockwave_radius > 0.0:
		return &"explode_nuke"
	if data.energy >= 10.0 or data.armor_break >= 10.0:
		return &"explode_big"
	if data.splash_radius >= 40.0:
		return &"explode_cannon"
	if data.splash_radius > 0.0:
		return &"explode_small"
	return &"hit"


## 命中音效的音量：越重的爆炸越响
func _hit_sfx_volume_db() -> float:
	match _hit_sfx_key():
		&"explode_nuke":
			return -4.0
		&"explode_big":
			return -7.0
		&"explode_cannon":
			return -8.0
		&"explode_small":
			return -10.0
	return -14.0
	
	
## 第一步：造伤。命中即发生，与弹射无关
## 目标可能是 Ship（船本体/敌人）或 Raft（模块，伤害转投所属船），两者都实现 Entity.take_damage()
func _apply_damage(p_entity: Entity) -> float:
	var damage := _make_bullet_damage()
	var applied := p_entity.take_damage(damage)
	_show_damage_number(global_position, applied)
	if p_entity is Ship:
		# 只记船本体，打穿型子弹不该因为换了个模块就重复扣血
		_hit_rids.append(p_entity.get_rid())
	return applied


## 命中后的全部附加效果：脆弱必须在蔓生之前、伤害之后；其余按模块给的数据执行
func _apply_hit_effects(p_entity: Entity, p_applied: float) -> void:
	var target_ship := _get_status_target(p_entity)
	if target_ship != null and target_ship.stats != null and target_ship.stats.is_alive():
		if data.vulnerable_on_hit_duration > 0.0 and target_ship.status != null:
			target_ship.status.apply_vulnerable(data.vulnerable_on_hit_duration)
	_apply_special_tags(p_entity)
	if data.burn_detonate_on_hit and target_ship != null \
			and target_ship.stats != null and target_ship.stats.is_alive() \
			and target_ship.status != null:
		target_ship.status.detonate_burn()
	if data.root_field_on_hit:
		_spawn_root_field(p_entity.global_position)
	if data.heal_on_hit_ratio > 0.0:
		_heal_player(p_applied * data.heal_on_hit_ratio)
	if data.source_raft_id != 0:
		var source := instance_from_id(data.source_raft_id) as Raft
		if source != null and is_instance_valid(source):
			source.on_bullet_hit(p_entity)


## 按子弹标签生成伤害包；Critical 是独立乘区，只放大能量伤害
func _make_bullet_damage() -> Damage:
	var damage := data.make_damage()
	if _has_special_flag(BulletType.SpecialFlags.Critical):
		damage.energy *= CRITICAL_DAMAGE_MULTIPLIER
	return damage


## 命中后按特殊标签给目标附加持续效果；Battery / Critical 不在这里处理
func _apply_special_tags(p_entity: Entity) -> void:
	var target_ship := _get_status_target(p_entity)
	if target_ship == null or target_ship.status == null:
		return
	if target_ship.stats == null or not target_ship.stats.is_alive():
		return
	if _has_special_flag(BulletType.SpecialFlags.Fire):
		target_ship.status.apply_fire(data.energy)
	if _has_special_flag(BulletType.SpecialFlags.Apoptosis):
		target_ship.status.apply_apoptosis(data.energy)
	if _has_special_flag(BulletType.SpecialFlags.Growth):
		target_ship.status.apply_growth(data.energy)


## 在命中点生成扎根领域；持续时间 = 这颗弹药当前能量（秒）
func _spawn_root_field(p_position: Vector2) -> void:
	var field_script := load(ROOT_FIELD_SCRIPT_PATH) as Script
	if field_script == null:
		return
	var field := field_script.new() as Node2D
	if field == null:
		return
	var parent := get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent == null:
		field.queue_free()
		return
	parent.add_child(field)
	var duration := data.root_field_duration
	if duration <= 0.0:
		duration = data.energy * 1.5
	field.call(&"setup", p_position, maxf(duration, 0.1))


func _heal_player(p_amount: float) -> void:
	if p_amount <= 0.0:
		return
	var tree := get_tree()
	if tree == null:
		return
	var player := tree.get_first_node_in_group(&"entity_player") as Ship
	if player == null or player.stats == null or not player.stats.is_alive():
		return
	player.stats.hp = minf(player.stats.max_hp, player.stats.hp + p_amount)


func _has_special_flag(p_flag: BulletType.SpecialFlags) -> bool:
	return data != null and data.has_special_flag(p_flag)


## 直接命中 Ship 时目标就是它；命中玩家模块时转给模块所属的船
func _get_status_target(p_entity: Entity) -> Ship:
	if p_entity is Ship:
		return p_entity as Ship
	if p_entity is Raft:
		return (p_entity as Raft).get_owner_ship()
	return null


## 爆炸（溅射）：在命中点画一个扩张渐淡的圈，并对半径内的其他敌对目标结算衰减伤害
## 判定走圆形形状查询（区域、与子弹同一 collision_mask），规则沿用 _can_interact_with；
## 直接命中的 p_direct 已吃过全额直击伤害，这里排除它，避免双重结算
func _explode(p_direct: Entity) -> void:
	# 有全屏冲击波特效的弹药（聚能核弹）用冲击波表现，不再叠一层大号填充爆炸圈
	if data.shockwave_radius <= 0.0:
		_spawn_explosion_ring()
	
	var shape := CircleShape2D.new()
	shape.radius = data.splash_radius
	var exclude_rids: Array[RID] = [get_rid()]
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, global_position)
	params.collide_with_areas = true
	params.collide_with_bodies = false
	params.collision_mask = collision_mask
	params.exclude = exclude_rids
	
	var hits := get_world_2d().direct_space_state.intersect_shape(params, 32)
	if hits.is_empty():
		return
		
	var direct_rid: RID = p_direct.get_rid() if p_direct != null else RID()
	var base_damage := _make_bullet_damage()
	var seen: Array[RID] = []
	for hit in hits:
		var collider: Object = hit["collider"]
		if not (collider is Entity):
			continue
		var entity := collider as Entity
		var rid := entity.get_rid()
		if rid == direct_rid or seen.has(rid):
			continue
		if not _can_interact_with(entity):
			continue
		seen.append(rid)
		
		# 线性衰减：爆心附近 60% → 边缘 25%
		var distance := global_position.distance_to(entity.global_position)
		var falloff := clampf(distance / data.splash_radius, 0.0, 1.0)
		var ratio := lerpf(SPLASH_CENTER_RATIO, SPLASH_EDGE_RATIO, falloff)
		var splash := Damage.new()
		splash.energy = base_damage.energy * ratio
		splash.armor_break = base_damage.armor_break * ratio
		var applied := entity.take_damage(splash)
		_show_damage_number(entity.global_position, applied)
		if data.heal_on_hit_ratio > 0.0:
			_heal_player(applied * data.heal_on_hit_ratio)
	
	
## 在命中点生成一个爆炸圈节点（沿用子弹颜色，随子弹销毁不受影响）
func _spawn_explosion_ring() -> void:
	var ring_script := load(EXPLOSION_RING_PATH) as Script
	if ring_script == null:
		return
	var parent := get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent == null:
		return
	var ring := ring_script.new() as Node2D
	if ring == null:
		return
	ring.call(&"setup", data.splash_radius, data.get_modulate())
	parent.add_child(ring)
	ring.global_position = global_position


## 在命中点生成冲击波特效节点（纯表现、无伤害，沿用子弹颜色）
func _spawn_shockwave() -> void:
	var wave_script := load(SHOCKWAVE_SCRIPT_PATH) as Script
	if wave_script == null:
		return
	var parent := get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent == null:
		return
	var wave := wave_script.new() as Node2D
	if wave == null:
		return
	wave.call(&"setup", data.shockwave_radius, data.get_modulate())
	parent.add_child(wave)
	wave.global_position = global_position
	
	
## 第二步：弹射。只看剩余次数与命中法线，不看伤害结果
## 角度修正是「命中之后、按反射结果修正」：
## 先算镜面反射角，再在反射角上加减 RICOCHET_JITTER_DEGREE。
## 不修正入射角——入射方向是子弹真实飞过来的方向，改它等于凭空拐弯，
## 还会让贴近墙面飞行的子弹被抖进墙里
##
## p_clear_hits：这一撞算不算「打中了一个目标」。
## 只有打中船才为真，撞墙为假——墙只是弹射的跳板，不该重置索敌
func _handle_ricochet(p_normal: Vector2, p_clear_hits: bool) -> void:
	if data.ricochet_left <= 0:
		die()
		return
		
	data.ricochet_left -= 1
	
	# 没有法线时无法确定反射方向，按销毁处理，避免子弹乱飞
	if p_normal.is_zero_approx():
		die()
		return
		
	# 先镜面反射：这一步决定「往哪半边飞」
	var bounced := Vector2.from_angle(angle).bounce(p_normal).angle()
	
	# 再在反射角上做修正：在 ±RICOCHET_JITTER_DEGREE 之间连续取值，
	# 让连续弹射一路不断偏转，不会沿同一条直线来回弹
	var jitter := deg_to_rad(randf_range(-RICOCHET_JITTER_DEGREE, RICOCHET_JITTER_DEGREE))
	var corrected := bounced + jitter
	
	# 修正必须留在法线外侧：擦着墙飞进来的子弹反射后几乎与墙平行，
	# 大角度修正可能把它抖回墙里，下一帧立刻又撞一次同一面墙。
	# 这种情况下放弃修正，用纯反射角——宁可呆板也不能原地抖
	if Vector2.from_angle(corrected).dot(p_normal) < 0.0:
		corrected = bounced
		
	angle = corrected
	
	# 打到船就清空命中记录，让追踪重新索敌：
	# 不清的话，唯一目标一旦被打过就永远选不中，弹射在单敌人场景下
	# 等于白给（弹出去再也打不到东西）。清空之后追踪能重新锁定同一个敌人，
	# 弹射模块就从「只能群攻」变成「单目标也能多打一次」。
	#
	# 不会退回「体内无限振荡」：每一次命中都要花掉一次 ricochet_left，
	# 次数有限所以必然终止，最坏情况下打 ricochet_left + 1 次就销毁
	if p_clear_hits:
		_hit_rids.clear()
		
		
## 飘字同时存在的上限，也是池的容量
## 12 已经超过人眼在 0.5 秒淡出期内能分辨的数字个数，再多只会糊成一片
const FLOAT_POOL_SIZE: int = 12
## 飘字上飘的距离与时长
const FLOAT_RISE: float = 24.0
const FLOAT_DURATION: float = 0.5

## 一颗子弹的最长存活秒数，到点无条件销毁
## 兜底用：正常子弹要么命中要么飞出界，都远早于这个时长。
## 但一旦出现「卡在某个碰撞体内部」这种几何死角，子弹会永远留下来，
## 同屏累积几百颗之后每帧的扫掠开销就压不住了，所以给一条硬上限
const MAX_LIFETIME: float = 15.0

## 飘字节点池，所有子弹共用同一份
## 伤害飘字是高频短命节点：弹幕最密时一帧能产生几十个，
## 每个都要 Node2D 加 Label 加 Tween，0.5 秒内同时存活又同时析构。
## 池化后节点数恒定，命中再密也不再增长
static var _float_pool: Array[Node2D] = []
## 池满后的复用游标，按先进先出循环
static var _float_cursor: int = 0


## 在命中位置飘出一个伤害数字，0.5 秒内上飘并淡出
## 显示的是 take_damage 返回的实际伤害总和，护盾溢出打到本体时也只算一次
func _show_damage_number(p_position: Vector2, p_amount: float) -> void:
	if p_amount <= 0.0:
		return
		
	var parent := get_tree().current_scene
	if parent == null:
		return
		
	# 池里的节点挂在主场景下，切换阶段不会连带释放，所以正常情况下无需重建。
	# 只在节点确实失效时重建，避免拿着 freed 引用去写字段
	var container := _take_float_node(parent)
	
	# 复用同一个节点时上一轮的 tween 还在跑，必须先杀掉再建新的，
	# 否则旧 tween 会改写刚设好的数值和透明度。
	# 取之前必须 has_meta：刚造出来的节点还没存过 tween，
	# get_meta 的默认值参数不吞错误，key 不存在时照样往错误流报一条
	var previous: Tween = container.get_meta(&"tween") if container.has_meta(&"tween") else null
	if previous != null and previous.is_valid():
		previous.kill()
		
	container.position = p_position
	container.modulate.a = 1.0
	(container.get_child(0) as Label).text = "%.2f" % p_amount
	container.show()
	
	var tween := container.create_tween()
	tween.set_parallel(true)
	tween.tween_property(container, "position:y", p_position.y - FLOAT_RISE, FLOAT_DURATION)
	tween.tween_property(container, "modulate:a", 0.0, FLOAT_DURATION)
	tween.chain().tween_callback(container.hide)
	container.set_meta(&"tween", tween)
	
	
## 取一个飘字节点：池没满就新建，满了就循环复用最老的那个
## 被复用的数字本来就已经看不清了，直接覆盖不会损失信息
func _take_float_node(p_parent: Node) -> Node2D:
	if _float_pool.size() < FLOAT_POOL_SIZE:
		var fresh := _make_float_node()
		p_parent.add_child(fresh)
		_float_pool.append(fresh)
		return fresh
		
	var slot := _float_cursor
	_float_cursor = (_float_cursor + 1) % FLOAT_POOL_SIZE
	
	var reused := _float_pool[slot]
	
	# 节点被外部释放过就换一个新的顶上，保持池容量与下标不变
	if not is_instance_valid(reused):
		var replacement := _make_float_node()
		p_parent.add_child(replacement)
		_float_pool[slot] = replacement
		return replacement
		
	return reused
	
	
## 造一个空的飘字节点：容器加一个还没填字的 Label
func _make_float_node() -> Node2D:
	var container := Node2D.new()
	container.z_index = 4000
	
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(1.0, 1.0, 0.4))
	container.add_child(label)
	
	return container
	
	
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
