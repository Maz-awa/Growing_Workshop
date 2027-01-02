extends StageScene
## 组装场景：拼船。**船钉在原点且不旋转**，所以格子坐标恒等于世界坐标
##
## **这是双场景分离的全部理由**：`RaftManager.grid` 的 key 是船体局部格坐标，
## 而拼船的命中判定必须走鼠标的世界坐标。船一离开原点，两者就错开，
## 表现为「模块拖不动」——并且任何地方都不报错。
##
## 单场景方案里要靠每处手减 `player_ship.global_position` 来维持，
## 拖拽、落位、包围盒、游玩区判定、端口三角……漏一处就是同一个哑 bug。
## 拆开之后这里 `reset_to_origin()` + `rotation = 0`，整条链不需要任何补偿。
##
## 本场景不读任何输入：拿起 / 拖拽 / 旋转 / 拆除全交给 Interaction 节点。
## 对外只提供：候选数据、背包槽命中判定、预制体实例化、相机重算、游玩区判定。

## 背包一行几列，侧栏 568 宽时 4 列刚好
const CANDIDATE_COLUMNS: int = 4
## 背包槽之间的间距
const CANDIDATE_GAP: float = 6.0
## 背包槽允许的最小边长，侧栏再窄也不会缩到看不清
const CANDIDATE_MIN_CELL: float = 48.0
## 纵向滚动条占的宽度，算格子大小时要扣掉
const CANDIDATE_SCROLL_BAR_WIDTH: float = 14.0
## 槽内模块相对槽边长的比例，留一圈边看得出是「槽」而不是「块」
const SLOT_RAFT_RATIO: float = 0.86
## 槽底部名称条占槽边长的比例，模块往上让出这一段
const SLOT_NAME_HEIGHT_RATIO: float = 0.22
## 名称字号相对槽边长的比例
const SLOT_NAME_FONT_RATIO: float = 0.105
## 数量角标字号相对槽边长的比例，比名称小一档，不抢模块的注意力
const SLOT_BADGE_FONT_RATIO: float = 0.095
## 数量角标的字色与描边：槽内底色深浅不一，描边保证任何底色下都读得清
const SLOT_BADGE_COLOR := Color(1.0, 0.92, 0.55, 1.0)
const SLOT_BADGE_OUTLINE := Color(0.05, 0.06, 0.08, 0.95)
## 未选中槽的背景压暗，选中槽保持原色
const SLOT_DIM := Color(0.55, 0.6, 0.66, 1.0)
## 相机至少显示这么多格（宽、高），船再小也不会放到贴脸
const MIN_VIEW_CELLS: float = 9.0
## 相机在船包围盒四周额外留出的格数
## 不留的话船边缘正好压在游玩区边界上，那一圈恰好是唯一能接新模块的位置
const VIEW_PADDING_CELLS: float = 2.0
## 缩放上限：整块放置区都能看见时最多放大到这个倍率
const BUILD_ZOOM_MAX: float = 6.0
## 缩放下限：船撑满放置区时最多拉远到这个倍率
const BUILD_ZOOM_MIN: float = 1.0
const BAG_SLOT_SCENE := preload("res://_Project/raft/prefabs/bag_slot.tscn")
## 返回主界面的目标场景。与 Sandbox.TITLE_SCENE / PlayerShip.TITLE_SCENE 相同路径
const TITLE_SCENE := "res://_Project/Scenes/main.tscn"

## 据点组装模式的上下文：本场景由 Sandbox 叠加在航行场景上方，
## 航行被整棵树暂停；退出时不切场景，而是回调 Sandbox 关闭叠加层。
var _outpost_shop: ShopState = null
var _outpost_id: String = ""
var _outpost_title: String = ""
var _outpost_exit_callback: Callable = Callable()

## 背包里所有模块的配置，顺序即显示顺序
var candidates: Array[RaftConfig] = []
## 与 candidates 等长的朝向表：每块模块在背包里各自记着自己的朝向
## 共用一份全局角度的话转一次全都转，玩家无法只给某一块预定朝向
var bag_rots: Array[int] = []
## 当前选中的下标，-1 表示没有
var selected_index: int = -1
## 槽下标 → candidates 下标的映射
## 同配置合并成一槽后，槽位序不再等于候选序
var slot_first_index: Array[int] = []

var _started: bool = false
## 游戏内音量选项面板（与主界面共用 OptionsPanel 组件）
var _options_panel: OptionsPanel = null
## 对局内图鉴面板（放在独立高层 CanvasLayer，打开时暂停拼船）
var _codex_panel: CodexPanel = null
var _codex_paused_tree: bool = false
## 返回主界面前的「是否保存」确认层
var _save_prompt_overlay: Control = null

