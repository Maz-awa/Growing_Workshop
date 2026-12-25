extends Ship
## 替身无人机：充能模块召唤的敌方单位。
## - 自动靠近最近的敌方单位（不会攻击）
## - 受到伤害时把伤害转给最近的敌方单位
## - 存在 15 秒后消失

const LIFETIME: float = 15.0
const MOVE_SPEED: float = 90.0
const ENEMY_GROUP: StringName = &"entity_enemy"
const SPRITE_PATH: String = "res://_Project/Arts/enemies/small_enemy.png"

var _life: float = LIFETIME


func _create_stats() -> ShipStats:
	var s := ShipStats.new()
	# 替身本体不应因任何绕过 take_damage 的直接数值伤害提前消失
	s.max_hp = 9999.0
	s.hp = 9999.0
	s.max_shield = 0.0
	s.shield = 0.0
	return s


func _on_ready() -> void:
	add_to_group(ENEMY_GROUP)
	z_index = 8
	var texture := load(SPRITE_PATH) as Texture2D
	if texture != null:
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.scale = TextureFit.calc_scale_max_side(texture.get_size(), 20.0)
		add_child(sprite)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 8.0
	shape.shape = circle
	add_child(shape)


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	var target := _find_nearest_other_enemy()
	if target == null:
		return
	if global_position.distance_to(target.global_position) > 24.0:
		global_position = global_position.move_toward(target.global_position, MOVE_SPEED * delta)


func _find_nearest_other_enemy() -> Node2D:
	var tree := get_tree()
	if tree == null:
		return null
	var best: Node2D = null
	var best_distance := INF
	for node in tree.get_nodes_in_group(ENEMY_GROUP):
		if node == self or not is_instance_valid(node) or not (node is Node2D):
			continue
		if node.has_method(&"is_decoy"):
			continue
		var other := node as Node2D
		var other_stats: Variant = other.get(&"stats")
		if other_stats != null and not other_stats.is_alive():
			continue
		var distance := global_position.distance_squared_to(other.global_position)
		if distance < best_distance:
			best_distance = distance
			best = other
	return best


func is_decoy() -> bool:
	return true


## 受到伤害时转移给最近的敌方单位；自身不扣血
func take_damage(damage: Damage) -> float:
	var target := _find_nearest_other_enemy()
	if target == null:
		return 0.0
	return float(target.call(&"take_damage", damage))


func take_true_damage(p_energy: float) -> float:
	var target := _find_nearest_other_enemy()
	if target == null:
		return 0.0
	return float(target.call(&"take_true_damage", p_energy))
