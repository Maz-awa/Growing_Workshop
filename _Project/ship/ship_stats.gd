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
	## 被 BOSS 吞掉（仅小怪）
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
	
	
## 承受一次普通伤害：
## - 目标当前有护盾时，本次伤害 = 能量 + 破甲；先扣护盾，护盾不足的部分再溢出扣本体。
## - 目标当前没有护盾时，本次伤害 = 能量；破甲不参与结算。
## 返回本次实际造成的伤害总量（护盾消耗 + 本体扣血），用于显示飘字。
func take_damage(damage: Damage) -> float:
	if not is_alive() or damage == null:
		return 0.0
		
	var incoming := maxf(damage.energy, 0.0)
	
	# 有护盾：破甲也计入本次伤害；护盾是第一层，生命是第二层
	if shield > 0.0:
		incoming += maxf(damage.armor_break, 0.0)
		var absorbed := minf(shield, incoming)
		shield -= absorbed
		
		var hp_loss := incoming - absorbed
		var applied := absorbed
		if hp_loss > 0.0:
			hp -= hp_loss
			applied += hp_loss
		if is_zero_approx(hp):
			die()
		return applied
		
	# 没有护盾：只按能量伤害，破甲不产生效果
	if incoming > 0.0:
		hp -= incoming
		if is_zero_approx(hp):
			die()
	return incoming
	
	
## 真实伤害：仍无视护盾，直接扣本体（灼燃、激光、扎根领域等）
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
