class_name ThrusterKeyPanel
extends Control
## 喷口按键设置界面（方案 21.6）
##
## **为什么是画布不是列表面板**：要表达的是「推进器 ↔ 按键」的多对一关系，
## 而且要一眼看出「哪块没配」。列表只能靠玩家自己一个个对，画布直接把
## 未配置的那几块标红
##
## 全部自绘（_draw + _gui_input），不摆一堆子节点：
## 连线要跨左右两栏，用子节点会引入一堆坐标换算，得不偿失

## 长按多久算「按下高亮」。按下本身是拖拽的起点，两者会打架，所以必须有阈值
const LONG_PRESS_SECONDS: float = 0.35
## 面板内边距
const PAD: float = 16.0
## 按键槽的行高与行间距。槽多时会等比压缩，下限见 ROW_HEIGHT_MIN
const ROW_HEIGHT: float = 40.0
const ROW_GAP: float = 8.0
const ROW_HEIGHT_MIN: float = 26.0
## 右侧栏（按键槽）宽度：取比例与绝对上限的较小者。
## 槽里要放得下「槽 1 ｜ Space ｜ 3 块 ｜ ×」，太窄会挤成一团
const BAR_WIDTH_RATIO: float = 0.36
const BAR_WIDTH_MAX: float = 380.0
const BAR_WIDTH_MIN: float = 260.0
## 标题区高度（标题 + 一行操作提示）
const HEADER_HEIGHT: float = 64.0
## 槽尾「× 删槽」那一段的宽度
const DEL_WIDTH: float = 36.0
## 鼠标移动超过这个距离就取消长按判定（玩家其实想拖线，只是手抖停了一下）
const DRAG_CANCEL_PX: float = 6.0
## 按钮（= 实体屏幕矩形）短边小于这个值就不写字：字会糊成一团，反而更难认
const LABEL_MIN_PX: float = 26.0

const COLOR_BORDER := Color(0.55, 0.6, 0.68, 1.0)
const COLOR_ROW_BG := Color(0.16, 0.17, 0.2, 1.0)
const COLOR_ROW_BG_ALT := Color(0.22, 0.24, 0.28, 1.0)
## 拖拽中用来标「正在抓这块」的黄。连线已去掉，只剩这一个用途
const COLOR_LINK_HL := Color(1.0, 0.85, 0.3, 1.0)
const COLOR_UNBOUND := Color(1.0, 0.3, 0.3, 1.0)
const COLOR_TEXT := Color(0.92, 0.94, 0.96, 1.0)
const COLOR_TEXT_DIM := Color(0.62, 0.66, 0.72, 1.0)

## 跨阶段数据，由外部注入
var run_data: RunData
## 玩家船，用来取推进器
var player_ship: PlayerShip
## 场景相机，用来把木筏的世界坐标换成屏幕坐标（含缩放）。
## **由外部注入**，面板自己不 get_node 去找：它挂在 CanvasLayer 下，
## 与相机不在同一棵子树里，写死相对路径会在换场景时断掉
var camera: Camera2D
## 关闭回调，用来把 BuildInteraction 的输入放开
var on_closed: Callable

## 按键槽，有序。每项 { "action": String, "keys": Array[int], "raft_ids": Array[int] }
## **顺序决定「槽 1 / 槽 2」的编号**，而编号会被玩家口头使用，所以是数组不是字典
var slots: Array[Dictionary] = []

## 面板打开时的推进器快照，按船上位置排好
var _thrusters: Array[Raft] = []
var _thruster_rects: Array[Rect2] = []
var _slot_rects: Array[Rect2] = []
var _add_btn_rect: Rect2 = Rect2()
var _close_btn_rect: Rect2 = Rect2()
## 右栏与标题的布局基准区（留了外边距的可用范围）
var _panel_rect: Rect2 = Rect2()
## 屏幕上真正画出来的框。与 `_panel_rect` 分开是因为：
## 框要比可用范围大一圈才能把标题包进去，而布局计算不该被那圈吃掉
var _frame_rect: Rect2 = Rect2()
## 右栏（按键槽）左边界，标题与「+ 增加按键」都要用它，哪怕一个槽都没有
var _right_x: float = 0.0
## 打开那一刻的 `Camera2D.get_canvas_transform()` 快照。
##
## **为什么要快照**：面板是模态的，打开时拼船输入已经关掉，相机不会动。
## 每帧实时取的话，万一别处动了相机（改窗口大小触发 refit），按钮会跟着跳，
## 而覆盖层按旧位置画 —— 画面里就是按钮和实体分家。快照保证这一屏里两者永远对齐
var _canvas_xform: Transform2D = Transform2D.IDENTITY
var _has_camera: bool = false

