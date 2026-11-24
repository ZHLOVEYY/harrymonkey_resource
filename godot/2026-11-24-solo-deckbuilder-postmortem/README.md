# 2026-11-24 · Worlds Upon The Wind：独立开发者的发售复盘与开源工程

**中文** | [English](README.en.md)

![Worlds Upon The Wind 游戏画面](https://raw.githubusercontent.com/max99x/wutw-public/ea0fb2396e040fd39ff54558b8073417e196df60/screenshot.png)

*游戏画面，来自作者仓库（CC0）。*

## 这是什么

Max Shawabkeh 一个人用 Godot 4.7 做了 18 个月的卡牌游戏《Worlds Upon The Wind》，2026-07-23 上 Steam，定价 $10。
发售后四个月，他在 Reddit 贴出了完整的销售复盘，每一笔都带 Steam 后台截图；9 月又把整个游戏以 CC0 开源。
这是一份少见的、带原始账单的独立游戏发售记录，外加一个上过线的商业 Godot 工程。

## 原出处

- 原帖：[Worlds Upon The Wind: Deckbuilder Post Mortem and Sales Report](https://www.reddit.com/r/IndieDev/comments/1y3yap1/worlds_upon_the_wind_deckbuilder_post_mortem_and/)（Reddit r/IndieDev，2026-11-23）
- 仓库：[max99x/wutw-public](https://github.com/max99x/wutw-public)（CC0-1.0，只读镜像，随 Steam 版本更新；音频除外）
- Steam 页面：[Worlds Upon The Wind](https://store.steampowered.com/app/3640430/Worlds_Upon_The_Wind/)
- 作者的演示：原帖里的六张 Steamworks 后台截图（销量、愿望单、日销量、试玩版、游玩时长），以及他在评论区对愿望单转化率的补充
- 日历规则：[Steam Personal Calendar](https://partner.steamgames.com/doc/marketing/visibility/personalcalendar)、[Release Dates](https://partner.steamgames.com/doc/store/release_dates)

## 账本（作者的数字）

| 项目 | 数值 |
|---|---|
| 投入 | 每周约 60 小时，18 个月 |
| 发售四个月销量 | 5,977 份 |
| 流水 / 净收入 | $54,894 / $47,875 |
| 退货 | 163 份（2.8%） |
| 好评 | 98% |
| 营销花费 | 约 $15k，作者算下来时薪约 $5 |

| 渠道 | 花费 | 结果 |
|---|---|---|
| Reddit 广告（2026-04 到 08） | $10k 出头 | 发布时约 8k 愿望单，其中 7k 来自广告；美国区约 $1.10 一个 |
| 营销公司 | 约 $2.5k | 基本没影响 |
| 主播赞助 | 约 $3k | 约几百份，没回本 |
| 约 10 个 Steam 活动 | 未提 | 基本为零 |
| Summer Next Fest | 免费 | 约 450 个愿望单 |
| 把发售日改成确切日期 | 免费 | 进了 Steam 发售日历，每天多约 300 个愿望单 |

## 它是怎么做到的

我的理解（不是作者原话）：

- **发售日是最便宜的流量位。** 商店页一直写着「2026 年第三季度」，发售前一周才改成确切日期，一改完就进了 Steam 的发售日历。官方文档写明：商店页要公开可见并写明确切日期，提前 3 周可上首页，提前 60 天可上日历专页；离发售不到两周时延期超过 24 小时会被移出。
- **买的愿望单不好转化。** 作者在评论区补充：总转化率 11.3%，Steam 给的平均值是 15%，发布月加的愿望单转化率比之前高 10 倍。也就是说真正买单的主要是发售那一周到商店页的人。
- **广告费没有直接赚回来（估算）。** 按作者截图读数，愿望单带来的购买总共约 2,600 份，广告买来的 7k 愿望单最乐观对应约 790 份、到手约 $4,400，低于 $10k 出头的广告费；按上面的转化差距倒推只有一百来份。这是从图上读数算的，不是作者的结论，广告对发售周曝光的间接作用也无法从这份数据里看出。
- **流水不等于到手。** 流水含增值税和捆绑包，Steam 抽约 30%，再减营销费，剩下约 $18.5k，摊到约 4,700 小时。

## 开源工程里有什么

| 部分 | 内容 |
|---|---|
| 内容数据 | 卡牌、遗物、事件、成就各是一个 Resource（.tres），共 3,003 个；脚本 860 个；场景 534 个；着色器 93 个 |
| 地图生成 | 一个 C++ GDExtension：高度图 → 每个生物群系一张距离场 → 贴图 → 摆放精灵 → 用 MultiMeshInstance2D 一次渲染；编译时开严格浮点，保证同种子同地图 |
| 全局状态 | 13 个 autoload 单例，`utils/save_game.gd` 是存档和游戏状态的唯一来源 |
| 打包 | Godot headless 导出脚本、steamcmd 上传脚本，以及把 git commit 打进导出包的 addon |
| 美术 | 100 多年前的公有领域浮世绘木版画，`art_src/` 里有 PSD 源文件 |

打开方式：装 Godot 4.7，克隆仓库，在项目管理器里导入 `wutw/project.godot`，等导入完成后重开，按 F5 运行。

## 为什么值得看

- **账是真的。** 大多数发售复盘只有结果，这份每个渠道的花费和带回的愿望单、销量都对得上，可以照着排自己的优先级。
- **结论能直接用。** 发售日早填成确切日期；小预算只押一个能衡量的渠道；营销公司报价时如果谈到水军和刷量，直接走开。
- **一个上过线的 Godot 4.7 参考工程。** README 里还留了几句诚实的备注，比如 quests 是「最糙的部分」，自带的后台资源加载器在 4.7 里「非常不稳」，所以他写了预加载系统。
- **要注意的地方（看作者材料得出的，没有运行过）：** 只是一款 $10 的 2D 卡牌、只有英语、广告投的是美国区，数字不能直接套到别的游戏或别的地区；仓库约 3.2 GB，没有音频，Wwise 的集成代码在运行时不工作；日语词典和字体用的是 CC-BY-SA、OFL 等许可，不等于 CC0；打包脚本的路径是写死的 Windows 路径。
- **对不上的两处：** 作者说发布时约 8k 愿望单，截图在发售跳升前读数约 6k；作者说试玩版玩家多 20%，两张截图的独立玩家是 7,105 和 5,090。
