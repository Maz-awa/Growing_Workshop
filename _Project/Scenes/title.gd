extends Control
## 开始界面：教程 / 开始新游戏 / 科研 / 图鉴 / 选项 / 开发者 / 读取存档 / 退出 八个文字按钮，左下角竖排
##
## **只负责「选哪个」**：游戏本体仍然是 `sandbox.tscn`，选完就
## `change_scene_to_file` 切过去，Sandbox 的 `_ready()` 会照常读档、建场景。
## 这样入口场景（main.tscn）的名字与 uid 都不变，`project.godot` 不用动
##
## 「选项」打开音量面板，调节的是 AudioManager 的全局音乐 / 音效音量
## （设置由 AudioManager 持久化到 `user://audio_settings.cfg`）。
## 面板本身是 `options_panel.gd`，游戏内组装界面的「选项」也用同一个组件
##
## 「科研」打开科技树面板（ResearchPanel）：科研点由每局结束结算，进度保存在
## `user://research.json`，是跨局全局进度
##
## 「开始新游戏」会先打开职业与传家宝选择面板（ClassSelectPanel），确认后才清档并进入游戏
##
## 首次进入（检测到主存档不存在）会弹「是否要进入教程？」：
## 选「进入教程」与点主界面「教程」按钮走同一条路；教程使用独立存档
## tutorial_save.json（见 SaveManager.set_tutorial_mode），不会覆盖主存档

## 按钮表：顺序即显示顺序
## `text` 是按钮文字，`action` 是点击行为
const BUTTONS: Array[Dictionary] = [
	{ "text": "教程", "action": &"tutorial" },
	{ "text": "开始新游戏", "action": &"new_game" },
	{ "text": "科研", "action": &"research" },
	{ "text": "图鉴", "action": &"codex" },
	{ "text": "选项", "action": &"options" },
	{ "text": "开发者", "action": &"developer" },
	{ "text": "读取存档", "action": &"continue" },
	{ "text": "退出", "action": &"exit" },
]
const SANDBOX_SCENE := "res://_Project/sandbox.tscn"
const CODEX_PANEL_SCRIPT := preload("res://_Project/game/codex_panel.gd")

## 八个按钮统一尺寸，保证左下角竖排时左边缘对齐。
## 尺寸/字号按用户要求缩到原来的一半左右，间距也收紧，八个按钮排成一列仍然紧凑
const BUTTON_WIDTH: float = 180.0
const BUTTON_HEIGHT: float = 48.0
## 按钮之间的竖直间距
const BUTTON_GAP: float = 8.0
## 按钮组离窗口左边缘、下边缘的距离（按钮变小后仍保持原来的留白）
const EDGE_MARGIN: float = 64.0
## 按钮文字字号
const BUTTON_FONT_SIZE: int = 20
## 悬停时文字向右较快滑动的一小段距离（逻辑像素）与时长（秒）
const BUTTON_HOVER_SHIFT: float = 12.0
const BUTTON_HOVER_TIME: float = 0.08
## 中文字体候选：默认主题字体不含中文字形，不指定会把中文显示成方块
const MENU_FONT_NAMES: Array[String] = [
	"Microsoft YaHei UI",
	"Microsoft YaHei",
	"SimHei",
	"PingFang SC",
	"Noto Sans CJK SC",
	"WenQuanYi Micro Hei",
	"Arial Unicode MS",
]

## 背景色。**不用纯黑**：这是独立的一张界面，压成深色让亮色按钮跳出来即可
const BACKGROUND_COLOR := Color(0.06, 0.07, 0.09, 1.0)
## 常态 / 悬停 / 不可点 三档亮度，靠 modulate 做出鼠标移上去“能按”的感觉
const IDLE_MODULATE := Color(0.78, 0.78, 0.82, 1.0)
const HOVER_MODULATE := Color(1.0, 1.0, 1.0, 1.0)
const DISABLED_MODULATE := Color(0.35, 0.35, 0.38, 1.0)

## 本次进程是否已经处理过首次启动的教程询问。**static**：从教程返回标题会重建
## 本场景，普通成员变量会被重置，导致刚做完教程又被问一次「是否要进入教程」
static var _first_launch_prompt_handled: bool = false
var _menu_font: SystemFont = null
var _options_panel: OptionsPanel = null
var _research_panel: ResearchPanel = null
var _codex_panel: Control = null
var _class_select_panel: ClassSelectPanel = null
var _tutorial_prompt_overlay: Control = null


