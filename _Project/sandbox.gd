class_name Sandbox
extends Node2D
## 协调器：扫描配置、持有 RunData、加载/卸载阶段场景、黑屏过场、驱动阶段机
## 具体阶段逻辑全在各阶段场景里，这里不碰任何 UI 与玩法

## 黑屏过场的单程时长，秒
const TRANSITION_TIME: float = 1.2
## 随机池扫描目录，只放非核心的木筏配置
const RAFT_CONFIG_DIR := "res://_Project/raft/rafts"
## 波次配置扫描目录，只认 wave_数字 这种命名的文件
const WAVE_CONFIG_DIR := "res://_Project/game/waves"
## 开新档时发的起始木筏数量
const STARTER_RAFT_COUNT: int = 3

## 三个阶段场景，阶段状态按 key 加载对应那个
const STAGE_SCENES: Dictionary = {
	&"battle": preload("res://_Project/game/stages/battle.tscn"),
	&"build": preload("res://_Project/game/stages/build.tscn"),
	&"test_run": preload("res://_Project/game/stages/test_run.tscn"),
}

## 跨阶段数据，启动时从存档还原，进组装界面时写回
var run_data: RunData
## 当前挂在 SceneHost 下的阶段场景，同一时刻只有一个
var active_scene: StageScene
var phase_machine: GameStateMachine
## 从 RAFT_CONFIG_DIR 扫出来的全部木筏配置，拼船随机池从这里抽
var raft_configs: Array[RaftConfig] = []
## 从 WAVE_CONFIG_DIR 扫出来的波次配置，按文件名末尾数字升序
var wave_configs: Array[EnemyWaveConfig] = []

var _is_transitioning := false

@onready var scene_host: Node2D = %SceneHost
@onready var fade_rect: ColorRect = $FadeLayer/FadeRect


func _ready() -> void:
	_load_raft_configs()
	_load_wave_configs()
	run_data = _load_run_data()
	
	phase_machine = _create_phase_machine()
	
	
func _physics_process(delta: float) -> void:
	if phase_machine != null:
		phase_machine.physics_update(delta)
		
		
## 加载一个阶段场景并挂到 SceneHost 下，返回场景实例
## 同一时刻只允许一个：先卸掉旧的再挂新的
func load_scene(p_scene: PackedScene) -> StageScene:
	unload_scene()
	
	if p_scene == null:
		push_error("Sandbox：阶段场景为空")
		return null
		
	active_scene = p_scene.instantiate() as StageScene
	if active_scene == null:
		push_error("Sandbox：阶段场景的根节点不是 StageScene")
		return null
		
	active_scene.setup(run_data, raft_configs, wave_configs)
	active_scene.phase_finished.connect(_on_phase_finished)
	scene_host.add_child(active_scene)
	
	return active_scene
	
	
## 卸载当前阶段场景
func unload_scene() -> void:
	if active_scene == null or not is_instance_valid(active_scene):
		active_scene = null
		return
		
	if active_scene.phase_finished.is_connected(_on_phase_finished):
		active_scene.phase_finished.disconnect(_on_phase_finished)
		
	scene_host.remove_child(active_scene)
	active_scene.queue_free()
	active_scene = null
	
	
## 按阶段 key 切场景，找不到对应场景时报错并保持原状
func load_stage(p_key: StringName) -> StageScene:
	var scene: PackedScene = STAGE_SCENES.get(p_key)
	if scene == null:
		push_error("Sandbox：没有 key 为 %s 的阶段场景" % p_key)
		return null
	return load_scene(scene)
	
	
## 场景请求切阶段：带黑屏过场走到 p_key
func _on_phase_finished(p_key: StringName) -> void:
	change_phase_with_transition(p_key)
	
	
## 带黑屏过场的阶段切换
## 淡入 → 切阶段（场景在这期间整体换掉）→ 淡出
func change_phase_with_transition(p_key: StringName) -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	
	var tween_in := create_tween()
	tween_in.tween_property(fade_rect, "color:a", 1.0, TRANSITION_TIME)
	await tween_in.finished
	
	if phase_machine != null:
		phase_machine.change_state_by_key(p_key)
		
	var tween_out := create_tween()
	tween_out.tween_property(fade_rect, "color:a", 0.0, TRANSITION_TIME)
	await tween_out.finished
	
	_is_transitioning = false
	
	
