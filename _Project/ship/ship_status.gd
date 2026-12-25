class_name ShipStatus
extends Node
## 挂在 Ship 下的持续状态组件：
## - 灼燃：每 0.5 秒造成固定伤害；每次伤害与层数消耗减半，总伤不变、持续时间翻倍
## - 凋亡：按层数提高目标受到的伤害；目标死亡时按层数造成范围伤害
## - 蔓生：被带 Growth 标签的子弹命中时，若附近有带蔓生的敌人则把蔓生转移过来并造成伤害，
##         否则按弹药能量叠加蔓生层数；持有者死亡时转移到最近的敌人
## - 脆弱：一段时间内受到的伤害提高 60%

const BURN_TICK_INTERVAL: float = 0.5
## 单次跳伤；原为 1.0，减半后配合“每跳只消耗半层”使每层总伤保持 1.0
const BURN_TICK_DAMAGE: float = 0.5
## 能量到灼燃层数的转化：1 点能量 = 1.5 层
const BURN_STACKS_PER_ENERGY: float = 1.5
## 每次跳伤消耗的层数（0.5 = 两跳才掉一层，持续时间翻倍）
const BURN_STACK_DECAY_PER_TICK: float = 0.5
const BURN_AURA_RADIUS: float = 100.0
const BURN_NEIGHBOR_DAMAGE_BONUS: float = 0.25

const VULNERABLE_DAMAGE_MULTIPLIER: float = 1.6

const APOPTOSIS_STACKS_PER_ENERGY: float = 0.5
const APOPTOSIS_DAMAGE_PER_STACK: float = 0.05
const APOPTOSIS_DEATH_RADIUS: float = 90.0
## 基础凋亡爆炸伤害：每层 1.0（额外奖励“凋亡增幅”可翻倍）
const APOPTOSIS_DEATH_DAMAGE_PER_STACK: float = 1.0

const GROWTH_STACKS_PER_ENERGY: float = 0.5
## 蔓生检测/转移范围（扩大后为 160 像素）
const GROWTH_TRANSFER_RADIUS: float = 160.0
## 蔓生伤害基础系数（额外奖励“蔓生增幅”再 +0.2）
const GROWTH_DAMAGE_COEFFICIENT: float = 0.3

## 状态图标：直接使用 Arts/buffs 下现成的图标
const ICON_TEXTURES: Array[Texture2D] = [
	preload("res://_Project/Arts/buffs/fire/1794060921546.png"),
	preload("res://_Project/Arts/buffs/apoptosis/1798028085572.png"),
	preload("res://_Project/Arts/buffs/growth/1798028255613.png"),
]
const ICON_SIZE: float = 14.0
const ICON_GAP: float = 2.0
## 图标行到血条上沿的距离；没有血条（玩家船）时用默认上方偏移
const ICON_BAR_GAP: float = 14.0
const PLAYER_ICON_OFFSET_Y: float = -40.0

var ship: Node2D = null
var burn_stacks: int = 0
var burn_timer: float = 0.0
var apoptosis_stacks: int = 0
var growth_stacks: int = 0
var vulnerable_time: float = 0.0
## 当前这一层已经消耗了多少（0~1）；每跳 +0.5，到 1 才真正减层
var _burn_decay_progress: float = 0.0

var _icon_row: Node2D
var _icon_sprites: Array[Sprite2D] = []


func _ready() -> void:
	_icon_row = Node2D.new()
	_icon_row.name = "StatusIconRow"
	# 不跟随船的旋转 / 缩放，但仍然是 ShipStatus 的子节点，船销毁时一起销毁
	_icon_row.top_level = true
	_icon_row.z_as_relative = false
	_icon_row.z_index = 100
	add_child(_icon_row)

	for texture in ICON_TEXTURES:
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.scale = TextureFit.calc_scale_max_side(texture.get_size(), ICON_SIZE)
		sprite.visible = false
		_icon_row.add_child(sprite)
		_icon_sprites.append(sprite)


func _physics_process(delta: float) -> void:
	_update_icons()
	if vulnerable_time > 0.0:
		vulnerable_time = maxf(vulnerable_time - delta, 0.0)
	if burn_stacks <= 0 or ship == null or not is_instance_valid(ship):
		return
	if not _ship_alive():
		return
	burn_timer += delta
	while burn_timer >= BURN_TICK_INTERVAL and burn_stacks > 0:
		burn_timer -= BURN_TICK_INTERVAL
		_tick_burn()
	if burn_stacks <= 0:
		burn_timer = 0.0
		_burn_decay_progress = 0.0


func apply_fire(p_energy: float) -> void:
	burn_stacks += _stacks_from_energy(p_energy, BURN_STACKS_PER_ENERGY)


func apply_apoptosis(p_energy: float) -> void:
	apoptosis_stacks += _stacks_from_energy(p_energy, APOPTOSIS_STACKS_PER_ENERGY)