@onready var player_ship: PlayerShip = %PlayerShip
@onready var camera: Camera2D = %Camera2D
@onready var interaction: Node = %Interaction
@onready var candidate_scroll: ScrollContainer = %CandidateScroll
@onready var candidate_bar: GridContainer = %CandidateBar
@onready var rotate_left_button: Button = %RotateLeftButton
@onready var rotate_right_button: Button = %RotateRightButton
@onready var thruster_key_button: Button = %ThrusterKeyButton
@onready var clear_orphans_button: Button = %ClearOrphansButton
@onready var shop_button: Button = %ShopButton
@onready var voyage_button: Button = %VoyageButton
@onready var options_button: Button = %OptionsButton
@onready var codex_button: Button = %CodexButton
@onready var return_title_button: Button = %ReturnTitleButton
@onready var gold_label: Label = %GoldLabel
@onready var shop_panel: ShopPanel = %ShopPanel
@onready var thruster_key_panel: ThrusterKeyPanel = %ThrusterKeyPanel


## 由 Sandbox 在 add_child 之前调用：把场景切到「据点组装」模式。
## 该模式下商店使用这个据点独立的 ShopState；退出走回调，不切走航行场景。
func configure_outpost_build(
		p_shop: ShopState,
		p_outpost_id: String,
		p_outpost_title: String,
		p_exit_callback: Callable
) -> void:
	_outpost_shop = p_shop
	_outpost_id = p_outpost_id
	_outpost_title = p_outpost_title
	_outpost_exit_callback = p_exit_callback


func is_outpost_build() -> bool:
	return _outpost_shop != null and _outpost_exit_callback.is_valid()


func _ready() -> void:
	if is_outpost_build():
		shop_button.text = "据点商店"
	rotate_left_button.pressed.connect(_on_rotate_pressed.bind(-1))
	rotate_right_button.pressed.connect(_on_rotate_pressed.bind(1))
	thruster_key_button.pressed.connect(_on_thruster_key_pressed)
	# 新移动系统使用固定 WASD，旧的喷口按键绑定面板不再使用
	thruster_key_button.visible = false
	thruster_key_panel.visible = false
	clear_orphans_button.pressed.connect(_on_clear_orphans_pressed)
	shop_button.pressed.connect(_on_shop_pressed)
	voyage_button.pressed.connect(_on_voyage_pressed)
	options_button.pressed.connect(_on_options_pressed)
	codex_button.pressed.connect(_on_codex_pressed)
	return_title_button.pressed.connect(_on_return_title_pressed)

	var ui_layer := get_node_or_null("UILayer") as CanvasLayer

	# 模块悬停提示（鼠标指向船上模块时显示名字/储能/冷却等状态）
	var tooltip := ModuleTooltip.new()
	if ui_layer != null:
		ui_layer.add_child(tooltip)
	else:
		add_child(tooltip)
	tooltip.setup(player_ship)
	if shop_panel != null:
		tooltip.set_blocker(shop_panel)

	# 音量选项面板与主界面共用同一组件；关闭时恢复拼船输入
	_options_panel = OptionsPanel.new()
	_options_panel.closed.connect(_on_options_closed)
	if ui_layer != null:
		ui_layer.add_child(_options_panel)
	else:
		add_child(_options_panel)

	# 对局内图鉴：独立高层（压过拼船/商店/教程层，低于胜利与死亡层）
	var codex_layer := CanvasLayer.new()
	codex_layer.name = "CodexLayer"
	codex_layer.layer = 110
	codex_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(codex_layer)
	_codex_panel = CodexPanel.new()
	_codex_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	_codex_panel.closed.connect(_on_codex_closed)
	codex_layer.add_child(_codex_panel)

	# 返回主界面前的保存确认层
	_build_save_prompt(ui_layer)

	# 星空视差背景（组装场景也用同一套 4 层星盘）
	var starfield := preload("res://_Project/game/starfield_background.gd").new()
	add_child(starfield)


func get_camera() -> Camera2D:
	return camera if is_instance_valid(camera) else null


func _physics_process(_delta: float) -> void:
	if not _started:
		_started = true
		_start()
		return

	_refresh_status_labels()


## Esc 回航行。**这里是唯一的出路**：组装场景没有别的关闭方式，
## 关不掉就是死锁（旧单场景靠面板 visible 开关，现在没有面板了）。
## 走 _unhandled_input 而不是 _physics_process：喷口按键面板在自己的 _input 里
## 先吃掉 ESC（取消监听/关面板并 set_input_as_handled），被吃掉的 ESC 不能再切场景
func _unhandled_input(p_event: InputEvent) -> void:
	if not p_event.is_action_pressed(&"ui_cancel"):
		return
	# 先标记已处理：切场景会把本节点从树里摘掉，之后再 get_viewport() 就是 null
	get_viewport().set_input_as_handled()
	# 保存确认层优先：Esc = 取消，不返回航行
	if _save_prompt_overlay != null and _save_prompt_overlay.visible:
		_close_save_prompt()
		return
	if shop_panel.visible:
		shop_panel.close()
	else:
		_on_voyage_pressed()


