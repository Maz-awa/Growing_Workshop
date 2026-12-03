class_name BulletData
extends Resource

signal data_changed

const DEFAULT_DAMAGE: int = 1

enum Factions {
	PLAYER,
	ENEMY,
}

@export var damage: int = DEFAULT_DAMAGE:
	set(v):
		damage = v
		data_changed.emit()
		
@export var faction: Factions = Factions.PLAYER
