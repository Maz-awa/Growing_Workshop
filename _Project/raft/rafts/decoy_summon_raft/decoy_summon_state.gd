extends RaftState
## 替身无人机：充能模块。攒够能量后在自身位置召唤一个敌方单位的替身无人机

const ENERGY_PER_DECOY: float = 8.0
const DECOY_SCENE: PackedScene = preload("res://_Project/ship/decoy_drone/decoy_drone.tscn")

var _energy: float = 0.0


func _init() -> void:
	state_name = &"decoy_summon"


func _on_enter() -> void:
	_energy = 0.0


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	_energy += data.get_absorbed_energy()


func _physics_update(_delta: float) -> void:
	while _energy >= ENERGY_PER_DECOY:
		if not _spawn_decoy():
			return
		_energy -= ENERGY_PER_DECOY


func _spawn_decoy() -> bool:
	if raft == null or not is_instance_valid(raft):
		return false
	var tree := raft.get_tree()
	if tree == null:
		return false
	var host := tree.current_scene
	if host == null:
		return false
	var decoy := DECOY_SCENE.instantiate() as Node2D
	if decoy == null:
		return false
	host.add_child(decoy)
	decoy.global_position = raft.global_position + Vector2(randf_range(-12.0, 12.0), randf_range(-12.0, 12.0))
	return true


func get_status_lines() -> Array[String]:
	return ["储能：%.2f / %.0f（召唤替身无人机）" % [_energy, ENERGY_PER_DECOY]]


## 充能上限：召唤一个替身所需能量
func get_energy_capacity() -> float:
	return ENERGY_PER_DECOY


func get_heirloom_energy() -> float:
	return _energy


func add_heirloom_energy(p_amount: float) -> void:
	if p_amount > 0.0:
		_energy += p_amount
