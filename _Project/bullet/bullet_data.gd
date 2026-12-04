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

## 基础护盾伤害，创建时定死，之后只读
@export var base_shield: float = 0.0
## 基础本体伤害，创建时定死，之后只读
@export var base_body: float = 1.0
## 基础能量伤害，创建时定死，之后只读
@export var base_energy: float = 0.0

## 子弹类型，决定行为；为为空时子弹走内置直线移动
@export var bullet_type: BulletType
## 只影响伤害、不影响行为的 buff 列表
@export var damage_buffs: Array[BulletBuff] = []


## 计算最终伤害
## 顺序：基础值 → 全部加算 → 全部乘算
## 每个 buff 对每种伤害类型都是一个独立乘区，不做分组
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
		result.shield *= 1.0 + buff.shield_mult
		result.body *= 1.0 + buff.body_mult
		result.energy *= 1.0 + buff.energy_mult

	if bullet_type != null:
		result.shield *= 1.0 + bullet_type.shield_mult
		result.body *= 1.0 + bullet_type.body_mult
		result.energy *= 1.0 + bullet_type.energy_mult

	return result
