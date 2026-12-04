# harrymonkey_resource

**中文** | [English](README.en.md)

一个独立游戏开发者的实践记录：看到好的游戏技术，就在自己的环境里跑一遍，把结果、改进和能跑的代码留在这里。
再加上一些我自己觉得值得收藏的链接。

每一条都会写清楚**原出处**。我自己复现过的，附上我的效果视频、我的改进和可运行的工程；
没有复现的，只记录原帖、原文和作者的演示链接。

**AI 执行，我验收。** 代码和素材多数是 AI 按我的要求做的，但每一条我都看过成品、跑过工程、核对过数字才放上来。这不是一个批量生产 AI slop 的仓库。

## 分类

| 分类 | 内容 | 条目 |
|---|---|---|
| [godot](godot/) | Godot 引擎、玩法、渲染 | 6 |
| [blender](blender/) | 建模、材质、绑定、动画 | 4 |
| [video_gen](video_gen/) | AI 视频与图像生成（MiniMax H3 等） | 3 |
| [vfx](vfx/) | 特效、shader、粒子 | 1 |
| [sound](sound/) | 音效、音乐、配音 | 0 |

## 最近更新（7 天，如果发的少，说明是在专注自己的项目～～） · [完整列表](full.md)

- 2026-12-04 · blender · [Forma：给 AI 用的 Rust 硬表面建模内核](blender/2026-12-04-forma-rust-modeling/)
- 2026-12-02 · video_gen · [单图自动转 2.5D Live2D 流程复现与独立 Skill](video_gen/2026-12-02-auto-live2d-pipeline/)
- 2026-12-02 · video_gen · [Agent Sprite Forge：单张母图生成整套真像素 2D 精灵与地图的多技能管线](video_gen/2026-12-02-agent-sprite-forge/)
- 2026-12-02 · godot · [魂类 Boss AI 架构复现（Godot 4.7）](godot/2026-12-02-souls-boss-ai/)
- 2026-12-02 · godot · [skill-endless-scene：让 AI 按视差公式和尺寸表搭无限 3D 飙车场景](godot/2026-12-02-endless-scene-skill/)
- 2026-12-02 · godot · [Godot 4.7 运行时非 Voronoi 平面切割破碎](godot/2026-12-02-openfracture-mesh-fracture/)

## 条目的两种形态

- **复现**：`<分类>/<日期>-<短名>/` 下有 `README.md` / `README.en.md`、`media/`（GIF + 视频）、可运行的 `project/` 或 `tools/`
- **收藏**：同样一个日期文件夹，只有两份 README：原帖、原文、作者演示的链接，和我为什么觉得它值得看

## 版权

我自己写的代码和素材用 MIT 许可（见 [LICENSE](LICENSE)）。
从原作者那里引用的代码，文件头会标明出处，版权归原作者，以原作者的条款为准。
