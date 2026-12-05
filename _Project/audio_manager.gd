extends Node
## 全局音效播放器
## 调用方直接 play_sfx(&"key")，库里没有这个 key 时静默，不报错

## 同时可播放的音效数量
const VOICE_COUNT: int = 32

## key -> AudioStream，由外部往里填；留空时所有播放请求都会被忽略
var sfx_map: Dictionary = {}

var _players: Array[AudioStreamPlayer] = []
var _next_index: int = 0


func _ready() -> void:
	for _i in VOICE_COUNT:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


## 播放一个音效。key 不存在时静默返回，方便素材还没到位时先接调用点
func play_sfx(p_key: StringName) -> void:
	var stream: AudioStream = sfx_map.get(p_key)
	if stream == null or _players.is_empty():
		return

	var player := _players[_next_index]
	_next_index = (_next_index + 1) % _players.size()

	player.stream = stream
	player.play()