## 进场：船归零、恢复布局、清浮空、建图、算相机，最后放开输入
## 顺序有讲究：先摆木筏再建图；先建图再算几何中心（相机要用）；清浮空在算相机之前
func _start() -> void:
	# 据点组装时航行场景还在下面暂停着，子弹（含挂在 current_scene 下的真实子弹）
	# 必须原样留着；`clear_all_bullets()` 会按 world_bullet 组清全场，不能调。
	# 普通组装切走了航行场景，清一次没问题。
	if not is_outpost_build():
		player_ship.clear_all_bullets()
	# ⚠️ **必须归零 + 回正**：这是本场景成立的前提。
	# grid 的 key 是局部格坐标，鼠标判定走世界坐标，两者相等才换得起来
	# （详情见文件头）。不归零的话模块拖不动，且不报错
	player_ship.reset_to_origin()
	player_ship.rotation = 0.0
	player_ship.velocity = Vector2.ZERO
	player_ship.angular_velocity = 0.0
	player_ship.is_movement_enabled = false
	player_ship.move_bounds = Rect2(Vector2(-1e6, -1e6), Vector2(2e6, 2e6))

	_restore_layout()

	# 新移动系统使用固定 WASD，不再恢复旧的推进器按键与未绑定标记

	# ⚠️ **组装场景不建连接图**，只算物理量。
	#
	# 两个理由：
	# ① `build_links()` 会把 `hide_unconnected_inputs` 置 true → 未接上游的
	#    输入口全部不画。可拼船时玩家**正要**看着这些口决定往哪接，
	#    隐藏之后他看到的是「这块模块没有输入口」，直接拼错
	# ② 放置合法性只走物理相邻（`_can_attach()` 的格子 BFS），不看端口，
	#    所以这里根本不需要弹药流图
	#
	# 但 `refresh_physics()` 必须调：几何中心与质量/惯量全在那里面算，
	# 不调的话相机围着 (0,0) 转，船一长出去就跑偏，**且不报错**
	player_ship.raft_manager.refresh_physics()
	player_ship.geometry_center.position = player_ship.raft_manager.ship_bounds_center

	# 存档或旧布局里可能带进与核心断开的模块，进组装时顺手收拾干净
	interaction.cleanup_orphans()

	reload_bag()
	refit_camera()

	# 组装场景**不跑任何模块逻辑**：拼船时金币自己涨、弹药自己流，
	# 拼装结果就跟放下去的瞬间对不上
	set_all_rafts_running(false)
	# 也砍掉发射：本场景没有战斗，「核心在造弹」只是噪音
	set_all_cores_firing(false)

	interaction.on_start()
	_refresh_status_labels()

	# **进场落盘一次**：清完悬浮、布局就位之后才存，存下来的是「刚进场的事实」。
	# 这是崩溃 / 强杀场景下唯一留存的进度——那种退出拿不到
	# NOTIFICATION_WM_CLOSE_REQUEST，Sandbox 也就没机会调 save_now()
	save_now()

	print("[组装] 进入拼船，背包 %d 块" % candidates.size())


## 回航行。**必须先落盘再切场景**：切完之后本场景的 player_ship 已出树，
## 再读布局就是空的（Sandbox.switch_scene 里也兜了一次，双保险）
func _on_voyage_pressed() -> void:
	leave_building()


## 「返回航行」的唯一实现。空格键与按钮都走这里
## **持物中不能走**：BOARD 来源在拿起时就 remove_raft() 了，
## 那块模块此刻只在 held_config 里，既不在 layout 也不在 bag。
## 存下去等于把它吃掉，而且不报错
func leave_building() -> void:
	if interaction.is_holding:
		_flash_button(voyage_button, "先放下模块")
		return

	save_now()
	if is_outpost_build():
		# 据点模式：航行场景还在下面被暂停着，交回 Sandbox 关闭叠加层并恢复。
		# 不在本场景里直接 request_scene，否则会销毁被暂停的敌人与子弹。
		_outpost_exit_callback.call()
		return
	request_scene(&"voyage")


func save_now() -> void:
	if run_data == null or not is_instance_valid(player_ship):
		return
	_save_layout()
	# ⚠️ **组装场景绝不能覆盖 core_position / ship_rotation**
	#
	# 本场景把船钉在原点、rotation 归零（见 _start）。在这里「如实」写一次，
	# 就等于把玩家开出去两千米的位置**清成原点** —— 而他只是进来改了块模块。
	# 而且不报错，表现是「去组装一趟回来船就回出生点了」
	#
	# 位置与朝向只在航行场景里写（voyage_scene.save_now）。
	# 本场景唯一该落的盘就是 layout，其余字段原样带过去
	SaveManager.write(run_data.to_dict())


