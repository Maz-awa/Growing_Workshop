class_name Ship
extends Entity
## 所有船的基类

@export var faction: BulletData.Factions = BulletData.Factions.NO_FACTION

var stats: ShipStats
var status: ShipStatus


func _ready() -> void:
	stats = _create_stats()
	stats.died.connect(_on_death)
	status = ShipStatus.new()
	status.name = "Status"
	status.ship = self
	add_child(status)
	stats.died.connect(status.on_ship_died)
	super()   
	
	
## 转发给 stats，返回实际造成的伤害总量
## 覆写 Entity.take_damage()
## 凋亡/脆弱在这里统一提高目标受到的伤害；破甲现在也是伤害的一部分，所以一并放大
func take_damage(damage: Damage) -> float:
	if damage == null:
		return 0.0
	if status != null:
		var multiplier := status.get_damage_taken_multiplier()
		if not is_equal_approx(multiplier, 1.0):
			var boosted := Damage.new()
			boosted.energy = damage.energy * multiplier
			boosted.armor_break = damage.armor_break * multiplier
			return stats.take_damage(boosted)
	return stats.take_damage(damage)


## 真实伤害：无视护盾直接扣本体
func take_true_damage(p_energy: float) -> float:
	if status != null:
		p_energy *= status.get_damage_taken_multiplier()
	return stats.take_true_damage(p_energy)
	
	
func _on_death(_death_cause) -> void:
	queue_free()
	
	
## 船被创建后调用，子类应当在此配置 stats 并返回
func _create_stats() -> ShipStats:
	return ShipStats.new()
