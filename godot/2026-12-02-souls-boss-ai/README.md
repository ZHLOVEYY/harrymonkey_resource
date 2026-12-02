# 2026-12-02 · 魂类 Boss AI 架构复现（Godot 4.7）

**中文** | [English](README.en.md)

![魂类 Boss AI 架构复现：行为树、效用打分器、时钟窗口与慢刀追踪](media/demo.gif)

完整视频：[media/demo.mp4](media/demo.mp4)（28 秒，1920×1080，60 fps）

## 这是什么

用纯 GDScript 在 Godot 4.7 里复现的一套 3D 魂类 Boss 战 AI 与动作框架，零外部插件。竞技场支持四幕自动演示（也可按 `Tab` 切回键鼠亲自操作），画面叠加实时诊断 HUD：

- 右上：效用打分器实时算出的各招式分数与被拒原因（距离过近/过远、冷却、阶段门槛、破盾 ×4、抓喝药破绽 ×3、防复读 ×0.35）
- 右下：按优先级实时高亮的行为树节点
- 左下：Boss 与骑士的独立时钟动作窗口条（`ROTATE`、`HITBOX`、`ARMOR`、`I-FRAME`、`PARRY`）与 0.08× 慢刀蓄力暂停指示

![实时决策面板与独立时钟窗口时间轴](media/hud_overview.png)

## 核心思路

招式全部数据化为 `.tres` 资源卡片，判定开关改由招式独立秒表驱动而非动画事件（被打断那一帧判定立刻清空、不会卡出常驻伤害盒）；Boss 大脑拆成两层——不到两百行的行为树负责优先级意图，效用打分器负责按距离、冷却和玩家破绽给候选招式算分并从前三名按权重抽招。

## 原出处

- 开源仓库：[berkencami/souls-like-boss-fight](https://github.com/berkencami/souls-like-boss-fight) — berkencami（MIT，Unity 6 C#）
- 原帖演示：[r/Unity3D](https://www.reddit.com/r/Unity3D/comments/1y98dkv/soulslike_boss_fight_i_built_from_scratch_in/)
- 本目录为 Godot 4.7 纯 GDScript 独立实现，不包含原 Unity 源码与资源。演示视频中的角色与地牢使用了免费 CC0 的 [KayKit](https://kaylousberg.itch.io/) 素材包；仓库内不附带第三方素材文件，工程默认使用内置程序化骨架与石质竞技场运行，也可按 `project/assets/README.md` 放入 KayKit 包自动切换。

## 实现组成

| 部分 | 文件 |
|---|---|
| 招式卡片与动作窗口资源（`ActionWindow`、`ActionData`、`BossMove`、`BossConfig`）及 15 个 `.tres` 资产 | `project/scripts/core/action_*.gd`、`project/scripts/boss/boss_*.gd`、`project/resources/` |
| 独立时钟窗口播放器与 0.35 秒输入缓冲（打断即清空 `WeaponTrace` 与所有窗口） | `project/scripts/core/action_playback.gd`、`project/scripts/core/input_buffer.gd` |
| 零依赖行为树（Selector / Sequence / Condition / Action / Inverter / Cooldown，含每帧节点状态快照） | `project/scripts/boss/behavior_tree.gd` |
| 效用打分器（阶段/冷却/距离/朝向门槛、中心衰减、破盾 ×4、抓破绽 ×3、防复读 ×0.35、Top-3 权重抽招） | `project/scripts/boss/move_selector.gd` |
| Boss 控制器（三阶段 20%/55%/60% 慢刀、半血燃剑、韧性失衡、0.6 m 移动滞回、独立收招动作） | `project/scripts/boss/boss_controller.gd` |
| 多点球体扫掠剑刃判定（按刀身 `Marker3D` 分步 `intersect_shape` 与单次挥击去重） | `project/scripts/combat/weapon_trace.gd` |
| 二态玩家控制器（移动 / 动作 + 闪避无敌帧 / 举盾 / 弹反 / 处决 / 喝药）与演示导演 | `project/scripts/player/player_controller.gd`、`project/scripts/combat/demo_director.gd` |
| 实时大脑调试面板与自定义 `_draw()` 时钟窗口时间轴 | `project/scripts/ui/debug_hud.gd`、`project/scripts/ui/window_timeline_bar.gd` |
| 28 项纯逻辑无头单元测试（行为树、效用打分、阶段阈值、打断清盒、输入缓冲） | `project/tests/test_boss_ai.gd` |

## 怎么跑

用 Godot 4.7 打开 `project/project.godot` 直接运行主场景（`Tab` 切换自动演示 / 键鼠手操：`WASD` 移动、`左键` 轻击、`F` 重击、`Space` 翻滚、`右键` 举盾、`E` 弹反、`R` 喝药、`F1/F2` 开关调试面板），或命令行运行：

```bash
# 运行 3D 演示场景
godot --path project

# 运行 28 项无头单元测试
godot --headless --path project --script res://tests/test_boss_ai.gd
```

## 限制

- 仅移植核心架构与 6 招代表招式，未包含原 Unity 工程的全部 17 个招式、8 个 URP 着色器、音效及后处理。
- 仓库默认使用内置几何体与程序化动画运行；骨骼动画与完整地牢视觉需自行放入 `project/assets/README.md` 所列 CC0 素材包并运行 `build_scene.gd` 重新生成场景。
- 仅单机模拟；用于联机项目时，Boss 决策、时钟窗口推进与 `WeaponTrace` 扫掠需放在主机/服务端执行。
