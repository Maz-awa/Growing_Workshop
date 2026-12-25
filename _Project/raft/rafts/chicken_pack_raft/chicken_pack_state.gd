extends RaftState
## 5级鸡包：2×2 单发炮击模块。消耗进入的弹药，按炮塔朝向开火；
## 每次成功攻击后，本波次内该模块自身的单发伤害永久 +1。

const DAMAGE_BONUS_PER_ATTACK: float = 1.0


func _init() -> void:
	state_name = &"chicken_pack"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	if raft != null and raft.fire_turret(data):
		raft.flat_damage_bonus += DAMAGE_BONUS_PER_ATTACK


func get_status_lines() -> Array[String]:
	return [
		"冷却：%.1f 秒；每次攻击后本波次单发伤害 +%.0f" % [
			raft.config.fire_interval if raft != null and raft.config != null else 3.0,
			DAMAGE_BONUS_PER_ATTACK,
		],
		"本波次已累计增伤：+%.0f" % (raft.flat_damage_bonus if raft != null else 0.0),
	]
