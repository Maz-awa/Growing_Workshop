extends Node

const CELL_SIZE := 124
const MAX_STEPS := 8
const BULLET_SCRIPT := preload("res://_Project/Prototype/bullet_sprite.gd")

@export var core: Core

var grid: Dictionary[Vector2i, Node2D] = {}


func _ready() -> void:
	core.core_fired.connect(_on_core_fired)


func _spawn_bullet(cell: Vector2i, dir: int) -> void:
	var sprite := Node2D.new()
	
	sprite.set_script(BULLET_SCRIPT)
	sprite.position = cell_to_world(cell)
	add_child(sprite)
	
	_run(sprite, cell, dir)


func _run(sprite: Node2D, cell: Vector2i, dir: int) -> void:
	for _i in MAX_STEPS:
		cell += Vector2i(Direction.to_vec2(dir))
		sprite.move_to(cell_to_world(cell))
		await sprite.bullet_arrived
	sprite.queue_free()


func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(cell) * CELL_SIZE


func _on_core_fired(dir: int) -> void:
	_spawn_bullet(Vector2i.ZERO, dir)
	
