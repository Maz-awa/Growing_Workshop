extends Node
## 全局音效播放器
## 每个 key 一个独立播放器，长音效不会被别的音效抢占而截断

## 音效根目录，递归扫描里面所有 .wav
const SFX_ROOT := "res://_Project/Arts/sounds"
## 同一个音效最多同时叠几层
const MAX_POLYPHONY: int = 4

## 需要限流的音效：key -> 最短触发间隔（物理帧）
## 命中最频繁——弹幕一密，同一帧能命中十几下，全放出来就是一团糊音，
## 既听不出打了几发，也盖住了别的音效。限成每 6 帧（0.1 秒）最多一次，
## 密集命中会被摊开成有节奏的一串，而不是糊成一坨。
## 没列在这里的音效不受限（发射、UI、受伤等本来频率就低）
const THROTTLE_FRAMES: Dictionary = {
	&"xmanbox2": 6,
	&"hit": 4,
	&"explode_small": 4,
	&"fire_rapid": 3,
	&"fire_close_in": 4,
	&"fire_drone": 6,
	&"enemy_fire": 5,
	&"shield_block": 4,
	&"healer_heal": 6,
}

# ---- 背景音乐 ----
#
# 音乐与音效是两套东西，**不进 sfx_map**：音乐要循环、要独占一个播放器，
# 混进去会被「同 key 复音数」和「每次播放重置 volume_db」搞乱
#
## 音乐目录。与 SFX_ROOT 分开写：扫音效时是按 .wav 过滤的，音乐是 mp3，
## 放在同一个根下也不会被误收成音效 key
const BGM_DIR := "res://_Project/Arts/sounds/music"
## 开局播放的曲目（**去扩展名的文件名**，与音效 key 同一套约定）
## 第 5 棒更换：整首换成玩家桌面上的 Synthwave Battle Mixed New（wav 放同目录）
const BGM_START := "Synthwave Battle Mixed New"
## 依次尝试的扩展名。写成列表是为了「换 ogg 不用改代码」
const BGM_EXTENSIONS: Array[String] = [".mp3", ".ogg", ".wav"]
## 背景音乐默认音量。**比音效压低一档**：音乐全程存在，
## 与命中/放模块同音量会把那些反馈盖掉
const BGM_VOLUME_DB: float = -10.0

## 血量分段 → 曲目。**从低到高排**，取第一个 `ratio <= max_ratio` 的项；
## 最后一项的 1.0 是满血兜底，永远命中。
## 改分段/改曲子只动这张表，不要改下面的判断逻辑。
## 第 5 棒：整张表统一指向 BGM_START（Synthwave Battle Mixed New），所以掉血不再切歌
const BGM_HP_TIERS: Array[Dictionary] = [
	# 濒死（≤30%）
	{ "max_ratio": 0.3, "file": BGM_START },
	# 带伤（≤60%）
	{ "max_ratio": 0.6, "file": BGM_START },
	# 健康：满血兜底
	{ "max_ratio": 1.0, "file": BGM_START },
]

## key -> AudioStream，key 是去掉扩展名的文件名
var sfx_map: Dictionary = {}

## key -> AudioStreamPlayer，用到时才创建
var _player_map: Dictionary = {}

## 背景音乐专用播放器，全局只有这一个
## **不在 _player_map 里**：它是单例性质的，不参与复音与轮转
var _bgm_player: AudioStreamPlayer

## 当前在播的曲目文件名。**换曲判据只看它**：同名不重播，
## 否则每次掉血都会把音乐从头切一遍
var _bgm_file: String = ""

## 当前盯着的血量来源（PlayerShip 的 stats），由 watch_health() 注入
## 血量分档换曲的唯一驱动
var _health: ShipStats

## 临时指定的曲目（教程、剧情这类「无视血量分档」的场合）
## 非空时血量分档完全不参与选曲，免得玩家一掉血就被切走
var _bgm_override: String = ""

