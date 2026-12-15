class_name Ship
extends Entity
## 所有船的基类

@export var faction: BulletData.Factions = BulletData.Factions.NO_FACTION

var stats: ShipStats


func _ready() -> void:
	stats = _create_stats()
	stats.died.connect(_on_death)
	super()   
	
	
## 转发给 stats，返回实际造成的伤害总量
## 覆写 Entity.take_damage()
func take_damage(damage: Damage) -> float:
	return stats.take_damage(damage)


## 真实伤害：无视护盾直接扣本体
func take_true_damage(p_energy: float) -> float:
	return stats.take_true_damage(p_energy)
	
	
func _on_death(_death_cause) -> void:
	queue_free()
	
	
## 船被创建后调用，子类应当在此配置 stats 并返回
func _create_stats() -> ShipStats:
	return ShipStats.new()
