class_name PlayerShip
extends Ship
## 玩家船根节点

## 本体血量上限（基础值，实际值会按关卡倍率放大）
## 10 点时敌人一发 1 点伤害，10 发就死，容错太窄；30 点让玩家能吃几次失误
@export var max_hp: float = 30.0
## 护盾上限，开局满盾
## 护盾现在优先于生命消耗；调整上限会直接改变玩家的承伤容错
@export var max_shield: float = 20.0
## 移动范围，由 Sandbox 在初始化时按游玩区比例注入
var move_bounds: Rect2 = Rect2(-151.0, -476.0, 643.0, 552.0)
## 额外奖励“缓慢再生”的计时器
var _periodic_heal_timer: float = 0.0

## 是否允许移动，拼船阶段由阶段状态机关闭
var is_movement_enabled: bool = true

## ---- 死亡画面 ----
## 死亡横幅上的大字。**文案只写在这里**：换文案不用重做图片或改布局
const DEATH_MESSAGE := "从这一刻起，历史发生了剧变"
## 死亡后返回的开始界面。与 Sandbox.TITLE_SCENE 相同，但这里不反向依赖上层协调器
const TITLE_SCENE := "res://_Project/Scenes/main.tscn"
## 死亡时播放的曲目（去扩展名的文件名，实际文件在 AudioManager.BGM_DIR 下）
const DEATH_MUSIC := "关羽之歌"
## 死亡遮罩的 CanvasLayer 层级：要压过 UILayer(10)，也要压过商店/按键面板的 z_index 100
const DEATH_LAYER: int = 128
## 横幅尺寸：占视口宽度的比例与固定高度。
## 原 YOU DIED.png 只有 161×39，中文句子比它长得多；改成代码 Label 后单独给横幅宽高，
## 不再用固定宽高比，改文案也不用担心图片被拉糊
const DEATH_BANNER_WIDTH_RATIO: float = 0.78
const DEATH_BANNER_HEIGHT: float = 140.0
## 横幅上下两道红边的厚度（沿用原 YOU DIED 图的版式）
const DEATH_BAR_HEIGHT: float = 8.0
## 横幅底色与文字颜色：灰底红字，与原图观感一致
const DEATH_BANNER_COLOR := Color(0.32, 0.32, 0.32, 0.92)
const DEATH_MESSAGE_COLOR := Color(0.86, 0.08, 0.08, 1.0)
## 横幅文字字号。全角字符 13 个，字号 60 在 0.78×1152≈898px 内仍有余量
const DEATH_MESSAGE_FONT_SIZE: int = 60
## 中文字体候选：默认主题字体不含中文字形，不指定会显示成方块
const DEATH_FONT_NAMES: Array[String] = [
	"Microsoft YaHei UI",
	"Microsoft YaHei",
	"SimHei",
	"PingFang SC",
	"Noto Sans CJK SC",
	"WenQuanYi Micro Hei",
	"Arial Unicode MS",
]
## 死亡画面下方那行提示。**写死在常量里**：它是操作说明，不是可配置内容
const DEATH_HINT_TEXT := "按任意键返回主界面"

## 提示的字号，以及它与横幅底边的间距
const DEATH_HINT_FONT_SIZE: int = 24
const DEATH_HINT_GAP: float = 24.0

## 是否正处于「死亡画面等待任意键」的状态
## **不要再加别的判据**（比如 hp <= 0）：这个标志就是那句「现在等按键」
var _is_death_waiting: bool = false

## 线速度，像素/秒。新移动系统直接按 W/S 输入、船重和推进器总推力计算
var velocity: Vector2 = Vector2.ZERO

## ---- 新移动系统：W/S 前进后退，A/D 转向 ----
## 基础速度/转向随全船重量衰减，推进器额外提供速度加成
const BASE_MOVE_SPEED: float = 480.0
const MOVE_SPEED_PER_THRUST: float = 0.8
const BASE_TURN_SPEED: float = 2.2
const TURN_SPEED_PER_THRUST: float = 0.004

## 角速度，弧度/秒。由 A/D 转向输入直接设置
var angular_velocity: float = 0.0

