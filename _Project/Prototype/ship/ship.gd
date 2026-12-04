class_name Ship
extends Entity
## 所有船的基类


const DEFAULT_MAX_HP: float = 10.0

var stats: ShipStats

func _on_ready() -> void:
	if stats == null:
		stats = ShipStats.new(DEFAULT_MAX_HP)
	
	stats.died.connect(_on_death)


func take_damage(amount: float) -> void:
	stats.take_damage(amount)


func _on_death(_death_cause) -> void:
	queue_free()