var _drag_raft: Raft = null
var _drag_pos: Vector2 = Vector2.ZERO
## 拖拽起点。用来判断「到底是拖了，还是只点了一下」——
## 只点一下绝不能算删除，见 `_on_release()` 里的距离判据
var _drag_origin: Vector2 = Vector2.ZERO
## 按下时落在哪个槽（长按计时用），-1 表示没有
var _press_slot: int = -1
var _press_time: float = 0.0
## 按下时的鼠标位置，用于判断「有没有开始移动」
var _press_origin: Vector2 = Vector2.ZERO
## 当前高亮的槽下标，-1 表示没有。**只改表现不改数据**
var _highlight_slot: int = -1
## 正在等待玩家按键的槽下标，-1 表示不在监听
var _listening_slot: int = -1

var _font: Font


func _ready() -> void:
	_font = get_theme_default_font()
	visible = false
	# 面板自己要吃鼠标，不然点击会穿透到后面的场景
	mouse_filter = Control.MOUSE_FILTER_STOP
	# ⚠️ **必须抬到背包模块贴图之上**：raft.tscn 里 `Center` 子节点的 z_index 是 10，
	# 而 Control 默认 0 —— 同属 UILayer 时按 z_index 排序，于是背包里的模块
	# 会画在面板上（看起来像「面板是透明的」）。CanvasLayer 内先比 z_index 再比树序，
	# 光靠「面板节点在场景树里更靠后」压不住它
	z_index = 100


func _process(delta: float) -> void:
	if not visible:
		return
	# 长按判定：期间一旦开始拖拽就取消（说明玩家想拖线，只是手抖停了一下）
	if _press_slot >= 0 and _drag_raft == null:
		_press_time += delta
		if _press_time >= LONG_PRESS_SECONDS and _highlight_slot != _press_slot:
			_highlight_slot = _press_slot
			queue_redraw()


# ---- 打开 / 关闭 ----

## 打开面板：从 RunData 灌初值，给每块推进器分配 key_action，再算布局
func open() -> void:
	if run_data == null or player_ship == null:
		push_warning("ThrusterKeyPanel 缺少 run_data 或 player_ship")
		return

	_reset_interaction()

	# 槽表从存档灌初值；raft_ids 由锚点格反查
	slots.clear()
	for entry in run_data.thruster_slots:
		var e := entry as Dictionary
		var keys: Array[int] = []
		var raw: Variant = e.get("keys", [])
		if raw is Array:
			for k in raw as Array:
				keys.append(int(k))
		slots.append({
			"action": String(e.get("action", "")),
			"keys": keys,
			"raft_ids": [],
		})

	_thrusters = player_ship.raft_manager.get_thrusters()
	# 按船上位置排（先 y 后 x）：画布上的相对位置与船上一致，找块快
	_thrusters.sort_custom(func(a: Raft, b: Raft) -> bool:
		if a.cell.y != b.cell.y:
			return a.cell.y < b.cell.y
		return a.cell.x < b.cell.x)

	# 存档 → 实例：把每块的 key_action 与对应槽的 raft_ids 都填上
	for raft in _thrusters:
		var state := raft._current_state() as ThrusterState
		if state == null:
			continue
		var saved := String(run_data.thruster_keys.get(raft.cell, ""))
		state.key_action = StringName(saved) if not saved.is_empty() else &""
		if saved.is_empty():
			continue
		for i in slots.size():
			if String(slots[i]["action"]) == saved:
				var ids: Array = slots[i]["raft_ids"]
				if not ids.has(raft.get_instance_id()):
					ids.append(raft.get_instance_id())
				break

	visible = true
	# 先抓相机快照再算布局：布局里的按钮矩形完全由它换算而来
	_snapshot_camera()
	_refresh_layout()
	refresh_marks()
	queue_redraw()
	UiAnim.fade_in(self)


## 抓一次 `Camera2D.get_canvas_transform()`。
##
## **为什么用它而不是自己算 zoom**：这个变换已经包含相机的锚点、偏移、
## 旋转、缩放、极限值，以及画布层的整体变换。自己写
## `视口中心 + (world - cam.global_position) * zoom` 是把相机公式抄一遍 ——
## 抄错的后果不是报错，而是**整屏偏移一点点**，看起来像「按钮本来就该在那」。
## 而且那个抄法默认相机锚点居中，玩家一旦在编辑器里动了 anchor 就全错
func _snapshot_camera() -> void:
	_has_camera = camera != null and is_instance_valid(camera)
	if _has_camera:
		_canvas_xform = camera.get_canvas_transform()
	else:
		_canvas_xform = Transform2D.IDENTITY


## 世界坐标 → 屏幕坐标（与 `_draw()` 所在的 Control 局部空间一致）
## UILayer 是 CanvasLayer（无屏幕变换），它的子节点局部坐标直接就是屏幕像素，
## 所以世界点过一遍 canvas_transform 得到的结果可以直接拿去画
func _world_to_screen(p_world: Vector2) -> Vector2:
	return _canvas_xform * p_world


