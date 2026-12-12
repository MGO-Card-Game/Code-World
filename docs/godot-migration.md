# Godot 渐进迁移路线

Godot 客户端已覆盖联机对局的 **25/25 个阶段**。**Steam 版采用好友开房、房主本机结算。** Godot 已能独立打完种子 108 的史莱姆战、领奖并交接回合。下一阶段将本机规则扩至完整对局。[WO10 规则引擎迁移工单](work-orders/wo10-godot-rules-engine.md) · [现有阶段检查](../godot/tests/test_m3c_phases.gd)

## 当前架构

Godot 和 React 客户端共用 TypeScript 联机规则与房间服。两个客户端通过同一套 WebSocket JSON 协议提交 `GameAction`。房间服检查操作者的座位，由 `gameReducer` 结算，再用 `viewFor` 为各座位裁剪游戏状态，装入 `RoomView`。Godot 根据自己的视图展示手牌和秘密选择。[协议定义](../src/net/protocol.ts) · [房间服](../server/roomStore.ts)

「本机双席 · 史莱姆首战」在 Godot 进程中生成地图、结算动作和分发座位视图。房主将本地连接绑定到各自座位，按连接和请求 ID 去重。两种入口使用相同的对局界面。[本机房主](../godot/scripts/host/local_host.gd) · [本机规则](../godot/scripts/rules/engine.gd)

Godot 从两个来源取数。每次行动的 `lastEvents` 决定本次投骰、移动、伤害和旁白的播放顺序。随项目提交的 `content_catalog.json` 提供名称、描述、稀有度、关键字等公开资料。卡牌效果的执行与随机数仍由规则引擎负责。[事件播放控制器](../godot/scripts/anim/playback_controller.gd) · [内容目录导出脚本](../scripts/export-godot-catalog.ts)

## Steam 好友局的目标架构

