extends RaftState
## 创口：进入的弹药分裂成 3 发并发射；每发命中后施加 0.5 秒脆弱
## 脆弱施加在伤害之后、蔓生之前（由 Bullet 处理）

const SHOT_COUNT: int = 3
const SPREAD_DEGREE: float = 70.0
const LATERAL_OFFSET: float = 12.0
const VULNERABLE_DURATION: float = 0.5


func _init() -> void:
	state_name = &"wound"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	var shots: Array[BulletData] = []
	for i in SHOT_COUNT:
		var shot := data.duplicate(true) as BulletData
		shot.energy = data.energy / float(SHOT_COUNT)
		shot.armor_break = data.armor_break / float(SHOT_COUNT)
		shot.pellet_count = 1
		shot.pellet_energy = 0.0
		shot.vulnerable_on_hit_duration = VULNERABLE_DURATION
		shot.data_changed.emit()
		shots.append(shot)
	raft.fire_turret_volley(shots, SPREAD_DEGREE, LATERAL_OFFSET)