func _ready() -> void:
	# 主界面永远以主存档为准：从教程（或教程里死亡）返回时，SaveManager 可能
	# 还指向教程存档；先切回来，has_save() 和「开始新游戏」才会读写主存档
	SaveManager.set_tutorial_mode(false)

	# 标题界面**不放音乐**。AudioManager 是 autoload、播放器跨场景存活，
	# 从彩蛋线回到这里时如果不主动停，上一首会一直播下去
	AudioManager.set_bgm_override("")
	AudioManager.stop_bgm()

	_menu_font = SystemFont.new()
	_menu_font.font_names = PackedStringArray(MENU_FONT_NAMES)

	_build_background()
	_build_buttons()
	# 选项面板与游戏内共用 OptionsPanel；放在主菜单之后、教程询问之前，
	# 靠 z_index=200 盖住主菜单按钮
	_options_panel = OptionsPanel.new()
	add_child(_options_panel)

	# 科研面板：树形进度从 ResearchManager 读取，Esc 在面板内部处理
	_research_panel = ResearchPanel.new()
	add_child(_research_panel)

	# 游戏图鉴：弹药、异常状态、敌人、所有模块与护盾机制说明
	_codex_panel = CODEX_PANEL_SCRIPT.new() as Control
	add_child(_codex_panel)

	# 开始新游戏前的职业与传家宝选择面板
	_class_select_panel = ClassSelectPanel.new()
	_class_select_panel.confirmed.connect(_on_class_confirmed)
	add_child(_class_select_panel)
	_build_tutorial_prompt_overlay()

	# 「首次进入游戏」= 本次进程第一次到标题，且本地没有主存档。
	# 只问一次：选「暂不进入」后留在标题；进过教程再回来也不追问
	if not _first_launch_prompt_handled:
		_first_launch_prompt_handled = true
		if not SaveManager.has_save():
			_show_tutorial_prompt()


## 铺一层底色。根节点是 Control 时默认透明，后面透出来的是引擎清屏色，
## 每个平台可能不一样，自己铺一层才能保证按钮在任何机器上都读得清
func _build_background() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = BACKGROUND_COLOR
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 纯显示，不吃鼠标：它盖在整个视口上，吃了点击按钮就点不到了
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)


func _build_buttons() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(BUTTON_GAP))
	add_child(column)

	var can_continue := SaveManager.has_save()
	for entry in BUTTONS:
		# 先落到具体类型再往下传：BUTTONS 是 Array[Dictionary]，
		# 循环变量本身是 Variant，不转一层的话下面每一处都要靠运行时猜类型
		var config: Dictionary = entry
		var action: StringName = config["action"]
		var button := _make_button(config)

		# 读取存档没有存档时不可点：点进去只会开一局新的，等于把「读取」做成假的
		if action == &"continue" and not can_continue:
			button.disabled = true
			button.modulate = DISABLED_MODULATE
		else:
			button.modulate = IDLE_MODULATE
			# 悬停动画作用在按钮内部的文字 Label 上，**不挪按钮本体**：
			# 按钮的可点击矩形固定不动，鼠标贴在左边缘时也不会因为按钮右移
			# 导致「移出 → 移回 → 又移出」的抖动
			button.mouse_entered.connect(_set_hover.bind(button, true))
			button.mouse_exited.connect(_set_hover.bind(button, false))

		button.pressed.connect(_on_pressed.bind(action))
		column.add_child(button)

	# 按钮组整体停在左下角，离左、下边缘各留 EDGE_MARGIN 的距离。
	# 必须先把按钮都加进 column 再套布局，否则算出来的最小尺寸不包含按钮
	column.set_anchors_and_offsets_preset(
		Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, int(EDGE_MARGIN)
	)


## 造一个文字按钮：无边框（flat），文字放在子 Label 里，方便悬停时只滑文字不挪按钮
func _make_button(p_entry: Dictionary) -> Button:
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(BUTTON_WIDTH, BUTTON_HEIGHT)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var label := Label.new()
	label.name = "Label"
	label.text = String(p_entry["text"])
	label.position = Vector2.ZERO
	label.size = Vector2(BUTTON_WIDTH, BUTTON_HEIGHT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_font_override("font", _menu_font)
	label.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	# 文字不吃鼠标：悬停/点击都落到下面的按钮本体上
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(label)
	button.set_meta("hover_label", label)
	return button


## 首次启动的教程询问层：遮罩 + 居中面板 + 两个按钮
func _build_tutorial_prompt_overlay() -> void:
	var overlay := Control.new()
	overlay.name = "TutorialPromptOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	add_child(overlay)
	_tutorial_prompt_overlay = overlay

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 吃掉鼠标：询问期间不能点到底下的主菜单按钮
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(700.0, 0.0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 24)
	margin.add_child(column)

	var heading := Label.new()
	heading.text = "是否要进入教程？"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font", _menu_font)
	heading.add_theme_font_size_override("font_size", 34)
	column.add_child(heading)

	var desc := Label.new()
	desc.text = "检测到本地没有存档。可以先进入新手教程熟悉操作，也可以暂不进入、直接开始新游戏。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.custom_minimum_size = Vector2(560.0, 0.0)
	desc.add_theme_font_override("font", _menu_font)
	desc.add_theme_font_size_override("font_size", 20)
	desc.add_theme_color_override("font_color", Color(0.82, 0.84, 0.92, 1.0))
	column.add_child(desc)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 32)
	column.add_child(buttons)
	buttons.add_child(_make_dialog_button("进入教程", _start_tutorial))
	buttons.add_child(_make_dialog_button("暂不进入", _close_tutorial_prompt))


