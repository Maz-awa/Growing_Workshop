extends RaftState
## 无人机基站：吸收能量放出最多 3 架无人机（每架 3 能量）。
## 无人机自主索敌攻击，并在 160px 内吸引敌人仇恨。
## 无人机被击毁后，基站要等 12 秒补充冷却，并消耗 8 点储能补充 1 架（逐架补充）。
## 不往外发送弹药（output 只收不发）。

## 最多同时存在的无人机数量
const MAX_DRONES: int = 3
## 首次放出每架无人机消耗的能量
const DEPLOY_ENERGY: float = 3.0
## 死后补充一架无人机消耗的能量（大量储能）
const REBUILD_ENERGY: float = 8.0
## 无人机死亡后 / 补充后的冷却时间（秒）
const REBUILD_COOLDOWN: float = 12.0
## 无人机脚本
const DRONE_SCRIPT_PATH: String = "res://_Project/raft/rafts/drone_base_raft/drone_unit.gd"
## 出生时绕基站的半径
const SPAWN_RADIUS: float = 34.0

## 储存的能量
var _stored_energy: float = 0.0
## 现存无人机
var _drones: Array = []
## 等待补充的无人机数量
var _pending_rebuilds: int = 0
## 补充冷却剩余时间
var _rebuild_left: float = 0.0


func _init() -> void:
	state_name = &"drone_base"


func _on_enter() -> void:
	_stored_energy = 0.0
	_pending_rebuilds = 0
	_rebuild_left = 0.0
	for drone in _drones:
		if is_instance_valid(drone):
			drone.queue_free()
	_drones.clear()


## 吸收：能量存进储能池，不往外发
func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	_stored_energy = minf(_stored_energy + maxf(data.energy, 0.0), 9999.0)


func _physics_update(delta: float) -> void:
	if raft == null or not is_instance_valid(raft):
		return
	_prune_drones()
	_rebuild_left = maxf(_rebuild_left - delta, 0.0)

	# 首次放出：每架 3 能量，有能量就尽快放满 3 架；有无人机等待补充时不再走首次放出价
	while _pending_rebuilds == 0 and _drones.size() < MAX_DRONES and _stored_energy >= DEPLOY_ENERGY:
		if not _spawn_drone():
			break
		_stored_energy -= DEPLOY_ENERGY

	# 补充：冷却结束 + 储能足够才补 1 架，补完重新进入冷却
	if _pending_rebuilds > 0 and _rebuild_left <= 0.0 and _drones.size() < MAX_DRONES:
		if _stored_energy >= REBUILD_ENERGY and _spawn_drone(true):
			_stored_energy -= REBUILD_ENERGY
			_pending_rebuilds -= 1
			if _pending_rebuilds > 0:
				_rebuild_left = REBUILD_COOLDOWN


func _prune_drones() -> void:
	for i in range(_drones.size() - 1, -1, -1):
		if not is_instance_valid(_drones[i]):
			_drones.remove_at(i)


func _spawn_drone(p_rebuild: bool = false) -> bool:
	var script := load(DRONE_SCRIPT_PATH) as Script
	if script == null:
		return false
	var drone := script.new() as Ship
	if drone == null:
		return false
	var host: Node = null
	var tree := raft.get_tree()
	if tree != null:
		host = tree.current_scene
	if host == null:
		host = raft.get_parent()
	if host == null:
		drone.free()
		return false
	var owner_ship := raft.get_owner_ship()
	drone.faction = owner_ship.faction if owner_ship != null else BulletData.Factions.PLAYER
	var index := _drones.size()
	var angle := -PI * 0.5 + TAU * float(index) / float(MAX_DRONES)
	var spawn_pos := raft.global_position + Vector2.from_angle(angle) * SPAWN_RADIUS
	host.add_child(drone)
	drone.global_position = spawn_pos
	if drone.stats != null:
		drone.stats.died.connect(_on_drone_died.bind(drone))
	_drones.append(drone)
	AudioManager.play_sfx(&"drone_rebuild" if p_rebuild else &"drone_deploy", -14.0)
	return true


func _on_drone_died(_p_death_cause: Variant, p_drone: Node) -> void:
	_drones.erase(p_drone)
	_pending_rebuilds += 1
	if _rebuild_left <= 0.0:
		_rebuild_left = REBUILD_COOLDOWN


func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("无人机：%d/%d　储能：%.2f" % [_drones.size(), MAX_DRONES, _stored_energy])
	lines.append("待补充：%d　补充冷却：%.1f 秒" % [_pending_rebuilds, _rebuild_left])
	lines.append("首次放出 %.0f 能量/架；补充 %.0f 能量 + %.0f 秒冷却" % [DEPLOY_ENERGY, REBUILD_ENERGY, REBUILD_COOLDOWN])
	return lines


## 供测试读取
func get_drone_count() -> int:
	return _drones.size()


func get_stored_energy() -> float:
	return _stored_energy


func get_rebuild_left() -> float:
	return _rebuild_left


func get_pending_rebuilds() -> int:
	return _pending_rebuilds
