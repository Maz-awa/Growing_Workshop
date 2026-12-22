extends EnemyState
## 逐渐减速向玩家移动一段距离后停下，并定时发射子弹


const INIT_MOVE_SPEED: float = 400.0
const MOVE_DURATION: float = 1.0
## 靠近到离目标这么近就停，避免直接叠在玩家船上
const STOP_DISTANCE: float = 110.0

const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres")
## 相邻两发之间的角度偏移，度
const SPREAD_DEGREE: float = 5.0
## 一次攻击中各发相对瞄准方向的偏移序列
const SPREAD_OFFSETS: Array[float] = [ 0.0]
## 取瞄准点用的半径，只影响朝向，不影响落点
const AIM_RADIUS: float = 100.0

var elapsed: float = 0.0


func _init() -> void:
	state_name = &"basic"
	
	
## 状态实例复用，进入时把移动计时归零，否则第二次进场带着上次的进度
func _on_enter() -> void:
	elapsed = 0.0
	
	
## 前 MOVE_DURATION 秒朝目标减速靠近，之后停在原地；攻击由基类按配置冷却自动触发
## 接近速度用 lerpf 从 INIT_MOVE_SPEED 降到 0，是刻意的连续量，不要改成整数帧
func _physics_update(delta: float) -> void:
	var target_pos := enemy_ship.get_target_position()
	
	# 速度从 INIT_MOVE_SPEED 线性降到 0，持续 MOVE_DURATION 秒
	if elapsed < MOVE_DURATION and enemy_ship.global_position.distance_to(target_pos) > STOP_DISTANCE:
		var move_speed := lerpf(INIT_MOVE_SPEED, 0.0, elapsed / MOVE_DURATION)
		enemy_ship.global_position = enemy_ship.global_position.move_toward(
			target_pos, move_speed * delta
		)
		
	elapsed += delta
	
	
## 一次攻击：按 SPREAD_OFFSETS 朝目标打一轮
func _attack() -> void:
	_fire_spread(enemy_ship.get_target_position())
	
	
## 朝目标打一轮，每发按 SPREAD_DEGREE 的偏移序列偏转
func _fire_spread(p_target_pos: Vector2) -> void:
	var origin := enemy_ship.global_position
	var base_angle := (p_target_pos - origin).angle()
	
	for offset_degree in SPREAD_OFFSETS:
		var aim := origin + Vector2.from_angle(base_angle + deg_to_rad(offset_degree)) * AIM_RADIUS
		enemy_ship.fire_at(aim, BULLET_DATA)
