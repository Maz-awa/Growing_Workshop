extends RaftState
## 定向护盾：接收弹药后按能量折算盾墙血量，在模块朝上方向生成一面能量盾牌
## 盾牌持续 10 秒，或抵挡到盾量耗尽为止
##
## 与「能量盾」的区别：
##   能量盾 = 直接给 ShipStats.shield 充能（优先消耗的护盾层）
##   定向护盾 = 生成独立的定向盾墙面板，只挡从盾面方向飞来的敌方子弹

## 每 1 点弹药能量折算的盾墙血量
const ENERGY_TO_SHIELD: float = 2.0
## 盾墙持续时间（秒）
const SHIELD_DURATION: float = 10.0
## 盾墙血量上限
const SHIELD_MAX_HP: float = 30.0
## 盾墙半宽（世界像素）
const SHIELD_HALF_LENGTH: float = 26.0
## 盾墙中心距离模块中心的偏移（世界像素，模块半格 8 + 约 14 的空隙）
const SHIELD_OFFSET: float = 22.0
## 盾墙面板脚本
const PANEL_SCRIPT_PATH: String = "res://_Project/raft/rafts/energy_wall_raft/energy_wall_panel.gd"

## 当前面板实例（失效后置空，下次收到弹药再生成）
var _panel: Node2D


func _init() -> void:
	state_name = &"energy_wall"


## 接收弹药：按能量折算盾量，不继续传递
func output(data: BulletData, _in_dir: int) -> void:
	if data == null or data.get_absorbed_energy() <= 0.0:
		return
	var gain := data.get_absorbed_energy() * ENERGY_TO_SHIELD
	if gain <= 0.0:
		return
	_ensure_panel()
	if _panel == null or not is_instance_valid(_panel):
		return
	_panel.call(&"add_shield", gain, SHIELD_DURATION, SHIELD_MAX_HP)


func physics_update(_delta: float) -> void:
	if _panel != null and not is_instance_valid(_panel):
		_panel = null


## 拿到（必要时新建）盾墙面板
func _ensure_panel() -> void:
	if _panel != null and is_instance_valid(_panel):
		return
	var script := load(PANEL_SCRIPT_PATH) as Script
	if script == null or raft == null:
		return
	var host: Node = null
	var tree := raft.get_tree()
	if tree != null:
		host = tree.current_scene
	if host == null:
		host = raft.get_parent()
	if host == null:
		return
	var panel := script.new() as Node2D
	if panel == null:
		return
	host.add_child(panel)
	panel.call(&"setup", raft, SHIELD_HALF_LENGTH, SHIELD_OFFSET)
	_panel = panel

## 悬停 tooltip 状态行
func get_status_lines() -> Array[String]:
	var lines: Array[String] = []
	lines.append("能量→盾量 ×%.1f　盾量上限 %.0f　持续 %.0f 秒" % [ENERGY_TO_SHIELD, SHIELD_MAX_HP, SHIELD_DURATION])
	if _panel != null and is_instance_valid(_panel) and _panel.has_method(&"get_hp"):
		lines.append("当前盾量：%.1f / %.0f" % [_panel.call(&"get_hp"), _panel.call(&"get_max_hp")])
	else:
		lines.append("当前盾量：未展开")
	return lines