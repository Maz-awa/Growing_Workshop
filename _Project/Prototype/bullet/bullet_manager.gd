class_name BulletManager
extends Node2D

## 单个木筏节点的边长，统一由 Raft 定义
## 前方木筏被占用时子弹的最长等待帧数（注意单位是物理帧数不是秒）
## 不要问我为什么名字用的是土狼时间，问就是之前跟着平台跳跃教程搞得我路径依赖了
const COYOTE_FRAMES: int = 5
## 子弹最多允许经过的木筏数
const MAX_STEPS: int = 8
## 船内子弹的场景文件
const BULLET_SPRITE_SCENE := preload("res://_Project/Prototype/bullet/bullet_sprite.tscn")
## 真实子弹的场景文件
const BULLET_SCENE = preload("res://_Project/Prototype/bullet/bullet.tscn")

## 核心木筏节点
@export var core: CoreRaft
## 世界层节点，用于挂载真实子弹或者别的船外的东西
@export var world_node: Node2D

## 子弹移动一个木筏距离需要的时间
var bullet_move_time := 1.0
## 木筏查询入口，由宿主船在初始化时注入
var raft_manager: RaftManager


func _ready() -> void:
	core.core_fired.connect(_on_core_fired)


## 查询某个格子上的木筏；没注入 RaftManager 时返回空，子弹会直接飞出船体
func _get_raft_at(cell: Vector2i) -> Raft:
	if raft_manager == null:
		return null
	return raft_manager.get_raft(cell)


func clear_all_ship_bullets() -> void:
	for sprite: BulletSprite in get_tree().get_nodes_in_group(&"ship_bullet"):
		if sprite is not BulletSprite:
			continue
		
		sprite.die(BulletSprite.DeathCause.CLEARED)


func clear_all_world_bullets() -> void:
	for bullet: Bullet in get_tree().get_nodes_in_group(&"world_bullet"):
		if bullet is not Bullet:
			continue
		
		bullet.die()


func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(cell) * Raft.CELL_SIZE


func _spawn_bullet_sprite(cell: Vector2i, dir: int, data: BulletData = null) -> void:
	var sprite := BULLET_SPRITE_SCENE.instantiate() as BulletSprite
	if sprite == null:
		push_error("兄啊，你这 bullet_sprite.tscn 怎么没挂脚本啊")
		return
	if data == null:
		data = BulletData.new() 
	
	sprite.bullet_data = data
	sprite.position = cell_to_world(cell)
	sprite.current_raft = _get_raft_at(cell)
	sprite.move_time = bullet_move_time * 0.5	# 移动是按每半个竹筏移动一次
	sprite.add_to_group(&"ship_bullet")
	
	add_child(sprite)
	
	_run(sprite, data, cell, dir)


