# AI 项目工程规范

适用于《第三棒接力》的维护与接力开发。日常改动先看[快速检查清单](claude.md)，按影响范围查阅下文。命令从含 `project.godot` 的项目根目录执行。下文代码路径默认相对 `_Project/`。

## 开工前建立基线

1. 运行 `git status --short`，查看目标文件的 `git diff` 和 `git diff --cached`。保留已有修改、删除和未跟踪文件，避免整文件格式化或顺手恢复旧文件。
2. 读 [project.godot](../../project.godot) 的入口、Autoload 和 InputMap。当前项目使用 Godot 4.7、Forward Plus 和 GDScript。本机核对的控制台版本为 4.7.2。优先使用匹配版本，避免无关的场景重存和资源重导入。
3. 从调用方追到状态、场景和配置。检索时覆盖 `.gd`、`.tscn`、`.tres` 及字符串路径。用[玩法说明与策划分析](../玩法说明与策划分析.md)了解玩法，`docs/history/` 用于追溯。现状以工作区代码和资源为准，策划建议须与已实现行为分开。

## 运行链路与职责

| 任务 | 先读 | 需要保持的行为 |
| --- | --- | --- |
| 启动、职业、继续、教程 | `Scenes/main.tscn`、`Scenes/title.gd`、`game/profession_catalog.gd` | 标题切到 `sandbox.tscn`，返回标题时恢复正式存档模式 |
| 局内调度 | `sandbox.gd`、`game/stages/stage_scene.gd` | Sandbox 加载本局和模块配置，通过 `setup` 注入阶段。阶段通过 `request_scene` 请求切换，沿用 `build` 和 `voyage` 键 |
| 拼装、交易 | `game/stages/build_scene.gd`、`build_interaction.gd`（同目录）、`game/shop_panel.gd` | 追踪操作前后的金币、货架、背包、船上布局及保存时机。取消拖拽或交易失败时检查物品守恒 |
| 战斗、结算 | `game/stages/voyage_scene.gd`、`game/stages/wave_state_machine.gd`、`ship/enemy_ship/enemy_manager.gd` | 对照刷怪、清场、奖励和阶段退出。普通波进度与 Boss 结算分开处理 |
| 属性、伤害、碰撞 | `game/run_buffs.gd`、`game/run_modifiers.gd`、`ship/ship.gd`、`basic_classes/damage.gd`、`basic_classes/physics_world.gd` | 核对修正应用次数、护盾和生命扣减、自定义碰撞与边界。分别验证玩家和敌人 |

全局入口见 `autoload/`。对象复用走 `PoolManager`，音频走 `AudioManager`，局内读写走 `SaveManager`，永久科研走 `ResearchManager`，调试入口为 `DevMenu`。新状态先确定生命周期，单个阶段的临时数据留在阶段内。

## 按改动类型检查

### 模块、端口与商店

1. 参照同类 `raft/rafts/` 子目录和 `raft/data/raft_config.gd`。检查配置的 `prefab_scene`、`state_scripts`、`visual_state_script`，以及等级、分类、价格、安装上限和说明。实例运行数据放在实例或状态中，避免改写共享 Resource。
2. `sandbox.gd` 递归收集非核心配置。沿用 `ResourceLoader.list_directory`，导出包中的 `.tres.remap` 会让直接按磁盘扩展名筛选漏项。更名时还要搜显示名，例如初始化会查找“普通”。
3. 联读 `raft/raft_manager.gd`、`raft/raft.gd`、`raft/raft_link.gd`。分别检查连到核心的物理布局和相邻出口到入口的输送。多格模块以旋转后包围盒左上格为锚点，端口按本地方向和面段定义。测四向旋转、错位、拆除重放和读档重建。
4. 核对 `game/module_tooltip.gd`、`game/codex_panel.gd` 与商店显示。改初始物品或教程目标时同步检查 `sandbox.gd` 中的教程判定。

### 弹药、状态与波次

- 追踪 `bullet/data/bullet_data.gd` 到 `bullet/bullet_manager.gd` 的 `request_launch` 和物理帧发射流程。区分管线传输动画和 `bullet/actual/` 世界弹体。分裂或复制时检查可变字段是否串用，退出战斗时检查两类对象都已清理。
- 沿用 `basic_classes/state_machine.gd` 的注册和切换流程。进入时建立的信号、计时和临时效果要有对应退出处理。对象池取出的节点尚未入树，调用方负责挂载和业务重置。回池前清理旧目标与回调，重复生成验证第二次使用。
- 普通波由 `game/stages/voyage_scene.gd` 从 `game/stages/waves/` 读取 `wave_数字.tres`。核对 `game/data/enemy_wave_config.gd`、波次状态脚本和敌人配置。`tutorial_wave.tres` 与 `boss_wave.tres` 单独加载。改变波数时测末波转 Boss、失败结算与继续游戏。

### 存档兼容

- `game/run_data.gd` 的 `CURRENT_VERSION` 当前为 20。新增持久字段同时检查初始化、`to_dict()`、`from_dict()` 和缺字段默认值。格式或语义变化时评估版本迁移，检查 `sandbox.gd` 的 `_load_run_data()` 何时回写。
- 布局、背包和货架保存 `RaftConfig.resource_path`。迁移资源时处理旧路径，在旧存档副本上验证加载、再次保存、重启后再读。仅更新场景引用仍可能丢失物品。
- 正式局、教程、科研分别使用 `user://save.json`、`user://tutorial_save.json`、`user://research.json`。使用独立测试数据，避免覆盖玩家进度。验证教程退出后能继续原局，科研点不变。

## 编辑与验收

- 使用 UTF-8，跟随文件缩进，GDScript 通常用 Tab。沿用 snake_case 文件和函数、PascalCase 类、全大写常量及现有参数命名。公共接口标注类型，中文注释解释约束和原因。
- 保持 `Scenes/`、`Arts/` 等路径大小写及资源 UID。移动文件检查配套 `.uid`、导入设置、节点路径和信号连接。避免提交 `.godot/` 缓存、个人设置或无关插件变更。
- 输入先查 InputMap。涉及阶段 UI 或鼠标坐标时复用 StageScene 的视区和坐标转换方法，测试宽屏、窗口缩放及面板遮挡下的点击。

在 PowerShell 中将 `$editor` 设为本机 Godot 4.7 控制台程序路径。首次检出或缺导入缓存时先执行第一行。启动检查会进入标题，不能覆盖拼装和战斗。

```powershell
& $editor --headless --path . --import
& $editor --headless --path . --log-file .godot/standard-test.log --quit-after 60
$LASTEXITCODE
Select-String -Path .godot/standard-test.log -Pattern 'SCRIPT ERROR|ERROR:|WARNING:'
git diff --check
git status --short
```

逐项分析日志，区分原有与新增问题。玩法改动按[清单](claude.md)跑相关路径，涉及扫描或导出时验证导出包。纯文档改动核对链接、路径和命令即可。交付时说明改动、实际验证结果、未覆盖场景及存档风险。
