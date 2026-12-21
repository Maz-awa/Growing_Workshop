class_name BulletManager
extends Node2D
## 舱内传递的调度器
## 两件事：真实子弹的统一发射、动画弹的对象池
## 数据的走向完全由木筏之间的连接决定，这里不再做任何路由判断


## 动画弹的场景文件
const TRANSIT_SCENE := preload("res://_Project/bullet/sprite/transit_sprite.tscn")
## 真实子弹的场景文件
const BULLET_SCENE = preload("res://_Project/bullet/actual/bullet.tscn")

## 世界层节点，用于挂载真实子弹或者别的船外的东西
@export var world_node: Node2D

## 一段舱内连接走完需要多少物理帧
## 所有连接共用这一个值，逻辑与动画都以它为准
## 15 帧 ≈ 0.25 秒，与旧的「半格 0.25 秒」手感一致
@export var transit_frames: int = 15

## 散射时总伤害的放大系数：分成 n 份后，每份 = 基础伤害 × 1.5 / n
## 1.5 是散射的补偿：弹丸分散意味着命中率下降，总量给 50% 补偿
## n = 1（单发）时同样按这个公式算，即单发也吃 1.5 倍
const SCATTER_DAMAGE_BONUS: float = 1.5
## 多弹丸散射的基准张角（度）
## 实际总张角 = 这个值 × (n - 1) / n，n 是弹丸数：
##   2 颗 → ±40°，3 颗 → ±53.3°，5 颗 → ±64°，8 颗 → ±70°
## 也就是说弹数越多扇形越宽，但最宽也不会到 160° 全开——
## 铺满 160° 时最外那颗几乎贴船身横飞，命中率低得像放烟花
const SCATTER_TOTAL_DEGREE: float = 160.0

## 一个输出口最多同时存在多少个动画
## 动画只是表现，不是逻辑：逻辑按时交付，动画被挤掉不影响数据到达。
## 5 已够看出「有东西在流动」；再多在 0.25 秒的飞行时长里完全重叠，
## 视觉上分不出多一个少一个，只是白烧 tween 和 Sprite2D 的开销
const MAX_TRANSIT_PER_PORT: int = 5

## 动画弹固定飞一格
## 这个距离让链上相邻模块的动画首尾相接：1×1 的 UP 口在 y-8，
## 飞一格到 y-24，而上游那块自己的 UP 口正好也在 y-24，
## 看起来就是「一颗弹连续穿过整条链」，不需要动画知道下游是谁
const TRANSIT_DISTANCE: float = Raft.CELL_SIZE

## 木筏查询入口，由宿主船在初始化时注入
var raft_manager: RaftManager
## 真实子弹飞出这个矩形就销毁，由 Sandbox 注入
var despawn_bounds: Rect2 = Rect2()

## 本帧待发射的真实子弹
var _pending_launches: Array[Dictionary] = []
## 动画弹挂载点（船），用局部坐标
var _transit_root: Node2D

## 每个出口正在播的动画数量：key 是「木筏实例 id + 世界方向」
## 按「口」而不是按「木筏」计数：一块木筏可能有多个出口，
## 全算一起的话，主出口把额度占满，其它出口就一个动画都不播了
var _transit_counts: Dictionary = {}


## 请求发射一颗真实子弹，本帧末尾统一发射。
## p_damage_multiplier：职业/传家宝带来的武器伤害倍率（默认 1.0），在切完弹丸数之后
## 乘到总伤害上，保证霰弹的「按总能量分装弹丸数」不被改变。
## p_scatter_multiplier：武器散射倍率（默认 1.0），作用在多弹丸扇形张角上；
## 单发炮塔的散射已经在 Raft 算方向时乘过。
## p_extra_projectiles：子弹袋带来的额外弹丸数（每次开火额外发射，按完整单发伤害结算）。
func request_launch(
		p_data: BulletData,
		p_angle: float,
		p_position: Vector2,
		p_damage_multiplier: float = 1.0,
		p_scatter_multiplier: float = 1.0,
		p_extra_projectiles: int = 0
) -> void:
	_pending_launches.append({
		"data": p_data,
		"angle": p_angle,
		"position": p_position,
		"damage_multiplier": maxf(p_damage_multiplier, 0.0),
		"scatter_multiplier": maxf(p_scatter_multiplier, 0.0),
		"extra_projectiles": maxi(p_extra_projectiles, 0),
	})
	
	
## 清掉全部真实子弹
func clear_all_world_bullets() -> void:
	for bullet in get_tree().get_nodes_in_group(&"world_bullet"):
		if bullet is Bullet:
			(bullet as Bullet).die()
		elif is_instance_valid(bullet):
			bullet.queue_free()
			
			
