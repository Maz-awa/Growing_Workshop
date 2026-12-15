extends EnemyState
## 盾卫：移动缓慢、不主动攻击，身边带一面朝玩家的定向盾牌（由 enemy_shield_panel.gd 负责）
## 行为：永远倾向于挡在「队友最多」的位置——找到队友最密集的簇，
## 站到簇中心朝向玩家的一侧，盾牌朝玩家（盾面由面板每帧跟随目标位置旋转）

## 移动速度（世界像素/秒），比普通敌人慢很多
const MOVE_SPEED: float = 26.0
## 统计队友簇的半径
const CLUSTER_RADIUS: float = 140.0
## 挡在簇中心与玩家之间时，离簇中心的距离
const STAND_OFFSET: float = 46.0
## 没有队友时，站在玩家正前方（背对玩家方向）多远
const NO_ALLY_STANDOFF: float = 96.0
## 到达目标点后停下（避免在目标点附近抖动）
const STOP_DISTANCE: float = 8.0
## 与战斗区边界保持的距离
const EDGE_MARGIN: float = 40.0
## 盾牌脚本路径
const PANEL_SCRIPT_PATH: String = "res://_Project/ship/enemy_ship/enemies/shield_enemy/enemy_shield_panel.gd"

var _panel: Node2D


func _init() -> void:
	state_name = &"shield"


func _on_enter() -> void:
	_ensure_panel()


func _physics_update(delta: float) -> void:
	if enemy_ship == null or not is_instance_valid(enemy_ship):
		return
	var target_pos := enemy_ship.get_target_position()
	_ensure_panel()
	if _panel != null and is_instance_valid(_panel):
		_panel.call(&"set_target_position", target_pos)
	var goal := _pick_goal(target_pos)
	_move_toward(goal, delta)


func _ensure_panel() -> void:
	if _panel != null and is_instance_valid(_panel):
		return
	if enemy_ship == null or not is_instance_valid(enemy_ship):
		return
	var tree := enemy_ship.get_tree()
	if tree == null:
		return
	var host: Node = tree.current_scene
	if host == null:
		host = enemy_ship.get_parent()
	if host == null:
		return
	var panel_script := load(PANEL_SCRIPT_PATH) as Script
	if panel_script == null:
		return
	_panel = panel_script.new() as Node2D
	if _panel == null:
		return
	host.add_child(_panel)
	_panel.call(&"setup", enemy_ship, enemy_ship.get_target_position())


## 选出该站的位置：离玩家最远的那一侧不算，永远是「挡在队友最多的位置」——
## 找队友最密集的簇（簇半径 CLUSTER_RADIUS），站到簇中心朝玩家方向的 STAND_OFFSET 处；
## 没有队友时站在玩家正前方 NO_ALLY_STANDOFF 处
func _pick_goal(p_target: Vector2) -> Vector2:
	var allies: Array[EnemyShip] = []
	var tree := enemy_ship.get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group(&"entity_enemy"):
			if node is EnemyShip and node != enemy_ship and is_instance_valid(node):
				if not node.is_queued_for_deletion():
					allies.append(node as EnemyShip)
	if allies.is_empty():
		var dir := enemy_ship.global_position - p_target
		if dir.length_squared() < 0.0001:
			dir = Vector2.DOWN
		return p_target + dir.normalized() * NO_ALLY_STANDOFF

	var best_center: Vector2 = allies[0].global_position
	var best_count: int = -1
	for anchor in allies:
		var center := Vector2.ZERO
		var count: int = 0
		for other in allies:
			if anchor.global_position.distance_to(other.global_position) <= CLUSTER_RADIUS:
				center += other.global_position
				count += 1
		if count > best_count:
			best_count = count
			best_center = center / float(count)

	var to_player := p_target - best_center
	if to_player.length_squared() < 0.0001:
		to_player = Vector2.DOWN
	return best_center + to_player.normalized() * STAND_OFFSET


func _move_toward(p_goal: Vector2, delta: float) -> void:
	var to_goal := p_goal - enemy_ship.global_position
	if to_goal.length() > STOP_DISTANCE:
		enemy_ship.global_position += to_goal.normalized() * MOVE_SPEED * delta
	var bounds: Rect2 = enemy_ship.extra_data.get(&"play_bounds", Rect2())
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		var inner := bounds.grow(-EDGE_MARGIN)
		if inner.size.x > 0.0 and inner.size.y > 0.0:
			enemy_ship.global_position = enemy_ship.global_position.clamp(inner.position, inner.end)
