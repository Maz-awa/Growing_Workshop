extends StageScene
## 组装阶段：恢复布局、背包槽显示、相机、存档
## 不读任何输入——拿起 / 拖拽 / 旋转 / 拆除全部交给 Interaction 节点（build_interaction.gd）
## 这里对外只提供：候选数据、背包槽命中判定、预制体实例化、相机重算、连通判定要用的游玩区范围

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
## 侧栏按钮的高度
const BUTTON_HEIGHT: float = 40.0
## 旋转按钮矮一点，和两侧留白一起形成主次
const ROTATE_BUTTON_HEIGHT: float = 34.0
## 侧栏按钮之间的间距
const BUTTON_GAP: float = 8.0
## 相机至少显示这么多格（宽、高），船再小也不会放到贴脸
## 没有它的话，刚开局只有核心一格会算出 6 倍缩放，
## 视野里只剩两三格，玩家连第二个模块都没地方摆
const MIN_VIEW_CELLS: float = 9.0
## 相机在船包围盒四周额外留出的格数
## 不留的话，相机把船刚好塞满游玩区，船边缘就压在游玩区边界上，
## 那一圈恰好是唯一还能接新模块的位置——结果就是「看着在画面里，一格也放不下」
## 这块余量与放置范围无关，只是让边界以外仍有一格可操作空间
const VIEW_PADDING_CELLS: float = 2.0
## 缩放上限：整块放置区都能看见时最多放大到这个倍率
const BUILD_ZOOM_MAX: float = 6.0
## 缩放下限：船撑满放置区时最多拉远到这个倍率
const BUILD_ZOOM_MIN: float = 1.0

## 背包里所有模块的配置，顺序即显示顺序
var candidates: Array[RaftConfig] = []
## 与 candidates 等长的朝向表：每块模块在背包里各自记着自己的朝向
## 不能共用一份全局角度，否则转一次全都转，玩家无法只给某一块预定朝向
var bag_rots: Array[int] = []
## 当前选中的下标，-1 表示没有
var selected_index: int = -1
## 槽下标 → candidates 下标的映射，由 refresh_bag_display() 填
## 同配置的模块合并成一槽后，槽位序不再等于候选序：
## slot_first_index[0] 是第一个槽展示的那类模块在 candidates 里的第一块
## get_bag_slot_at() 返回槽下标，调用方要用它换成真实候选下标
var slot_first_index: Array[int] = []

var _started: bool = false

@onready var player_ship: PlayerShip = %PlayerShip
@onready var camera: Camera2D = %Camera2D
@onready var candidate_scroll: ScrollContainer = %CandidateScroll
@onready var candidate_bar: GridContainer = %CandidateBar
@onready var test_fire_button: Button = %TestFireButton
@onready var next_wave_button: Button = %NextWaveButton
@onready var rotate_left_button: Button = %RotateLeftButton
@onready var rotate_right_button: Button = %RotateRightButton
@onready var ui_sprite: Sprite2D = %UISprite
@onready var interaction: Node = %Interaction


func _ready() -> void:
	_layout_ui()
	next_wave_button.pressed.connect(go_battle)
	test_fire_button.pressed.connect(go_test_run)
	rotate_left_button.pressed.connect(_on_rotate_pressed.bind(-1))
	rotate_right_button.pressed.connect(_on_rotate_pressed.bind(1))
	
	
func get_camera() -> Camera2D:
	return camera if is_instance_valid(camera) else null
	
	
func _physics_process(_delta: float) -> void:
	if _started:
		return
	_started = true
	_start()
	
	
