# Godot 项目进度与迁移记录

[在办工单](#后续工单) · [已完成工单](#已完成工单) · [归档目录](archive/README.md#已完成的工单)

[游戏规则](guides/game-rules.md) · [内容扩展](guides/content-extension.md) · [构建与部署](guides/server-and-deploy.md) · [运行与测试](../godot/README.md#内容同步与测试) · [设计资料](archive/README.md#设计资料)

**2026-12-15 已完成[工程整理阶段 5](project-structure-refactor.md#阶段-5-验收记录)。** 工具按用途分组，单元测试可以独立运行。[在办工单](#后续工单)继续留在 `work-orders/`，已完成的工单和早期设计资料移至 `archive/`。

**2026-12-15 已完成[主场景拆分阶段 4](project-structure-refactor.md#阶段-4-验收记录)。** [main.gd](../godot/scripts/client/main.gd) 保留装配、房间生命周期、屏幕切换与逐帧演出。窗口、音频、弹层和输入交给 [app/](../godot/scripts/client/app/) 协调，场景节点路径不变。

**2026-12-15 已完成[目录重构阶段 3](project-structure-refactor.md#阶段-3-验收记录)。** 客户端界面按功能分组，演出时序和音频独立存放，五个 Shader 已移至 [shaders/](../godot/shaders/)。详见[目录与测试说明](../godot/README.md#内容同步与测试)。

**2026-12-15 已完成[目录重构阶段 2](project-structure-refactor.md#阶段-2-验收记录)。** 共用逻辑、客户端与房间服已分别移入 `scripts/shared/`、`scripts/client/` 和 `scripts/server/`。构建按目录选择脚本，场景入口、协议和公网部署保持不变。参见[项目目录](guides/game-rules.md#24-godot-项目目录)。

**2026-12-14 已完成 [WO24](archive/work-orders/wo24-archive-web-and-pure-godot.md)。** 客户端、独立房间服和规则回归统一使用 Godot。旧网页原型已停止维护，保存在 [Code-World-Web](https://github.com/Rys1amNXxx/Code-World-Web)。历史工单里的双引擎对照与旧工程路径按当时基线留存，当前操作以 [Godot 测试说明](../godot/README.md#内容同步与测试)为准。

本机双人默认随机开局，局中和终局都可以重开。两席各通过 6 场完整主场景回放，均能重开并投出下一手。[WO14 本机双人和棋盘操作](archive/work-orders/wo14-local-game.md)　公网联机已切换到 [Godot 独立房间服](guides/server-and-deploy.md)，Windows 测试包使用五位房间码。Steam 好友局暂缓。

## 后续工单

| 工单 | 状态 | 当前进展 | 下一步 |
|---|---|---|---|
| [WO15.5 · 游戏改进](work-orders/wo15.5-improvements.md) | 待试听验收 | [棋盘布局](work-orders/wo15.5-improvements.md#第一步验收)、[演出倍速](work-orders/wo15.5-improvements.md#第二步验收)、[战斗界面](work-orders/wo15.5-improvements.md#第三步验收)和[首领战场](work-orders/wo15.5-improvements.md#第四步验收)已验收。配乐、篝火声和[三批音效](work-orders/wo15.5-audio-plan.md#现有声音怎么用)已接入。 | 按[试听表](work-orders/wo15.5-audio-plan.md#试听验收)复核循环、倍速、动作同步和混音。 |
| [WO16 · Steam 好友联机](work-orders/wo16-steam-multiplayer.md) | 暂缓 | 独立房主与断线回座已通过[本地模拟](work-orders/wo16-steam-multiplayer.md#本地模拟验收)。 | 恢复后接入好友邀请、身份验证和传输，验证双机整局、3–4 人房间及暗牌保护。 |
| [WO17 · 桌面导出与发行](work-orders/wo17-desktop-release.md) | 待验收 | Windows x64 联机测试包已通过[公网开局验证](guides/server-and-deploy.md)。 | 在干净系统用发行包复验离线启动、设置、日志和完整对局。Steam 好友局随 WO16 复验。 |
| [WO21 · 卷轴与装备扩池](work-orders/wo21-pool-depth.md) | 部分完成 | [新增 5 件 N 和 7 件 R 装备](work-orders/wo21-pool-depth.md#低级装备扩池)，区分 6 件旧装备，已复测商栈同款率和单件战斗表现。 | 评审只有一种候选的高稀有度货位及防守、反击卷轴。 |
| [WO22 · 丰富地图格子功能](work-orders/wo22-map-tiles.md) | 部分完成 | 泉水和金钱雨可主动掷骰。每层一座铁匠铺，可强化、铭刻装备。山腰商栈已有独立店主和场景。 | 讨论其余格子的用途，试玩时记录加工花费与首次购买钥匙的回合。 |
| [WO23 · 地图与战斗出牌演出](work-orders/wo23-scroll-cast.md) | 第二步完成 | [通用亮牌](work-orders/wo23-scroll-cast.md#实机验收)、指定玩家的指向、分类与稀有度光纹和连打上限已接入，见[三连打](work-orders/reference/governance-phase-6/batch.png)。 | [第三步单卡专属演出](work-orders/wo23-scroll-cast.md#第三步--单卡专属演出)待评估。 |
| [WO29 · 鞋具效果调整](work-orders/wo29-boots-rework.md) | 部分完成 | 逆风长靴、猎踪靴已实施，士兵行军靴保留原效果。 | 恢复后继续处理[士兵行军靴](work-orders/wo29-boots-rework.md#32-士兵行军靴)的额外移动。 |
| [WO38 · PvE 胜利场景插画](work-orders/wo38-victory-scenery.md) | 暂缓 | 保留方案 A 的山脚、山腰和峰顶场景设计。当前使用[方案 B 的居中布局](work-orders/reference/wo37/elite-960x540.png)。 | 恢复后先用山脚构图稿对照两行和四行奖励。 |
| [WO39 · 像素界面质感重构与去模板化](work-orders/wo39-ui-craft-redesign.md) | 阶段 1～5 已实现，视觉细节待收尾 | 方案 A 统一像素图集 `ui_kit.png`（[旅者手账](work-orders/reference/wo39/after-traveler-dossier.png)、[首领图鉴](work-orders/reference/wo39/after-boss-bestiary.png)、[结束回合与地图](work-orders/reference/wo39/after-map-hud.png)、[交易台](work-orders/reference/wo39/after-trade.png)、[赌场转盘](work-orders/reference/wo39/after-casino-wheel.png)）。交易误触、霜牙半血刻度和残血显示已修复。[档案属性区](work-orders/wo39-ui-craft-redesign.md#档案属性区复测)改用无内框排版和六边形面数标记，18,354 项完整回归通过。 | [视觉待办](work-orders/wo39-ui-craft-redesign.md#待打磨的视觉细节)及真人试玩反馈。[WPF 启动器](../launcher/src/Window.xaml)留待 WO17 发行前另评。 |
| [WO41 · 现有怪物新增特性](work-orders/wo41-existing-monster-traits.md) | 待实施 | 史莱姆「分裂」与荆背野猪「针刺后背」的触发次数、伤害来源与同归于尽口径已确认。 | 按[已确认口径](work-orders/wo41-existing-monster-traits.md#6-已确认口径记录)补齐战斗时点、数据与回归测试。 |
| [WO43 · 沉浸式经营场景重构](work-orders/wo43-immersive-shops.md) | 阶段 1～3 已完成 | [三地商栈](work-orders/reference/wo43/markets-demo.mp4)已能直接选购。新[雪岭铁匠铺](work-orders/wo43-immersive-shops.md#阶段-3-铁匠铺)支持挂架换件、强化、选材铭刻与点铁匠回收。[23 秒实机](work-orders/reference/wo43/forge-demo.mp4) | [阶段 4](work-orders/wo43-immersive-shops.md#阶段-4-旅商补给) 旅商补给。 |
| [WO44 · 全局分辨率与像素缩放](work-orders/wo44-resolution-and-scaling.md) | 已实施，跨 DPI 复测待补 | 固定 960×540 构图，默认等比居中，可选[整数倍缩放](work-orders/reference/wo44/integer-scaling.png)。[实机对照](work-orders/wo44-resolution-and-scaling.md#实机结果)覆盖 40 组画面，Windows 导出包通过双屏 125% 缩放和全屏验证。 | 补测 100%、150% 及不同 DPI 显示器之间的切换。 |

## 当前架构

Windows 客户端用 WSS 连接 Linux 上的 [Godot 房间服](../godot/scripts/server/server_main.gd)。[房间目录](../godot/scripts/server/room_registry.gd)按邀请码管理连接与回座。[RoomHost](../godot/scripts/server/room_host.gd)检查座位、局号、请求号和动作，调用 Godot 规则引擎，按席位发送 [RoomView](../godot/scripts/shared/net/room_protocol.gd)。随机种子和完整状态留在服务器。建房者负责开始和重开，房主掉线时服务器继续运行。

「本机双人」在 Godot 进程中生成地图、结算动作和分发座位视图，无需房间服或 Steam。大厅只创建两席，自动切换到当前需要操作的人。联机建房人数设置不影响本机。底层保留 2–4 席能力，供多人联机和规则回放使用。[本机入口](../godot/scripts/client/net/game_client.gd) · [本机房主](../godot/scripts/client/session/local_host.gd) · [本机规则](../godot/scripts/shared/rules/engine.gd)

每次行动的 `lastEvents` 决定投骰、移动、伤害和旁白的播放顺序。随包的 `content_catalog.json` 提供公开资料，`rules_data.json` 提供本机和房间服的结算参数。两份数据直接在 [godot/data](../godot/data/) 维护。[数据检查](../godot/tests/unit/test_data_integrity.gd)核对目录、卡池、处理器和资源。[内容扩展指南](guides/content-extension.md) · [事件播放控制器](../godot/scripts/client/playback/playback_controller.gd)

## Steam 好友局的目标架构

[Godot 多人房主](../godot/scripts/server/room_host.gd)已在单机模拟中完成 2、3、4 席各两局。已验证原身份回座、请求去重、按席位发包和 30 秒超时结算。Steam 平台接入暂缓，当前没有新增大厅入口。[WO16 模拟验收](work-orders/wo16-steam-multiplayer.md#本地模拟验收)

玩家在 Steam 大厅邀请好友并绑定座位。来客发送 `GameAction`，房主的 Godot 进程保存完整对局、验证动作、掷骰和结算，再将按座位裁剪的结果分别发回。暗牌和秘密报价的可见性由房主处理。本地双席和好友局共用这套规则，桌面发行包可独立结算。[Steam 好友大厅](https://partner.steamgames.com/doc/features/multiplayer/matchmaking) · [Steam 网络传输](https://partner.steamgames.com/doc/features/multiplayer/networking) · [座位裁剪参考](../godot/scripts/shared/rules/multiplayer.gd)

## 里程碑与验收

| 里程碑 | 状态 | 已验证的能力或待验收项 |
|---|---|---|
| M1 / M1.5 联机棋盘 | 已实现 | 建房、入座、三阶段棋盘、投骰和交接回合。双客户端 WebSocket 测试覆盖同房开局、移动事件和暗牌裁剪。 |
| M2a–M2c 演出与战斗 | 已实现 | 事件去重与跳过、PvE/PvP 选牌、攻守骰和生命变化、战利品确认与战败代价。 |
| M3a–M3c 阶段交互 | 已实现 | 包括交易、商店、赌场、首领、成长、五类地图事件和终局。测试逐阶段检查底栏操作或弹层，另有卷轴参数、资源详情及决策恢复用例。 |
| 公网独立房间服 | 已上线 | 2–4 席、版本握手、五位房间码、重连、30 秒超时。Windows 测试包和 Linux 服务端已通过公网双进程开局。[运维和实测](guides/server-and-deploy.md) |
| 本机调试 | 已实现 | 编辑器和开发版在本机双人中支持 F3 调试。独立房间和发行版不开放状态编辑。 |
| WO10 · Godot 本机规则 | M1–M3 已通过 | 2、3、4 席各 16 局，逐步核对授权、结算、行动者和各席视图，涵盖胜利、房主重开与新局第一手。[M1](archive/work-orders/wo10-m1.md) · [M2](archive/work-orders/wo10-m2.md) · [M3](archive/work-orders/wo10-m3.md) |
| Steam 好友联机 | 待接入 | 用两台客户端完成好友邀请、房主结算、来客操作与断线回座，验证秘密信息按席位交付。 |
| M4 发行 | 部分完成 | Windows x64 测试包已可分发，待完成干净系统、音频、设置和正式渠道验收。 |

2026-12-14 主场景、数据和规则回归通过 6,772 项检查，无运行错误或孤立节点。[多人模拟](../scripts/verify/check-multiplayer.ps1)跑通 6 局、25 个阶段的 1,607 个超时样本。[独立房间服检查](../scripts/verify/check-room.ps1)覆盖真实连接、双进程开局和超时接管。[导出检查](../scripts/verify/check-export-isolation.ps1)验证了开发版与发行版的调试隔离。

## 已完成工单

- **[WO42 · 新增八种敌人](archive/work-orders/wo42-new-enemies.md)**。两批共增加 4 种漫游怪和 4 种精英。[怪物图鉴](guides/monster-bestiary.md)已收录 30 种敌人，含[飞龙骑兵与龙骑士](guides/monster-bestiary.md#飞龙骑兵与龙骑士)的两阶段规则。

- **[WO40 · 新增怪物立绘](archive/work-orders/wo40-new-enemy-portraits.md)**。9 张新图已接入战斗和敌情，含龙骑士的第二阶段形态。[31 张立绘对照](work-orders/reference/wo40/lineup.png)已通过像素校验。

- **[结构优化与规范治理](archive/work-orders/governance-stage-0.md)**。[Phase 1 清理与像素修复](archive/work-orders/governance-phase-1.md)、[Phase 2 职责解耦](archive/work-orders/governance-phase-2.md)、[Phase 3 文案与双端联机](archive/work-orders/governance-phase-3.md)、[Phase 4 界面与交互](archive/work-orders/governance-phase-4.md)、[Phase 5 音频与六段拟音](archive/work-orders/governance-phase-5.md)及[Phase 6 骰子与演出](archive/work-orders/governance-phase-6.md)均通过本机自动验收。六段拟音的实际听感按 [WO15.5 试听表](work-orders/wo15.5-audio-plan.md#试听验收)核对。

- **[WO37 · PvE 战后卷轴三选一](archive/work-orders/wo37-pve-scroll-rewards.md)**。已接入[战利品总览](work-orders/reference/wo37/elite-960x540.png)、[三选一](work-orders/reference/wo37/selected-960x540.png)、独立装备掉落和高品质保底。[首轮模拟](archive/work-orders/wo37-pve-scroll-rewards.md#首轮模拟数据)可供试玩时对照选牌耗时、满手整理和卖牌收入。

- **[WO36 · 八张卷轴与 PvE 撤退](archive/work-orders/wo36-new-utility-scrolls.md)**。新增两张药剂、蛮力投掷、[四种地图陷阱](work-orders/reference/wo36/traps.png)、[鬼牌](work-orders/reference/wo36/collector.png)和[主动撤退](work-orders/reference/wo36/retreat.png)。[试玩观察](archive/work-orders/wo36-new-utility-scrolls.md#6-模拟与试玩观察)关注陷阱辨识、虚弱处理与撤退时机。

- **[WO35 · 王者之戒](archive/work-orders/wo35-kings-ring.md)**。每段按最终攻击骰判定，[全部高点](work-orders/reference/wo35/high.png)无视防御总值，[任一低点](work-orders/reference/wo35/low.png)不造成伤害。[试玩观察](archive/work-orders/wo35-kings-ring.md#5-试玩观察)关注精准卷轴与多颗 D6 的组合及空槽自动穿戴。

- **[WO34 · 宝箱怪伏击](archive/work-orders/wo34-treasure-mimic.md)**。三地每次开箱独立判定 8% [伏击](work-orders/reference/wo34/battle.png)，击败后获得 150 基础金币、1 张 SR 卷轴和幸运披风。[怪物图鉴](guides/monster-bestiary.md#特殊遭遇)已收录宝箱怪。试玩时观察山脚撤退率与重复开箱收益。

- **[WO33 · 六张战斗卷轴与朗基努斯之枪](archive/work-orders/wo33-new-battle-scrolls.md)**。新增四张攻击牌、一张防守牌、一张通用牌和 SR 武器，支持 SR 卷轴铭刻。试玩时观察空槽打法、舍身斩代价和[预言战报](work-orders/reference/wo33/journal.png)的可读性。

- **[WO32 · 武器与防具调整](archive/work-orders/wo32-equipment-rework.md)**。新增幸运之枪和柔软铠甲，重做疾风之刃、沉重壁垒、符匠刻刀和藤编背心。蛞蝓杀手暂缓。

- **[WO31 · 鬼切强化与进化](archive/work-orders/wo31-oni-evolution.md)**。鬼切从 N 级起逐次强化升档，第三次进化为 PR 级「里·鬼切」。已验证攻击结算、装备流转、进化演出和联机回放。

- **[WO30 · 怪物数值调整](archive/work-orders/wo30-monster-tuning.md)**。愤怒的熊提高生命和攻击，石像守卫新增岩甲，诡异肉块按自身攻击次数膨胀。新增 SR 词条「狡黠的」。详见[怪物图鉴](guides/monster-bestiary.md)。

- **[WO28 · 宝箱奖励调整](archive/work-orders/wo28-treasure-rewards.md)**。每次开箱必得奖励，新增 2% 概率的 300 金币大奖。已验证赐福加成、重复开箱降档、联机领奖与回座。详见[宝箱格](guides/game-rules.md#53-宝箱格)。

- **[WO27 · 新地图事件](archive/work-orders/wo27-bandit-raid-event.md)**。山贼入侵、古祠赌局、卷轴收藏家和湖中女神均已接入，本机与联机回归通过。

- **[WO25 · 新增卡牌](archive/work-orders/wo25-new-cards.md)**。首批 2 张赐福、4 件装备和[临时牌角标](work-orders/reference/wo25/combat.png)已通过自动验收。试玩时记录留牌与换装选择，重点观察幸运披风搭配石之戒指。

- **[WO24 · Web 独立归档与仓库纯化](archive/work-orders/wo24-archive-web-and-pure-godot.md)**。原型已独立归档。主仓已清理前端、旧房间服和对照工具，后续规则扩展只需维护 Godot 工程。

- **[WO20 · 分层战利品与沿途商栈](archive/work-orders/wo20-stage-rewards.md)**。山腰和峰顶提高金币与物品品质，山脚、山腰分别绕场 1、2 圈。已在原卡池完成[同种子对照](archive/work-orders/wo20-stage-rewards.md#5-固定卡池对照)。扩池和复测由 [WO21](work-orders/wo21-pool-depth.md) 跟进。

- **WO19 · 沿途商栈与旅商补给。** 三个地区分别有独立店主和店铺，篝火旅商可连续补给。货架可预览付款后余额、查看同槽装备和打开背包。[实机验收](archive/work-orders/wo19-shop-ui.md) · [商栈](work-orders/reference/wo19/foothill-960x540.png) · [旅商](work-orders/reference/wo19/camp-960x540.png)

- **WO18 · 地图事件界面重构。** 21 种地图事件均有独立像素插画。普通事件分行显示得失，选择时可以预览属性变化，领奖仍使用大卡面。已验证本机双人、2–4 人本机房间服和 Windows 临时导出包。[工单与实机验收](archive/work-orders/wo18-map-event-ui.md) · [插画总览](work-orders/reference/wo18/event-gallery.png) · [调和](work-orders/reference/wo18/harmony-choice-960x540.png)

- **WO15 · 本机开发调试。** 支持两席切换、52 种卷轴、按空槽补装、调整生命和全图 96 格定位。Windows Release 与 WebSocket 两种联机模式均已通过隔离检查，Steam 实机复核随 WO16 执行。[工单与验收记录](archive/work-orders/wo15-local-debug.md) · [导出检查](work-orders/reference/wo15/windows-export.json)

- **WO14 · 本机双人和棋盘操作。** 本机重开由房主连接提交，其余操作仍由当前待办席位提交。已验证两席获胜重开、暗牌交接和三地棋盘操作。[工单与验收记录](archive/work-orders/wo14-local-game.md) · [本机菜单](work-orders/reference/wo14/menu-960x540.png) · [默认总览](work-orders/reference/wo14/overview-960x540.png)

- **WO13 · 地图界面优化（七个阶段已完成）。** 三地各有独立场景和守关门，玩家分坐四角，棋盘中央用于掷骰、查看路线或确认所在位置。52 种卷轴在地图、背包、战斗和领奖时共用各自的卡面。领奖时地图压暗，装备与赐福可并排比较。双客户端重连、本机首战和联机回放已验证。[工单与验收记录](archive/work-orders/wo13-map-ui-polish.md) · [四人局动图](work-orders/reference/wo13/reward-turn.png) · [卷轴图鉴](work-orders/reference/wo13/scroll-gallery.png)

- **WO12 · 正式像素美术（已实现）。** 4 位旅者、3 张区域背景、11 种普通怪、7 种精英和 3 位首领已接入。战斗按两倍像素显示，档案和敌情页展示原图。8 个词条、2 个状态、4 类装备和 4 类卷轴有专属图标。[工单与验收记录](archive/work-orders/wo12-pixel-art-assets.md) · [全部敌人比例尺](work-orders/reference/wo12/stage3-all-enemies.png) · [普通怪实战](work-orders/reference/wo12/stage3-live.png) · [图标对照](work-orders/reference/wo12/stage4-icons.png)

- **WO11 · 战斗画面精修（已实现）。** 攻击方前移并亮起脚下金圈，双方在换轮时小跳交接。对决数字对应左右角色，箭头指向防守方。战场按事件展示多骰、生命变化和出牌，支持敌情查看与战斗倍速。[工单与验收记录](archive/work-orders/wo11-battle-screen-polish.md)

- **WO10 · 房主本机规则引擎。** 已完成席位授权、视图裁剪、地图事件、商店、赌场、卷轴、装备、相遇、交易、PvE、PvP 与首领终局。[WO10 工单](archive/work-orders/wo10-godot-rules-engine.md) · [整局核验](archive/work-orders/wo10-m3.md)

- **WO9 · 棋盘移动。** 棋子逐格行进，落点提示结束后进入遭遇或事件。种子 108 和 175 分别验证了遇敌和隧道传送。[工单与验收记录](archive/work-orders/wo9-board-movement.md)

- **WO8 · 史莱姆战斗样板（已实现）。** 种子 108 的桌面对局覆盖先攻、攻守骰、命中、防住、末击与领奖，有声和静音分别回放。[工单与验收记录](archive/work-orders/wo8-slime-combat.md)
