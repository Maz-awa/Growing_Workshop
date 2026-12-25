extends RaftState
## 超级武器·火雨覆盖炮：攒够能量后，围绕最近敌人的位置，在 1.6 秒内连续打出 16 发落地炮弹，
## 每发落点在该敌人周围半径 120 内随机，落地爆炸造成范围伤害（连续火力覆盖）。
## 炮弹不经 BulletManager，这里直接按同样的 1.5 倍散射加成与增益伤害倍率算好伤害再交给 barrage_shell.gd。

## 触发一次所需能量
const CHARGE_PER_SHOT: float = 10.0
## 一轮覆盖的炮弹数
const SALVO_SIZE: int = 16
## 一轮覆盖持续多久（秒）
const SALVO_DURATION: float = 1.6
## 落点散布范围（半径，世界像素）
const SALVO_SPREAD_RADIUS: float = 120.0
## 单发炮弹的能量 / 破甲（之后还会乘 1.5 散射加成与增益倍率）
const SHELL_ENERGY: float = 2.0
const SHELL_ARMOR_BREAK: float = 1.0
## 单发落地爆炸的范围半径
const SHELL_SPLASH_RADIUS: float = 30.0
## 炮弹飞行速度
const SHELL_SPEED: float = 260.0
## 炮弹脚本与颜色
const SHELL_SCRIPT_PATH: String = "res://_Project/bullet/actual/barrage_shell.gd"
const SHELL_COLOR := Color(1.0, 0.62, 0.2)
## 与 BulletManager.SCATTER_DAMAGE_BONUS 一致
const SCATTER_DAMAGE_BONUS: float = 1.5
## 一轮结束后到下次可触发的冷却（秒）
const AFTER_COOLDOWN: float = 0.5

var _charge: float = 0.0
var _pending_shots: int = 0
var _cooldown_left: float = 0.0
var _salvo_active: bool = false
var _salvo_spawned: int = 0
var _salvo_timer: float = 0.0
var _salvo_target: Vector2 = Vector2.ZERO
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	state_name = &"barrage"
	_rng.seed = 20261216


func _on_enter() -> void:
	_charge = 0.0
	_pending_shots = 0
	_cooldown_left = 0.0
	_salvo_active = false
	_salvo_spawned = 0
	_salvo_timer = 0.0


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

	if _salvo_active:
		if _get_target_position() == null:
			# 敌人已全灭：停止继续投放，已飞出的炮弹交给清弹逻辑处理
			_salvo_active = false
			_salvo_spawned = SALVO_SIZE
			_cooldown_left = AFTER_COOLDOWN * raft.module_cooldown_multiplier()
			return
		_salvo_timer += delta
		var progress := clampf(_salvo_timer / SALVO_DURATION, 0.0, 1.0)
		var want := mini(SALVO_SIZE, int(floor(progress * float(SALVO_SIZE))) + 1)
		while _salvo_spawned < want:
			_spawn_shell()
			_salvo_spawned += 1
		if _salvo_timer >= SALVO_DURATION:
			while _salvo_spawned < SALVO_SIZE:
				_spawn_shell()
				_salvo_spawned += 1
			_salvo_active = false
			_cooldown_left = AFTER_COOLDOWN * raft.module_cooldown_multiplier()
		return

	if _pending_shots > 0 and _cooldown_left <= 0.0:
		var target: Variant = _get_target_position()
		if target == null:
			return
		_salvo_target = target
		_salvo_active = true
		_salvo_spawned = 0
		_salvo_timer = 0.0
		_pending_shots -= 1


func _get_target_position() -> Variant:
	if raft == null or not is_instance_valid(raft):
		return null
	var tree := raft.get_tree()
	if tree == null:
		return null
	var best: Node2D = null
	var best_dist := INF
	for node in tree.get_nodes_in_group(&"entity_enemy"):
		if not is_instance_valid(node):
			continue
		if not (node is Node2D):
			continue
		var candidate := node as Node2D
		var dist := raft.global_position.distance_squared_to(candidate.global_position)
		if dist < best_dist:
			best_dist = dist
			best = candidate
	if best == null:
		return null
	return best.global_position


func _spawn_shell() -> void:
	if raft == null or not is_instance_valid(raft):
		return
	var tree := raft.get_tree()
	if tree == null:
		return
	var host := tree.current_scene
	if host == null:
		host = raft.get_parent()
	if host == null:
		return
	var shell_script := load(SHELL_SCRIPT_PATH) as Script
	if shell_script == null:
		return
	var shell := shell_script.new() as Node2D
	if shell == null:
		return
	var angle := _rng.randf() * TAU
	var radius := sqrt(_rng.randf()) * SALVO_SPREAD_RADIUS
	var land := _salvo_target + Vector2.from_angle(angle) * radius
	var dir := land - raft.global_position
	if dir.length() < 0.01:
		dir = Vector2.UP
	var start := raft.global_position + dir.normalized() * 8.0
	var faction: int = int(BulletData.Factions.PLAYER)
	if raft.has_method(&"get_owner_ship"):
		var ship := raft.call(&"get_owner_ship") as Ship
		if ship != null:
			faction = int(ship.faction)
	var energy := SHELL_ENERGY * SCATTER_DAMAGE_BONUS * RunBuffs.damage_multiplier() * raft.module_damage_multiplier()
	var armor := SHELL_ARMOR_BREAK * SCATTER_DAMAGE_BONUS
	host.add_child(shell)
	shell.call(&"setup", start, land, energy, armor, SHELL_SPLASH_RADIUS, faction, SHELL_SPEED, SHELL_COLOR)


## 供测试读取
func get_pending_shots() -> int:
	return _pending_shots


func is_salvo_active() -> bool:
	return _salvo_active


func get_salvo_spawned() -> int:
	return _salvo_spawned


func get_salvo_target() -> Vector2:
	return _salvo_target

## 悬停 tooltip 状态行
func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("储能：%.2f / %.0f　冷却：%.1f 秒" % [_charge, CHARGE_PER_SHOT, _cooldown_left])
	lines.append("齐射：%d 发 / %.1f 秒，散布 %.0f，落地半径 %.0f" % [SALVO_SIZE, SALVO_DURATION, SALVO_SPREAD_RADIUS, SHELL_SPLASH_RADIUS])
	return lines

## 充能上限：一轮火雨所需能量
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
