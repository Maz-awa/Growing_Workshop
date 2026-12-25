extends RaftState
## 重炮：吸收进来的能量攒着，攒够一发就朝最近的敌人打出去
## 它是典型的「吸收型」模块——output() 里从不调用 _send()，数据到此终止
## 发射走 `Raft.fire_turret()`：沿**炮塔朝向**、从**炮口**射出；炮塔还在转向时
## 这一发先留着，等对准了再打（发数不会因为「正在转」而凭空消失）


## 一发重炮需要多少点能量充能
const CHARGE_PER_SHOT: float = 5.0
## 重炮子弹模板
const CANNON_DATA: BulletData = preload("res://_Project/raft/rafts/cannon_raft/cannon_bullet_data.tres")

## 攒着还没花掉的能量
var _charge: float = 0.0
## 已经攒够但还没打出去的发数
var _pending_shots: int = 0


func _init() -> void:
	state_name = &"cannon"
	
	
func _on_enter() -> void:
	_charge = 0.0
	_pending_shots = 0
	
	
func _physics_update(_delta: float) -> void:
	# 每帧把攒下的发数打出去，打不出去就留着
	# 打不出去有三类原因：没目标、炮塔还没转到目标方向、发射节拍还没到，都停下等下一帧
	while _pending_shots > 0:
		if not _fire_one():
			break
		_pending_shots -= 1
		
		
## 吸收：把能量攒起来，不做任何发送
## 所以这颗数据在这里就终止了，下游收不到，也不需要 res 之类的返回值
func output(data: BulletData, _in_dir: int) -> void:
	var energy := data.get_absorbed_energy()
	if energy <= 0.0:
		return
		
	_charge += energy
	while _charge >= CHARGE_PER_SHOT:
		_charge -= CHARGE_PER_SHOT
		_pending_shots += 1
		
		
## 朝炮塔方向打一发；打不出去时返回 false，剩下的发数留到下次
## 打不出去的三类原因：没有目标、炮塔还在转向、发射节拍还没到。
## 都要把发数留着，否则弹药会因为「被节拍拦住」而凭空消失
func _fire_one() -> bool:
	var data := CANNON_DATA.duplicate(true) as BulletData
	# 重炮由木筏直接发射，不走连接；方向/出生点由炮塔决定（Raft.fire_turret）
	return raft.fire_turret(data)

## 悬停 tooltip 状态行
func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("储能：%.2f / %.0f（满 5 点打一发重炮）" % [_charge, CHARGE_PER_SHOT])
	lines.append("下一发：能量 %.1f　破甲 %.1f　溅射 %.0f　弹速 %.0f" % [CANNON_DATA.energy * 1.5, maxf(CANNON_DATA.armor_break * 1.5, BulletData.MIN_VALUE), CANNON_DATA.splash_radius, CANNON_DATA.move_speed])
	return lines

## 充能上限：一次重炮所需能量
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
