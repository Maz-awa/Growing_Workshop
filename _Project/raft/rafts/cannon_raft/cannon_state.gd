extends RaftState
## 重炮：吸收从下方进入的子弹，按它的能量伤害累积充能
## 每凑够 CHARGE_PER_SHOT 点就瞄准最近的敌人打一发重炮
## 溢出的能量留在 _charge 里，算进下一轮


## 一发重炮需要多少点能量充能
const CHARGE_PER_SHOT: float = 5.0
## 重炮子弹模板
const CANNON_DATA: BulletData = preload("res://_Project/raft/rafts/cannon_raft/cannon_bullet_data.tres")
## 敌人的分组名
const ENEMY_GROUP: StringName = &"entity_enemy"

## 攒着还没花掉的能量
var _charge: float = 0.0
## 已经攒够但还没打出去的发数
var _pending_shots: int = 0


func _init() -> void:
	state_name = &"cannon"


func _on_enter() -> void:
	_charge = 0.0
	_pending_shots = 0


func _physics_update(_delta: float) -> void:
	# 每帧把攒下的发数打出去，没目标就留着
	while _pending_shots > 0:
		if not _fire_one():
			break
		_pending_shots -= 1


func handle_bullet(data: BulletData, res: BulletCenterResult, in_dir: int, _p_sprite: BulletSprite) -> void:
	if in_dir != Direction.DOWN:
		return

	# 吸收这颗子弹，不走默认出弹
	res.is_passable = false

	var energy := data.get_damage().energy
	if energy <= 0.0:
		return

	_charge += energy
	while _charge >= CHARGE_PER_SHOT:
		_charge -= CHARGE_PER_SHOT
		_pending_shots += 1


## 朝最近的敌人打一发；没有目标时返回 false，剩下的发数留到下次
func _fire_one() -> bool:
	var target := _find_nearest_enemy()
	if target == null:
		return false

	var origin := raft.global_position
	var data := CANNON_DATA.duplicate(true) as BulletData
	raft.request_launch(data, (target.global_position - origin).angle(), origin)
	return true


## 找场上最近的敌人，没有就返回空
func _find_nearest_enemy() -> Node2D:
	var tree := raft.get_tree()
	if tree == null:
		return null

	var nearest: Node2D = null
	var nearest_distance := INF

	for node in tree.get_nodes_in_group(ENEMY_GROUP):
		var enemy := node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue

		var distance := raft.global_position.distance_squared_to(enemy.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = enemy

	return nearest
