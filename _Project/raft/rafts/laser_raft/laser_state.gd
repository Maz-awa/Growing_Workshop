extends RaftState
## 激光炮：吸收能量攒着，攒够一发 → 炮口逐渐变亮（蓄能）→ 立刻打出一束贯穿激光
## 不发射炮弹，数据到这里终止（不会 _send）；伤害在发射瞬间一次性结算到光束穿过的所有敌人身上
##
## 数值都在这里：每发耗能量、蓄能时长、每点能量折算的真实伤害；
## 炮塔转速/射速节拍/炮口位置仍在 RaftConfig 与炮塔逻辑里

## 一发激光需要多少点能量充能
const CHARGE_PER_SHOT: float = 1.0
## 炮口蓄能（逐渐变亮）的时长，秒；蓄满即发射
const CHARGE_TIME: float = 0.55
## 每 1 点能量折算多少真实伤害（不吃子弹散射的 1.5 倍加成，只吃增益的伤害倍率）
const DAMAGE_PER_ENERGY: float = 0.5

## 攒着还没花掉的能量
var _charge: float = 0.0
## 已经攒够但还没打出去的发数
var _pending_shots: int = 0
## 是否正在蓄能
var _charging: bool = false
## 蓄能剩余时间
var _charge_left: float = 0.0
## 发射冷却剩余时间（秒）
var _cooldown_left: float = 0.0
## 当前这一发消耗的能量（发射时据此算伤害）
var _shot_energy: float = 0.0


func _init() -> void:
	state_name = &"laser"


func _on_enter() -> void:
	_charge = 0.0
	_pending_shots = 0
	_charging = false
	_charge_left = 0.0
	_cooldown_left = 0.0
	_shot_energy = 0.0


## 吸收：能量攒进弹匣，不做任何发送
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

	if _charging:
		_charge_left = maxf(_charge_left - delta, 0.0)
		if _charge_left <= 0.0:
			if _fire():
				_charging = false
				_pending_shots = maxi(_pending_shots - 1, 0)
				_shot_energy = 0.0
				_cooldown_left = _get_cooldown()
				raft.notify_adjacent_attack()
				_set_muzzle_charge(0.0)
			else:
				# 没对准 / 没目标 → 蓄满保持，等下一帧
				_set_muzzle_charge(1.0)
		else:
			_set_muzzle_charge(1.0 - _charge_left / CHARGE_TIME)
		return

	if _pending_shots > 0 and _cooldown_left <= 0.0 and _can_start_charge():
		_charging = true
		_charge_left = CHARGE_TIME
		_shot_energy = CHARGE_PER_SHOT
		AudioManager.play_sfx(&"laser_charge", -18.0)
		_set_muzzle_charge(0.0)
	else:
		_set_muzzle_charge(0.0)


func _can_start_charge() -> bool:
	return raft != null and is_instance_valid(raft) and raft.can_fire_laser()


func _fire() -> bool:
	if raft == null or not is_instance_valid(raft) or _shot_energy <= 0.0:
		return false
	if not raft.can_fire_laser():
		return false
	var damage := _shot_energy * DAMAGE_PER_ENERGY * RunBuffs.damage_multiplier()
	return raft.fire_laser(damage)


## 发射后冷却 = 配置发射间隔 - 蓄能时长（蓄能算在发射节拍里）
func _get_cooldown() -> float:
	var interval := 1.0
	if raft != null and raft.config != null:
		interval = raft.config.fire_interval
	# 激光炮属于武器类模块：职业攻速会缩短发射周期；冷却缩减只作用在蓄能结束后的冷却上
	interval *= RunModifiers.weapon_attack_interval_factor()
	var cooldown := maxf(interval - CHARGE_TIME, 0.0)
	if raft != null and is_instance_valid(raft):
		cooldown *= raft.module_cooldown_multiplier()
	return cooldown


func _set_muzzle_charge(p_ratio: float) -> void:
	if raft != null and is_instance_valid(raft):
		raft.set_turret_charge(p_ratio)


## 供测试读取
func get_pending_shots() -> int:
	return _pending_shots


func is_charging() -> bool:
	return _charging

## 悬停 tooltip 状态行
func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("储能：%.2f　蓄能中：%s（剩 %.2f 秒）" % [_charge, ("是" if _charging else "否"), _charge_left])
	lines.append("冷却：%.2f 秒　激光持续 %.2f 秒　伤害：%.2f/能量" % [_cooldown_left, 1.2 - CHARGE_TIME, DAMAGE_PER_ENERGY])
	lines.append("蓄力时长 %.2f 秒，攒够 %.0f 能量后自动发射" % [CHARGE_TIME, CHARGE_PER_SHOT])
	return lines

## 时间加速器/半永动机：推进激光自己的发射冷却
func advance_cooldown(p_seconds: float) -> void:
	_cooldown_left = maxf(_cooldown_left - p_seconds, 0.0)


## 充能上限：一次激光所需能量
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
