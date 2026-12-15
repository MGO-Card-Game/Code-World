# WO14 · 本机双人开局、重开与棋盘操作

**三个阶段已完成，2026-12-12 验收。** Godot 本机同屏固定 2 人，使用同一台设备交替操作。联机房间继续支持 2–4 人。大厅的队伍人数只影响联机建房，规则层继续保留 2–4 席及 48 局回归。

[整局核验记录](wo10-m3.md) · [WO13 棋盘](wo13-map-ui-polish.md) · [操作截图](#棋盘实机) · [复测命令](#复测命令) · [迁移路线](../../godot-migration.md)

## 阶段一 · 修复二席获胜后无法重开

**修复前的表现**　从大厅进入「本机双人」，让二席击败峰顶巨龙。结算页的「再来一局」可以点击，点击后提示「当前本机规则无法结算这项操作。」并停在终局。一席获胜时能正常重开。

[主场景](../../../godot/scripts/client/main.gd) 允许双席模式显示重开按钮。[客户端](../../../godot/scripts/client/net/game_client.gd) 此前会按当前操作者选择本地连接，二席胜利时便以二席身份请求重开。[房主](../../../godot/scripts/client/session/local_host.gd) 仅接受首席发出的重开请求。规则回放一直使用房主身份，所以该问题只在走客户端路径时暴露。

本机同屏的重开请求由本地房主代为提交。普通动作仍按当前操作者提交。联机仍执行房主身份与全员在线检查。重开后按新局先攻选择操作者，清理旧手牌、选择、待领物品、弹层、手记和播放队列。

**验收**

- [x] 在主场景分别构造一席、二席获胜的终局，点击实际按钮，两次都切到第 1 回合，首个合法操作成功。回归必须经过客户端派发与房主校验。
- [x] 重复提交同一请求只重开一次。联机来客重开仍被拒绝，普通动作无法借用房主权限。

## 阶段二 · 随机开局与正常交接

- 大厅保留「本机双人」，副标题和无障碍名称说明同屏离线完整对局。移除正常游玩中第二回合的「首战完成」提示。联机人数选过 3 或 4 后进入本机，仍只创建两席。
- 从大厅新开、局中重新开局、终局「再来一局」默认各取新种子。为自动化和开发调试保留显式指定种子的途径。将依赖固定首战的测试改为显式传入 `108`。
- 离线局中提供「重新开局」和「返回大厅」。按当前待操作席位交接，覆盖 PvP 防守、秘密报价、掷骰与缴械弃牌。其他玩家的手牌只显示牌背和数量。

**验收**

- [x] 关闭 Node 房间服，从大厅开局、交接、离开和再次进入均可用。用可控种子源验证普通开局确实取新值，显式种子 `108` 仍可复现首战。
- [x] 操作席位切换时，旧牌名、卡图、悬停提示与手记不泄露。局中重开后没有上局的待办或奖励。
- [x] [本机首战回放](../../../godot/tests/integration/run_presentation_smoke.gd)、[双客户端](https://github.com/MGO-Card-Game/Code-World/blob/2e7dbcbdf430964a137e667b24f2d768195184a3/godot/tests/run_ws_smoke.gd)和[单人双席联机](https://github.com/MGO-Card-Game/Code-World/blob/2e7dbcbdf430964a137e667b24f2d768195184a3/godot/tests/run_solo_debug_smoke.gd)均通过。

## 阶段三 · 棋盘查看操作

本阶段单独验收。沿用 WO13 的整圈默认视图与门旁首领入口，参考 [Web 棋盘](https://github.com/MGO-Card-Game/Code-World/blob/2e7dbcbdf430964a137e667b24f2d768195184a3/src/ui/Board.tsx) 补齐拖动平移、滚轮与按钮缩放、恢复总览、定位行动者和专注模式。摄像范围只影响棋盘，保留整数像素、固定位置的交互面板和当前待办。

- [x] 三个地区均可平移、缩放并一键还原。拖动结束不误点格子，浮层滚动不缩放棋盘。移动后能定位行动者，专注模式可退出。
- [x] 在 960×540、1280×720、1920×1080 下核对棋子与点击区域、守关门情报、中央投骰和底部手牌。查看其他地区、切席、跳过演出均不阻断必要操作。
- [x] 复跑[棋盘测试](../../../godot/tests/ui/test_map_board.gd)和[主场景回归](../../../godot/tests/run_tests.gd)，记录实际检查数、运行时错误、孤儿节点及操作截图。

## 验收记录

### 两席重开与交接

- [本机双人入口](../../work-orders/reference/wo14/lobby.png)默认随机开局。另用未替换种子源的客户端四次从大厅开局、四次在局中重开，八次种子各不相同。用 `--local-seed=108` 重复相同操作，八次均为 108。可直接调用 `GameClient.start_local_game(108)` 或提交带 `seed` 的重开动作复现指定开局。
- [本机菜单](../../work-orders/reference/wo14/menu-960x540.png)在地图和弹层均可打开。打开时暂停事件计时。「继续游戏」保留当前选择，「重新开局」和「返回大厅」放弃本局进度。即使新局和旧局同为第 1 回合、先攻相同，收到新局事件也会清空手记并回到山脚。
- [主场景用例](../../../godot/tests/integration/test_local_game.gd)检查重开请求去重、普通动作权限和真实的交接过程。二席不能替一席取消交易，交接后只显示当前席的报价、选牌和私密手记。另用真实 WebSocket 房间验证访客重开被拒绝。
- [本机整局回放](../../../godot/tests/integration/run_local_journey_smoke.gd)使用[独立的 TypeScript 参考轨迹](https://github.com/MGO-Card-Game/Code-World/blob/2e7dbcbdf430964a137e667b24f2d768195184a3/scripts/export-wo14-journeys.ts)。大厅固定一席为房主。每一步通过当前窗口的 `GameClient.dispatch` 提交，跳过演出后比对完整状态、操作者和两席视图。终局点击实际「再来一局」和新局移动骰。12 局中两席各胜 6 局，重开前共 22,743 次合法操作、3,437 次交接。以下两场使用脚本选定的操作序列，种子仅确定开局与随机序列。

| 种子 | 胜者 | 获胜回合 | 重开前操作 | 实机画面 |
|---|---|---:|---:|---|
| 52 | 一席 | 168 | 1,062 | [一席胜利](../../work-orders/reference/wo14/player1-victory.png) · [新局第 1 回合](../../work-orders/reference/wo14/player1-restarted.png) |
| 108 | 二席 | 277 | 1,872 | [二席胜利](../../work-orders/reference/wo14/player2-victory.png) · [新局第 1 回合](../../work-orders/reference/wo14/player2-restarted.png) |

### 棋盘实机

旅者在地图上统一使用[初版斗篷小人](../../../godot/assets/sprites/hero.png)。[多人同格](../../work-orders/reference/wo14/foothill-zoom-960x540.png)按 16×16 分列，[分开行走](../../work-orders/reference/wo14/pawn-walk.png)按 32×32 显示。行动者脚下保留金圈，移动沿用原来的跳步。战斗、旅者档案和四角头像沿用正式立绘。

[默认总览](../../work-orders/reference/wo14/overview-960x540.png)保持 WO13 整圈布局。顶栏改为单排，地区名居中，两侧按钮只显示图标。左边是缩小、放大、恢复总览、定位行动者，右边是专注、手记和菜单。悬停可查看操作说明与当前倍率，键盘可以聚焦所有可用按钮。[四人联机](../../work-orders/reference/wo14/online-4.png)保留房间号和离开图标，[断线时](../../work-orders/reference/wo14/offline-4.png)额外提示重连。

回合数移到[冒险手记](../../work-orders/reference/wo14/journal-960x540.png)。手记按当前回合和本席可见的开场、换手、跳过移动记录倒序编号。长回合的开场记录超出最近 12 条后，手记标题仍显示当前回合。没有改变对局状态、旁白事件或网络数据。

滚轮以指针为中心切换 1×、2×、3×，放大后按住左键平移。地图图标还原本区，红色图钉返回行动者所在地区并跟随移动。[专注模式](../../work-orders/reference/wo14/focus-960x540.png)收起四角旅者，再次点击或按 Esc 恢复。换席后恢复整圈视图。

| 画布 | 截图 |
|---|---|
| 960×540 | [山脚荒径与中央投骰](../../work-orders/reference/wo14/foothill-zoom-960x540.png) · [定位落点并保留宝箱待办](../../work-orders/reference/wo14/arrival-960x540.png) |
| 1280×720 | [云雾山腰与门旁首领](../../work-orders/reference/wo14/mountainside-zoom-1280x720.png) · [走格与跳过演出](../../work-orders/reference/wo14/travel-1280x720.png) |
| 1920×1080 | [雷鸣峰顶预览](../../work-orders/reference/wo14/summit-zoom-1920x1080.png) |

[棋盘输入用例](../../../godot/tests/ui/test_board_controls.gd)直接投递鼠标、滚轮和键盘事件。三种画布各测三地，逐一检查两档放大倍率下的 32 个站位，共 576 个定位结果。尺寸测试临时关闭窗口的整倍放大，截图按逻辑画布原尺寸保存。使用种子 52 并预置两张手牌以检查固定布局。胜利与重开截图来自上面的完整对局。

### 回归结果

| 范围 | 验收结果 |
|---|---|
| Godot 4.8 主场景 | 工作区、首次导入的副本各通过 1,986 项检查，运行时错误和孤儿节点均为 0。保留项目的 4.7 配置。 |
| WO14 桌面操作 | 213 项检查通过，与主场景中的对应检查重复，单独记录。完整对局回放也通过，运行时错误和孤儿节点均为 0。 |
| 本机与联机 | 关闭房间服完成种子 108 首战、交接、回大厅再开局。双客户端、断线回座、单人双席、静音和混音回放通过。 |
| WO10 规则 | 快速对照通过。2、3、4 席各 16 局，整套回放两遍，各 164,512 次输入，96 份日志均为 0 运行时错误、0 孤儿节点。 |
| TypeScript | Vitest 62 个文件、699 项测试全部通过。未改动游戏规则、房间服与联机协议。 |

## 复测命令

[WO24](wo24-archive-web-and-pure-godot.md) 后由 Godot 自行决策，原验收记录中的对照数据可在主仓归档标签中查看。首次检出按 [Godot 测试说明](../../../godot/README.md#内容同步与测试)导入。省略 `--journeys` 只测棋盘，保留该参数可复验 12 局及两席获胜后的重开。

```powershell
godot --headless --path godot --script res://tests/run_tests.gd
godot --path godot --script res://tests/run_presentation_smoke.gd -- --muted
$shots = Join-Path (Get-Location) 'builds/checks/wo14-screens'
godot --path godot --resolution 960x540 --script res://tests/run_wo14_smoke.gd -- --journeys "--captures=$shots"
```

[多人模拟](../../work-orders/wo16-steam-multiplayer.md#复测命令) · [房间服与双客户端验证](../../guides/server-and-deploy.md)
