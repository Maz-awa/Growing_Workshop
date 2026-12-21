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
	## 被 BOSS 碾碎（碰到即毁）
	CRUSHED = 1,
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
	
	
## 承受一次伤害，顺序写死不可换序
## 第一步：破甲削护盾（破甲只削盾，不穿透本体）
## 第二步：按剩余护盾折算减伤，伤害 ×（1 - 护盾/护盾上限）
## 第三步：折算后的伤害扣本体
## 返回实际造成的伤害总量（护盾削减 + 本体扣血），用于显示飘字
func take_damage(damage: Damage) -> float:
	if not is_alive():
		return 0.0
		
	var applied := 0.0
	
	# 第一步：破甲只削护盾，不穿透本体
	# 护盾在这里是「减伤率池」，被破甲削低就等于减伤变弱，下一击更痛
	var break_used := minf(shield, damage.armor_break)
	shield -= break_used
	applied += break_used
	
	# 第二步：护盾占上限的比例就是减伤率，满盾即完全免伤
	# 没有护盾（上限为 0）时不减伤，避免除零
	var reduction := 0.0
	if max_shield > 0.0:
		reduction = clampf(shield / max_shield, 0.0, 1.0)
		
	var dealt := damage.energy * (1.0 - reduction)
	
	# 第三步：折算后的伤害全部扣本体
	hp -= dealt
	applied += dealt
	
	if is_zero_approx(hp):
		die()
		
	return applied
	
	
## 真实伤害：无视护盾（既不削盾也不按护盾减伤），直接扣本体
## 返回实际扣掉的本体血量
func take_true_damage(p_energy: float) -> float:
	if not is_alive():
		return 0.0
	var dealt := maxf(p_energy, 0.0)
	if dealt <= 0.0:
		return 0.0
	hp -= dealt
	if is_zero_approx(hp):
		die()
	return dealt


## 按最大生命比例治疗（采血包/石板等传家宝用）。返回实际恢复量
func heal_fraction(p_fraction: float) -> float:
	if not is_alive() or p_fraction <= 0.0:
		return 0.0
	var before := hp
	hp = minf(max_hp, hp + max_hp * p_fraction)
	return hp - before


## 按最大护盾比例恢复护盾（充能力场用）。返回实际恢复量
func restore_shield_fraction(p_fraction: float) -> float:
	if not is_alive() or p_fraction <= 0.0 or max_shield <= 0.0:
		return 0.0
	var before := shield
	shield = minf(max_shield, shield + max_shield * p_fraction)
	return shield - before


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