## 控制 bullet_sprite 的行为
func _run(sprite: BulletSprite, data: BulletData, cell: Vector2i, dir: int) -> void:
	for _step in MAX_STEPS:
		var new_cell := cell + Vector2i(Direction.dir_to_vec2(dir))
		var offset := Direction.dir_to_vec2(dir) * Raft.CELL_SIZE
		
		# 1 离开旧木筏
		sprite.state = BulletSprite.BulletState.LEAVING
		if not await _move_sprite_to(sprite, cell_to_world(cell) + offset * 0.5):
			return
		
		# 1.5 离开旧木筏时：
		var new_raft: Raft = _get_raft_at(new_cell)
		if new_raft == null:
			_launch(sprite, cell, dir)
			return
		
		# 2 进入新木筏时
		sprite.state = BulletSprite.BulletState.ENTERING
		sprite.current_raft = new_raft
		# 因为“进入右边的竹筏”等于“从竹筏的左边进入”，为了转化一下参考系对方向取了个反
		if not new_raft.can_enter(Direction.opposite(dir)):
			sprite.die(BulletSprite.DeathCause.BLOCKED)
			return
		if new_raft.is_occupied:
			# 2.25 等待木筏释放
			sprite.state = BulletSprite.BulletState.WAITING

			if not await _wait_for_center_free(sprite, new_raft):
				if is_instance_valid(sprite):
					sprite.die(BulletSprite.DeathCause.OCCUPIED)
				return

			sprite.state = BulletSprite.BulletState.ENTERING
		
		# 2.5 进入新木筏
		if not await _move_sprite_to(sprite, cell_to_world(new_cell)):
			return
		
		# 3 到达中心点时
		sprite.state = BulletSprite.BulletState.PROCESSING
		cell = new_cell
		
		var res := new_raft.on_bullet_reached_center(data, Direction.opposite(dir))
		
		if res.stay_time > 0.0:
			# 3.25 在中心停留时
			sprite.state = BulletSprite.BulletState.STAYING
			new_raft.is_occupied = true

			await _wait_physics(res.stay_time)
			
			if not is_instance_valid(sprite):
				return
			
			sprite.state = BulletSprite.BulletState.PROCESSING
			if is_instance_valid(new_raft):
				new_raft.is_occupied = false
		
		# 3.5 停留结束后
		for spawned_bullet in res.spawned_bullets:
			if new_raft.can_exit(spawned_bullet.dir):
				_spawn_bullet_sprite(cell, spawned_bullet.dir, spawned_bullet.data if spawned_bullet.data else data.duplicate(true))
		
		if not res.is_passable:
			sprite.die(BulletSprite.DeathCause.ABSORBED)
			return
		
		dir = res.out_dir
	
	sprite.die(BulletSprite.DeathCause.EXHAUSTED)


## 协程函数
## 按物理帧等待指定时长
## duration 单位为秒，内部会四舍五入成物理帧数
func _wait_physics(duration: float) -> void:
	var frames := maxi(int(round(duration * Engine.physics_ticks_per_second)), 1)
	for _frame in frames:
		await get_tree().physics_frame
		if not is_instance_valid(self):
			return


## 协程函数
## 调用并等待指定 BulletSprite 对象的 move_to 方法
## 返回其移动结束时的生死状态
func _move_sprite_to(sprite: BulletSprite, target: Vector2) -> bool:
	sprite.move_to(target, sprite.move_time)
	await sprite.bullet_arrived
	return sprite.is_alive()


## 协程函数
## 在木筏进入处等待木筏释放
## 返回狼跳时间结束前是否被放入
func _wait_for_center_free(sprite: BulletSprite, raft: Raft) -> bool:
	var elapsed_frames := 0
	
	while elapsed_frames < COYOTE_FRAMES and raft.is_occupied:
		await get_tree().physics_frame
		
		# 如果 sprite 似了
		if not is_instance_valid(sprite) or not sprite.is_alive():
			return false
		# 如果 raft 似了
		if not is_instance_valid(raft):
			return false
		
		elapsed_frames += 1
	
	# 如果 sprite 似了
	if not is_instance_valid(sprite) or not sprite.is_alive():
		return false
	# 如果 raft 似了
	if not is_instance_valid(raft):
		return false
	
	# 如果燃尽了都没等到 bro 释放
	if raft.is_occupied:
		return false
	
	return true


## 将真的子弹发射出去
func _launch(sprite: BulletSprite, _cell: Vector2i, dir: int) -> void:
	var bullet := BULLET_SCENE.instantiate() as Bullet
	bullet.setup(sprite.bullet_data, Direction.dir_to_angle(dir), sprite.position)
	
	bullet.add_to_group(&"world_bullet")
	
	var parent := world_node if world_node != null else get_tree().current_scene
	parent.add_child(bullet)
	
	sprite.die(BulletSprite.DeathCause.LAUNCHED)


func _on_core_fired(dir: int) -> void:
	_spawn_bullet_sprite(core.cell, dir)
	
