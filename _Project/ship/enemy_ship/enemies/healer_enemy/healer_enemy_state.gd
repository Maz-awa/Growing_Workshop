extends EnemyState
## 治疗型：停在远处，定时给附近受伤的敌人回血/回盾


const MOVE_SPEED: float = 65.0
const STOP_DISTANCE: float = 150.0
const HEAL_INTERVAL: float = 2.0
const HEAL_AMOUNT: float = 4.0
const HEAL_SHIELD: float = 3.0
const HEAL_RADIUS: float = 190.0

var _heal_timer: float


func _init() -> void:
	state_name = &"healer"


func _on_enter() -> void:
	_heal_timer = 1.2


func _physics_update(delta: float) -> void:
	var target_pos := enemy_ship.get_target_position()
	var to_target := target_pos - enemy_ship.global_position
	if to_target.length() > STOP_DISTANCE:
		enemy_ship.global_position += to_target.normalized() * MOVE_SPEED * delta

	_heal_timer -= delta
	if _heal_timer <= 0.0:
		_heal_timer = HEAL_INTERVAL
		_heal_allies()


## 给半径内其他敌人回血、回盾；自己不回（配置上治疗型本身比较脆）
func _heal_allies() -> void:
	for node in enemy_ship.get_tree().get_nodes_in_group(&"entity_enemy"):
		if node == enemy_ship or not is_instance_valid(node):
			continue
		var other := node as EnemyShip
		if other == null:
			continue
		if other.global_position.distance_to(enemy_ship.global_position) > HEAL_RADIUS:
			continue
		var stats := other.get_stats()
		if stats == null:
			continue
		var before_hp := stats.hp
		var before_shield := stats.shield
		stats.hp = minf(stats.hp + HEAL_AMOUNT, stats.max_hp)
		if stats.max_shield > 0.0:
			stats.shield = minf(stats.shield + HEAL_SHIELD, stats.max_shield)
		if stats.hp > before_hp or stats.shield > before_shield:
			_spawn_heal_text(other, stats.hp - before_hp, stats.shield - before_shield)
			AudioManager.play_sfx(&"healer_heal", -16.0)


## 敌方回血的绿色飘字
func _spawn_heal_text(p_target: EnemyShip, p_hp_gain: float, p_shield_gain: float) -> void:
	var label := Label.new()
	var parts: Array[String] = []
	if p_hp_gain > 0.0:
		parts.append("+%.1f" % p_hp_gain)
	if p_shield_gain > 0.0:
		parts.append("盾+%.1f" % p_shield_gain)
	label.text = " ".join(parts)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.55))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.95))
	label.add_theme_constant_override("outline_size", 4)
	label.position = p_target.global_position + Vector2(-20.0, -24.0)
	label.z_index = 60
	enemy_ship.get_parent().add_child(label)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 24.0, 0.7)
	tween.tween_property(label, "modulate:a", 0.0, 0.7)
	tween.chain().tween_callback(label.queue_free)
