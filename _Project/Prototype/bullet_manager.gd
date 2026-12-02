extends Node

const CELL_SIZE := 124
const MAX_STEPS := 8
const BULLET_SCRIPT := preload("res://_Project/Prototype/bullet_sprite.gd")

@export var core: Core

## 子弹移动一个木筏距离需要的时间
var bullet_move_time: int = 1
var grid: Dictionary[Vector2i, Raft] = {}


func _ready() -> void:
	core.core_fired.connect(_on_core_fired)
	_init_rafts_gird.call_deferred()


func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(cell) * CELL_SIZE


func _init_rafts_gird() -> void:
	grid.clear()
	for raft: Raft in get_tree().get_nodes_in_group(&"raft"):
		grid[raft.cell] = raft


func _spawn_bullet_sprite(cell: Vector2i, dir: int) -> void:
	var sprite := BulletSprite.new()
	
	sprite.set_script(BULLET_SCRIPT)
	sprite.position = cell_to_world(cell)
	sprite.move_time = bullet_move_time * 0.5	# 移动是按每半个竹筏移动一次
	add_child(sprite)
	
	_run(sprite, cell, dir)


## 控制 bullet_sprite 的行为
func _run(sprite: BulletSprite, cell: Vector2i, dir: int) -> void:
	for _i in MAX_STEPS:
		var next_cell := cell + Vector2i(Direction.dir_to_vec2(dir))
		var offset := Direction.dir_to_vec2(dir) * CELL_SIZE
		
		# 1 离开旧木筏
		sprite.move_to(cell_to_world(cell) + offset * 0.5)
		await sprite.bullet_arrived
		
		# 1.5 离开旧木筏时：
		var next_raft: Raft = grid.get(next_cell)
		if next_raft == null:
			_launch(sprite, cell, dir)
		
		# 2 进入新木筏时
		# 因为“进入右边的竹筏”等于“从竹筏的左边进入”，为了转化一下参考系对方向取了个反
		if next_raft != null and not next_raft.has_port(Direction.opposite(dir)):
			sprite.die()
		
		# 2.5 进入新木筏
		sprite.move_to(cell_to_world(next_cell))
		await sprite.bullet_arrived
		
		# 3 到达中心点时
		cell = next_cell
		
		var res := next_raft.on_bullet_reached_center(Direction.opposite(dir))
		if not res.get(&"is_passable", true):
			sprite.die()
		
		dir = res.get(&"out_dir", dir)
	
	sprite.die()


## 将真的子弹发射出去
func _launch(sprite: BulletSprite, _cell: Vector2i, _dir: int) -> void:
	# 这里之后应该有一段生成子弹的代码
	sprite.launch()


func _on_core_fired(dir: int) -> void:
	_spawn_bullet_sprite(Vector2i.ZERO, dir)
	