玩家在 Steam 大厅邀请好友并绑定座位。来客发送 `GameAction`，房主的 Godot 进程保存完整对局、验证动作、掷骰和结算，再将按座位裁剪的结果分别发回。暗牌和秘密报价的可见性由房主处理。本地双席和好友局共用这套规则，桌面发行包可独立结算。现有 TypeScript 引擎继续运行 Web 版，并为 Godot 移植提供可复现的参考结果。[Steam 好友大厅](https://partner.steamgames.com/doc/features/multiplayer/matchmaking) · [Steam 网络传输](https://partner.steamgames.com/doc/features/multiplayer/networking) · [座位裁剪参考](../src/game/multiplayer.ts)

## 里程碑与验收

| 里程碑 | 状态 | 已验证的能力或待验收项 |
|---|---|---|
| M1 / M1.5 联机棋盘 | 已实现 | 建房、入座、三阶段棋盘、投骰和交接回合。双客户端 WebSocket 测试覆盖同房开局、移动事件和暗牌裁剪。 |
| M2a–M2c 演出与战斗 | 已实现 | 事件去重与跳过、PvE/PvP 选牌、攻守骰和生命变化、战利品确认与战败代价。 |
| M3a–M3c 阶段交互 | 已实现 | 包括交易、商店、赌场、首领、成长、五类地图事件和终局。测试逐阶段检查底栏操作或弹层，另有卷轴参数、资源详情及决策恢复用例。 |
| 单人双席调试 | 已实现 | 一个 Godot 窗口连接房间服，自动切换到有待办的席位。真实 WebSocket 测试覆盖开局、领奖和两席先后投骰。 |
| WO10 · Godot 本机规则 | M1 + M2 已通过 | 已完成 25 阶段权限与裁剪、PvE 词条/精英/首领与全部敌技、战斗卷轴、全部 58 项装备钩子、资源满槽替换、宝箱、赐福、成长、首领门与巨龙终局（48 局连续对齐 `340 → 908` 步）。下一步 M3 补齐地图事件、赌场、商店、地图卷轴、相遇/交易/PvP 冲刺 48/48 整局验收。[WO10 工单](work-orders/wo10-godot-rules-engine.md) · [M2 审阅记录](work-orders/wo10-m2.md) |
| Steam 好友联机 | 待接入 | 本机规则通过后，用两台客户端完成好友邀请、房主结算、来客操作与断线回座，验证秘密信息按席位交付。 |
| M4 发行 | 待验收 | 使用桌面和 Web 导出包验证资源与音频加载、加入房间并打完整局。发行工作还包括设置保存、错误上报和版本握手。仓库的部署配置目前发布 React 构建产物。[部署配置](../Dockerfile) |

WO10 首验复测通过 60 个 Vitest 文件中的 687 项测试，以及 965 项 Godot 无界面检查。新增的本机规则回放连续两遍对照 TypeScript，运行时错误和孤儿节点均为 0。联机测试另行连接房间服执行。[本机验收记录](work-orders/wo10-godot-rules-engine.md) · [双客户端测试](../godot/tests/run_ws_smoke.gd) · [单人双席测试](../godot/tests/run_solo_debug_smoke.gd)

## 原 Web 版还有哪些差异

| 功能 | Web 版 | 当前 Godot 版 |
|---|---|---|
| 本地热座 | 2–4 人同屏，规则在浏览器内执行，可免房间服运行。 | 本机双席已验收史莱姆首战。完整对局可通过房间服运行双席调试或 2–4 人联机。[Godot 启动说明](../godot/README.md) |
| 棋盘操作 | 拖动平移、滚轮缩放、总览、跟随行动者和专注模式。 | 按窗口显示整圈道路，移动时跟随行动者，轮到本席时自动返回所在地区。可以预览其他地区、查看首领和格子效果。尚无平移、缩放和专注模式。[Web 棋盘](../src/ui/Board.tsx) · [Godot 棋盘](../godot/scripts/ui/mountain_board.gd) |
| 冒险记录 | 可随时展开，回看该席位的对局历史。 | 点棋盘顶部「手记」回看当前席位的记录。需要处理新选项时自动收起，换席或换房清空。[Web 对局界面](../src/GameScreen.tsx) · [Godot 冒险手记](../godot/scripts/ui/journal_panel.gd) |
| 开发调试工具 | 开发版的本地对局可手动发牌、加装备、改生命、移到指定格。 | 单人调试提供双席自动交接，上述状态编辑工具尚缺。[Web 调试面板](../src/DebugPanel.tsx) |

## 当前工单顺序

- **WO13 · 地图界面优化（七个阶段已完成）。** 三地各有独立场景和守关门，玩家分坐四角，棋盘中央用于掷骰、查看路线或确认所在位置。52 种卷轴在地图、背包、战斗和领奖时共用各自的卡面。领奖时地图压暗，装备与赐福可并排比较。双客户端重连、本机首战和联机回放已验证。[工单与验收记录](work-orders/wo13-map-ui-polish.md) · [四人局动图](work-orders/reference/wo13/reward-turn.png) · [卷轴图鉴](work-orders/reference/wo13/scroll-gallery.png)

- **WO12 · 正式像素美术（已实现）。** 4 位旅者、3 张区域背景、11 种普通怪、7 种精英和 3 位首领已接入。战斗按两倍像素显示，档案和敌情页展示原图。7 个词条、2 个状态、4 类装备和 4 类卷轴有专属图标。[工单与验收记录](work-orders/wo12-pixel-art-assets.md) · [全部敌人比例尺](work-orders/reference/wo12/stage3-all-enemies.png) · [普通怪实战](work-orders/reference/wo12/stage3-live.png) · [图标对照](work-orders/reference/wo12/stage4-icons.png)

- **WO11 · 战斗画面精修（已实现）。** 攻击方前移并亮起脚下金圈，双方在换轮时小跳交接。对决数字对应左右角色，箭头指向防守方。战场按事件展示多骰、生命变化和出牌，支持敌情查看与战斗倍速。[工单与验收记录](work-orders/wo11-battle-screen-polish.md)

- **WO10 已完成 M1 + M2，下一步进入 M3 整局收口。** 补齐地图事件（35 个 `events.*` handler）、赌场、商店、地图卷轴、相遇/交易/PvP，以 `check-wo10.ps1 -Tier Acceptance` 48 局双遍零差异验收。[WO10 工单](work-orders/wo10-godot-rules-engine.md) · [M2 审阅记录](work-orders/wo10-m2.md)
- **WO8 · 史莱姆战斗样板（已实现）。** 种子 108 的桌面对局覆盖先攻、攻守骰、命中、防住、末击与领奖，有声和静音分别回放。[工单与验收记录](work-orders/wo8-slime-combat.md)
- **WO9 · 棋盘移动（已实现）。** 移动骰落定后，棋子沿环路逐格行进，中央提示显示起点、终点和落点类型，随后进入遭遇或事件。种子 108 验证从 1 号格走到 3 号格遇敌，种子 175 验证先走到 6 号隧道再传送至 3 号出口。回归另查环路首尾、倒退、跨区域转移和跳过。[固定对局回放](../godot/tests/run_presentation_smoke.gd) · [棋盘回归](../godot/tests/test_anim_playback.gd)
