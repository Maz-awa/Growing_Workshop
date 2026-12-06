extends BulletState

## 追踪范围半径
const DETECT_RADIUS: float = 160.0
## 默认转向速度（弧度/秒）
## 这个值决定最小转弯半径，太小会**绕不进目标**：
## lerp_angle 每帧只收敛 θ × K × dt 的比例，等效角速度是 θ × K，
## 转弯半径 r = v / (θ × K)。取 v = 480（追踪弹速度）、θ = π（掉头最急），
##   K = 10 -> r ≈ 15.3 px，比小型敌人半径 14.4 px 还大，几何上永远追不上，只能环绕
##   K = 30 -> r ≈  5.1 px，远小于所有敌人半径（14.4 / 24 / 36），能收进去
## 上界注意：K × dt 必须 < 1，否则每帧修正超过整段角度差会来回摆。
## 30 × (1/60) = 0.5，仍有余量；不要再往 60 以上提，低帧率时会抖
const DEFAULT_TURN_RATE: float = 30.0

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
