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
## 当前锁定的追踪目标（没有就是 null）
## 供子弹可视化层画「指向追踪目标的虚线」用，纯表现，不参与索敌逻辑
var homing_target: Ship = null


func _init() -> void:
	state_name = &"homing"
	
	
func _on_enter() -> void:
	_targets.clear()
	homing_target = null
	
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
	homing_target = null
	
	
func _physics_update(delta: float) -> void:
	var target := _find_nearest()
	homing_target = target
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
		
		
## 在范围内找最近一艘还活着、且这颗弹还没打过的敌船
## 排除已命中的目标，是为了防「同一段飞行里反复打同一个」：
## 追踪每帧把朝向拉向目标中心，若刚打过的目标仍被选中，
## 子弹会在它内部来回振荡出不来——命中了却不结算，也不改朝向，
## 弹射次数耗尽后仍然卡在那里，同屏累积几十颗就把扫掠开销压垮。
##
## 弹射成功时 Bullet._handle_ricochet() 会清空命中记录，
## 所以「弹出去之后再飞回来打同一个」是允许的（见那里的说明），
## 这里的过滤只作用于「还没弹出去」的那一段飞行
func _find_nearest() -> Ship:
	var nearest: Ship = null
	var nearest_distance := INF
	
	for ship in _targets:
		if not is_instance_valid(ship) or not ship.stats.is_alive():
			continue
		if bullet.has_hit(ship):
			continue
			
		var distance := bullet.global_position.distance_squared_to(ship.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = ship
			
	return nearest
