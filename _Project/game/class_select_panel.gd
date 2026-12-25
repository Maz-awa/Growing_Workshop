class_name ClassSelectPanel
extends Control
## 点击“开始新游戏”后的职业与传家宝选择界面。
## - 领航员默认可选，其余职业需要在科研中解锁；
## - 已收藏的传家宝可以携带，普通职业 4 个槽位，收藏家 6 个；
## - 槽位是 2×2 / 3×2 的方形格，空槽显示“+”，已装配显示贴图；
## - 确认后把职业和传家宝写进 RunData 并交给 Sandbox 开局。

signal closed
signal confirmed(profession_id: String, heirloom_ids: Array)

const FONT_NAMES: Array[String] = [
	"Microsoft YaHei UI",
	"Microsoft YaHei",
	"SimHei",
	"PingFang SC",
	"Noto Sans CJK SC",
	"WenQuanYi Micro Hei",
	"Arial Unicode MS",
]
const PANEL_SIZE := Vector2(1060.0, 600.0)
const SLOT_SIZE := Vector2(70.0, 70.0)
const INFO_WIDTH: float = 260.0

var _font: SystemFont
var _selected_profession: String = ProfessionCatalog.NAVIGATOR
var _selected_heirlooms: Array[String] = []
var _profession_buttons: Dictionary = {}
var _profession_list: VBoxContainer
var _profession_group: ButtonGroup
var _profession_desc: Label
var _slots_heading: Label
var _slot_grid: GridContainer
var _owned_heading: Label
var _owned_scroll: ScrollContainer
var _heirloom_list: VBoxContainer
## 点“+”后才打开的传家宝选择列表；_picker_slot_index 是当前要装入的空槽下标
var _picker_open: bool = false
var _picker_slot_index: int = -1
## 悬停传家宝时在面板右侧弹出的介绍
var _class_panel: PanelContainer
var _info_panel: PanelContainer
var _info_top: CenterContainer
var _info_title: Label
var _info_desc: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 200
	visible = false
	add_to_group(&"class_select_panel")
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(FONT_NAMES)
	_build_ui()


func open() -> void:
	_hide_heirloom_info()
	_selected_profession = ProfessionCatalog.NAVIGATOR
	_selected_heirlooms.clear()
	_close_heirloom_picker()
	_rebuild_profession_list()
	_refresh_right_side()
	visible = true


func close() -> void:
	if not visible:
		return
	_hide_heirloom_info()
	visible = false
	closed.emit()


