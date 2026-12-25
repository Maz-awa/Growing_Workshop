class_name ResearchPanel
extends Control
## 主界面「科研」按钮打开的科技树面板。
## - 节点（支点）位置来自 ResearchManager，随机但持久化；
## - 连线用 ResearchTreeCanvas 画，节点是透明背景上的圆形 Button；
## - 中心先点，之后只能点与已点亮支点相连的外侧支点；
## - 第 10 级起侵蚀激活，ResearchManager 负责实际吞噬逻辑，这里只刷新展示与提示文案；
## - Esc / 返回按钮关闭。

signal closed

const FONT_NAMES: Array[String] = [
	"Microsoft YaHei UI",
	"Microsoft YaHei",
	"SimHei",
	"PingFang SC",
	"Noto Sans CJK SC",
	"WenQuanYi Micro Hei",
	"Arial Unicode MS",
]
## 面板尺寸（逻辑像素，参考分辨率 1152×648）
const PANEL_SIZE := Vector2(1040.0, 580.0)
## 每个支点按钮的边长（圆形 StyleBox 的直径）
const NODE_SIZE := Vector2(48.0, 48.0)
const NODE_FONT_SIZE: int = 14

var _font: SystemFont
var _level_label: Label
var _points_label: Label
var _progress_label: Label
var _message_label: Label
var _tree_area: Control
var _edge_canvas: ResearchTreeCanvas
var _node_buttons: Dictionary = {}
var _collection_row: HBoxContainer
## 鼠标悬停支点后右侧弹出的介绍面板
var _info_panel: PanelContainer
var _info_top: CenterContainer
var _info_title: Label
var _info_desc: Label
var _info_cost: Label
var _hovered_node_id: int = -1
const INFO_WIDTH: float = 272.0


func _ready() -> void:
	# 必须连 offsets 一起重置：否则本节点创建瞬间尺寸为 0，面板会贴在左上角
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 200
	visible = false
	add_to_group(&"research_panel")
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(FONT_NAMES)
	_build_ui()


## 打开时从 ResearchManager 重新读树（科研点可能是在外面打了一局后变的）
func open() -> void:
	_set_message("从中心支点开始，沿连线逐点点亮", false)
	_rebuild_tree()
	visible = true
	_layout_tree.call_deferred()


func close() -> void:
	if not visible:
		return
	_hide_node_info()
	visible = false
	closed.emit()


