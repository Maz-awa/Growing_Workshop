extends RaftState
## 限速强化：每 2 秒只放行 1 枚进入的弹药；被放行的弹药能量、破甲各 ×2 后输出

const INTERVAL: float = 2.0
const MULTIPLIER: float = 2.0

var _cooldown: float = 0.0


func _init() -> void:
	state_name = &"rate_limit_boost"


func _on_enter() -> void:
	_cooldown = 0.0


func output(data: BulletData, _in_dir: int) -> void:
	if data == null or _cooldown > 0.0:
		return
	_cooldown = INTERVAL
	data.energy *= MULTIPLIER
	data.armor_break *= MULTIPLIER
	data.data_changed.emit()
	raft._send_all(data)


func advance_cooldown(p_seconds: float) -> void:
	_cooldown = maxf(_cooldown - p_seconds, 0.0)


func _physics_update(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)


func get_status_lines() -> Array[String]:
	return ["放行冷却：%.1f 秒　每次放行能量、破甲 ×%.1f" % [_cooldown, MULTIPLIER]]