## 清掉全部动画弹，阶段切换时调
func clear_transits() -> void:
	# 名额表必须一起清：cancel() 走的是 queue_free，不经过完成回调，
	# 那些名额不会自己归还。留着的话下一次进战斗时，所有口的额度
	# 都停在 5/5，一个动画都播不出来
	_transit_counts.clear()
	
	if _transit_root == null or not is_instance_valid(_transit_root):
		return
		
	for child in _transit_root.get_children():
		if child is TransitSprite:
			(child as TransitSprite).cancel()
	
	
# ---- 动画 ----

## 播一段动画：从出口面段沿出口方向飞一格
## 轨迹只由「起点 + 方向 + 固定距离」决定，**不查连接图**——
## 动画是纯表现，连没连上看起来该一模一样；
## 跟着连接图变的话，拆掉下游模块会让弹的飞行轨迹突然改变，玩家无从理解
##
## p_seg 是这条边上的第几个面段。额度按面段独立计：
## 一条 5 格宽的边有 5 个出口，共用 5 个额度的话
## 看起来只有一个口在动，其余四个的动画被挤掉了
##
## 这个口已经在播的动画到上限就**直接不播**：动画是纯表现，
## 数据该走照走（逻辑侧另有 _outbox 按时交付，与此无关）。
## 挤掉而不是排队等：排队会让动画整体滞后于数据，
## 看到的是「弹早就打出去了，贴图还在路上慢慢爬」
func play_transit(p_raft: Raft, p_out_dir: int, p_seg: int, p_color: Color, p_frames: int) -> void:
	var root := _get_transit_root()
	if root == null or not is_instance_valid(p_raft):
		return
		
	var port_key := _make_port_key(p_raft, p_out_dir, p_seg)
	if int(_transit_counts.get(port_key, 0)) >= MAX_TRANSIT_PER_PORT:
		return
		
	var sprite := PoolManager.get_instance(TRANSIT_SCENE) as TransitSprite
	if sprite == null:
		return
		
	sprite.modulate = p_color
	root.add_child(sprite)
	_transit_counts[port_key] = int(_transit_counts.get(port_key, 0)) + 1
	
	# 起点是出口面段的格边中点，与子弹出生点是同一个值；
	# 终点与连接无关，只由方向和固定距离决定——起点和距离都确定，终点自然确定。
	# 不查 outputs 是因为动画是纯表现：连没连上看起来应该一模一样，
	# 让动画跟着连接图变，会出现「拆掉下游后弹的飞行轨迹突然变了」这种莫名现象
	var from := p_raft.get_segment_pos(p_out_dir, p_seg)
	var to := from + Vector2(Direction.dir_to_vec2(p_out_dir)) * TRANSIT_DISTANCE
		
	var duration := float(p_frames) / float(maxi(Engine.physics_ticks_per_second, 1))
	# 回调带上口标识，回到这里才能把这个口的名额减回去
	sprite.play(from, to, duration, _on_transit_finished.bind(port_key))
	
	
## 「哪块木筏的哪个出口面段」的键
## 用木筏实例 id 而不是节点引用：节点被释放后引用会失效，
## 而 id 只是一个整数，即使木筏已经没了，残留的键也只是占个位置
func _make_port_key(p_raft: Raft, p_out_dir: int, p_seg: int) -> String:
	return "%d:%d:%d" % [p_raft.get_instance_id(), p_out_dir, p_seg]
	
	
## 动画播完回池，并把这个口的名额减回去
func _on_transit_finished(p_sprite: TransitSprite, p_port_key: String) -> void:
	var left := int(_transit_counts.get(p_port_key, 0)) - 1
	if left > 0:
		_transit_counts[p_port_key] = left
	else:
		# 归零就删键，否则拆了又放的木筏会一直留下 0 值条目，
		# 字典只增不减，一场仗打下来能堆出上千个废键
		_transit_counts.erase(p_port_key)
		
	if not is_instance_valid(p_sprite):
		return
	p_sprite.modulate = Color.WHITE
	PoolManager.return_instance(p_sprite)
	
	
## 动画挂载点：优先用显式指定的，其次用船自身
func _get_transit_root() -> Node2D:
	if _transit_root != null and is_instance_valid(_transit_root):
		return _transit_root
		
	# 默认挂在船的父级（即 PlayerShip），与木筏同一坐标系
	_transit_root = get_parent() as Node2D
	return _transit_root
	
	
# ---- 发射 ----

func _physics_process(_delta: float) -> void:
	if _pending_launches.is_empty():
		return
		
	# 先换出来再发射，避免发射过程中新请求混进本帧
	var pending := _pending_launches
	_pending_launches = []
	
	for entry in pending:
		_launch_now(
			entry["data"] as BulletData,
			entry["angle"] as float,
			entry["position"] as Vector2,
			entry.get("damage_multiplier", 1.0) as float,
			entry.get("scatter_multiplier", 1.0) as float,
			int(entry.get("extra_projectiles", 0)),
		)
	
	
