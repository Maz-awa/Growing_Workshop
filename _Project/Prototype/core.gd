class_name Core
extends Node2D

signal core_fired(dir: int)

const FIRE_INTERVAL := 1.0

var _cooldown := 1.0


func _physics_process(delta: float) -> void:
	_cooldown -= delta
	if _cooldown > 0.0:
		return
	_cooldown = FIRE_INTERVAL
	
	for dir: int in Direction.DIRECTIONS:
		core_fired.emit(dir)
