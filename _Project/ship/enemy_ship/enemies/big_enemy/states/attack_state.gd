extends EnemyState


const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/big_enemy/big_enemy_bullet_data.tres")
## 两轮之间的秒数
const ATTACK_INTERVAL: float = 1.6
## 每轮发射的子弹数量
const BULLET_COUNT: int = 32
## 环上取目标点用的半径，只影响朝向，不影响子弹落点
const RING_RADIUS: float = 100.0

var _timer: float = 0.0


func _init() -> void:
	state_name = &"attack"
	
	
## 进入立刻打一发再起计时：出场第一轮弹幕不等 2 秒，压迫感来自这里
func _on_enter() -> void:
	# 进入立刻打一发
	_fire_ring()
	_timer = ATTACK_INTERVAL
	
	
## 按 ATTACK_INTERVAL 循环打环形弹幕。本状态没有出口，进入后不会自己退出
func _physics_update(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
		
	_fire_ring()
	_timer = ATTACK_INTERVAL
	
	
## 以自身为圆心均匀打一圈，每颗子弹朝环上的一个点飞
func _fire_ring() -> void:
	if BULLET_COUNT <= 0:
		return
		
	var origin := enemy_ship.global_position
	var step := TAU / float(BULLET_COUNT)
	
	for index in BULLET_COUNT:
		var aim := origin + Vector2.RIGHT.rotated(step * index) * RING_RADIUS
		enemy_ship.fire_at(aim, BULLET_DATA)