func _make_dialog_button(p_text: String, p_callback: Callable) -> Button:
	var button := Button.new()
	button.text = p_text
	button.flat = true
	button.custom_minimum_size = Vector2(220.0, 72.0)
	button.add_theme_font_override("font", _menu_font)
	button.add_theme_font_size_override("font_size", 28)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(p_callback)
	return button


func _show_tutorial_prompt() -> void:
	if _tutorial_prompt_overlay != null:
		_tutorial_prompt_overlay.visible = true


func _close_tutorial_prompt() -> void:
	if _tutorial_prompt_overlay != null:
		_tutorial_prompt_overlay.visible = false


## 从主界面进入教程：切换 SaveManager 到独立的 tutorial_save.json 并清掉上一次的教程进度。
## **主存档 save.json 不读不写**，重玩教程不会丢正式进度
func _start_tutorial() -> void:
	_close_tutorial_prompt()
	SaveManager.set_tutorial_mode(true)
	SaveManager.clear()
	_start_game()


## 教程询问层打开时按 Esc = 暂不进入。选项面板的 Esc 由 OptionsPanel 自己处理
func _unhandled_input(p_event: InputEvent) -> void:
	if _tutorial_prompt_overlay == null or not _tutorial_prompt_overlay.visible:
		return

	var key := p_event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode != KEY_ESCAPE and key.physical_keycode != KEY_ESCAPE:
		return

	_close_tutorial_prompt()
	get_viewport().set_input_as_handled()


## 悬停：按钮本身发光（调亮 modulate），同时让内部文字 Label 快速向右滑一小段。
## 鼠标移出时滑回原位——**不做持久选中偏移**，移出后按钮就恢复原样
func _set_hover(p_button: BaseButton, p_is_hover: bool) -> void:
	if not is_instance_valid(p_button):
		return
	p_button.modulate = HOVER_MODULATE if p_is_hover else IDLE_MODULATE

	var label: Label = null
	if p_button.has_meta("hover_label"):
		label = p_button.get_meta("hover_label") as Label
	if label == null or not is_instance_valid(label):
		return
	if label.has_meta("hover_tween"):
		var old_tween = label.get_meta("hover_tween")
		if old_tween != null and old_tween.is_valid():
			old_tween.kill()
	var tween := label.create_tween()
	label.set_meta("hover_tween", tween)
	tween.tween_property(
		label, "position:x", BUTTON_HOVER_SHIFT if p_is_hover else 0.0, BUTTON_HOVER_TIME
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_pressed(p_action: StringName) -> void:
	match p_action:
		&"tutorial":
			# 教程独立入口：清的是教程存档，不是主存档
			_start_tutorial()
		&"new_game":
			# 先选职业与传家宝；确认后才清档并进入 Sandbox
			_class_select_panel.open()
		&"research":
			# 不退出/不切场景：打开科研树，科研点来自每局结束的结算
			_research_panel.open()
		&"codex":
			# 不退出/不切场景：查看弹药、异常状态、敌人、模块与护盾机制
			if _codex_panel != null:
				_codex_panel.call(&"open")
		&"options":
			# 不退出/不切场景，只弹设置面板（与游戏内共用 OptionsPanel）
			_options_panel.open()
		&"developer":
			# 全局开发者菜单（autoload）：里面有无敌模式开关；游戏内按 F2 也能打开
			DevMenu.open()
		&"continue":
			_start_game()
		&"exit":
			get_tree().quit()
		_:
			push_warning("开始界面收到未知动作：%s" % p_action)


## 职业选择确认：先清主存档，再把本局职业/携带传家宝写进一份新的新档，
## 最后切到 Sandbox。Sandbox 会从这份存档里读出职业与传家宝并继续初始化。
func _on_class_confirmed(p_profession: String, p_heirlooms: Array) -> void:
	SaveManager.clear()
	RunData.gold = RunData.STARTER_GOLD
	RunData.buffs.clear()
	RunData.profession = p_profession
	RunData.carried_heirlooms.clear()
	for entry in p_heirlooms:
		var heirloom_id := String(entry)
		if not heirloom_id.is_empty() and not RunData.carried_heirlooms.has(heirloom_id):
			RunData.carried_heirlooms.append(heirloom_id)
	RunData.spent_gold = 0.0
	RunData.current_wave_number = 1	
	var fresh := RunData.new()
	fresh.tutorial_done = true
	SaveManager.write(fresh.to_dict())
	_start_game()


## 切到游戏本体。**用 change_scene_to_file 而不是自己 add_child**：
## 标题界面要整棵换掉，手工管新旧节点的释放迟早漏一处
func _start_game() -> void:
	var error := get_tree().change_scene_to_file(SANDBOX_SCENE)
	if error != OK:
		push_error("开始界面：切到游戏场景失败（%s），错误码 %d" % [SANDBOX_SCENE, error])