## 开发者解锁/初始化科研后同步职业与传家宝列表；已失效的选择退回领航员/移除
func refresh_unlock_state() -> void:
	if _selected_profession != ProfessionCatalog.NAVIGATOR \
			and not ResearchManager.is_profession_unlocked(_selected_profession):
		_selected_profession = ProfessionCatalog.NAVIGATOR
	for i in range(_selected_heirlooms.size() - 1, -1, -1):
		if not ResearchManager.is_heirloom_owned(_selected_heirlooms[i]):
			_selected_heirlooms.remove_at(i)
	_rebuild_profession_list()
	_refresh_right_side()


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
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.085, 0.115, 0.98)
	style.border_color = Color(0.3, 0.33, 0.4, 1.0)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	_class_panel = panel

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root.add_child(header)
	var heading := Label.new()
	heading.text = "选择职业与传家宝"
	heading.add_theme_font_override("font", _font)
	heading.add_theme_font_size_override("font_size", 30)
	header.add_child(heading)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var back := Button.new()
	back.text = "返回"
	back.flat = true
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(104.0, 38.0)
	back.add_theme_font_override("font", _font)
	back.add_theme_font_size_override("font_size", 19)
	back.pressed.connect(close)
	header.add_child(back)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 22)
	root.add_child(body)

	# 左：职业
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(380.0, 0.0)
	left.add_theme_constant_override("separation", 8)
	body.add_child(left)
	var prof_heading := Label.new()
	prof_heading.text = "选择职业"
	prof_heading.add_theme_font_override("font", _font)
	prof_heading.add_theme_font_size_override("font_size", 20)
	prof_heading.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55, 1.0))
	left.add_child(prof_heading)
	var prof_scroll := ScrollContainer.new()
	prof_scroll.custom_minimum_size = Vector2(0.0, 190.0)
	prof_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prof_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(prof_scroll)
	_profession_list = VBoxContainer.new()
	_profession_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profession_list.add_theme_constant_override("separation", 6)
	prof_scroll.add_child(_profession_list)
	_profession_desc = Label.new()
	_profession_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_profession_desc.custom_minimum_size = Vector2(0.0, 72.0)
	_profession_desc.add_theme_font_override("font", _font)
	_profession_desc.add_theme_font_size_override("font_size", 15)
	_profession_desc.add_theme_color_override("font_color", Color(0.8, 0.83, 0.92, 1.0))
	left.add_child(_profession_desc)

	var vsep := VSeparator.new()
	body.add_child(vsep)

	# 右：传家宝槽位；列表默认隐藏，只有点空槽的“+”后才出现
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)

	_slots_heading = Label.new()
	_slots_heading.add_theme_font_override("font", _font)
	_slots_heading.add_theme_font_size_override("font_size", 20)
	_slots_heading.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55, 1.0))
	right.add_child(_slots_heading)

	var slot_center := CenterContainer.new()
	slot_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(slot_center)
	_slot_grid = GridContainer.new()
	_slot_grid.columns = 2
	_slot_grid.add_theme_constant_override("h_separation", 8)
	_slot_grid.add_theme_constant_override("v_separation", 8)
	slot_center.add_child(_slot_grid)

	_owned_heading = Label.new()
	_owned_heading.text = "选择要装入槽位的传家宝"
	_owned_heading.add_theme_font_override("font", _font)
	_owned_heading.add_theme_font_size_override("font_size", 15)
	_owned_heading.add_theme_color_override("font_color", Color(0.68, 0.72, 0.82, 1.0))
	_owned_heading.visible = false
	right.add_child(_owned_heading)

	_owned_scroll = ScrollContainer.new()
	_owned_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_owned_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_owned_scroll.visible = false
	right.add_child(_owned_scroll)
	_heirloom_list = VBoxContainer.new()
	_heirloom_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heirloom_list.add_theme_constant_override("separation", 6)
	_owned_scroll.add_child(_heirloom_list)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	root.add_child(footer)
	var hint := Label.new()
	hint.text = "其他职业需要在科研中点亮对应职业支点解锁；传家宝先拥有才能在开局时携带。点击空槽的“+”选择传家宝，点击已装配的槽位可卸下。"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_override("font", _font)
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.55, 0.58, 0.66, 1.0))
	footer.add_child(hint)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.custom_minimum_size = Vector2(104.0, 42.0)
	cancel.add_theme_font_override("font", _font)
	cancel.add_theme_font_size_override("font_size", 18)
	cancel.pressed.connect(close)
	footer.add_child(cancel)
	var confirm := Button.new()
	confirm.text = "开始新游戏"
	confirm.focus_mode = Control.FOCUS_NONE
	confirm.custom_minimum_size = Vector2(150.0, 42.0)
	confirm.add_theme_font_override("font", _font)
	confirm.add_theme_font_size_override("font_size", 18)
	confirm.pressed.connect(_on_confirm)
	footer.add_child(confirm)

	_build_heirloom_info_panel()


## 传家宝悬停介绍：固定弹出在职业选择面板的右侧（图片在上、名称在中、效果在下）
func _build_heirloom_info_panel() -> void:
	_info_panel = PanelContainer.new()
	_info_panel.z_index = 50
	_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_panel.visible = false
	_info_panel.custom_minimum_size = Vector2(INFO_WIDTH, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.1, 0.14, 0.98)
	style.border_color = Color(0.85, 0.68, 0.38, 1.0)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	_info_panel.add_theme_stylebox_override("panel", style)
	add_child(_info_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)

	_info_top = CenterContainer.new()
	_info_top.custom_minimum_size = Vector2(0.0, 68.0)
	_info_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_info_top)

	_info_title = Label.new()
	_info_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_title.custom_minimum_size = Vector2(INFO_WIDTH - 24.0, 0.0)
	_info_title.add_theme_font_override("font", _font)
	_info_title.add_theme_font_size_override("font_size", 18)
	_info_title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.66, 1.0))
	_info_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_info_title)

	_info_desc = Label.new()
	_info_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_desc.custom_minimum_size = Vector2(INFO_WIDTH - 24.0, 0.0)
	_info_desc.add_theme_font_override("font", _font)
	_info_desc.add_theme_font_size_override("font_size", 13)
	_info_desc.add_theme_color_override("font_color", Color(0.82, 0.85, 0.92, 1.0))
	_info_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_info_desc)


func _on_heirloom_hovered(p_heirloom_id: String) -> void:
	var cfg := ResearchManager.get_heirloom(p_heirloom_id)
	if cfg == null or _info_panel == null:
		return
	for child in _info_top.get_children():
		_info_top.remove_child(child)
		child.queue_free()
	var image := TextureRect.new()
	image.texture = cfg.texture
	image.custom_minimum_size = Vector2(68.0, 68.0)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_top.add_child(image)
	_info_title.text = "传家宝 · %s（%d 阶）" % [cfg.display_name, cfg.tier]
	_info_desc.text = cfg.description
	_info_panel.visible = true
	_position_heirloom_info()


