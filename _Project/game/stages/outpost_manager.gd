class_name OutpostManager
extends Node2D
## 地图据点：固定在世界坐标上的可交互设施。
## 靠近后按 E，由航行场景打开组装叠加层（不切场景，整棵场景树暂停）。
## 每个据点有稳定的 id；它的商店状态存在 `RunData.outpost_shops[id]`，
## 与波次商店、其他据点完全独立。
##
## 本节点只负责「画据点 + 判定最近据点 + 显示提示 + 转发交互」，
## 真正的组装流程与商店隔离不在这里。

## 交互半径（像素）。船的中心进入这个范围就显示提示。
const INTERACT_RADIUS: float = 82.0
## 交互键。航行阶段 Q/E 没有其它用途（E 只在组装里旋转模块）。
const INTERACT_KEY: Key = KEY_E
## 据点图标的本体半径
const CORE_RADIUS: float = 16.0
const RING_RADIUS: float = 27.0
## 据点名字标签的宽高，用于把文字居中到据点下方
const NAME_LABEL_SIZE := Vector2(140.0, 20.0)
const NAME_LABEL_OFFSET := Vector2(-70.0, 30.0)

## 地图据点表。id 会写进存档，改名可以，**不要改 id**。
## 位置是航行世界坐标（地图 120×80 格 = 1920×1280 像素，中心为原点）。
const OUTPOSTS: Array[Dictionary] = [
	{
		"id": "outpost_dawn",
		"name": "曙光哨站",
		"position": Vector2(300.0, 0.0),
		"color": Color(0.96, 0.72, 0.36),
	},
	{
		"id": "outpost_north",
		"name": "北境哨站",
		"position": Vector2(0.0, -330.0),
		"color": Color(0.45, 0.78, 1.0),
	},
	{
		"id": "outpost_south",
		"name": "南境哨站",
		"position": Vector2(0.0, 330.0),
		"color": Color(0.55, 0.92, 0.62),
	},
	{
		"id": "outpost_far",
		"name": "远星哨站",
		"position": Vector2(-540.0, 0.0),
		"color": Color(0.86, 0.58, 1.0),
	},
]

var _player: PlayerShip = null
var _voyage: Node = null
var _time: float = 0.0
var _nearest_index: int = -1
var _can_interact_now: bool = false
var _prev_e_down: bool = false
var _prompt_label: Label = null
var _name_labels: Array[Label] = []


## 按 id 取据点定义；id 不存在返回空字典。
static func get_outpost(p_id: String) -> Dictionary:
	for outpost in OUTPOSTS:
		if String(outpost["id"]) == p_id:
			return outpost
	return {}


static func get_outpost_name(p_id: String) -> String:
	var outpost := get_outpost(p_id)
	if outpost.is_empty():
		return p_id
	return String(outpost["name"])


func setup(p_player: PlayerShip, p_voyage: Node) -> void:
	_player = p_player
	_voyage = p_voyage
	z_index = 35
	_build_name_labels()
	_build_prompt()
	queue_redraw()


func _build_name_labels() -> void:
	for label in _name_labels:
		if label != null and is_instance_valid(label):
			label.queue_free()
	_name_labels.clear()
	for outpost in OUTPOSTS:
		var outpost_position: Vector2 = outpost["position"]
		var outpost_color: Color = outpost["color"]
		var label := Label.new()
		label.text = String(outpost["name"])
		label.position = outpost_position + NAME_LABEL_OFFSET
		label.size = NAME_LABEL_SIZE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", outpost_color.lightened(0.35))
		label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
		label.add_theme_constant_override("outline_size", 4)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
		_name_labels.append(label)


## 提示挂在航行 UI 层上，靠近据点时显示在屏幕下方
func _build_prompt() -> void:
	if _prompt_label != null and is_instance_valid(_prompt_label):
		return
	var parent := get_parent()
	if parent == null:
		return
	var ui_layer := parent.get_node_or_null(^"UILayer") as CanvasLayer
	if ui_layer == null:
		return

	var holder := CenterContainer.new()
	holder.name = "OutpostPromptRoot"
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 放在屏幕中心偏下，与下方的波间准备面板错开
	holder.offset_top = 110.0
	holder.offset_bottom = 110.0
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(holder)

	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 18)
	_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.76, 1.0))
	_prompt_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	_prompt_label.add_theme_constant_override("outline_size", 6)
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_label.visible = false
	holder.add_child(_prompt_label)


