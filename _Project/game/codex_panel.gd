class_name CodexPanel
extends Control
## 游戏图鉴：弹药功能、异常状态、敌人、所有模块、护盾与死亡原因。
## 入口在主界面，以及航行/组装场景的「图鉴」按钮；
## 数据来自关卡配置与子弹/敌人资源，避免和实际数值脱节。

signal closed

const FONT_NAMES: Array[String] = [
	"Microsoft YaHei UI",
	"Microsoft YaHei",
	"SimHei",
	"PingFang SC",
	"Noto Sans CJK SC",
	"WenQuanYi Micro Hei",
	"Arial Unicode MS",
]
const PANEL_SIZE := Vector2(1080.0, 600.0)
const CONTENT_WIDTH: float = 980.0

const COLOR_HEADING := Color(1.0, 0.86, 0.55, 1.0)
const COLOR_TITLE := Color(0.76, 0.86, 1.0, 1.0)
const COLOR_BODY := Color(0.84, 0.87, 0.94, 1.0)
const COLOR_MUTED := Color(0.62, 0.67, 0.76, 1.0)

const TABS: Array[Dictionary] = [
	{ "id": &"ammo", "text": "弹药功能" },
	{ "id": &"status", "text": "异常状态" },
	{ "id": &"enemy", "text": "敌人信息" },
	{ "id": &"module", "text": "所有模块" },
	{ "id": &"shield", "text": "护盾与死亡" },
]

const BULLET_ENTRIES: Array[Dictionary] = [
	{ "name": "普通弹", "desc": "玩家与敌人的基础直射弹。目标有护盾时造成「能量 + 破甲」伤害，没有护盾时只造成能量伤害。" },
	{ "name": "敌方普通弹", "desc": "敌方使用的直射弹，可被近防炮的拦截弹拦下。" },
	{ "name": "重炮弹", "desc": "低速重炮，命中后在 48 像素范围内造成溅射伤害。" },
	{ "name": "拦截弹", "desc": "近防炮专用：只撞毁敌方子弹，不伤害船体和敌人。" },
	{ "name": "无人机弹", "desc": "无人机发射的小型直射弹，能量与破甲较低。" },
	{ "name": "追踪弹", "desc": "导弹专用：会自动转向锁定敌人，速度较慢。" },
	{ "name": "灭星弹", "desc": "高伤害、高破甲的巨型穿甲弹，命中伤害极高。" },
	{ "name": "核弹", "desc": "弹速极慢，命中后产生 170 像素的大范围高伤害爆炸。" },
	{ "name": "速射炮弹", "desc": "单发伤害较低的速射弹，以高射速和随机散布压制敌人。" },
	{ "name": "霰弹", "desc": "多弹丸弹；发射时总能量按弹丸数量分摊，不会凭空增加总伤害。" },
	{ "name": "灼燃弹", "desc": "命中时按能量施加灼燃层数（每点能量 1.5 层）。灼燃每跳造成真实伤害，无视护盾。" },
	{ "name": "凋亡弹", "desc": "命中时按能量施加凋亡层数（每点能量 0.5 层）。每层提高目标受到的伤害，死亡时会范围爆炸。" },
	{ "name": "蔓生弹", "desc": "命中时按能量施加蔓生层数（每点能量 0.5 层）。附近已有蔓生会转移层数并造成伤害。" },
	{ "name": "电池弹", "desc": "被模块作为能量吸收时，吸收量 ×2；但命中造成的伤害仍按原始能量计算。" },
	{ "name": "暴击弹", "desc": "命中时能量伤害 ×2；破甲不翻倍。" },
]

const ENEMY_ORDER: Array[StringName] = [
	&"basic", &"rusher", &"dash", &"kiter", &"big", &"shield",
	&"healer", &"splitter", &"shard", &"small", &"tutorial", &"boss",
]
const NON_ATTACKING: Array[StringName] = [&"shield", &"healer", &"tutorial"]
const ENEMY_NAMES: Dictionary = {
	&"basic": "基础型",
	&"rusher": "突击型",
	&"dash": "横跳型",
	&"kiter": "风筝型",
	&"big": "重型",
	&"shield": "盾卫",
	&"healer": "治疗型",
	&"splitter": "分裂型",
	&"shard": "分裂碎片",
	&"small": "小型",
	&"tutorial": "教程靶",
	&"boss": "BOSS·奈亚拉托提普",
}
const ENEMY_DESCS: Dictionary = {
	&"basic": "逐渐减速靠近目标，停下后按间隔打出三发扇形瞄准弹。",
	&"rusher": "持续贴近玩家，接近后单发瞄准射击。",
	&"dash": "沿横向快速来回冲刺，定期打一发瞄准弹。",
	&"kiter": "保持距离：太近就退、太远就靠近，定期三连发。",
	&"big": "缓慢压进后停下，周期性发射整圈环形弹幕。",
	&"shield": "不主动攻击；移动缓慢，举着定向盾牌挡在队友最密集的位置，为队友挡子弹。",
	&"healer": "不主动攻击；停在远处为附近受伤敌人回血、回盾，自己较脆。",
	&"splitter": "慢速靠近后停下，定时二连发；死亡时分裂成 3 个分裂碎片。",
	&"shard": "分裂体：快速贴近并单发瞄准射击。",
	&"small": "从战斗区外沿按固定方向飞过，射击后离开屏幕。",
	&"tutorial": "教程演示靶：慢慢飘向玩家，但永远不开火。",
	&"boss": "缓慢逼近并周期性放射弹幕；会吞掉碰到的小怪，但不再摧毁玩家模块。",
}

