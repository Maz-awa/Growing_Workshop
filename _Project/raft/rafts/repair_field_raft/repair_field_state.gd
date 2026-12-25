extends RaftState
## 超级武器·再生力场：吸收弹药攒满一次后，瞬间为所属船只恢复一定生命并补满护盾。
## 与「定向护盾 / 能量盾」的区别：不生成面板、不按能量折算盾量，而是一次性的紧急补给。
## 血量/护盾已经全满时不会浪费这一次，攒着等受伤后再触发。

## 触发一次所需能量
const CHARGE_PER_SHOT: float = 12.0
## 每次恢复的生命值（不超过上限）
const HEAL_AMOUNT: float = 10.0
## 触发后的冷却（秒）：避免一次攒下多份时同一帧连放
const AFTER_COOLDOWN: float = 0.5

## 反馈飘字与光圈
const RING_SCRIPT_PATH: String = "res://_Project/bullet/actual/explosion_ring.gd"
const RING_RADIUS: float = 34.0
const RING_COLOR := Color(0.45, 1.0, 0.7)

var _charge: float = 0.0
var _pending_shots: int = 0
var _cooldown_left: float = 0.0


func _init() -> void:
	state_name = &"repair_field"


func _on_enter() -> void:
	_charge = 0.0
	_pending_shots = 0
	_cooldown_left = 0.0


func output(data: BulletData, _in_dir: int) -> void:
	if data == null or data.get_absorbed_energy() <= 0.0:
		return
	_charge += data.get_absorbed_energy()
	while _charge >= CHARGE_PER_SHOT:
		_charge -= CHARGE_PER_SHOT
		_pending_shots += 1


func _physics_update(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	while _pending_shots > 0 and _cooldown_left <= 0.0:
		if not _fire_one():
			break
		_pending_shots -= 1


func _fire_one() -> bool:
	if raft == null or not is_instance_valid(raft):
		return false
	if not raft.has_method(&"get_owner_ship"):
		return false
	var ship := raft.call(&"get_owner_ship") as Ship
	if ship == null or ship.stats == null or not ship.stats.is_alive():
		return false
	var stats := ship.stats
	var hp_full: bool = stats.hp >= stats.max_hp
	var shield_full: bool = stats.shield >= stats.max_shield
	if hp_full and shield_full:
		return false
	var before_hp := stats.hp
	var before_shield := stats.shield
	stats.hp = minf(stats.hp + HEAL_AMOUNT, stats.max_hp)
	stats.shield = stats.max_shield
	_spawn_feedback(ship, stats.hp - before_hp, stats.shield - before_shield)
	AudioManager.play_sfx(&"heal", -10.0, true)
	_cooldown_left = AFTER_COOLDOWN * raft.module_cooldown_multiplier()
	return true


func _spawn_feedback(p_ship: Ship, p_hp_gain: float, p_shield_gain: float) -> void:
	var host: Node = p_ship.get_tree().current_scene
	if host == null:
		host = p_ship.get_parent()
	if host == null:
		return

	var parts: Array[String] = []
	if p_hp_gain > 0.0:
		parts.append("生命 +%.0f" % p_hp_gain)
	if p_shield_gain > 0.0:
		parts.append("盾已补满")
	if not parts.is_empty():
		var label := Label.new()
		label.text = " ".join(parts)
		label.add_theme_font_size_override("font_size", 14)
		label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.7))
		label.add_theme_color_override("font_outline_color", Color(0.04, 0.08, 0.06, 0.95))
		label.add_theme_constant_override("outline_size", 5)
		label.position = p_ship.global_position + Vector2(-34.0, -34.0)
		label.z_index = 60
		host.add_child(label)
		var tween := label.create_tween()
		tween.set_parallel(true)
		tween.tween_property(label, "position:y", label.position.y - 26.0, 0.8)
		tween.tween_property(label, "modulate:a", 0.0, 0.8)
		tween.chain().tween_callback(label.queue_free)

	var ring_script := load(RING_SCRIPT_PATH) as Script
	if ring_script == null:
		return
	var ring := ring_script.new() as Node2D
	if ring == null:
		return
	host.add_child(ring)
	ring.global_position = p_ship.global_position
	ring.call(&"setup", RING_RADIUS, RING_COLOR)


## 供测试读取
func get_pending_shots() -> int:
	return _pending_shots


func get_charge() -> float:
	return _charge

## 悬停 tooltip 状态行
func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("储能：%.2f / %.0f　冷却：%.1f 秒" % [_charge, CHARGE_PER_SHOT, _cooldown_left])
	lines.append("触发：恢复生命 %.0f 并补满护盾" % HEAL_AMOUNT)
	return lines

## 时间加速器/半永动机：推进再生力场的触发冷却
func advance_cooldown(p_seconds: float) -> void:
	_cooldown_left = maxf(_cooldown_left - p_seconds, 0.0)


## 充能上限：一次修复所需能量
func get_energy_capacity() -> float:
	return CHARGE_PER_SHOT


## 供“第一类永动机”读取当前储能
func get_heirloom_energy() -> float:
	# 当前余量 + 已攒好待发的发数都算模块拥有的储能
	return _charge + float(_pending_shots) * CHARGE_PER_SHOT


## 外部加能量（生物发电电池）：按本模块的充能门槛折算成待发数
func add_heirloom_energy(p_amount: float) -> void:
	if p_amount <= 0.0:
		return
	_charge += p_amount
	while _charge >= CHARGE_PER_SHOT:
		_charge -= CHARGE_PER_SHOT
		_pending_shots += 1