func _input(p_event: InputEvent) -> void:
	if not visible:
		return
	var key := p_event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = PANEL_SIZE
	# 不透明底板：标题菜单文字不会透上来压在树上
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.075, 0.085, 0.115, 0.98)
	panel_style.border_color = Color(0.3, 0.33, 0.4, 1.0)
	panel_style.border_width_left = 1
	panel_style.border_width_right = 1
	panel_style.border_width_top = 1
	panel_style.border_width_bottom = 1
	panel_style.corner_radius_top_left = 8
	panel_style.corner_radius_top_right = 8
	panel_style.corner_radius_bottom_left = 8
	panel_style.corner_radius_bottom_right = 8
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	# 标题栏：科研 / 等级 / 科研点 / 返回
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	root.add_child(header)

	var heading := Label.new()
	heading.text = "科研"
	heading.add_theme_font_override("font", _font)
	heading.add_theme_font_size_override("font_size", 32)
	header.add_child(heading)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_level_label = Label.new()
	_level_label.add_theme_font_override("font", _font)
	_level_label.add_theme_font_size_override("font_size", 20)
	_level_label.add_theme_color_override("font_color", Color(0.78, 0.84, 0.96, 1.0))
	header.add_child(_level_label)

	_points_label = Label.new()
	_points_label.add_theme_font_override("font", _font)
	_points_label.add_theme_font_size_override("font_size", 22)
	_points_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.55, 1.0))
	header.add_child(_points_label)

	var back := Button.new()
	back.text = "返回"
	back.flat = true
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(104.0, 40.0)
	back.add_theme_font_override("font", _font)
	back.add_theme_font_size_override("font_size", 20)
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back.pressed.connect(close)
	header.add_child(back)

	# 状态行：左侧进度，右侧操作提示
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 16)
	root.add_child(status_row)

	_progress_label = Label.new()
	_progress_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress_label.add_theme_font_override("font", _font)
	_progress_label.add_theme_font_size_override("font_size", 14)
	_progress_label.add_theme_color_override("font_color", Color(0.65, 0.69, 0.78, 1.0))
	status_row.add_child(_progress_label)

	_message_label = Label.new()
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_message_label.custom_minimum_size = Vector2(330.0, 0.0)
	_message_label.add_theme_font_override("font", _font)
	_message_label.add_theme_font_size_override("font_size", 14)
	status_row.add_child(_message_label)

	# 树区域：连线层在下，节点按钮在上
	_tree_area = Control.new()
	_tree_area.custom_minimum_size = Vector2(0.0, 336.0)
	_tree_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tree_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree_area.mouse_filter = Control.MOUSE_FILTER_STOP
	_tree_area.resized.connect(_layout_tree)
	root.add_child(_tree_area)

	_edge_canvas = ResearchTreeCanvas.new()
	_tree_area.add_child(_edge_canvas)
	_edge_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 悬停介绍面板：固定在树区域右侧，鼠标靠近支点时弹出（图片在上、介绍在中、价格在下）
	_info_panel = PanelContainer.new()
	_info_panel.z_index = 50
	_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_panel.visible = false
	_info_panel.custom_minimum_size = Vector2(INFO_WIDTH, 0.0)
	var info_style := StyleBoxFlat.new()
	info_style.bg_color = Color(0.09, 0.1, 0.14, 0.98)
	info_style.border_color = Color(0.85, 0.68, 0.38, 1.0)
	info_style.border_width_left = 1
	info_style.border_width_right = 1
	info_style.border_width_top = 1
	info_style.border_width_bottom = 1
	info_style.corner_radius_top_left = 6
	info_style.corner_radius_top_right = 6
	info_style.corner_radius_bottom_left = 6
	info_style.corner_radius_bottom_right = 6
	_info_panel.add_theme_stylebox_override("panel", info_style)
	_tree_area.add_child(_info_panel)

	var info_margin := MarginContainer.new()
	info_margin.add_theme_constant_override("margin_left", 12)
	info_margin.add_theme_constant_override("margin_right", 12)
	info_margin.add_theme_constant_override("margin_top", 10)
	info_margin.add_theme_constant_override("margin_bottom", 10)
	info_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_panel.add_child(info_margin)

	var info_vbox := VBoxContainer.new()
	info_vbox.add_theme_constant_override("separation", 6)
	info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_margin.add_child(info_vbox)

	_info_top = CenterContainer.new()
	_info_top.custom_minimum_size = Vector2(0.0, 68.0)
	_info_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(_info_top)

	_info_title = Label.new()
	_info_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 自动换行 Label 必须显式给出内容宽度，否则算最小高度时会按极窄宽度排成上千像素高
	_info_title.custom_minimum_size = Vector2(INFO_WIDTH - 24.0, 0.0)
	_info_title.add_theme_font_override("font", _font)
	_info_title.add_theme_font_size_override("font_size", 18)
	_info_title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.66, 1.0))
	_info_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(_info_title)

	_info_desc = Label.new()
	_info_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_desc.custom_minimum_size = Vector2(INFO_WIDTH - 24.0, 0.0)
	_info_desc.add_theme_font_override("font", _font)
	_info_desc.add_theme_font_size_override("font_size", 13)
	_info_desc.add_theme_color_override("font_color", Color(0.82, 0.85, 0.92, 1.0))
	_info_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(_info_desc)

	_info_cost = Label.new()
	_info_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_cost.add_theme_font_override("font", _font)
	_info_cost.add_theme_font_size_override("font_size", 14)
	_info_cost.add_theme_color_override("font_color", Color(1.0, 0.82, 0.45, 1.0))
	_info_cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(_info_cost)

	# 传家宝收藏栏：已获得的传家宝会亮起，未获得的用暗色预览
	_collection_row = HBoxContainer.new()
	_collection_row.custom_minimum_size = Vector2(0.0, 32.0)
	_collection_row.add_theme_constant_override("separation", 12)
	root.add_child(_collection_row)

	# 规则提示
	var hint := Label.new()
	hint.text = "从中心开始，只能点亮与已点亮支点相连的外侧支点。10 级起，点亮第 6 个后每次点亮会侵蚀一个最末端支点。传家宝/职业支点每级随机刷出，首次点亮后解锁、之后不再出现。鼠标靠近支点可在右侧查看图片、介绍与价格。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_override("font", _font)
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.55, 0.58, 0.66, 1.0))
	root.add_child(hint)