## Growth 标签命中：附近有带蔓生的敌人则转移其蔓生并造成伤害，否则按能量叠层
func apply_growth(p_energy: float) -> void:
	var donor := _find_growth_donor()
	if donor != null:
		var donor_status := donor.get(&"status") as ShipStatus
		if donor_status != null and donor_status.growth_stacks > 0:
			var transferred := donor_status.growth_stacks
			donor_status.growth_stacks = 0
			growth_stacks += transferred
			var coefficient := GROWTH_DAMAGE_COEFFICIENT + RunBuffs.growth_damage_bonus()
			var damage := float(transferred) * maxf(p_energy, 0.0) * coefficient \
				* RunBuffs.extra_outgoing_damage_multiplier()
			if damage > 0.0 and ship != null and is_instance_valid(ship):
				var dmg := Damage.new()
				dmg.energy = damage
				dmg.armor_break = 0.0
				ship.call(&"take_damage", dmg)
			return
	growth_stacks += _stacks_from_energy(p_energy, GROWTH_STACKS_PER_ENERGY)


func apply_vulnerable(p_duration: float) -> void:
	vulnerable_time = maxf(vulnerable_time, maxf(p_duration, 0.0))


func get_damage_taken_multiplier() -> float:
	var bonus := float(apoptosis_stacks) * APOPTOSIS_DAMAGE_PER_STACK
	# 额外奖励“异常增伤”：敌人每有一种异常状态，多承受 30%
	if RunBuffs.status_damage_bonus_per_type() > 0.0 \
			and ship != null and is_instance_valid(ship) \
			and ship.is_in_group(&"entity_enemy"):
		bonus += RunBuffs.status_damage_bonus_per_type() * float(_abnormal_type_count())
	var multiplier := 1.0 + bonus
	if vulnerable_time > 0.0:
		multiplier *= VULNERABLE_DAMAGE_MULTIPLIER
	return multiplier


## 当前持有的异常状态“种类”数；同一种多层只算一种
func _abnormal_type_count() -> int:
	var count := 0
	if burn_stacks > 0:
		count += 1
	if apoptosis_stacks > 0:
		count += 1
	if growth_stacks > 0:
		count += 1
	if vulnerable_time > 0.0:
		count += 1
	return count


## 异常状态层数之和（灼燃 + 凋亡 + 蔓生）；反转与根的判定都读它
func get_abnormal_stack_count() -> int:
	return burn_stacks + apoptosis_stacks + growth_stacks


func has_any_abnormal_status() -> bool:
	return burn_stacks > 0 or apoptosis_stacks > 0 \
		or growth_stacks > 0 or vulnerable_time > 0.0


## 爆炎：立刻消耗全部灼燃层数，按剩余总伤害压缩成一次伤害结算
func detonate_burn() -> float:
	if ship == null or not is_instance_valid(ship) or burn_stacks <= 0:
		return 0.0
	var bonus := _burn_neighbor_bonus()
	# 每层总伤害 = 单跳伤害 / 每跳消耗层数；未消耗完的半层按剩余比例算
	var remaining_layers := maxf(float(burn_stacks) - _burn_decay_progress, 0.0)
	var damage := remaining_layers * (BURN_TICK_DAMAGE / BURN_STACK_DECAY_PER_TICK) \
		* (1.0 + bonus) * RunBuffs.burn_damage_multiplier() \
		* RunBuffs.extra_outgoing_damage_multiplier()
	burn_stacks = 0
	_burn_decay_progress = 0.0
	burn_timer = 0.0
	if damage > 0.0:
		ship.call(&"take_true_damage", damage)
	return damage


## 死亡时触发（由 Ship 连接 stats.died）
func on_ship_died(_death_cause: Variant = null) -> void:
	if ship == null or not is_instance_valid(ship):
		return
	_transfer_growth_on_death()
	if apoptosis_stacks <= 0:
		return
	var stacks := apoptosis_stacks
	apoptosis_stacks = 0
	var tree := get_tree()
	if tree == null:
		return
	var origin := ship.global_position
	var damage_amount := float(stacks) * APOPTOSIS_DEATH_DAMAGE_PER_STACK \
		* RunBuffs.apoptosis_explosion_multiplier() \
		* RunBuffs.extra_outgoing_damage_multiplier()
	for node in tree.get_nodes_in_group(&"entity_enemy"):
		if node == ship or not is_instance_valid(node) or not (node is Node2D):
			continue
		var other := node as Node2D
		if origin.distance_to(other.global_position) > APOPTOSIS_DEATH_RADIUS:
			continue
		var other_stats: Variant = other.get(&"stats")
		if other_stats != null and not other_stats.is_alive():
			continue
		var dmg := Damage.new()
		dmg.energy = damage_amount
		dmg.armor_break = 0.0
		other.call(&"take_damage", dmg)


