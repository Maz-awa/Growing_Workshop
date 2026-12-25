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
var _field: Node2D = null


func _init() -> void:
	state_name = &"pentagon_laser"


func _on_enter() -> void:
	_stored.clear()
	_active = false
	_consume_timer = 0.0
	_field = null


func _on_exit() -> void:
	_active = false
	if _field != null and is_instance_valid(_field):
		_field.queue_free()
	_field = null


func output(data: BulletData, _in_dir: int) -> void:
	if data == null or _active:
		return
	_stored.append(data.duplicate(true) as BulletData)
	if _stored.size() >= AMMO_START:
		_start_beam()


func _physics_update(delta: float) -> void:
	if raft == null or not is_instance_valid(raft):
		return
	if not _active:
		if _stored.size() >= AMMO_START:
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
	if raft == null or not is_instance_valid(raft) or _active:
		return
	# 给光束阵列留一点余量；真正停止由本状态在弹药归零时调用 _stop_beam()
	var field := raft.spawn_ammo_rotating_laser(
		float(AMMO_START) * CONSUME_INTERVAL + 1.0,
		LASER_BEAM_COUNT,
		ROTATION_SPEED
	)
	if field == null:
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


func get_status_lines() -> Array[String]:
	return [
		"弹药：%d / %d 枚　启动：%s" % [
			_stored.size(), AMMO_START, "是" if _active else "否"
		],
		"每 %.1f 秒消耗 1 枚，持续到弹药归零；旋转一圈 %.1f 秒" % [
			CONSUME_INTERVAL, ROTATION_PERIOD
		],
	]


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