func _rebuild_tree() -> void:
	_hide_node_info()
	for child: Variant in _node_buttons.values():
		if is_instance_valid(child):
			_tree_area.remove_child(child as Node)
			(child as Node).queue_free()
	_node_buttons.clear()

	for node in ResearchManager.get_nodes():
		var node_id := int(node["id"])
		var button := _make_node_button(node)
		button.pressed.connect(_on_node_pressed.bind(node_id))
		# 鼠标靠近支点 → 右侧弹出图片/介绍/价格
		button.mouse_entered.connect(_on_node_hovered.bind(node_id))
		button.mouse_exited.connect(_on_node_unhovered.bind(node_id))
		_tree_area.add_child(button)
		_node_buttons[node_id] = button

	_refresh_header()
	_rebuild_collection()
	_layout_tree.call_deferred()


func _make_node_button(p_node: Dictionary) -> Button:
	var node_id := int(p_node["id"])
	var clicked := bool(p_node["clicked"])
	var eroded := bool(p_node["eroded"])
	var unlocked := ResearchManager.is_node_unlocked(node_id)
	var is_root := int(p_node["parent"]) < 0
	var heirloom_id := String(p_node.get("heirloom", ""))
	var heirloom_cfg := ResearchManager.get_heirloom(heirloom_id)
	var profession_id := String(p_node.get("profession", ""))
	var profession_entry := ProfessionCatalog.get_entry(profession_id)

	var state := "unlocked"
	if clicked:
		state = "clicked"
	elif eroded:
		state = "eroded"
	elif not unlocked:
		state = "locked"

	var button := Button.new()
	# 节点内不再显示价格：传家宝显示贴图，职业显示首个字，普通支点是圆点/勾/叉
	if heirloom_cfg != null:
		button.text = ""
	elif not profession_entry.is_empty():
		button.text = "×" if state == "eroded" else String(profession_entry.get("first", "？"))
	else:
		button.text = _node_text(state)
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = NODE_SIZE
	button.size = NODE_SIZE
	button.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND if state == "unlocked" else Control.CURSOR_ARROW
	)
	button.disabled = state != "unlocked"
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", NODE_FONT_SIZE)

	if heirloom_cfg != null:
		_build_heirloom_node_content(button, heirloom_cfg, state)

	var special_tier := 0
	if heirloom_cfg != null:
		special_tier = heirloom_cfg.tier
	elif not profession_entry.is_empty():
		special_tier = int(profession_entry.get("tier", 0))
	_apply_node_style(button, state, is_root, special_tier)
	return button


## 传家宝节点内部：只放贴图（不显示价格）；已点亮/被侵蚀时右下角叠一个小标记
func _build_heirloom_node_content(
		p_button: Button,
		p_cfg: HeirloomConfig,
		p_state: String
) -> void:
	var image := TextureRect.new()
	image.texture = p_cfg.texture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if p_state == "locked":
		image.modulate = Color(0.42, 0.44, 0.5, 0.65)
	elif p_state == "eroded":
		image.modulate = Color(0.35, 0.25, 0.28, 0.45)
	p_button.add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	image.offset_left = 5.0
	image.offset_top = 5.0
	image.offset_right = -5.0
	image.offset_bottom = -5.0

	if p_state != "clicked" and p_state != "eroded":
		return
	var badge := Label.new()
	badge.text = "✓" if p_state == "clicked" else "×"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_override("font", _font)
	badge.add_theme_font_size_override("font_size", 13)
	badge.add_theme_color_override("font_color", Color(1.0, 0.9, 0.55, 1.0))
	badge.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.98))
	badge.add_theme_constant_override("outline_size", 4)
	p_button.add_child(badge)
	badge.anchor_left = 0.0
	badge.anchor_right = 1.0
	badge.anchor_top = 0.0
	badge.anchor_bottom = 1.0
	badge.offset_left = 0.0
	badge.offset_right = -3.0
	badge.offset_top = 0.0
	badge.offset_bottom = -1.0