## 把场上木筏写回 run_data.layout
## 走 get_rafts()：多格模块在 grid 里占多格，用 grid.values() 会重复写同一条
func _save_layout() -> void:
	if run_data == null or not is_instance_valid(player_ship):
		return
	run_data.layout.clear()
	for raft in player_ship.raft_manager.get_rafts():
		if not is_instance_valid(raft) or raft.config == null:
			continue
		# 核心由 initial_layout 生成，不进存档
		# 判 is_core：聚能/弹射也定时输出，但它们必须能存进 layout
		if raft.config.is_core:
			continue
		var placement := RaftPlacement.new()
		placement.cell = raft.cell
		placement.raft_rot = raft.raft_rot
		placement.config = raft.config
		run_data.layout.append(placement)


## 按 run_data.layout 把玩家木筏摆回来，核心由 initial_layout 生成
func _restore_layout() -> void:
	if run_data == null:
		return
	var manager := player_ship.raft_manager
	var installed_counts: Dictionary = {}
	for placement in run_data.layout:
		if placement == null or placement.config == null:
			continue
		# 尺寸 / 安装上限改动后，老档布局可能放不下：不合法就退回背包，不硬塞进 grid
		# 传送带不可回收，不合法时直接丢弃，不能塞进背包
		if not manager.can_restore_placement(placement, installed_counts):
			if not placement.config.resource_path.contains("/belt_"):
				run_data.bag.append(placement.config)
			continue
		var raft := manager.spawn_raft(placement)
		# 补上的模块也得是停的，否则「组装时模块不跑」只在切换那一刻成立
		if raft != null:
			raft.logic_enabled = false


func _refresh_status_labels() -> void:
	if not is_instance_valid(gold_label):
		return
	gold_label.text = "金币 %d" % int(RunData.gold)


## 全体模块的逻辑总闸。与 set_all_cores_firing() **不是一回事**：
## 那个只停定时产出（被动模块照跑），这个把 _physics_process 整段拦住。
## 用 get_rafts() 而不是 get_tickers()：**要覆盖全部模块**，
## 漏掉被动模块（转化 / 护盾）就是它们还在偷偷结算
func set_all_rafts_running(p_running: bool) -> void:
	for raft in player_ship.raft_manager.get_rafts():
		raft.logic_enabled = p_running


## 开关所有定时输出模块的产出（核心 + 聚能 + 弹射）
func set_all_cores_firing(p_is_firing: bool) -> void:
	for ticker in player_ship.raft_manager.get_tickers():
		ticker.is_firing = p_is_firing


# ---- 几何：组装期是「屏幕游玩区」，与航行期的世界矩形不是一回事 ----

## 侧栏占掉的屏幕区域。组装时侧栏常驻，所以游玩区就是左边那一块
func get_play_area_screen_rect() -> Rect2:
	var viewport := get_viewport_size_for(1.0)
	var usable_width := maxf(viewport.x - get_ui_panel_width(), 0.0)
	return Rect2(Vector2.ZERO, Vector2(usable_width, viewport.y))


## 这一格是否在可放置区域内
## **组装场景专用**：船在原点，把格子坐标当世界坐标用就能直接换屏幕坐标
func is_inside_play_area(p_cell: Vector2i) -> bool:
	var cam := get_camera()
	if cam == null:
		return true

	var zoom := maxf(cam.zoom.x, 0.01)
	var viewport_center := get_viewport_size_for(1.0) * 0.5
	var screen_rect := get_play_area_screen_rect()

	# 世界坐标 → 屏幕坐标：screen = 视口中心 + (world - camera) * zoom
	var screen := viewport_center + (Vector2(p_cell) * Raft.CELL_SIZE - cam.global_position) * zoom

	# 整格四边都要在游玩区内，避免半格悬在外面
	var half := Raft.CELL_SIZE * 0.5 * zoom
	return (
		screen.x - half >= screen_rect.position.x
		and screen.x + half <= screen_rect.end.x
		and screen.y - half >= screen_rect.position.y
		and screen.y + half <= screen_rect.end.y
	)


## 相机：让整条船装进可见区，船越大拉得越远
func refit_camera() -> void:
	var cam := get_camera()
	if cam == null:
		return
	var rect := _get_ship_bounds()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return

	var view := get_play_view_size()
	var min_view := MIN_VIEW_CELLS * Raft.CELL_SIZE
	var pad := VIEW_PADDING_CELLS * Raft.CELL_SIZE * 2.0
	var content := Vector2(
		maxf(rect.size.x, min_view) + pad,
		maxf(rect.size.y, min_view) + pad
	)

	var fit_zoom := minf(view.x / content.x, view.y / content.y)
	fit_zoom = clampf(fit_zoom, BUILD_ZOOM_MIN, BUILD_ZOOM_MAX)

	cam.zoom = Vector2.ONE * fit_zoom
	cam.global_position = get_camera_position_for_center(fit_zoom, rect.get_center())


