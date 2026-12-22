extends Node
## 开发者菜单（全局单例，autoload 名 `DevMenu`）
##
## 入口有两个：
## - 标题界面左下角的「开发者」按钮；
## - 游戏内任意时刻按 F2（航行 / 组装都能开）。
##
## 目前只有一个开关「无敌模式」：打开后玩家船不承受任何伤害。
## 状态只保存在本次进程里，不写存档、重启即恢复关闭，避免调试完忘记关掉。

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
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	margin.add_child(column)

	var heading := Label.new()
	heading.text = "开发者菜单"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font", _font)
	heading.add_theme_font_size_override("font_size", 34)
	column.add_child(heading)

	var hint := Label.new()
	hint.text = "按 F2 随时打开 / 关闭，Esc 关闭"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_override("font", _font)
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.75, 0.78, 0.88, 1.0))
	column.add_child(hint)

	_god_button = Button.new()
	_god_button.flat = true
	_god_button.focus_mode = Control.FOCUS_NONE
	_god_button.custom_minimum_size = BUTTON_SIZE
	_god_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_god_button.add_theme_font_override("font", _font)
	_god_button.add_theme_font_size_override("font_size", 26)
	_god_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_god_button.pressed.connect(_on_god_button_pressed)
	column.add_child(_god_button)

	_god_status = Label.new()
	_god_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_god_status.add_theme_font_override("font", _font)
	_god_status.add_theme_font_size_override("font_size", 15)
	_god_status.add_theme_color_override("font_color", Color(0.8, 0.84, 0.92, 1.0))
	column.add_child(_god_status)

	var back := Button.new()
	back.text = "关闭"
	back.flat = true
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(200.0, 52.0)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.add_theme_font_override("font", _font)
	back.add_theme_font_size_override("font_size", 24)
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back.pressed.connect(close)
	column.add_child(back)

	_refresh_god_button()