## 一块木筏在屏幕上的矩形 —— **这就是它当前画在屏幕上的那个像素范围**
##
## `Raft.position` 就是 `get_center()`（见 `raft.gd` 的 `_ready()`），
## 而 `get_center()` 已经把 `rotated_size()` 算进去了，所以：
##   · 中心点直接用 `get_global_position()`，**不要再过一遍 `rotated_size()`**
##     （过了就是第五节那个「转两次」的同一个陷阱，2×1 转 90° 会偏半格）
##   · 尺寸用世界尺寸乘 canvas_transform 的缩放，**不是乘 `cam.zoom`**：
##     相机若有 anchor 偏移或整体缩放，实际倍率与 `zoom` 并不相等
func _raft_screen_rect(p_raft: Raft) -> Rect2:
	if p_raft == null or not is_instance_valid(p_raft):
		return Rect2()
	var rot_size := Raft.rotated_size(p_raft.get_size(), p_raft.raft_rot)
	var center := _world_to_screen(p_raft.get_global_position())
	# 取 x/y 缩放的平均：非等比缩放下正方形实体会变成矩形，
	# 按平均缩放能得到视觉上最接近的框（本项目相机恒等比，这里只是兜底）
	var s := (_canvas_xform.get_scale().x + _canvas_xform.get_scale().y) * 0.5
	var size := Vector2(rot_size) * Raft.CELL_SIZE * s
	return Rect2(center - size * 0.5, size)


## 关面板：清所有中间状态，写回存档，刷新标记
## **必须清干净**，不然下次打开会带着上次的拖拽残留，表现为「一打开就有条线跟着鼠标」
func close() -> void:
	_reset_interaction()
	_flush_to_run_data()
	visible = false
	refresh_marks()
	# 键位改了但布局没变，不会触发 build_links()，推力表得在这里手动重烘一次，
	# 否则界面显示的还是上次打开的旧值
	if player_ship != null and player_ship.raft_manager != null:
		player_ship.raft_manager.bake_key_vectors()
	if on_closed.is_valid():
		on_closed.call()


func _reset_interaction() -> void:
	_drag_raft = null
	_drag_pos = Vector2.ZERO
	_drag_origin = Vector2.ZERO
	_press_slot = -1
	_press_time = 0.0
	_highlight_slot = -1
	_listening_slot = -1


## 槽表与键位一次性写回。**只在关面板时调一次**：
## 拖拽过程中的中间态本来就不该落盘
func _flush_to_run_data() -> void:
	if run_data == null:
		return

	var out: Array[Dictionary] = []
	for entry in slots:
		out.append({
			"action": String(entry["action"]),
			"keys": (entry["keys"] as Array).duplicate(),
		})
	run_data.thruster_slots = out

	# 反向摊平：实例 id → 锚点格
	# **存 cell 不存实例 id**：实例 id 每次读档都会变
	run_data.thruster_keys.clear()
	for entry in slots:
		for rid in entry["raft_ids"] as Array:
			var raft := instance_from_id(rid) as Raft
			# 玩家完全可能「绑好键 → 拆掉那块 → 再关面板」，
			# 已释放的实例 id 会让强转直接报错，而这是常规流程不是异常路径
			if raft == null or not is_instance_valid(raft):
				continue
			run_data.thruster_keys[raft.cell] = String(entry["action"])


# ---- 给外部用的静态工具 ----

## 刷新「未配置」标记：没绑动作、或动作不在 InputMap 里，就算未配置
## **只在标记真的变了才重绘**，否则每帧对所有推进器 queue_redraw，
## 船的绘制开销白白翻倍
static func refresh_marks_impl(p_manager: RaftManager) -> void:
	if p_manager == null:
		return
	for raft in p_manager.get_thrusters():
		var state := raft._current_state() as ThrusterState
		if state == null:
			continue
		var bound := state.key_action != &"" and InputMap.has_action(state.key_action)
		var want := not bound
		if raft.key_unbound != want:
			raft.key_unbound = want
			raft.queue_redraw()


## 把存档里的 {锚点格: 动作名} 灌到推进器实例上
## **必须在木筏全部摆好之后调**：调早了实例还不存在，一格都灌不上
## 灌完立刻重烘推力表：这一句只改键不改布局，不会触发 build_links()
static func apply_saved_keys(p_manager: RaftManager, p_keys: Dictionary) -> void:
	if p_manager == null:
		return
	for raft in p_manager.get_thrusters():
		var state := raft._current_state() as ThrusterState
		if state == null:
			continue
		var action := String(p_keys.get(raft.cell, ""))
		state.key_action = StringName(action) if not action.is_empty() else &""
	p_manager.bake_key_vectors()


## 按存档把动作与物理按键重建进 InputMap
## **`InputMap` 的运行时改动不落盘**：只存动作名会让重进游戏后 `thrust_2` 根本不存在，
## 症状是「按不动 + 红色标记」，与「压根没配」一模一样
static func restore_actions(p_slots: Array) -> void:
	for entry in p_slots:
		var e := entry as Dictionary
		var action_name := String(e.get("action", ""))
		if action_name.is_empty():
			continue
		var keys: Array = []
		var raw: Variant = e.get("keys", [])
		if raw is Array:
			keys = raw as Array
		ensure_action(StringName(action_name), keys)


