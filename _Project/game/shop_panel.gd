class_name ShopPanel
extends Control
## 模块商店：全屏覆盖面板，货架槽位数由商店等级与随机奖励装置决定
##
## 与 ThrusterKeyPanel 同一个套路：全屏遮罩、外部注入数据、关闭时回调。
## 所有商店数据统一走注入的 `shop_state`（ShopState）：
##   - 普通组装场景注入 RunData 本身（它的父类就是 ShopState，代表波次商店）；
##   - 据点组装场景注入 `RunData.outpost_shops[outpost_id]`，
##     货架、刷新次数/费用、等级、升级费用全部与波次商店和其他据点隔离。
## 货架跨场景、读档都不丢：波次商店每次正常波次清场免费自动刷新一次；
## 据点商店绝不随波次自动刷新。玩家可以点「刷新」重抽。
## 商店等级 shop_level 默认 1，最高 Lv.5：右侧边栏升级，顶部显示各等级木筏刷新概率。
##
## 分类来自各模块 .tres 的 `category`（见 CATEGORIES / CATEGORY_HINTS），
## 分类栏只负责筛选**当前货架**，不改变商品本身；新加模块只要在 .tres 里
## 写上分类和说明就能进随机池
##
## **买来的模块只进 bag，不自动摆上船**：铺垫与「开局送 3 块」同一口径，
## 摆放是玩家的动作。自动塞进 layout 还得算空位，算错了就是叠在一起的模块
## **买走一格会售罄**：该槽位置空，直到手动刷新或波次清场补货；
## 这样才能让「10 件随机货架」真的有限，而不是换个方式无限进货

## 分类栏的顺序；「全部」是筛选项，不是模块自己的分类
const CATEGORIES: Array[String] = ["全部", "武器", "超级武器", "功能", "护盾", "推进"]
## 分类栏下方的一行提示
const CATEGORY_HINTS := {
	"全部": "本轮随机货架 · 点分类栏筛选",
	"武器": "负责开火：发射、强化或改造弹药",
	"超级武器": "昂贵的大杀器：吃大量弹药，一次放出一整套大范围攻击（每船最多装 3 种、每种限 1 个）",
	"功能": "改变弹药的路径、数量，或把弹药换成金币",
	"护盾": "把弹药变成护盾，或用防御模块挡子弹、封锁敌人攻击",
	"推进": "绑定按键后推进，消耗弹药充能",
}
## 模块没写分类（或写了未知分类）时归到这一类
const FALLBACK_CATEGORY := "功能"
## 教程要求买的两件模块必须出现在货架里，否则新档教程会卡死在「买小推进器 + 普通」
## 那一句（购买判据现在按这两件逐项检查）。
## 只保证「初始抽」与「教程期手动刷新」，波次自动刷新发生在教程结束后
const TUTORIAL_REQUIRED_OFFERS: Array[String] = [
	"res://_Project/raft/rafts/small_thruster_raft/small_thruster_raft_config.tres",
	"res://_Project/raft/rafts/basic_raft/basic_raft_config.tres",
]

## 每格卡片的尺寸与间距（宽度由 GridContainer 均分）
const SLOT_SIZE := Vector2(180.0, 196.0)
## 卡片里模块预览视口的尺寸
const PREVIEW_SIZE := Vector2i(160, 70)
const SLOT_GAP: float = 10.0
## 商品网格列数（右侧有升级边栏，4×180 + 3×10 = 750，刚好放进左侧内容区）
const COLUMNS: int = 4
## 右侧升级边栏宽度
const SIDEBAR_WIDTH: float = 170.0
## 面板框占屏幕的比例
const FRAME_WIDTH_RATIO: float = 0.86
const FRAME_HEIGHT_RATIO: float = 0.86

