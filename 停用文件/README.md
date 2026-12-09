# 停用文件

**这里的东西在 Godot 里是活的**：能被编辑器看见、能被 `load()`、`class_name` 已全局注册。
只是**没有被任何场景挂载、没有进入游戏流程**。

接力设计师想用哪个，直接 `load()` 或挂节点即可，不需要移动文件、不需要改路径。

## 与「被引擎屏蔽」的区别

前一版这里放过 `.gdignore`，那样 Godot 会整个跳过本目录：看不见、`load()` 返回 `null`、
`class_name` 不注册。**那对接力是反的**——想用还得先把文件挪回去。现已移除。

现在这一层的关系是：

| | 状态 |
|---|---|
| 引擎编译 | ✅ 会编译（`--editor` 时注册进全局类表） |
| 编辑器里可见 | ✅ 资源树里能看到、能双击打开 |
| `load()` | ✅ 正常返回 |
| `class_name` 全局可用 | ✅ 任何脚本里可直接写 `EnemyManager`、`EnemyShip` |
| 被场景挂载 | ❌ 没有任何场景用它 |
| 进入游戏流程 | ❌ `voyage.tscn` 不刷怪 |

## ⚠️ 代价：这里出错会拖垮整个项目

因为会被编译，所以**本目录里任何一个脚本有语法错误，整个项目的脚本加载都会失败**。
症状是「我什么都没改，进游戏全是错」。

这不是缺陷，是「能被调用」的必然代价。改完这里的代码，务必跑一次：

```bash
console.exe --headless --path . --editor --quit 2>&1 | grep -iE "error|SCRIPT|Parse"
```

## 已修正的路径

这些文件从 `_Project/` 下移出来时，内部写死的 `res://` 路径还指着旧位置。
已全部改到新位置（13 个文件）：

```
res://_Project/ship/enemy_ship  →  res://停用文件/_Project/ship/enemy_ship
res://_Project/game/states      →  res://停用文件/_Project/game/states
res://_Project/game/waves       →  res://停用文件/_Project/game/waves
res://_Project/game/data        →  res://停用文件/_Project/game/data
```

**指向活跃目录的引用没动**（仍指向 `_Project/bullet/...`，是对的）。

## 当前清单

| 路径（本目录内） | 内容 |
|---|---|
| `_Project/ship/enemy_ship/` | 敌人船、三种敌人（basic / small / big）、`EnemyManager` |
| `_Project/game/states/` | `wave_state.gd`、`wave_state_machine.gd`、`waves/wave_1~5_state.gd` |
| `_Project/game/waves/` | `wave_1~5.tres` 波次配置 |
| `_Project/game/data/` | `enemy_wave_config.gd` |
| `文档/` | 已过时的 `性能优化方案.md`（关卡制时期，讨论对象已停用） |

目录结构镜像了它们在 `_Project/` 下的原位置，方便对照。

## 怎么接回游戏流程

资源都在，**不需要移动任何文件**，只差把它挂起来：

1. 在 `voyage.tscn` 里加一个 `EnemyManager` 节点
2. 给它配波次配置：`load("res://停用文件/_Project/game/waves/wave_1.tres")`
3. 调 `start_wave()` 启动

### 接回来时必须注意

- ⚠️ **`EnemyManager` 依赖 `BulletManager.world_node` 被正确赋值**。
  那个值为 `null` 时，`_spawn_one()` 会报
  `Cannot call method 'add_child' on a null value`。
- ⚠️ **敌人代码写在「全体模块禁止发射」之前**，它自己会调 `fire_at()` 发射真实子弹。
  当前 `_launch_cooled()` 被整段注释，所以**敌人也打不出子弹**。
  要恢复战斗，得先解注释那三处（见 `.workbuddy/memory/03-弹药与模块.md` 第二十四节）。
- ⚠️ **波次数据里的引用是绝对路径**，已全部改成 `res://停用文件/...`。
  如果你把这些目录**又**挪回 `_Project/`，记得同步改回路径，否则 `load()` 返回 `null`
  ——不报错，只表现为「敌人不出来」。

## 验证记录

用**场景模式**探针（不是 `--script`）验证过：

```
[探针] enemy_ship.tscn 实例化 -> Area2D
[探针] PASS 停用资源全部可 load / 可实例化 / class_name 已注册
```

`--editor --quit` 的类注册列表里能看到
`EnemyWaveConfig`、`WaveState`、`WaveStateMachine`、`EnemyConfig`、`EnemyStats`、
`EnemyState`、`EnemyStateMachine`、`EnemyManager`、`EnemyShip` 全部注册成功。

⚠️ **不要用 `--script` 模式验证本目录**：那个模式不加载 autoload，
会误报 `Identifier not found` 与「Compilation failed」，看着像代码坏了，其实没有。
（与 `--check-only` 误报 autoload 是同一类坑）

⚠️ 同理，**不要用 `ClassDB.class_exists()` 判 GDScript 的 `class_name`**：
`ClassDB` 只认引擎原生类，对用户脚本一律返回 false。正解是查
`ProjectSettings.get_global_class_list()`。