class_name DamageBuffRaft
extends Raft

const DAMAGE_ADD := 1

func _handle_bullet(data: BulletData, in_dir: int) -> BulletCenterResult:
	data.damage += DAMAGE_ADD
	return super(data, in_dir)