## 读档，没有存档或损坏时给一份空档（初始布局由 PlayerShip 自己生成）
## 起始背包就在这里发：判定依据是「读不到存档」这个客观事实本身，
## 不需要额外的「是否已发过」标记——没档 = 第一次玩，有档 = 玩过
func _load_run_data() -> RunData:
	var data := SaveManager.read()
	if data.is_empty():
		var fresh := RunData.new()
		fresh.grant_wave_reward(raft_configs, STARTER_RAFT_COUNT)
		fresh.refresh_level_scale()
		SaveManager.write(fresh.to_dict())
		return fresh
		
	var loaded := RunData.from_dict(data)
	# 倍率必须在任何场景创建之前算好：PlayerShip 在 _ready 里建 stats，
	# 晚一步写进去，玩家血量就会停在未成长的基础值
	loaded.refresh_level_scale()
	return loaded
	
	
## 递归扫描 RAFT_CONFIG_DIR，收集所有非核心的木筏配置进随机池
func _load_raft_configs() -> void:
	raft_configs.clear()
	_scan_raft_configs(RAFT_CONFIG_DIR)
	
	
## 递归扫目录，加载 RaftConfig，排除自动产出的核心木筏
func _scan_raft_configs(p_dir_path: String) -> void:
	var dir := DirAccess.open(p_dir_path)
	if dir == null:
		push_warning("打不开木筏配置目录: %s" % p_dir_path)
		return
		
	dir.list_dir_begin()
	var file_name := dir.get_next()
	
	while file_name != "":
		if dir.current_is_dir():
			if not file_name.begins_with("."):
				_scan_raft_configs(p_dir_path.path_join(file_name))
		elif file_name.ends_with(".tres"):
			var config := load(p_dir_path.path_join(file_name)) as RaftConfig
			# 核心不进候选池，玩家不能自己放核心
			if config != null and not config.auto_tick:
				raft_configs.append(config)
				
		file_name = dir.get_next()
		
	dir.list_dir_end()
	
	
## 扫描 WAVE_CONFIG_DIR，只收 wave_数字.tres，并按末尾数字升序排好
func _load_wave_configs() -> void:
	wave_configs.clear()
	
	var dir := DirAccess.open(WAVE_CONFIG_DIR)
	if dir == null:
		push_warning("打不开波次配置目录: %s" % WAVE_CONFIG_DIR)
		return
		
	# 编号 -> 配置，最后按编号排序再铺进数组
	var ordered: Dictionary = {}
	
	for file_name in dir.get_files():
		if not file_name.ends_with(".tres"):
			continue
			
		# 只认 wave_数字 这种命名，其它文件一律忽略
		var base_name := file_name.get_basename()
		if not base_name.begins_with("wave_"):
			continue
			
		var number_text := base_name.substr(5)
		if not number_text.is_valid_int():
			continue
			
		var config := load(WAVE_CONFIG_DIR.path_join(file_name)) as EnemyWaveConfig
		if config == null:
			push_warning("波次配置文件不是 EnemyWaveConfig：%s" % file_name)
			continue
			
		var number := int(number_text)
		if ordered.has(number):
			push_warning("波次编号重复，后者覆盖前者：wave_%d" % number)
		ordered[number] = config
		
	var numbers := ordered.keys()
	numbers.sort()
	for number in numbers:
		wave_configs.append(ordered[number])
		
		
func _create_phase_machine() -> GameStateMachine:
	var machine := GameStateMachine.new()
	machine.sandbox = self
	# 阶段机的子状态在这里显式配置，状态机基类不再扫目录
	machine.state_scripts = [
		preload("res://_Project/game/game_states/battle_state.gd"),
		preload("res://_Project/game/game_states/build_state.gd"),
		preload("res://_Project/game/game_states/test_run_state.gd"),
	]
	
	machine.on_enter()
	
	return machine