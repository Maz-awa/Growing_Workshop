class_name EnemyShip
extends Ship
## 敌人的意思是不是哥们
const BULLET_SCENE := preload("res://_Project/bullet/actual/bullet.tscn")
## 血条满宽，两条共用。**按实例可调**：BOSS 体型大，24px 的血条挂在身上看不见
@export var bar_width: float = 24.0

## 攻击目标
@export var target_entity: Entity
## 敌人的全部数值与状态机配置
@export var config: EnemyConfig

var target_position: Vector2
var behavior: State
## 外部附加的临时数据，EnemyShip 不关心里面有什么
## 需要额外参数的敌人状态自己按约定的 key 读取，没给就用状态的默认值
var extra_data: Dictionary = {}
## 自己发射的子弹飞出这个矩形就销毁，由 EnemyManager 注入
var despawn_bounds: Rect2 = Rect2()

## 敌人的碰撞箱
## 因为 bullet.gd 里已经玩过了“圆形的碰撞箱是不是应该叫碰撞桶”这个梗，这里就不玩了
@onready var hit_shape: CollisionShape2D = $CollisionShape2D

## 无人机分组（DroneUnit._on_ready 登记）：在范围内的无人机会吸引敌人仇恨
const DRONE_GROUP: StringName = &"entity_drone"
## 无人机吸引仇恨的作用半径（世界像素）
const DRONE_ATTRACT_RADIUS: float = 160.0
## 禁咒立场分组与免疫的 BOSS key
const CURSE_FIELD_GROUP: StringName = &"curse_field"
const BOSS_CONFIG_KEY: StringName = &"boss"

## 敌人攻击伤害的波次成长：第 1 波为基础伤害的 50%，每经过 1 波再提高基础伤害的 5%
const ATTACK_DAMAGE_BASE_MULTIPLIER: float = 0.5
const ATTACK_DAMAGE_PER_WAVE: float = 0.05

## 护盾条，浅蓝色，在上面
@onready var _shield_bar: ColorRect = $HealthBar/ShieldBar
## 本体条，黄色，在下面
@onready var _body_bar: ColorRect = $HealthBar/BodyBar

## 蜘蛛网：受伤后 5 秒内把本帧实际位移压到 90%（各敌人状态不用各自改速度）
const WEB_SLOW_DURATION: float = 5.0
const WEB_SLOW_FACTOR: float = 0.9
var _web_slow_left: float = 0.0


## 每帧：刷新瞄准点 → 护盾回充 → 跑行为状态机
## **回盾放在行为之前**：同一帧内先回盾再判定，玩家看到的血条是回完的那一版
func _physics_process(delta: float) -> void:
	target_position = get_target_position()
	
	# 护盾自动恢复。放在行为之前：同一帧内先回盾再判定，玩家看到的血条是回完的
	var enemy_stats := get_stats()
	if enemy_stats != null:
		enemy_stats.tick_regen(delta)
	
	var previous_position := global_position
	if behavior != null:
		behavior.physics_update(delta)
		
	_clamp_to_combat_bounds()
	# 蜘蛛网：本帧行为移动了多少，就只保留 90%（对任何敌人行为都生效）
	if _web_slow_left > 0.0:
		var moved := global_position - previous_position
		global_position = previous_position + moved * WEB_SLOW_FACTOR
		_web_slow_left = maxf(_web_slow_left - delta, 0.0)


## 受到伤害（子弹/炮弹）；带蜘蛛网时刷新 5 秒减速
func take_damage(damage: Damage) -> float:
	var applied := super.take_damage(damage)
	if applied > 0.0 and RunModifiers.has_heirloom(RunModifiers.HEIRLOOM_SPIDER_WEB):
		_web_slow_left = WEB_SLOW_DURATION
	return applied


## 受到真实伤害（激光等）；同样触发蜘蛛网
func take_true_damage(p_energy: float) -> float:
	var applied := super.take_true_damage(p_energy)
	if applied > 0.0 and RunModifiers.has_heirloom(RunModifiers.HEIRLOOM_SPIDER_WEB):
		_web_slow_left = WEB_SLOW_DURATION
	return applied


## 把敌人限制在以玩家为中心的战斗区内，防止跑到屏幕外
## 小怪靠飞出战斗区判退场（LEFT_SCREEN），不参与这个夹取
func _clamp_to_combat_bounds() -> void:
	if config != null and config.key == &"small":
		return
	var bounds: Rect2 = extra_data.get(&"play_bounds", Rect2())
	if not bounds.has_area():
		return
	global_position = global_position.clamp(bounds.position, bounds.end)
		
		