## 保证动作存在且只绑 p_keycodes 这些键。清空重加，所以幂等
static func ensure_action(p_action: StringName, p_keycodes: Array) -> void:
	if p_action == &"":
		return
	if not InputMap.has_action(p_action):
		InputMap.add_action(p_action)
	# 先全清：重复调用不会越绑越多
	for ev in InputMap.action_get_events(p_action):
		InputMap.action_erase_event(p_action, ev)
	for k in p_keycodes:
		var keycode := int(k)
		if keycode <= 0:
			continue
		var ev := InputEventKey.new()
		# keycode 与 physical_keycode **都写**：正常键盘两者一致；
		# 但某些运行环境（编辑器嵌入游戏视图转发、注入事件、IME 拦截）下
		# 事件的 physical_keycode 会变成 0 或别的键（如 Pause），
		# 只写 physical 会导致「绑了 W 却按不动」。两个字段都设，任一匹配即可触发
		ev.physical_keycode = keycode
		ev.keycode = keycode
		InputMap.action_add_event(p_action, ev)


func refresh_marks() -> void:
	if player_ship == null:
		return
	refresh_marks_impl(player_ship.raft_manager)


# ---- 布局 ----

func _refresh_layout() -> void:
	# size 可能还是 0：Control 的锚点要等一帧才铺满父级。
	# 直接从视口取，避免第一次打开时面板算成 0 宽高（表现为「点了没反应」）
	var view := get_viewport_rect().size
	if size.x < 1.0 or size.y < 1.0:
		size = view

	# 面板范围收到**右侧栏 + 顶部标题**这一条，左边整片留空不画东西。
	# 左边不是「空着」而是「让位」：那里透出来的就是玩家自己的船
	var bar_total := clampf(view.x * BAR_WIDTH_RATIO, BAR_WIDTH_MIN, BAR_WIDTH_MAX)
	var pad := PAD * 1.5
	_frame_rect = Rect2(view.x - bar_total - pad * 2.0, pad, bar_total + pad * 2.0,
		view.y - pad * 2.0)
	# 可用范围比框小一圈，文字才不会贴着边线
	_panel_rect = _frame_rect.grow(-PAD * 0.6)

	_thruster_rects.clear()
	_slot_rects.clear()

	var list_top := _frame_rect.position.y + HEADER_HEIGHT
	var body_h := _frame_rect.end.y - PAD - list_top

	# 右侧栏宽 = 框宽减左右内边距。左边那整块区域留给「透出来的船体本身」，
	# 所以这里没有 map_rect —— 船不在面板里画
	var body_w := _frame_rect.size.x - PAD * 2.0
	var bar_w := body_w
	var right_x := _frame_rect.position.x + PAD
	_right_x = right_x

	# 按钮矩形 = 实体在屏幕上的矩形。⚠️ 相机没注入时全部退化成空矩形，
	# 表现为「一个按钮都点不中」，但不会崩 —— 那种情况一定是接线漏了
	for i in _thrusters.size():
		_thruster_rects.append(_raft_screen_rect(_thrusters[i]))

	# 槽从面板顶部往下排，高度按可用空间均分，槽多时自动压缩（下限 ROW_HEIGHT_MIN）
	var row_h := ROW_HEIGHT
	var row_gap := ROW_GAP
	var need := float(slots.size() + 1) * (ROW_HEIGHT + ROW_GAP)
	if need > body_h and slots.size() > 0:
		# 下限保护：压到板都看不清时不压了，宁可溢出（溢出还能看到，糊了就看不懂）
		var fit := body_h / float(slots.size() + 1) - ROW_GAP
		row_h = maxf(fit, ROW_HEIGHT_MIN)
		row_gap = maxf(fit * 0.2, 4.0)

	for i in slots.size():
		_slot_rects.append(Rect2(
			right_x, list_top + float(i) * (row_h + row_gap), bar_w, row_h))

	# 「+ 增加按键」跟在最后一个槽下面
	var add_y := list_top + float(slots.size()) * (row_h + row_gap)
	_add_btn_rect = Rect2(right_x, add_y, bar_w, row_h)
	# 关闭按钮在标题右上角
	_close_btn_rect = Rect2(_panel_rect.end.x - PAD - 32.0,
		_panel_rect.position.y + 12.0, 32.0, 32.0)


# ---- 绘制 ----

