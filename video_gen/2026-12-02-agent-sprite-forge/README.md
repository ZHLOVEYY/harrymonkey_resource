# 2026-12-02 · Agent Sprite Forge：单张母图生成整套真像素 2D 精灵与地图的多技能管线

**中文** | [English](README.en.md)

![hibit 平涂母图转 80 px 真像素与自学习 16 色调色板](https://raw.githubusercontent.com/0x0funky/agent-sprite-forge/539cdd6646ffd77355a2a2c9ce2fe78326561489/src/hibit/hibit-master-to-pixels.png)

*图片来自 0x0funky 的仓库（MIT）：左为平涂无描边母图，中为 80 px hibit 真像素成品（4× 展示），右为从源像素学习的 16 色色板与按角色主色相自动生成的 1 px 描边色。*

## 这是什么

Agent Sprite Forge 是一套面向 AI 编程助手（Claude Code 插件、Codex、Grok）的 2D 游戏美术多技能工作流（MIT 开源）。
它把「AI 生图 / 图生视频」与「确定性 Python 后期加工」拆开：AI 只负责画一张审核通过的角色母图和每个动作的一段图生视频毛坯，抠像、12 项数值质检、失败重拍、脚底对齐、循环接缝挑选、攻击节奏压缩、真像素量化和引擎打包全部由本地脚本完成。

## 原出处

- 仓库：[0x0funky/agent-sprite-forge](https://github.com/0x0funky/agent-sprite-forge)（MIT，作者 0x0funky，持续维护中）
- 中文介绍帖：[黑箱之外 @BeyondTheBoxCN 在 X 上的介绍](https://x.com/i/web/status/2127205973689311374)
- 作者的演示：仓库 README 内附完整实跑对比（Aria 6 动作套件、Pip 狐狸法师 `hibit` 一屏实机、`pixel-looks` 四角色战斗演示与 `docs/validation-2026-10-06.md` 实测记录）

| 假像素原图 vs 反推网格 1× 真像素（面部特写） | 旧抠像紫边 vs 0.4 软抠像（2× 局部） |
|---|---|
| ![](https://raw.githubusercontent.com/0x0funky/agent-sprite-forge/539cdd6646ffd77355a2a2c9ce2fe78326561489/src/pixel-looks/closeup.png) | ![](https://raw.githubusercontent.com/0x0funky/agent-sprite-forge/539cdd6646ffd77355a2a2c9ce2fe78326561489/src/validation/grok-old-vs-new-fringe-2x.png) |

*图片来自 0x0funky 的仓库（MIT）。左图对比 1254 px AI 假像素（2×）与 `pixel_look.py master` 输出的 33×55 真像素（40×）；右图对比同一段 Grok 视频第 81 帧在旧版二值抠像与 0.4 软抠像下的边缘溢色。*

## 它怎么做到的

### 1. 生图与图生视频采用什么（三层路由，不跑本地扩散模型）

仓库不带本地扩散模型，也不是 ComfyUI 工作流。所有图像与视频请求统一经由 `generate2dmedia/scripts/route_media.py` 按三层优先级路由，并写入项目本地 `.forge/ledger.jsonl` 账本：

| 优先级 | 路由类型 | 生图 / 改图 | 图生视频 | 触发条件 |
|---|---|---|---|---|
| 1 | 付费云端 API | OpenAI（默认 `gpt-image-2.5-sunburst`，原生透明底、16 参考图）、Google Gemini（3.1 Flash / 3 Pro，14 参考图）、xAI（`grok-imagine-image-2.0`，5 参考图）、BytePlus（Seedream 5.0，10 参考图）、fal.ai（仅参考编辑：Nano Banana 2/Pro、Seedream 5、GPT Image 2） | xAI（`grok-imagine-video-1.5`，480p/720p 支持锁尾帧）、BytePlus（Seedance 2.0/2.5，支持锁尾帧）、fal.ai（Kling v3、Veo 3.1、Luma Ray 3.2、MiniMax H3、Wan 3.0、Vidu Q3、LTX-2.5，均支持锁尾帧） | 环境变量或用户配置文件中存在对应 API Key |
| 2 | 本地已登录 CLI（走订阅配额，不耗 API Key） | 宿主自带工具 → Codex CLI（`codex exec` 原生 `image_gen`，8 参考图）→ Google Antigravity CLI（`agy`，8 参考图）→ Grok CLI（单次 `image_gen` / `image_edit`） | Grok CLI ACP 模式（`grok agent stdio`，6 秒或 10 秒，480p/720p，不支持锁尾帧） | 未配置 API Key，或所有云端账户配额不可用 |
| 3 | 纯代码绘图兜底（`codeart2d`） | PixelSpec 像素规格、便携 SVG、无缝自动瓦片 | 双骨骼 FK/IK 绑定动画、代码特效 `fx.v1` | 仅在用户明确要求代码绘制，或前两层返回无可用路由时启用 |

### 2. 五个协作 Skill 的具体流程

五个目录彼此通过相对路径联动，分工明确：

| Skill | 职责 | 关键产出 |
|---|---|---|
| `generate2dmedia` | 能力体检（`forge_doctor.py`）、三层媒体路由、花费账本与断点续拉 | 原始图 / 视频、哈希回执与账本记录 |
| `generate2dsprite` | 角色定妆母图（`master_still.py`）、特效/图标/道具精灵表、经典小像素锁格（`pixel_look.py`）、引擎导出 | `master.json`、注册帧、Godot `SpriteFrames` / `AnimatedSprite3D`、Aseprite JSON |
| `video2dsprite` | 单母图批量生成整套动作（`sprite_set.py`）：软抠像、12 项质检、自动重拍、切循环与重定时、四种终加工与打包 | 固定画布帧、`animation.json` 3.0、透明 WebM、打包透明 MP4 |
| `generate2dmap` | 分层手绘地图（纯地面 → 摆设参考 → 3×3 道具包）、瓦片、480×270 `hibit` 背景板、HD-2D 场景与寻路校验 | `map_bundle.v2`、可走动 HTML 预览、Tiled / Godot `TileMapLayer` / LDtk 导出 |
| `codeart2d` | 纯代码绘制的最后兜底，无生图模型依赖 | 精确调色板帧、接缝可证自动瓦片、代码特效运行时 |

角色全套动画的主链路为：**环境体检 → 角色母图三选一并单点修图定妆（锁定外貌复述词与角色身高框，紫/粉色角色避开品红改绿/蓝幕）→ 按动作配画布留白生成图生视频（待机/攻击在支持路由上锁首尾帧）→ 软抠像 + 12 项数值质检（面积、脚底漂移、脸部相似度、缩放、转身、触边、背景残留、多出杂物、动作幅度、收招姿态、OKLab 色偏、时长）+ 失败自动追加修正条款重拍最多 3 次 → 固定变换对齐 + 循环接缝挑选（`gait_loop.py`）或单次动作自动压速（`retime.py --auto-oneshot`，把慢动作攻击压回 0.7 秒并钉死命中顿帧）→ 风格终加工 → 拼图总览强制肉眼验收 → 引擎导出**。

### 3. 四种成片终加工路线

- **HD（默认）**：按母图静止帧锁定全身比例，预乘面积降采样，配合 OKLab 色度锁定抑制快速挥动时的服装变色闪烁。
- **Pixel（粗像素）**：4×4 聚类清晰缩图、全角色共享 ≤32 色调色板、选择性 1 px 描边、二值透明无抖动。
- **Hibit（80 px 高阶真像素）**：**刻意不让模型画像素**，母图只要求平涂 3 色阶无描边；后期从源像素 k-means++ 学习 16 色色板，用 8×8 子像素多数投票决定每个输出像素（绝不做颜色平均），叠加时间滞回防闪烁与按角色主色相自动生成的 1 px 描边。特效默认优先接外部开源库 [patch-gg/pixelfx](https://github.com/patch-gg/pixelfx)（MIT，本地 Node 渲染 16–91 帧），否则退回 2×2 图像精灵表像素化。
- **Pixel Looks（33×55 等经典 1× 小像素，按需开启）**：反过来把一张目标风格小像素图当视觉参考（不靠提示词写风格），再用 `pixel_look.py` 反推模型画出的不规则 15–30 px 方块网格并拉回真正 1× 像素（长宽比偏差超 4% 自动加倍低细节行保比例，OKLab 压到 48 色并规则闭合 1 px 描边）。画同组其他角色或侧面/背面时，把第一张母图固定在画布左半边当「实体标尺」同框生成，彻底避免 AI 像素尺寸与身高漂移。

我的理解（不是作者原话）：

- **真正解决痛点的不是生图技巧，而是确定性约束。** 0.4 版放弃了“让生图模型画整张角色精灵表再切格”的老路，转成“1 张锁定外貌的母图 + 每动作 1 段视频 + 数值门禁自动回炉”，把 AI 从不稳定的成品画家降级成了毛坯运动源。
- **把“主图放左边当尺子”做成代码协议非常聪明。** 仅靠文字要求“保持像素大小和身高一致”对扩散/生图模型几乎无效，但把母图和待画新角色塞进同一张 1536×1024 图里同框生成，再用脚本只提取右半边并对齐左半边的格子尺寸，是低成本解决多角色风格漂移的实用工程范式。

## 为什么值得看

- **两套真像素工程思路都很值得借鉴。** `hibit`（平涂原画 + 8×8 多数投票 + 时间滞回）适合 80 px 现代高阶像素风；`pixel-looks`（参考图反推网格 + 同框实体标尺 + 头部行锁定防脸部沸腾）适合 30–60 px 经典小像素，作者给出了量化前后对比（如 1254 px 假像素 88,410 色 → 33×55 真像素 48 色、0 半透明像素；软抠像把 145 帧紫边残留从 7,780 像素降到 0；攻击动作从 4.1 秒压回 0.7 秒）。
- **依赖轻量、MIT 开源。** 确定性后处理部分仅依赖 Python 3.10+、numpy、Pillow、scipy 和 ffmpeg 5.1+，不依赖 CUDA 或重型本地模型权重，便于拆出单个算法模块（软抠像、多数投票像素化、攻击重定时）复用到自己的 2D / HD-2D 管线。
- **要注意的地方（以下均来自作者仓库记录，未在本地实跑）：**
  - **云端付费 API 未做真实实调**：`skills/generate2dmedia/references/capabilities.json` 明确注明作者没有 API Key，5 家付费云端接口的请求体均按官方文档编写；README 里的实跑展示实际都靠本地登录的 Codex CLI + Grok CLI 完成。
  - **跨平台与引擎导入尚未真机验证**：`docs/known-limitations.md` 说明开发与所有实测都在 Windows 11 上完成，macOS / Linux 尚未跑过测试；Godot 4（`SpriteFrames` / `AnimatedSprite3D` / `TileMapLayer`）、Aseprite、LDtk 的导出仅通过了脚本级解析回环校验，**尚未在对应编辑器里实际打开验证**（部分 Godot 属性名据文档说明是凭记忆写入）。
  - **数值质检不能替代肉眼审图**：作者自身测试表明，数值门禁能拦住紫边、缩放和漂移，但看不出武器变样、脸部被遮挡或乱入文字，因此管线强制保留了人工/多模态看拼图验收环节；同时 `hibit` 与软抠像阈值主要在有限实拍片段（如 Ryo、Pip、Aria）上标定，换画风或特殊配色时仍需按 `known-limitations.md` 调参。