## 船创建完成后的初始化，Ship._ready 会先建好 stats 再走到这里
func _on_ready() -> void:
	# 供需要找最近敌人的东西（比如重炮木筏）使用
	add_to_group(&"entity_enemy")
	
	# 敌人自己的贴图（没配就沿用场景里的占位图）
	if config != null and config.sprite_texture != null:
		var sprite := get_node_or_null(^"Sprite2D") as Sprite2D
		if sprite != null:
			sprite.texture = config.sprite_texture
			if sprite is TextureFit:
				(sprite as TextureFit).refit()
	
	# 整体缩放要在血条刷新前设好，否则血条宽度按基准值算会错位
	if config != null and not is_equal_approx(config.scale, 1.0):
		scale = Vector2(config.scale, config.scale)
		
	behavior = _create_behavior()
	
	# Ship._ready 已经建好 stats，这里接血条
	get_stats().hp_changed.connect(_on_hp_changed)
	get_stats().shield_changed.connect(_on_shield_changed)
	_refresh_health_bars()
	
	
## 本体血量变化
func _on_hp_changed(_current: float, _maximum: float) -> void:
	_refresh_health_bars()
	
	
## 护盾变化
func _on_shield_changed(_current: float, _maximum: float) -> void:
	_refresh_health_bars()
	
	
## 按当前血量和护盾刷新两根条，没有护盾上限时直接隐藏护盾条
func _refresh_health_bars() -> void:
	var enemy_stats := get_stats()
	if enemy_stats == null:
		return
		
	var body_ratio := 0.0
	if enemy_stats.max_hp > 0.0:
		body_ratio = enemy_stats.hp / enemy_stats.max_hp
		
	var shield_ratio := 0.0
	if enemy_stats.max_shield > 0.0:
		shield_ratio = enemy_stats.shield / enemy_stats.max_shield
		
	_body_bar.size.x = bar_width * clampf(body_ratio, 0.0, 1.0)
	_shield_bar.size.x = bar_width * clampf(shield_ratio, 0.0, 1.0)
	_shield_bar.visible = enemy_stats.max_shield > 0.0
	
	
## 敌人死亡时放音效，之后交给 Ship._on_death 销毁
## 自然离开战斗区域的不算阵亡，不放音效
## 击杀是最高优先级：第三个参数强制跳过任何限流，死几个响几次。
## 它本来频率也不高，真正高频的命中音效才是需要压的那个
func _on_death(p_death_cause) -> void:
	if p_death_cause != ShipStats.DeathCause.LEFT_SCREEN:
		var sfx := &"enemy_death"
		if config != null and config.key == BOSS_CONFIG_KEY:
			sfx = &"boss_death"
		AudioManager.play_sfx(sfx, -8.0, true)
	super(p_death_cause)
	
	
## 是否被禁咒立场封锁攻击：所在范围内存在生效中的领域且自身不是 BOSS
## 所有敌人攻击都经 `fire_at()`，这里统一拦截，各状态不用各自判断
func is_attack_blocked() -> bool:
	if config != null and config.key == BOSS_CONFIG_KEY:
		return false
	var tree := get_tree()
	if tree == null:
		return false
	for node in tree.get_nodes_in_group(CURSE_FIELD_GROUP):
		if not is_instance_valid(node):
			continue
		if node.has_method(&"blocks_enemy") and bool(node.call(&"blocks_enemy", self)):
			return true
	return false


## 朝目标位置发射一颗子弹
## 子弹模板由调用方（攻击状态）提供，敌人本体不再持有攻击参数
func fire_at(p_target_position: Vector2, p_data: BulletData) -> void:
	if p_data == null:
		push_error("EnemyShip.fire_at 收到空 BulletData，无法开火")
		return
	# 禁咒立场：领域内敌人无法攻击（BOSS 免疫），开火请求直接丢弃
	if is_attack_blocked():
		return
	AudioManager.play_sfx(&"enemy_fire", -22.0)
		
	# 每发都复制一份，避免多个敌人共用同一个 BulletData 时把 buff 写穿
	var data := p_data.duplicate(true) as BulletData
	data.faction = faction
	var attack_damage_multiplier := _attack_damage_wave_multiplier()
	data.energy *= attack_damage_multiplier
	data.armor_break *= attack_damage_multiplier
	
	var bullet := BULLET_SCENE.instantiate() as Bullet
	bullet.setup(data, (p_target_position - global_position).angle(), global_position)
	bullet.add_to_group(&"world_bullet")
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = global_position
	# 敌人子弹以玩家视野外扩后的战斗区作为出界范围，飞出即销毁；
	# 地图边界 despawn_bounds 仍作为没有战斗区数据时的兜底（玩家子弹不受影响）
	var bullet_bounds: Rect2 = despawn_bounds
	var combat_bounds: Variant = extra_data.get(&"play_bounds")
	if combat_bounds is Rect2:
		var rect: Rect2 = combat_bounds
		if rect.has_area():
			bullet_bounds = rect
	bullet.despawn_bounds = bullet_bounds
	
	
