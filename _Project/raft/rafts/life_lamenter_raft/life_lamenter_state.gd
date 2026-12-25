extends RaftState
## 生命哀叹者：
## - 凋亡弹进入时能量 +3
## - 子弹命中带有凋亡效果的敌人时，本模块与以自身为中心的 4x4 格内攻击模块单发伤害永久 +1
##   2×2 自身每格再向外扩 1 格，正好覆盖自身加周围一圈的 4×4 区域

const APOPTOSIS_ENERGY_BONUS: float = 3.0


func _init() -> void:
	state_name = &"life_lamenter"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	if data.has_special_flag(BulletType.SpecialFlags.Apoptosis):
		data.energy += APOPTOSIS_ENERGY_BONUS
		data.data_changed.emit()
	raft.fire_turret(data)


## 由 Raft.on_bullet_hit() 转发：每次命中回调都检查目标是否带凋亡
func on_bullet_hit(p_target: Node2D) -> void:
	if p_target == null or not is_instance_valid(p_target):
		return
	var ship := p_target as Ship
	if ship == null or ship.status == null:
		return
	if ship.status.apoptosis_stacks <= 0:
		return
	for other in raft.get_neighbor_rafts(true, 1):
		if other != null and other.is_attack_module():
			other.flat_damage_bonus += 1.0


func get_status_lines() -> Array[String]:
	return ["本模块单发固定增伤：+%.0f　周围攻击模块按各自面板显示" % raft.flat_damage_bonus]
