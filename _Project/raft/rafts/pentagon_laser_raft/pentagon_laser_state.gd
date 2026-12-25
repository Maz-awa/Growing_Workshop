extends RaftState
## 超级武器·五芒激光阵（弹药制度）：
## 累计获得 10 枚弹药后启动；每 0.5 秒消耗一枚弹药，敌人进入光束范围时
## 视为被最近消耗的那枚弹药命中；弹药归零后停止；旋转一圈耗时 4.5 秒。

const AMMO_START: int = 10
const CONSUME_INTERVAL: float = 0.5
const LASER_BEAM_COUNT: int = 5
const ROTATION_PERIOD: float = 4.5
## TAU / 4.5，写成数值避免常量表达式对全局常量的依赖
const ROTATION_SPEED: float = 1.3962634

var _stored: Array[BulletData] = []
var _active: bool = false
var _consume_timer: float = 0.0
var _cooldown_left: float = 0.0
var _field: Node2D = null


func _init() -> void:
	state_name = &"pentagon_laser"


func _on_enter() -> void:
	_stored.clear()
	_active = false
	_consume_timer = 0.0
	_cooldown_left = 0.0
	_field = null


func _on_exit() -> void:
	_active = false
	_cooldown_left = 0.0
	if _field != null and is_instance_valid(_field):
		_field.queue_free()
	_field = null


## 只有存满 10 枚时才不再接收；激光启动中仍可继续补充弹药
func is_ammo_storage_full() -> bool:
	return _stored.size() >= AMMO_START


func output(data: BulletData, _in_dir: int) -> void:
	if data == null or _stored.size() >= AMMO_START:
		return
	var stored := data.duplicate(true) as BulletData
	# 五芒激光阵把进入的弹药能量压缩到 20%，但保留其余数值与标签
	stored.energy = maxf(stored.energy * 0.2, BulletData.MIN_VALUE)
	stored.data_changed.emit()
	_stored.append(stored)
	if not _active and _stored.size() >= AMMO_START:
		_start_beam()


func _physics_update(delta: float) -> void:
	if raft == null or not is_instance_valid(raft):
		return
	if not _active:
		if _cooldown_left > 0.0:
			_cooldown_left = maxf(_cooldown_left - delta, 0.0)
		if _stored.size() >= AMMO_START and _cooldown_left <= 0.0:
			_start_beam()
		return
	if _field == null or not is_instance_valid(_field):
		_active = false
		return

	_consume_timer -= delta
	while _consume_timer <= 0.0 and not _stored.is_empty():
		_consume_timer += CONSUME_INTERVAL
		var data := _stored.pop_front() as BulletData
		_field.call(&"set_ammo_data", data)
		if _stored.is_empty():
			_stop_beam()
			return


func _start_beam() -> void:
	if raft == null or not is_instance_valid(raft) or _active or _cooldown_left > 0.0:
		return
	# 冷却在启动时预留，但只在光束结束后才推进；
	# 这样启动攻击时半永动机也能通过攻击通知加速到这次冷却
	_cooldown_left = _get_cooldown()
	# 给光束阵列留一点余量；真正停止由本状态在弹药归零时调用 _stop_beam()
	var field := raft.spawn_ammo_rotating_laser(
		float(AMMO_START) * CONSUME_INTERVAL + 1.0,
		LASER_BEAM_COUNT,
		ROTATION_SPEED
	)
	if field == null:
		_cooldown_left = 0.0
		return
	_field = field
	_active = true
	_consume_timer = CONSUME_INTERVAL


func _stop_beam() -> void:
	_active = false
	_consume_timer = 0.0
	if _field != null and is_instance_valid(_field):
		_field.queue_free()
	_field = null


## 时间加速器/半永动机：推进五芒激光阵自己的再次启动冷却
func advance_cooldown(p_seconds: float) -> void:
	_cooldown_left = maxf(_cooldown_left - p_seconds, 0.0)


func _get_cooldown() -> float:
	var interval := 3.0
	if raft != null and raft.config != null:
		interval = raft.config.fire_interval
	var multiplier := raft.module_cooldown_multiplier() if raft != null else 1.0
	return maxf(interval * multiplier, 0.0)


func get_status_lines() -> Array[String]:
	return [
		"弹药：%d / %d 枚　启动：%s" % [
			_stored.size(), AMMO_START, "是" if _active else "否"
		],
		"每 %.1f 秒消耗 1 枚，持续到弹药归零；旋转一圈 %.1f 秒；进入弹药能量 ×0.2" % [
			CONSUME_INTERVAL, ROTATION_PERIOD
		],
		"再次启动冷却：%.2f 秒" % _cooldown_left,
	]


func has_energy_storage() -> bool:
	return true


func get_heirloom_energy() -> float:
	var total := 0.0
	for entry in _stored:
		total += entry.energy
	return total


func add_heirloom_energy(p_amount: float) -> void:
	if p_amount <= 0.0 or _active or _stored.size() >= AMMO_START:
		return
	var data := BulletData.new()
	data.energy = maxf(p_amount, BulletData.MIN_VALUE)
	data.armor_break = BulletData.MIN_VALUE
	data.faction = BulletData.Factions.PLAYER
	_stored.append(data)