## 面板的绘制约定（用户裁定：按钮要压在实体上方）
##
## **左边那块不能填色**。面板是盖在拼船场景之上的，一旦涂自己的底，
## 下面的船就被遮住了，玩家看到的又变成「示意图」而不是自己的船。
## 所以整个面板只画两种东西：**外框**（框住可操作范围）和**标记**
## （实体上的描边、按键槽、拖拽中的橡皮筋线）。中间留给真实场景透出来
func _draw() -> void:
	if not visible:
		return

	# 只压一层很淡的暗色，让 UI 浮起来但不遮住船体。
	# **不能画成实底**：实底会把实体盖掉，按钮就变成压在「面板」上而不是船上了
	draw_rect(_frame_rect, Color(0.03, 0.04, 0.06, 0.28))
	draw_rect(_frame_rect, COLOR_BORDER, false, 2.0)

	_draw_text("喷口按键设置", _frame_rect.position + Vector2(PAD, 30.0), COLOR_TEXT, 22)
	# 提示必须写清「拖到空处 = 解除」，否则玩家不知道删除手势是什么
	_draw_text("拖方块到按键槽 = 绑定 ｜ 拖到空处 = 解除 ｜ 点槽改键 ｜ 空白处或 × 关闭",
		_frame_rect.position + Vector2(PAD, 52.0), COLOR_TEXT_DIM, 12)

	_draw_close_button()

	_draw_text("按键槽", Vector2(_right_x, _frame_rect.position.y + 30.0),
		COLOR_TEXT_DIM, 13)

	# **不画静态连线**（用户裁定）：按钮本身就压在实体上，槽里也写着「N 块」，
	# 谁是哪个槽的关系已经由位置表达清楚了，再拉一排横跨半个屏幕的线只是更乱。
	# 但**拖拽中的橡皮筋线要保留**（用户第二轮裁定）：它是操作本身的反馈 —
	# 玩家正在把这块拖向哪里、松手会落到哪个槽，只有这根线能实时告诉他
	for i in _thrusters.size():
		_draw_thruster_box(i)

	for i in slots.size():
		_draw_slot_row(i)

	draw_rect(_add_btn_rect, COLOR_ROW_BG)
	draw_rect(_add_btn_rect, COLOR_BORDER, false, 1.0)
	_draw_text_centered("+ 增加按键", _add_btn_rect, COLOR_TEXT, 14)

	_draw_drag_line()


## 拖拽中的橡皮筋线：从被抓那块按钮的边缘拉向鼠标
##
## **和静态连线是两回事**：静态线表达「已经存在的归属关系」（已删），
## 这根线表达「正在进行的动作」（保留）。前者信息重复，后者是操作反馈
func _draw_drag_line() -> void:
	if _drag_raft == null:
		return
	var rect := _thruster_rect_of(_drag_raft)
	if rect.size.x < 1.0:
		return
	# 锚点取「按钮朝鼠标那一侧的中点」：线不会横穿按钮本身，
	# 视觉上是从按钮边缘「牵出来」的
	var from := rect.get_center()
	if _drag_pos.x < rect.position.x:
		from.x = rect.position.x
	elif _drag_pos.x > rect.end.x:
		from.x = rect.end.x
	if _drag_pos.y < rect.position.y:
		from.y = rect.position.y
	elif _drag_pos.y > rect.end.y:
		from.y = rect.end.y

	# 松手会落到槽上 → 亮黄；否则（会解除配置）→ 红。
	# **颜色就是结果预告**，玩家不用先松手试一次才知道会怎样
	var over_slot := _slot_at(_drag_pos) >= 0
	var moving := _drag_origin.distance_to(_drag_pos) > DRAG_CANCEL_PX
	var color := COLOR_LINK_HL if over_slot else COLOR_UNBOUND
	if not over_slot and not moving:
		# 单击没动：线还没「出发」，用中性色，别一按就红
		color = COLOR_TEXT_DIM
	draw_line(from, _drag_pos, color, 2.0)
	# 末端画个小圆，像被手指捏住的线头
	draw_circle(_drag_pos, 3.0, color)


## 关闭按钮画在**右上角的深色胶囊**上，形状与前身一致（一个方块里一个 ×）
func _draw_close_button() -> void:
	draw_rect(_close_btn_rect, Color(0.16, 0.17, 0.2, 0.92))
	draw_rect(_close_btn_rect, COLOR_BORDER, false, 1.0)
	_draw_text_centered("×", _close_btn_rect, COLOR_TEXT, 20)