## 蔓生持有者死亡：把层数转给最近的敌人（不限距离），没有其他敌人则消失
func _transfer_growth_on_death() -> void:
	if growth_stacks <= 0:
		return
	var target := _find_nearest_other_enemy()
	var stacks := growth_stacks
	growth_stacks = 0
	if target == null:
		return
	var target_status := target.get(&"status") as ShipStatus
	if target_status != null:
		target_status.growth_stacks += stacks


func _tick_burn() -> void:
	if ship == null or not is_instance_valid(ship):
		return
	var bonus := _burn_neighbor_bonus()
	var damage := BURN_TICK_DAMAGE * (1.0 + bonus) * RunBuffs.burn_damage_multiplier() \
		* RunBuffs.extra_outgoing_damage_multiplier()
	ship.call(&"take_true_damage", damage)
	_burn_decay_progress += BURN_STACK_DECAY_PER_TICK
	while _burn_decay_progress >= 1.0 and burn_stacks > 0:
		_burn_decay_progress -= 1.0
		burn_stacks -= 1
	if burn_stacks <= 0:
		_burn_decay_progress = 0.0


func _burn_neighbor_bonus() -> float:
	var bonus := 0.0
	if ship == null or not is_instance_valid(ship):
		return bonus
	var tree := get_tree()
	if tree == null:
		return bonus
	for node in tree.get_nodes_in_group(&"entity_enemy"):
		if node == ship or not is_instance_valid(node) or not (node is Node2D):
			continue
		var other := node as Node2D
		var other_status := other.get(&"status") as ShipStatus
		if other_status == null or other_status.burn_stacks <= 0:
			continue
		var distance := ship.global_position.distance_to(other.global_position)
		if distance > BURN_AURA_RADIUS:
			continue
		var proximity := 1.0 - clampf(distance / BURN_AURA_RADIUS, 0.0, 1.0)
		bonus += proximity * BURN_NEIGHBOR_DAMAGE_BONUS
	return bonus


## 最近的另一个敌人（死亡转移蔓生用，不限距离）
func _find_nearest_other_enemy() -> Node2D:
	if ship == null or not is_instance_valid(ship):
		return null
	var tree := get_tree()
	if tree == null:
		return null
	var best: Node2D = null
	var best_distance := INF
	for node in tree.get_nodes_in_group(&"entity_enemy"):
		if node == ship or not is_instance_valid(node) or not (node is Node2D):
			continue
		var other := node as Node2D
		var other_stats: Variant = other.get(&"stats")
		if other_stats != null and not other_stats.is_alive():
			continue
		var distance := ship.global_position.distance_to(other.global_position)
		if distance < best_distance:
			best_distance = distance
			best = other
	return best


func _find_growth_donor() -> Node2D:
	if ship == null or not is_instance_valid(ship):
		return null
	var tree := get_tree()
	if tree == null:
		return null
	var best: Node2D = null
	var best_distance := GROWTH_TRANSFER_RADIUS
	for node in tree.get_nodes_in_group(&"entity_enemy"):
		if node == ship or not is_instance_valid(node) or not (node is Node2D):
			continue
		var other := node as Node2D
		var other_status := other.get(&"status") as ShipStatus
		if other_status == null or other_status.growth_stacks <= 0:
			continue
		var distance := ship.global_position.distance_to(other.global_position)
		if distance <= best_distance:
			best_distance = distance
			best = other
	return best


func _ship_alive() -> bool:
	if ship == null or not is_instance_valid(ship):
		return false
	var ship_stats: Variant = ship.get(&"stats")
	return ship_stats != null and ship_stats.is_alive()


## 只显示当前有效的状态图标，并按顺时针固定顺序横排
func _update_icons() -> void:
	if _icon_row == null:
		return
	if ship == null or not is_instance_valid(ship):
		_icon_row.visible = false
		return

	var active: Array[Sprite2D] = []
	var active_flags: Array[bool] = [
		burn_stacks > 0,
		apoptosis_stacks > 0,
		growth_stacks > 0,
	]
	for i in _icon_sprites.size():
		if active_flags[i]:
			active.append(_icon_sprites[i])
		else:
			_icon_sprites[i].visible = false

	if active.is_empty():
		_icon_row.visible = false
		return

	_icon_row.visible = true
	_icon_row.global_position = _icon_row_position()
	var spacing := ICON_SIZE + ICON_GAP
	for i in active.size():
		var offset_x := (float(i) - float(active.size() - 1) * 0.5) * spacing
		active[i].position = Vector2(offset_x, 0.0)
		active[i].visible = true


## 有血条的敌人挂在血条上方；玩家船没有血条时挂在船体上方
func _icon_row_position() -> Vector2:
	var health_bar := ship.get_node_or_null("HealthBar") as Node2D
	if health_bar != null:
		return health_bar.global_position + Vector2(0.0, -ICON_BAR_GAP)
	return ship.global_position + Vector2(0.0, PLAYER_ICON_OFFSET_Y)


func _stacks_from_energy(p_energy: float, p_per_energy: float) -> int:
	return maxi(1, roundi(maxf(p_energy, 0.0) * p_per_energy))