## 场上所有木筏的包围盒
## **组装场景里船在原点，所以不需要加船位移**——加反而会翻倍偏出去
func _get_ship_bounds() -> Rect2:
	var cells: Array = player_ship.raft_manager.grid.keys()
	if cells.is_empty():
		return Rect2(Vector2.ZERO, Vector2.ZERO)

	var min_cell: Vector2i = cells[0]
	var max_cell: Vector2i = cells[0]
	for cell in cells:
		var c: Vector2i = cell
		min_cell = Vector2i(mini(min_cell.x, c.x), mini(min_cell.y, c.y))
		max_cell = Vector2i(maxi(max_cell.x, c.x), maxi(max_cell.y, c.y))

	var half := Raft.CELL_SIZE * 0.5
	var top_left := Vector2(min_cell) * Raft.CELL_SIZE - Vector2(half, half)
	var bottom_right := Vector2(max_cell) * Raft.CELL_SIZE + Vector2(half, half)
	return Rect2(top_left, bottom_right - top_left)


# ---- 背包 ----

## 从 run_data.bag 重建候选列表
func reload_bag() -> void:
	_candidates_from_bag()
	refresh_bag_display()


## 从 run_data.bag 重建候选列表并刷新显示
func refresh_bag_display() -> void:
	_candidates_from_bag()
	rebuild_bag_visuals()


## **只重建显示，不动朝向表**。旋转按钮走这条路径。
##
## ⚠️ 旋转**不能**调 refresh_bag_display()：那个会先 `_candidates_from_bag()`
## 把 `bag_rots` 整个清空再全填 `Direction.UP`，等于把刚转的朝向立刻冲掉。
## 症状是「按旋转按钮，图标和预览都没变」——不报错，因为数据流本身是自洽的
func rebuild_bag_visuals() -> void:
	_rebuild_slots()


func _candidates_from_bag() -> void:
	candidates.clear()
	bag_rots.clear()
	if run_data == null:
		return
	for config in run_data.bag:
		if config != null and not config.resource_path.contains("/belt_"):
			candidates.append(config)
			bag_rots.append(Direction.UP)
	selected_index = 0 if not candidates.is_empty() else -1


## 刷新背包槽：每类模块一个面板 + 一个真的模块实例 + 右上角数量角标
## 用 raft 实例而不是按钮图标，玩家才能看见端口三角和中心色
##
## 同类型合并的依据是「同一个 RaftConfig 资源实例」：
## 商店与拆下回流传的都是同一份引用，按对象当 key 分组即可
func _rebuild_slots() -> void:
	for child in candidate_bar.get_children():
		candidate_bar.remove_child(child)
		child.queue_free()

	slot_first_index.clear()
	candidate_scroll.visible = not candidates.is_empty()
	if candidates.is_empty():
		return

	var bar_width := maxf(candidate_scroll.size.x - CANDIDATE_SCROLL_BAR_WIDTH, CANDIDATE_MIN_CELL)
	var cell := maxf(
		(bar_width - CANDIDATE_GAP * (CANDIDATE_COLUMNS - 1)) / CANDIDATE_COLUMNS,
		CANDIDATE_MIN_CELL
	)
	candidate_bar.columns = CANDIDATE_COLUMNS
	candidate_bar.add_theme_constant_override("h_separation", CANDIDATE_GAP)
	candidate_bar.add_theme_constant_override("v_separation", CANDIDATE_GAP)

	var groups: Array = []
	var group_of: Dictionary = {}
	for i in candidates.size():
		var config := candidates[i]
		if config == null:
			continue
		if not group_of.has(config):
			var group := {"config": config, "count": 0, "first": i}
			group_of[config] = group
			groups.append(group)
		var found: Dictionary = group_of[config]
		found["count"] = int(found["count"]) + 1

	for group in groups:
		var entry: Dictionary = group
		var config := entry["config"] as RaftConfig
		var count := int(entry["count"])
		var first := int(entry["first"])
		slot_first_index.append(first)

		var slot := BAG_SLOT_SCENE.instantiate() as PanelContainer
		slot.custom_minimum_size = Vector2(cell, cell)
		# 用 modulate 而不是 self_modulate：后者只压面板本身，槽里的模块不受影响
		var is_selected := (
			selected_index >= 0
			and selected_index < candidates.size()
			and candidates[selected_index] == config
		)
		slot.modulate = Color.WHITE if is_selected else SLOT_DIM
		candidate_bar.add_child(slot)

		var inner := slot.get_node(^"Inner") as Control
		var raft := instantiate_prefab(config)
		if raft != null:
			# 背包里的模块只显示，不跑行为、不参与任何碰撞查询
			# **两道闸都要关**：`set_physics_process` 挡的是帧回调，
			# `logic_enabled` 挡的是模块逻辑本身。只关前者时，任何绕开来的一拍
			# 都会走到 `_send()` → `_get_bullet_manager()`，而预览实例没有船、
			# 也就没有 BulletManager，表现是一串「Node not found: %BulletManager」
			raft.set_physics_process(false)
			raft.logic_enabled = false
			raft.collision_layer = 0
			raft.collision_mask = 0
			raft.z_index = 0
			inner.add_child(raft)
			raft.remove_from_group(&"raft")
			raft.apply_config(config)
			raft.raft_rot = bag_rots[first]

		var label := inner.get_node(^"Name") as Label
		label.text = config.display_name

		var badge := inner.get_node(^"Badge") as Label
		badge.text = "×%d" % count
		badge.visible = count > 1

		_layout_slot(cell, raft, label, badge)
		inner.resized.connect(_relayout_slot.bind(inner, raft, label, badge))


