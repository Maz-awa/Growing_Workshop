extends Node2D
## 扎根领域：持续 duration 秒，每 0.5 秒尝试从范围内带有异常状态的每个敌人吸收 2 点生命并治疗玩家

const RADIUS: float = 90.0
const TICK_INTERVAL: float = 0.5
const DRAIN_PER_TICK: float = 2.0
const ENEMY_GROUP: StringName = &"entity_enemy"
const PLAYER_GROUP: StringName = &"entity_player"

var _duration: float = 0.0
var _tick_left: float = TICK_INTERVAL


func setup(p_position: Vector2, p_duration: float) -> void:
	global_position = p_position
	_duration = maxf(p_duration, 0.05)
	_tick_left = TICK_INTERVAL
	z_index = 1
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _duration <= 0.0:
		queue_free()
		return
	_duration -= delta
	if _duration <= 0.0:
		queue_free()
		return
	_tick_left -= delta
	while _tick_left <= 0.0:
		_tick_left += TICK_INTERVAL
		_drain_once()
	queue_redraw()


func _drain_once() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var total := 0.0
	for node in tree.get_nodes_in_group(ENEMY_GROUP):
		if not is_instance_valid(node) or not (node is Ship):
			continue
		var enemy := node as Ship
		if enemy.global_position.distance_to(global_position) > RADIUS:
			continue
		if enemy.status == null or not enemy.status.has_any_abnormal_status():
			continue
		if enemy.stats == null or not enemy.stats.is_alive():
			continue
		# 走常规真实伤害结算：会被凋亡/脆弱等增幅；替身无人机由自身的覆盖逻辑转移伤害
		total += enemy.take_true_damage(
			DRAIN_PER_TICK * RunBuffs.extra_outgoing_damage_multiplier()
		)
	if total <= 0.0:
		return
	var player := tree.get_first_node_in_group(PLAYER_GROUP) as Ship
	if player != null and player.stats != null and player.stats.is_alive():
		player.stats.hp = minf(player.stats.max_hp, player.stats.hp + total)


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS, Color(0.2, 0.95, 0.35, 0.08))
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 48, Color(0.35, 1.0, 0.45, 0.35), 1.5)
