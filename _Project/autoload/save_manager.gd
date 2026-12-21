extends Node
## 存档读写：只做 JSON 文件存取，不解释业务字段
## 注册为 autoload，全局通过 SaveManager.xxx 访问
## 单档覆盖，主存档路径固定 user://save.json；
## 教程模式临时换用 user://tutorial_save.json，重玩教程不会覆盖玩家的正式进度

const SAVE_PATH := "user://save.json"
const TUTORIAL_SAVE_PATH := "user://tutorial_save.json"

## 当前生效的存档路径。默认主存档；进入教程时由标题界面切到 TUTORIAL_SAVE_PATH，
## 回标题时再切回。**所有读写清档都走这个变量**，避免教程里的 SaveManager.clear()
## 误把主存档删掉
var _active_save_path: String = SAVE_PATH


## 切换存档模式：true = 教程独立存档，false = 主存档
func set_tutorial_mode(p_enabled: bool) -> void:
	_active_save_path = TUTORIAL_SAVE_PATH if p_enabled else SAVE_PATH


func is_tutorial_mode() -> bool:
	return _active_save_path == TUTORIAL_SAVE_PATH


## 存档文件是否存在
func has_save() -> bool:
	return FileAccess.file_exists(_active_save_path)


## 把字典写成 JSON，成功返回 true
## 失败只告警不阻断游戏：存档丢了比游戏崩了轻
func write(p_data: Dictionary) -> bool:
	var file := FileAccess.open(_active_save_path, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager：无法写入存档，错误码 %d" % FileAccess.get_open_error())
		return false
		
	# 第二个参数是缩进：写出来带换行和层级，方便人工查看/对比，不影响解析
	# 注意 version 字段由调用方塞进 p_data，本层不代写
	file.store_string(JSON.stringify(p_data, "\t"))
	file.close()
	return true


## 读出字典；文件不存在、解析失败或版本不符时返回空字典
func read() -> Dictionary:
	if not has_save():
		return {}
		
	var file := FileAccess.open(_active_save_path, FileAccess.READ)
	if file == null:
		# 同上，错误码要立刻取
		push_warning("SaveManager：无法读取存档，错误码 %d" % FileAccess.get_open_error())
		return {}
		
	var text := file.get_as_text()
	file.close()
	
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("SaveManager：存档内容损坏，按新档处理")
		return {}
		
	var data := parsed as Dictionary
	# **比当前版本旧的档要读进来，不能直接扔**：`RunData.from_dict()` 会给
	# 所有缺失字段填默认值（金币按 level 折算、负载给 DEFAULT_CAPACITY），
	# 那本身就是迁移。一刀切按新档处理等于「升级一次，玩家的船和关卡全没了」，
	# 而这不会报任何错 —— 玩家只会觉得存档坏了
	# 比当前版本**新**的档才拒：那是用更高版本的游戏写的，字段语义可能有变
	var raw_version: Variant = data.get("version", 0)
	if int(raw_version) > RunData.CURRENT_VERSION:
		push_warning("SaveManager：存档版本(%s)高于当前(%d)，按新档处理"
			% [str(raw_version), RunData.CURRENT_VERSION])
		return {}
		
	return data


## 删除当前模式下的存档文件（主存档或教程存档，不用模式决定删哪个）
func clear() -> void:
	if has_save():
		DirAccess.remove_absolute(_active_save_path)
