extends RaftState
## 重炮：吸收进来的能量攒着，攒够一发就朝最近的敌人打出去
## 它是典型的「吸收型」模块——output() 里从不调用 _send()，数据到此终止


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
	# 打不出去有两类原因：没目标、或发射节拍还没到，两种都停下等下一帧
	while _pending_shots > 0:
		if not _fire_one():
			break
		_pending_shots -= 1
		
		
## 吸收：把能量攒起来，不做任何发送
## 所以这颗数据在这里就终止了，下游收不到，也不需要 res 之类的返回值
func output(data: BulletData, _in_dir: int) -> void:
	var energy := data.energy
	if energy <= 0.0:
		return
		
	_charge += energy
	while _charge >= CHARGE_PER_SHOT:
		_charge -= CHARGE_PER_SHOT
		_pending_shots += 1
		
		
## 朝最近的敌人打一发；打不出去时返回 false，剩下的发数留到下次
## 打不出去的两类原因：没有目标、发射节拍还没到。都要把发数留着，
## 否则弹药会因为「被节拍拦住」而凭空消失
func _fire_one() -> bool:
	var target := _find_nearest_enemy()
	if target == null:
		return false
		
	var origin := raft.global_position
	var data := CANNON_DATA.duplicate(true) as BulletData
	# 重炮由木筏直接发射，不走连接；方向朝向目标，所以不用出口方向
	return raft.launch_at(data, (target.global_position - origin).angle())
	
	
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