func _node_text(p_state: String) -> String:
	match p_state:
		"clicked":
			return "✓"
		"eroded":
			return "×"
		_:
			# 不显示科研点价格；普通支点只画一个小圆点
			return "·"


func _apply_node_style(
		p_button: Button,
		p_state: String,
		p_is_root: bool,
		p_heirloom_tier: int = 0
) -> void:
	var bg := Color(0.14, 0.2, 0.3, 1.0)
	var border := Color(0.45, 0.75, 1.0, 1.0)
	var font_color := Color(0.95, 0.97, 1.0, 1.0)
	match p_state:
		"clicked":
			# 点亮过的支点统一带一圈金色，表示已完成
			bg = Color(0.16, 0.27, 0.2, 1.0)
			border = Color(1.0, 0.82, 0.38, 1.0)
			font_color = Color(1.0, 0.9, 0.62, 1.0)
		"eroded":
			bg = Color(0.11, 0.08, 0.1, 1.0)
			border = Color(0.42, 0.22, 0.28, 1.0)
			font_color = Color(0.62, 0.4, 0.45, 1.0)
		"locked":
			bg = Color(0.07, 0.08, 0.11, 1.0)
			border = Color(0.2, 0.22, 0.28, 1.0)
			font_color = Color(0.38, 0.41, 0.48, 1.0)
		_:
			# 可点亮；中心支点用金色边框提示“从这里开始”，传家宝用更高对比的边框
			if p_is_root:
				border = Color(1.0, 0.84, 0.45, 1.0)
			elif p_heirloom_tier >= 5:
				border = Color(1.0, 0.68, 0.32, 1.0)
			elif p_heirloom_tier > 0:
				border = Color(0.55, 0.85, 1.0, 1.0)
	var radius := int(NODE_SIZE.x * 0.5)
	for slot in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = bg
		if p_state == "unlocked" and slot == "hover":
			style.bg_color = bg.lightened(0.14)
		elif p_state == "unlocked" and slot == "pressed":
			style.bg_color = bg.darkened(0.12)
		style.border_color = border
		style.border_width_left = 2
		style.border_width_right = 2
		style.border_width_top = 2
		style.border_width_bottom = 2
		style.corner_radius_top_left = radius
		style.corner_radius_top_right = radius
		style.corner_radius_bottom_left = radius
		style.corner_radius_bottom_right = radius
		p_button.add_theme_stylebox_override(slot, style)
	p_button.add_theme_color_override("font_color", font_color)
	p_button.add_theme_color_override("font_hover_color", font_color)
	p_button.add_theme_color_override("font_pressed_color", font_color)
	p_button.add_theme_color_override("font_focus_color", font_color)
	p_button.add_theme_color_override("font_disabled_color", font_color)


