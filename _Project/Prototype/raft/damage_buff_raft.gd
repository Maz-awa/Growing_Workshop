class_name DamageBuffRaft
extends Raft

#const DAMAGE_ADD := 1

func _apply_bullet_config(data: BulletData, res: BulletCenterResult) -> void:
	super(data, res)
	
	var damage_buff := BulletBuff.new()
	data.buffs.append(damage_buff)