const COLOR_DIM := Color(0.0, 0.0, 0.0, 0.72)
const COLOR_FRAME := Color(0.13, 0.14, 0.17, 0.98)
const COLOR_CARD := Color(0.20, 0.24, 0.30, 1.0)
const COLOR_CARD_HOVER := Color(0.26, 0.34, 0.44, 1.0)
const COLOR_CARD_PRESSED := Color(0.17, 0.24, 0.32, 1.0)
const COLOR_CARD_DISABLED := Color(0.15, 0.16, 0.19, 1.0)
const COLOR_CARD_BORDER := Color(0.36, 0.42, 0.50, 1.0)
const COLOR_CARD_BORDER_HOVER := Color(0.55, 0.78, 0.98, 1.0)
const COLOR_CARD_BORDER_DISABLED := Color(0.24, 0.26, 0.30, 1.0)
const COLOR_TEXT := Color(0.92, 0.94, 0.96, 1.0)
const COLOR_MUTED := Color(0.62, 0.68, 0.78, 1.0)
const COLOR_DESC := Color(0.72, 0.76, 0.84, 1.0)
const COLOR_PRICE := Color(1.0, 0.9, 0.45, 1.0)
const COLOR_TAB := Color(0.18, 0.20, 0.25, 1.0)
const COLOR_TAB_HOVER := Color(0.24, 0.28, 0.35, 1.0)
const COLOR_TAB_PRESSED := Color(0.22, 0.42, 0.56, 1.0)
const COLOR_TAB_BORDER := Color(0.32, 0.36, 0.44, 1.0)
const COLOR_TAB_BORDER_PRESSED := Color(0.55, 0.85, 1.0, 1.0)

## 由外部注入。run_data 管金币 / 背包 / 教程状态与存档；
## shop_state 管当前展示的商店状态（波次商店或某个据点商店）。
var run_data: RunData
var configs: Array[RaftConfig] = []
var shop_state: ShopState
## 据点商店的稳定 id；空串表示波次商店。供 RunData 的据点货架辅助方法使用。
var outpost_id: String = ""
## 是否据点商店。用于关闭波次商店专属的教程限制，并显示不同标题。
var is_outpost_shop: bool = false
## 面板标题；由 BuildScene 按波次 / 据点名称注入
var shop_title: String = "模块商店"
## 购买成功或关闭时通知外部（刷新金币标签、放开拼船输入）
var on_changed: Callable
## 按 RaftConfig 造一个模块实例的工厂（由 build_scene 注入 instantiate_prefab）；
## 没注入时退回 config.prefab_scene 直接实例化
var preview_factory: Callable

## 当前选中的分类（「全部」或 CATEGORIES 里的一类）
var _category: String = "全部"
## 分类名 -> 分类按钮
var _tab_buttons: Dictionary = {}
## 程序里改按钮按下状态时也可能触发 toggled，用它避免递归刷新
var _syncing_tabs: bool = false

var _grid: GridContainer
var _title_label: Label
var _gold_label: Label
var _hint_label: Label
var _count_label: Label
var _refresh_button: Button
var _prob_label: Label
var _shop_level_label: Label
var _upgrade_info_label: Label
var _upgrade_button: Button
## 商品区的滚动容器。翻页靠它：滚轮、右侧滚动条，**以及按住面板空白处上下拖**
var _scroll: ScrollContainer
## 面板框在本地坐标里的矩形：用来区分「点在框外 = 关闭」和「点在框内 = 拖拽滚动」
var _frame_rect: Rect2 = Rect2()
## 面板框节点（开合动画用）
var _frame: PanelContainer
## 拖拽滚动的状态
var _dragging: bool = false
var _drag_origin: Vector2 = Vector2.ZERO
var _drag_scroll_start: int = 0


func _ready() -> void:
	_build_ui()


## 当前真正读写的商店状态。波次商店是 RunData 自身；据点商店是独立 ShopState。
func _state() -> ShopState:
	if shop_state != null:
		return shop_state
	return run_data


func open() -> void:
	visible = true
	if _title_label != null:
		_title_label.text = shop_title
	# 新档 / 旧档 / 首次访问据点没有货架时补一次初始货架；初始抽免费，不算手动刷新次数
	if run_data != null and _ensure_offers():
		SaveManager.write(run_data.to_dict())
	_rebuild(true)
	UiAnim.pop_in(_frame)


