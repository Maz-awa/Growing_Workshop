extends Node
## 开发者菜单（全局单例，autoload 名 `DevMenu`）
##
## 入口有两个：
## - 标题界面左下角的「开发者」按钮；
## - 游戏内任意时刻按 F2（航行 / 组装都能开）。
##
## 目前包含：
## - 无敌模式：打开后玩家船不承受任何伤害；
## - 一键解锁所有职业、所有传家宝；
## - 一键点亮当前科研科技树的全部支点；
## - 初始化科研进度；
## - 添加指定模块到背包：从当前沙盒的全部可购买模块里选择后直接放入背包。
## 无敌状态只保存在本次进程里，不写存档、重启即恢复关闭，避免调试完忘记关掉。

signal god_mode_changed(enabled: bool)

## 游戏内打开 / 关闭开发者菜单的快捷键
const TOGGLE_KEY: Key = KEY_F2
## 面板层级：压过标题界面（0）、场景 UI（10）、商店（100）、死亡 / 胜利层（120 / 128）
const LAYER: int = 300

const FONT_NAMES: Array[String] = [
	"Microsoft YaHei UI",
	"Microsoft YaHei",
	"SimHei",
	"PingFang SC",
	"Noto Sans CJK SC",
	"WenQuanYi Micro Hei",
	"Arial Unicode MS",
]
const PANEL_MIN_WIDTH: float = 460.0
const BUTTON_SIZE := Vector2(260.0, 56.0)

## 无敌模式当前是否开启。PlayerShip 在结算伤害时读它
var god_mode: bool = false

var _font: SystemFont
var _panel: Control
var _god_button: Button
var _god_status: Label
var _dev_status: Label
var _module_picker: ItemList
var _add_module_button: Button
var _module_status: Label
var _module_options: Array[RaftConfig] = []


func _ready() -> void:
	# 暂停（玩家死亡画面）时也能用 F2 打开
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(FONT_NAMES)
	_build_ui()