## 一块推进器的标记：**画在它的实体矩形上**，不是另找一个位置画个示意图
##
## **底色必须半透明**。这块矩形正好盖住船上的那块推进器，画实底就等于
## 把玩家要看的东西糊掉 —— 他得同时看到「贴图」和「我绑的是什么键」。
## 不透明度取 0.42：够压住贴图的花纹让白字可读，又能看清下面是什么模块
func _draw_thruster_box(p_index: int) -> void:
	var raft := _thrusters[p_index]
	if p_index >= _thruster_rects.size():
		return
	var rect := _thruster_rects[p_index]
	# 相机没注入时矩形退化成空，直接跳过：不然会在屏幕左上角画一个点
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return

	var state := raft._current_state() as ThrusterState
	var is_unbound := state == null or state.key_action == &"" \
		or not InputMap.has_action(state.key_action)
	var is_active := raft == _drag_raft or p_index == _press_slot

	# 已绑用暖紫、未绑用红 —— 未绑的这块在船上本来就有红框（`key_unbound`），
	# 两处同色玩家才对得上号
	draw_rect(rect, Color(0.55, 0.3, 0.85, 0.42) if not is_unbound
		else Color(0.9, 0.2, 0.2, 0.42))
	# 描边走两圈：内圈亮色，外圈暗色。船体贴图有的深有的浅，
	# 单圈亮边压在浅色贴图上会看不出边界
	draw_rect(rect, Color(0, 0, 0, 0.55), false, 4.0)
	draw_rect(rect, COLOR_UNBOUND if is_unbound else Color(0.85, 0.7, 1.0), false, 2.0)

	# 高亮：正在抓的那块再加一圈亮黄，玩家知道自己抓的是哪个
	if is_active:
		draw_rect(rect.grow(4.0), COLOR_LINK_HL, false, 3.0)

	# 拖拽中、且指针不在任何按键槽上 → 松手就是解除。
	# **只描边不写字**：橡皮筋线的颜色已经在预告结果（红 = 会解除），
	# 再往块里塞一行字会把「这块绑的是什么键」盖掉 —— 而那才是玩家此刻最想看的。
	# 只在真的移动过之后才描红：单击时一按就红很吓人
	if raft == _drag_raft and _slot_at(_drag_pos) < 0 \
		and _drag_origin.distance_to(_drag_pos) > DRAG_CANCEL_PX:
		draw_rect(rect.grow(7.0), COLOR_UNBOUND, false, 2.0)

	var short_side := minf(rect.size.x, rect.size.y)
	if short_side < LABEL_MIN_PX:
		return

	# 绑着键的显示键名（这才是玩家要认的东西），没绑的显示「未配置」
	var label := "未配置"
	if state != null and state.key_action != &"" and InputMap.has_action(state.key_action):
		label = _action_key_text(state.key_action)
	if label.is_empty():
		label = "未配置"
	# 字号跟着块大小走：2×2 大推进器的框比 1×1 大一圈，字也该大一圈，
	# 否则大框里一个小字，玩家会以为标错了
	var font_size := clampi(int(short_side * 0.42), 11, 22)
	# 文字加一层深色描边：贴图可能是亮黄色的，纯白字会糊在里面
	draw_string_outline(_font, _centered_text_pos(label, rect, font_size), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.85))
	_draw_text_centered(label, rect, COLOR_TEXT, font_size)


## 动作名 → 显示用的键名。取第一个键，多个键只显示第一个（按钮上放不下）
func _action_key_text(p_action: StringName) -> String:
	if not InputMap.has_action(p_action):
		return ""
	for ev in InputMap.action_get_events(p_action):
		if ev is InputEventKey:
			var code := int((ev as InputEventKey).physical_keycode)
			if code > 0:
				return OS.get_keycode_string(code)
	return ""


func _draw_slot_row(p_index: int) -> void:
	var rect := _slot_rects[p_index]
	var entry := slots[p_index]
	draw_rect(rect, COLOR_ROW_BG_ALT if p_index == _highlight_slot else COLOR_ROW_BG)
	draw_rect(rect, COLOR_LINK_HL if p_index == _highlight_slot else COLOR_BORDER,
		false, 1.0)

	# 文字基线跟着行高走（槽多时行会被压矮），固定 25 会溢出到下一行去
	var base_y := rect.position.y + rect.size.y * 0.62

	# 尾部 × 是删槽区域
	var del_rect := Rect2(rect.end.x - DEL_WIDTH, rect.position.y + 4.0,
		DEL_WIDTH - 4.0, rect.size.y - 8.0)
	draw_rect(del_rect, COLOR_ROW_BG)
	_draw_text_centered("×", del_rect, COLOR_UNBOUND, 16)

	_draw_text("槽 %d" % (p_index + 1), Vector2(rect.position.x + 10.0, base_y),
		COLOR_TEXT_DIM, 12)

	var key_text := "按下任意键…" if p_index == _listening_slot \
		else _keys_to_text(entry["keys"] as Array)
	if key_text.is_empty():
		key_text = "（未绑键）"
	_draw_text(key_text, Vector2(rect.position.x + 64.0, base_y), COLOR_TEXT, 14)

	_draw_text("%d 块" % (entry["raft_ids"] as Array).size(),
		Vector2(rect.end.x - DEL_WIDTH - 56.0, base_y), COLOR_TEXT_DIM, 12)


func _draw_text(p_text: String, p_pos: Vector2, p_color: Color, p_size: int) -> void:
	draw_string(_font, p_pos, p_text, HORIZONTAL_ALIGNMENT_LEFT, -1, p_size, p_color)


## 文字在矩形里居中时的左上基点。**描边与正文必须用同一个基点**，
## 各算一次会让两层字错开一两个像素，看起来像糊了
func _centered_text_pos(p_text: String, p_rect: Rect2, p_size: int) -> Vector2:
	var text_size := _font.get_string_size(p_text, HORIZONTAL_ALIGNMENT_LEFT, -1, p_size)
	return p_rect.position + Vector2(
		(p_rect.size.x - text_size.x) * 0.5,
		(p_rect.size.y + text_size.y * 0.72) * 0.5)


func _draw_text_centered(p_text: String, p_rect: Rect2, p_color: Color, p_size: int) -> void:
	draw_string(_font, _centered_text_pos(p_text, p_rect, p_size), p_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, p_size, p_color)