## 把 ResearchManager 的归一化坐标换算成当前树区域的像素坐标，
## 同时更新节点按钮位置和连线层。
func _layout_tree() -> void:
	if _tree_area == null:
		return
	var area_size := _tree_area.size
	if area_size.x <= NODE_SIZE.x or area_size.y <= NODE_SIZE.y:
		return
	var positions: Dictionary = {}
	var half := NODE_SIZE * 0.5
	for node in ResearchManager.get_nodes():
		var node_id := int(node["id"])
		var normalized := Vector2(float(node["x"]), float(node["y"]))
		var pos := area_size * 0.5 + Vector2(
			normalized.x * area_size.x * 0.5,
			normalized.y * area_size.y * 0.5
		)
		pos.x = clampf(pos.x, half.x + 2.0, area_size.x - half.x - 2.0)
		pos.y = clampf(pos.y, half.y + 2.0, area_size.y - half.y - 2.0)
		positions[node_id] = pos
		var button: Button = _node_buttons.get(node_id)
		if button != null and is_instance_valid(button):
			button.position = pos - half
			button.size = NODE_SIZE

	var edges: Array[Dictionary] = []
	for node in ResearchManager.get_nodes():
		var parent := int(node["parent"])
		if parent < 0:
			continue
		var node_id := int(node["id"])
		if not positions.has(parent) or not positions.has(node_id):
			continue
		var color := Color(0.45, 0.55, 0.75, 0.9)
		if bool(node["eroded"]):
			color = Color(0.3, 0.2, 0.24, 0.35)
		elif bool(node["clicked"]):
			color = Color(0.5, 0.72, 0.56, 0.9)
		edges.append({
			"a": positions[parent] as Vector2,
			"b": positions[node_id] as Vector2,
			"color": color,
		})
	if _edge_canvas != null:
		_edge_canvas.set_edges(edges)
	_position_info_panel()


## 传家宝收藏栏：图标 + 是否拥有（名字/说明在 tooltip 里，避免 8 个条目横向挤出面板）
func _rebuild_collection() -> void:
	if _collection_row == null:
		return
	for child in _collection_row.get_children():
		_collection_row.remove_child(child)
		child.queue_free()

	var defs := ResearchManager.get_heirlooms()
	var heading := Label.new()
	heading.text = "传家宝收藏（已获得 %d/%d）" % [
		ResearchManager.get_owned_heirloom_count(), defs.size()
	]
	heading.add_theme_font_override("font", _font)
	heading.add_theme_font_size_override("font_size", 14)
	heading.add_theme_color_override("font_color", Color(0.62, 0.66, 0.76, 1.0))
	_collection_row.add_child(heading)

	for cfg in defs:
		var owned := ResearchManager.is_heirloom_owned(cfg.id)
		var icon := TextureRect.new()
		icon.texture = cfg.texture
		icon.custom_minimum_size = Vector2(28.0, 28.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = (
			Color(1.0, 1.0, 1.0, 1.0) if owned else Color(0.4, 0.42, 0.48, 0.6)
		)
		icon.tooltip_text = "%s（%d 阶）\n%s\n%s" % [
			cfg.display_name,
			cfg.tier,
			cfg.description,
			"已解锁" if owned else "尚未获得；科研等级越高越容易在支点中刷出",
		]
		_collection_row.add_child(icon)


func _on_node_hovered(p_node_id: int) -> void:
	_hovered_node_id = p_node_id
	_show_node_info(p_node_id)


func _on_node_unhovered(p_node_id: int) -> void:
	if _hovered_node_id == p_node_id:
		_hide_node_info()


func _hide_node_info() -> void:
	_hovered_node_id = -1
	if _info_panel != null:
		_info_panel.visible = false


func _position_info_panel() -> void:
	if _info_panel == null or not _info_panel.visible:
		return
	_info_panel.reset_size()
	var x := maxf(_tree_area.size.x - INFO_WIDTH - 10.0, 8.0)
	_info_panel.position = Vector2(x, 8.0)


## 右侧弹出介绍：上部分是传家宝贴图/职业首字/普通支点图形，中间描述，最下面价格
func _show_node_info(p_node_id: int) -> void:
	var nodes := ResearchManager.get_nodes()
	if p_node_id < 0 or p_node_id >= nodes.size():
		_hide_node_info()
		return
	var node: Dictionary = nodes[p_node_id]
	if _info_top == null:
		return
	for child in _info_top.get_children():
		_info_top.remove_child(child)
		child.queue_free()

	var heirloom_id := String(node.get("heirloom", ""))
	var heirloom_cfg := ResearchManager.get_heirloom(heirloom_id)
	var profession_id := String(node.get("profession", ""))
	var profession_entry := ProfessionCatalog.get_entry(profession_id)
	var state := "unlocked"
	if bool(node["clicked"]):
		state = "clicked"
	elif bool(node["eroded"]):
		state = "eroded"
	elif not ResearchManager.is_node_unlocked(p_node_id):
		state = "locked"

	if heirloom_cfg != null:
		var image := TextureRect.new()
		image.texture = heirloom_cfg.texture
		image.custom_minimum_size = Vector2(68.0, 68.0)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_info_top.add_child(image)
		_info_title.text = "传家宝 · %s（%d 阶）" % [heirloom_cfg.display_name, heirloom_cfg.tier]
		_info_desc.text = heirloom_cfg.description
	elif not profession_entry.is_empty():
		var char_label := Label.new()
		char_label.text = String(profession_entry.get("first", "？"))
		char_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		char_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		char_label.add_theme_font_override("font", _font)
		char_label.add_theme_font_size_override("font_size", 42)
		char_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.5, 1.0))
		char_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_info_top.add_child(char_label)
		_info_title.text = "职业 · %s（%d 阶）" % [
			String(profession_entry.get("name", profession_id)),
			int(profession_entry.get("tier", 1)),
		]
		_info_desc.text = String(profession_entry.get("desc", ""))
	else:
		var dot := Label.new()
		dot.text = "◆"
		dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dot.add_theme_font_override("font", _font)
		dot.add_theme_font_size_override("font_size", 30)
		dot.add_theme_color_override("font_color", Color(0.55, 0.72, 0.95, 1.0))
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_info_top.add_child(dot)
		_info_title.text = "中心支点" if int(node["parent"]) < 0 else "普通支点"
		_info_desc.text = "点亮后推进当前科研树；科研等级达到 10 级后会开始侵蚀最末端支点。"

	var state_text: String = String({
		"clicked": "已点亮",
		"eroded": "已被侵蚀",
		"locked": "尚未解锁：先点亮与它相连的内侧支点",
		"unlocked": "点击即可点亮",
	}.get(state, ""))
	_info_desc.text += "\n" + String(state_text)
	_info_cost.text = "消耗：%d 科研点" % ResearchManager.get_node_cost(int(node["quality"]))
	_info_panel.visible = true
	_position_info_panel()


