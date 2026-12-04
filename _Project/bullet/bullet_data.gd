class_name BulletData
extends Resource

signal data_changed

const DEFAULT_DAMAGE: int = 1

enum Factions {
	NO_FACTION,
	PLAYER,
	ENEMY,
}

#@export var damage: int = DEFAULT_DAMAGE:
	#set(v):
		#damage = v
		#data_changed.emit()
## 子弹速度，单位为 像素/秒
@export var move_speed: float = 900.0
## 子弹阵营
@export var faction: Factions = Factions.PLAYER
## 子弹的基础攻击力，仅在子弹创建时更改，后续只读
@export var base_damage: float = 1.0
## 子弹所挂载的 buff 列表
@export var buffs: Array[BulletBuff] = []


## 获得考虑了 buff 影响的最终伤害
func get_damage() -> float:
	# 占个位先，后面再写
	return base_damage