## 进场初始化放在第一帧：PlayerShip 要先把自己建好（含核心木筏）
## 顺序有讲究：先恢复布局，再清浮空（可能往背包追加模块），再算相机，最后才放开输入
func _start() -> void:
	player_ship.clear_all_bullets()
	player_ship.reset_to_origin()
	player_ship.is_movement_enabled = false
	
	_restore_layout()
	reload_bag()
	# 存档 / 旧布局里可能带进与核心断开的模块，进组装时顺手收拾干净
	interaction.cleanup_orphans()
	
	refit_camera()
	# 拼船阶段核心不发射，试发射已经在独立的试运行场景里
	set_all_cores_firing(false)
	
	interaction.on_start()
	print("[阶段] 进入拼船，背包 %d 块" % candidates.size())
	
	
## 「下一关」：玩家确认出战的唯一入口，也是拼船阶段的存档写入点
## 先把布局写回 RunData 再落盘——存档必须记下玩家此刻的最终阵容
## 顺序不能反：先 finish_phase 的话场景已在卸载，_save_layout 会读到空表
## bag 也要一起落盘：放下的模块已经从 bag 摘掉了，不写就是「重进又变回来」
func go_battle() -> void:
	_save_layout()
	SaveManager.write(run_data.to_dict())
	finish_phase(&"battle")
	
	
## 去试运行看发射表现，同样要带上当前布局
## 这里也要写盘：试运行可以直接退出游戏，不存的话玩家刚摆的模块会回到背包
func go_test_run() -> void:
	_save_layout()
	SaveManager.write(run_data.to_dict())
	finish_phase(&"test_run")
	
	
## 按 run_data.layout 把上一阶段留下的木筏重新摆回来
## 核心木筏由 PlayerShip 的 initial_layout 自己生成，这里只补玩家放的
func _restore_layout() -> void:
	if run_data == null:
		return
		
	var manager := player_ship.raft_manager
	for placement in run_data.layout:
		if placement == null or placement.config == null:
			continue
		manager.spawn_raft(placement)
		
		
## 把当前场上的玩家木筏写回 run_data，进入战斗前调
func _save_layout() -> void:
	if run_data == null:
		return
		
	run_data.layout.clear()
	for raft in player_ship.raft_manager.grid.values():
		if not is_instance_valid(raft) or raft.config == null:
			continue
		# 核心由 initial_layout 负责生成，不进存档
		if raft.config.auto_tick:
			continue
		var placement := RaftPlacement.new()
		placement.cell = raft.cell
		placement.raft_rot = raft.raft_rot
		placement.config = raft.config
		run_data.layout.append(placement)
		
		
## 统一开关所有核心的发射
func set_all_cores_firing(p_is_firing: bool) -> void:
	for core in player_ship.raft_manager.get_cores():
		core.is_firing = p_is_firing
		
		
# ---- 背包数据 ----

## 从 run_data.bag 重建候选列表，只在进场时调一次
## 之后增删都走 add_candidate / take_candidate，保持 bag_rots 与 candidates 等长
func reload_bag() -> void:
	candidates.clear()
	bag_rots.clear()
	
	if run_data != null:
		for config in run_data.bag:
			if config != null:
				candidates.append(config)
				bag_rots.append(Direction.UP)
				
	selected_index = 0 if not candidates.is_empty() else -1
	refresh_bag_display()
	
	
## 一块模块退回背包：候选表、朝向表、run_data.bag 三处必须一起动
## bag 是存档真相，另外两个只是它的显示副本，漏一处就会「退出重进又变回来」
func add_candidate(p_config: RaftConfig, p_rot: int) -> void:
	if p_config == null:
		return
	# 同类合并成一槽后只剩一份朝向可显示，新放回的这块定调，整类跟着对齐
	set_config_rot(p_config, p_rot)
	candidates.append(p_config)
	bag_rots.append(p_rot)
	selected_index = candidates.size() - 1
	if run_data != null:
		run_data.bag.append(p_config)
	refresh_bag_display()
	
	
## 把某一类的所有块朝向统一成 p_rot
## 合并显示后一个槽只画一份朝向，逐块记不同的朝向既看不出来也说不上意义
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
	refresh_bag_display()
	
	
func set_selected(p_index: int) -> void:
	if p_index < 0 or p_index >= candidates.size():
		return
	selected_index = p_index
	refresh_bag_display()
	
	
