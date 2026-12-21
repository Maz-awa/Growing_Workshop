class_name HeirloomConfig
extends Resource
## 科研传家宝定义（图片、名称、品阶）。
## 传家宝不是配件，不进 AccessoryManager；它只会作为科研树里的特殊支点出现。
## 价格与普通支点同一套规则：每阶 100 科研点，所以子弹袋 2 阶 = 200，亡命之徒 5 阶 = 500。
## 目前传家宝只有收集意义，不提供属性效果。

@export var id: String = ""
@export var display_name: String = ""
## 品阶：1 阶 = 100 科研点，每提高一阶 +100
@export var tier: int = 1
@export var texture: Texture2D
@export var description: String = ""
@export var sort_order: int = 0


func get_cost() -> int:
	return maxi(tier, 1) * 100