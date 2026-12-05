extends BulletState
## 追踪飞行：每帧朝最近的敌方 Ship 转向，然后照常直线推进

const TARGET_GROUP := &"entity_ship"


func _init() -> void:
	state_name = &"homing"


func _physics_update(delta: float) -> void:
	var target := _find_target()
	if target != null:
		var turn_rate := 0.0
		if bullet.data != null and bullet.data.bullet_type != null:
			turn_rate = bullet.data.bullet_type.homing_turn_rate

		if turn_rate > 0.0:
			var desired := (target.global_position - bullet.global_position).angle()
			bullet.angle = lerp_angle(bullet.angle, desired, turn_rate * delta)

	bullet.move_straight(delta)


## 找最近的、不同阵营且还活着的 Ship
func _find_target() -> Ship:
	var nearest: Ship = null
	var nearest_distance := INF

	for node in bullet.get_tree().get_nodes_in_group(TARGET_GROUP):
		var ship := node as Ship
		if ship == null or not is_instance_valid(ship):
			continue
		if not ship.stats.is_alive():
			continue
		if ship.faction == bullet.data.faction:
			continue

		var distance := bullet.global_position.distance_squared_to(ship.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = ship

	return nearest
