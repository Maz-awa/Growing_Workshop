extends RaftState
## 导弹：弹药制度。每枚进入的弹药变成发射架上的一枚追踪导弹；
## 装满 4 枚后按固定间隔逐发发射，导弹的属性跟随进入的弹药，但弹种固定为追踪弹。
## 打空后重新等待装满 4 枚；发射架数量同步给炮塔贴图。

const MAGAZINE_SIZE: int = 4
const SHOT_INTERVAL: float = 0.15
const HOMING_TYPE: BulletType = preload("res://_Project/raft/rafts/homing_raft/homing_type.tres")

var _magazine: Array[BulletData] = []
var _firing: bool = false
var _shot_wait: float = 0.0


func _init() -> void:
	state_name = &"missile"


func _on_enter() -> void:
	_magazine.clear()
	_firing = false
	_shot_wait = 0.0


func _physics_update(delta: float) -> void:
	if _shot_wait > 0.0:
		_shot_wait = maxf(_shot_wait - delta, 0.0)

	if _firing and _shot_wait <= 0.0:
		# 先写入本次发射间隔，再开火：半永动机能在攻击通知里加速到这次冷却
		_shot_wait = _shot_interval()
		if _fire_one():
			if not _magazine.is_empty():
				_magazine.pop_front()
			if _magazine.is_empty():
				_firing = false
		else:
			_shot_wait = 0.0

	_sync_rack()


## 吸收：把弹药本身存进发射架，不往外发送
func output(data: BulletData, _in_dir: int) -> void:
	if data == null or _magazine.size() >= MAGAZINE_SIZE:
		return
	var stored := data.duplicate(true) as BulletData
	# 弹种保持导弹的追踪行为，但标签与数值跟随原弹药
	var tags := data.get_special_flags()
	stored.special_flags = tags
	stored.bullet_type = HOMING_TYPE
	stored.pellet_count = 1
	stored.pellet_energy = 0.0
	stored.data_changed.emit()
	_magazine.append(stored)
	if _magazine.size() >= MAGAZINE_SIZE:
		_firing = true
		if _shot_wait <= 0.0:
			_shot_wait = _shot_interval()


## 发射架是储能池：吃“充能模块获得能量 +50%”额外奖励
func has_energy_storage() -> bool:
	return true


## 发射架装满 4 枚时不再接收新弹药
func is_ammo_storage_full() -> bool:
	return _magazine.size() >= MAGAZINE_SIZE


func _fire_one() -> bool:
	if _magazine.is_empty():
		return false
	var shot := _magazine[0].duplicate(true) as BulletData
	var datas: Array[BulletData] = [shot]
	return raft.fire_turret_volley(datas)


func _sync_rack() -> void:
	if raft == null:
		return
	raft.set_turret_rack_remaining(_magazine.size())


func get_status_lines() -> Array[String]:
	var total_energy := 0.0
	for entry in _magazine:
		total_energy += entry.energy
	var attack_interval := SHOT_INTERVAL
	if raft != null and raft.config != null:
		attack_interval = raft.config.fire_interval
	return [
		"导弹：%d/%d 枚　发射冷却：%.2f 秒（弹间 %.2f 秒）" % [
			_magazine.size(), MAGAZINE_SIZE, attack_interval, SHOT_INTERVAL
		],
		"库存能量：%.2f（每枚导弹属性跟随进来的弹药）" % total_energy,
	]


func get_heirloom_energy() -> float:
	var total := 0.0
	for entry in _magazine:
		total += entry.energy
	return total


## 生物发电电池：把外部能量变成一枚最简追踪导弹
func add_heirloom_energy(p_amount: float) -> void:
	if p_amount <= 0.0 or _magazine.size() >= MAGAZINE_SIZE:
		return
	var data := BulletData.new()
	data.energy = maxf(p_amount, BulletData.MIN_VALUE)
	data.armor_break = BulletData.MIN_VALUE
	data.faction = BulletData.Factions.PLAYER
	data.bullet_type = HOMING_TYPE
	_magazine.append(data)
	if _magazine.size() >= MAGAZINE_SIZE:
		_firing = true
		if _shot_wait <= 0.0:
			_shot_wait = _shot_interval()


func advance_cooldown(p_seconds: float) -> void:
	_shot_wait = maxf(_shot_wait - p_seconds, 0.0)


func _shot_interval() -> float:
	if raft != null and is_instance_valid(raft):
		return SHOT_INTERVAL * raft.module_cooldown_multiplier()
	return SHOT_INTERVAL
