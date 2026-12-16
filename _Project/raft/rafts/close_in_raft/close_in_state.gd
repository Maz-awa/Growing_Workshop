extends RaftState
## 近防炮：防御模块，不主动攻击敌人。
## 炮塔自动转向射程内「能量最高」的敌方子弹并发射拦截弹（拦截弹自身无伤害）；
## 通过 Raft.set_turret_aim_override 让炮塔瞄准子弹而不是敌人。
## 每次拦截消耗储能；没有敌方子弹时炮塔回到默认的自动瞄准状态（只瞄不开火）。

## 拦截射程（世界像素）
const RANGE: float = 170.0
## 两次拦截之间的间隔（秒）
const FIRE_INTERVAL: float = 0.12
## 每次拦截消耗的储能
const FIRE_COST: float = 0.25
## 拦截弹模板
const INTERCEPT_DATA: BulletData = preload("res://_Project/raft/rafts/close_in_raft/close_in_bullet_data.tres")
## 场上子弹的分组
const BULLET_GROUP: StringName = &"world_bullet"

## 储存的能量
var _stored_energy: float = 0.0
## 距下次可拦截的剩余时间
var _fire_left: float = 0.0
## 当前锁定的敌方子弹
var _target: Bullet = null


func _init() -> void:
	state_name = &"close_in"


func _on_enter() -> void:
	_stored_energy = 0.0
	_fire_left = 0.0
	_target = null
	if raft != null and is_instance_valid(raft):
		raft.set_turret_aim_override(false)


## 吸收：能量存进储能池，不往外发
func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	_stored_energy = minf(_stored_energy + maxf(data.energy, 0.0), 9999.0)


func _physics_update(delta: float) -> void:
	if raft == null or not is_instance_valid(raft):
		return
	_fire_left = maxf(_fire_left - delta, 0.0)
	if _target != null and (not is_instance_valid(_target) or _target.is_queued_for_deletion()):
		_target = null
	_target = _find_target()

	if _target != null:
		var offset := _target.global_position - raft.global_position
		raft.set_turret_aim_override(true, offset.angle())
	else:
		# 没有可拦截的目标：解除瞄准覆盖，炮塔回到正常机制（只瞄敌人，不开火）
		raft.set_turret_aim_override(false)
		return

	if _fire_left > 0.0:
		return
	if _stored_energy < FIRE_COST:
		return
	if not raft.is_turret_aimed():
		return
	var data := INTERCEPT_DATA.duplicate(true) as BulletData
	if raft.fire_intercept(data):
		_fire_left = FIRE_INTERVAL
		_stored_energy = maxf(_stored_energy - FIRE_COST, 0.0)


## 射程内能量最高的敌方子弹（同能量取更近的）
func _find_target() -> Bullet:
	var tree := raft.get_tree()
	if tree == null:
		return null
	var own_faction := int(BulletData.Factions.PLAYER)
	var ship := raft.get_owner_ship()
	if ship != null:
		own_faction = int(ship.faction)
	var best: Bullet = null
	var best_energy := -1.0
	var best_dist := INF
	for node in tree.get_nodes_in_group(BULLET_GROUP):
		if not is_instance_valid(node):
			continue
		var bullet := node as Bullet
		if bullet == null or bullet.data == null:
			continue
		# 只拦截敌方子弹（不同阵营）
		if int(bullet.data.faction) == own_faction:
			continue
		var dist := raft.global_position.distance_to(bullet.global_position)
		if dist > RANGE:
			continue
		var energy := bullet.data.energy
		if energy > best_energy + 0.0001 or (absf(energy - best_energy) <= 0.0001 and dist < best_dist):
			best = bullet
			best_energy = energy
			best_dist = dist
	return best


func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("储能：%.2f　射程：%.0f　间隔：%.2f 秒　每发耗能 %.2f" % [_stored_energy, RANGE, FIRE_INTERVAL, FIRE_COST])
	if _target != null and is_instance_valid(_target) and _target.data != null:
		lines.append("锁定子弹：能量 %.2f" % _target.data.energy)
	else:
		lines.append("锁定子弹：无")
	lines.append("拦截弹无伤害；不主动攻击敌人")
	return lines


func get_stored_energy() -> float:
	return _stored_energy