## 当前波次的敌人攻击伤害倍率：第 1 波 50%，之后每波 +5%（按基础伤害加算）
func _attack_damage_wave_multiplier() -> float:
	var cleared_waves := maxi(RunData.current_wave_number - 1, 0)
	return ATTACK_DAMAGE_BASE_MULTIPLIER + float(cleared_waves) * ATTACK_DAMAGE_PER_WAVE


## 取 EnemyStats 视图。基类 `stats` 是 ShipStats，强转失败时报出来
## **必须报错而不是返回空**：回盾与血条都靠它，静默返回空会表现成「敌人永不掉血」
func get_stats() -> EnemyStats:
	var enemy_stats := stats as EnemyStats
	if enemy_stats == null:
		push_error("EnemyShip 的 stats 不是 EnemyStats")
	return enemy_stats
	
	
## 外部通过 extra_data 传「目标丢失后的瞄准点」用的 key
const FALLBACK_TARGET_KEY: StringName = &"fallback_target"


## 最近的、在仇恨范围内的无人机（没有返回 null）
## 无人机一定程度吸引敌人火力：在半径内的无人机比玩家本体优先成为目标
func _find_drone_attractor() -> Node2D:
	var tree := get_tree()
	if tree == null:
		return null
	var nearest: Node2D = null
	var best := DRONE_ATTRACT_RADIUS * DRONE_ATTRACT_RADIUS
	for node in tree.get_nodes_in_group(DRONE_GROUP):
		if not is_instance_valid(node):
			continue
		var drone := node as Node2D
		if drone == null:
			continue
		var d := global_position.distance_squared_to(drone.global_position)
		if d <= best:
			best = d
			nearest = drone
	return nearest


## 获得目标实体的瞄准坐标
## 目标可能在游戏过程中被销毁，freed 的引用不能直接判 null，用 is_instance_valid
## 目标没了就退回外部给的最后已知位置，占位逻辑
func get_target_position() -> Vector2:
	var drone := _find_drone_attractor()
	if drone != null:
		return drone.get_aim_position()
	if is_instance_valid(target_entity):
		return target_entity.get_aim_position()
		
	var fallback: Variant = extra_data.get(FALLBACK_TARGET_KEY)
	if fallback is Vector2:
		return fallback
		
	return global_position
	
	
## 按 EnemyConfig 建行为（状态机或单个状态），注入宿主并注册子状态
## 与 Raft._create_behavior 同构；配置缺 behavior_script 时直接报错，不做兜底
func _create_behavior() -> State:
	if config == null:
		push_error("EnemyShip 没有配置 EnemyConfig")
		return null
	if config.behavior_script == null:
		push_error("EnemyConfig 没有配置 behavior_script")
		return null
		
	var behavior := config.behavior_script.new() as State
	if behavior == null:
		push_error("EnemyConfig.behavior_script 不是 State 子类")
		return null
		
	# 注入敌人引用
	if behavior is EnemyStateMachine:
		(behavior as EnemyStateMachine).enemy_ship = self
	elif behavior is EnemyState:
		(behavior as EnemyState).enemy_ship = self
		
	# 状态机要注册子状态
	if behavior is StateMachine:
		(behavior as StateMachine).state_scripts = config.state_scripts
		
	behavior.on_enter()
	
	return behavior
	
	
## 用 EnemyConfig 灌数值。Ship._ready 里调，早于 _on_ready 接血条
## 所以 _on_ready 里可以直接 get_stats()，不必担心还没建
func _create_stats() -> EnemyStats:
	var enemy_stats := EnemyStats.new()
	enemy_stats.setup(config)
	return enemy_stats
