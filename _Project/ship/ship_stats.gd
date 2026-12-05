class_name ShipStats
extends RefCounted
## 挂载在 ship 上，用于整合与船体相关的属性数值


signal hp_changed(current: float, maximum: float)
signal shield_changed(current: float, maximum: float)
signal died(death_cause: DeathCause)

## 船的死亡方式
# 占位，后面再写具体的
enum DeathCause {
	UNKNOWN = -1,
	## 飞出战斗区域后自行消失
	LEFT_SCREEN = 0,
}

var max_hp: float = 10.0:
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
		
## 护盾上限，护盾在本体血量之前消耗
var max_shield: float = 0.0:
	set(v):
		if is_equal_approx(max_shield, v):
			return
			
		max_shield = maxf(0.0, v)
		
		if max_shield < shield:
			shield = max_shield
			
var shield: float = 0.0:
	set(v):
		if is_equal_approx(shield, v):
			return
			
		shield = clampf(v, 0.0, max_shield)
		shield_changed.emit(shield, max_shield)
		
var _is_dead := false


func _init() -> void:
	hp = max_hp
	shield = max_shield
	
	
## 承受一次伤害
## 先扣护盾，护盾没吸收完的部分按比例穿透到本体
## 返回实际造成的伤害总量（护盾吸收 + 本体扣血），用于显示飘字
func take_damage(damage: Damage) -> float:
	if not is_alive():
		return 0.0
		
	var applied := 0.0
	var body_ratio := 1.0
	
	if damage.shield > 0.0 and shield > 0.0:
		var absorbed := minf(damage.shield, shield)
		shield -= absorbed
		applied += absorbed
		body_ratio = (damage.shield - absorbed) / damage.shield
		
	var body_damage := damage.body * body_ratio
	hp -= body_damage
	applied += body_damage
	
	if is_zero_approx(hp):
		die()
		
	return applied
	
	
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
