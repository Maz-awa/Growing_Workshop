class_name Raft
extends Node2D

const CELL_SIZE := 124

@export var cell: Vector2i = Vector2i.ZERO
@export_enum("UP:1", "LEFT:2", "DOWN:4", "RIGHT:8") var out_dir: int = Direction.UP


func _ready() -> void:
	position = Vector2(cell) * CELL_SIZE
	add_to_group(&"raft")


func on_bullet_enter(_in_dir: int) -> int:
	return out_dir
