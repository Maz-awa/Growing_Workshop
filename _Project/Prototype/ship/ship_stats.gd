class_name ShipStats
extends RefCounted
## 挂载在 ship 上，用于整合与船体相关的属性数值


signal hp_changed(current: float, maximum: float)
signal died(death_cause: DeathCause)

## 船的死亡方式
# 占位，后面再写具体的
enum DeathCause {
	UNKNOWN = -1,
}

var max_hp: float:
	set(v):
		if is_equal_approx(max_hp, v):
			return
		
		max_hp = maxf(0.0, v)
		
		if max_hp < hp:
			hp = max_hp

var hp: float:
	set(v):
		if is_equal_approx(hp, v):
			return
		
		hp = clampf(v, 0.0, max_hp)
		hp_changed.emit(hp, max_hp)

var _is_dead := false


func _init(p_max_hp: float) -> void:
	max_hp = p_max_hp
	hp = max_hp


func take_damage(amount: float) -> void:
	if not is_alive():
		return

	hp -= amount

	if is_zero_approx(hp):
		die()


# 可能会有外部强制清除的情况出现
# 因为我希望“清除”也走特殊攻击的路子传给stats，就把die提出来写成公共函数了
func die(death_cause: DeathCause = DeathCause.UNKNOWN) -> void:
	if death_cause == DeathCause.UNKNOWN:
		push_warning("喂喂喂，为什么这里会有一个不知道自己 DeathCause 的 ShipStats 啊")
	if not is_alive():
		return
	
	_is_dead = true
	died.emit(death_cause)



func is_alive() -> bool:
	return not _is_dead
