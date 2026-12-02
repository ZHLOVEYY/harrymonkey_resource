# 2026-12-02 · skill-endless-scene：让 AI 按视差公式和尺寸表搭无限 3D 飙车场景

**中文** | [English](README.en.md)

![作者演示：拉丝金属跑车在无限园林大道高速过弯，带速度线与自动驾驶/手动接管界面](https://raw.githubusercontent.com/josazar/skill-endless-scene/c612e3c540c8eb83db630adcb68363aee6510542/skills/endless-scene/examples/gt-endless-boulevard.jpg)

*图片来自作者仓库（MIT 许可，作者 Joseph Azar）：`examples/gt-endless-boulevard.jpg`。*

## 这是什么

[skill-endless-scene](https://github.com/josazar/skill-endless-scene) 不是一份可直接导入游戏引擎的赛车工程，而是一套面向 AI 编程代理（Claude Code、Codex、Gemini CLI 等）的 3D 技能包（`SKILL.md` + 7 个子技能 + Node 离线校验脚本）。

它的目标是把“无限行进 3D 镜头”做成一条可校验的流水线：车与镜头留在原地，世界按固定路段池在浓雾外循环回收；整车按三视图量出真实米数尺寸表，再用代码放样和离线体检生成约 140 个可单独编辑的部件，最终通过 Spline MCP 写入可编辑的 Spline 3D 场景。

## 原出处

- 原帖：[Joseph Azar（@parazar）在 X 上的发布帖](https://x.com/parazar/status/2127463406248534267)（2026-11-30，附 44.6 秒实机演示视频，展示自动巡航与 WASD 手动接管）
- 仓库：[josazar/skill-endless-scene](https://github.com/josazar/skill-endless-scene)（MIT 许可，2026-11-30 建仓，持续更新中；本文对应 commit `c612e3c`）
- 作者的演示：仓库 `skills/endless-scene/examples/` 中的三视图参考图、弯道渲染图、针织风格骑行图与黄昏悬崖马车图

| 三视图参考（尺寸表来源） | 悬崖公路马车与四足马（新增子技能） |
|---|---|
| ![](https://raw.githubusercontent.com/josazar/skill-endless-scene/c612e3c540c8eb83db630adcb68363aee6510542/skills/endless-scene/examples/gt-reference-sheet.jpg) | ![](https://raw.githubusercontent.com/josazar/skill-endless-scene/c612e3c540c8eb83db630adcb68363aee6510542/skills/endless-scene/examples/stagecoach-cliff-road.jpg) |

*图片均来自作者仓库（MIT 许可，作者 Joseph Azar）。*

## 它怎么做到的

仓库围绕一份共享的 `scene.json` 和 7 个子技能组织整条流程：

| 子技能 / 机制 | 做什么 | 作者标注的状态 |
|---|---|---|
| `road`（循环道路池） | 车与镜头不动，用固定数量的弯道路段（≥3 段）沿周期中心线在雾幕外无缝回收；雾距必须短于路段池前端，避免远处蹦出接缝 | Play 实机验证 |
| `vehicle`（尺寸表放样造车 / 拆件马车） | 先量三视图按真实米数写断面表，用单调三次插值（Fritsch-Carlson）连成不鼓包的车身（约 140 个可编辑网格、12 套材质、约 8.3 万顶点）；另附马车/推车拆件套件 | 棚拍跑车、马车上路已验证；跑车上动态路面标为 early |
| `animal`（四足动物步态） | 无头 Blender 脚本为静态四足模型绑 35 根骨骼（+Z 无滚转），运行时用 IK 把落地马蹄锁在世界坐标实现 0 滑步，随速度在走/小跑/疾驰间切换 | 绑骨与步态已验证；跑步机挂钩标为 early |
| `ride` / `horizon` / `sprites` / `speed-fx` | 跑步机式地形带、仅随朝向微转的弧形远景卡、2.5D 序列图裁片，以及速度线、近景顶点拉伸、镜头下压与胶片颗粒 | 方法来自已验证演示，通用脚本为离线校验状态 |

几条不绑死引擎的核心约束（均写在 `SKILL.md` 与 `references/layers.md`）：

- **视差分层公式**：按屏幕视距与焦距定量算出景物的表观移速（`focal_px · v / d`）与自身纵深像素差（`focal_px · travel · (1/d − 1/(d+D))`），纵深不到 ~2 px 的远景直接用纸片，近景（<15 m）必须放高频重复节奏（标线、路桩、阴影）才显快，且任何接触地面的建筑必须挂在移动路段上。
- **单一里程表（One clock）**：全场景只对速度表做一次积分得到累计行驶距离；路面滚动、车轮转速（`v / tyreRadius`）、速度线、镜头动作和四足步态全部读取这一个距离，不读系统墙钟，从而保证加速、刹车和定格抓帧完全同步。
- **抗 TAA 细节**：在自定义材质里移动顶点必须写入上一帧位置，否则时间抗锯齿会拖鬼影；胶片颗粒单元须 ≥2 px，否则 1 px 噪声会被 TAA 抹平大半对比度。

我的理解（超出作者原话的归纳）：

- **真正有杠杆的部分不是 3D 代码，而是“离线体检先于写入”的 AI 工作流**。让 AI 直接拼 3D 往往一跑就穿模或变形；作者把比例不鼓包、轮胎在 28° 转向角下不擦轮拱、雾距不超过循环池前端这些几何约束全部写成离线断言脚本，通不过就不往编辑器发命令，这相当于给 AI 装了一套自动质检门禁。

## 为什么值得看

*本条目为收藏记录，未在本地重跑完整 Spline 场景，以下判断基于作者仓库源码与公开材料。*

- **核心数学和工程纪律可直接迁移到 Godot / Blender / Unity**。虽然整套代码生成器强绑定 Spline 3D、Spline MCP 与 TSL 着色器文档，但三层视差预算、雾外路段池、单一距离时钟、尺寸表放样造车和无头 Blender 四足绑骨这些设计完全引擎无关。
- **对 AI 驱动 3D 内容生产很有参考价值**。它展示了怎么把踩过的坑沉淀成结构化规则表（`references/traps.md`）和可执行的离线校验脚本，而不是只堆一份长提示词。
- **值得注意的限制（来自作者文档与仓库现状）**：
  - 强绑定 Spline 生态，仓库内没有 Godot、Unity、Unreal 或原生 three.js 的导出工程，换引擎需要按其 JSON 规范和公式重写场景与材质层。
  - 仓库建于 2026-11-30，迭代极快但各模块成熟度不均：作者在 README 明确标注了只有 `road`、棚拍跑车、马车加马匹在 Play 预览里跑通，其余子技能和“跑车上动态路面”仍停留在离线脚本校验或 early 阶段。
  - 部分节点路径辅助脚本（如马车拆件构建脚本）使用了 `URL.pathname` 直接拼本地路径，若目录包含空格或非 ASCII 字符容易触发路径解码问题，克隆到纯英文无空格路径下更稳妥。