## 刷新背包槽：每类模块一个面板 + 一个真的模块实例 + 右上角数量角标
## 用 raft.tscn 而不是按钮图标，玩家才能看见端口三角和中心色，判断得出这块是干什么的
##
## 同类型合并的依据是「同一个 RaftConfig 资源实例」：
## run_data.grant_wave_reward 从池里抽的就是池里那份引用，抽中两次拿到的是同一个对象，
## 所以按对象当 key 分组就行，不必比较字段
func refresh_bag_display() -> void:
	for child in candidate_bar.get_children():
		candidate_bar.remove_child(child)
		child.queue_free()
		
	slot_first_index.clear()
	candidate_scroll.visible = not candidates.is_empty()
	if candidates.is_empty():
		return
		
	# 去掉滚动条宽度后按列数平分：每格 = (总宽 - 列间距总和) / 列数
	var bar_width := maxf(candidate_scroll.size.x - CANDIDATE_SCROLL_BAR_WIDTH, CANDIDATE_MIN_CELL)
	var cell := maxf(
		(bar_width - CANDIDATE_GAP * (CANDIDATE_COLUMNS - 1)) / CANDIDATE_COLUMNS,
		CANDIDATE_MIN_CELL
	)
	candidate_bar.columns = CANDIDATE_COLUMNS
	candidate_bar.add_theme_constant_override("h_separation", CANDIDATE_GAP)
	candidate_bar.add_theme_constant_override("v_separation", CANDIDATE_GAP)
	
	# 槽顺序 = 每类第一次出现的顺序，先拿到的那类排在前面，位置稳定不跳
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
		
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(cell, cell)
		# 用 modulate 而不是 self_modulate：后者只压面板本身，
		# 槽里的模块不受影响，选中态在满屏图标里根本看不出来
		# 选中是「按类」的：当前选中的那块属于哪类，哪类的槽就亮
		var is_selected := (
			selected_index >= 0
			and selected_index < candidates.size()
			and candidates[selected_index] == config
		)
		slot.modulate = Color.WHITE if is_selected else SLOT_DIM
		candidate_bar.add_child(slot)
		
		# 模块、名称、角标都要定位，用一个锚点撑满的 Control 当底板
		# 不能依赖它的 size：PanelContainer 的子节点布局是延迟的，
		# 建好这一帧 size 还是 0，拿它算缩放会全部缩成最小值
		var inner := Control.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.set_anchors_preset(Control.PRESET_FULL_RECT)
		slot.add_child(inner)
		
		var raft := instantiate_prefab(config)
		if raft != null:
			# 背包里的模块只显示，不跑行为、不参与任何碰撞查询
			raft.set_physics_process(false)
			raft.collision_layer = 0
			raft.collision_mask = 0
			raft.z_index = 0
			inner.add_child(raft)
			raft.remove_from_group(&"raft")
			raft.apply_config(config)
			# 一类只显示一份朝向，取该类第一块的朝向（同类朝向由 set_config_rot 保持同步）
			raft.raft_rot = bag_rots[first]
			
		# 名称压在最底部。模块中心要相应上移，否则两者会叠在一起
		var label := Label.new()
		label.text = config.display_name
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.clip_text = true
		inner.add_child(label)
		
		# 数量角标压右上角。只有一块时不显示，避免满屏「×1」噪声
		var badge := Label.new()
		badge.text = "×%d" % count
		badge.visible = count > 1
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 描边是必需的：槽底色有深有浅，纯浅色字在浅槽上会糊成一团
		badge.add_theme_color_override("font_color", SLOT_BADGE_COLOR)
		badge.add_theme_color_override("font_outline_color", SLOT_BADGE_OUTLINE)
		badge.add_theme_constant_override("outline_size", 4)
		inner.add_child(badge)
		
		_layout_slot(cell, raft, label, badge)
		inner.resized.connect(_relayout_slot.bind(inner, raft, label, badge))
	
	