func _input(p_event: InputEvent) -> void:
	var key := p_event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	if key.keycode == TOGGLE_KEY or key.physical_keycode == TOGGLE_KEY:
		get_viewport().set_input_as_handled()
		toggle()
		return

	if _panel != null and _panel.visible \
			and (key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		close()


## 打开开发者菜单，并同步按钮显示
func open() -> void:
	if _panel == null:
		return
	_refresh_god_button()
	_refresh_dev_status()
	_refresh_module_picker()
	_panel.visible = true


func close() -> void:
	if _panel == null or not _panel.visible:
		return
	_panel.visible = false


func toggle() -> void:
	if _panel != null and _panel.visible:
		close()
	else:
		open()


## 切换无敌模式。状态变化时发信号，按钮文字同步刷新
func set_god_mode(p_enabled: bool) -> void:
	if god_mode == p_enabled:
		return
	god_mode = p_enabled
	_refresh_god_button()
	god_mode_changed.emit(god_mode)


func _on_god_button_pressed() -> void:
	set_god_mode(not god_mode)


func _refresh_god_button() -> void:
	if _god_button != null:
		_god_button.text = "无敌模式：%s" % ("开" if god_mode else "关")
		_god_button.modulate = Color(1.0, 0.85, 0.4) if god_mode else Color.WHITE
	if _god_status != null:
		_god_status.text = "当前状态：%s" % ("玩家不会受到任何伤害" if god_mode else "正常受伤")


## 全屏遮罩 + 居中面板。与 OptionsPanel / ResearchPanel 同一套代码搭建方式
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "DevMenuLayer"
	layer.layer = LAYER
	add_child(layer)

	var root := Control.new()
	root.name = "DevMenu"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	layer.add_child(root)
	_panel = root

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_MIN_WIDTH, 0.0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var heading := Label.new()
	heading.text = "开发者菜单"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font", _font)
	heading.add_theme_font_size_override("font_size", 30)
	column.add_child(heading)

	var hint := Label.new()
	hint.text = "按 F2 随时打开 / 关闭，Esc 关闭"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_override("font", _font)
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(0.75, 0.78, 0.88, 1.0))
	column.add_child(hint)

	_god_button = Button.new()
	_god_button.flat = true
	_god_button.focus_mode = Control.FOCUS_NONE
	_god_button.custom_minimum_size = Vector2(230.0, 44.0)
	_god_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_god_button.add_theme_font_override("font", _font)
	_god_button.add_theme_font_size_override("font_size", 22)
	_god_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_god_button.pressed.connect(_on_god_button_pressed)
	column.add_child(_god_button)

	_god_status = Label.new()
	_god_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_god_status.add_theme_font_override("font", _font)
	_god_status.add_theme_font_size_override("font_size", 13)
	_god_status.add_theme_color_override("font_color", Color(0.8, 0.84, 0.92, 1.0))
	column.add_child(_god_status)

	var dev_heading := Label.new()
	dev_heading.text = "科研与解锁"
	dev_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dev_heading.add_theme_font_override("font", _font)
	dev_heading.add_theme_font_size_override("font_size", 18)
	column.add_child(dev_heading)

	var dev_grid := GridContainer.new()
	dev_grid.columns = 2
	dev_grid.add_theme_constant_override("h_separation", 10)
	dev_grid.add_theme_constant_override("v_separation", 6)
	column.add_child(dev_grid)

	var unlock_professions := _make_dev_action_button("解锁所有职业")
	unlock_professions.pressed.connect(_on_unlock_all_professions_pressed)
	dev_grid.add_child(unlock_professions)

	var unlock_heirlooms := _make_dev_action_button("解锁所有传家宝")
	unlock_heirlooms.pressed.connect(_on_unlock_all_heirlooms_pressed)
	dev_grid.add_child(unlock_heirlooms)

	var unlock_tree := _make_dev_action_button("解锁科技树全部支点")
	unlock_tree.pressed.connect(_on_unlock_tree_pressed)
	dev_grid.add_child(unlock_tree)

	var initialize := _make_dev_action_button("初始化科研")
	initialize.pressed.connect(_on_initialize_research_pressed)
	dev_grid.add_child(initialize)

	_dev_status = Label.new()
	_dev_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dev_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dev_status.add_theme_font_override("font", _font)
	_dev_status.add_theme_font_size_override("font_size", 13)
	_dev_status.add_theme_color_override("font_color", Color(0.78, 0.82, 0.9, 1.0))
	column.add_child(_dev_status)

	var module_heading := Label.new()
	module_heading.text = "添加模块到背包"
	module_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	module_heading.add_theme_font_override("font", _font)
	module_heading.add_theme_font_size_override("font_size", 18)
	column.add_child(module_heading)

	var module_row := HBoxContainer.new()
	module_row.alignment = BoxContainer.ALIGNMENT_CENTER
	module_row.add_theme_constant_override("separation", 12)
	column.add_child(module_row)

	# 用固定高度的 ItemList 代替 OptionButton 下拉框：
	# 下拉框的弹出层会随条目数变高，模块一多就会超出屏幕底部；
	# ItemList 自带滚动条，永远限制在面板内。
	_module_picker = ItemList.new()
	_module_picker.custom_minimum_size = Vector2(250.0, 120.0)
	_module_picker.add_theme_font_override("font", _font)
	_module_picker.add_theme_font_size_override("font_size", 16)
	module_row.add_child(_module_picker)

	_add_module_button = Button.new()
	_add_module_button.text = "添加"
	_add_module_button.flat = true
	_add_module_button.focus_mode = Control.FOCUS_NONE
	_add_module_button.custom_minimum_size = Vector2(90.0, 44.0)
	_add_module_button.add_theme_font_override("font", _font)
	_add_module_button.add_theme_font_size_override("font_size", 18)
	_add_module_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_add_module_button.pressed.connect(_on_add_module_pressed)
	module_row.add_child(_add_module_button)

	_module_status = Label.new()
	_module_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_module_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_module_status.add_theme_font_override("font", _font)
	_module_status.add_theme_font_size_override("font_size", 13)
	_module_status.add_theme_color_override("font_color", Color(0.78, 0.82, 0.9, 1.0))
	column.add_child(_module_status)

	var back := Button.new()
	back.text = "关闭"
	back.flat = true
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(180.0, 40.0)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.add_theme_font_override("font", _font)
	back.add_theme_font_size_override("font_size", 20)
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back.pressed.connect(close)
	column.add_child(back)

	_refresh_god_button()
	_refresh_dev_status()
	_refresh_module_picker()


func _make_dev_action_button(p_text: String) -> Button:
	var button := Button.new()
	button.text = p_text
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(150.0, 36.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 15)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button


func _refresh_dev_status() -> void:
	if _dev_status == null:
		return
	var profession_total := ProfessionCatalog.ALL.size()
	var profession_unlocked := 0
	for entry in ProfessionCatalog.ALL:
		if ResearchManager.is_profession_unlocked(String(entry.get("id", ""))):
			profession_unlocked += 1
	_dev_status.text = "职业 %d/%d　传家宝 %d/%d　科研 Lv.%d（已点亮 %d/%d）" % [
		profession_unlocked,
		profession_total,
		ResearchManager.get_owned_heirloom_count(),
		ResearchManager.get_heirlooms().size(),
		ResearchManager.get_level(),
		ResearchManager.get_clicked_count(),
		ResearchManager.get_node_count(),
	]