## physical_keycode → 显示名。空数组返回空串
func _keys_to_text(p_keys: Array) -> String:
	var names: PackedStringArray = []
	for k in p_keys:
		var code := int(k)
		if code <= 0:
			continue
		names.append(OS.get_keycode_string(code))
	return " / ".join(names)


# ---- 输入 ----

func _gui_input(p_event: InputEvent) -> void:
	if not visible:
		return

	if p_event is InputEventMouseButton:
		var mb := p_event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		# 点在这个框之外 = 玩家想关掉面板。**必须自己判**：
		# 面板的 mouse_filter 是 STOP，整个视口的点击都先到它手上，
		# 不判的话点空白处毫无反应，玩家只能去找 × 才能退出
		if mb.pressed and not _frame_rect.has_point(mb.position) \
			and _thruster_at(mb.position) == null:
			close()
			accept_event()
			return
		if mb.pressed:
			_on_press(mb.position)
		else:
			_on_release(mb.position)
		accept_event()
	elif p_event is InputEventMouseMotion:
		_drag_pos = (p_event as InputEventMouseMotion).position
		# 一移动就取消长按：玩家想拖的时候手抖停了一下，不该变成高亮
		if _press_slot >= 0 and _drag_pos.distance_to(_press_origin) > DRAG_CANCEL_PX:
			_press_slot = -1
			_highlight_slot = -1
		# 拖拽中要重绘：「松手解除」的提示随指针进出按键槽而变化，
		# 不重绘的话提示会停在上一次的位置
		if _drag_raft != null:
			queue_redraw()


## 键盘事件单独走 _input：面板开着时改键要能吃到任意键
func _input(p_event: InputEvent) -> void:
	if not visible:
		return
	if not (p_event is InputEventKey):
		return
	var key := p_event as InputEventKey
	if not key.pressed or key.echo:
		return

	# 面板开着就自己处理 ESC：监听中 → 取消监听；未监听 → 关面板。
	# 这里必须 set_input_as_handled，否则组装场景的 _unhandled_input 会把同一次
	# ESC 当成「回航行」，面板里的改动来不及走 close() 写回
	if key.physical_keycode == KEY_ESCAPE or key.keycode == KEY_ESCAPE:
		if _listening_slot >= 0:
			_listening_slot = -1
			queue_redraw()
		else:
			close()
		get_viewport().set_input_as_handled()
		return
	if _listening_slot < 0:
		return

	# 优先 physical_keycode（认键位、不随布局变）；但若 physical 缺失或与
	# keycode 不一致（编辑器嵌入视图转发 / 注入事件 / IME 下出现过 Pause、
	# KP_8 之类的错码），回退到 keycode，否则会绑上一颗玩家没按的键
	var code := int(key.physical_keycode)
	var logical := int(key.keycode)
	if logical > 0 and (code <= 0 or logical != code):
		code = logical
	if code > 0:
		slots[_listening_slot]["keys"] = [code]
		_apply_slot_action(_listening_slot)
	_listening_slot = -1
	queue_redraw()
	get_viewport().set_input_as_handled()


func _on_press(p_pos: Vector2) -> void:
	if _close_btn_rect.has_point(p_pos):
		close()
		return

	if _add_btn_rect.has_point(p_pos):
		_add_slot()
		return

	# 槽：先判右侧 ×（删槽），再判主体（改键）
	for i in _slot_rects.size():
		var rect := _slot_rects[i]
		if not rect.has_point(p_pos):
			continue
		if p_pos.x > rect.end.x - DEL_WIDTH:
			_remove_slot(i)
			return
		_listening_slot = i
		queue_redraw()
		return

	# 推进器：开始拖拽
	var raft := _thruster_at(p_pos)
	if raft != null:
		_drag_raft = raft
		_drag_pos = p_pos
		_drag_origin = p_pos
		_press_slot = -1
		queue_redraw()


func _on_release(p_pos: Vector2) -> void:
	if _drag_raft != null:
		var raft := _drag_raft
		var moved := _drag_origin.distance_to(p_pos) > DRAG_CANCEL_PX
		var slot := _slot_at(p_pos)
		if slot >= 0:
			_bind(raft, slot)
		elif moved:
			# **拖到没有指向任何按键槽的地方松手 = 解除**（用户裁定）。
			# 面板上没有垃圾桶，拖到空处就是删除手势 ——
			# 与拼船里「把模块拖出可行区」是同一套语言，玩家不用另学。
			# ⚠️ 判据是 `_slot_at()` 返回 -1，**不是**「拖到面板外面」：
			# 面板只占右侧一条，拖到左侧船体上也算「没指向按键配置」，同样该解除
			# ⚠️ **必须先判 `moved`**：只点一下（按下即松开）也是 `_slot_at() == -1`，
			# 不判距离的话「点一下看看」就直接把玩家配好的键删了，而且不报错
			_unbind(raft)
		_drag_raft = null
		_drag_pos = Vector2.ZERO
		_press_slot = -1
		_highlight_slot = -1
		queue_redraw()
		return

	# 没在拖拽：按下与松开都在同一个槽上才进长按计时
	var slot_now := _slot_at(p_pos)
	if slot_now >= 0 and slot_now == _press_slot:
		_press_time = 0.0
	else:
		_press_slot = -1
		_highlight_slot = -1
	queue_redraw()


