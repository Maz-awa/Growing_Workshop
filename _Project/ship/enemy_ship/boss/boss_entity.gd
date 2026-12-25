extends EnemyShip
## BOSS：一个移动的灾害，会吞掉小怪
##
## 血量 / 护甲 / 被弹判定 / 进 `entity_enemy` 组全部复用 EnemyShip 那一套，
## 多出来的只有两件事：进 `entity_boss` 组（HUD 靠它找）、碰到小怪就吞；
## 不再摧毁玩家模块。

func _on_ready() -> void:
	super()
	add_to_group(&"entity_boss")
	area_entered.connect(_on_touch)


## 碰到小怪就吞；玩家模块不再受影响
func _on_touch(p_area: Area2D) -> void:
	if p_area is EnemyShip and p_area != self:
		_crush_enemy(p_area as EnemyShip)


## 吞掉一只小怪。**走 stats.die() 而不是 queue_free()**：
## 那样 EnemyManager 的存活计数才会跟着减，波次清场判定才不会卡死
func _crush_enemy(p_enemy: EnemyShip) -> void:
	if not is_instance_valid(p_enemy):
		return
	p_enemy.get_stats().die(ShipStats.DeathCause.CRUSHED)
