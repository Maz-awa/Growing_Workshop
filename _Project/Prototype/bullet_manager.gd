class_name BulletManager
extends Node

const CELL_SIZE: float = 124.0
const MAX_STEPS: int = 8
const BULLET_SCENE := preload("res://_Project/Prototype/bullet_sprite.tscn")

@export var core: Core

## 子弹移动一个木筏距离需要的时间
var bullet_move_time := 1.0
var grid: Dictionary[Vector2i, Raft] = {}


func _ready() -> void:
	core.core_fired.connect(_on_core_fired)
	_init_rafts_grid.call_deferred()


func clear_all_ship_bullets() -> void:
	for sprite: BulletSprite in get_tree().get_nodes_in_group(&"ship_bullet"):
		if sprite is BulletSprite:
			sprite.die()


func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(cell) * CELL_SIZE


func _init_rafts_grid() -> void:
	grid.clear()
	for raft: Raft in get_tree().get_nodes_in_group(&"raft"):
		grid[raft.cell] = raft


func _spawn_bullet_sprite(cell: Vector2i, dir: int, data: BulletData = null) -> void:
	var sprite := BULLET_SCENE.instantiate() as BulletSprite
	if sprite == null:
		push_error("兄啊，你这 bullet_sprite.tscn 怎么没挂脚本啊")
		return
	if data == null:
		data = BulletData.new() 
	
	sprite.bullet_data = data
	sprite.position = cell_to_world(cell)
	sprite.current_raft = grid.get(cell)
	sprite.move_time = bullet_move_time * 0.5	# 移动是按每半个竹筏移动一次
	sprite.add_to_group(&"ship_bullet")
	
	add_child(sprite)
	
	_run(sprite, data, cell, dir)


## 控制 bullet_sprite 的行为
func _run(sprite: BulletSprite, data: BulletData, cell: Vector2i, dir: int) -> void:
	for _i in MAX_STEPS:
		var new_cell := cell + Vector2i(Direction.dir_to_vec2(dir))
		var offset := Direction.dir_to_vec2(dir) * CELL_SIZE
		
		# 1 离开旧木筏
		sprite.state = BulletSprite.State.LEAVING
		if not await _move_sprite_to(sprite, cell_to_world(cell) + offset * 0.5):
			return
		
		# 1.5 离开旧木筏时：
		var new_raft: Raft = grid.get(new_cell)
		if new_raft == null:
			_launch(sprite, cell, dir)
			return
		
		# 2 进入新木筏时
		sprite.state = BulletSprite.State.ENTERING
		sprite.current_raft = new_raft
		# 因为“进入右边的竹筏”等于“从竹筏的左边进入”，为了转化一下参考系对方向取了个反
		if not new_raft.can_enter(Direction.opposite(dir)):
			sprite.die()
			return
		if new_raft.is_occupied:
			sprite.die()
			return
		
		# 2.5 进入新木筏
		if not await _move_sprite_to(sprite, cell_to_world(new_cell)):
			return
		
		# 3 到达中心点时
		sprite.state = BulletSprite.State.PROCESSING
		cell = new_cell
		
		var res := new_raft.on_bullet_reached_center(data, Direction.opposite(dir))
		
		# 3.25 （可能的）在中心停留时
		if res.stay_time > 0.0:
			sprite.state = BulletSprite.State.STAYING
			new_raft.is_occupied = true
			
			await get_tree().create_timer(res.stay_time).timeout
			
			if not is_instance_valid(sprite):
				return
			
			sprite.state = BulletSprite.State.PROCESSING
			if is_instance_valid(new_raft):
				new_raft.is_occupied = false
		
		# 3.5 停留结束后
		for spawned_bullet in res.spawned_bullets:
			if new_raft.can_exit(spawned_bullet.dir):
				_spawn_bullet_sprite(cell, spawned_bullet.dir, spawned_bullet.data if spawned_bullet.data else data.duplicate())
		
		if not res.is_passable:
			sprite.die()
			return
		
		dir = res.out_dir
	
	sprite.die()


## 调用并等待指定 BulletSprite 对象的 move_to 方法
## 返回其移动结束时的生死状态
func _move_sprite_to(sprite: BulletSprite, target: Vector2) -> bool:
	sprite.move_to(target)
	await sprite.bullet_arrived
	return sprite.is_alive()


## 将真的子弹发射出去
func _launch(sprite: BulletSprite, _cell: Vector2i, _dir: int) -> void:
	# 这里之后应该有一段生成子弹的代码
	sprite.launch()


func _on_core_fired(dir: int) -> void:
	_spawn_bullet_sprite(Vector2i.ZERO, dir)
	
