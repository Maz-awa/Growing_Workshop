extends BulletState
## 追踪飞行
## 用一个圆形 Area2D 当追踪范围，只维护范围内的敌方船，每帧朝最近的那艘转向
## 范围内没有敌人时保持当前角度直线前进

## 追踪范围半径
const DETECT_RADIUS: float = 160.0
## 默认转向速度（弧度/秒）
const DEFAULT_TURN_RATE: float = 10.0

## 追踪范围检测器，进入状态时创建，离开时销毁
var _detect_area: Area2D
## 当前在范围内的敌方船
var _targets: Array[Ship] = []


func _init() -> void:
	state_name = &"homing"


func _on_enter() -> void:
	_targets.clear()

	if bullet == null:
		return

	_detect_area = Area2D.new()
	_detect_area.collision_layer = 0
	_detect_area.collision_mask = 1
	_detect_area.monitoring = true

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = DETECT_RADIUS
	shape.shape = circle
	_detect_area.add_child(shape)

	_detect_area.area_entered.connect(_on_detect_area_entered)
	_detect_area.area_exited.connect(_on_detect_area_exited)

	bullet.add_child(_detect_area)


func _on_exit() -> void:
	if _detect_area != null and is_instance_valid(_detect_area):
		_detect_area.queue_free()
		_detect_area = null

	_targets.clear()


func _physics_update(delta: float) -> void:
	var target := _find_nearest()
	if target != null:
		var desired := (target.global_position - bullet.global_position).angle()
		bullet.angle = lerp_angle(bullet.angle, desired, DEFAULT_TURN_RATE * delta)

	bullet.move_straight(delta)


func _on_detect_area_entered(p_area: Area2D) -> void:
	var ship := p_area as Ship
	if ship == null or bullet.data == null:
		return

	# 只关心不同阵营的船
	if ship.faction == bullet.data.faction:
		return

	if not _targets.has(ship):
		_targets.append(ship)


func _on_detect_area_exited(p_area: Area2D) -> void:
	var ship := p_area as Ship
	if ship != null:
		_targets.erase(ship)


## 在范围内找最近一艘还活着的敌船
func _find_nearest() -> Ship:
	var nearest: Ship = null
	var nearest_distance := INF

	for ship in _targets:
		if not is_instance_valid(ship) or not ship.stats.is_alive():
			continue

		var distance := bullet.global_position.distance_squared_to(ship.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = ship

	return nearest