@onready var raft_manager: RaftManager = %RaftManager
@onready var bullet_manager: BulletManager = %BulletManager
## 船体几何中心（包围盒中点），相机跟随与存档锚点都读它
## **是 PlayerShip 的子节点**，所以它自动跟着船的位移与旋转走，
## global_position 永远有效。做成 World 下的兄弟节点就要每帧手动同步，
## 一旦漏掉，船转了它不转，相机会跟着一个静止点跑
@onready var geometry_center: Marker2D = %GeometryCenter
## 低速时显示的判定点，仿东方
@onready var _hit_point: Sprite2D = $HitPoint


## 船创建完成后建立木筏管理器与子弹管理器的引用关系
func _on_ready() -> void:
	# 供需要找玩家船的东西（比如能量盾木筏）使用
	add_to_group(&"entity_player")

	# 血量分档换曲：把 stats 交给 AudioManager 盯住。
	# **只读不改**：它只听 hp_changed 决定放哪首，不碰任何数值
	AudioManager.watch_health(stats)
	
	if raft_manager == null or bullet_manager == null:
		push_error("PlayerShip 缺少 RaftManager 或 BulletManager")
		return
		
	raft_manager.build_initial_layout()
	# 这里不建连接图：船还要反复摆放拆除，建了也是白建。
	# 由场景进场的 _start() 调 build_links()
	bullet_manager.raft_manager = raft_manager
	
	
## 把关节点同步到几何中心
##
## **每帧一次比较，而不是「在所有布局变更点分别调一次」**：
## 布局会在组装期随时变（放、拆、旋转、清理悬空），
## 逐个补调用迟早漏一处，而漏了的表现只是「相机永远偏」——不报错。
## 一次 Vector2 比较的代价可以忽略
func _sync_geometry_center() -> void:
	if not is_instance_valid(geometry_center) or raft_manager == null:
		return
	var target := raft_manager.ship_bounds_center
	if geometry_center.position != target:
		geometry_center.position = target


## 开发者菜单的「无敌模式」开启时吸收全部普通伤害。
## 木筏受击最终也转投到这里（Raft.take_damage → ship.take_damage），所以一并覆盖
func take_damage(damage: Damage) -> float:
	if DevMenu.god_mode:
		return 0.0
	if damage == null:
		return 0.0
	var pressure := _enemy_pressure_multiplier()
	if not is_equal_approx(pressure, 1.0):
		var reduced := Damage.new()
		reduced.energy = damage.energy * pressure
		reduced.armor_break = damage.armor_break * pressure
		return super.take_damage(reduced)
	return super.take_damage(damage)


## 真实伤害（光束等无视护盾的伤害）同样在无敌模式下吸收
func take_true_damage(p_energy: float) -> float:
	if DevMenu.god_mode:
		return 0.0
	p_energy *= _enemy_pressure_multiplier()
	return super.take_true_damage(p_energy)


## 额外奖励“重围”：场上每个敌人使玩家受到的伤害 -7%，最多 -90%
func _enemy_pressure_multiplier() -> float:
	var tree := get_tree()
	if tree == null:
		return 1.0
	return RunBuffs.player_damage_taken_multiplier(
		tree.get_nodes_in_group(&"entity_enemy").size()
	)


## 数值从 @export 灌进 stats，Ship._ready 在创建时就调用
## **关卡制已删除，血量不再乘 level_scale**：没有难度成长也就没有成长的理由，
## 血量固定为基础值
func _create_stats() -> ShipStats:
	var ship_stats := ShipStats.new()
	# 增益（RunBuffs）在进场景时叠加：选过的「船体加固 / 护盾扩容」重进也要生效
	ship_stats.max_hp = max_hp + RunBuffs.hull_bonus()
	ship_stats.hp = ship_stats.max_hp
	ship_stats.max_shield = max_shield + RunBuffs.shield_bonus() + RunModifiers.shield_max_bonus()
	ship_stats.shield = ship_stats.max_shield
	return ship_stats


## 战斗中途选到「船体加固 / 护盾扩容」时立刻生效：
## 把上限加到当前增益对应的数值，并把增加出来的那部分直接加进当前值（相当于回满新增部分）
func apply_buff_stats() -> void:
	if stats == null:
		return
	var target_hp := max_hp + RunBuffs.hull_bonus()
	if target_hp > stats.max_hp:
		var gained_hp := target_hp - stats.max_hp
		stats.max_hp = target_hp
		stats.hp = minf(stats.hp + gained_hp, stats.max_hp)
	var target_shield := max_shield + RunBuffs.shield_bonus() + RunModifiers.shield_max_bonus()
	if target_shield > stats.max_shield:
		var gained_shield := target_shield - stats.max_shield
		stats.max_shield = target_shield
		stats.shield = minf(stats.shield + gained_shield, stats.max_shield)
	
	
