class_name EnemyManager
extends Node2D
## 敌人波次生成与回收
## 原型阶段不做对象池，敌人死亡后直接 queue_free

signal wave_cleared

## 敌人模板场景
@export var enemy_scene: PackedScene
## 本波使用的敌人配置，为空时用模板场景内联的那份
@export var enemy_config: EnemyConfig
## 敌人要攻击的目标
@export var target_entity: Entity
## 一波的敌人数量
@export var wave_size: int = 5
## 两次生成之间的物理帧间隔
@export var spawn_interval_frames: int = 60
## 本波编队数量的倍率（无尽模式逐波放大；普通波次保持 1.0）
var wave_count_scale: float = 1.0
## 敌人生成的纵向位置（世界坐标，玩家在原点附近）
@export var spawn_y: float = -280.0
## 敌人生成的横向随机范围
@export var spawn_x_range: float = 200.0
## 敌人子弹飞出这个矩形就销毁，由 Sandbox 注入
var despawn_bounds: Rect2 = Rect2()
## 游玩区矩形，不含右侧 UI，由 Sandbox 注入
## spawn_one 时会塞进敌人的 extra_data，需要它的状态自己取
var play_bounds: Rect2 = Rect2()

## 战斗区 = 当前可见视野（按相机缩放实时更新）外扩一圈，敌人最多在屏幕外一小段。
## 外扩：给从屏幕外飞入的出生点留空间，同时不让敌人真的跑出视野。
const COMBAT_VIEW_MARGIN: Vector2 = Vector2(60.0, 60.0)
## 当前可见视野半幅（世界像素），由航行场景按 camera.zoom 每帧同步；
## 默认值 = 1152×648 逻辑分辨率在 zoom 1.6 下的半幅（360×202.5）
var _view_half_size: Vector2 = Vector2(360.0, 202.5)
## 战斗区半幅 = 视野半幅 + 外扩
var _combat_half_size: Vector2 = Vector2(420.0, 262.5)

## 以目标（玩家）为中心的战斗区，每帧刷新；波次状态用它做生成基准
var combat_bounds: Rect2 = Rect2()
## 地图边界缓存（play_bounds 注入后存一份，避免被战斗区覆盖）
var _map_bounds: Rect2 = Rect2()

## 当前波次资源，为空时走下面的默认刷怪流程
var wave: EnemyWaveConfig
## 当前波次的行为，由 wave.behavior_script 创建；为空时同样走默认流程
var wave_behavior: State
## 当前波次可用的敌人配置，key 是 EnemyConfig.key
var wave_enemy_configs: Dictionary = {}

## 目标最近一次有效的位置
## 占位逻辑：目标被销毁后敌人继续瞄准这里。以后要做真正的失败流程或者尸体，
## 改 _update_target_cache 和 _apply_fallback_to_alive_enemies 这两处就够了
var last_target_position: Vector2 = Vector2.ZERO
var _has_target_position: bool = false
## 已经处理过「目标丢失」这件事，避免每帧重复遍历
var _target_lost: bool = false

## 本波还没生成的敌人数量
var _remaining: int = 0
## 场上还活着的敌人数量
var _alive: int = 0
## 距离下一次生成的帧数
var _cooldown_frames: int = 0
## 是否处在生成阶段
var _is_spawning: bool = false


## 开始一波；重复调用会先清场再重新开始
## 传了 wave 且它配了 behavior_script 时，刷怪节奏交给波次行为，默认流程不再跑
func start_wave(p_wave: EnemyWaveConfig = null) -> void:
	clear_all()
	
	wave = p_wave
	_build_wave_config_dict(p_wave)
	wave_behavior = _create_wave_behavior(wave)
	
	if wave_behavior != null:
		return
		
	_remaining = wave_size
	_cooldown_frames = 0
	_is_spawning = true
	
	
## 按 key 取当前波次里的敌人配置，波次状态刷怪时用
func get_wave_enemy_config(p_key: StringName) -> EnemyConfig:
	var config := wave_enemy_configs.get(p_key) as EnemyConfig
	if config == null:
		push_error("当前波次没有 key 为 %s 的敌人配置" % p_key)
	return config
	
	
