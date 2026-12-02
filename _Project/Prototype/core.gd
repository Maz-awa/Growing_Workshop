class_name Core
extends Node2D

signal core_fired(dir: int)

const FIRE_INTERVAL := 1.0

var _cooldown := 0.0


#func _ready() -> void:
	#core_fired.connect(func(d): print("fire ", Direction.to_str(d)))

func _physics_process(delta: float) -> void:
	_cooldown -= delta
	if _cooldown > 0.0:
		return
	_cooldown = FIRE_INTERVAL
	
	for dir: int in [Direction.UP, Direction.LEFT, Direction.DOWN, Direction.RIGHT]:
		core_fired.emit(dir)