func _physics_process(delta: float) -> void:
	_time += delta
	var e_down := Input.is_physical_key_pressed(INTERACT_KEY)

	_nearest_index = _find_nearest_index()
	_can_interact_now = _nearest_index >= 0 and _can_use_outpost()
	_update_prompt()
	queue_redraw()

	if _can_interact_now and e_down and not _prev_e_down:
		_try_enter_nearest()
	_prev_e_down = e_down


func _find_nearest_index() -> int:
	if _player == null or not is_instance_valid(_player):
		return -1
	var player_position := _player.global_position
	var best_index := -1
	var best_distance := INTERACT_RADIUS
	for i in OUTPOSTS.size():
		var outpost_position: Vector2 = OUTPOSTS[i]["position"]
		var distance := player_position.distance_to(outpost_position)
		if distance <= best_distance:
			best_distance = distance
			best_index = i
	return best_index


## 是否允许进入据点。航行场景是最终裁定：胜利画面、增益选择、教程对话期间都不开。
func _can_use_outpost() -> bool:
	if _voyage == null or not is_instance_valid(_voyage):
		return false
	if not _voyage.has_method(&"can_enter_outpost"):
		return true
	return bool(_voyage.call(&"can_enter_outpost"))


func _update_prompt() -> void:
	if _prompt_label == null or not is_instance_valid(_prompt_label):
		return
	if not _can_interact_now or _nearest_index < 0:
		_prompt_label.visible = false
		return
	var outpost: Dictionary = OUTPOSTS[_nearest_index]
	_prompt_label.text = "按 E 进入「%s」组装　·　该据点商店独立" % String(outpost["name"])
	_prompt_label.visible = true


func _try_enter_nearest() -> void:
	if _nearest_index < 0:
		return
	if _voyage == null or not is_instance_valid(_voyage):
		return
	if not _voyage.has_method(&"request_enter_outpost"):
		return
	var outpost: Dictionary = OUTPOSTS[_nearest_index]
	_voyage.call(&"request_enter_outpost", String(outpost["id"]))


## 据点本体的自绘：外圈刻度、六边形站体、中心灯与靠近高亮
func _draw() -> void:
	for i in OUTPOSTS.size():
		var outpost: Dictionary = OUTPOSTS[i]
		var outpost_position: Vector2 = outpost["position"]
		var color: Color = outpost["color"]
		var is_near := i == _nearest_index and _can_interact_now
		var pulse := 0.5 + 0.5 * sin(_time * 3.0 + float(i) * 1.7)

		# 发光底与靠近提示圈
		draw_circle(
			outpost_position,
			RING_RADIUS + 10.0 + pulse * 3.0,
			Color(color.r, color.g, color.b, 0.14 if is_near else 0.07)
		)
		if is_near:
			draw_arc(
				outpost_position, INTERACT_RADIUS - 8.0, 0.0, TAU, 64,
				Color(color.r, color.g, color.b, 0.35), 1.5, true
			)

		# 外圈与 8 个刻度
		draw_arc(outpost_position, RING_RADIUS, 0.0, TAU, 48,
			Color(color.r, color.g, color.b, 0.9), 2.0, true)
		for tick in 8:
			var angle := TAU * float(tick) / 8.0 + _time * 0.15
			var direction := Vector2(cos(angle), sin(angle))
			draw_line(
				outpost_position + direction * (RING_RADIUS - 4.0),
				outpost_position + direction * (RING_RADIUS + 4.0),
				Color(color.r, color.g, color.b, 0.65), 1.5, true
			)

		# 六边形站体
		var fill := PackedVector2Array()
		var outline := PackedVector2Array()
		for vertex in 6:
			var angle := TAU * float(vertex) / 6.0 + PI / 6.0
			fill.append(outpost_position + Vector2(cos(angle), sin(angle)) * CORE_RADIUS)
		outline = fill.duplicate()
		outline.append(fill[0])
		draw_colored_polygon(fill, color.darkened(0.35))
		draw_polyline(outline, color.lightened(0.35), 2.0, true)

		# 中心灯与顶部信标
		draw_circle(outpost_position, 6.0, color.lightened(0.5))
		draw_circle(
			outpost_position + Vector2(0.0, -40.0), 2.5 + pulse * 1.2,
			Color(color.r, color.g, color.b, 0.65 + pulse * 0.35)
		)
		draw_line(
			outpost_position + Vector2(0.0, -RING_RADIUS),
			outpost_position + Vector2(0.0, -40.0),
			Color(color.r, color.g, color.b, 0.4), 1.0, true
		)


## 供测试读取
func get_outpost_positions() -> Array[Vector2]:
	var positions: Array[Vector2] = []
	for outpost in OUTPOSTS:
		var outpost_position: Vector2 = outpost["position"]
		positions.append(outpost_position)
	return positions
