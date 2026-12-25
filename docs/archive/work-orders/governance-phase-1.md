# 《骰境登峰》治理 Phase 1 验收记录

2026-12-24 · [Stage 0 审计与分阶段计划](governance-stage-0.md) · [基线、命令与逐局摘要](../../work-orders/reference/governance-stage-0/verification.md) · [工单索引](../../godot-migration.md)

**Phase 1 的 A–D 本机验收全部通过。** D1–D9 已采纳推荐方案，本阶段落实了 D1 和 D7 中的清理与修复。产品基线为 `4c7248e`，含审计文档的起点为 `fb6a71f`。代码、素材和测试候选为 `a3dadb5`。本文、工单状态、索引和两张取证截图随后单独提交。后续进度见[Phase 2 验收记录](governance-phase-2.md)。

| 复核项 | 改动前 | Phase 1 |
|---|---:|---:|
| 产品脚本 / 测试脚本 | 143 / 76 | 142 / 76 |
| 主题常量 / 仅声明的主题常量 | 154 / 25 | 129 / 0 |
| `.uid` / `.import` | 224 / 187 | 223 / 182，全部配对，405 个标识无重复 |
| 单元 / 完整检查 | 8,946 / 14,836 | 8,946 / 14,840，均为 0 失败、0 运行错误、0 孤立节点 |
| 架构检查 | 152 个文件，0 违规 | 151 个文件，0 违规 |
| 首战桌面回放 | 3 个模式均失败 | 普通、静音、双倍速均通过 |
| 战斗和图标 / 地图卷轴和奖励 | 53/55、25/27 | 51/51、27/27 |
| 全部游戏 PNG | 84/162 | 修正后 162/162，清理后 158/158 |
| 客户端 / Windows 房间服 / Linux 房间服逻辑资源 | 338 / 58 / 58 | 332 / 57 / 57 |

**协议 6 和内容指纹保持不变。** 源码、模拟报告和实装 PCK 读取结果均为 `f9786e7309ee8f596062f7b8e41a17a83ad999141722b47f10f2e7a2f8b3a7b9`。两份游戏 JSON、场景、自动加载、着色器、联机裁剪、启动器和部署配置未改动。

## 提交与回退

按提交划分回退单元。完整回退按下表逆序进行。路径前缀 `S/`、`T/`、`A/` 分别代表 `godot/scripts/`、`godot/tests/`、`godot/assets/`。

| 提交 | 涉及文件及边界 |
|---|---|
| `eb7947c` | `T/integration/run_presentation_smoke.gd`。只改首战与恢复时的精确检查。回退会恢复 WO36 前的过期期望。 |
| `2175801` | `S/shared/rules/handlers.gd`。删除未调用的 `reject_effects`，保留实际拒绝路径、注册表和校验。 |
| `7934795` | `S/client/ui/art/ui_theme.gd`。只移除 25 个无引用常量和失去内容的标题。 |
| `c615da4` | `docs/guides/game-rules.md`、`docs/work-orders/` 下的 `wo15.5-improvements.md`、`wo33-new-battle-scrolls.md`、`wo34-treasure-mimic.md`。修正手牌可见性、示例性质、历史命令、扩池统计与 WO28 链接。 |
| `5a6c856` | `S/shared/rules/map.gd`、`types.gd`、`types.gd.uid`。将五处成员判断移回唯一调用方，回退时三份文件一起恢复。 |
| `23c23b2` | `scripts/art/{pixelize_asset,pixel_specs,test_pixelize_asset}.py`、`.gitignore`、`godot/README.md`、`S/client/ui/art/pixel_sprites.gd`、`T/ui/{test_art_integrity,test_forge_ui}.gd`、下表六张 PNG 及原 `A/rewards/steady_advance.svg` 和 `.import`。图集、索引、校验和源文件一起回退。 |
| `a3dadb5` | `A/icons/scroll_{attack,defense,heal,utility}.png` 及各自 `.import`、上述三个 Python 文件和 `godot/README.md`。回退时同步恢复原稿第二行的导出行为。 |

