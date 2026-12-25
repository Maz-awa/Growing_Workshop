extends RaftState
## 禁咒立场：远程模块——吸收能量蓄到门槛后，自动锁定最近的敌人，
## 在该敌人位置展开领域（领域跟随目标移动），领域内的小范围敌人 5 秒内无法攻击
## （对 BOSS 不生效），冷却 30 秒。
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
## 当前禁言的目标敌人
var _target: Node2D = null


func _init() -> void:
	state_name = &"curse_field"


func _on_enter() -> void:
	_stored_energy = 0.0
	_cooldown_left = 0.0
	_target = null
	if is_instance_valid(_field):
		_field.queue_free()
	_field = null


## 时间加速器/半永动机：推进禁咒立场的展开冷却
func advance_cooldown(p_seconds: float) -> void:
	_cooldown_left = maxf(_cooldown_left - p_seconds, 0.0)


## 吸收：能量存进储能池，不往外发
func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	_stored_energy = minf(_stored_energy + maxf(data.get_absorbed_energy(), 0.0), 9999.0)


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
	var target := _find_nearest_enemy()
	if target == null:
		return
	if _activate(target):
		_stored_energy -= CHARGE_PER_ACTIVATION
		_cooldown_left = COOLDOWN * raft.module_cooldown_multiplier()


## 远程锁定：找最近的、可被禁言的敌人（BOSS 不算；不限距离）
func _find_nearest_enemy() -> Node2D:
	var tree := raft.get_tree()
	if tree == null:
		return null
	var nearest: Node2D = null
	var nearest_dist := INF
	for node in tree.get_nodes_in_group(ENEMY_GROUP):
		if not is_instance_valid(node):
			continue
		var enemy := node as Node2D
		if enemy == null:
			continue
		var cfg: Variant = enemy.get(&"config")
		if cfg != null and cfg.key == BOSS_CONFIG_KEY:
			continue
		var dist := raft.global_position.distance_to(enemy.global_position)
		if dist < nearest_dist:
			nearest_dist = dist
			nearest = enemy
	return nearest


func _activate(p_target: Node2D) -> bool:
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
	field.global_position = p_target.global_position
	field.call(&"setup", FIELD_RADIUS, FIELD_DURATION, p_target)
	_field = field
	_target = p_target
	AudioManager.play_sfx(&"curse_on", -8.0)
	return true


func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("储能：%.2f / %.0f（满一次展开立即生效）" % [_stored_energy, CHARGE_PER_ACTIVATION])
	lines.append("冷却：%.1f / %.0f 秒　领域持续 %.1f 秒" % [_cooldown_left, COOLDOWN, FIELD_DURATION])
	lines.append("远程锁定最近的敌人，领域半径 %.0f 像素并跟随目标；领域内敌人无法攻击，BOSS 免疫" % FIELD_RADIUS)
	var target_name := "无"
	if is_instance_valid(_target):
		var cfg: Variant = _target.get(&"config")
		target_name = str(cfg.key) if cfg != null else "敌人"
	lines.append("当前目标：%s" % target_name)
	return lines


## 供测试读取
func get_stored_energy() -> float:
	return _stored_energy


func get_cooldown_left() -> float:
	return _cooldown_left


func get_field() -> Node2D:
	return _field


func get_target() -> Node2D:
	return _target


## 充能上限：一次展开所需能量
func get_energy_capacity() -> float:
	return CHARGE_PER_ACTIVATION


## 供“第一类永动机”读取当前储能
func get_heirloom_energy() -> float:
	return _stored_energy


## 外部加能量（生物发电电池）
func add_heirloom_energy(p_amount: float) -> void:
	if p_amount <= 0.0:
		return
	_stored_energy = minf(_stored_energy + p_amount, 9999.0)
