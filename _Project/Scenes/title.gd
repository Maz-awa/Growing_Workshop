extends Control
## 开始界面：NEW GAME / CONTINUE / EXIT 三张图片按钮，居中竖排
##
## **只负责「选哪个」**：游戏本体仍然是 `sandbox.tscn`，选完就
## `change_scene_to_file` 切过去，Sandbox 的 `_ready()` 会照常读档、建场景。
## 这样入口场景（main.tscn）的名字与 uid 都不变，`project.godot` 不用动
##
## 按钮图在 `_Project/Arts/pictures/`，**找不到图时退回文字按钮**：
## 换素材 / 还没导入的时候界面依然可用，而不是三块空白

## 按钮表：顺序即显示顺序
## `file` 是图片文件名，`fallback` 是图片缺失时显示的文字，`action` 是点击行为
const BUTTONS: Array[Dictionary] = [
	{ "file": "NEW GAME.png", "fallback": "NEW GAME", "action": &"new_game" },
	{ "file": "CONTINUE.png", "fallback": "CONTINUE", "action": &"continue" },
	{ "file": "EXIT.png", "fallback": "EXIT", "action": &"exit" },
]
const PICTURES_DIR := "res://_Project/Arts/pictures"
const SANDBOX_SCENE := "res://_Project/sandbox.tscn"

## 三个按钮统一高度。**按高度对齐而不是按宽度**：三张原图高度都是 169、
## 宽度不同（600 / 600 / 262），统一高度后相对大小与设计稿一致；
## 按宽度对齐会把 EXIT 拉成和其他两张一样宽，字就变形了
const BUTTON_HEIGHT: float = 96.0
## 按钮之间的竖直间距
const BUTTON_GAP: float = 16.0

## 背景色。**不用纯黑**：这是独立的一张界面，压成深色让三张亮色按钮跳出来即可
const BACKGROUND_COLOR := Color(0.06, 0.07, 0.09, 1.0)
## 常态 / 悬停 / 不可点 三档亮度。图片按钮没有系统主题的悬停反馈，
## 靠 modulate 自己做，否则鼠标移上去完全没有“能按”的感觉
const IDLE_MODULATE := Color(0.78, 0.78, 0.82, 1.0)
const HOVER_MODULATE := Color(1.0, 1.0, 1.0, 1.0)
const DISABLED_MODULATE := Color(0.35, 0.35, 0.38, 1.0)


func _ready() -> void:
	# 标题界面**不放音乐**。AudioManager 是 autoload、播放器跨场景存活，
	# 从彩蛋线回到这里时如果不主动停，上一首会一直播下去
	AudioManager.set_bgm_override("")
	AudioManager.stop_bgm()

	_build_background()
	_build_buttons()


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
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(BUTTON_GAP))
	center.add_child(column)

	var can_continue := SaveManager.has_save()
	for entry in BUTTONS:
		# 先落到具体类型再往下传：BUTTONS 是 Array[Dictionary]，
		# 循环变量本身是 Variant，不转一层的话下面每一处都要靠运行时猜类型
		var config: Dictionary = entry
		var action: StringName = config["action"]
		var button := _make_button(config)

		# CONTINUE 没有存档时不可点：点进去只会开一局新的，等于把「继续」做成假的
		if action == &"continue" and not can_continue:
			button.disabled = true
			button.modulate = DISABLED_MODULATE
		else:
			button.modulate = IDLE_MODULATE
			button.mouse_entered.connect(_set_modulate.bind(button, HOVER_MODULATE))
			button.mouse_exited.connect(_set_modulate.bind(button, IDLE_MODULATE))

		button.pressed.connect(_on_pressed.bind(action))
		column.add_child(button)


## 造一个按钮：有图就用 TextureButton（按原比例缩到统一高度），
## 没图退化成同高度的普通 Button
func _make_button(p_entry: Dictionary) -> BaseButton:
	var path := PICTURES_DIR.path_join(String(p_entry["file"]))
	var texture: Texture2D = null
	# **先 exists 再 load**：直接 load 一个不存在的路径会往控制台抛错误，
	# 而「素材没放」是允许的降级，不该刷红字
	if ResourceLoader.exists(path):
		texture = load(path) as Texture2D

	if texture == null:
		var text_button := Button.new()
		text_button.text = String(p_entry["fallback"])
		text_button.custom_minimum_size = Vector2(BUTTON_HEIGHT * 3.0, BUTTON_HEIGHT)
		text_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		return text_button

	var button := TextureButton.new()
	button.texture_normal = texture
	# 原图 169 高，要缩到 96：不忽略贴图尺寸的话最小尺寸会卡在原始像素上
	button.ignore_texture_size = true
	# 宽高已经按原比例算好，直接铺满这块矩形，不留奇怪的边
	button.stretch_mode = TextureButton.STRETCH_SCALE
	button.custom_minimum_size = Vector2(
		BUTTON_HEIGHT * float(texture.get_width()) / float(texture.get_height()),
		BUTTON_HEIGHT
	)
	# 三张宽度不同，各自居中才不会左对齐成锯齿状
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return button


func _set_modulate(p_button: BaseButton, p_color: Color) -> void:
	if is_instance_valid(p_button):
		p_button.modulate = p_color


func _on_pressed(p_action: StringName) -> void:
	match p_action:
		&"new_game":
			# **先清档再切场景**：Sandbox 那边「没有存档」就是新档，
			# 它会自己发起始金币并落盘。清档放在这里而不是 Sandbox 里，
			# 是因为「玩家点了 NEW GAME」这个意图只有本界面知道
			SaveManager.clear()
			_start_game()
		&"continue":
			_start_game()
		&"exit":
			get_tree().quit()
		_:
			push_warning("开始界面收到未知动作：%s" % p_action)


## 切到游戏本体。**用 change_scene_to_file 而不是自己 add_child**：
## 标题界面要整棵换掉，手工管新旧节点的释放迟早漏一处
func _start_game() -> void:
	var error := get_tree().change_scene_to_file(SANDBOX_SCENE)
	if error != OK:
		push_error("开始界面：切到游戏场景失败（%s），错误码 %d" % [SANDBOX_SCENE, error])
