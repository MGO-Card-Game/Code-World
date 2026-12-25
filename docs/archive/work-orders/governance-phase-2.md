# 《骰境登峰》治理 Phase 2 验收记录

2026-12-24 · [治理计划](governance-stage-0.md#分阶段交付) · [Phase 1](governance-phase-1.md) · [Phase 2 验证明细](../../work-orders/reference/governance-phase-2/verification.md) · [工单索引](../../godot-migration.md)

**Phase 2 的 A–D 本机验收全部通过。** 从 `a0b726d` 到 `8161a6c` 共 18 个实施提交。玩家色统一从主题读取，倍速和弹层通过主场景协调。战斗、手牌、棋盘、结果和商店各自计算本席能看到的内容，再更新原有控件。静态出牌摘要落在共享数据层，客户端档案读写从网络入口分离。规则、场景路径、动作格式、内容目录、资产及发布配置均未改动。

**协议仍为 6。** 内容指纹为 `f9786e7309ee8f596062f7b8e41a17a83ad999141722b47f10f2e7a2f8b3a7b9`。源码、多人模拟、Windows 客户端、Windows 和 Linux 房间服 PCK 一致。当前 60 张卷轴在 300 种输入组合下的出牌文字与基线逐字节一致。

## 变化与边界

| 项目 | Phase 1 | Phase 2 |
|---|---:|---:|
| 产品脚本 / 测试脚本 | 142 / 76 | 155 / 76 |
| 产品脚本物理行 / 至少 400 行的文件 | 27,242 / 16 | 27,997 / 16 |
| 顶层函数 / 至少 80 行 / 至少 100 行 | 1,554 / 13 / 5 | 1,660 / 6 / 2 |
| `Color.from_string` 调用位置 | 12 | 1 |
| `Color(` 总数 / 主题外 / 主题外十六进制字面量 | 375 / 192 / 82 | 370 / 185 / 75 |
| `.uid` / `.import` | 223 / 182 | 236 / 182，418 个标识全部配对且无重复 |
| 架构检查 | 151 个文件，0 违规 | 164 个文件，0 违规 |
| 单元 / 完整检查 | 8,946 / 14,840 | 9,020 / 15,012 |
| 客户端 / Windows 房间服 / Linux 房间服逻辑资源 | 332 / 57 / 57 | 345 / 58 / 58 |

新增 12 个客户端脚本和 1 个共享数据脚本，产品代码净增 755 行。原文件仍承担节点、信号和生命周期管理。按 [Stage 0 的统计口径](governance-stage-0.md#六维诊断)，顶层函数只统计行首 `func` 和 `static func`，包括声明行，剔除末尾空行及独立注释。两个仍超过 100 行的函数分别是断线策略和动作分派。

| 关注点 | 入口行数变化 | 分工与保持项 |
|---|---:|---|
| 主场景 `_ready` | 65 → 14 | 绑定演出、菜单、棋盘和房间。保持旧房间清理、新快照同步和逐帧推进的先后顺序。 |
| 底栏 `set_game_state` | 141 → 10 | 操作权限与选项顺序来自本席快照。泉水由落点席掷骰，派发仍走注入回调。 |
| 战斗面板 `set_game_state` | 162 → 22 | 从待播事件还原回合、攻守、血量和骰子。换手完成前不开放选牌。 |
| 战斗角色 `_init` | 92 → 11 | 角色、浮字、骰子与血条分别装配。姿态按进度采样，保留立绘、状态焦点与两帧闪白边界。 |
| 名册 `_update_hand` | 98 → 36 | 换席清焦点，重复广播按实例复用卡牌。取舍、置换、出售共用公开输入，各自校验容量、额度及确认。 |
| 棋盘 `animate` | 74 → 28 | 轨迹、跟拍和棋子共用实际步号。完整绕圈保留步数，旧回放在门前截短，事件时长保持原值。 |
| 结果 / 地图事件 `set_game_state` | 120 → 27 / 93 → 36 | 沿用原奖励、换装和成长视图。事件子画面与后续选择共用待办身份，路由器决定何时揭晓。 |
| 档案 `_show_enemy` | 59 → 21 | 同一份可见属性驱动阈值与预警。保留巨龙 70 和 40 的严格边界、霜牙半血及减伤试算。 |
| 铁匠 `_ready` / 商栈 `mount` | 82 → 27 / 37 → 7 | 铭刻材料和提交共用工费。切到旁观席时清掉选材和动作。货架预览、装备对比和余额分开绑定。 |
| 亮牌 `_effect_text` | 56 → 18 | 界面读取场景、落点及出牌者的公开装备，数据层按当前武器品质和规则生成摘要。 |

**配色与倍速。** [主题](../../../godot/scripts/client/ui/art/ui_theme.gd#L312)保留调用方指定的回退色。棋子沿用 `#f7c948`，名册沿用 `#b9aacd`，战斗角色按席位回退，敌人仍用敌人名色。亮牌从金色回退后再提亮 22%。大厅抽屉样式留在大厅域，昵称测量共用原字宽。主场景只注册 5 个倍率接收方，覆盖原先的 9 个更新点。暂停、恢复、切到 2× 再重复同步的通知为 `[0, 1, 2]`。弹层请求锁按原优先级只刷新命中的一层，比较页就地锁定，恢复时找回原焦点。

**规则与客户端的取舍。** [客户端档案](../../../godot/scripts/client/net/client_profile.gd)对象只持有路径，读写前重新载入配置，保留旧倍速、静音继承、回座身份和未知字段。自动加载入口继续负责轮询、派发、重发及回座。战斗、事件、移动共用一条随机序列并触发后续结算。本轮保留这些实现，补充 8 项顺序检查。具体调用路径见[规则导航](../../work-orders/reference/governance-phase-2/verification.md#规则导航)。

## 提交与回退

每行是一组回退单元。完整回退按表中逆序进行。新增脚本须连同同名 `.uid`、调用方和对应测试一起回退。路径前缀 `S/`、`C/`、`U/`、`T/` 依次为 `godot/scripts/`、`S/client/`、`C/ui/`、`godot/tests/`，下表省略 `.gd`，加号标明新增。共涉及 42 个产品脚本、13 个 UID、18 个测试脚本，用 `git diff --name-status a0b726d..8161a6c` 可核对完整清单。

| 提交 | 产品文件 | 测试文件，均位于 `T/` |
|---|---|---|
| `0830889` 主题与大厅 | `U/art/journey_art`、`U/art/ui_theme`、`U/battle/battle_combatant`、`U/battle/battle_panel`、`U/board/mountain_board`、`U/board/roster_panel`、`U/effects/scroll_cast`、`U/effects/target_cast`、`U/inspect/inspect_enemy_stats`、`U/inspect/inspect_overlay`、+`U/lobby/lobby_drawer_style`、`U/lobby/lobby_screen`、`U/overlays/phase_overlay_router`、`U/trade/trade_side`、`S/debug/local_debug_panel` | `ui/test_art_integrity` |
| `f6ca632` 倍速与装配 | `C/main`、`U/common/reward_modal`、`U/map_event/map_event_overlay`、`U/overlays/outcome_overlay`、`U/shop/shop_casino_overlay` | `integration/test_local_game` |
| `26926e6` 弹层协调 | `C/app/overlay_coordinator`、`C/main`、`U/overlays/outcome_overlay` | `ui/test_overlay_restore` |
| `ad020a4` 底栏 | +`U/overlays/dock_state`、`U/overlays/phase_overlay_router` | `ui/test_overlay_restore` |
| `a8bb48c` 战斗展示 | `U/battle/battle_panel`、+`U/battle/battle_view` | `ui/test_battle_pvp` |
| `b7532ad` 角色姿态 | `U/battle/battle_combatant`、+`U/battle/combatant_pose` | `ui/test_battle_presentation` |
| `0d5bb37` 名册与手牌 | +`U/board/roster_cards`、`U/board/roster_panel` | `ui/test_anim_playback`、`ui/test_scroll_cast` |
| `f21d23c` 选牌 | +`U/overlays/hand_input`、`U/overlays/hand_overlay` | `ui/test_hand_overlay` |
| `eec9945` 环路 | +`C/playback/movement_route`、`U/board/map_trail`、`U/board/mountain_board`、`U/board/travel_banner` | `ui/test_map_board` |
| `bf77a98` 地格 | +`U/board/board_tile`、`U/board/mountain_board` | `ui/test_map_board` |
| `ea2a005` 结果 | `U/overlays/outcome_overlay`、+`U/overlays/outcome_view` | `ui/test_overlay_restore` |
| `a495713` 事件 | `U/map_event/map_event_overlay`、`U/map_event/map_event_results`、+`U/map_event/map_event_view` | `ui/test_event_choices` |
| `574be94` 档案预警 | `U/inspect/inspect_combat`、`U/inspect/inspect_overlay` | `ui/test_map_scroll_and_inspect_ui` |
| `5a89385` 铁匠报价 | `U/shop/forge_overlay`、+`U/shop/forge_quote` | `ui/test_forge_ui` |
| `4b1268c` 商栈 | `U/shop/shop_casino_overlay`、`U/shop/shop_counter` | `ui/test_shop_ui` |
| `7527db4` 出牌摘要 | `U/effects/scroll_cast`、`S/shared/data/content_catalog`、+`S/shared/data/scroll_cast_summary` | `unit/test_data_integrity` |
| `596031b` 客户端档案 | +`C/net/client_profile`、`C/net/game_client` | `integration/test_client_profile` |
| `8161a6c` 规则顺序 | 无 | `unit/test_combat_scrolls`、`unit/test_map_tiles`、`unit/test_movement_scrolls` |

旧精确期望改动 **0 项**。`test_scroll_cast` 的骷髅图标从 `main.roster.Sprites.scaled("skull", 12)` 改为直接引用同一脚本的 `Sprites.scaled("skull", 12)`，预期纹理与尺寸不变。`test_combat_scrolls` 的样例结果增加事件序列和随机数游标，原有骰面、伤害和日志条件全部保留。

## 验收与后续

| 验收 | 结果 |
|---|---|
| A · 导入与测试 | 基线与候选各做独立导入、单元和完整检查。候选单元增加 74 项，完整入口增加 172 项，均为 0 失败、0 运行错误、0 孤立节点。 |
| B · 本机与多人 | 棋盘 363 项、本机调试 114 项、事件回环 16 组、商栈回环 4 组通过。12 局共 38,247 次操作、3,304 次换手，逐局冠军、回合、操作和换手与基线一致。 |
| B · 确定性 | 多人模拟跑了两轮。每轮 6 局、25,811 次请求，接受 25,665 次。每份 JSONL 与汇总报告均与重建的 Phase 1 基线逐字节一致。测试身份下的 6 帧建房、加入、行动、重发和回座请求也逐字节一致。 |
| B · 真实回环 | 5 个客户端、2 个并发房间、房主和来客双进程、交易断线与回座通过。2、3、4 席分别接受 3,694、3,922、6,279 次操作，逐手状态与各席视图一致，三局全员完赛并释放房间。 |
| C · 隔离与导出 | 5 组隔离通过，3 份压缩包的 SHA-256 核验通过。Windows 客户端包与 Windows 房间服通过独立回环。服务包无客户端、美术、音频、着色器、测试或调试代码。 |
| D · 桌面与像素 | 三种初始窗口的四组界面检查全部通过。11 组桌面场景每版共取 420 张截图。原始采样 400 张像素相同，20 张差异在统一房间码、悬停状态与帧率后均可消除。158 张 PNG 和 10 项工具测试通过。 |

[复测明细](../../work-orders/reference/governance-phase-2/verification.md)记录命令、逐局比对、截图差异和排错过程。使用 Windows x64、Godot `4.7.2.stable.steam.ed1daf0bf` 及匹配模板。Linux 只核验导出文件和包内读取。桌面音频使用 Dummy 驱动，未做人耳试听。未在 4.8 复跑，未做跨机公网测试、签名、推送、发布或部署。临时副本、截图、轨迹与导出物已清理。

Phase 2 没有改写目录或同步玩家指南。后续的只读解析、目录与指南变更见 [Phase 3 文案验收记录](governance-phase-3.md)。