## 摆一个槽里的内容：模块居中在上方，名称贴底，数量角标贴右上
## 边长由调用方直接给（建槽时就算好了），不读 inner.size——
## PanelContainer 的子节点布局是延迟的，建好那一帧 size 还是 0
func _layout_slot(p_side: float, p_raft: Raft, p_label: Label, p_badge: Label) -> void:
	if p_side <= 0.0:
		return
		
	var name_height := p_side * SLOT_NAME_HEIGHT_RATIO
	var art_height := p_side - name_height
	# 角标与边框之间的留白，跟着槽大小走
	var pad := p_side * 0.07
	
	if is_instance_valid(p_raft):
		# 按「模块区」而不是整个槽算缩放，名称条不能挤压缩放
		p_raft.scale = Vector2.ONE * (art_height / Raft.CELL_SIZE) * SLOT_RAFT_RATIO
		p_raft.position = Vector2(p_side * 0.5, art_height * 0.5)
		
	if is_instance_valid(p_label):
		p_label.size = Vector2(p_side, name_height)
		p_label.position = Vector2(0.0, art_height)
		p_label.add_theme_font_size_override("font_size", maxi(int(p_side * SLOT_NAME_FONT_RATIO), 8))
		
	if is_instance_valid(p_badge):
		# Label 撑满整行宽度靠右对齐，文字才会贴到右上角；
		# 高度只给一行，免得垂直居中把角标拉到中间去
		p_badge.size = Vector2(maxf(p_side - pad * 2.0, 1.0), p_side * SLOT_NAME_HEIGHT_RATIO)
		p_badge.position = Vector2(pad, pad * 0.5)
		p_badge.add_theme_font_size_override("font_size", maxi(int(p_side * SLOT_BADGE_FONT_RATIO), 8))
		
		
## 槽尺寸变化后重摆。inner 撑满槽，它的 size 此刻已经是真实值，可以直接用
func _relayout_slot(p_inner: Control, p_raft: Raft, p_label: Label, p_badge: Label) -> void:
	if not is_instance_valid(p_inner):
		return
	_layout_slot(minf(p_inner.size.x, p_inner.size.y), p_raft, p_label, p_badge)
	
	
## 鼠标是否落在右侧栏区域（含按钮、含滚动区）
## 判定不涉及放置：指针在侧栏上一律视为「要回背包」，不会被当成一次落位
func is_in_bag_area(p_screen: Vector2) -> bool:
	return p_screen.x >= get_ui_panel_left()
	
	
## 屏幕坐标落在哪个背包槽上，没有就返回 -1
## 返回值是**候选下标**，不是槽下标：同类型合并显示后两者不再相等，
## 这里统一换算回 candidates 里该类的第一块，调用方拿它当 held_index 直接可用
## 滚动容器会裁掉露出的部分，所以先看是否在可视区内，再看各槽矩形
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
	
	
# ---- 对外工具 ----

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
	
	
## 这一格是否在游玩区内——PlayArea 节点圈出的范围就是唯一的规则
## 玩家看到的那块区域（PlayArea）就是能放的那块区域，两者永远一致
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
	
	
## 相机跟随整条船的几何中心，缩放按船的包围盒自适应
## 关键点：
##   1. 中心取「所有木筏的包围盒中心」，不是核心格 (0,0)。
##      玩家往一侧拼命加模块时，视野要跟着重心走，船才不会跑出画面
##   2. 缩放按包围盒算，船越大拉得越远，永远装得下
##   3. 但至少要能看到 MIN_VIEW_CELLS 格——只按船算的话，
##      开局一格的船会顶到最大倍率，视野缩到两三格，连第二个模块都没处摆
##   4. 不设可放置范围限制——PlayArea 之内都能放，玩家爱往哪放往哪放
func refit_camera() -> void:
	var cam := get_camera()
	if cam == null:
		return
		
	var rect := _get_ship_bounds()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
		
	var view := get_play_view_size()
	
	# 船的包围盒和「最小视野」取大的那个，保证两者都装得下，四周再留一圈可摆放的余量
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
	
	
## 场上所有木筏的世界包围盒，核心永远在所以至少有一格
func _get_ship_bounds() -> Rect2:
	var cells: Array = player_ship.raft_manager.grid.keys()
	if cells.is_empty():
		return Rect2(Vector2.ZERO, Vector2.ZERO)
		
	var min_cell: Vector2i = cells[0]
	var max_cell: Vector2i = cells[0]
	for cell in cells:
		# grid 的 key 从 Dictionary 取出，类型推不出来，必须写显式类型
		var c: Vector2i = cell
		min_cell = Vector2i(mini(min_cell.x, c.x), mini(min_cell.y, c.y))
		max_cell = Vector2i(maxi(max_cell.x, c.x), maxi(max_cell.y, c.y))
		
	var half := Raft.CELL_SIZE * 0.5
	var top_left := Vector2(min_cell) * Raft.CELL_SIZE - Vector2(half, half)
	var bottom_right := Vector2(max_cell) * Raft.CELL_SIZE + Vector2(half, half)
	return Rect2(top_left, bottom_right - top_left)
	
	
