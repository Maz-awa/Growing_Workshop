class_name ShopPanel
extends Control
## 模块商店：全屏覆盖面板，列出所有 price > 0 的模块
##
## 与 ThrusterKeyPanel 同一个套路：全屏遮罩、外部注入数据、关闭时回调。
## **不做随机货架**：一次性列全列表更简单，随机货架要先定义「什么时候刷新」，
## 那是另一个设计问题
##
## **买来的模块只进 bag，不自动摆上船**：铺垫与「开局送 3 块」同一口径，
## 摆放是玩家的动作。自动塞进 layout 还得算空位，算错了就是叠在一起的模块

## 每格按钮的尺寸与间距
const SLOT_SIZE := Vector2(196.0, 108.0)
const SLOT_GAP: float = 10.0
const COLUMNS: int = 4
## 面板框占屏幕的比例
const FRAME_WIDTH_RATIO: float = 0.82
const FRAME_HEIGHT_RATIO: float = 0.84

const COLOR_DIM := Color(0.0, 0.0, 0.0, 0.72)
const COLOR_FRAME := Color(0.13, 0.14, 0.17, 0.98)
const COLOR_AFFORD := Color(0.22, 0.32, 0.4, 1.0)
const COLOR_TEXT := Color(0.92, 0.94, 0.96, 1.0)
const COLOR_PRICE := Color(1.0, 0.9, 0.45, 1.0)

## 由外部注入
var run_data: RunData
var configs: Array[RaftConfig] = []
## 购买成功或关闭时通知外部（刷新金币标签、放开拼船输入）
var on_changed: Callable

var _grid: GridContainer
var _gold_label: Label


func _ready() -> void:
	_build_ui()


func open() -> void:
	visible = true
	_rebuild()


func close() -> void:
	visible = false
	if on_changed.is_valid():
		on_changed.call()


## 面板自己不填底色、只铺一层暗罩：全屏遮罩会把后面的世界压黑，
## 这正是「弹出」的视觉表达。`mouse_filter = STOP` 让点框外也能关
func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 必须压过 raft.tscn 里 Center 的 z_index = 10，树序压不住
	z_index = 100
	visible = false

	var dim := ColorRect.new()
	dim.color = COLOR_DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var viewport := Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	)
	var frame_size := Vector2(
		viewport.x * FRAME_WIDTH_RATIO,
		viewport.y * FRAME_HEIGHT_RATIO
	)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = frame_size
	frame.size = frame_size
	frame.position = (viewport - frame_size) * 0.5
	frame.add_theme_stylebox_override("panel", _make_frame_style())
	add_child(frame)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	frame.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	# ---- 标题行 ----
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)

	var title := Label.new()
	title.text = "模块商店"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	header.add_child(title)

	_gold_label = Label.new()
	_gold_label.add_theme_font_size_override("font_size", 18)
	_gold_label.add_theme_color_override("font_color", COLOR_PRICE)
	_gold_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_gold_label)

	var close_button := Button.new()
	close_button.text = "关闭"
	close_button.custom_minimum_size = Vector2(88.0, 32.0)
	close_button.pressed.connect(close)
	header.add_child(close_button)

	# ---- 商品网格 ----
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", int(SLOT_GAP))
	_grid.add_theme_constant_override("v_separation", int(SLOT_GAP))
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)


func _make_frame_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_FRAME
	style.border_color = Color(0.4, 0.45, 0.52, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	return style


## 重建整个网格。**每次重建都按当前金币重算按钮可用状态**：
## 只在打开时算一次不够——面板开着的时候转化模块每物理帧都在结算金币，
## 玩家看到的按钮状态会和真实金币脱节
func _rebuild() -> void:
	if _grid == null:
		return

	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()

	_gold_label.text = "金币 %d" % int(RunData.gold)

	for config in configs:
		if config == null or config.price <= 0.0:
			continue
		_grid.add_child(_make_slot(config))


func _make_slot(p_config: RaftConfig) -> Button:
	var affordable := RunData.gold >= p_config.price

	var button := Button.new()
	button.custom_minimum_size = SLOT_SIZE
	# 两行文字：名称 + 价格
	button.text = "%s\n¥%d" % [p_config.display_name, int(p_config.price)]
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", COLOR_TEXT)
	# 买不起就禁用：灰掉比「点了没反应」清楚
	button.disabled = not affordable
	if affordable:
		button.add_theme_stylebox_override("normal", _make_slot_style(COLOR_AFFORD))
		button.pressed.connect(_buy.bind(p_config))

	return button


func _make_slot_style(p_bg: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = p_bg
	style.border_color = Color(0.4, 0.46, 0.54, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


## 买一块模块
## **判据只看 spend_gold 的返回值**，面板不自己再算一遍「够不够」：
## 两处各算一遍迟早有一处忘了重算，玩家点了没反应还查不出原因
func _buy(p_config: RaftConfig) -> void:
	if run_data == null or p_config == null or p_config.price <= 0.0:
		return
	if not RunData.spend_gold(p_config.price):
		return

	run_data.bag.append(p_config)
	# 立刻落盘：买了东西没存，退出就白花钱，而玩家会以为存档坏了
	SaveManager.write(run_data.to_dict())

	_rebuild()
	if on_changed.is_valid():
		on_changed.call()


## 点击遮罩外部关闭。只有暗罩区域收得到（框里由框自己 stop）
func _gui_input(p_event: InputEvent) -> void:
	if p_event is InputEventMouseButton:
		var mb := p_event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			close()
			accept_event()