class_name Ship
extends Area2D
## 船


const DEFAULT_MAX_HP: float = 10.0

var stats: ShipStats

func _ready() -> void:
	if stats == null:
		stats = ShipStats.new(DEFAULT_MAX_HP)
	
	stats.died.connect(_on_death)


func take_damage(amount: float) -> void:
	stats.take_damage(amount)


func _on_death(_death_cause) -> void:
	queue_free()
