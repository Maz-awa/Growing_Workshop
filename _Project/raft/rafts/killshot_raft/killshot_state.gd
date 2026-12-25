extends RaftState
## 超级武器·灭星炮：攒够能量后朝最近的敌人打出一颗高伤害、高破甲的巨型穿甲弹
## 数值全在 killshot_bullet_data.tres（能量 16、破甲 12；进场上限再吃 BulletManager 的 1.5 倍散射加成，
## 即 24 伤害 / 18 破甲：普通敌人一枪秒杀，血厚的敌人也要掉一大截）。
## 发射走 Raft.fire_turret()（需要炮塔对准、冷却节拍）；打不出去就留着发数等下一帧。

## 触发一次所需能量
const CHARGE_PER_SHOT: float = 12.0
## 子弹模板
const SHOT_DATA: BulletData = preload("res://_Project/raft/rafts/killshot_raft/killshot_bullet_data.tres")

var _charge: float = 0.0
var _pending_shots: int = 0


func _init() -> void:
	state_name = &"killshot"


func _on_enter() -> void:
	_charge = 0.0
	_pending_shots = 0


func output(data: BulletData, _in_dir: int) -> void:
	if data == null or data.get_absorbed_energy() <= 0.0:
		return
	_charge += data.get_absorbed_energy()
	while _charge >= CHARGE_PER_SHOT:
		_charge -= CHARGE_PER_SHOT
		_pending_shots += 1


func _physics_update(_delta: float) -> void:
	while _pending_shots > 0:
		if not _fire_one():
			break
		_pending_shots -= 1


func _fire_one() -> bool:
	if raft == null or not is_instance_valid(raft):
		return false
	var data := SHOT_DATA.duplicate(true) as BulletData
	return raft.fire_turret(data)


func get_pending_shots() -> int:
	return _pending_shots

## 悬停 tooltip 状态行
func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("储能：%.2f / %.0f" % [_charge, CHARGE_PER_SHOT])
	lines.append("下一发：能量 %.0f　破甲 %.0f　弹速 %.0f" % [SHOT_DATA.energy * 1.5, SHOT_DATA.armor_break * 1.5, SHOT_DATA.move_speed])
	return lines

## 充能上限：一次灭星炮所需能量
func get_energy_capacity() -> float:
	return CHARGE_PER_SHOT


## 供“第一类永动机”读取当前储能
func get_heirloom_energy() -> float:
	# 当前余量 + 已攒好待发的发数都算模块拥有的储能
	return _charge + float(_pending_shots) * CHARGE_PER_SHOT


## 外部加能量（生物发电电池）：按本模块的充能门槛折算成待发数
func add_heirloom_energy(p_amount: float) -> void:
	if p_amount <= 0.0:
		return
	_charge += p_amount
	while _charge >= CHARGE_PER_SHOT:
		_charge -= CHARGE_PER_SHOT
		_pending_shots += 1