## 摆一个槽里的内容：模块居中在上方，名称贴底，数量角标贴右上
## 边长由调用方直接给，不读 inner.size——PanelContainer 的子节点布局是延迟的
func _layout_slot(p_side: float, p_raft: Raft, p_label: Label, p_badge: Label) -> void:
	if p_side <= 0.0:
		return

	var name_height := p_side * SLOT_NAME_HEIGHT_RATIO
	var art_height := p_side - name_height
	var pad := p_side * 0.07

	if is_instance_valid(p_raft):
		# 多格模块按最长边缩放（2×2 大推进器等），否则只按 1×1 算会超出槽外框
		var max_side := float(maxi(p_raft.get_size().x, p_raft.get_size().y))
		p_raft.scale = Vector2.ONE * (art_height / (Raft.CELL_SIZE * max_side)) * SLOT_RAFT_RATIO
		p_raft.position = Vector2(p_side * 0.5, art_height * 0.5)

	if is_instance_valid(p_label):
		p_label.size = Vector2(p_side, name_height)
		p_label.position = Vector2(0.0, art_height)
		p_label.add_theme_font_size_override("font_size", maxi(int(p_side * SLOT_NAME_FONT_RATIO), 8))

	if is_instance_valid(p_badge):
		p_badge.size = Vector2(maxf(p_side - pad * 2.0, 1.0), p_side * SLOT_NAME_HEIGHT_RATIO)
		p_badge.position = Vector2(pad, pad * 0.5)
		p_badge.add_theme_font_size_override("font_size", maxi(int(p_side * SLOT_BADGE_FONT_RATIO), 8))


func _relayout_slot(p_inner: Control, p_raft: Raft, p_label: Label, p_badge: Label) -> void:
	if not is_instance_valid(p_inner):
		return
	_layout_slot(minf(p_inner.size.x, p_inner.size.y), p_raft, p_label, p_badge)


## 一块模块退回背包：候选表、朝向表、run_data.bag 三处必须一起动
## bag 是存档真相，另外两个只是它的显示副本，漏一处就会「退出重进又变回来」
func add_candidate(p_config: RaftConfig, p_rot: int) -> void:
	if p_config == null:
		return
	# 传送带不可购买、不可回收，任何路径都不应把它塞进背包
	if p_config.resource_path.contains("/belt_"):
		return
	set_config_rot(p_config, p_rot)
	candidates.append(p_config)
	bag_rots.append(p_rot)
	selected_index = candidates.size() - 1
	if run_data != null:
		run_data.bag.append(p_config)
	rebuild_bag_visuals()


## 同类合并成一槽后只剩一份朝向可显示，新放回的这块定调，整类跟着对齐
func set_config_rot(p_config: RaftConfig, p_rot: int) -> void:
	if p_config == null:
		return
	for i in candidates.size():
		if candidates[i] == p_config:
			bag_rots[i] = p_rot


## 一块模块从背包拿走，下标越界就什么都不做
func take_candidate(p_index: int) -> void:
	if p_index < 0 or p_index >= candidates.size():
		return
	var config := candidates[p_index]
	candidates.remove_at(p_index)
	bag_rots.remove_at(p_index)
	selected_index = mini(p_index, candidates.size() - 1)
	if run_data != null:
		# bag 里可能有重复的同一份配置，erase 只摘掉一个，正好
		run_data.bag.erase(config)
	rebuild_bag_visuals()


func set_selected(p_index: int) -> void:
	if p_index < 0 or p_index >= candidates.size():
		return
	selected_index = p_index
	rebuild_bag_visuals()


## 鼠标是否落在右侧栏区域。指针在侧栏上一律视为「要回背包」，不会被当成落位
func is_in_bag_area(p_screen: Vector2) -> bool:
	return p_screen.x >= get_ui_panel_left()


