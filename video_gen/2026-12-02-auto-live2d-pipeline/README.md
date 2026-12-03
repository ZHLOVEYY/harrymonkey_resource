# 2026-12-02 · 单图自动转 2.5D Live2D 流程复现与独立 Skill

**中文** | [English](README.en.md)

![单图自动转 2.5D Live2D 流程复现与独立 Skill](media/demo.gif)

完整视频：[media/demo.mp4](media/demo.mp4)

## 这是什么

给一张静态角色立绘（演示用 DeepSeek 鲸鱼娘，368×654 的小图），按 Live2D 的部件清单让 AI 一次拆出 16 层（背景 + 尾巴、双腿、后发、裙摆、围裙、身体、双臂、脖子、一张没五官的蛋脸、眼睛、鱼鳍耳朵、前发、头饰），再叠上闭眼 / 闭嘴 / 张嘴三张表情贴片，程序端用细分网格、240 Hz 阻尼弹簧和配音共振峰驱动，直接跑出会呼吸、眨眼、转头、摇尾巴、对着中文配音张嘴的 2.5D Live2D 舞台。整套流程和 14 个实测踩坑打包成独立 Skill（由国模 GLM 5.4 编写实现）。

## 核心思路（一句话）

把 Live2D 手工最耗时的三件事交给三样东西：拆层模型按清单拆部件并补全被挡住的部分，同机位表情补画给出闭眼闭嘴贴片，本地脚本负责对位、藏缝和实时驱动。

## 原出处

- 原作者：[@pengx17](https://x.com/i/web/status/2127683521192103954)
- 原版演示与技术说明：[live2d-workflow.pages.dev](https://live2d-workflow.pages.dev/)（原版核心自动绑骨引擎 `PSD2Live` 未开源，本条目为基于其思路重写的 2.5D 网页舞台与可复用 Skill）

## 附带工具与实现组成

| 内容 | 文件 |
|---|---|
| 独立可复用 Agent Skill（不绑定特定客户端，可放入任意支持 SKILL.md 的目录） | [skill/illustration-to-live2d/SKILL.md](skill/illustration-to-live2d/SKILL.md) |
| 14 个实测踩坑与解法（部件清单、400 报错、无纹理部件对位、连层与重画、脖子缝、肩缝、眨眼撞张嘴等） | [skill/illustration-to-live2d/references/pitfalls.md](skill/illustration-to-live2d/references/pitfalls.md) |
| 白底 / 超大图预处理：软阈值去白底、限长边、合成灰棚底画布 | [skill/illustration-to-live2d/scripts/make_studio_bg.py](skill/illustration-to-live2d/scripts/make_studio_bg.py) |
| 配置驱动的分层对位：SIFT 相似变换、描边贴边、蛋脸肤色覆盖 + 下颌吸附、掩码 SSD、连层切分、背板下延 | [skill/illustration-to-live2d/scripts/register_layers.py](skill/illustration-to-live2d/scripts/register_layers.py) |
| 表情贴片切取：表情图静态区配准 → 差值蒙版 → 左右眼独立 ROI + 嘴部 ROI；张嘴从原图抠 | [skill/illustration-to-live2d/scripts/cut_patches.py](skill/illustration-to-live2d/scripts/cut_patches.py) |
| 零依赖 ML 的语音 LPC 共振峰提取器（WAV → A/I/U/E/O 权重时间轴） | [skill/illustration-to-live2d/scripts/visemes.py](skill/illustration-to-live2d/scripts/visemes.py) |
| WebGL2 2.5D 舞台模板：头身颈混合、后发 / 呆毛 / 鱼鳍耳 / 尾巴 / 裙摆弹簧、带标签的部件爆炸图、骨架叠加 | [skill/illustration-to-live2d/templates/stage.js](skill/illustration-to-live2d/templates/stage.js) |
| 逐帧确定性录屏（`window.renderAt(t)`，音画零漂移）与一键串联脚本 | [skill/illustration-to-live2d/scripts/capture.mjs](skill/illustration-to-live2d/scripts/capture.mjs) · [run_example.sh](skill/illustration-to-live2d/scripts/run_example.sh) |
| 演示角色的两份配置（部件顺序、搜索窗口、缩放范围、ROI） | [skill/illustration-to-live2d/examples/](skill/illustration-to-live2d/examples/) |

拆层、表情补画、超分和配音四次模型调用在 MiniMax Design 上完成；对位与切贴片的全部数值都在配置文件里。

## 实测踩坑速览

完整说明见 [pitfalls.md](skill/illustration-to-live2d/references/pitfalls.md)，最容易翻车的几点：

1. **拆层必须给部件清单**：不给提示词同一个模型只回「背景 + 整个人」两层；给了「后发，尾巴，双腿，裙摆，围裙，身体，左手臂，右手臂，脖子，脸，眼睛，嘴巴，前发，头饰，鱼鳍耳朵」这样的清单，一次回 16 层，其中「脸」是一张完整的无五官蛋脸。
2. **HTTP 400 是图的问题**：长边超过约 2500 px 或纯白背景都会被拒；先缩到 2204 以内、合成到灰棚底画布再送。
3. **每层缩放各不相同（0.22x–1.0x），没纹理的部件还要换对位方法**：有花纹的用 SIFT 相似变换；脖子、耳朵这类只有描边的贴 Sobel 边缘；蛋脸按「肤色落在椭圆内、头发和衣领落在外、下缘吸附下颌线」。只按肤色内部匹配会让脸放大近四成、在脸颊鼓出一大块。
4. **连层和重画**：两只鱼鳍耳朵连在一层里且左边被画大，要按连通域切开分别对位；嘴巴层被重画成别的颜色，张嘴贴片改为从原图和蛋脸的差值里抠。
5. **藏缝与眨眼**：脖子独立成层、放在身体后面并重复内部行向下延伸，舞台里再从头到衣领做头身混合，转头才不露平切缝；眨眼只放在配音停顿里，句尾仍在发声时不能眨。

## 怎么跑

```bash
# 0. 白底 / 超大图先处理成灰棚底画布（长边 ≤ 2204，2:3）
python3 skill/illustration-to-live2d/scripts/make_studio_bg.py character.png character_studio.png

# 1. 拆层模型的输出与同机位闭眼闭嘴表情图就位后，按部件类型对位回画布
#    （需 numpy opencv-python-headless；配置格式见 examples/assemble.json）
python3 skill/illustration-to-live2d/scripts/register_layers.py assemble.json

# 2. 切出闭眼 / 闭嘴 / 张嘴三张贴片（配置见 examples/patches.json）
python3 skill/illustration-to-live2d/scripts/cut_patches.py patches.json

# 3. 配音 → 60 fps 的 A/I/U/E/O 共振峰口型曲线
python3 skill/illustration-to-live2d/scripts/visemes.py voice.wav visemes.json 60

# 4. 逐帧录制 WebGL2 舞台并混音（需 playwright-core + ffmpeg）
STAGE_PORT=<空闲端口> skill/illustration-to-live2d/scripts/run_example.sh full
```

## 限制

- 属于 2.5D 分层变形与贴片切换，不是真 3D，大角度侧转仍会露馅；
- 五个元音共用一张张嘴贴片做缩放变形，精细特写对话仍需补两三张独立口型；
- 不含摄像头实时面部追踪，也不导出 Live2D Cubism `.cmo3` 或 VTube Studio 私有工程格式；
- 粗黑描边的 Q 版立绘在实测中拆不开，正常比例的立绘才适用。
