extends RaftState
## 3级分裂器：把进入的弹药复制成 3 份，分别从三个输出口输出。
## 与三口分流器的“轮流走一个出口”不同，这里每颗输入弹药都会复制到全部出口。


func _init() -> void:
	state_name = &"split_three"


func get_status_lines() -> Array[String]:
	return ["输入弹药复制为 3 份，分别从三个输出口输出"]