本阶段的 34 个实施文件可用 `git diff --name-status fb6a71f..a3dadb5` 列出。工单只校正评审基数，WO33 仍待明确 SR 铭刻基础价，WO34 的宝箱怪仍待确认。当前 60 种卷轴、53 种可抽，若后续实施 WO33 则为 67 种、60 种可抽。

### D1 精确期望

旧代码在三个模式均停在首战总览。WO36 扩池后，种子 108 的前后两张候选改变，第二张仍为急救绷带。两处检查共用同一函数，首次展示和从行囊返回后都核对通知与界面完整顺序。

| 位置 | 旧期望 | 新期望 |
|---|---|---|
| 第 1 张 | 破阵战鼓 `breachDrum` | 寒霜钉 `frostNail` |
| 第 2 张 | 急救绷带 `firstAidBandage` | 保持不变 |
| 第 3 张 | 绊索 `tripwire` | 落穴陷阱 `pitfallTrap` |

原种子、旅行者短靴、+25 金币、暂藏与恢复、选中第二张、只增加一张牌、金币不重复发放、交接、地道和混音检查全部保留。另用独立观察入口等待三张牌显示完成，预览后返回并核对待办没有变化。

[![种子 108 首战三张候选卷轴](../../work-orders/reference/governance-phase-1/seed-108-choices.png)](../../work-orders/reference/governance-phase-1/seed-108-choices.png)

### 代码与引用核对

基线扫描 686 个代码、场景、数据、工具及元数据文件，并核对动态常量、资源路径与 UID。以下每个名字原来都只出现一次。

| 位置 | 删除的常量 |
|---|---|
| 面板 | `BRAND_FRAME`、`STATUS_FRAME`、`BOARD_FRAME`、`DOCK_FRAME` |
| 名册和手记 | `ROSTER_ACTIVE_BG`、`ROSTER_IDLE_BG`、`ROSTER_ACTIVE_STATUS`、`ROSTER_IDLE_STATUS`、`ROSTER_STATS`、`PARCHMENT_TITLE` |
| 地格和首领 | `TILE_TEXT`、`TILE_TEXT_HOVER`、`TILE_OCCUPIED_BORDER`、`BOSS_BG`、`BOSS_HOVER_BG`、`BOSS_BORDER`、`BOSS_HOVER_BORDER`、`BOSS_TEXT` |
| 大厅 | `LOBBY_FIRE_OUTER`、`LOBBY_FIRE_CORE`、`LOBBY_FIRE_SPARK`、`LOBBY_FIRE_WARM`、`LOBBY_LOCAL_BG`、`LOBBY_LOCAL_HOVER`、`LOBBY_LOCAL_BADGE_BG` |

`types.gd` 只封装 `kind in combat_types`。保持洗牌、计数、提前退出和抽取调用的原顺序，选定地格后复用一次布尔值。对 1–1,024 和 0、−1、4,294,967,295、815621826、1829526068 共 1,029 个种子，各跑默认重试次数及强制备用路径。仅在独立探针内把复制出来的地图配置的 `shuffleAttempts` 设为 0。逐例对比 96 格地图、30 格类型池和抽取后的 RNG 游标，2,058 行完全一致。首次导入发现数组取值无法自动推断布尔类型，已给 `is_battle` 显式标注 `bool`，重新从干净副本验证。

保留通用山景和五张牌的缺图回退、词条旧关键词入口、白胡子铁匠和雪地旅商。现行卷轴角标使用剑、盾、心、骰子、卷轴和骷髅。图标目录的动态入口仅生成 `eq_`、`affix_`、`status_` 三种前缀，金锤另有显式引用。四张旧分类图标合计 2,655 字节，清理前在无这四张图和 SVG 的副本先跑完整回归和客户端导出。切图反例用不同颜色标记两行，验证原 4×2 坐标和四个装备槽位不变。

