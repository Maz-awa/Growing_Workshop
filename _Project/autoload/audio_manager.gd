extends Node
## 全局音效播放器
## 调用方直接 play_sfx(&"key")，库里没有这个 key 时静默，不报错

## 同时可播放的音效数量
const VOICE_COUNT: int = 8
## 音效根目录，递归扫描里面所有 .wav
const SFX_ROOT := "res://_Project/Arts/sounds"

## key -> AudioStream，key 是去掉扩展名的文件名
var sfx_map: Dictionary = {}

var _players: Array[AudioStreamPlayer] = []
var _next_index: int = 0


func _ready() -> void:
	for _i in VOICE_COUNT:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)

	_load_sfx(SFX_ROOT)


## 播放一个音效。key 不存在时静默返回，方便素材还没到位时先接调用点
## p_volume_db 用来临时压低音量，负值变小，正值变大
func play_sfx(p_key: StringName, p_volume_db: float = 0.0) -> void:
	var stream: AudioStream = sfx_map.get(p_key)
	if stream == null or _players.is_empty():
		return

	var player := _players[_next_index]
	_next_index = (_next_index + 1) % _players.size()

	player.stream = stream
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
