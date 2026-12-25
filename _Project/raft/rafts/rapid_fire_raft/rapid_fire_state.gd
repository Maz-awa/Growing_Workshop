extends RaftState
## 速射炮：吸收能量存进「蓄能池」，蓄能越多射速越快；每发消耗储能（0 储能也能很慢地开火）。
## 每发子弹的伤害与破甲都是模板里的固定值，不随储能变化；发射带随机散布。
## 不往外发送弹药（output 只收不发，数据到此终止）。

## 单颗子弹模板（伤害 / 破甲定值）
const RAPID_DATA: BulletData = preload("res://_Project/raft/rafts/rapid_fire_raft/rapid_fire_bullet_data.tres")
## 储能达到多少后射速封顶
const ENERGY_FOR_MAX_RATE: float = 24.0
## 每发消耗的储能
const ENERGY_PER_SHOT: float = 0.4
## 0 储能时的射击间隔（秒）：能开火但很慢
const SLOW_INTERVAL: float = 1.6
## 满储能时的射击间隔（秒）：0.05（20 发/秒），Raft 的发射节拍下限已改为 1 物理帧
const FAST_INTERVAL: float = 0.05
## 每发随机散布角（度，± 范围）。原为 5°，用户要求速射炮再加 5° → 10°
const SPREAD_DEGREES: float = 10.0

## 储存的能量
var _stored_energy: float = 0.0
## 距离下一发还剩的时间（秒）
var _fire_left: float = 0.0


func _init() -> void:
	state_name = &"rapid_fire"


func _on_enter() -> void:
	_stored_energy = 0.0
	_fire_left = 0.0


## 吸收：能量存进蓄能池，不往外发
func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	_stored_energy = minf(_stored_energy + maxf(data.get_absorbed_energy(), 0.0), 9999.0)


func advance_cooldown(p_seconds: float) -> void:
	_fire_left = maxf(_fire_left - p_seconds, 0.0)


func _physics_update(delta: float) -> void:
	if raft == null or not is_instance_valid(raft):
		return
	_fire_left = maxf(_fire_left - delta, 0.0)
	if _fire_left > 0.0:
		return
	# 先写入本次射击间隔，再开火：这样半永动机能在本次攻击通知里加速到它
	_fire_left = _get_interval()
	var data := RAPID_DATA.duplicate(true) as BulletData
	if not raft.fire_turret_spread(data, SPREAD_DEGREES):
		_fire_left = 0.0
		return
	_stored_energy = maxf(_stored_energy - ENERGY_PER_SHOT, 0.0)


## 当前储能对应的射击间隔（秒）
func _get_interval() -> float:
	var ratio := clampf(_stored_energy / ENERGY_FOR_MAX_RATE, 0.0, 1.0)
	var base := lerpf(SLOW_INTERVAL, FAST_INTERVAL, ratio)
	var min_interval := FAST_INTERVAL
	if raft != null and is_instance_valid(raft) and raft.config != null:
		min_interval = maxf(raft.config.fire_interval, FAST_INTERVAL)
	var cooldown_multiplier := raft.module_cooldown_multiplier() if raft != null and is_instance_valid(raft) else 1.0
	return maxf(base, min_interval) \
		* RunBuffs.fire_rate_multiplier() * RunModifiers.weapon_attack_interval_factor() * cooldown_multiplier


## 供测试读取
func get_stored_energy() -> float:
	return _stored_energy


func get_current_interval() -> float:
	return _get_interval()


## 悬停 tooltip 状态行
func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("储能：%.2f / %.0f（满储能射速上限）" % [_stored_energy, ENERGY_FOR_MAX_RATE])
	lines.append("射击间隔：%.2f 秒　每发耗能：%.2f" % [_get_interval(), ENERGY_PER_SHOT])
	lines.append("单发：能量 0.6×1.5＝0.9　破甲 0.5×1.5＝0.75　散布 ±%.0f°" % SPREAD_DEGREES)
	return lines


## 充能上限：满射速所需储能
func get_energy_capacity() -> float:
	return ENERGY_FOR_MAX_RATE


## 供“第一类永动机”读取当前储能
func get_heirloom_energy() -> float:
	return _stored_energy


## 外部加能量（生物发电电池）
func add_heirloom_energy(p_amount: float) -> void:
	if p_amount <= 0.0:
		return
	_stored_energy = minf(_stored_energy + p_amount, 9999.0)
