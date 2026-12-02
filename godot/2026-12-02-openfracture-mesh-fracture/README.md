# 2026-12-02 · Godot 4.7 运行时非 Voronoi 平面切割破碎

**中文** | [English](README.en.md)

![Godot 4.7 运行时非 Voronoi 平面切割破碎](media/demo.gif)

完整视频：[media/demo.mp4](media/demo.mp4)

## 这是什么

运行时随机平面切割的 3D 网格破碎。三个完全一样的陶罐依次被铁球砸碎，每次碎出完全不同的 16–24 块实心碎片，断面自动露出浅色内芯材质，零外部插件。

## 核心思路

不用 Voronoi 泰森多边形。过模型包围盒中心随机选平面，把穿过的三角形一分为二，收集切口边并用 2D 三角剖分封实截面（贴上内芯材质），再把两半塞回队列循环切到目标块数，最后每块生成凸包碰撞体和刚体。

## 原出处

- 算法参考：Daniel Greenheck 的 [OpenFracture](https://github.com/dgreenheck/OpenFracture)（MIT，Unity C# 包）
- 原帖演示：[@vidar_0208](https://x.com/vidar_0208/status/2127115817988849830)
- 本目录为 Godot 4.7 纯 GDScript 独立实现，不包含原 Unity 代码。

## 实现组成

| 部分 | 文件 |
|---|---|
| 随机平面二分切割、切口边缝合与 `Geometry2D.triangulate_polygon` 封口、双表面内芯材质 | `project/mesh_fracturer.gd` |
| 360 面封闭外向法线陶罐生成 | `project/pot_builder.gd` |
| 三陶罐依次受击破碎演示、物理冲击力与实时耗时 HUD | `project/main.gd`、`project/main.tscn` |

## 怎么跑

用 Godot 4.7 打开 `project/project.godot` 直接运行主场景，或命令行：

```bash
godot --path project
```

## 限制

- 输入网格必须是完全封闭、不自相交且法线朝外的单表面模型。
- 切面过每块包围盒中心，碎片大小均匀，不会在受击点局部集中破碎。
- 主线程同步切割，耗时随面数与目标块数上升；高面数道具建议预碎裂或分帧切割。
- 未包含非凸空心模型的悬空碎片连通性拆分。
