# 2026-12-04 · Forma：给 AI 用的 Rust 硬表面建模内核

**中文** | [English](README.en.md)

![Forma 自带的四视图预览](https://raw.githubusercontent.com/wrong-nebula/forma/91b530c3827dd2c85edc5704e29312062acdf361/assets/readme_quad_views.png)

*图片来自作者仓库（GPL-3.0-or-later）：Forma 自带的四视图预览渲染。*

## 这是什么

一个纯 Rust 的无头 3D 建模引擎，给 AI 代理用。AI 写一段形状指令（基本体、布尔切割、倒角、细分、放样、扫掠、螺纹），它算出封闭不漏水的网格，导出 GLB / STEP / 3MF / STL / OBJ，也能出四视图预览图和 SVG 工程图。命令行、MCP 服务、npm（WASM）三种用法都有，原生二进制约 1.7 MB，WASM 约 0.8 MB。

它不是 Blender 的替代品：骨骼、蒙皮、形状键、动画重定向、贴图烘焙、无头 PBR 渲染都不在核心里。

## 原出处

- 仓库：[wrong-nebula/forma](https://github.com/wrong-nebula/forma)（GPL-3.0-or-later，2026-12-02 创建，v0.4.5）
- 作者的说明：仓库 README、`ROADMAP.md`、`CONTRIBUTING.md`
- 作者的演示：README 里的四视图预览图、12 模型基准图，以及 `bench/results/` 下的结果文件
- 快速试：`npx -y forma-3d eval --strict --out part.glb --render part.png script.forma`（作者 README 的 quickstart）

![作者的 12 模型基准](https://raw.githubusercontent.com/wrong-nebula/forma/91b530c3827dd2c85edc5704e29312062acdf361/assets/readme_benchmarks.png)

*图片来自作者仓库（GPL-3.0-or-later）：12 个模型上 Forma 与 Blender 的对比，数字为作者自报。*

## 它怎么做到的

| 部分 | 做什么 |
|---|---|
| 网格内核 | 布尔（多孔批处理）、倒角、抽壳、带折痕的 Catmull-Clark 细分、体素重网格、QEM 减面、放样、扫掠、螺纹 |
| Forma-Pipe 语言 | `名字 = 基本体 \| 操作 \| 操作`；语义选择器（竖直边、上沿、锐边…）、关系放置（`on` / `align`）、`clearance()` / `section()` 查询、事务回滚、GBNF 语法 |
| 零 GPU 输出 | 四视图预览 PNG、SVG 工程图、GLB / STEP / 3MF / STL / OBJ，以及通过 Blender 命令行桥接导出的 `.blend` |
| 分发 | 原生 CLI / MCP 约 1.7 MB，npm WASM 约 0.8 MB；4 个 MCP 工具的 schema 共 900 token |

我的理解（不是作者原话）：

- **快的来源是进程启动。** 作者报的是冷启动加导出 15.3 ms，无头 Blender 1,306.8 ms（8 模型套件）。一次 agent 试错循环里，进程启动是主要成本，Forma 把它压到了几毫秒。
- **封闭流形是默认要求。** `--strict` 下写错不会得到破面，而是报错并回滚，所以试错不会攒下一堆坏网格。
- **语言刻意做得很短。** 作者说语言参考约 485 token、4 个 MCP 工具共 900 token，目的是让模型少写。

## 为什么值得看

- **硬表面零件的"试形状"环节快两个数量级。** 改一版外形不用再等一次无头 Blender 启动。
- **语义选择器比顶点索引更适合 AI。** 说"竖直边倒角"而不是"第 12、17、23 号边"，模型不容易选错。
- **3D 打印方向有专门的外挂。** 18 个打印机档案、9 项 DFM 检查、铰链扫掠间隙检查。

限制：

- **角色那条线一步都接不上。** 骨骼、蒙皮、形状键、动画重定向、贴图烘焙、无头 PBR 渲染都写在作者的"核心范围之外"，计划做成单独的外挂，仓库里现在没有。
- **路是单行的。** 导出只有位置、法线、UV；读入也只读这三样加材质，绑好骨的模型进不去它。
- **左右对称的模型上省不了多少。** 镜像操作会把原件一起并进去（没有"镜像复制"），每个对称零件要写一个宏再实例化两次；材质不能按名字复用（只写材质名会得到默认灰材质）；球体固定 512 面，做不了低多边形。这三条是实际用起来才暴露的，作者文档没写。
- **跑分都是作者自报。** 仓库附带的结果文件只覆盖 4 个模型，按代码 token 复算约 2 倍；README 的 3.49 倍是 12 个模型的 API 完成 token 总和。
- **GPL-3.0-or-later。** 当命令行工具用没问题，别链接进闭源游戏。
- **可用性目前不太行。** 只适合硬表面零件的快速试形，建模、绑骨、动画、美术效果里的任何一步它都替代不了。