### D7 像素修正

| 文件 | 修正和保持的行为 |
|---|---|
| `A/icons/affix_cunning.png` | 保留 16×16 和四边 1 px 留白，外轮廓使用统一墨色 `#0D0914`。 |
| `A/icons/forged.png` | 在 12×12 图标内给金锤留出 1 px，保留原生及两倍取图。 |
| `A/map/landmarks/forge.png` | 22×20 画布调整到 24×24，底部留 1 px。可见轮廓仍占 20×20，棋盘上为 40×40，绘制底线仍为格内 y=37。 |
| `A/rewards/items.png` | 4 列 5 行，每格 48×48。前 16 格的 RGBA 像素完全一致。第 16、17 格四边至少留 2 px。第 18 格放入原 SVG 的「步步为营」，可见像素一致。第 19 格保持全透明。 |
| `A/shop/lucky_spear.png`、`A/shop/soft_armor.png` | 半透明像素分别由 133、546 降至 0。两件均为 32×32，可见包围盒和保留像素的 RGB 不变。 |

[按用途校验的规格](../../../scripts/art/pixel_specs.py)区分同名文件，未登记路径会报错。正式目录缺图、错画布、半透明、边距和描边错误、错位、重复格、空格和保留格被占用均有检查。新增 [10 组工具测试](../../../scripts/art/test_pixelize_asset.py)。原版源码、候选源码和候选 Windows PCK 分别加载 60 张卷轴及 6 类角标、88 件装备、8 个词条和 19 个领奖图标，核对缓存、可见像素、商人和未知防御牌回退。候选源码与 PCK 完全一致。原版与候选之间的图像差异限于上表。

[![960×540 铁匠铺与金锤图标](../../work-orders/reference/governance-phase-1/forge.png)](../../work-orders/reference/governance-phase-1/forge.png)

## 验证记录

Windows x64、PowerShell 7.7.0、Godot `4.7.2.stable.steam.ed1daf0bf` 与匹配的导出模板、Python 3.12.7、Pillow 10.4.0。使用本机已安装的 4.7.2，与[频道工具版本](../../../launcher/tools/install-godot.ps1)一致。Stage 0 使用 4.8，因此在当前设备重建了未修改的基线。导入、预检、回放和导出使用独立副本。

部分长测先在待提交副本启动，随后与 `a3dadb5` 的干净导入逐文件核对。除说明文档和系统换行外，实际游戏、测试、导入元数据一致。4.7.2 重新导入时会改写部分纹理参数，并将邀请码字形 PNG 标为由字体资源处理。基线与候选的 182 份保留导入描述经同版本导入后一致。工作区没有提交任何编辑器自动改写。