## 屏幕坐标落在哪个背包槽上，没有就返回 -1
## 返回值是**候选下标**，不是槽下标：同类合并后两者不再相等
func get_bag_slot_at(p_screen: Vector2) -> int:
	if not candidate_scroll.visible:
		return -1
	if not candidate_scroll.get_global_rect().has_point(p_screen):
		return -1

	var slots := candidate_bar.get_children()
	for i in slots.size():
		var slot := slots[i] as Control
		if slot == null or not slot.get_global_rect().has_point(p_screen):
			continue
		if i < slot_first_index.size():
			return slot_first_index[i]
		return -1
	return -1


## 按配置的预制体实例化一块木筏
## 取场景的优先级统一交给 RaftManager.get_scene_for()，这里不重复一套
func instantiate_prefab(p_config: RaftConfig) -> Raft:
	if p_config == null:
		return null
	var placement := RaftPlacement.new()
	placement.config = p_config
	var scene := player_ship.raft_manager.get_scene_for(placement)
	if scene == null:
		return null
	return scene.instantiate() as Raft


# ---- 侧栏按钮 ----

func _on_rotate_pressed(p_step: int) -> void:
	interaction.rotate_all(p_step)


## 按当前悬空数刷新按钮。**常驻不隐藏**：隐藏会让玩家不知道有这个功能
func refresh_orphan_ui(p_count: int = -1) -> void:
	if not is_instance_valid(clear_orphans_button):
		return
	var count: int = p_count
	if count < 0:
		count = interaction.orphan_count()
	clear_orphans_button.disabled = count == 0
	if count > 0:
		clear_orphans_button.text = "清理悬空 (%d)" % count
	else:
		clear_orphans_button.text = "清理悬空"


func _on_clear_orphans_pressed() -> void:
	interaction.clear_orphans()
	refit_camera()
	refresh_orphan_ui()


## 打开商店。必须关掉拼船输入，否则在面板上点一下会同时拿起模块
func _on_shop_pressed() -> void:
	if shop_panel.visible:
		return
	shop_panel.run_data = run_data
	shop_panel.configs = raft_configs
	# 波次商店 = RunData 自身；据点商店 = 该据点的独立 ShopState
	shop_panel.shop_state = _outpost_shop if is_outpost_build() else run_data
	shop_panel.outpost_id = _outpost_id
	shop_panel.is_outpost_shop = is_outpost_build()
	if is_outpost_build():
		shop_panel.shop_title = "据点商店 · %s" % _outpost_title
	else:
		shop_panel.shop_title = "模块商店"
	shop_panel.on_changed = _on_shop_changed
	shop_panel.preview_factory = instantiate_prefab
	shop_panel.open()
	_refresh_interaction_active()


## 商店买完 / 关掉面板：金币变了，背包内容也可能变了（买来的只进 bag）
## ⚠️ **必须重读 bag**：商店的 _buy() 只往 run_data.bag 里 append，
## 而背包界面读的是 candidates/bag_rots 这两个**显示副本**。
## 不重读的话玩家花完钱回到组装面板，背包里什么都没有 —— 钱扣了、货没到
func _on_shop_changed() -> void:
	refresh_bag_display()
	_refresh_interaction_active()
	_refresh_status_labels()


## 教程用：商店面板是否打开
func is_shop_open() -> bool:
	return shop_panel != null and is_instance_valid(shop_panel) and shop_panel.visible


## 教程用：金币发放后刷新商店的升级按钮/金币显示，不重抽货架
func refresh_shop_for_tutorial() -> void:
	if shop_panel != null and is_instance_valid(shop_panel):
		shop_panel.refresh_tutorial_state()


## 打开喷口按键面板
func _on_thruster_key_pressed() -> void:
	if thruster_key_panel.visible:
		return
	thruster_key_panel.run_data = run_data
	thruster_key_panel.player_ship = player_ship
	thruster_key_panel.camera = get_camera()
	thruster_key_panel.on_closed = _on_thruster_key_closed
	thruster_key_panel.open()
	_refresh_interaction_active()


func _on_thruster_key_closed() -> void:
	# 关面板就落盘：玩家绑好键直接退出的话，不写就丢了，
	# 而界面明明显示已绑好，他下次进来会以为存档坏了。
	# ⚠️ 必须走 save_now()（内部先 _save_layout() 再写盘）：
	# 以前直接 Write(run_data.to_dict())，run_data.layout 还是旧的（空），
	# 等于把拼好的船从存档里抹掉，重开游戏就只剩核心
	save_now()
	_refresh_interaction_active()


## 拼船输入是否可用：任一全屏面板（商店 / 喷口按键 / 选项 / 保存确认）打开时都要停，
## 否则在面板上点一下，后面的场景也会同时拿起模块
func _refresh_interaction_active() -> void:
	if interaction == null:
		return
	var blocked := shop_panel.visible or thruster_key_panel.visible \
		or (_options_panel != null and _options_panel.visible) \
		or (_save_prompt_overlay != null and _save_prompt_overlay.visible)
	interaction.set_active(not blocked)


