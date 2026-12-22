extends EnemyState


const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/big_enemy/big_enemy_bullet_data.tres")
## 每轮发射的子弹数量（原 32，减半以降低弹幕峰值和性能压力）
const BULLET_COUNT: int = 16
## 环上取目标点用的半径，只影响朝向，不影响子弹落点
const RING_RADIUS: float = 100.0


func _init() -> void:
	state_name = &"attack"
	
	
## 本状态没有移动逻辑；环形弹幕由基类按配置冷却自动触发
func _physics_update(_delta: float) -> void:
	pass
	
	
## 一次攻击：以自身为圆心均匀打一圈
func _attack() -> void:
	_fire_ring()
	
	
## 以自身为圆心均匀打一圈，每颗子弹朝环上的一个点飞
func _fire_ring() -> void:
	if BULLET_COUNT <= 0:
		return
		
	var origin := enemy_ship.global_position
	var step := TAU / float(BULLET_COUNT)
	
	for index in BULLET_COUNT:
		var aim := origin + Vector2.RIGHT.rotated(step * index) * RING_RADIUS
		enemy_ship.fire_at(aim, BULLET_DATA)