| 组别 | 实际执行与结果 |
|---|---|
| A · 基础 | 独立导入、单元和完整入口均通过。新增的 4 项完整检查覆盖金锤、领奖图集布局、「步步为营」索引和地标底线。完整入口包含单元。 |
| B · 本机 | 棋盘 363 项，本机调试 114 项，事件回环 16 组，商栈回环 4 组。基线和候选各跑 12 局，每局冠军、回合、操作、换手与[原表](../../work-orders/reference/governance-stage-0/verification.md#本机双人)一致。每轮 38,247 次操作、3,304 次换手，胜局为 3 比 9。 |
| B · 多人 | 房主 404 项，6 局 25,811 次请求，接受 25,665 次，拒绝 146 次。超时 27 个阶段、1,813 个样本，推进 816 次、保持 997 次。普通与截图模式的完整检查各 14,840、14,844 项。 |
| B · 真实回环 | 源码验证 5 客户端、2 房间、房主和来客双进程。交易断线 30,050 ms，托管 30,119 ms，回座通过。2、3、4 席分别接受 3,694、3,922、6,279 次操作。每手的状态与各席视图校验均通过，三局全员完赛并释放房间。 |
| C · 导出隔离 | Debug、Release、带调试脚本的测试 Release 共 5 组通过。各组核验 5 个着色器，4 组 Release 各阻止 14 项调试调用。 |
| C · 包回环 | 三端包均核对复制清单、PCK 逻辑资源和压缩包 SHA-256，清单无异常。Windows 客户端包连接 Windows 房间服，双进程、交易断线 30,049 ms、托管 30,063 ms 和回座通过。服务只监听本机回环地址。 |
| D · 界面 | 960×540、1280×720、1920×1080 三档初始窗口各跑 session、map、shop、battle，12 组全部通过，每档分别为 1,219、1,813、1,367、1,528 项。另跑铁匠铺每档 50 项，实测逻辑画布依次为 960×540、1280×720、960×540。F11 全屏为 2880×1800，逻辑画布为 960×600，退出后恢复。 |
| D · 演出 | 首战普通、静音和 2× 各保存 29 帧。窗口检查及出牌 117 项、巨型首领 361 项、战利品 341 项、战斗操作 137 项、手牌 134 项、商店 790 项、地图事件 676 项全部通过。原入口合计 420 张 PNG，附加观察图单列。 |

**多人轨迹。** 同环境重建的基线、候选普通模式和候选截图模式三者的 6 份 JSONL 逐字节一致，逐份匹配 [Stage 0 的 SHA-256](../../work-orders/reference/governance-stage-0/verification.md#多人整局)。三份 `simulation.json` 的原始 SHA-256 均为 `d96cf43b999535ae6e3ac07fd0efe9ee6c7d4bdee8d3a3693357df7b154b6ce7`。仅在内存中将报告的引擎版本字符串换为 Stage 0 的 4.8 后，报告摘要也与旧记录相同，未改动原文件。

**画面对照。** 7 组固定帧率专项共 333 帧。使用原基线、仅替换六张 PNG 的旧代码副本和最终候选三方对比。247 帧完全相同，84 帧差异可由换图复现。另两帧分别为 `scroll-casts/target.png` 的房间码区域和 `shops/camp-hurt-960x540.png` 的治疗按钮。独立控制悬停和移开后，两个状态各自的新旧截图逐字节一致。实时演出受帧时机影响，单独检查触发与关键帧。文中两张截图来自额外观察入口。

**包内变化。** 三端都减少 `types.gd`，客户端另减少四张分类图和一张 SVG。主场景、自动加载、数据及证书摘要与本机重建基线一致。房间服无客户端、美术、音频或着色器。

## 复测与后续

完整命令按[复测附录 A–D](../../work-orders/reference/governance-stage-0/verification.md#复测命令)执行。Windows 图形版引擎通过附录中的等待函数启动，记录独立日志并检查退出码、错误行和成功标记。三档界面分别使用[窗口循环](../../work-orders/reference/governance-stage-0/verification.md#三档初始窗口与附加观察)。以下命令从仓库根目录执行。

```powershell
git diff --check fb6a71f..a3dadb5
git diff --name-status fb6a71f..a3dadb5
python -B scripts/art/pixelize_asset.py check godot/assets/battle godot/assets/icons
python -B scripts/art/pixelize_asset.py check godot/assets/map godot/assets/scrolls godot/assets/rewards
python -B scripts/art/pixelize_asset.py check godot/assets
python -B scripts/art/pixelize_asset.py check
python -B -m unittest discover -s scripts/art -v
```

临时目录 `builds/checks/gov1-1224/` 及其中的运行日志、轨迹、导出物和完整回放图已清理。两张关键帧和本记录保留在文档中。游戏桌面使用 Dummy 音频驱动，未做人耳试听。Linux 只完成导出和包清单检查。未在 Godot 4.8 上复跑，未做真实跨机公网测试、签名、发布或部署。

[Phase 2 解耦](governance-phase-2.md)已接续处理主题与玩家识别色，并核对不同调用方的回退色。目录文案、交互改版、音效与视觉升级仍分别留在后续阶段。