## 初始货架补全。据点商店走 RunData 的排除逻辑，保证与波次商店、其他据点不撞货。
func _ensure_offers() -> bool:
	if is_outpost_shop and run_data != null:
		return run_data.ensure_outpost_shop_offers(outpost_id, configs)
	var state := _state()
	if state == null:
		return false
	return state.ensure_shop_offers(configs, _tutorial_required_paths())


func close() -> void:
	visible = false
	_dragging = false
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
	# **PASS 而不是 STOP**：框内空白处的点击要能冒泡到本节点，
	# 用来做「按住拖动商品列表」；按钮与分类栏自己仍是 STOP，优先吃掉自己的点击
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.add_theme_stylebox_override("panel", _make_frame_style())
	add_child(frame)
	_frame = frame
	_frame_rect = Rect2(frame.position, frame_size)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.add_child(margin)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(body)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(column)

	# ---- 标题行 ----
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)

	var title := Label.new()
	title.text = shop_title
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	header.add_child(title)
	_title_label = title

	_gold_label = Label.new()
	_gold_label.add_theme_font_size_override("font_size", 18)
	_gold_label.add_theme_color_override("font_color", COLOR_PRICE)
	_gold_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_gold_label)

	_refresh_button = Button.new()
	_refresh_button.focus_mode = Control.FOCUS_NONE
	_refresh_button.custom_minimum_size = Vector2(168.0, 32.0)
	_refresh_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_refresh_button.add_theme_font_size_override("font_size", 15)
	_refresh_button.tooltip_text = "刷新随机模块"
	_refresh_button.pressed.connect(_refresh)
	header.add_child(_refresh_button)

	var close_button := Button.new()
	close_button.text = "关闭"
	close_button.custom_minimum_size = Vector2(88.0, 32.0)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.pressed.connect(close)
	header.add_child(close_button)

	# ---- 顶部：各等级刷新概率 ----
	_prob_label = Label.new()
	_prob_label.add_theme_font_size_override("font_size", 13)
	_prob_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.55, 1.0))
	_prob_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prob_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prob_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_prob_label)

	# ---- 分类栏 ----
	var tab_group := ButtonGroup.new()
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	tabs.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(tabs)
	for cat in CATEGORIES:
		var tab := Button.new()
		tab.text = cat
		tab.toggle_mode = true
		tab.button_group = tab_group
		tab.focus_mode = Control.FOCUS_NONE
		tab.custom_minimum_size = Vector2(0.0, 34.0)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tab.add_theme_font_size_override("font_size", 15)
		tab.add_theme_color_override("font_color", COLOR_TEXT)
		tab.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
		tab.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 1.0, 1.0))
		tab.add_theme_color_override("font_hover_pressed_color", Color(1.0, 1.0, 1.0, 1.0))
		tab.add_theme_stylebox_override("normal", _make_tab_style(COLOR_TAB, COLOR_TAB_BORDER))
		tab.add_theme_stylebox_override("hover", _make_tab_style(COLOR_TAB_HOVER, COLOR_CARD_BORDER_HOVER))
		tab.add_theme_stylebox_override("pressed", _make_tab_style(COLOR_TAB_PRESSED, COLOR_TAB_BORDER_PRESSED))
		tab.add_theme_stylebox_override("hover_pressed", _make_tab_style(COLOR_TAB_PRESSED, COLOR_TAB_BORDER_PRESSED))
		tab.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		tab.toggled.connect(_on_tab_toggled.bind(cat))
		tabs.add_child(tab)
		_tab_buttons[cat] = tab

	# ---- 提示行：分类说明 + 件数 ----
	var hint_row := HBoxContainer.new()
	hint_row.add_theme_constant_override("separation", 12)
	hint_row.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(hint_row)

	_hint_label = Label.new()
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", COLOR_MUTED)
	_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_row.add_child(_hint_label)

	_count_label = Label.new()
	_count_label.add_theme_font_size_override("font_size", 13)
	_count_label.add_theme_color_override("font_color", COLOR_MUTED)
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_row.add_child(_count_label)

	# ---- 商品网格 ----
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	# PASS：滚轮它自己处理，鼠标拖动则冒泡上去交给本节点做整面拖拽
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(scroll)
	_scroll = scroll

	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", int(SLOT_GAP))
	_grid.add_theme_constant_override("v_separation", int(SLOT_GAP))
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 空白（按钮之间的缝）也不吃点击，拖拽才有地方下手
	_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(_grid)

	_build_sidebar(body)


