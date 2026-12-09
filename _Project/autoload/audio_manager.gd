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
}

## key -> AudioStream，key 是去掉扩展名的文件名
var sfx_map: Dictionary = {}

## key -> AudioStreamPlayer，用到时才创建
var _player_map: Dictionary = {}

## key -> 上次真正播放的物理帧号，只给 THROTTLE_FRAMES 里的 key 记
## 用物理帧而不是系统时间：工程约定时间一律用整数帧，
## 帧计数天然与逻辑同步，也不会因为墙钟跳变而误判
var _last_frame: Dictionary = {}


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
func _load_sfx(p_dir_path: String) -> void:
	var dir := DirAccess.open(p_dir_path)
	if dir == null:
		return
		
	dir.list_dir_begin()
	var file_name := dir.get_next()
	
	while file_name != "":
		if dir.current_is_dir():
			if not file_name.begins_with("."):
				_load_sfx(p_dir_path.path_join(file_name))
		elif file_name.ends_with(".wav"):
			var key := file_name.get_basename()
			if sfx_map.has(key):
				push_warning("音效 key 重复，后者覆盖: %s" % key)
			sfx_map[key] = load(p_dir_path.path_join(file_name))
			
		file_name = dir.get_next()
		
	dir.list_dir_end()