## 清场：停刷怪、退波次行为、销毁场上所有敌人
## **开新波前必须先清**：旧波敌人残留会让 `_alive` 与场上实际数量对不上，
## 清场判定永远不成立，波次就卡死在这一波
func clear_all() -> void:
	_is_spawning = false
	_remaining = 0
	_alive = 0
	wave_enemy_configs.clear()
	
	if wave_behavior != null:
		wave_behavior.on_exit()
		wave_behavior = null
		
	wave = null
	
	for enemy in get_children():
		if enemy is EnemyShip:
			enemy.queue_free()
			
			
## 场上还活着的敌人数量，波次状态用来判断是否清场
func get_alive_count() -> int:
	return _alive
	
	
## BOSS 用的场景。**单独一个字段而不是塞进 EnemyConfig**：
## 配置描述「数值」，指向哪个场景属于「怎么生成」，两者别混
@export var boss_scene: PackedScene

## 立刻生成一只敌人，不参与波次计数以外的逻辑
## p_config 为空时用管理器自己的 enemy_config
## p_scene 为空时用通用敌人场景；BOSS 波会传自己的场景进来
func spawn_one(p_config: EnemyConfig = null, p_scene: PackedScene = null) -> EnemyShip:
	var scene := p_scene if p_scene != null else enemy_scene
	if scene == null:
		push_error("EnemyManager 没有配置敌人场景")
		return null
		
	var enemy := scene.instantiate() as EnemyShip
	if enemy == null:
		push_error("EnemyManager 的敌人场景不是 EnemyShip")
		return null
		
	var config := p_config if p_config != null else enemy_config
	if config != null:
		enemy.config = config
	# 玩家可能已经死了，freed 的引用赋给带类型的属性会直接报错，先判有效
	if is_instance_valid(target_entity):
		enemy.target_entity = target_entity
	elif _has_target_position:
		# 目标已经没了，新刷的敌人直接带上最后已知位置
		enemy.extra_data[&"fallback_target"] = last_target_position
	enemy.despawn_bounds = despawn_bounds
	enemy.extra_data[&"play_bounds"] = get_combat_bounds()
	var spawn_center := get_combat_bounds().get_center()
	enemy.position = Vector2(
		spawn_center.x + randf_range(-spawn_x_range, spawn_x_range),
		spawn_center.y + spawn_y
	)
	
	add_child(enemy)
	_alive += 1
	enemy.stats.died.connect(_on_enemy_died.bind(enemy))
	
	return enemy
	
	
## 波次状态认为本波结束时调它，直接转发信号
func notify_wave_cleared() -> void:
	wave_cleared.emit()
	
	
## 每帧记录目标的最后有效位置，目标一失效就把这个位置发给场上所有敌人
## 占位逻辑：以后要做真正的失败流程时改这里
func _update_target_cache() -> void:
	if is_instance_valid(target_entity):
		last_target_position = target_entity.get_aim_position()
		_has_target_position = true
		_target_lost = false
		return
		
	if _has_target_position and not _target_lost:
		_target_lost = true
		_apply_fallback_to_alive_enemies()
		
		
## 把最后已知位置写进所有存活敌人的 extra_data
## 占位逻辑：以后要换成别的行为（比如乱飞、撤退）改这里
func _apply_fallback_to_alive_enemies() -> void:
	for child in get_children():
		if child is EnemyShip:
			(child as EnemyShip).extra_data[&"fallback_target"] = last_target_position
			
			
## 每帧：缓存目标位置 → 有波次行为就全交给它，否则跑默认刷怪流程
## **有行为时提前 return**：默认流程与波次行为是两套刷怪逻辑，并行跑会双倍出怪
func _physics_process(delta: float) -> void:
	_update_target_cache()
	_refresh_combat_bounds()
	
	# 配了波次行为就完全交给它，默认流程不参与
	if wave_behavior != null:
		wave_behavior.physics_update(delta)
		return
		
	if not _is_spawning:
		return
		
	if _remaining <= 0:
		_is_spawning = false
		_check_wave_cleared()
		return
		
	if _cooldown_frames > 0:
		_cooldown_frames -= 1
		return
		
	spawn_one()
	_remaining -= 1
	_cooldown_frames = spawn_interval_frames


