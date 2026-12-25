extends RaftState
## 充电桩：充能模块。每秒消耗 3 点能量，使周围 3x3 范围内模块能量 +2

const ENERGY_COST: float = 3.0
const ENERGY_GAIN: float = 2.0
const INTERVAL: float = 1.0

var _energy: float = 0.0
var _timer: float = 0.0


func _init() -> void:
	state_name = &"charging_station"


func _on_enter() -> void:
	_energy = 0.0
	_timer = 0.0


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	_energy += data.get_absorbed_energy()


func _physics_update(delta: float) -> void:
	_timer += delta
	while _timer >= INTERVAL:
		_timer -= INTERVAL
		if _energy < ENERGY_COST:
			continue
		_energy -= ENERGY_COST
		for other in raft.get_neighbor_rafts(false, 1):
			other.add_module_energy(ENERGY_GAIN)


func get_status_lines() -> Array[String]:
	return ["储能：%.2f / %.1f　每秒给周围 3×3 模块 +%.1f 能量" % [
		_energy, ENERGY_COST, ENERGY_GAIN
	]]


## 充能上限：一次放电所需能量
func get_energy_capacity() -> float:
	return ENERGY_COST


func get_heirloom_energy() -> float:
	return _energy


func add_heirloom_energy(p_amount: float) -> void:
	if p_amount > 0.0:
		_energy += p_amount