## 解除一块推进器的按键配置。返回是否真的解除了（本来就未配置则返回 false）
## **只清 key_action，不动槽**：槽是玩家建的动作，还有别的推进器挂在上面时
## 删槽会把别人一起拆掉
func _unbind(p_raft: Raft) -> bool:
	if p_raft == null or not is_instance_valid(p_raft):
		return false
	var state := p_raft._current_state() as ThrusterState
	if state == null:
		return false

	var rid := p_raft.get_instance_id()
	var had := false
	for entry in slots:
		var ids: Array = entry["raft_ids"]
		# ⚠️ Godot 的 `Array.erase()` 返回 void，不能写 `if ids.erase(rid):`
		# （报 `Cannot get return value of call to "erase()" because it returns "void"`）
		if ids.has(rid):
			ids.erase(rid)
			had = true
	# key_action 也清掉：只从槽里摘掉、留着动作名的话，
	# 这块推进器仍会被那个键驱动，而界面上已经找不到它归属哪个槽了
	had = had or state.key_action != &""
	state.key_action = &""
	if had:
		refresh_marks()
		AudioManager.play_sfx(&"oh_yeah", -14.0)
	return had


# ---- 编辑动作 ----

func _add_slot() -> void:
	# 动作名按槽位数生成，但**删过槽再加会重名**（旧 thrust_1 还在），
	# ensure_action 会把重名旧槽的键一并清掉 → 表现为「之前绑好的推进器突然不响应」。
	# 所以取下一个未被占用的编号
	var idx := slots.size() + 1
	var action := StringName("thrust_%d" % idx)
	while _action_in_use(action):
		idx += 1
		action = StringName("thrust_%d" % idx)
	slots.append({"action": action, "keys": [], "raft_ids": []})
	ensure_action(action, [])
	# 点「增加按键」后直接进入「按下任意键…」监听：
	# 教程只说「点击增加按键设置按键」，不自动监听的话玩家按什么键都没反应
	_listening_slot = slots.size() - 1
	_refresh_layout()
	queue_redraw()


func _action_in_use(p_action: StringName) -> bool:
	for entry in slots:
		var e := entry as Dictionary
		if StringName(e.get("action", "")) == p_action:
			return true
	return false


## 删槽**必须先解绑**：不解绑的话那些推进器的 key_action 指向一个不存在的动作，
## is_action_pressed 会报错并返回 false，表现为「推进器突然不动了」，玩家看不出原因
func _remove_slot(p_index: int) -> void:
	var entry := slots[p_index]
	for rid in (entry["raft_ids"] as Array).duplicate():
		var raft := instance_from_id(rid) as Raft
		if raft == null or not is_instance_valid(raft):
			continue
		var state := raft._current_state() as ThrusterState
		if state != null:
			state.key_action = &""
	slots.remove_at(p_index)
	_reset_interaction()
	_refresh_layout()
	refresh_marks()
	queue_redraw()


## 一块推进器最多绑一个键：**绑定是「移动」不是「追加」**
## 21.7 的力偶是「多块用同一个键」，不是「一块听多个键」
func _bind(p_raft: Raft, p_slot: int) -> void:
	if p_slot < 0 or p_slot >= slots.size():
		return
	var state := p_raft._current_state() as ThrusterState
	if state == null:
		return

	var rid := p_raft.get_instance_id()
	# 先从所有槽里摘掉它，再绑到新槽 —— 保证「一块推进器最多一个键」
	for entry in slots:
		(entry["raft_ids"] as Array).erase(rid)

	state.key_action = slots[p_slot]["action"]
	(slots[p_slot]["raft_ids"] as Array).append(rid)
	_apply_slot_action(p_slot)
	refresh_marks()


## 把某个槽的动作名与键写进 InputMap，让改键立刻生效
func _apply_slot_action(p_index: int) -> void:
	if p_index < 0 or p_index >= slots.size():
		return
	var entry := slots[p_index]
	ensure_action(StringName(entry["action"]), entry["keys"] as Array)


# ---- 命中判定 ----

func _thruster_at(p_pos: Vector2) -> Raft:
	for i in _thruster_rects.size():
		if _thruster_rects[i].has_point(p_pos):
			return _thrusters[i]
	return null


func _thruster_rect_of(p_raft: Raft) -> Rect2:
	for i in _thrusters.size():
		if _thrusters[i] == p_raft and i < _thruster_rects.size():
			return _thruster_rects[i]
	return Rect2()


## 槽命中：排除右侧 × 那一段（那里是删槽）
func _slot_at(p_pos: Vector2) -> int:
	for i in _slot_rects.size():
		var rect := _slot_rects[i]
		if not rect.has_point(p_pos):
			continue
		if p_pos.x > rect.end.x - DEL_WIDTH:
			continue
		return i
	return -1
