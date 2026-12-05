class_name Direction
extends RefCounted
## 处理以“位掩码”为格式的int类型方向数值，仅作为工具类使用
## 具体的: 0001 => UP, 0010 => RIGHT, 0100 => DOWN, 1000 => LEFT
## 叠加旋转时，会将 UP 视作零方向进行计算
## 我们约定：普通的单一方向使用 dir 称呼；表示旋转的单一方向使用 rot 称呼；拥有多个方向的位掩码用 mask称呼
## 一般认为，以 mask 作为输入的函数可以向下兼容 dir 或 rot 作为参数

## 基本的方向常量
const UP: int = 1
const RIGHT: int = 2
const DOWN: int = 4
const LEFT: int = 8
const ALL: int = 15
const NONE: int = 0
## 所有方向的集合
const DIRECTIONS := [UP, RIGHT, DOWN, LEFT]

## 用于计算方向旋转的辅助常量，索引等价于加在原方向上的旋转步数
## 本质和 DIRECTIONS 没有区别，但为了逻辑上区分一下还是单独分了出来
const _CW_ORDER := [UP, RIGHT, DOWN, LEFT]

## 单个方向 → 可读名称，供 to_str 使用
const _DIR_NAMES := {
	UP: "UP",
	RIGHT: "RIGHT",
	DOWN: "DOWN",
	LEFT: "LEFT",
}


## 根据第二个 rot 参数，对输入的 dir 进行旋转
## 可以通过第三个参数决定旋转的方向，默认为正向旋转（即根据 rot 顺时针旋转）
## 可以理解为将方向转化为以 UP 为初始边的角，并将角度进行相加后的方向
## 输入非法时返回0（无方向）
static func dir_rotate(dir: int, rot: int, reverse: bool = false) -> int:
	var from := _CW_ORDER.find(dir)
	var to := _CW_ORDER.find(rot)
	
	if from == -1 or to == -1:	# 输入不合规的情况
		return NONE
		
	if reverse:
		return _CW_ORDER[(from - to + 4) % 4]
	else:
		return _CW_ORDER[(from + to) % 4]
		
		
## 根据第二个 rot 参数，对输入的 mask 进行旋转
static func mask_rotate(mask: int, rot: int) -> int:
	var rotated_mask: int = Direction.NONE
	
	for dir in Direction.DIRECTIONS:
		if Direction.has(mask, dir):
			rotated_mask |= dir_rotate(dir, rot)
			
	return rotated_mask
	
	
## 对输入的 dir 进行取反
## 若输入的数据不是可识别的 dir 格式，返回0（无方向）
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
	
	
## 判断某个 mask 是否包含指定的 dir
## 因为没有作输入的合法性检查，因此输入参数非法时可能会有一些奇奇怪怪的问题
## 懒得管了，就当埋地雷了
## 我是地雷男.jpg
static func has(mask: int, dir: int) -> bool:
	return mask & dir != 0
	
	
# 这玩意 ai 写的，我也不知道运行逻辑
## 将 mask 转化成字符串方便阅读
## 当然 dir 也是支持的
## 输出顺序与 DIRECTIONS 一致，用 " | " 分隔
static func to_str(mask: int) -> String:
	if mask == ALL:
		return "ALL"
	if mask == NONE:
		return "NONE"
		
	var names: PackedStringArray = []
	for direction in mask_to_dirs(mask):
		names.append(_DIR_NAMES[direction])
	return " | ".join(names)
	
	
## 将 mask 转化为 dir 的数组
## 数组内 dir 方向顺序与 DIRECTIONS 一致
static func mask_to_dirs(mask: int) -> Array[int]:
	var dirs: Array[int] = []
	
	for direction in DIRECTIONS:
		if has(mask, direction):
			dirs.append(direction)
			
	return dirs
	
	
## 将 dir 转化为对应方向的 Vector2 单位向量
static func dir_to_vec2(dir: int) -> Vector2:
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
	
	
## 将 dir 转为弧度制角度
static func dir_to_angle(dir: int) -> float:
	return dir_to_vec2(dir).angle()