## 右侧升级边栏：当前等级、下一级货架格数、升级按钮
func _build_sidebar(p_parent: Container) -> void:
	var sidebar := PanelContainer.new()
	sidebar.custom_minimum_size = Vector2(SIDEBAR_WIDTH, 0.0)
	sidebar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.mouse_filter = Control.MOUSE_FILTER_STOP
	sidebar.add_theme_stylebox_override("panel", _make_sidebar_style())
	p_parent.add_child(sidebar)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	sidebar.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var heading := Label.new()
	heading.text = "商店升级"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 18)
	heading.add_theme_color_override("font_color", COLOR_TEXT)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(heading)

	_shop_level_label = Label.new()
	_shop_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shop_level_label.add_theme_font_size_override("font_size", 16)
	_shop_level_label.add_theme_color_override("font_color", COLOR_PRICE)
	_shop_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_shop_level_label)

	_upgrade_info_label = Label.new()
	_upgrade_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_upgrade_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_upgrade_info_label.custom_minimum_size = Vector2(SIDEBAR_WIDTH - 24.0, 0.0)
	_upgrade_info_label.add_theme_font_size_override("font_size", 13)
	_upgrade_info_label.add_theme_color_override("font_color", COLOR_MUTED)
	_upgrade_info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_upgrade_info_label)

	_upgrade_button = Button.new()
	_upgrade_button.text = "升级商店"
	_upgrade_button.focus_mode = Control.FOCUS_NONE
	_upgrade_button.custom_minimum_size = Vector2(0.0, 44.0)
	_upgrade_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_upgrade_button.add_theme_font_size_override("font_size", 16)
	_upgrade_button.pressed.connect(_on_upgrade_pressed)
	column.add_child(_upgrade_button)

	var hint := Label.new()
	hint.text = "首次升级：货架 +2\n此后每次升级：货架 +1\n最高等级 Lv.%d" % ShopState.SHOP_LEVEL_MAX
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(SIDEBAR_WIDTH - 24.0, 0.0)
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.55, 0.58, 0.66, 1.0))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(hint)


func _make_sidebar_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.11, 0.14, 0.98)
	style.border_color = COLOR_TAB_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	return style


