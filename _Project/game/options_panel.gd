class_name OptionsPanel
extends Control
## 音量选项面板：音乐 / 音效两个滑块。
## 主界面与游戏内（组装界面）共用本组件，保证两处调节的是同一份 AudioManager 全局音量，
## 样式与交互也一致。Esc 在 `_input` 里吃掉并关闭，避免穿透到下层场景
## （组装界面的 Esc 是「返回航行」，不拦截就会直接切走）。

signal closed

## 中文字体候选：默认主题字体不含中文字形，不指定会显示成方块
const FONT_NAMES: Array[String] = [
	"Microsoft YaHei UI",
	"Microsoft YaHei",
	"SimHei",
	"PingFang SC",
	"Noto Sans CJK SC",
	"WenQuanYi Micro Hei",
	"Arial Unicode MS",
]
const PANEL_MIN_WIDTH: float = 620.0
const BACK_BUTTON_SIZE := Vector2(220.0, 72.0)

var _font: SystemFont
var _music_slider: HSlider
var _sfx_slider: HSlider
var _music_value: Label
var _sfx_value: Label


func _ready() -> void:
	# 必须连 offsets 一起重置：只 set_anchors_preset 时本节点尺寸会停在 0，
	# 面板贴左上角、遮罩也盖不满屏幕（标题菜单的其他面板同理）
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 高于商店 / 喷口按键面板（100）与标题菜单，打开时盖住它们
	z_index = 200
	visible = false
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(FONT_NAMES)
	_build_ui()


## 打开并同步当前音量。**先同步再显示**，避免滑块的旧值在打开瞬间写回 AudioManager
func open() -> void:
	_sync_from_audio()
	visible = true


func close() -> void:
	if not visible:
		return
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


func _sync_from_audio() -> void:
	if _music_slider == null or _sfx_slider == null:
		return
	_music_slider.set_value_no_signal(roundf(AudioManager.get_music_volume() * 100.0))
	_sfx_slider.set_value_no_signal(roundf(AudioManager.get_sfx_volume() * 100.0))
	_music_value.text = "%d%%" % int(_music_slider.value)
	_sfx_value.text = "%d%%" % int(_sfx_slider.value)


## 全屏遮罩 + 居中音量面板。**用代码搭而不是新建 .tscn**：与标题其它面板同一套做法
func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 吃掉鼠标点击：面板打开时不能点到底下的菜单/拼船界面
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_MIN_WIDTH, 0.0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 28)
	margin.add_child(column)

	var heading := Label.new()
	heading.text = "选项"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font", _font)
	heading.add_theme_font_size_override("font_size", 36)
	column.add_child(heading)

	var music_row := _make_volume_row("音乐", Callable(AudioManager, "set_music_volume"))
	column.add_child(music_row["row"])
	_music_slider = music_row["slider"] as HSlider
	_music_value = music_row["value"] as Label

	var sfx_row := _make_volume_row("音效", Callable(AudioManager, "set_sfx_volume"))
	column.add_child(sfx_row["row"])
	_sfx_slider = sfx_row["slider"] as HSlider
	_sfx_value = sfx_row["value"] as Label

	var back := Button.new()
	back.text = "返回"
	back.flat = true
	back.custom_minimum_size = BACK_BUTTON_SIZE
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.add_theme_font_override("font", _font)
	back.add_theme_font_size_override("font_size", 28)
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back.pressed.connect(close)
	column.add_child(back)

	_sync_from_audio()


## 一行音量调节：名称 + 滑块（0~100）+ 百分比。
## 返回 {"row": HBoxContainer, "slider": HSlider, "value": Label}，供调用方存引用
func _make_volume_row(p_name: String, p_setter: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)

	var name_label := Label.new()
	name_label.text = p_name
	name_label.custom_minimum_size = Vector2(80.0, 0.0)
	name_label.add_theme_font_override("font", _font)
	name_label.add_theme_font_size_override("font_size", 24)
	row.add_child(name_label)

	# 界面上用 0~100 的整数百分比，传给 AudioManager 前再除以 100：
	# 玩家看到的是「音量百分比」，内部存的是线性音量，两边不要混
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(0.0, 32.0)
	row.add_child(slider)

	var value_label := Label.new()
	value_label.custom_minimum_size = Vector2(72.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_font_override("font", _font)
	value_label.add_theme_font_size_override("font_size", 22)
	row.add_child(value_label)

	slider.value_changed.connect(func(p_new_value: float) -> void:
		value_label.text = "%d%%" % int(p_new_value)
		p_setter.call(p_new_value / 100.0)
	)
	return {"row": row, "slider": slider, "value": value_label}