const MODULE_CATEGORY_ORDER: Array[String] = [
	"核心", "武器", "超级武器", "功能", "护盾", "推进",
]
const RETIRED_MODULE_PARTS: Array[String] = [
	"/armor_pierce_raft/", "/ricochet_raft/", "/barrage_raft/", "/killshot_raft/",
]

var _font: SystemFont
var _content: VBoxContainer
var _scroll: ScrollContainer
var _tab_buttons: Dictionary = {}
var _active_tab: StringName = &"ammo"
var _modules: Array[RaftConfig] = []
var _enemies: Array[EnemyConfig] = []
var _data_loaded: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 200
	visible = false
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(FONT_NAMES)
	_build_ui()


func open() -> void:
	_ensure_data()
	visible = true
	_show_tab(_active_tab)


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


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = PANEL_SIZE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.065, 0.075, 0.105, 0.99)
	style.border_color = Color(0.32, 0.36, 0.44, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	root.add_child(header)

	var heading := _make_label("游戏图鉴", 30, COLOR_HEADING)
	header.add_child(heading)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var hint := _make_label("Esc 关闭", 14, COLOR_MUTED)
	header.add_child(hint)

	var back := Button.new()
	back.text = "返回"
	back.flat = true
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(100.0, 40.0)
	back.add_theme_font_override("font", _font)
	back.add_theme_font_size_override("font_size", 20)
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back.pressed.connect(close)
	header.add_child(back)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	root.add_child(tabs)
	for entry in TABS:
		var tab_button := Button.new()
		tab_button.text = String(entry["text"])
		tab_button.toggle_mode = true
		tab_button.focus_mode = Control.FOCUS_NONE
		tab_button.custom_minimum_size = Vector2(130.0, 36.0)
		tab_button.add_theme_font_override("font", _font)
		tab_button.add_theme_font_size_override("font_size", 16)
		tab_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tab_button.pressed.connect(_show_tab.bind(StringName(entry["id"])))
		_tab_buttons[entry["id"]] = tab_button
		tabs.add_child(tab_button)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_scroll)

	_content = VBoxContainer.new()
	_content.custom_minimum_size = Vector2(CONTENT_WIDTH, 0.0)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 7)
	_scroll.add_child(_content)


func _show_tab(p_id: StringName) -> void:
	_active_tab = p_id
	for id in _tab_buttons:
		var button := _tab_buttons[id] as Button
		if button != null:
			button.button_pressed = id == p_id
	_clear_content()
	match p_id:
		&"ammo":
			_build_ammo_page()
		&"status":
			_build_status_page()
		&"enemy":
			_build_enemy_page()
		&"module":
			_build_module_page()
		&"shield":
			_build_shield_page()
	_scroll.scroll_vertical = 0


func _clear_content() -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()


