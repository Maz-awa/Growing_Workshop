extends RaftState
## 反转：存储 3 枚弹药后一次性向左中右发射；
## 优先瞄准带有异常状态的敌人，锁定后不因异常状态消失而换目标；
## 子弹命中时，玩家护盾增加目标异常状态层数和的 0.5 倍。

const STORE_COUNT: int = 3
const SPREAD_DEGREE: float = 70.0
const LATERAL_OFFSET: float = 16.0

var _stored: Array[BulletData] = []
var _locked_target: Node2D = null
var _target_locked: bool = false


func _init() -> void:
	state_name = &"reverse"


func _on_enter() -> void:
	_stored.clear()
	_locked_target = null
	_target_locked = false
	if raft != null:
		raft.set_fixed_turret_target(null)


func _on_exit() -> void:
	if raft != null:
		raft.set_fixed_turret_target(null)


## 3 枚待发弹药装满后不再接收新弹药
func is_ammo_storage_full() -> bool:
	return _stored.size() >= STORE_COUNT


func output(data: BulletData, _in_dir: int) -> void:
	if data == null or _stored.size() >= STORE_COUNT:
		return
	var stored := data.duplicate(true) as BulletData
	# 反转发射的子弹碰撞判定半径 ×3
	stored.hitbox_scale = maxf(stored.hitbox_scale, 3.0)
	_stored.append(stored)


func _physics_update(_delta: float) -> void:
	if _stored.size() < STORE_COUNT:
		return
	if not _target_locked:
		_locked_target = _find_priority_target()
		if _locked_target == null:
			return
		_target_locked = true
		raft.set_fixed_turret_target(_locked_target)

	if not is_instance_valid(_locked_target) or not _locked_target.is_in_group(&"entity_enemy"):
		_target_locked = false
		_locked_target = null
		raft.set_fixed_turret_target(null)
		return

	var datas: Array[BulletData] = []
	for entry in _stored:
		datas.append(entry.duplicate(true) as BulletData)
	if not raft.fire_turret_volley(datas, SPREAD_DEGREE, LATERAL_OFFSET):
		return
	_stored.clear()
	_target_locked = false
	_locked_target = null
	raft.set_fixed_turret_target(null)


func _find_priority_target() -> Node2D:
	if raft == null or not is_instance_valid(raft):
		return null
	var tree := raft.get_tree()
	if tree == null:
		return null
	var best_abnormal: Node2D = null
	var best_abnormal_dist := INF
	var best_any: Node2D = null
	var best_any_dist := INF
	for node in tree.get_nodes_in_group(&"entity_enemy"):
		if not is_instance_valid(node) or not (node is Ship):
			continue
		var ship := node as Ship
		if ship.stats == null or not ship.stats.is_alive():
			continue
		var dist := raft.global_position.distance_squared_to(ship.global_position)
		if dist < best_any_dist:
			best_any_dist = dist
			best_any = ship
		if ship.status != null and ship.status.has_any_abnormal_status() and dist < best_abnormal_dist:
			best_abnormal_dist = dist
			best_abnormal = ship
	return best_abnormal if best_abnormal != null else best_any


## 由 Raft.on_bullet_hit() 在子弹命中时调用
func on_bullet_hit(p_target: Node2D) -> void:
	_grant_shield(p_target)


func _grant_shield(p_target: Node2D) -> void:
	var target := p_target as Ship
	if target == null or target.status == null:
		return
	var stacks := target.status.get_abnormal_stack_count()
	if stacks <= 0:
		return
	if raft == null or not is_instance_valid(raft):
		return
	var tree := raft.get_tree()
	if tree == null:
		return
	var player := tree.get_first_node_in_group(&"entity_player") as Ship
	if player == null or player.stats == null or not player.stats.is_alive():
		return
	player.stats.shield += float(stacks) * 0.5


func has_energy_storage() -> bool:
	return true


func get_status_lines() -> Array[String]:
	return [
		"存储弹药：%d / %d 枚　目标锁定：%s" % [
			_stored.size(), STORE_COUNT, "是" if _target_locked else "否"
		],
		"发射子弹碰撞判定半径：×3",
	]