func _hide_heirloom_info() -> void:
	if _info_panel != null:
		_info_panel.visible = false


func _position_heirloom_info() -> void:
	if _info_panel == null or not _info_panel.visible or _class_panel == null:
		return
	_info_panel.reset_size()
	var panel_rect := _class_panel.get_global_rect()
	var origin := get_global_rect().position
	# 固定在面板右内侧，盖在右侧内容之上；鼠标穿透，不影响继续悬停/点击下面内容
	_info_panel.position = Vector2(
		panel_rect.end.x - INFO_WIDTH - 16.0 - origin.x,
		panel_rect.position.y + 70.0 - origin.y
	)


func _rebuild_profession_list() -> void:
	for child in _profession_list.get_children():
		_profession_list.remove_child(child)
		child.queue_free()
	_profession_buttons.clear()
	_profession_group = ButtonGroup.new()
	for entry in ProfessionCatalog.ALL:
		var profession_id := String(entry["id"])
		var unlocked := (
			profession_id == ProfessionCatalog.NAVIGATOR
			or ResearchManager.is_profession_unlocked(profession_id)
		)
		var button := Button.new()
		button.text = String(entry.get("name", profession_id)) + (
			"" if unlocked else "（未解锁）"
		)
		button.tooltip_text = String(entry.get("desc", ""))
		button.toggle_mode = true
		button.button_group = _profession_group
		button.disabled = not unlocked
		button.set_pressed_no_signal(profession_id == _selected_profession)
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0.0, 38.0)
		button.add_theme_font_override("font", _font)
		button.add_theme_font_size_override("font_size", 17)
		button.pressed.connect(_select_profession.bind(profession_id))
		_profession_list.add_child(button)
		_profession_buttons[profession_id] = button
	_update_profession_desc()


func _select_profession(p_profession_id: String) -> void:
	if p_profession_id == _selected_profession:
		return
	if p_profession_id != ProfessionCatalog.NAVIGATOR \
			and not ResearchManager.is_profession_unlocked(p_profession_id):
		return
	_selected_profession = p_profession_id
	_close_heirloom_picker()
	_trim_selected_heirlooms()
	_update_profession_desc()
	_refresh_right_side()


func _update_profession_desc() -> void:
	var entry := ProfessionCatalog.get_entry(_selected_profession)
	var tier := int(entry.get("tier", 0))
	var tier_text := "初始职业" if tier <= 0 else "%d 阶科研解锁" % tier
	_profession_desc.text = "%s（%s）\n%s" % [
		String(entry.get("name", "")), tier_text, String(entry.get("desc", ""))
	]


func _capacity() -> int:
	return 4 + (2 if _selected_profession == ProfessionCatalog.COLLECTOR else 0)


func _trim_selected_heirlooms() -> void:
	var capacity := _capacity()
	while _selected_heirlooms.size() > capacity:
		_selected_heirlooms.pop_back()


func _refresh_right_side() -> void:
	_hide_heirloom_info()
	_trim_selected_heirlooms()
	var capacity := _capacity()
	_slots_heading.text = "携带传家宝（%d/%d）" % [_selected_heirlooms.size(), capacity]

	for child in _slot_grid.get_children():
		_slot_grid.remove_child(child)
		child.queue_free()
	_slot_grid.columns = 3 if capacity > 4 else 2
	for i in capacity:
		var slot := Button.new()
		slot.custom_minimum_size = SLOT_SIZE
		slot.focus_mode = Control.FOCUS_NONE
		if i < _selected_heirlooms.size():
			var heirloom_id := _selected_heirlooms[i]
			var cfg := ResearchManager.get_heirloom(heirloom_id)
			slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			slot.pressed.connect(_on_slot_pressed.bind(i))
			slot.mouse_entered.connect(_on_heirloom_hovered.bind(heirloom_id))
			slot.mouse_exited.connect(_hide_heirloom_info)
			if cfg != null:
				var icon := TextureRect.new()
				icon.texture = cfg.texture
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
				slot.add_child(icon)
				icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				icon.offset_left = 6.0
				icon.offset_top = 6.0
				icon.offset_right = -6.0
				icon.offset_bottom = -6.0
		else:
			slot.text = "+"
			slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			slot.add_theme_font_override("font", _font)
			slot.add_theme_font_size_override("font_size", 28)
			slot.tooltip_text = "点击选择传家宝"
			slot.pressed.connect(_on_empty_slot_pressed.bind(i))
		_slot_grid.add_child(slot)

	if _picker_open:
		if _owned_heading != null:
			_owned_heading.visible = true
			_owned_heading.text = "选择要装入第 %d 格的传家宝" % (_picker_slot_index + 1)
		if _owned_scroll != null:
			_owned_scroll.visible = true
		_rebuild_picker_list()
	else:
		if _owned_heading != null:
			_owned_heading.visible = false
		if _owned_scroll != null:
			_owned_scroll.visible = false
		_clear_heirloom_list()