func _physics_process(delta: float) -> void:
	_sync_geometry_center()
	_tick_extra_periodic_heal(delta)
	
	if not is_movement_enabled:
		# 关掉移动时同时停止推进器燃料消耗，并清除喷焰出力比例
		if raft_manager != null:
			raft_manager.consume_movement_fuel(delta, 0.0)
		velocity = Vector2.ZERO
		angular_velocity = 0.0
		_hit_point.visible = false
		return

	# W/S 前后、A/D 左右转向：不再依赖推进器各自绑定的按键
	var forward_input := Input.get_axis(&"move_down", &"move_up")
	var turn_input := Input.get_axis(&"move_left", &"move_right")
	var is_moving := absf(forward_input) > 0.01 or absf(turn_input) > 0.01

	var total_thrust := 0.0
	if raft_manager != null:
		total_thrust = raft_manager.consume_movement_fuel(delta, 1.0 if is_moving else 0.0)

	var weight := 1.0
	if raft_manager != null:
		weight = maxf(raft_manager.ship_mass, 0.0001)
	var move_speed := BASE_MOVE_SPEED / weight + total_thrust * MOVE_SPEED_PER_THRUST
	var turn_speed := BASE_TURN_SPEED / weight + total_thrust * TURN_SPEED_PER_THRUST

	var forward_dir := Vector2.UP.rotated(rotation)
	velocity = forward_dir * forward_input * move_speed
	angular_velocity = turn_input * turn_speed
	global_position += velocity * delta
	rotation += angular_velocity * delta

	_hit_point.visible = Input.is_action_pressed(&"focus_mode")


## 额外奖励“缓慢再生”：每 3 秒回复 1 点生命
func _tick_extra_periodic_heal(delta: float) -> void:
	var amount := RunBuffs.periodic_heal_amount()
	if amount <= 0.0 or stats == null or not stats.is_alive():
		_periodic_heal_timer = 0.0
		return
	_periodic_heal_timer += delta
	while _periodic_heal_timer >= RunBuffs.PERIODIC_HEAL_INTERVAL:
		_periodic_heal_timer -= RunBuffs.PERIODIC_HEAL_INTERVAL
		stats.hp = minf(stats.max_hp, stats.hp + amount)


# ---- 碰撞接口（PhysicsWorld 调用）----
#
# 只回答四个几何/质量问题，并提供三个可写字段
# （velocity / angular_velocity / global_position，其中后两个本来就是节点属性）。
# **解算与位置修正在 PhysicsWorld 里做**，这里一行碰撞数学都没有


## 世界空间的碰撞多边形列表：每个合并矩形一个
##
## ⚠️ **绝不能把全部顶点拼成一个多边形**：船是若干合并矩形的并集，可能是 L 形（凹）。
## 凹多边形做 SAT 会给出错误结果，表现为「L 形船的凹口撞不到东西」，且不报错
func get_collision_polys_world() -> Array:
	var polys: Array = []
	if raft_manager == null:
		return polys
	for rect in raft_manager.ship_hull_rects:
		polys.append(PackedVector2Array([
			global_transform * rect.position,
			global_transform * Vector2(rect.end.x, rect.position.y),
			global_transform * rect.end,
			global_transform * Vector2(rect.position.x, rect.end.y),
		]))
	return polys


## 世界质心
##
## ⚠️ **ship_centroid 是局部量，必须先变换**。拿局部质心配世界接触点，
## 力臂会整体偏一个位移量，症状是「力矩方向随船位置随机偏向」
func get_collision_centroid_world() -> Vector2:
	if raft_manager == null:
		return global_position
	return global_transform * raft_manager.ship_centroid


## 按模块重量汇总。返回 0 时 PhysicsWorld 视作静态体，不会被碰撞推动
func get_inv_mass() -> float:
	if raft_manager == null or raft_manager.ship_mass <= 0.0:
		return 0.0
	return 1.0 / raft_manager.ship_mass