func _refresh_header() -> void:
	if _level_label == null:
		return
	_level_label.text = "科研等级 %d" % ResearchManager.get_level()
	_points_label.text = "科研点 %d" % ResearchManager.get_points()
	var erosion_hint := "　侵蚀已激活" if ResearchManager.is_erosion_active() else ""
	_progress_label.text = "第 %d 级：%d 个支点　已点亮 %d　已侵蚀 %d　累计获得 %d 点%s" % [
		ResearchManager.get_level(),
		ResearchManager.get_node_count(),
		ResearchManager.get_clicked_count(),
		ResearchManager.get_eroded_count(),
		ResearchManager.get_total_earned(),
		erosion_hint,
	]


func _on_node_pressed(p_node_id: int) -> void:
	var result := ResearchManager.try_click_node(p_node_id)
	if not bool(result["ok"]):
		_set_message(String(result["reason"]), true)
		_refresh_header()
		return

	var parts: Array[String] = ["点亮支点，花费 %d 点" % int(result["cost"])]
	if not String(result["heirloom"]).is_empty():
		parts.append("解锁传家宝「%s」" % String(result["heirloom_name"]))
	if not String(result["profession"]).is_empty():
		parts.append("解锁职业「%s」，以后新游戏可选择" % String(result["profession_name"]))
	if int(result["eroded"]) >= 0:
		parts.append("侵蚀吞噬了一个最末端支点")
	if bool(result["completed"]):
		parts.append("第 %d 级完成，科研等级升至 %d" % [
			int(result["old_level"]), int(result["new_level"])
		])
	_set_message("；".join(parts), false)
	_rebuild_tree()


func _set_message(p_text: String, p_is_error: bool) -> void:
	if _message_label == null:
		return
	_message_label.text = p_text
	_message_label.add_theme_color_override(
		"font_color",
		Color(0.95, 0.45, 0.4, 1.0) if p_is_error else Color(0.7, 0.88, 0.75, 1.0)
	)