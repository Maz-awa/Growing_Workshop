extends BulletState
## 近防炮拦截弹：直线飞行，主动扫描场上其他阵营的子弹并撞毁它们。
## 自身不参与任何伤害判定（BulletData.intercept_only = true → _can_interact_with 恒 false），
## 因此不会打中敌人/玩家/墙，只负责拦截。

## 拦截判定半径（世界像素）
const INTERCEPT_RADIUS: float = 10.0
## 拦截弹存在时长（秒）：飞不到目标就自动消失
const LIFETIME: float = 0.8

var _age: float = 0.0


func _init() -> void:
	state_name = &"intercept"


func _on_enter() -> void:
	_age = 0.0


func _physics_update(delta: float) -> void:
	if bullet == null or not is_instance_valid(bullet):
		return
	_age += delta
	if _age >= LIFETIME:
		bullet.die()
		return

	var start := bullet.global_position
	bullet.move_straight(delta)
	if not is_instance_valid(bullet):
		return
	var end := bullet.global_position

	var tree := bullet.get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(&"world_bullet"):
		if node == bullet or not is_instance_valid(node):
			continue
		var target := node as Bullet
		if target == null or target.data == null:
			continue
		# 只拦截敌对阵营的子弹
		if int(target.data.faction) == int(bullet.data.faction):
			continue
		var point := target.global_position
		if _distance_to_segment(point, start, end) <= INTERCEPT_RADIUS:
			target.die()
			bullet.die()
			return


## 点 p 到线段 ab 的最近距离
static func _distance_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var length_sq := ab.length_squared()
	if length_sq <= 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / length_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)