func _on_rotate_pressed(p_step: int) -> void:
	interaction.rotate_all(p_step)
	
	
## 按右侧区域的尺寸摆好 UI 背景、按钮行、背包区
## 侧栏左边界来自 PlayArea 节点的右边界，游玩区拖到哪侧栏就跟到哪
func _layout_ui() -> void:
	var viewport_height := get_viewport_size_for(1.0).y
	var ui_left := get_ui_panel_left()
	var ui_width := get_ui_panel_width()
	
	ui_sprite.visible = false
	if ui_sprite.texture != null:
		# UI 背景要铺满整个侧栏，允许拉伸，所以关掉等比
		ui_sprite.position = Vector2(ui_left + ui_width * 0.5, viewport_height * 0.5)
		ui_sprite.scale = TextureFit.calc_scale(
			ui_sprite.texture.get_size(),
			Vector2(ui_width, viewport_height),
			false
		)
		ui_sprite.visible = true
		
	var button_width := maxf(ui_width - 24.0, 0.0)
	var left := ui_left + 12.0
	
	# 侧栏顶部两个按钮上下排：「下一关」在上（主操作），「试运行」在下
	next_wave_button.position = Vector2(left, 12.0)
	next_wave_button.size = Vector2(button_width, BUTTON_HEIGHT)
	
	var test_top := 12.0 + BUTTON_HEIGHT + BUTTON_GAP
	test_fire_button.position = Vector2(left, test_top)
	test_fire_button.size = Vector2(button_width, BUTTON_HEIGHT)
	
	# 旋转按钮左右并排，一次转背包里所有模块的朝向
	var rotate_top := test_top + BUTTON_HEIGHT + BUTTON_GAP
	var rotate_width := maxf((button_width - BUTTON_GAP) * 0.5, 0.0)
	rotate_left_button.position = Vector2(left, rotate_top)
	rotate_left_button.size = Vector2(rotate_width, ROTATE_BUTTON_HEIGHT)
	rotate_right_button.position = Vector2(left + rotate_width + BUTTON_GAP, rotate_top)
	rotate_right_button.size = Vector2(rotate_width, ROTATE_BUTTON_HEIGHT)
	
	# 背包区吃掉旋转按钮以下的全部高度，模块多了就在里面纵向滚动
	var scroll_top := rotate_top + ROTATE_BUTTON_HEIGHT + BUTTON_GAP
	var scroll_height := maxf(viewport_height - scroll_top - 12.0, CANDIDATE_MIN_CELL)
	candidate_scroll.position = Vector2(left, scroll_top)
	candidate_scroll.size = Vector2(button_width, scroll_height)
	
	refresh_bag_display()