## 打开游戏内选项（音量面板与主界面共用 OptionsPanel）
func _on_options_pressed() -> void:
	if shop_panel.visible or thruster_key_panel.visible:
		return
	_options_panel.open()
	_refresh_interaction_active()


func _on_options_closed() -> void:
	_refresh_interaction_active()


## 打开对局内图鉴：暂停拼船，关闭时恢复
func _on_codex_pressed() -> void:
	if _codex_panel == null:
		return
	if shop_panel.visible or thruster_key_panel.visible \
			or (_options_panel != null and _options_panel.visible) \
			or (_save_prompt_overlay != null and _save_prompt_overlay.visible):
		return
	_codex_paused_tree = not get_tree().paused
	if _codex_paused_tree:
		get_tree().paused = true
	_codex_panel.open()


func _on_codex_closed() -> void:
	if _codex_paused_tree:
		get_tree().paused = false
	_codex_paused_tree = false
	_refresh_interaction_active()


## 返回主界面：先弹「是否保存当前进度？」（保存走 build_scene.save_now：只写 layout 等，
## 不会覆盖 core_position / ship_rotation）。教程模式是独立流程，直接退出教程，不询问保存
func _on_return_title_pressed() -> void:
	# 持物中不能走：手里的模块已经从船上/背包取出，直接存会把这块吃掉
	# （与「返回航行」同一道保护）
	if interaction.is_holding:
		_flash_button(return_title_button, "先放下模块")
		return
	if SaveManager.is_tutorial_mode():
		_return_to_title(false)
		return
	if _save_prompt_overlay == null:
		_return_to_title(false)
		return
	_save_prompt_overlay.visible = true
	_refresh_interaction_active()


func _close_save_prompt() -> void:
	if _save_prompt_overlay == null:
		return
	_save_prompt_overlay.visible = false
	_refresh_interaction_active()


func _on_save_and_return_pressed() -> void:
	_return_to_title(true)


func _on_discard_and_return_pressed() -> void:
	_return_to_title(false)


## p_save=true：先落盘；p_save=false：直接丢下当前未保存改动返回。
## 教程模式无论哪种都只清教程存档，主存档从头到尾不碰
func _return_to_title(p_save: bool) -> void:
	if p_save:
		save_now()
	# 据点组装叠加层是在整棵树暂停时打开的；切回标题前必须解除暂停，
	# 否则标题界面会停在 paused 状态、按钮全部失效。
	if get_tree().paused:
		get_tree().paused = false
	if SaveManager.is_tutorial_mode():
		SaveManager.clear()
		SaveManager.set_tutorial_mode(false)
	AudioManager.set_bgm_override("")
	AudioManager.stop_bgm()
	var error := get_tree().change_scene_to_file(TITLE_SCENE)
	if error != OK:
		push_error("组装界面：返回开始界面失败（%s），错误码 %d" % [TITLE_SCENE, error])


## 搭「是否保存当前进度？」确认层。教程/普通共用的面板样式与标题询问层一致，但按钮多一个「取消」
func _build_save_prompt(p_parent_node: Node) -> void:
	var overlay := Control.new()
	overlay.name = "SavePromptOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	overlay.z_index = 210
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	if p_parent_node != null:
		p_parent_node.add_child(overlay)
	else:
		add_child(overlay)
	_save_prompt_overlay = overlay

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(660.0, 0.0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 32)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	margin.add_child(column)

	var heading := Label.new()
	heading.text = "是否保存当前进度？"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 30)
	column.add_child(heading)

	var desc := Label.new()
	desc.text = "返回主界面后，未保存的改动将丢失。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 17)
	desc.add_theme_color_override("font_color", Color(0.8, 0.82, 0.9, 1.0))
	column.add_child(desc)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	column.add_child(buttons)
	buttons.add_child(_make_save_prompt_button("保存并返回", _on_save_and_return_pressed))
	buttons.add_child(_make_save_prompt_button("不保存返回", _on_discard_and_return_pressed))
	buttons.add_child(_make_save_prompt_button("取消", _close_save_prompt))


func _make_save_prompt_button(p_text: String, p_callback: Callable) -> Button:
	var button := Button.new()
	button.text = p_text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(168.0, 44.0)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(p_callback)
	return button


## 按钮文字临时改一下再改回来。用 await 的计时器，不强依赖进程存活
func _flash_button(p_button: Button, p_text: String) -> void:
	if not is_instance_valid(p_button):
		return
	var original := p_button.get_meta(&"original_text", "") as String
	if original.is_empty():
		original = p_button.text
		p_button.set_meta(&"original_text", original)
	p_button.text = p_text
	await get_tree().create_timer(0.9).timeout
	if is_instance_valid(p_button):
		p_button.text = original