## ⚠️⚠️ **必须用 `ship_inertia` 裸值，不乘 `inertia_scale`**
##
## `inertia_scale`（0.01）是放大推进器角加速度的系数。用在碰撞上会让 denom 暴涨，
## 分流给线速度的冲量几乎归零，表现是「撞墙后没减速却疯狂自转」，**且不报错**
func get_inv_inertia() -> float:
	if raft_manager == null or raft_manager.ship_inertia <= 0.0:
		return 0.0
	return 1.0 / raft_manager.ship_inertia


## 出生位置纠正：把整船推回游玩区内部
##
## 存档里的位置可能是非法的。边界碰撞接管后没有 clamp 兜底，
## 船出生在墙外就永远出不来 —— 它只检测「移动中撞墙」
##
## **按包围盒算，不按逐矩形精确算**：出生时 rotation 通常是 0，
## 一次性纠正不值得为旋转迭代。包围盒偏大几像素，只会让船多退一点
func correct_spawn_inside_bounds() -> void:
	if raft_manager == null or raft_manager.ship_hull_rects.is_empty():
		return

	# 整船世界包围盒：逐矩形取并集
	var box := Rect2(global_transform * raft_manager.ship_hull_rects[0].position,
		Vector2.ZERO)
	for rect in raft_manager.ship_hull_rects:
		# 显式标 Vector2：数组字面量没有元素类型，
		# 不标的话 corner 是 Variant，`global_transform * corner` 推不出类型
		var corners: Array[Vector2] = [
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y),
		]
		for corner in corners:
			box = box.expand(global_transform * corner)

	# 逐轴算**单侧**的推回量。用一个变量同时装左右两侧会互相抵消
	var push := Vector2.ZERO
	if box.position.x < move_bounds.position.x:
		push.x = move_bounds.position.x - box.position.x
	elif box.end.x > move_bounds.end.x:
		push.x = move_bounds.end.x - box.end.x
	if box.position.y < move_bounds.position.y:
		push.y = move_bounds.position.y - box.position.y
	elif box.end.y > move_bounds.end.y:
		push.y = move_bounds.end.y - box.end.y

	if push == Vector2.ZERO:
		return

	global_position += push
	velocity = Vector2.ZERO
	angular_velocity = 0.0


## 死亡：本局结束。**不再直接退出**，先出 YOU DIED 画面，等玩家按任意键返回主界面
##
## **整棵场景树暂停**：死后不该出现「船还在漂、敌人还在开炮、按 Esc 还能进组装」。
## 暂停用 `SceneTree.paused`，本节点设成 `PROCESS_MODE_ALWAYS` 才收得到按键
## （暂停只停 process 回调，不停渲染，所以画面照常显示）
func _on_death(_death_cause) -> void:
	print("哎你怎么似了")
	AudioManager.play_sfx(&"lives", -20.0)
	# 死亡时改放关羽之歌：走 BGM override 锁住曲目，
	# 血量分档不会再把歌切回战斗曲（死后虽然不会再掉血，但 override 仍是唯一保险）。
	# 回到标题时 title.gd 的 _ready 会清掉 override 并 stop_bgm，歌不会带进主界面。
	# 注意：曲目走的是音乐总线，所以主界面「选项」里的音乐音量滑块对它有效。
	AudioManager.set_bgm_override(DEATH_MUSIC)

	# 本局结束：清档放在这里。等玩家按键期间被强杀进程，也不会留下
	# 「已经死了但存档还在」的局面
	SaveManager.clear()

	# 死后模块还在开炮、推进器还在烧燃料，既怪又费性能：总闸一次关掉
	for raft in raft_manager.get_rafts():
		raft.logic_enabled = false

	is_movement_enabled = false
	velocity = Vector2.ZERO
	angular_velocity = 0.0

	_show_death_screen()

	# **先置标志再暂停**：顺序反了的话，pause 到本节点这一个 tick 之间
	# 可能漏掉一次按键（虽然概率极低，但没必要留这种缝隙）
	_is_death_waiting = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true