## 航行场景每帧同步当前可见视野半幅（世界像素，= 逻辑分辨率 / zoom / 2），
## 战斗区跟着缩放实时变化：视野拉远敌人活动范围也变大，不会永远卡在屏幕中间
func set_view_half_size(p_half_size: Vector2) -> void:
	_view_half_size = Vector2(maxf(p_half_size.x, 0.0), maxf(p_half_size.y, 0.0))
	_combat_half_size = _view_half_size + COMBAT_VIEW_MARGIN


## 取当前战斗区（未刷新过时退回地图游玩区）
func get_combat_bounds() -> Rect2:
	if combat_bounds.has_area():
		return combat_bounds
	return play_bounds


## 刷新以玩家为中心的战斗区，并同步给场上所有活着的敌人
## **目标移动时战斗区跟着走**：敌人会被限制在玩家视野范围内
func _refresh_combat_bounds() -> void:
	if play_bounds.has_area():
		_map_bounds = play_bounds
		
	var center := _map_bounds.get_center() if _map_bounds.has_area() else Vector2.ZERO
	if is_instance_valid(target_entity):
		center = target_entity.get_aim_position()
	elif _has_target_position:
		center = last_target_position
		
	var rect := Rect2(center - _combat_half_size, _combat_half_size * 2.0)
	if _map_bounds.has_area():
		rect = rect.intersection(_map_bounds)
	combat_bounds = rect
	
	var bounds_for_enemies := combat_bounds if combat_bounds.has_area() else play_bounds
	for child in get_children():
		if child is EnemyShip:
			(child as EnemyShip).extra_data[&"play_bounds"] = bounds_for_enemies
	
	
## 敌人死亡：扣存活计数，并决定要不要自己宣布清场
## **走波次行为时不判清场**：由波次状态自己发 wave_cleared，否则同一次清场会发两遍
func _on_enemy_died(p_death_cause: Variant, p_enemy: EnemyShip) -> void:
	_alive = maxi(_alive - 1, 0)
	if is_instance_valid(p_enemy):
		_handle_enemy_killed(p_death_cause, p_enemy)
	
	# 走波次行为时，清场判定交给波次状态自己，避免 wave_cleared 发两次
	if wave_behavior != null:
		return
		
	_check_wave_cleared()


## 击杀奖励：概率掉金币、死后分裂。只有真被打死才算，离开战斗区/被挤死不触发
func _handle_enemy_killed(p_death_cause: Variant, p_enemy: EnemyShip) -> void:
	if p_death_cause == ShipStats.DeathCause.LEFT_SCREEN \
			or p_death_cause == ShipStats.DeathCause.CRUSHED:
		return
	var config := p_enemy.config
	if config == null:
		return
	# 击杀金币：
	# ① 先算敌人自己的概率掉落
	# ② 贪婪之锤：额外加上（波次数 × 10），它在概率与抉择之前结算
	# ③ 概率与抉择：对“本次击杀获得的金币总额”做 50% 翻倍 / 50% 归零
	var gold_amount := 0
	if config.gold_chance > 0.0 and config.gold_max > 0 and randf() < config.gold_chance:
		var low := maxi(config.gold_min, 1)
		var high := maxi(config.gold_max, low)
		gold_amount = randi_range(low, high)
	gold_amount += RunModifiers.greed_hammer_gold(RunData.current_wave_number)
	if gold_amount > 0 and RunModifiers.has_heirloom(RunModifiers.HEIRLOOM_COIN_FLIP):
		if randf() < 0.5:
			gold_amount *= 2
		else:
			gold_amount = 0
	# 额外奖励“赏金猎人”：击杀获得的金币翻倍
	if gold_amount > 0:
		gold_amount = int(round(float(gold_amount) * RunBuffs.kill_gold_multiplier()))
	if gold_amount > 0:
		RunData.add_gold(float(gold_amount))
		_spawn_gold_text(p_enemy.position, gold_amount)

	# 生物发电电池：每击杀一个敌人，所有拥有储能池的玩家模块储能 +1
	if RunModifiers.has_heirloom(RunModifiers.HEIRLOOM_BIO_BATTERY):
		var battery_tree := get_tree()
		if battery_tree != null:
			var battery_player := battery_tree.get_first_node_in_group(&"entity_player") as PlayerShip
			if battery_player != null and battery_player.raft_manager != null:
				for raft in battery_player.raft_manager.get_rafts():
					if raft != null and is_instance_valid(raft):
						raft.add_module_energy(1.0)

	# 石板：击杀敌人后恢复 5% 最大生命
	var heal_fraction := RunModifiers.kill_heal_fraction()
	if heal_fraction > 0.0:
		var tree := get_tree()
		if tree != null:
			var player := tree.get_first_node_in_group(&"entity_player") as PlayerShip
			if player != null and player.stats != null:
				player.stats.heal_fraction(heal_fraction)

	# 额外奖励“击杀回充”：击杀敌人后回复 3 点生命与 3 点护盾
	var kill_restore := RunBuffs.kill_restore_amount()
	if kill_restore > 0.0:
		var restore_tree := get_tree()
		if restore_tree != null:
			var restore_player := restore_tree.get_first_node_in_group(&"entity_player") as PlayerShip
			if restore_player != null and restore_player.stats != null \
					and restore_player.stats.is_alive():
				restore_player.stats.hp = minf(
					restore_player.stats.max_hp,
					restore_player.stats.hp + kill_restore
				)
				restore_player.stats.shield = minf(
					restore_player.stats.max_shield,
					restore_player.stats.shield + kill_restore
				)

	# 死亡分裂
	if config.split_key != &"" and config.split_count > 0:
		var child_config := wave_enemy_configs.get(config.split_key) as EnemyConfig
		if child_config == null:
			push_error("死亡分裂找不到敌人配置 key：%s" % config.split_key)
			return
		var origin := p_enemy.position
		for i in config.split_count:
			var child := spawn_one(child_config)
			if child == null:
				continue
			var angle := TAU * (float(i) + 0.5) / float(config.split_count)
			child.position = origin + Vector2.from_angle(angle) * 18.0


