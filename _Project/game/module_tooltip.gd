class_name ModuleTooltip
extends PanelContainer
## 模块悬停提示：鼠标停在船上某块模块上时，显示名字、状态（储能 / 冷却 / 下一发数值等）。
## 由 build_scene / voyage_scene 创建并调用 setup(player_ship)；不拦截鼠标事件。

## 鼠标与提示框的间距
const MOUSE_MARGIN: float = 14.0
## 提示框最大宽度
const TOOLTIP_MAX_WIDTH: float = 360.0
## 名字行字号 / 状态行字号
const TITLE_FONT_SIZE: int = 15
const BODY_FONT_SIZE: int = 13

var _ship: Node2D = null
var _blocker: Control = null
var _label: Label = null
var _title: Label = null


func setup(p_ship: Node2D) -> void:
	_ship = p_ship
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	visible = false
	# 面板样式
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.11, 0.94)
	style.border_color = Color(0.42, 0.48, 0.6, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	_title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.6))
	box.add_child(_title)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(TOOLTIP_MAX_WIDTH, 0.0)
	_label.add_theme_font_size_override("font_size", BODY_FONT_SIZE)
	_label.add_theme_color_override("font_color", Color(0.86, 0.9, 0.96))
	box.add_child(_label)


## 设置遮挡控件：它可见时（如商店面板打开）不显示提示
func set_blocker(p_control: Control) -> void:
	_blocker = p_control


func _process(_delta: float) -> void:
	if not is_instance_valid(_ship):
		visible = false
		return
	if _blocker != null and is_instance_valid(_blocker) and _blocker.visible:
		visible = false
		return
	var raft := _find_raft_under_mouse()
	if raft == null:
		visible = false
		return
	_refresh_for(raft)
	visible = true
	reset_size()
	_fit_to_viewport()


## 把某块模块的状态填进提示框（也供测试直接调用）
func _refresh_for(p_raft: Raft) -> void:
	_title.text = str(p_raft.config.display_name)
	var lines: Array[String] = []
	if p_raft.config.description != "":
		lines.append(str(p_raft.config.description))
	for line in p_raft.get_status_lines():
		lines.append(str(line))
	_label.text = "\n".join(lines)


## 鼠标（世界坐标）落在哪块模块上
func _find_raft_under_mouse() -> Raft:
	return _find_raft_at(_ship.get_global_mouse_position())


## 某个世界坐标落在哪块模块上（没有返回 null）
func _find_raft_at(p_world_pos: Vector2) -> Raft:
	var rm: Variant = _ship.get(&"raft_manager")
	if rm == null:
		return null
	for raft in rm.call(&"get_rafts"):
		if not is_instance_valid(raft):
			continue
		var size := Vector2(raft.get_size()) * Raft.CELL_SIZE
		var rect := Rect2(raft.global_position - size * 0.5, size)
		if rect.has_point(p_world_pos):
			return raft
	return null


## 把提示框限制在屏幕内（跟随鼠标、靠右/靠下时翻到另一侧）
func _fit_to_viewport() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var mouse := vp.get_mouse_position()
	var vp_size := vp.get_visible_rect().size
	var tip_size := get_combined_minimum_size()
	var pos := mouse + Vector2(MOUSE_MARGIN, MOUSE_MARGIN)
	if pos.x + tip_size.x > vp_size.x - 6.0:
		pos.x = mouse.x - tip_size.x - MOUSE_MARGIN
	if pos.y + tip_size.y > vp_size.y - 6.0:
		pos.y = mouse.y - tip_size.y - MOUSE_MARGIN
	pos.x = clampf(pos.x, 6.0, maxf(vp_size.x - tip_size.x - 6.0, 6.0))
	pos.y = clampf(pos.y, 6.0, maxf(vp_size.y - tip_size.y - 6.0, 6.0))
	position = pos
