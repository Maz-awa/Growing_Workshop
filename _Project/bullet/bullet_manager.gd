class_name BulletManager
extends Node2D
## 舱内子弹的帧驱动调度器
## 每物理帧按「停留 → 运动 → 死亡表现 → 待生成舱内子弹 → 待发射真实子弹」五段处理
## 子弹节点本身不参与计算，所有判断都在这里

## 船内子弹的场景文件
const BULLET_SPRITE_SCENE := preload("res://_Project/bullet/sprite/bullet_sprite.tscn")
## 真实子弹的场景文件
const BULLET_SCENE = preload("res://_Project/bullet/actual/bullet.tscn")

## 世界层节点，用于挂载真实子弹或者别的船外的东西
@export var world_node: Node2D

## 核心生成子弹时的初始寿命（格），分裂出来的子子弹继承父子弹的剩余寿命
@export var initial_life: int = BulletSprite.DEFAULT_LIFE

## 子弹移动一个木筏距离需要的时间
var bullet_move_time := 0.5
## 木筏查询入口，由宿主船在初始化时注入
var raft_manager: RaftManager
## 真实子弹飞出这个矩形就销毁，由 Sandbox 注入
var despawn_bounds: Rect2 = Rect2()

## 停留中的子弹，每帧最先处理
var _staying: Array[BulletSprite] = []
## 运动中的子弹
var _moving: Array[BulletSprite] = []
## 正在播放死亡表现、等待回池的子弹
var _dying: Array[BulletSprite] = []
## 本帧待生成的舱内子弹
var _pending_sprites: Array[Dictionary] = []
## 本帧待发射的真实子弹
var _pending_launches: Array[Dictionary] = []


func _physics_process(_delta: float) -> void:
	for sprite in _staying.duplicate():
		_tick_staying(sprite)
	for sprite in _moving.duplicate():
		_tick_moving(sprite)
	for sprite in _dying.duplicate():
		_tick_dying(sprite)
		
	_flush_pending_sprites()
	_flush_pending_launches()
	
	
# ---- 对外接口 ----

## 请求生成一颗舱内子弹
## 木筏在特殊规则里调它。请求先挂在来源 sprite 上，交接时才进入本帧队列
## p_life_left 传负数表示用 initial_life；分裂时传父子弹的剩余寿命
func spawn_bullet(
	p_cell: Vector2i,
	p_dir: int,
	p_data: BulletData,
	p_step: int,
	p_source: BulletSprite = null,
	p_life_left: int = -1
) -> void:
	var entry := {
		"cell": p_cell,
		"dir": p_dir,
		"data": p_data,
		"step": p_step,
		"life": initial_life if p_life_left < 0 else p_life_left,
	}
	
	if p_source != null:
		p_source.pending_spawns.append(entry)
	else:
		_pending_sprites.append(entry)
		
		
## 请求发射一颗真实子弹，本帧末尾统一发射
func request_launch(p_data: BulletData, p_angle: float, p_position: Vector2) -> void:
	_pending_launches.append({"data": p_data, "angle": p_angle, "position": p_position})
	
	
func clear_all_ship_bullets() -> void:
	for sprite in _staying + _moving + _dying:
		if is_instance_valid(sprite):
			_recycle(sprite)
			
	_staying.clear()
	_moving.clear()
	_dying.clear()
	_pending_sprites.clear()
	
	
func clear_all_world_bullets() -> void:
	for bullet: Bullet in get_tree().get_nodes_in_group(&"world_bullet"):
		if bullet is not Bullet:
			continue
			
		bullet.die()
		
		
func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(cell) * Raft.CELL_SIZE
	
	
## 查询某个格子上的木筏
func _get_raft_at(cell: Vector2i) -> Raft:
	if raft_manager == null:
		return null
	return raft_manager.get_raft(cell)
	
	
# ---- 每帧处理 ----

func _tick_staying(sprite: BulletSprite) -> void:
	if not is_instance_valid(sprite) or not sprite.is_alive():
		_staying.erase(sprite)
		_recycle(sprite)
		return
		
	sprite.stay_frames_left -= 1
	if sprite.stay_frames_left > 0:
		return
		
	_handover(sprite, sprite.is_passable)
	
	
func _tick_moving(sprite: BulletSprite) -> void:
	if not is_instance_valid(sprite):
		_moving.erase(sprite)
		return
		
	if not sprite.is_alive():
		_moving.erase(sprite)
		_recycle(sprite)
		return
		
	var event := sprite.tick()
	if event != BulletSprite.Event.ARRIVED:
		return
		
	match sprite.state:
		BulletSprite.Phase.LEAVING:
			_on_left_old_cell(sprite)
		BulletSprite.Phase.ENTERING:
			_on_reached_center(sprite)
			
			
func _tick_dying(sprite: BulletSprite) -> void:
	if not is_instance_valid(sprite):
		_dying.erase(sprite)
		return
		
	if sprite.tick() != BulletSprite.Event.DEATH_FINISHED:
		return
		
	_dying.erase(sprite)
	_recycle(sprite)
	
	
## 走完半个格子，到达旧格与新格的交界处
func _on_left_old_cell(sprite: BulletSprite) -> void:
	# 离开当前格就消耗一格寿命，此时还没进下一个木筏
	sprite.life_left -= 1
	
	var new_cell := sprite.cell + Vector2i(Direction.dir_to_vec2(sprite.dir))
	var new_raft := _get_raft_at(new_cell)
	
	if new_raft == null:
		_launch_from_sprite(sprite)
		return
		
	if not new_raft.can_enter(Direction.opposite(sprite.dir)):
		_kill(sprite, BulletSprite.DeathCause.BLOCKED)
		return
		
	if new_raft.is_occupied:
		_kill(sprite, BulletSprite.DeathCause.OCCUPIED)
		return
		
	sprite.state = BulletSprite.Phase.ENTERING
	sprite.target_cell = new_cell
	sprite.current_raft = new_raft
	sprite.start_move(cell_to_world(new_cell), sprite.move_time)
	
	
