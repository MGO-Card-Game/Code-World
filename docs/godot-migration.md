# Godot 渐进迁移路线

**截至 2026-12-12，Godot 已能离线玩到终局。本机同屏固定 2 人，联机支持 2–4 人。** 本机规则已覆盖 25 个阶段、33 种动作和 114 个规则处理器。48 局与 TypeScript 的双遍对照全部通过。[WO10 整局核验](work-orders/wo10-m3.md)

本机双人默认随机开局，局中和终局都可以重开。两席各通过 6 场完整主场景回放，均能重开并投出下一手。[WO14 本机双人和棋盘操作](work-orders/wo14-local-game.md)　公网联机已切换到 [Godot 独立房间服](godot-server.md)，Windows 测试包使用五位房间码。Steam 好友局暂缓。

## 后续工单

| 工单 | 待交付内容 | 关键验收 |
|---|---|---|
| [WO15.5 · 游戏改进](work-orders/wo15.5-improvements.md) | 已完成[棋盘与玩家布局](work-orders/wo15.5-improvements.md#第一步验收)、[全局演出倍速](work-orders/wo15.5-improvements.md#第二步验收)、[战斗界面与文案](work-orders/wo15.5-improvements.md#第三步验收)和[霜牙巨兽、峰顶巨龙的专属战场](work-orders/wo15.5-improvements.md#第四步验收)。 | 第 10 项已接入[大厅音乐、独立篝火声、三张地图和战斗配乐](work-orders/wo15.5-audio-plan.md)。峰顶两版顺序循环。首领战用《撼山》，其余战斗用《狭路相逢》，每场随机选一版。 |
| [WO16 · Steam 好友联机](work-orders/wo16-steam-multiplayer.md) | 好友邀请、身份验证、网络传输与实机回座。独立房主已通过本地模拟。 | 关闭 Node 房间服后完成双机整局，补测 3、4 人房间及秘密信息保护。 |
| [WO17 · 桌面导出与发行](work-orders/wo17-desktop-release.md) | 已有 Windows 联机测试包，待补齐干净环境、设置与日志、正式发行验收 | 干净环境离线启动，按实际发行包复验完整对局与好友联机。 |
| [WO24 · Web 独立归档与仓库纯化](work-orders/wo24-archive-web-and-pure-godot.md) | 阶段一已完成（已归档至 [Code-World-Web](https://github.com/Rys1amNXxx/Code-World-Web)），待执行阶段二至四：补齐纯 Godot 数据校验并移除主仓 Web/Node 残留。 | 新建归档仓已通过独立克隆复测；主仓完成纯化后需验证零 Node 依赖且全量 Godot 回归、房间服和导出检查通过。 |
| [WO20 · 分层战利品与商栈](work-orders/wo20-stage-rewards.md) | 待实施。提高山腰和峰顶的战斗金币、掉落品质与沿途商栈品质。 | 分层核对金币、稀有度和购买力，与 WO21 分开对照。 |
| [WO21 · 卷轴与装备扩池](work-orders/wo21-pool-depth.md) | 待设计。优先补足只有一种候选的高稀有度货位，增加防守和反击选择。 | 核对常规池、同档重复率和不同装备搭配的实际取舍。 |
| [WO22 · 丰富地图格子功能](work-orders/wo22-map-tiles.md) | 待讨论。保留改造现有格子和新增格子类型两种方向，用途、数量与分层安排待定。 | 方案确定后核对地图生成、落点结算、对局节奏与联机表现。 |
| [WO23 · 地图与战斗出牌演出](work-orders/wo23-scroll-cast.md) | 通用亮牌已完成，后续做分类特效和单卡专属演出。 | [实机验收](work-orders/wo23-scroll-cast.md#实机验收)覆盖地图、背包、攻防连打、提前击败和首领战。 |

## 当前架构

Windows 客户端用 WSS 连接 Linux 上的 [Godot 房间服](../godot/scripts/server/server_main.gd)。[房间目录](../godot/scripts/server/room_registry.gd)按邀请码管理连接与回座。[RoomHost](../godot/scripts/host/room_host.gd)检查座位、局号、请求号和动作，调用 Godot 规则引擎，按席位发送 [RoomView](../godot/scripts/net/room_protocol.gd)。随机种子和完整状态留在服务器。建房者负责开始和重开，房主掉线时服务器继续运行。

「本机双人」在 Godot 进程中生成地图、结算动作和分发座位视图，无需 Node 或 Steam。大厅只创建两席，自动切换到当前需要操作的人。联机建房人数设置不影响本机。底层保留 2–4 席能力，供多人联机和规则回放使用。[本机入口](../godot/scripts/net/game_client.gd) · [本机房主](../godot/scripts/host/local_host.gd) · [本机规则](../godot/scripts/rules/engine.gd)

每次行动的 `lastEvents` 决定投骰、移动、伤害和旁白的播放顺序。随包的 `content_catalog.json` 提供公开资料，`rules_data.json` 提供本机和房间服的结算参数。两者均由 TypeScript 导出。当前保留 Web 源码用于内容同步、规则对照、本地兼容测试和回滚。客户端和独立服在构建、运行时均不需要 Node。[事件播放控制器](../godot/scripts/anim/playback_controller.gd) · [内容导出](../scripts/export-godot-catalog.ts) · [规则导出](../scripts/export-godot-rules.ts)

## Steam 好友局的目标架构

[Godot 多人房主](../godot/scripts/host/room_host.gd)已在单机模拟中完成 2、3、4 席各两局。已验证原身份回座、请求去重、按席位发包和 30 秒超时结算。Steam 平台接入暂缓，当前没有新增大厅入口。[WO16 模拟验收](work-orders/wo16-steam-multiplayer.md#本地模拟验收)

玩家在 Steam 大厅邀请好友并绑定座位。来客发送 `GameAction`，房主的 Godot 进程保存完整对局、验证动作、掷骰和结算，再将按座位裁剪的结果分别发回。暗牌和秘密报价的可见性由房主处理。本地双席和好友局共用这套规则，桌面发行包可独立结算。保留的 TypeScript 引擎用于本地运行 Web 版，并为 Godot 移植提供可复现的参考结果。[Steam 好友大厅](https://partner.steamgames.com/doc/features/multiplayer/matchmaking) · [Steam 网络传输](https://partner.steamgames.com/doc/features/multiplayer/networking) · [座位裁剪参考](../src/game/multiplayer.ts)

## 里程碑与验收

| 里程碑 | 状态 | 已验证的能力或待验收项 |
|---|---|---|
| M1 / M1.5 联机棋盘 | 已实现 | 建房、入座、三阶段棋盘、投骰和交接回合。双客户端 WebSocket 测试覆盖同房开局、移动事件和暗牌裁剪。 |
| M2a–M2c 演出与战斗 | 已实现 | 事件去重与跳过、PvE/PvP 选牌、攻守骰和生命变化、战利品确认与战败代价。 |
| M3a–M3c 阶段交互 | 已实现 | 包括交易、商店、赌场、首领、成长、五类地图事件和终局。测试逐阶段检查底栏操作或弹层，另有卷轴参数、资源详情及决策恢复用例。 |
| 公网独立房间服 | 已上线 | 2–4 席、版本握手、五位房间码、重连、30 秒超时。Windows 测试包和 Linux 服务端已通过公网双进程开局。[运维和实测](godot-server.md) |
| 单人双席调试 | 旧 Web 联调 | 一个 Godot 窗口连接本地 TypeScript 服务，自动切换到有待办的席位。真实 WebSocket 测试覆盖开局、领奖和两席先后投骰。 |
| WO10 · Godot 本机规则 | M1–M3 已通过 | 2、3、4 席各 16 局，逐步核对授权、结算、行动者和各席视图，涵盖胜利、房主重开与新局第一手。[M1](work-orders/wo10-m1.md) · [M2](work-orders/wo10-m2.md) · [M3](work-orders/wo10-m3.md) |
| Steam 好友联机 | 待接入 | 用两台客户端完成好友邀请、房主结算、来客操作与断线回座，验证秘密信息按席位交付。 |
| M4 发行 | 部分完成 | Windows x64 测试包已可分发，待完成干净系统、音频、设置和正式渠道验收。旧 Web 的 [Dockerfile](../Dockerfile) 只用于原 React 和 TypeScript 工程。 |

2026-12-12 复测通过 Godot 2,197 项检查、Vitest 702 项测试、规则快速对照和 48 局双遍对照。独立房间服使用 [check-room.ps1](../scripts/check-room.ps1) 验证。以下两项仍使用本地 TypeScript 服务。[双客户端测试](../godot/tests/run_ws_smoke.gd) · [单人双席测试](../godot/tests/run_solo_debug_smoke.gd)

## 原 Web 版还有哪些差异

| 功能 | Web 版 | 当前 Godot 版 |
|---|---|---|
| 本地热座 | 2–4 人同屏，浏览器内随机开局，可局中重开。 | 固定 2 人同屏，随机开局。点「菜单」可重新开局或返回大厅，两席都能在获胜后重开。 |
| 棋盘操作 | 拖动平移、滚轮缩放、总览、跟随行动者和专注模式。 | 默认显示整圈。支持 1×、2×、3× 整数缩放、拖动、总览、跟随行动者和专注模式。投骰、手牌和待办固定在原位。[Web 棋盘](../src/ui/Board.tsx) · [Godot 棋盘](../godot/scripts/ui/mountain_board.gd) |
| 冒险记录 | 可随时展开，回看该席位的对局历史。 | 点顶栏的卷轴图标查看回合数和当前席位的记录。需要处理新选项时自动收起，换席或换房清空。[Web 对局界面](../src/GameScreen.tsx) · [Godot 冒险手记](../godot/scripts/ui/journal_panel.gd) |
| 开发调试工具 | [本地调试面板](../src/DebugPanel.tsx)可手动发牌、加装备、改生命、移到指定格。 | 开发版「本机双人」按 `F3` 调出[本机调试面板](work-orders/reference/wo15/panel.png)。旧 Web 服务的单人双席调试仍通过 WebSocket 自动交接，不能编辑状态。 |

## 已完成工单

- **WO19 · 沿途商栈与旅商补给。** 三个地区分别有独立店主和店铺，篝火旅商可连续补给。货架可预览付款后余额、查看同槽装备和打开背包。[实机验收](work-orders/wo19-shop-ui.md) · [商栈](work-orders/reference/wo19/foothill-960x540.png) · [旅商](work-orders/reference/wo19/camp-960x540.png)

- **WO18 · 地图事件界面重构。** 21 种地图事件均有独立像素插画。普通事件分行显示得失，选择时可以预览属性变化，领奖仍使用大卡面。已验证本机双人、2–4 人本机房间服和 Windows 临时导出包。[工单与实机验收](work-orders/wo18-map-event-ui.md) · [插画总览](work-orders/reference/wo18/event-gallery.png) · [调和](work-orders/reference/wo18/harmony-choice-960x540.png)

- **WO15 · 本机开发调试。** 支持两席切换、52 种卷轴、按空槽补装、调整生命和全图 96 格定位。Windows Release 与 WebSocket 两种联机模式均已通过隔离检查，Steam 实机复核随 WO16 执行。[工单与验收记录](work-orders/wo15-local-debug.md) · [导出检查](work-orders/reference/wo15/windows-export.json)

- **WO14 · 本机双人和棋盘操作。** 本机重开由房主连接提交，其余操作仍由当前待办席位提交。已验证两席获胜重开、暗牌交接和三地棋盘操作。[工单与验收记录](work-orders/wo14-local-game.md) · [本机菜单](work-orders/reference/wo14/menu-960x540.png) · [默认总览](work-orders/reference/wo14/overview-960x540.png)

- **WO13 · 地图界面优化（七个阶段已完成）。** 三地各有独立场景和守关门，玩家分坐四角，棋盘中央用于掷骰、查看路线或确认所在位置。52 种卷轴在地图、背包、战斗和领奖时共用各自的卡面。领奖时地图压暗，装备与赐福可并排比较。双客户端重连、本机首战和联机回放已验证。[工单与验收记录](work-orders/wo13-map-ui-polish.md) · [四人局动图](work-orders/reference/wo13/reward-turn.png) · [卷轴图鉴](work-orders/reference/wo13/scroll-gallery.png)

- **WO12 · 正式像素美术（已实现）。** 4 位旅者、3 张区域背景、11 种普通怪、7 种精英和 3 位首领已接入。战斗按两倍像素显示，档案和敌情页展示原图。7 个词条、2 个状态、4 类装备和 4 类卷轴有专属图标。[工单与验收记录](work-orders/wo12-pixel-art-assets.md) · [全部敌人比例尺](work-orders/reference/wo12/stage3-all-enemies.png) · [普通怪实战](work-orders/reference/wo12/stage3-live.png) · [图标对照](work-orders/reference/wo12/stage4-icons.png)

- **WO11 · 战斗画面精修（已实现）。** 攻击方前移并亮起脚下金圈，双方在换轮时小跳交接。对决数字对应左右角色，箭头指向防守方。战场按事件展示多骰、生命变化和出牌，支持敌情查看与战斗倍速。[工单与验收记录](work-orders/wo11-battle-screen-polish.md)

- **WO10 · 房主本机规则引擎。** 已完成席位授权、视图裁剪、地图事件、商店、赌场、卷轴、装备、相遇、交易、PvE、PvP 与首领终局。[WO10 工单](work-orders/wo10-godot-rules-engine.md) · [整局核验](work-orders/wo10-m3.md)
- **WO8 · 史莱姆战斗样板（已实现）。** 种子 108 的桌面对局覆盖先攻、攻守骰、命中、防住、末击与领奖，有声和静音分别回放。[工单与验收记录](work-orders/wo8-slime-combat.md)
- **WO9 · 棋盘移动（已实现）。** 移动骰落定后，棋子沿环路逐格行进，中央提示显示起点、终点和落点类型，随后进入遭遇或事件。种子 108 验证从 1 号格走到 3 号格遇敌，种子 175 验证先走到 6 号隧道再传送至 3 号出口。回归另查环路首尾、倒退、跨区域转移和跳过。[固定对局回放](../godot/tests/run_presentation_smoke.gd) · [棋盘回归](../godot/tests/test_anim_playback.gd)