## 搭死亡画面：灰底红字横幅直接盖在战场上，横幅下面一行返回提示
##
## **不铺黑底**（用户裁定）：死亡瞬间要看得见自己的船停在那儿，
## 只把横幅与提示叠上去，不遮世界、不切场景
## **用代码搭而不是新建 .tscn**：横幅是几块 ColorRect 加一个 Label，
## 为它单开一个场景文件不值得（商店与按键面板也是代码搭的）
## **大字用 Label 而不是重画 YOU DIED.png**：文案改得勤，写成常量改一行就行，
## 也不用担心图片缩放后中文糊掉
func _show_death_screen() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return

	var layer := CanvasLayer.new()
	layer.layer = DEATH_LAYER
	scene.add_child(layer)

	var view := get_viewport().get_visible_rect().size
	var banner_size := Vector2(view.x * DEATH_BANNER_WIDTH_RATIO, DEATH_BANNER_HEIGHT)
	var banner_position := (view - banner_size) * 0.5

	var banner := ColorRect.new()
	banner.color = DEATH_BANNER_COLOR
	banner.position = banner_position
	banner.size = banner_size
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(banner)

	# 上下两道红边：沿用原 YOU DIED 图的版式；
	# 两条线吃不吃鼠标无所谓（death 画面只认键盘），但仍统一设 IGNORE
	for is_bottom in [false, true]:
		var bar := ColorRect.new()
		bar.color = DEATH_MESSAGE_COLOR
		bar.position = Vector2(0.0, banner_size.y - DEATH_BAR_HEIGHT if is_bottom else 0.0)
		bar.size = Vector2(banner_size.x, DEATH_BAR_HEIGHT)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.add_child(bar)

	# 中文大字必须显式给 SystemFont：默认主题字体不含中文字形
	var message_font := SystemFont.new()
	message_font.font_names = PackedStringArray(DEATH_FONT_NAMES)
	message_font.font_weight = 700

	var message := Label.new()
	message.text = DEATH_MESSAGE
	message.position = Vector2.ZERO
	message.size = banner_size
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.add_theme_font_override("font", message_font)
	message.add_theme_font_size_override("font_size", DEATH_MESSAGE_FONT_SIZE)
	message.add_theme_color_override("font_color", DEATH_MESSAGE_COLOR)
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(message)

	var hint := Label.new()
	hint.text = DEATH_HINT_TEXT
	hint.position = Vector2(0.0, banner_position.y + banner_size.y + DEATH_HINT_GAP)
	hint.size = Vector2(view.x, DEATH_HINT_FONT_SIZE * 1.6)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	hint.add_theme_font_size_override("font_size", DEATH_HINT_FONT_SIZE)
	hint.add_theme_color_override("font_color", Color.WHITE)
	# **必须有描边**：不铺黑底了，字是直接压在战场上的，
	# 亮背景（海面、参照物贴图）上纯白字会糊得看不清
	hint.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	hint.add_theme_constant_override("outline_size", 6)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hint)


## 死亡后按任意键返回主界面
##
## **在 `_input` 里处理，不轮询 `is_anything_pressed()`**：轮询会把
## 「死亡那一刻正按着的推进器键」也算成新按键，画面还没看清就退了。
## 这里只认「新按下」且过滤长按重复（echo）
func _input(p_event: InputEvent) -> void:
	if not _is_death_waiting:
		return

	var key := p_event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	_return_to_title_after_death()


## 玩家确认后返回开始界面。**先解除暂停**：不解除的话标题界面会停在暂停状态，
## 切过去的按钮和输入都不工作
func _return_to_title_after_death() -> void:
	if not _is_death_waiting:
		return

	_is_death_waiting = false
	get_tree().paused = false
	print("[失败] 玩家确认，返回主界面")
	# 当前场景是 Sandbox；这里整棵换回标题，Sandbox 及其子场景随场景切换释放。
	# 死亡时已经 clear 过存档，voyage_scene.save_now() 的「已死不写回」守卫
	# 保证这次切换不会把作废的局又写回 save.json
	var error := get_tree().change_scene_to_file(TITLE_SCENE)
	if error != OK:
		push_error("死亡后返回开始界面失败（%s），错误码 %d" % [TITLE_SCENE, error])
	
	
## 清掉场上所有活跃子弹，阶段切换时用
func clear_all_bullets() -> void:
	if bullet_manager == null:
		return
		
	bullet_manager.clear_transits()
	bullet_manager.clear_all_world_bullets()
	
	
## 把船摆回原点，拼船阶段用
func reset_to_origin() -> void:
	global_position = Vector2.ZERO