func _clear_heirloom_list() -> void:
	if _heirloom_list == null:
		return
	for child in _heirloom_list.get_children():
		_heirloom_list.remove_child(child)
		child.queue_free()


## 点“+”后：只列出已解锁且当前未携带的传家宝；点其中一项就装入对应空槽
func _rebuild_picker_list() -> void:
	_clear_heirloom_list()
	var owned_ids := ResearchManager.get_owned_heirlooms()
	var available: Array[String] = []
	for heirloom_id in owned_ids:
		if not _selected_heirlooms.has(heirloom_id):
			available.append(heirloom_id)
	if available.is_empty():
		var empty := Label.new()
		empty.text = (
			"尚未拥有传家宝；在科研中点亮传家宝支点后可携带。"
			if owned_ids.is_empty()
			else "没有可携带的传家宝：已解锁的传家宝都已在携带中。"
		)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_override("font", _font)
		empty.add_theme_font_size_override("font_size", 14)
		empty.add_theme_color_override("font_color", Color(0.55, 0.58, 0.66, 1.0))
		_heirloom_list.add_child(empty)
		return
	for heirloom_id in available:
		var cfg := ResearchManager.get_heirloom(heirloom_id)
		if cfg == null:
			continue
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0.0, 36.0)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_select_heirloom_for_slot.bind(heirloom_id))
		button.mouse_entered.connect(_on_heirloom_hovered.bind(heirloom_id))
		button.mouse_exited.connect(_hide_heirloom_info)
		button.add_theme_font_override("font", _font)
		button.add_theme_font_size_override("font_size", 15)
		_heirloom_list.add_child(button)

		var content := HBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 8.0
		content.offset_right = -8.0
		content.add_theme_constant_override("separation", 8)
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(content)
		var icon := TextureRect.new()
		icon.texture = cfg.texture
		icon.custom_minimum_size = Vector2(24.0, 24.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(icon)
		var label := Label.new()
		label.text = cfg.display_name
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", _font)
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", Color(0.9, 0.93, 0.98, 1.0))
		content.add_child(label)


func _close_heirloom_picker() -> void:
	_hide_heirloom_info()
	_picker_open = false
	_picker_slot_index = -1
	if _owned_heading != null:
		_owned_heading.visible = false
	if _owned_scroll != null:
		_owned_scroll.visible = false


func _on_empty_slot_pressed(p_index: int) -> void:
	if p_index < _selected_heirlooms.size():
		return
	if _picker_open and _picker_slot_index == p_index:
		_close_heirloom_picker()
		_refresh_right_side()
		return
	_picker_open = true
	_picker_slot_index = p_index
	_refresh_right_side()


func _select_heirloom_for_slot(p_heirloom_id: String) -> void:
	if not _picker_open or not ResearchManager.is_heirloom_owned(p_heirloom_id):
		return
	if _selected_heirlooms.has(p_heirloom_id) or _selected_heirlooms.size() >= _capacity():
		return
	_selected_heirlooms.append(p_heirloom_id)
	_close_heirloom_picker()
	_refresh_right_side()


## 供程序化选择/测试使用的直接切换（界面上由“+”打开列表后选择）
func _toggle_heirloom(p_heirloom_id: String) -> void:
	if _selected_heirlooms.has(p_heirloom_id):
		_selected_heirlooms.erase(p_heirloom_id)
	elif _selected_heirlooms.size() < _capacity() \
			and ResearchManager.is_heirloom_owned(p_heirloom_id):
		_selected_heirlooms.append(p_heirloom_id)
	_close_heirloom_picker()
	_refresh_right_side()


func _on_slot_pressed(p_index: int) -> void:
	if p_index >= 0 and p_index < _selected_heirlooms.size():
		_selected_heirlooms.remove_at(p_index)
	_close_heirloom_picker()
	_refresh_right_side()


func _on_confirm() -> void:
	# 二次校验：只允许已解锁职业与已拥有的传家宝，且不超过当前容量
	var profession_id := _selected_profession
	if profession_id != ProfessionCatalog.NAVIGATOR \
			and not ResearchManager.is_profession_unlocked(profession_id):
		profession_id = ProfessionCatalog.NAVIGATOR
	var heirloom_ids: Array = []
	for heirloom_id in _selected_heirlooms:
		if heirloom_ids.size() >= _capacity():
			break
		if ResearchManager.is_heirloom_owned(heirloom_id) and not heirloom_ids.has(heirloom_id):
			heirloom_ids.append(heirloom_id)
	visible = false
	confirmed.emit(profession_id, heirloom_ids)