## key -> 上次真正播放的物理帧号，只给 THROTTLE_FRAMES 里的 key 记
## 用物理帧而不是系统时间：工程约定时间一律用整数帧，
## 帧计数天然与逻辑同步，也不会因为墙钟跳变而误判
var _last_frame: Dictionary = {}

## 启动时扫描音效根目录，把 key -> AudioStream 装进 sfx_map
func _ready() -> void:
	_load_sfx(SFX_ROOT)
	
	
## 播放一个音效。key 不存在时静默返回，方便素材还没到位时先接调用点
## p_volume_db 用来临时压低音量，负值变小，正值变大
## p_force 为 true 时跳过限流，用于必须被听见的音效（击杀）
func play_sfx(p_key: StringName, p_volume_db: float = 0.0, p_force: bool = false) -> void:
	var stream: AudioStream = sfx_map.get(p_key)
	if stream == null:
		return
		
	if not p_force and not _allow_play(p_key):
		return
		
	var player: AudioStreamPlayer = _player_map.get(p_key)
	if player == null:
		player = AudioStreamPlayer.new()
		player.stream = stream
		player.max_polyphony = MAX_POLYPHONY
		add_child(player)
		_player_map[p_key] = player
		
	player.volume_db = p_volume_db
	player.play()
	
	
## 检查这个 key 现在能不能放，并顺手记下这次的帧号
## 不在 THROTTLE_FRAMES 里的直接放行，不记帧（省得字典只为没用的 key 长胖）
func _allow_play(p_key: StringName) -> bool:
	var throttle := int(THROTTLE_FRAMES.get(p_key, 0))
	if throttle <= 0:
		return true
		
	var now := Engine.get_physics_frames()
	# 没播过时默认值取 -throttle，保证第一次一定放行
	var last := int(_last_frame.get(p_key, -throttle))
	if now - last < throttle:
		return false
		
	_last_frame[p_key] = now
	return true
	
	
## 递归扫描目录，key 用文件名（去扩展名）；重名时后扫到的覆盖并报警
##
## **必须用 ResourceLoader.list_directory 而不是 DirAccess**：导出包里导入资源会被
## 转换并重映射（目录里看到的是 `xxx.wav.import` 等），DirAccess 按 `.wav` 过滤会
## 一个都扫不到，表现为打包后音效全无。list_directory 返回原始文件名，子目录以 "/" 结尾。
func _load_sfx(p_dir_path: String) -> void:
	for entry in ResourceLoader.list_directory(p_dir_path):
		if entry.ends_with("/"):
			var sub_dir := entry.trim_suffix("/")
			if not sub_dir.begins_with("."):
				_load_sfx(p_dir_path.path_join(sub_dir))
		elif entry.ends_with(".wav"):
			var key := entry.get_basename()
			if sfx_map.has(key):
				push_warning("音效 key 重复，后者覆盖: %s" % key)
			sfx_map[key] = load(p_dir_path.path_join(entry))


# ---- 背景音乐 ----

## 播放背景音乐，默认播开局曲目
##
## **重复调用会从头重播**：不做「已经在播就跳过」的隐式判断——
## 那种判断会让「换曲」和「重进关卡」两条路径的行为不一致，
## 而且一旦播放器因为暂停/切歌处于半状态，就再也播不起来了
func play_bgm(p_file_name: String = BGM_START, p_volume_db: float = BGM_VOLUME_DB) -> void:
	var stream := _load_bgm_stream(p_file_name)
	if stream == null:
		return
		
	if _bgm_player == null:
		_bgm_player = AudioStreamPlayer.new()
		_bgm_player.name = "BGMPlayer"
		# **循环靠 finished 重播，不改 stream.loop**：
		# load() 拿到的是全局缓存的那一份资源，改它的属性会连带影响
		# 以后任何地方用同一个文件的场合（比如拿它当音效）
		_bgm_player.finished.connect(_on_bgm_finished)
		add_child(_bgm_player)
		
	_bgm_player.stream = stream
	_bgm_player.volume_db = p_volume_db
	# 记下当前曲目，血量分档那边据此判断「是否真的需要换」
	_bgm_file = p_file_name
	_bgm_player.play()
	
	
