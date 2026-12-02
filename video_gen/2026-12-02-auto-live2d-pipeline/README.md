# 2026-12-02 · 单图自动转 2.5D Live2D 流程复现与独立 Skill

**中文** | [English](README.en.md)

![单图自动转 2.5D Live2D 流程复现与独立 Skill](media/demo.gif)

完整视频：[media/demo.mp4](media/demo.mp4)

## 这是什么

给一张静态角色立绘（演示用 DeepSeek 鲸鱼娘），通过 AI 分层 + 原位表情补画 + 局部轮廓切分与内延防露缝 + 本地 WebGL2 网格变形与阻尼弹簧 + 中文配音共振峰对口型，直接跑出可实时呼吸、眨眼、转头、摇尾巴、张嘴说话的 2.5D Live2D 舞台，并将整套可复用流程与 10 个实测坑点打包成独立 Skill（由国模 GLM 5.4 编写实现）。

## 核心思路（一句话）

把手工制作 Live2D 最耗时的三件事拆开：AI 负责把画面分层和原地补画闭眼/闭嘴贴片，几何对齐与轮廓内延负责拼回不露缝，程序端用细分网格 + 240 Hz 阻尼弹簧 + 音频 LPC 共振峰驱动实时动态。

## 原出处

- 原作者：[@pengx17](https://x.com/i/web/status/2127683521192103954)
- 原版演示与技术说明：[live2d-workflow.pages.dev](https://live2d-workflow.pages.dev/)（原版核心自动绑骨引擎 `PSD2Live` 未开源，本条目为基于其思路重写的开源 2.5D 网页舞台与可复用 Skill）

## 附带工具与实现组成

| 内容 | 文件 |
|---|---|
| 独立可复用 Agent Skill（不绑定特定客户端，可直接放入任意支持 SKILL.md 的目录使用） | [skill/illustration-to-live2d/SKILL.md](skill/illustration-to-live2d/SKILL.md) |
| 10 个实测踩坑与解法（脸部轮廓鼓包、脖子平切缝、左肩/手臂遮挡缝、Q 版与高挑立绘拆层差异、缩放不一、眨眼撞张嘴等） | [skill/illustration-to-live2d/references/pitfalls.md](skill/illustration-to-live2d/references/pitfalls.md) |
| 多方式分层对齐、内延防露缝补边、SIFT/ECC 差值蒙版表情贴片提取 | [skill/illustration-to-live2d/scripts/assemble_layers.py](skill/illustration-to-live2d/scripts/assemble_layers.py) |
| 零依赖 ML 的语音 LPC 共振峰提取器（WAV → A/I/U/E/O 权重时间轴） | [skill/illustration-to-live2d/scripts/visemes.py](skill/illustration-to-live2d/scripts/visemes.py) |
| WebGL2 2.5D 网格变形与呆毛/后发/鱼鳍耳/尾巴阻尼弹簧舞台模板 | [skill/illustration-to-live2d/templates/stage.js](skill/illustration-to-live2d/templates/stage.js) |
| 逐帧确定性录屏脚本（`window.renderAt(t)`，音画零漂移） | [skill/illustration-to-live2d/scripts/capture.mjs](skill/illustration-to-live2d/scripts/capture.mjs) |

## 实测踩坑速览

完整说明见 [pitfalls.md](skill/illustration-to-live2d/references/pitfalls.md)，最容易翻车的几点：

1. **Q 版粗描边 vs 高挑立绘拆层差异**：通用 AI 拆层在高挑立绘上能拆出 10–12 个解剖部件，但在粗黑描边的 Q 版图上常把人物整体留成 1 层、只弹出饰品（去背景二次拆层也只剥离饰品并补全底层）；需要用「AI 背景与饰品 + 局部轮廓切分头/身/后发/尾巴」混合方案。
2. **每层返回缩放比例各不相同（0.25x–1.0x）**：不是原画 1:1 裁切，纯平移模板匹配会直接错位，必须用 SIFT 相似变换 + 限定窗口多尺度掩码 SSD。
3. **脸部平滑肤色层放大鼓包**：只按肤色内部匹配会让平滑脸层放大近四成、在脸颊右下方鼓出一大块；改用下颌轮廓边缘对齐（或直接保留 1:1 头部轮廓）即可消除。
4. **脖子平切边与左肩/手臂接缝**：独立切出的脖子顶部贴死下巴线、抬头就露缝；手臂叠在衣带上方会在肩部露出多边形切角。解法是把脖子/衣领背面向上延展 30–40 px 藏到下巴后，头轴绑定到移动中的躯干顶部；不需要大幅摆臂时保持躯干和手臂为连续网格。
5. **闭眼贴片串到嘴部 & 眨眼撞张嘴像打哈欠**：左右眼必须用两个独立 ROI 做差值蒙版并适当外扩防止漏蓝边；眨眼时间点从音频 `silencedetect` 句间停顿里取，绝不在大张嘴时闭眼。

## 怎么跑

```bash
# 1. 从配音 WAV 提取 60 fps 的 A/I/U/E/O 共振峰口型曲线
python3 skill/illustration-to-live2d/scripts/visemes.py voice.wav visemes.json 60

# 2. 对齐拆层并切出零接缝表情贴片（需 pillow numpy scipy opencv-python-headless）
python3 skill/illustration-to-live2d/scripts/assemble_layers.py \
  orig.png face_crop.png expr_closed.png layers_dir/ out_bundle/

# 3. 启动静态服务后逐帧录制 WebGL2 舞台（需 playwright-core）
node skill/illustration-to-live2d/scripts/capture.mjs \
  "<local_stage_url>" 31.6 out_capture 1920x1080
```

## 限制

- 属于 2.5D 分层变形与贴片切换，不是真 3D，大角度侧转仍会露馅；
- 仅使用一张闭眼/闭嘴表情图配合缩放模拟多口型，精细特写对话仍需补更多独立口型贴片；
- 不含摄像头实时面部追踪，也不导出 Live2D Cubism `.cmo3` 或 VTube Studio 私有工程格式。
