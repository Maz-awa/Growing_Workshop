extends Node
## 全局音效播放器
## 每个 key 一个独立播放器，长音效不会被别的音效抢占而截断

## 音效根目录，递归扫描里面所有 .wav
const SFX_ROOT := "res://_Project/Arts/sounds"
## 同一个音效最多同时叠几层
const MAX_POLYPHONY: int = 4

## key -> AudioStream，key 是去掉扩展名的文件名
var sfx_map: Dictionary = {}

## key -> AudioStreamPlayer，用到时才创建
var _player_map: Dictionary = {}


func _ready() -> void:
	_load_sfx(SFX_ROOT)
	
	
## 播放一个音效。key 不存在时静默返回，方便素材还没到位时先接调用点
## p_volume_db 用来临时压低音量，负值变小，正值变大
func play_sfx(p_key: StringName, p_volume_db: float = 0.0) -> void:
	var stream: AudioStream = sfx_map.get(p_key)
	if stream == null:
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
