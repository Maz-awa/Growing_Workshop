extends Ship
## 无人机：基站放出的友军单位。
## 自主索敌攻击最近的敌人，并在 160px 内吸引敌人仇恨（EnemyShip 优先瞄准它）。
## 由 DroneBaseState 实例化并登记；死亡后由基站补架。

const MAX_HP: float = 8.0
const SPEED: float = 120.0
const ATTACK_RANGE: float = 320.0
const FIRE_INTERVAL: float = 0.9
const BULLET_DATA_PATH: String = "res://_Project/raft/rafts/drone_base_raft/drone_bullet_data.tres"
const BULLET_SCENE: PackedScene = preload("res://_Project/bullet/actual/bullet.tscn")
const ENEMY_GROUP: StringName = &"entity_enemy"
const TARGET_RETRY: float = 0.4
const FOLLOW_RADIUS: float = 64.0

var _fire_left: float = 0.0
var _retry_left: float = 0.0
var _target: Node2D = null
## 放出它的无人机基站模块；用来判断是否能吃“武器类模块”的职业/传家宝加成
var owner_raft: Raft = null


func _create_stats() -> ShipStats:
	var s := ShipStats.new()
	s.max_hp = MAX_HP
	s.max_shield = 0.0
	s.shield = 0.0
	s.hp = MAX_HP
	return s


func _on_ready() -> void:
	add_to_group(&"entity_drone")
	z_index = 8
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 7.0
	shape.shape = circle
	add_child(shape)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(stats) or not stats.is_alive():
		return
	_retry_left -= delta
	_fire_left = maxf(_fire_left - delta, 0.0)
	if _target == null or not is_instance_valid(_target) or _retry_left <= 0.0:
		_target = _find_enemy()
		_retry_left = TARGET_RETRY
	_move(delta)
	_attack()


## 最近的敌人（Node2D 或 Entity，取全局位置）
func _find_enemy() -> Node2D:
	var tree := get_tree()
	if tree == null:
		return null
	var best: Node2D = null
	var best_sq := INF
	for node in tree.get_nodes_in_group(ENEMY_GROUP):
		if not is_instance_valid(node):
			continue
		var enemy := node as Node2D
		if enemy == null:
			continue
		var d := global_position.distance_squared_to(enemy.global_position)
		if d < best_sq:
			best_sq = d
			best = enemy
	return best


func _move(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		queue_redraw()
		return
	var offset := _target.global_position - global_position
	var dist := offset.length()
	if dist > FOLLOW_RADIUS + 1.0:
		var step := minf(SPEED * delta, dist - FOLLOW_RADIUS)
		global_position += offset.normalized() * step
	queue_redraw()


func _attack() -> void:
	if _fire_left > 0.0 or _target == null or not is_instance_valid(_target):
		return
	var target_pos := _target.global_position
	if _target.has_method(&"get_aim_position"):
		target_pos = _target.call(&"get_aim_position")
	var offset := target_pos - global_position
	if offset.length() > ATTACK_RANGE:
		return
	var data := load(BULLET_DATA_PATH) as BulletData
	if data == null:
		return
	data = data.duplicate(true) as BulletData
	data.faction = faction
	var host: Node = null
	var tree := get_tree()
	if tree != null:
		host = tree.current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return

	# 无人机基站是“武器”分类模块：吃职业/传家宝的武器伤害、攻击速度和子弹袋加成
	var weapon_owner := _is_weapon_owner()
	var extra_projectiles := 0
	if weapon_owner:
		data.energy *= RunModifiers.weapon_damage_multiplier() * owner_raft.module_damage_multiplier()
		# 额外奖励的金币/低血量/波次增伤也作用于无人机伤害
		var extra_multiplier := RunBuffs.extra_outgoing_damage_multiplier()
		data.energy *= extra_multiplier
		data.armor_break *= extra_multiplier
		extra_projectiles = RunModifiers.extra_weapon_projectiles()
	for _i in 1 + extra_projectiles:
		var bullet := BULLET_SCENE.instantiate() as Bullet
		if bullet == null:
			break
		# 额外子弹按完整单发伤害结算（data 与主子弹相同）
		bullet.setup(data.duplicate(true) as BulletData, offset.angle(), global_position)
		bullet.add_to_group(&"world_bullet")
		host.add_child(bullet)
		bullet.global_position = global_position
	var interval := FIRE_INTERVAL
	if weapon_owner:
		interval *= RunModifiers.weapon_attack_interval_factor() * owner_raft.module_cooldown_multiplier()
	_fire_left = maxf(interval, 0.02)
	AudioManager.play_sfx(&"drone_fire", -22.0)


func _is_weapon_owner() -> bool:
	return owner_raft != null and is_instance_valid(owner_raft) \
		and RunModifiers.is_weapon_module(owner_raft.config)


func _draw() -> void:
	var hp_ratio := 1.0
	if is_instance_valid(stats):
		hp_ratio = clampf(stats.hp / maxf(stats.max_hp, 0.001), 0.0, 1.0)
	# 三角机身（朝上）
	var body := PackedVector2Array([Vector2(0, -8), Vector2(7, 6), Vector2(0, 2), Vector2(-7, 6)])
	draw_colored_polygon(body, Color(0.42, 0.82, 1.0, 0.95))
	draw_polyline(PackedVector2Array([Vector2(0, -8), Vector2(7, 6), Vector2(0, 2), Vector2(-7, 6), Vector2(0, -8)]), Color(0.08, 0.12, 0.2, 0.95), 1.6)
	# 中心灯
	draw_circle(Vector2.ZERO, 2.4, Color(1.0, 0.92, 0.55, 0.95))
	# 血条
	draw_rect(Rect2(-9, -14, 18, 2), Color(0.05, 0.07, 0.1, 0.85))
	if hp_ratio > 0.0:
		draw_rect(Rect2(-9, -14, 18.0 * hp_ratio, 2), Color(0.45, 0.95, 0.55, 0.95))


func get_aim_position() -> Vector2:
	return global_position
