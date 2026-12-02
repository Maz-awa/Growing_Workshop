class_name Direction
extends RefCounted
## 处理以“位掩码”为格式的int类型方向数值，仅作为工具类使用
## 具体的: 0001 => UP, 0010 => LEFT, 0100 => DOWN, 1000 => RIGHT

## 虽然不知道会不会用到，但还是提供一下基本的方向常量
## 因为不想让这几个方向作为某个枚举类型声明，所以直接用const了
const UP: int = 1
const LEFT: int = 2
const DOWN: int = 4
const RIGHT: int = 8
const ALL: int = 15
const NONE: int = 0	# 真的会用到这个吗


## 对输入的方向进行取反
## 若输入的数据不是单个方向，返回0（无方向）
static func opposite(dir: int) -> int:
	match dir:
		UP:
			return DOWN
		LEFT:
			return RIGHT
		DOWN:
			return UP
		RIGHT:
			return LEFT
	return NONE


## 判断某个掩码是否包含指定的方向
## 因为没有作输入的合法性检查，因此输入参数非法时可能会有一些奇奇怪怪的问题
static func has(mask: int, dir: int) -> bool:
	return mask & dir != 0


## 将方向值转化成字符串方便阅读
## ds叫我写的，我也不知道为什么要写（
static func to_str(mask: int) -> String:
	if mask == ALL:
		return "ALL"
	
	var ret: String = ""
	
	if mask & UP != 0:
		ret += "UP "
	if mask & LEFT != 0:
		ret += "LEFT "
	if mask & DOWN != 0:
		ret += "DOWN "
	if mask & RIGHT != 0:
		ret += "RIGHT "
	
	ret = ret.strip_edges()
	return ret if ret != "" else "NONE"


static func to_vec2(dir: int) -> Vector2:
	match dir:
		UP:
			return Vector2.UP
		LEFT:
			return Vector2.LEFT
		DOWN:
			return Vector2.DOWN
		RIGHT:
			return Vector2.RIGHT
	return Vector2.ZERO
