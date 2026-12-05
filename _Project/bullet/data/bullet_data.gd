class_name BulletData
extends Resource

signal data_changed

enum Factions {
	NO_FACTION,
	PLAYER,
	ENEMY,
}

## 子弹速度，单位为 像素/秒
@export var move_speed: float = 900.0
## 子弹阵营
@export var faction: Factions = Factions.PLAYER
## 舱内子弹允许走过的格数上限，state 可以改写这个值
@export var max_steps: int = 16

## 基础护盾伤害，创建时定死，之后只读
@export var base_shield: float = 1.0
## 基础本体伤害，创建时定死，之后只读
@export var base_body: float = 1.0
## 基础能量伤害，创建时定死，之后只读
@export var base_energy: float = 1.0

## 子弹类型，决定行为；为为空时子弹走内置直线移动
@export var bullet_type: BulletType
## 只影响伤害、不影响行为的 buff 列表
@export var damage_buffs: Array[BulletBuff] = []


## 计算最终伤害
## 顺序：基础值 → 全部加算 → 全部乘算
## 乘算值是直接相乘的系数（1.0 不变、1.2 +20%、0.5 减半），每个 buff 都是独立乘区
func get_damage() -> Damage:
	var result := Damage.new()
	result.shield = base_shield
	result.body = base_body
	result.energy = base_energy

	for buff in damage_buffs:
		result.shield += buff.shield_flat
		result.body += buff.body_flat
		result.energy += buff.energy_flat

	if bullet_type != null:
		result.shield += bullet_type.shield_flat
		result.body += bullet_type.body_flat
		result.energy += bullet_type.energy_flat

	for buff in damage_buffs:
		result.shield *= buff.shield_mult
		result.body *= buff.body_mult
		result.energy *= buff.energy_mult

	if bullet_type != null:
		result.shield *= bullet_type.shield_mult
		result.body *= bullet_type.body_mult
		result.energy *= bullet_type.energy_mult

	return result