func _make_frame_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_FRAME
	style.border_color = Color(0.4, 0.45, 0.52, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	return style


func _make_tab_style(p_bg: Color, p_border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = p_bg
	style.border_color = p_border
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style


func _on_tab_toggled(p_pressed: bool, p_category: String) -> void:
	if _syncing_tabs or not p_pressed:
		return
	if _category == p_category:
		return
	_category = p_category
	_rebuild(true)


## 把按钮按下状态同步到当前分类。用 set_pressed_no_signal 避免触发 toggled
func _sync_tabs() -> void:
	_syncing_tabs = true
	for cat in _tab_buttons:
		var tab: Button = _tab_buttons[cat]
		tab.set_pressed_no_signal(cat == _category)
	_syncing_tabs = false


## 模块实际归到哪一类：没写或写错都落到 FALLBACK_CATEGORY
func _category_of(p_config: RaftConfig) -> String:
	var cat := p_config.category.strip_edges()
	if cat == "" or cat == "全部" or not CATEGORIES.has(cat):
		return FALLBACK_CATEGORY
	return cat


## 教程期间必须走到“请点击升级”那一句才允许升级
func _tutorial_upgrade_locked() -> bool:
	if is_outpost_shop or run_data == null \
			or not SaveManager.is_tutorial_mode() or run_data.tutorial_done:
		return false
	return run_data.tutorial_step < Sandbox.LINE_UPGRADE_SHOP


## 教程是否正停在“点击升级”这一句
func _tutorial_at_upgrade_step() -> bool:
	return not is_outpost_shop and run_data != null \
		and SaveManager.is_tutorial_mode() \
		and not run_data.tutorial_done \
		and run_data.tutorial_step == Sandbox.LINE_UPGRADE_SHOP


## 教程发放金币/推进句子后，刷新升级按钮和金币显示（不重抽货架）
func refresh_tutorial_state() -> void:
	if _grid != null:
		_rebuild(false)


## 刷新顶部概率文本与右侧升级信息
func _refresh_shop_level_ui() -> void:
	var state := _state()
	if state == null:
		if _prob_label != null:
			_prob_label.text = "当前刷新概率：-"
		if _shop_level_label != null:
			_shop_level_label.text = "当前等级：-"
		if _upgrade_info_label != null:
			_upgrade_info_label.text = ""
		if _upgrade_button != null:
			_upgrade_button.disabled = true
		return

	var probabilities := state.get_shop_level_probabilities()
	var parts: Array[String] = []
	for i in probabilities.size():
		parts.append("%d级 %.1f%%" % [i + 1, probabilities[i] * 100.0])
	if _prob_label != null:
		_prob_label.text = "当前刷新概率：%s" % "　".join(parts)

	var is_max_level := state.shop_level >= ShopState.SHOP_LEVEL_MAX
	if _shop_level_label != null:
		_shop_level_label.text = "当前等级：Lv.%d%s" % [
			state.shop_level, "（已满级）" if is_max_level else ""
		]
	var upgrade_cost := state.shop_upgrade_cost()
	if _upgrade_info_label != null:
		if is_max_level:
			_upgrade_info_label.text = "商店等级已达上限 Lv.%d" % ShopState.SHOP_LEVEL_MAX
		else:
			var next_level := state.shop_level + 1
			_upgrade_info_label.text = "升级到 Lv.%d：货架 %d 格" % [
				next_level,
				RunModifiers.shop_offer_count(next_level),
			]
	if _upgrade_button != null:
		var tutorial_locked := _tutorial_upgrade_locked()
		# 教程升级句兜底：即使玩家先花掉了金币，也允许点击时补足
		var tutorial_ready := _tutorial_at_upgrade_step()
		var can_upgrade := not tutorial_locked and not is_max_level \
			and (RunData.gold >= upgrade_cost or tutorial_ready)
		_upgrade_button.text = "已满级" if is_max_level else "升级商店 ¥%d" % upgrade_cost
		_upgrade_button.disabled = not can_upgrade
		_upgrade_button.mouse_default_cursor_shape = (
			Control.CURSOR_POINTING_HAND if can_upgrade else Control.CURSOR_ARROW
		)
		_upgrade_button.tooltip_text = "完成当前教程步骤后可升级" if tutorial_locked else ""


## 点击升级：扣费并提升商店等级；不重新抽取当前货架，随后落盘
func _on_upgrade_pressed() -> void:
	var state := _state()
	if state == null or _tutorial_upgrade_locked():
		return
	if state.shop_level >= ShopState.SHOP_LEVEL_MAX:
		return
	# 教程升级句保证操作能执行：点击时仍不足则先补足
	var cost := state.shop_upgrade_cost()
	if _tutorial_at_upgrade_step() and RunData.gold < float(cost):
		RunData.add_gold(float(cost) - RunData.gold)
		SaveManager.write(run_data.to_dict())
	# 金币全局唯一入口；商店状态只负责应用升级（据点之间等级独立）
	if not RunData.spend_gold(float(cost)):
		return
	if not state.apply_shop_upgrade():
		return
	SaveManager.write(run_data.to_dict())
	_rebuild(false)


## 重建分类计数与当前分类的商品网格。**每次重建都按当前金币重算按钮可用状态**：
## 只在打开时算一次不够——面板开着的时候转化模块每物理帧都在结算金币，
## 玩家看到的按钮状态会和真实金币脱节
func _rebuild(p_reset_scroll: bool = false) -> void:
	if _grid == null:
		return

	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()

	_gold_label.text = "金币 %d" % int(RunData.gold)
	_sync_tabs()
	_refresh_shop_level_ui()

	# 当前货架（有效且未售出的槽位）。**只遍历当前货架，不再遍历整个 configs**：
	# 货架以外的东西本轮商店不卖
	var offered: Array[RaftConfig] = _offered_configs()
	var counts := {}
	for config in offered:
		var cat := _category_of(config)
		counts[cat] = int(counts.get(cat, 0)) + 1
	for cat in CATEGORIES:
		var tab: Button = _tab_buttons.get(cat)
		if tab == null:
			continue
		var n := offered.size() if cat == "全部" else int(counts.get(cat, 0))
		tab.text = "%s %d" % [cat, n]

	var items: Array[RaftConfig] = []
	for config in offered:
		if _category == "全部" or _category_of(config) == _category:
			items.append(config)

	if _category == "超级武器":
		_hint_label.text = "昂贵的大杀器：吃大量弹药，一次放出一整套大范围攻击（每船最多装 %d 个、每种限 1 个）" % RunModifiers.superweapon_limit()
	else:
		_hint_label.text = str(CATEGORY_HINTS.get(_category, ""))
	_count_label.text = "共 %d 件" % items.size() if run_data != null else ""

	if _refresh_button != null:
		var state := _state()
		if state != null:
			var offer_count := state.get_shop_offer_count()
			var free_refreshes := maxi(state.shop_free_refreshes, 0)
			var can_refresh := free_refreshes > 0 or RunData.gold >= state.currentShopRefreshCost
			if free_refreshes > 0:
				_refresh_button.text = "免费刷新 ×%d" % free_refreshes
			else:
				_refresh_button.text = "刷新 ¥%d" % state.currentShopRefreshCost
			_refresh_button.disabled = not can_refresh
			_refresh_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_refresh \
				else Control.CURSOR_ARROW
			_refresh_button.tooltip_text = "刷新 %d 个随机模块（免费刷新剩余 %d；付费刷新 %d 金币，已手动刷新 %d 次）" \
				% [offer_count, free_refreshes, state.currentShopRefreshCost, state.shop_refresh_count]
		else:
			_refresh_button.text = "刷新"
			_refresh_button.disabled = true

	for config in items:
		_grid.add_child(_make_card(config))

	if items.is_empty():
		var empty := Label.new()
		empty.text = "货架已空，刷新可补货" if offered.is_empty() else "这个分类下暂时没有商品"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_theme_font_size_override("font_size", 15)
		empty.add_theme_color_override("font_color", COLOR_MUTED)
		empty.custom_minimum_size = Vector2(0.0, 64.0)
		empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_grid.add_child(empty)

	if p_reset_scroll and _scroll != null:
		_scroll.scroll_vertical = 0


## 把当前商店 state.shop_offers 的路径槽位映射成当前目录里的 RaftConfig。
## 空串（已售出）和当前目录不存在的路径直接跳过；顺序与货架一致
func _offered_configs() -> Array[RaftConfig]:
	var result: Array[RaftConfig] = []
	var state := _state()
	if state == null:
		return result
	var by_path := {}
	for config in configs:
		if config != null and config.price > 0.0:
			by_path[config.resource_path] = config
	for path in state.shop_offers:
		if by_path.has(path):
			result.append(by_path[path])
	return result


## 教程还没看完时，货架必须含小推进器 + 普通，避免教程卡在「买小推进器 + 普通」这一句。
## 据点商店不走教程强制货架：它本来就要求与波次商店不同。
func _tutorial_required_paths() -> Array[String]:
	if is_outpost_shop or run_data == null or run_data.tutorial_done:
		return []
	return TUTORIAL_REQUIRED_OFFERS


## 一张商品卡片：名称 + 价格 / 电力与尺寸 / 一行说明
func _make_card(p_config: RaftConfig) -> Button:
	var price := RunModifiers.module_price(p_config)
	var affordable := RunData.gold >= price

	var button := Button.new()
	button.custom_minimum_size = SLOT_SIZE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.clip_contents = true
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if affordable \
		else Control.CURSOR_ARROW
	button.add_theme_stylebox_override("normal", _make_card_style(COLOR_CARD, COLOR_CARD_BORDER))
	button.add_theme_stylebox_override("hover", _make_card_style(COLOR_CARD_HOVER, COLOR_CARD_BORDER_HOVER))
	button.add_theme_stylebox_override("pressed", _make_card_style(COLOR_CARD_PRESSED, COLOR_CARD_BORDER_HOVER))
	button.add_theme_stylebox_override("disabled", _make_card_style(COLOR_CARD_DISABLED, COLOR_CARD_BORDER_DISABLED))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	# 买不起就禁用：灰掉比「点了没反应」清楚
	button.disabled = not affordable
	if affordable:
		button.pressed.connect(_buy.bind(p_config))

	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	# 卡片内容不吃鼠标，点击要落到按钮上
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(pad)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)

	var name_label := _make_label(
		_shop_display_name(p_config),
		16,
		COLOR_TEXT if affordable else COLOR_MUTED
	)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(name_label)

	var price_label := _make_label(
		"¥%d" % price,
		15,
		COLOR_PRICE if affordable else COLOR_MUTED
	)
	head.add_child(price_label)

	var preview := _make_preview(p_config)
	if preview != null:
		box.add_child(preview)

	var info := _make_label(_make_info_text(p_config), 12, COLOR_MUTED)
	box.add_child(info)

	var desc := _make_label(
		p_config.description,
		12,
		COLOR_DESC if affordable else COLOR_MUTED
	)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.max_lines_visible = 3
	desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(desc)

	return button


## 商品卡片里的模块外观预览：静态 SubViewport，实例化一块真模块缩放进视口，
## 这样和拼船里看到的一致（本体 + 中心色 + 炮塔/喷焰）。不跑逻辑、不参加碰撞。
func _make_preview(p_config: RaftConfig) -> Control:
	var raft: Raft = null
	if preview_factory.is_valid():
		raft = preview_factory.call(p_config) as Raft
	elif p_config.prefab_scene != null:
		raft = p_config.prefab_scene.instantiate() as Raft
	if raft == null:
		return null

	var holder := SubViewportContainer.new()
	holder.custom_minimum_size = Vector2(PREVIEW_SIZE)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var viewport := SubViewport.new()
	viewport.size = PREVIEW_SIZE
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	holder.add_child(viewport)

	raft.set_physics_process(false)
	raft.logic_enabled = false
	raft.collision_layer = 0
	raft.collision_mask = 0
	raft.z_index = 0
	viewport.add_child(raft)
	raft.remove_from_group(&"raft")
	raft.apply_config(p_config)
	raft.raft_rot = Direction.UP

	# 按最长边缩放，多格模块也整个装进视口
	var cells := float(maxi(p_config.size.x, p_config.size.y))
	var fit := minf(
		(float(PREVIEW_SIZE.x) - 10.0) / (Raft.CELL_SIZE * cells),
		(float(PREVIEW_SIZE.y) - 10.0) / (Raft.CELL_SIZE * cells)
	)
	raft.scale = Vector2.ONE * fit
	raft.position = Vector2(PREVIEW_SIZE) * 0.5
	# Raft._ready() 会把 position 设成 get_center()（多格模块是 (size-1)*8），
	# 而 holder 还没进树时 _ready 尚未执行，所以等 holder 进树后重新居中一次
	holder.ready.connect(_center_preview_raft.bind(raft))
	return holder


func _center_preview_raft(p_raft: Raft) -> void:
	if p_raft != null and is_instance_valid(p_raft):
		p_raft.position = Vector2(PREVIEW_SIZE) * 0.5


## 卡片名称：一次购买获得 N 个时在名字旁标出 *N
func _shop_display_name(p_config: RaftConfig) -> String:
	return "%s*%d" % [p_config.display_name, maxi(p_config.shop_buy_count, 1)]


## 卡片第二行：尺寸
func _make_info_text(p_config: RaftConfig) -> String:
	return "尺寸 %d×%d" % [p_config.size.x, p_config.size.y]


func _make_label(p_text: String, p_font_size: int, p_color: Color) -> Label:
	var label := Label.new()
	label.text = p_text
	label.add_theme_font_size_override("font_size", p_font_size)
	label.add_theme_color_override("font_color", p_color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_card_style(p_bg: Color, p_border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = p_bg
	style.border_color = p_border
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	return style


## 买一块模块
## **判据只看 spend_gold 的返回值**，面板不自己再算一遍「够不够」：
## 两处各算一遍迟早有一处忘了重算，玩家点了没反应还查不出原因
func _buy(p_config: RaftConfig) -> void:
	var state := _state()
	if run_data == null or state == null or p_config == null or p_config.price <= 0.0:
		return
	var price := RunModifiers.module_price(p_config)
	if price <= 0 or not RunData.spend_gold(float(price)):
		return

	var buy_count := maxi(p_config.shop_buy_count, 1)
	for _i in buy_count:
		run_data.bag.append(p_config)
	# 买走当前货架上的这一格：置空占位，直到刷新/波次清场补货。
	# **不要 erase**：erase 会让数组长度变短，全买光后重开商店会被 ensure 误判为未初始化
	for i in range(state.shop_offers.size()):
		if state.shop_offers[i] == p_config.resource_path:
			state.shop_offers[i] = ""
			break
	# 立刻落盘：买了东西没存，退出就白花钱，而玩家会以为存档坏了
	SaveManager.write(run_data.to_dict())

	_rebuild()
	if on_changed.is_valid():
		on_changed.call()


## 刷新：优先消耗随机奖励装置给的免费次数；没有免费次数才花金币并增加手动刷新计数。
## 刷新不改变背包，所以不调 on_changed（那会走 refresh_bag_display，顺手把背包朝向清成 UP）
func _refresh() -> void:
	var state := _state()
	if run_data == null or state == null:
		return
	if state.shop_free_refreshes > 0:
		state.shop_free_refreshes -= 1
	else:
		# 每个商店的刷新费用各自累计：据点只花自己的 currentShopRefreshCost
		if not RunData.spend_gold(state.currentShopRefreshCost):
			return
		state.shop_refresh_count += 1
		state.currentShopRefreshCost = state.shop_refresh_cost()
	if is_outpost_shop:
		run_data.roll_outpost_shop_offers(outpost_id, configs)
	else:
		state.roll_shop_offers(configs, _tutorial_required_paths())
	# 立刻落盘：不存的话退出游戏再进，钱少了货架还是旧的
	SaveManager.write(run_data.to_dict())
	# 新货架可能一件都不在当前分类里，回「全部」并滚到顶部让玩家看到新货架
	_category = "全部"
	_rebuild(true)


## 面板级输入：**框外点一下 = 关闭**，**框内按住拖动 = 上下滚商品列表**
##
## 为什么要手搓拖拽：`ScrollContainer` 只认滚轮和滚动条，鼠标按住拖动它不认。
## 而教程对话框压在商品区左下角时，滚轮够不着、滚动条又细，
## 让玩家「抓着一处空白往上拖」是最直接的解法
func _gui_input(p_event: InputEvent) -> void:
	if p_event is InputEventMouseButton:
		var mb := p_event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if _frame_rect.has_point(mb.position):
				# 框内：记下起点，拖动时按位移反推滚动位置
				_dragging = true
				_drag_origin = mb.position
				_drag_scroll_start = _scroll.scroll_vertical if _scroll != null else 0
			else:
				close()
		else:
			_dragging = false
		accept_event()
	elif p_event is InputEventMouseMotion and _dragging:
		if _scroll != null:
			# 往上拖 = 内容往上走 = scroll_vertical 变大
			var delta_y := (p_event as InputEventMouseMotion).position.y - _drag_origin.y
			_scroll.scroll_vertical = int(_drag_scroll_start - delta_y)
		accept_event()