## 停掉背景音乐。切场景不需要它：autoload 的播放器跨场景存活，
## 音乐本来就该一路放下去
func stop_bgm() -> void:
	if _bgm_player != null and _bgm_player.playing:
		_bgm_player.stop()
		
		
## 一首放完就从头再来。**这是循环的唯一实现**，不要另外开 Timer 计时
func _on_bgm_finished() -> void:
	if _bgm_player != null and _bgm_player.stream != null:
		_bgm_player.play()
		
		
## 按文件名找音乐文件，依次试 BGM_EXTENSIONS；找不到只告警不打断
## **素材缺失不算错误**：与 play_sfx 的静默返回同一口径，方便先接调用点
func _load_bgm_stream(p_file_name: String) -> AudioStream:
	if p_file_name.is_empty():
		return null
		
	for extension in BGM_EXTENSIONS:
		var path := BGM_DIR.path_join(p_file_name + extension)
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
			
	push_warning("找不到背景音乐：%s（目录 %s）" % [p_file_name, BGM_DIR])
	return null


# ---- 按血量换曲 ----

## 让 BGM 跟随某个血量对象，PlayerShip 建好 stats 后调
##
## **重复调用会先解绑旧的**：两个场景来回切时 PlayerShip 每次都是新实例，
## 不换绑就会一直听着上一个场景的 stats（那个对象已经被丢弃，血永远不变）
## **立刻按当前血量定一次曲目**：进场时可能是残血，不能等「下一次掉血」才切
func watch_health(p_stats: ShipStats) -> void:
	if _health == p_stats:
		return
	_unwatch_health()
	_health = p_stats
	if _health == null:
		return
	_health.hp_changed.connect(_on_health_changed)
	_on_health_changed(_health.hp, _health.max_hp)


## 解绑血量来源。**要先判 is_connected**：重复解绑会抛错，
## 而这里可能被「换场景 / 船被销毁」两条路径各调一次
func _unwatch_health() -> void:
	if _health != null and is_instance_valid(_health) \
			and _health.hp_changed.is_connected(_on_health_changed):
		_health.hp_changed.disconnect(_on_health_changed)
	_health = null


## 血量变化：按比例选曲目，**只在跨档时才换**
## 不判这一下的话，每掉一点血都会把音乐从头切一遍，听感上等于没有音乐
func _on_health_changed(p_current: float, p_maximum: float) -> void:
	# 有临时曲目时空转：教程期间血量分档要让位
	if not _bgm_override.is_empty():
		return

	var ratio := p_current / p_maximum if p_maximum > 0.0 else 0.0
	var file := _bgm_file_for_ratio(ratio)
	if file.is_empty() or file == _bgm_file:
		return
	play_bgm(file)


## 临时指定 BGM，**无视血量分档**（教程 / 演出这类场合）
## 传空串等于没设置；解除用 clear_bgm_override()
func set_bgm_override(p_file_name: String) -> void:
	_bgm_override = p_file_name
	if not p_file_name.is_empty():
		play_bgm(p_file_name)


## 解除临时指定，并按当前血量重定一次曲目
##
## **必须主动重定、不能等下一次掉血**：满血时血量分档不会再触发，
## 音乐会一直卡在教程曲上，直到玩家被打到跨档为止
func clear_bgm_override() -> void:
	_bgm_override = ""
	refresh_bgm_for_health()


## 按当前血量重定一次曲目。没有绑定血量来源时什么都不做
func refresh_bgm_for_health() -> void:
	if _health == null or not is_instance_valid(_health):
		return
	_on_health_changed(_health.hp, _health.max_hp)


## 比例 → 曲目。表按「血少 → 血多」排，第一个够用的就是答案
## 表全都没命中时返回空串（正常配置不会发生，1.0 那项永远兜底）
func _bgm_file_for_ratio(p_ratio: float) -> String:
	for tier in BGM_HP_TIERS:
		if p_ratio <= float(tier["max_ratio"]):
			return String(tier["file"])
	return ""
