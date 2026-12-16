extends RaftState
## 禁咒立场：吸收能量蓄到门槛后，在模块位置展开一个领域，
## 领域内的小范围敌人 5 秒内无法攻击（对 BOSS 不生效），冷却 30 秒。
## 消耗不小：每次展开需要 5 点储能。不往外发送弹药（output 只收不发）。

## 一次展开需要的储能
const CHARGE_PER_ACTIVATION: float = 5.0
## 展开后的冷却时间（秒）
const COOLDOWN: float = 30.0
## 领域持续时间（秒）
const FIELD_DURATION: float = 5.0
## 领域半径（世界像素）
const FIELD_RADIUS: float = 70.0
## 领域脚本
const FIELD_SCRIPT_PATH: String = "res://_Project/bullet/actual/curse_field.gd"
## 敌人分组与 BOSS key
const ENEMY_GROUP: StringName = &"entity_enemy"
const BOSS_CONFIG_KEY: StringName = &"boss"

## 储存的能量
var _stored_energy: float = 0.0
## 冷却剩余时间
var _cooldown_left: float = 0.0
## 当前展开的领域
var _field: Node2D = null


func _init() -> void:
	state_name = &"curse_field"


func _on_enter() -> void:
	_stored_energy = 0.0
	_cooldown_left = 0.0
	if is_instance_valid(_field):
		_field.queue_free()
	_field = null


## 吸收：能量存进储能池，不往外发
func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	_stored_energy = minf(_stored_energy + maxf(data.energy, 0.0), 9999.0)


func _physics_update(delta: float) -> void:
	if raft == null or not is_instance_valid(raft):
		return
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	if _field != null and not is_instance_valid(_field):
		_field = null
	if _cooldown_left > 0.0 or _field != null:
		return
	if _stored_energy < CHARGE_PER_ACTIVATION:
		return
	if not _has_enemy_in_range():
		return
	if _activate():
		_stored_energy -= CHARGE_PER_ACTIVATION
		_cooldown_left = COOLDOWN


## 领域范围内是否有可被封锁的敌人（BOSS 不算，单独出现时不会白开领域）
func _has_enemy_in_range() -> bool:
	var tree := raft.get_tree()
	if tree == null:
		return false
	for node in tree.get_nodes_in_group(ENEMY_GROUP):
		if not is_instance_valid(node):
			continue
		var enemy := node as Node2D
		if enemy == null:
			continue
		var cfg: Variant = enemy.get(&"config")
		if cfg != null and cfg.key == BOSS_CONFIG_KEY:
			continue
		if raft.global_position.distance_to(enemy.global_position) <= FIELD_RADIUS:
			return true
	return false


func _activate() -> bool:
	var script := load(FIELD_SCRIPT_PATH) as Script
	if script == null:
		return false
	var field := script.new() as Node2D
	if field == null:
		return false
	var host: Node = null
	var tree := raft.get_tree()
	if tree != null:
		host = tree.current_scene
	if host == null:
		host = raft.get_parent()
	if host == null:
		field.free()
		return false
	host.add_child(field)
	field.global_position = raft.global_position
	field.call(&"setup", FIELD_RADIUS, FIELD_DURATION)
	_field = field
	AudioManager.play_sfx(&"xjimix2", -24.0)
	return true


func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("储能：%.2f / %.0f（满一次展开立即生效）" % [_stored_energy, CHARGE_PER_ACTIVATION])
	lines.append("冷却：%.1f / %.0f 秒　领域持续 %.1f 秒" % [_cooldown_left, COOLDOWN, FIELD_DURATION])
	lines.append("范围：%.0f 像素；领域内敌人无法攻击，BOSS 免疫" % FIELD_RADIUS)
	return lines


## 供测试读取
func get_stored_energy() -> float:
	return _stored_energy


func get_cooldown_left() -> float:
	return _cooldown_left


func get_field() -> Node2D:
	return _field
