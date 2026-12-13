extends Node
## 通用对象池：按 PackedScene 缓存游离实例
## 注册为 autoload，全局通过 PoolManager.xxx 访问
## 池子只认「场景 -> 实例」，不关心业务字段；重置由使用方负责

const POOL_SCENE_META := &"pool_scene"

## PackedScene -> 游离实例数组
var _pools: Dictionary = {}


## 取一个实例。池里有就复用，没有就新建
## 返回的节点不在树里，需要调用方自己 add_child
func get_instance(p_scene: PackedScene) -> Node:
	var pool: Array = _pools.get(p_scene, [])
	
	if pool.is_empty():
		var fresh := p_scene.instantiate()
		# 新建的也打上来源标记，否则归还时认不出来、会直接被 queue_free
		fresh.set_meta(POOL_SCENE_META, p_scene)
		return fresh
		
	var node: Node = pool.pop_back()
	# 从池取出时重新打标记，防御外部清过 meta 的情况
	node.set_meta(POOL_SCENE_META, p_scene)
	return node
	
	
## 归还一个实例。会把它从父节点摘下并存入对应的池
## 没有池来源标记的节点直接销毁
func return_instance(p_node: Node) -> void:
	var scene: PackedScene = p_node.get_meta(POOL_SCENE_META, null)
	if scene == null:
		p_node.queue_free()
		return
		
	# 必须脱离场景树：池里存的是游离节点，留着父节点会继续吃 _process 和信号
	var parent := p_node.get_parent()
	if parent != null:
		parent.remove_child(p_node)
		
	var pool: Array = _pools.get(scene, [])
	pool.append(p_node)
	# key 首次出现时 get 返回的是临时空数组，必须写回；已存在时是引用、写回无害
	_pools[scene] = pool
	
	
## 清空所有池并销毁其中的实例，切换场景或退出时用
func clear() -> void:
	for scene in _pools:
		for node in _pools[scene]:
			# 使用方可能在别处提前释放了，池里会留失效引用，先校验再 free
			if is_instance_valid(node):
				node.queue_free()
				
	_pools.clear()
