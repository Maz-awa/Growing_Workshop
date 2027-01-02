extends Control
## 航行暂停菜单：按 ESC 打开，**战斗中也可以打开**。
##
## 菜单自己负责暂停 / 恢复整棵场景树（`SceneTree.paused`），所以本节点必须
## `PROCESS_MODE_ALWAYS`，否则暂停后连 ESC 与按钮点击都收不到。
## 场景只负责在打开时告诉菜单「现在能不能进组装」，并接住进入组装 /
## 返回主界面的信号；切场景、落盘这些业务动作留在场景里，菜单不碰存档。

signal resume_pressed
signal assemble_pressed
signal return_title_pressed

## 中文字体候选：默认主题字体不含中文字形，不指定会把中文显示成方块
const FONT_NAMES: Array[String] = [
	"Microsoft YaHei UI",
	"Microsoft YaHei",
	"SimHei",
	"PingFang SC",
	"Noto Sans CJK SC",
	"WenQuanYi Micro Hei",
	"Arial Unicode MS",
]
const PANEL_MIN_WIDTH: float = 420.0
const BUTTON_SIZE := Vector2(280.0, 56.0)
const BUTTON_FONT_SIZE: int = 24

var _font: SystemFont
var _assemble_button: Button
var _assemble_hint: Label
## 本次打开是否由本菜单暂停了场景树。关闭时只恢复由自己造成的那次暂停：
## 如果打开前树已经被别处暂停（例如图鉴），不能替别人解除
var _paused_tree: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 暂停期间也要能接收 ESC 与按钮点击，所以整棵菜单常驻处理
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 250
	visible = false
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(FONT_NAMES)
	_build_ui()


## 打开菜单。p_can_assemble=false 时「进入组装」置灰并显示原因（战斗中 / 选奖励时）
func open(p_can_assemble: bool = true) -> void:
	if visible:
		return
	_set_assemble_enabled(p_can_assemble)
	_paused_tree = not get_tree().paused
	if _paused_tree:
		get_tree().paused = true
	visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	if _paused_tree:
		get_tree().paused = false
	_paused_tree = false


func is_open() -> bool:
	return visible


## 暂停中只有本节点（ALWAYS）能收到输入：ESC = 继续游戏。
## 必须吃掉事件，否则解暂停后同一帧的 `ui_cancel` 会再次触发场景打开菜单
func _input(p_event: InputEvent) -> void:
	if not visible:
		return
	var key := p_event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_on_resume_pressed()


func _on_resume_pressed() -> void:
	close()
	resume_pressed.emit()


func _on_assemble_pressed() -> void:
	if _assemble_button.disabled:
		return
	# 先关菜单解除暂停，再交给场景走「保存 → 切到组装」
	close()
	assemble_pressed.emit()


func _on_return_title_pressed() -> void:
	# 先关菜单解除暂停，再交给场景落盘切标题；标题界面不能在暂停状态下载入
	close()
	return_title_pressed.emit()


func _set_assemble_enabled(p_can_assemble: bool) -> void:
	if _assemble_button != null:
		_assemble_button.disabled = not p_can_assemble
	if _assemble_hint != null:
		_assemble_hint.visible = not p_can_assemble


## 全屏遮罩 + 居中面板。用代码搭而不是新建 .tscn：与其它游戏内面板同一套做法
func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 吃掉鼠标点击：菜单打开时不能点到底下的场景 UI
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_MIN_WIDTH, 0.0)
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	var heading := Label.new()
	heading.text = "菜单"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font", _font)
	heading.add_theme_font_size_override("font_size", 36)
	heading.add_theme_color_override("font_color", Color(1.0, 0.9, 0.62))
	column.add_child(heading)

	var subtitle := Label.new()
	subtitle.text = "游戏已暂停"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_override("font", _font)
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", Color(0.76, 0.8, 0.9))
	column.add_child(subtitle)

	column.add_child(_make_button("继续游戏", _on_resume_pressed))

	_assemble_button = _make_button("进入组装", _on_assemble_pressed)
	column.add_child(_assemble_button)

	_assemble_hint = Label.new()
	_assemble_hint.text = "战斗或选择奖励期间无法进入组装"
	_assemble_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_assemble_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_assemble_hint.custom_minimum_size = Vector2(280.0, 0.0)
	_assemble_hint.add_theme_font_override("font", _font)
	_assemble_hint.add_theme_font_size_override("font_size", 14)
	_assemble_hint.add_theme_color_override("font_color", Color(0.8, 0.82, 0.9))
	_assemble_hint.visible = false
	column.add_child(_assemble_hint)

	var return_button := _make_button("返回主界面", _on_return_title_pressed)
	column.add_child(return_button)

	var footer := Label.new()
	footer.text = "按 ESC 关闭菜单 · 返回主界面会自动保存进度"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.custom_minimum_size = Vector2(280.0, 0.0)
	footer.add_theme_font_override("font", _font)
	footer.add_theme_font_size_override("font_size", 13)
	footer.add_theme_color_override("font_color", Color(0.62, 0.67, 0.76))
	column.add_child(footer)


func _make_button(p_text: String, p_callback: Callable) -> Button:
	var button := Button.new()
	button.text = p_text
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = BUTTON_SIZE
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	button.pressed.connect(p_callback)
	return button


func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.065, 0.075, 0.105, 0.98)
	style.border_color = Color(0.32, 0.36, 0.44, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	return style
