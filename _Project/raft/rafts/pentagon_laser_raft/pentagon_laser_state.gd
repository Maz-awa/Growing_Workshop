extends RaftState
## 超级武器·五芒激光阵：吸收弹药能量攒满一次后，启动 5 道按正五边形分布的持续旋转激光
## 激光持续期间碰到光束的敌人逐帧受到真实伤害（无视护盾），光束会被敌方定向盾牌挡住。
## 数值都在这里：每次触发的能量、激光持续时间、旋转角速度、每点能量折算的每秒伤害。

## 触发一次所需能量（门槛提高后需要攒更久；一次激光的强度不变）
const CHARGE_PER_SHOT: float = 16.0
## 激光持续时间（秒）
const LASER_DURATION: float = 6.0
## 光束数量（正五边形分布）
const LASER_BEAM_COUNT: int = 5
## 旋转角速度（弧度/秒，正值逆时针）
const LASER_ROTATION_SPEED: float = 0.32
## 一次触发的每秒真实伤害（不吃散射 1.5 倍，只吃增益伤害倍率）
const SHOT_DPS: float = 2.4
## 激光结束后到下次可触发之间的冷却（秒）
const AFTER_COOLDOWN: float = 0.5

var _charge: float = 0.0
var _pending_shots: int = 0
var _cooldown_left: float = 0.0


func _init() -> void:
	state_name = &"pentagon_laser"


func _on_enter() -> void:
	_charge = 0.0
	_pending_shots = 0
	_cooldown_left = 0.0


func output(data: BulletData, _in_dir: int) -> void:
	if data == null or data.get_absorbed_energy() <= 0.0:
		return
	_charge += data.get_absorbed_energy()
	while _charge >= CHARGE_PER_SHOT:
		_charge -= CHARGE_PER_SHOT
		_pending_shots += 1


func _physics_update(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	while _pending_shots > 0 and _cooldown_left <= 0.0:
		if not _fire_one():
			break
		_pending_shots -= 1


func _fire_one() -> bool:
	if raft == null or not is_instance_valid(raft):
		return false
	var dps := SHOT_DPS * RunBuffs.damage_multiplier() * raft.module_damage_multiplier()
	if not raft.fire_rotating_laser(dps, LASER_DURATION, LASER_BEAM_COUNT, LASER_ROTATION_SPEED):
		return false
	_cooldown_left = LASER_DURATION + AFTER_COOLDOWN * raft.module_cooldown_multiplier()
	return true


## 供测试读取
func get_pending_shots() -> int:
	return _pending_shots


func get_charge() -> float:
	return _charge

## 悬停 tooltip 状态行
func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("储能：%.2f / %.0f　冷却：%.1f 秒" % [_charge, CHARGE_PER_SHOT, _cooldown_left])
	lines.append("激光：%d 道 × %.1f 秒，持续伤害 %.1f/秒，转速 %.2f rad/s" % [LASER_BEAM_COUNT, LASER_DURATION, SHOT_DPS, LASER_ROTATION_SPEED])
	return lines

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
