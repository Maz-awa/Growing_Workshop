extends RaftState
## 核电池：充能模块。每点能量使周围 3x3 内的攻击模块伤害 +10%，每 5 秒清零能量

const CLEAR_INTERVAL: float = 5.0
const DAMAGE_BONUS_PER_ENERGY: float = 0.1

var _energy: float = 0.0
var _clear_timer: float = 0.0
var _bonused_rafts: Array[Raft] = []


func _init() -> void:
	state_name = &"nuclear_battery"


func _on_enter() -> void:
	_energy = 0.0
	_clear_timer = 0.0
	_bonused_rafts.clear()


func _on_exit() -> void:
	_clear_aura()


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	_energy += data.get_absorbed_energy()


func _physics_update(delta: float) -> void:
	_clear_timer += delta
	if _clear_timer >= CLEAR_INTERVAL:
		_clear_timer = 0.0
		_energy = 0.0
	_refresh_aura()


func _refresh_aura() -> void:
	if raft == null or not is_instance_valid(raft):
		return
	var current := raft.get_neighbor_rafts(false, 1)
	var source_id := raft.get_instance_id()
	for old in _bonused_rafts:
		if old != null and is_instance_valid(old) and not current.has(old):
			old.set_damage_aura_bonus(source_id, 0.0)
	for other in current:
		if other != null and is_instance_valid(other):
			other.set_damage_aura_bonus(source_id, _energy * DAMAGE_BONUS_PER_ENERGY)
	_bonused_rafts = current


func _clear_aura() -> void:
	if raft == null or not is_instance_valid(raft):
		_bonused_rafts.clear()
		return
	var source_id := raft.get_instance_id()
	for other in _bonused_rafts:
		if other != null and is_instance_valid(other):
			other.set_damage_aura_bonus(source_id, 0.0)
	_bonused_rafts.clear()


func get_status_lines() -> Array[String]:
	return ["储能：%.2f　周围攻击模块伤害 +%.0f%%　%.1f 秒后清零" % [
		_energy, _energy * DAMAGE_BONUS_PER_ENERGY * 100.0, maxf(CLEAR_INTERVAL - _clear_timer, 0.0)
	]]


func has_energy_storage() -> bool:
	return true


func get_heirloom_energy() -> float:
	return _energy


func add_heirloom_energy(p_amount: float) -> void:
	if p_amount > 0.0:
		_energy += p_amount