## 走完另外半个格子，到达木筏中心
func _on_reached_center(sprite: BulletSprite) -> void:
	_moving.erase(sprite)
	
	sprite.cell = sprite.target_cell
	sprite.state = BulletSprite.Phase.PROCESSING
	
	var raft := sprite.current_raft
	if not is_instance_valid(raft):
		_kill(sprite, BulletSprite.DeathCause.BLOCKED)
		return
		
	var res := raft.on_bullet_reached_center(sprite.bullet_data, Direction.opposite(sprite.dir), sprite)
	sprite.is_passable = res.is_passable
	
	# 寿命在「离开上一格」时已经扣过，这里只判生死
	# 所以最后一格是带着 0 寿命走完、还经历了木筏计算才死
	if sprite.life_left <= 0:
		sprite.pending_spawns.clear()
		_kill(sprite, BulletSprite.DeathCause.EXHAUSTED)
		return
		
	if res.stay_time > 0.0:
		sprite.state = BulletSprite.Phase.STAYING
		sprite.stay_frames_left = maxi(int(round(res.stay_time * Engine.physics_ticks_per_second)), 1)
		sprite.current_raft.is_occupied = true
		_staying.append(sprite)
		return
		
	_handover(sprite, res.is_passable)
	
	
## 把来源 sprite 攒下的生成请求交给本帧队列，然后让它进入死亡表现
func _handover(sprite: BulletSprite, p_is_passable: bool) -> void:
	for entry in sprite.pending_spawns:
		_pending_sprites.append(entry)
	sprite.pending_spawns.clear()
	
	if p_is_passable:
		_kill(sprite, BulletSprite.DeathCause.HANDOVER)
	else:
		_kill(sprite, BulletSprite.DeathCause.ABSORBED)
		
		
## 标记死亡并把节点转入死亡表现表，等播完再回池
func _kill(sprite: BulletSprite, p_cause: int) -> void:
	if not is_instance_valid(sprite):
		return
		
	_staying.erase(sprite)
	_moving.erase(sprite)
	
	# 必须在 die 置空 current_raft 之前释放占用
	if is_instance_valid(sprite.current_raft):
		sprite.current_raft.is_occupied = false
		
	sprite.die(p_cause)
	
	if not _dying.has(sprite):
		_dying.append(sprite)
		
		
## 无条件回收：释放占用、重置字段并归还对象池
func _recycle(sprite: BulletSprite) -> void:
	_staying.erase(sprite)
	_moving.erase(sprite)
	_dying.erase(sprite)
	
	# 清场路径不经过 _kill，这里也要放一次占用
	if is_instance_valid(sprite.current_raft):
		sprite.current_raft.is_occupied = false
		
	sprite.reset_for_reuse()
	PoolManager.return_instance(sprite)
	
	
# ---- 队列消费 ----

func _flush_pending_sprites() -> void:
	for entry in _pending_sprites:
		_create_sprite(entry["cell"], entry["dir"], entry["data"], entry["step"], entry["life"])
		
	_pending_sprites.clear()
	
	
func _flush_pending_launches() -> void:
	for entry in _pending_launches:
		_launch_now(entry["data"], entry["angle"], entry["position"])
		
	_pending_launches.clear()
	
	
# ---- 生成 ----

func _create_sprite(p_cell: Vector2i, p_dir: int, p_data: BulletData, p_step: int, p_life: int) -> void:
	var sprite := PoolManager.get_instance(BULLET_SPRITE_SCENE) as BulletSprite
	if sprite == null:
		push_error("兄啊，你这 bullet_sprite.tscn 怎么没挂脚本啊")
		return
		
	sprite.bind_data(p_data)
	sprite.cell = p_cell
	sprite.target_cell = p_cell
	sprite.dir = p_dir
	sprite.step_count = p_step
	sprite.life_left = p_life
	sprite.state = BulletSprite.Phase.LEAVING
	sprite.position = cell_to_world(p_cell)
	sprite.current_raft = _get_raft_at(p_cell)
	sprite.move_time = bullet_move_time * 0.5
	sprite.add_to_group(&"ship_bullet")
	
	add_child(sprite)
	
	var offset := Direction.dir_to_vec2(p_dir) * Raft.CELL_SIZE * 0.5
	sprite.start_move(cell_to_world(p_cell) + offset, sprite.move_time)
	
	_moving.append(sprite)
	
	
## 舱内子弹飞出船体，交给真实子弹
## 用 global_position 而不是局部 position：船会移动，而真实子弹挂在世界层
func _launch_from_sprite(sprite: BulletSprite) -> void:
	request_launch(sprite.bullet_data, Direction.dir_to_angle(sprite.dir), sprite.global_position)
	_kill(sprite, BulletSprite.DeathCause.LAUNCHED)
	
	
func _launch_now(p_data: BulletData, p_angle: float, p_position: Vector2) -> void:
	var bullet := BULLET_SCENE.instantiate() as Bullet
	bullet.setup(p_data, p_angle, p_position)
	bullet.add_to_group(&"world_bullet")
	
	var parent := world_node if world_node != null else get_tree().current_scene
	parent.add_child(bullet)
	# setup 里设的是局部坐标，进树之后按世界坐标校正一次
	bullet.global_position = p_position
	bullet.despawn_bounds = despawn_bounds