func _refresh_research_panels() -> void:
	for node in get_tree().get_nodes_in_group(&"research_panel"):
		if node.has_method(&"_rebuild_tree"):
			node.call(&"_rebuild_tree")
	# 职业选择面板若正开着，同步刷新职业/传家宝可用状态
	for node in get_tree().get_nodes_in_group(&"class_select_panel"):
		if not (node is CanvasItem) or not (node as CanvasItem).visible:
			continue
		if node.has_method(&"refresh_unlock_state"):
			node.call(&"refresh_unlock_state")


func _on_unlock_all_professions_pressed() -> void:
	var added := ResearchManager.debug_unlock_all_professions()
	_refresh_research_panels()
	_refresh_dev_status()
	_dev_status.text = "已解锁所有职业（本次新增 %d 个）" % added


func _on_unlock_all_heirlooms_pressed() -> void:
	var added := ResearchManager.debug_unlock_all_heirlooms()
	_refresh_research_panels()
	_refresh_dev_status()
	_dev_status.text = "已解锁所有传家宝（本次新增 %d 个）" % added


func _on_unlock_tree_pressed() -> void:
	var count := ResearchManager.debug_unlock_all_tree_nodes()
	_refresh_research_panels()
	_refresh_dev_status()
	_dev_status.text = "当前科技树全部支点已点亮（%d 个）" % count


func _on_initialize_research_pressed() -> void:
	ResearchManager.debug_initialize_progress()
	_refresh_research_panels()
	_refresh_dev_status()
	_dev_status.text = "科研进度已初始化：等级 1，点数 0，职业/传家宝/科技树已重置"


## 当前是否在沙盒（航行 / 组装）里；标题界面返回 null
func _get_active_sandbox() -> Node:
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method(&"load_scene"):
		return null
	return scene


## 从沙盒扫描到的全部非核心模块中重建滚动列表
func _refresh_module_picker() -> void:
	if _module_picker == null or _add_module_button == null or _module_status == null:
		return
	_module_picker.clear()
	_module_options.clear()

	var sandbox := _get_active_sandbox()
	if sandbox == null:
		_add_module_button.disabled = true
		_module_status.text = "进入游戏或组装场景后可用"
		return

	# 每次打开都重新扫描磁盘：运行期间新加入的模块配置也能立刻出现在列表里
	if sandbox.has_method(&"_load_raft_configs"):
		sandbox.call(&"_load_raft_configs")

	var raw_configs: Variant = sandbox.get(&"raft_configs")
	if raw_configs is Array:
		for item in raw_configs:
			if item is RaftConfig:
				var config := item as RaftConfig
				# 传送带等 price = 0 的模块不可购买，不进入开发者菜单的添加列表
				if config.price > 0.0:
					_module_options.append(config)
	_module_options.sort_custom(Callable(self, &"_sort_module_options"))

	for config in _module_options:
		_module_picker.add_item("%s（%d级）" % [config.display_name, config.level])

	var enabled := not _module_options.is_empty()
	_add_module_button.disabled = not enabled
	if not enabled:
		_module_status.text = "当前没有可用模块"
		return
	_module_picker.select(0)

	var run_data: Variant = sandbox.get(&"run_data")
	if run_data != null:
		_module_status.text = "当前背包：%d 个模块（列表可滚动）" % int(run_data.bag.size())
	else:
		_module_status.text = "选择模块后点击「添加」（列表可滚动）"


func _sort_module_options(p_a: RaftConfig, p_b: RaftConfig) -> bool:
	# 标签生产模块优先置顶：列表较长时避免被排到最底部看不见
	var a_is_tag := p_a.resource_path.contains("/tag_")
	var b_is_tag := p_b.resource_path.contains("/tag_")
	if a_is_tag != b_is_tag:
		return a_is_tag
	if p_a.level != p_b.level:
		return p_a.level < p_b.level
	return p_a.display_name < p_b.display_name


func _on_add_module_pressed() -> void:
	var sandbox := _get_active_sandbox()
	if sandbox == null:
		_module_status.text = "进入游戏或组装场景后才能添加模块"
		return
	var run_data: Variant = sandbox.get(&"run_data")
	if run_data == null:
		_module_status.text = "当前没有进行中的对局"
		return
	var selected := _module_picker.get_selected_items()
	if selected.is_empty():
		_module_status.text = "请先选择一个模块"
		return
	var index := int(selected[0])
	if index < 0 or index >= _module_options.size():
		_module_status.text = "请先选择一个模块"
		return

	var config := _module_options[index]
	run_data.bag.append(config)
	SaveManager.write(run_data.to_dict())

	# 组装场景里立即刷新背包显示；航行场景下次进入组装时会读到
	var active_scene: Variant = sandbox.get(&"active_scene")
	if active_scene != null and active_scene.has_method(&"refresh_bag_display"):
		active_scene.call(&"refresh_bag_display")

	_module_status.text = "已添加：%s（背包共 %d 个）" % [config.display_name, int(run_data.bag.size())]