func _make_label(p_text: String, p_font_size: int, p_color: Color,
		p_wrap: bool = false) -> Label:
	var label := Label.new()
	label.text = p_text
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", p_font_size)
	label.add_theme_color_override("font_color", p_color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if p_wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _add_heading(p_text: String) -> void:
	_content.add_child(_make_label(p_text, 23, COLOR_HEADING, true))


func _add_paragraph(p_text: String, p_color: Color = COLOR_BODY) -> void:
	_content.add_child(_make_label(p_text, 15, p_color, true))


func _add_entry(p_title: String, p_body: String) -> void:
	_content.add_child(_make_label(p_title, 18, COLOR_TITLE, true))
	if not p_body.is_empty():
		_content.add_child(_make_label(p_body, 14, COLOR_BODY, true))
	var line := HSeparator.new()
	_content.add_child(line)


func _build_ammo_page() -> void:
	_add_heading("弹药是什么")
	_add_paragraph("每颗弹药包含能量、破甲、弹速、弹丸数、溅射和标签等字段。目标有护盾时，普通命中伤害等于「能量 + 破甲」；没有护盾时只按能量造成伤害，破甲不生效。护盾会先于生命被消耗；标签决定命中后追加什么效果。")
	_add_heading("弹药通用规则")
	_add_paragraph("• 弹药最多经过 5 个加工类模块；进入第 6 个加工类模块时会直接销毁。")
	_add_paragraph("• 加工类模块：会改变弹药数值、分裂、合并、复制或改变标签的模块。生产模块、终点模块（武器/吸收）、分流器、汇流器、传送带不计入加工次数。")
	_add_paragraph("• 每个模块都有弹药存放上限；传送带上限为 1。弹药刚开始移动时就会占用目标模块名额，目标满了就留在上游，不会悄悄消失。")
	_add_paragraph("• 五芒激光阵会把进入的弹药能量压缩为 20%；反转会让发射的子弹碰撞判定半径 ×3。")
	_add_heading("弹种功能")
	for entry in BULLET_ENTRIES:
		_add_entry(String(entry["name"]), String(entry["desc"]))


func _build_status_page() -> void:
	_add_heading("异常状态")
	_add_paragraph("异常状态层数总和 = 灼燃 + 凋亡 + 蔓生。反转与扎根领域会用到这个总和；脆弱不算层数，但同样属于异常状态。")
	_add_entry("灼燃", "每点弹药能量施加 1.5 层灼燃。每 0.5 秒造成 0.5 点真实伤害（无视护盾），每次跳伤消耗 0.5 层，也就是两跳消耗 1 层、每层总共造成 1 点伤害。附近 100 像素内其他敌人的灼燃会让伤害最多提高 25%；爆炎会立刻引爆并结算全部剩余灼燃伤害。额外奖励“灼燃翻倍”会让灼燃伤害翻倍。")
	_add_entry("凋亡", "每点弹药能量施加 0.5 层凋亡。每层使目标承受的所有伤害提高 5%；持有者死亡时，会对 90 像素内的其他敌人造成「层数 × 1」的伤害。额外奖励“凋亡增幅”可让爆炸伤害翻倍。")
	_add_entry("蔓生", "每点弹药能量施加 0.5 层蔓生。命中时如果 160 像素内已有带蔓生的其他敌人，会把对方全部蔓生转移过来，并造成「转移层数 × 本次弹药能量 × 0.3」伤害；没有可转移对象时改为叠层。持有者死亡时，蔓生会转给最近的敌人。额外奖励“蔓生增幅”会让伤害系数再 +0.2。")
	_add_entry("脆弱", "持续时间内目标受到的伤害 ×1.6。脆弱不计入异常状态层数，但属于异常状态判定。")


func _build_enemy_page() -> void:
	_add_heading("敌人信息")
	_add_paragraph("敌人也使用同一套护盾规则：有护盾时伤害 = 能量 + 破甲，护盾先消耗；没有护盾时只受能量伤害。基础生命前 10 波每波 +10%，第 11 波起每波 +25%；攻击伤害与破甲第 1 波 ×0.5，之后每波 +0.05。以下生命/护盾是配置里的基础值。")
	for config in _enemies:
		var name_text := str(ENEMY_NAMES.get(config.key, config.key))
		var desc_text := str(ENEMY_DESCS.get(config.key, ""))
		var parts: Array[String] = []
		parts.append("基础生命 %.0f" % config.max_hp)
		parts.append("基础护盾 %.0f" % config.max_shield)
		if NON_ATTACKING.has(config.key):
			parts.append("攻击：不主动攻击")
		else:
			parts.append("攻击间隔 %.2f 秒" % config.attackInterval)
		if config.max_shield > 0.0 and config.shield_regen_rate > 0.0:
			parts.append("护盾回复 %.0f%%/秒（停手 %.1f 秒后）" % [
				config.shield_regen_rate * 100.0, config.shield_regen_delay
			])
		if config.gold_chance > 0.0:
			parts.append("金币 %d%%（%d~%d）" % [
				roundi(config.gold_chance * 100.0), config.gold_min, config.gold_max
			])
		if config.split_count > 0:
			parts.append("死亡分裂 %d 只" % config.split_count)
		_add_entry(name_text, "｜".join(parts) + "\n" + desc_text)


func _build_module_page() -> void:
	_add_heading("所有模块（%d）" % _modules.size())
	_add_paragraph("商店最高等级为 Lv.%d。模块按类别、购买等级、名称排序；包含核心、可购买模块与传送带。" % RunData.SHOP_LEVEL_MAX)
	for config in _modules:
		var category := "核心" if config.is_core else config.category
		if category.is_empty():
			category = "功能"
		var title := "%s（%s）" % [config.display_name, category]
		var parts: Array[String] = []
		parts.append("尺寸 %d×%d" % [config.size.x, config.size.y])
		parts.append("重量 %.2f" % config.weight)
		if config.is_core:
			parts.append("初始核心")
		elif config.price > 0.0:
			parts.append("购买等级 Lv.%d" % config.level)
			parts.append("价格 ¥%d" % int(round(config.price)))
			parts.append("每次购买 ×%d" % maxi(config.shop_buy_count, 1))
		else:
			parts.append("不可购买")
		if config.is_processor_module:
			parts.append("加工类")
		if config.can_fire:
			parts.append("攻击冷却 %.2f 秒" % config.fire_interval)
		parts.append("弹药容量 %d" % maxi(config.ammo_capacity, 1))
		_add_entry(title, "｜".join(parts) + "\n" + config.description)


func _build_shield_page() -> void:
	_add_heading("护盾与生命怎么结算？")
	_add_paragraph("护盾是优先于生命消耗的第二层生命。目标当前有护盾时，普通命中伤害 = 能量 + 破甲；目标当前没有护盾时，普通命中伤害 = 能量，破甲不生效。", COLOR_HEADING)
	_add_paragraph("• 有护盾时，本次伤害先扣护盾；护盾不够的部分才会溢出扣本体生命。没有护盾时，伤害直接扣本体生命。", COLOR_BODY)
	_add_paragraph("• 例：护盾上限 20、当前 20，命中能量 10、破甲 5：本次伤害 15，全部由护盾承受，护盾剩 5，生命不变；再命中能量 10、破甲 5：护盾先承受 5，剩余 10 伤害扣生命。", COLOR_BODY)
	_add_paragraph("• 「真实伤害」（如灼燃、激光、扎根领域等效果）仍然无视护盾和破甲，直接扣本体生命；受到这类伤害时，护盾不会被消耗。", COLOR_BODY)
	_add_paragraph("• 凋亡、脆弱等增伤会提高受到的普通伤害，能量和破甲都会一起放大；真实伤害也会按同一增伤倍率结算。", COLOR_BODY)
	_add_paragraph("• 敌方攻击伤害和破甲随波次成长（第 1 波 ×0.5，每波 +0.05），生命前 10 波每波 +10%、第 11 波起每波 +25%；护盾作为优先消耗层，也需要在格挡与回盾延迟之间把握窗口。", COLOR_BODY)
	_add_paragraph("• 每清完一波，玩家护盾会自动回满。", COLOR_BODY)


func _ensure_data() -> void:
	if _data_loaded:
		return
	_data_loaded = true
	_modules.clear()
	_scan_raft_configs("res://_Project/raft/rafts")
	var active_modules: Array[RaftConfig] = []
	for config in _modules:
		if not _is_retired_module(config):
			active_modules.append(config)
	_modules = active_modules
	_modules.sort_custom(func(a: RaftConfig, b: RaftConfig) -> bool:
		return _module_sort_key(a) < _module_sort_key(b))
	_enemies.clear()
	_scan_enemy_configs("res://_Project/ship/enemy_ship")
	_enemies.sort_custom(func(a: EnemyConfig, b: EnemyConfig) -> bool:
		return _enemy_order(a.key) < _enemy_order(b.key))


func _scan_raft_configs(p_dir: String) -> void:
	for entry in ResourceLoader.list_directory(p_dir):
		if entry.ends_with("/"):
			_scan_raft_configs(p_dir.path_join(entry.trim_suffix("/")))
		elif entry.ends_with(".tres"):
			var config := load(p_dir.path_join(entry)) as RaftConfig
			if config != null:
				_modules.append(config)


func _scan_enemy_configs(p_dir: String) -> void:
	for entry in ResourceLoader.list_directory(p_dir):
		if entry.ends_with("/"):
			_scan_enemy_configs(p_dir.path_join(entry.trim_suffix("/")))
		elif entry.ends_with(".tres"):
			var config := load(p_dir.path_join(entry)) as EnemyConfig
			if config != null:
				_enemies.append(config)


func _module_sort_key(p_config: RaftConfig) -> String:
	var category := "核心" if p_config.is_core else p_config.category
	var rank := MODULE_CATEGORY_ORDER.find(category)
	if rank < 0:
		rank = 999
	return "%03d_%02d_%s" % [rank, p_config.level, p_config.display_name]


func _enemy_order(p_key: StringName) -> int:
	var index := ENEMY_ORDER.find(p_key)
	return index if index >= 0 else 999


func _is_retired_module(p_config: RaftConfig) -> bool:
	for part in RETIRED_MODULE_PARTS:
		if p_config.resource_path.contains(part):
			return true
	return false