func _launch_now(
		p_data: BulletData,
		p_angle: float,
		p_position: Vector2,
		p_damage_multiplier: float = 1.0,
		p_scatter_multiplier: float = 1.0,
		p_extra_projectiles: int = 0
) -> void:
	if p_data == null:
		return
	
	var parent := world_node if world_node != null else get_tree().current_scene
	var count := maxi(p_data.pellet_count, 1)
	
	# 伤害按弹丸数等比切分：总量固定为 energy × 1.5，丢给几颗就除几
	# 这样堆「弹丸数量 +1」的模块只会让弹幕变密，不会让总伤害失控
	var total_energy := p_data.energy * SCATTER_DAMAGE_BONUS
	var total_armor := p_data.armor_break * SCATTER_DAMAGE_BONUS
	# 固定单颗能量模式（霰弹）：按输入端总能量分装，弹数向下取整，
	# 每颗能量固定为 pellet_energy，余量丢弃
	if p_data.pellet_energy > 0.0:
		count = maxi(int(floor(p_data.energy / p_data.pellet_energy)), 1)
		total_energy = p_data.pellet_energy * float(count)
	# 职业/传家宝伤害倍率在弹丸数 / 分装算完之后再乘：只改伤害，不改弹数
	total_energy *= p_damage_multiplier
	
	if count <= 1:
		_spawn_one(p_data.duplicate(true) as BulletData, p_angle, p_position, parent, total_energy, total_armor)
		# 子弹袋：额外发射的子弹按完整单发伤害结算（单发武器即再来一颗同样的子弹）
		for _i in p_extra_projectiles:
			_spawn_one(p_data.duplicate(true) as BulletData, p_angle, p_position, parent, total_energy, total_armor)
		return
		
	# 多弹丸：以原方向为中心把 SCATTER_TOTAL_DEGREE 均分开，按 count 分
	# 除数用 count 而不是 count - 1：这样最外两颗只到 ±(160 × (n-1) / n / 2)，
	# 弹数越多总张角越小（2 颗 ±40°、3 颗 ±53.3°、8 颗 ±70°），
	# 比「不管几颗都铺满 160°」更收得住，弹幕不会宽到贴船身横飞
	var step := deg_to_rad(SCATTER_TOTAL_DEGREE) * p_scatter_multiplier / float(count)
	for i in count:
		# 让扇形关于 p_angle 对称：以中心为原点均匀左右铺开
		var offset := step * (float(i) - float(count - 1) * 0.5)
		_spawn_one(p_data.duplicate(true) as BulletData, p_angle + offset, p_position, parent, total_energy / count, total_armor / count)
	# 子弹袋：多弹丸武器额外补一颗同样单发伤害的弹丸（沿中心方向）
	for _i in p_extra_projectiles:
		_spawn_one(p_data.duplicate(true) as BulletData, p_angle, p_position, parent, total_energy / count, total_armor / count)
		
		
## 造一颗真实子弹并挂到场上，伤害按传入的数值覆盖
func _spawn_one(p_data: BulletData, p_angle: float, p_position: Vector2,
		p_parent: Node, p_energy: float, p_armor_break: float) -> void:
	# 切分后仍要兜住下界：弹丸数量叠得多时单颗会被除到低于下限，
	# 这种弹打不动护盾也扣不掉血，飞出去只是白占一趟
	var energy := p_energy
	var armor_break := p_armor_break
	# 三选一增益只作用于玩家阵营的弹药：敌人的子弹不能被玩家增益
	if p_data.faction == BulletData.Factions.PLAYER:
		energy *= RunBuffs.damage_multiplier()
		armor_break *= RunBuffs.armor_multiplier()
		p_data.move_speed *= RunBuffs.speed_multiplier()
	p_data.energy = maxf(energy, BulletData.MIN_VALUE)
	p_data.armor_break = maxf(armor_break, BulletData.MIN_VALUE)
	# 数据已经在这里切分完毕，落到子弹身上不该再被切一次
	p_data.pellet_count = 1
	p_data.pellet_energy = 0.0
	
	var bullet := BULLET_SCENE.instantiate() as Bullet
	bullet.setup(p_data, p_angle, p_position)
	bullet.add_to_group(&"world_bullet")
	# 出界矩形必须在进树前给：add_child 会触发 _on_ready → behavior.on_enter，
	# 有分裂行为的类型会在那一步再生成子弹，并把 bullet.despawn_bounds 抄给下游。
	# 放到 add_child 之后设的话下游抄到的是空矩形，会永远飞不销毁
	bullet.despawn_bounds = despawn_bounds
	
	p_parent.add_child(bullet)
	# setup 里设的是局部坐标，进树之后按世界坐标校正一次
	bullet.global_position = p_position