## 金币飘字（击杀掉落时在敌人位置浮起）
func _spawn_gold_text(p_position: Vector2, p_amount: int) -> void:
	var label := Label.new()
	label.text = "金币 +%d" % p_amount
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.95))
	label.add_theme_constant_override("outline_size", 4)
	label.position = p_position + Vector2(-28.0, -26.0)
	label.z_index = 50
	add_child(label)
	var tween := create_tween()
	tween.tween_property(label, "position:y", label.position.y - 26.0, 0.8)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.8)
	tween.tween_callback(label.queue_free)
	
	
## 生成完毕且场上没有活着的敌人时，宣布本波结束
func _check_wave_cleared() -> void:
	if _is_spawning or _remaining > 0 or _alive > 0:
		return
	wave_cleared.emit()
	
	
## 按每个敌人配置的 key 建当前波次的字典
## 空 key 和重复 key 都会报警并跳过，避免波次状态拿到不确定的配置
func _build_wave_config_dict(p_wave: EnemyWaveConfig) -> void:
	wave_enemy_configs.clear()
	
	if p_wave == null:
		return
		
	for config in p_wave.enemy_configs:
		if config == null:
			continue
			
		if config.key == &"":
			push_error("敌人配置没有填 key：%s" % config.resource_path)
			continue
			
		if wave_enemy_configs.has(config.key):
			push_error("敌人配置 key 重复，已跳过：%s" % config.key)
			continue
			
		wave_enemy_configs[config.key] = config
		
		
## 按波次资源创建行为，原理同木筏与敌人
## 单个状态和状态机都支持；配置的资源为空时返回空，走默认刷怪流程
func _create_wave_behavior(p_wave: EnemyWaveConfig) -> State:
	if p_wave == null or p_wave.behavior_script == null:
		return null
		
	var behavior := p_wave.behavior_script.new() as State
	if behavior == null:
		push_error("EnemyWaveConfig.behavior_script 不是 State 子类")
		return null
		
	# 注入宿主
	if behavior is WaveStateMachine:
		(behavior as WaveStateMachine).manager = self
		(behavior as WaveStateMachine).wave = p_wave
	elif behavior is WaveState:
		(behavior as WaveState).manager = self
		(behavior as WaveState).wave = p_wave
		
	# 状态机要注册子状态
	if behavior is StateMachine:
		(behavior as StateMachine).state_scripts = p_wave.state_scripts
		
	behavior.on_enter()
	
	return behavior
