# 项目结构整理与可维护性重构方案

> 适用阶段：WO24（纯 Godot 仓库纯化）完成后  
> 核心原则：**不改变游戏规则与对外玩法、不破坏双端隔离导出、按阶段小步合入、每步全量自动化验收。**

---

## 1. 现状诊断与重构目标

### 1.1 必须保留的架构优势

当前项目核心设计非常扎实，重构过程中必须严格保持：

- **规则层高度纯净**：`godot/scripts/rules/`（29 个规则脚本 + `content/` 下 10 个内容处理器）仅依赖 `scripts/data/`，完全脱离 UI、动画和网络；[engine.gd](../godot/scripts/rules/engine.gd) 采用不可变草稿 + 纯 reducer 模式，本机同屏与独立房间服完全共用一套确定性规则。
- **数据驱动与完整性兜底**：[rules_data.json](../godot/data/rules_data.json) 与 [content_catalog.json](../godot/data/content_catalog.json) 配合 [handlers.gd](../godot/scripts/rules/handlers.gd) 和 [test_data_integrity.gd](../godot/tests/test_data_integrity.gd) 形成闭环校验。
- **单向业务数据流**：`scripts/ui/` 对 `scripts/rules/` 的 10 处引用均停留在 `selectors`、`economy`、`movement`、`blessings` 等只读查询/预览侧，未破坏房主权威边界。
- **测试与导出闭环已跑通**：`godot/tests/` 下 37 个测试/冒烟脚本覆盖规则、房间状态机、表现演出、断线重连和整局回放；[build-room.ps1](../scripts/build-room.ps1) 已支持客户端与独立服务端隔离打包。

### 1.2 亟待治理的四类结构问题

| 优先级 | 问题 | 量化现状 | 长期维护风险 |
|---|---|---|---|
| **P0** | `scripts/ui/` 过度扁平 + `main.gd` 职责过重 | `scripts/ui/` 单层堆放 **60 个文件**（55 `.gd` + 5 `.gdshader`）；[main.gd](../godot/scripts/main.gd) 达 **1023 行 / 60+ 方法**；`anim/` 与 `ui/` 存在双向依赖（`ui->anim` 23 处，`anim->ui` 7 处） | 新增弹窗、阶段交互或快捷键几乎必改 `main.gd`，合并冲突多、心智负担高 |
| **P0** | 端侧边界未映射到目录，全靠构建脚本手写白名单 | [build-room.ps1](../scripts/build-room.ps1) 手动挑拣 `scripts/host/` 与 `scripts/net/` 中的单个文件区分共用/客户端/服务端 | 拆分或新增文件时容易漏改白名单，导致服务端缺文件或混入客户端代码 |
| **P1** | 历史工单产物与代号残留，仓库体积倒挂 | `docs/` 占 **44.59 MB**（其中 `docs/work-orders/` 含 236 张 PNG / 42.36 MB + 1 个 MP4 / 1.30 MB），是 `godot/`（22.73 MB）的近 2 倍；`wo14/15/16`、`m3a/b/c` 代号散落在脚本与测试名中 | 克隆体积持续膨胀；根目录草稿与现行规范混杂；历史代号难以表达测试职责 |
| **P2** | 内容 JSON 体量增长与路径强耦合 | `rules_data.json` 5074 行、`content_catalog.json` 2566 行；仅 21/117 个脚本有 `class_name`，大多硬编码 `preload("res://...")` | 目录整理拖得越晚，路径修改成本越高；内容翻倍后大 JSON 的 Diff 审阅变困难 |

### 1.3 可量化完成标准

- `main.gd` 瘦身至 **400 行以内**，只负责顶层场景装配与高层状态路由。
- `scripts/ui/` 任意子目录文件数控制在 **12 个以内**，Shader 独立存放。
- 依赖方向严格单向：**消除 `anim <-> ui` 双向依赖**，并通过静态测试自动守护。
- `build-room.ps1` 改为**按目录打包**（`shared/`、`client/`、`server/`），不再维护单文件白名单。
- 消除对外入口、脚本、测试名中的历史工单代号（`wo14/15/16`、`m3a/b/c`），现行文档与历史归档清晰分离。
- 所有自动化测试、整局回放、多人模拟、房间服联调与双端导出隔离检查 **100% 通过**。

---

## 2. 目标架构与依赖规范

### 2.1 目标目录结构

```text
Code-World/
├── README.md
├── docs/
│   ├── guides/                      # 现行长期维护文档（唯一事实源）
│   │   ├── game-rules.md            # 原 GameRule.md
│   │   ├── content-extension.md
│   │   ├── server-and-deploy.md     # 原 godot-server.md
│   │   └── project-structure-refactor.md
│   ├── media/                       # 仅保留 godot/README.md 实际引用的精选参考图
│   ├── design/                      # 像素美术源稿（pixel-ui 等）
│   └── archive/                     # 历史草稿、已关闭工单、旧迁移记录
│       ├── drafts/                  # 寰宇之剑.md、新卷轴grok.md、buff.md、newCard.md 等
│       ├── specs/                   # 原 docs/superpowers/specs/
│       └── work-orders/             # 仅保留 markdown 记录，剥离冗余验收截屏
├── ops/
│   └── room/                        # systemd 与部署运维脚本（不变）
├── scripts/
│   ├── build/                       # build-room.ps1, deploy-room.ps1, deploy-remote.sh
│   ├── verify/                      # check-room.ps1, check-multiplayer.ps1, check-export.ps1
│   └── art/                         # pixelize_asset.py, enemy_art_specs.json, import-*-art.gd
└── godot/
    ├── project.godot
    ├── README.md
    ├── assets/                      # 美术、音频、字体（不变）
    ├── data/                        # rules_data.json, content_catalog.json, room_server.pem
    ├── scenes/                      # main.tscn, battle_panel.tscn, inspect_overlay.tscn, lobby_drawer.tscn, room_server.tscn
    ├── shaders/                     # 独立存放 5 个 .gdshader
    ├── scripts/
    │   ├── shared/                  # 双端共用（客户端 + 房间服均打包）
    │   │   ├── data/                # content_catalog.gd, rules_data.gd
    │   │   ├── rules/               # 完整保留现有 rules/ 与 rules/content/
    │   │   ├── session/             # local_game.gd（规则引擎会话封装）
    │   │   └── net/                 # room_protocol.gd, room_tls.gd
    │   ├── server/                  # 仅独立房间服打包
    │   │   ├── room_host.gd         # 原 host/room_host.gd
    │   │   ├── room_registry.gd
    │   │   ├── server_main.gd
    │   │   └── websocket_server.gd
    │   ├── client/                  # 仅桌面客户端打包
    │   │   ├── main.gd              # 顶层装配入口
    │   │   ├── app/                 # 从 main.gd 拆出的应用级协作者
    │   │   │   ├── audio_director.gd
    │   │   │   ├── input_router.gd
    │   │   │   ├── overlay_coordinator.gd
    │   │   │   └── window_fit.gd
    │   │   ├── net/                 # game_client.gd
    │   │   ├── session/             # local_host.gd
    │   │   ├── audio/               # battle_music.gd, event_audio.gd, loop_audio.gd
    │   │   ├── playback/            # 纯演出编排：event_queue.gd, playback_controller.gd, visual_state.gd
    │   │   └── ui/                  # 按领域拆分的界面模块
    │   │       ├── common/
    │   │       ├── lobby/
    │   │       ├── board/
    │   │       ├── battle/
    │   │       ├── shop/
    │   │       ├── trade/
    │   │       ├── map_event/
    │   │       ├── inspect/
    │   │       ├── overlays/
    │   │       └── effects/         # 原 anim/ 中强耦合 UI 卡牌的特效
    │   └── debug/                   # 仅编辑器与 Debug 包可用，永不进入 Release/Server 包
    │       ├── debug_picker.gd
    │       ├── local_debug_game.gd
    │       └── local_debug_panel.gd
    └── tests/
        ├── run_tests.gd             # 主测试入口（保持路径兼容）
        ├── support/                 # engine_errors.gd, journey_policy.gd, room_simulation.gd, scene_smoke.gd
        ├── unit/                    # 规则、数据、房间主机、回放核心单测
        ├── ui/                      # 棋盘、战斗、商店、事件、检视、主界面、演出单测
        └── integration/             # 整局回放、多人模拟、超时、导出探针、联调冒烟
```

### 2.2 模块依赖方向规则

```mermaid
flowchart LR
    Data["shared/data"]
    Rules["shared/rules"]
    SharedSession["shared/session & shared/net"]
    Server["server/"]
    ClientNet["client/net & client/session"]
    Playback["client/playback"]
    UICommon["client/ui/common"]
    UIDomains["client/ui/{battle,board,shop,...}"]
    UIEffects["client/ui/effects & client/audio"]
    App["client/main.gd & client/app/"]
    Debug["debug/ (动态 load)"]

    Rules --> Data
    SharedSession --> Rules
    SharedSession --> Data
    Server --> SharedSession
    ClientNet --> SharedSession
    ClientNet -.动态 load.-> Debug
    Playback --> Data
    UICommon --> Data
    UIDomains --> UICommon
    UIDomains --> Playback
    UIDomains --> Rules
    UIEffects --> UICommon
    UIEffects --> Playback
    App --> ClientNet
    App --> Playback
    App --> UIDomains
    App --> UIEffects
    App -.动态 load.-> Debug
```

**硬性禁止清单（建议在单元测试中用脚本自动扫描守护）：**

1. `shared/rules/` 禁止引用 `shared/net/`、`server/`、`client/`、`debug/`。
2. `shared/` 任何文件禁止引用 `server/`、`client/`、`debug/`。
3. `server/` 禁止引用 `client/`、`debug/`、`shaders/`、`assets/`。
4. `client/playback/` 禁止反向引用 `client/ui/`（消除原有 `anim <-> ui` 双向依赖）。
5. `client/` 对 `debug/` 只能通过动态 `load(...)` 并在运行期检查开关，禁止 `preload`（保证 Release 导出剔除 `debug/` 后不报加载错误）。

---

## 3. 分阶段实施路线图

建议拆成 **4 个独立 PR / 工单** 顺序落地，每个阶段独立提交、独立验收，避免一次性大改难以定位回归。

---

### Phase 1：外围治理、文档分级与语义重命名（零运行时逻辑变更）

**目标**：先解决仓库膨胀、文档杂乱、脚本分类和历史工单代号问题，风险最低、立竿见影。

#### 1.1 文档与媒体治理
1. 在 `docs/` 下建立 `guides/`、`media/`、`archive/drafts/`、`archive/specs/`、`archive/work-orders/`。
2. 移动现行长期文档至 `docs/guides/`，并同步更新根目录 [README.md](../README.md) 与 [godot/README.md](../godot/README.md) 的相对链接。
3. 将 `docs/` 根目录零散构思文档（`寰宇之剑.md`、`新卷轴grok.md`、`buff.md`、`newCard.md`、`手牌UI重构.md`、`UI视觉重做.md`）归入 `docs/archive/drafts/`；`docs/superpowers/specs/` 归入 `docs/archive/specs/`。
4. **安全处理 `docs/work-orders/` 中 42.36 MB 截屏与 1.30 MB 视频**：
   - 先扫描 [godot/README.md](../godot/README.md) 实际引用的截图路径（如 `docs/work-orders/reference/wo15.5/...`、`wo14/pawn-walk.png`、`wo15/panel.png`），仅将**仍被引用的少量核心示意图**迁入 `docs/media/` 并更新链接。
   - 其余未被引用的历史验收截屏/录屏从工作树移出（可另存为 GitHub Release / 外部归档）；后续工单验收图统一输出到已忽略的 `builds/captures/`，禁止再提交进仓库。
   - > **注意**：仅删除工作树文件可立刻阻止仓库继续膨胀；若希望同步把 `.git` 目录从 74.5 MB 瘦身，可在团队确认后单独执行一次 `git filter-repo` 清理历史大二进制对象（属于改写历史操作，不要与常规代码提交混做）。

#### 1.2 根目录 `scripts/` 分类与语义化重命名

| 原路径 | 目标路径 | 职责 |
|---|---|---|
| `scripts/build-room.ps1` | `scripts/build/build-room.ps1` | 双端构建与打包 |
| `scripts/deploy-room.ps1` | `scripts/build/deploy-room.ps1` | 发布部署 |
| `scripts/deploy-remote.sh` | `scripts/build/deploy-remote.sh` | 远端部署脚本 |
| `scripts/check-room.ps1` | `scripts/verify/check-room.ps1` | 房间服与双端联调检查 |
| `scripts/check-wo16.ps1` | `scripts/verify/check-multiplayer.ps1` | 2–4 人模拟、超时与主场景核验 |
| `scripts/check-wo15-export.ps1` | `scripts/verify/check-export-isolation.ps1` | Debug/Release 导出隔离校验 |
| `scripts/pixelize_asset.py` | `scripts/art/pixelize_asset.py` | 像素化处理工具 |
| `scripts/enemy_art_specs.json` | `scripts/art/enemy_art_specs.json` | 敌人立绘规格 |
| `scripts/import-event-art.gd` | `scripts/art/import-event-art.gd` | 事件图集导入 |
| `scripts/import-giant-art.gd` | `scripts/art/import-giant-art.gd` | 巨型首领素材导入 |
| `scripts/import-shop-art.gd` | `scripts/art/import-shop-art.gd` | 商栈图集导入 |

> 脚本内部使用 `$PSScriptRoot` 计算仓库根目录的语句（如 `$root = Split-Path -Parent $PSScriptRoot`）需同步改为向上两级。

#### 1.3 测试脚本语义化重命名与分组

保持 `godot/tests/run_tests.gd` 入口路径不变（兼容所有外部习惯），将其余测试归类到 `support/`、`unit/`、`ui/`、`integration/`，并替换历史工单代号：

| 原文件 | 目标路径 | 说明 |
|---|---|---|
| `engine_errors.gd`、`journey_policy.gd`、`room_simulation.gd`、`scene_smoke.gd` | `tests/support/` | 测试公共基座 |
| `test_data_integrity.gd`、`test_rules_core.gd`、`test_room_host.gd`、`test_room_registry.gd`、`test_local_game.gd` | `tests/unit/` | 纯规则/数据/会话单测 |
| `test_m3a_phases.gd` | `tests/ui/test_trade_and_outcome_ui.gd` | 交易与胜负结算弹层 |
| `test_m3b_phases.gd` | `tests/ui/test_shop_and_router_ui.gd` | 商店/转盘与阶段路由 |
| `test_m3c_phases.gd` | `tests/ui/test_map_scroll_and_inspect_ui.gd` | 地图用牌、事件与检视 |
| 其余 `test_*.gd`（战斗/棋盘/演出/商店/主界面/调试） | `tests/ui/` | 客户端 UI 与演出单测 |
| `run_wo14_smoke.gd` | `tests/integration/run_local_journey_smoke.gd` | 本机双人整局回放 |
| `run_wo15_smoke.gd` | `tests/integration/run_local_debug_smoke.gd` | 本机 F3 调试面板冒烟 |
| `run_wo16_smoke.gd` | `tests/integration/run_multiplayer_sim.gd` | 2–4 人模拟与超时矩阵 |
| `wo15_export_probe.gd` | `tests/integration/export_isolation_probe.gd` | 导出隔离探针 |
| 其余 `run_*.gd` | `tests/integration/` | 联机/超时/场景冒烟 |

---

### Phase 2：`main.gd` 职责拆分（解决日常开发最大热点）

**目标**：在不改变任何节点路径（`$Game/...`、`$OverlayHost/...`）和对外行为的前提下，把 [main.gd](../godot/scripts/main.gd)（1023 行）拆成纯装配壳 + 4 个高内聚协作者。

#### 2.1 拆分职责边界表

| 新建模块（`scripts/client/app/`） | 承接原 `main.gd` 函数与状态 | 核心职责 |
|---|---|---|
| **`window_fit.gd`** | `SMALL_WINDOW`、`_fill_window()`、`_fit_window()` | 像素整数倍缩放画布适配与窗口初始居中 |
| **`audio_director.gd`** | `event_audio`、`battle_music`、`map_music`、`lobby_music`、`campfire`、`_on_mute_toggled()`、`_apply_mute()`、`_present_lobby_audio()`、`_present_game_music()`、`_present_audio()` | 统一管理大厅/地图区域/首领战 BGM 切换、营火环境音、演出事件音效与静音持久化 |
| **`overlay_coordinator.gd`** | `decision_modals`、`_minimized_decision_key`、`_inspect_battle_instance`、`_inspecting_shop`、`_sync_overlay_visibility()`、`_minimize_decision()`、`_restore_decision()`、`_inspect_combatant()`、`_can_inspect()`、`_open_resources()`、`_inspect_shop_inventory()`、`_open_boss()`、`_close_inspect()`、`_set_camp_shop_open()`、`_set_overlay_visible()` | 统一维护 5 个决策弹层与 `inspect_overlay` 的互斥显隐、最小化/恢复和遮罩层开关 |
| **`input_router.gd`** | `_space_fast`、`_input()`、`_unhandled_key_input()`、`_movement_card()`、`_configure_scroll()`、`_movement_pick_valid()`、`_cancel_movement_pick()`、`_confirm_movement_pick()` | 统一管理全局热键（`F3`、`Space` 加速）与分层 `ESC` 取消优先级栈，以及地图移动选点交互 |

#### 2.2 拆分后 `main.gd` 保留内容（目标 ≤ 350 行）
- `@onready` 场景节点引用与 `_ready()` 信号接线；
- 顶层屏幕切换（`_show_lobby()`、`_show_waiting_room()`、`_show_game()`）；
- 与 `GameClient` 的交互回调（`_on_status_changed`、`_on_room_changed`、`_on_room_closed`、创建/加入/离开房间）；
- `_process()` 中驱动 `playback` 推进并委托 `audio_director` / `overlay_coordinator` 刷新；
- 顶部轻量通知条（`_show_notice` / `_clear_notice`）。

> **兼容提示**：[run_tests.gd](../godot/tests/run_tests.gd) 与 `test_main_screen.gd` 等测试可能直接访问 `main` 的部分属性（如 `main.playback`、`main.decision_modals`、`main.battle_panel`、`main.playback_speed`）。拆分时保持 `main` 上原有公开字段名不变，或者在 `main.gd` 提供转发访问器，确保既有 UI 测试零改动或最小改动通过。

---

### Phase 3：`scripts/ui/` 领域拆分 + Shader 独立 + 消除 `anim <-> ui` 循环依赖

**目标**：把 60 个平铺的 UI/Shader 文件按领域归档，彻底理清 `playback / audio / ui` 三层单向依赖。

#### 3.1 Shader 独立迁移（5 个文件）
全部迁入 `godot/shaders/`：
- `battle_landscape.gdshader`（同步更新 `scenes/inspect_overlay.tscn` 引用）
- `board_shade.gdshader`
- `impact_flash.gdshader`
- `map_landscape.gdshader`
- `trail_surface.gdshader`

#### 3.2 原 `scripts/anim/` 拆分（消除 `anim <-> ui` 双向依赖）

| 原文件（`scripts/anim/`） | 目标路径 | 理由 |
|---|---|---|
| `event_queue.gd` | `scripts/client/playback/event_queue.gd` | 纯事件队列与时序编排，无 UI 依赖 |
| `playback_controller.gd` | `scripts/client/playback/playback_controller.gd` | 纯播放控制器，无 UI 依赖 |
| `visual_state.gd` | `scripts/client/playback/visual_state.gd` | 纯视觉快照状态，无 UI 依赖 |
| `battle_music.gd` | `scripts/client/audio/battle_music.gd` | 战斗配乐状态机 |
| `loop_audio.gd` | `scripts/client/audio/loop_audio.gd` | 循环音频淡入淡出封装 |
| `event_audio.gd` | `scripts/client/audio/event_audio.gd` | 事件音效（顺手把对 `roll_face.gd` 的骰面常量依赖抽到纯数据或 `playback` 中，断开反向依赖） |
| `opening_deal.gd` | `scripts/client/ui/effects/opening_deal.gd` | 强依赖 `scroll_card`、`pixel_sprites`、`ui_theme`，本质是 UI 发牌演出 |
| `scroll_cast.gd` | `scripts/client/ui/effects/scroll_cast.gd` | 强依赖 `scroll_card`、`pixel_sprites`、`ui_theme`，本质是 UI 出牌特效 |

#### 3.3 原 `scripts/ui/` 完整领域归档映射表（55 个 `.gd` 文件）

| 目标子目录（`scripts/client/ui/`） | 文件数 | 包含脚本 |
|---|---:|---|
| **`common/`**（通用主题、图集、基础卡片控件） | 8 | `ui_theme.gd`、`pixel_sprites.gd`、`scroll_card.gd`、`hand_rail.gd`、`roll_face.gd`、`equipment_preview.gd`、`item_choices.gd`、`loss_picker.gd` |
| **`lobby/`**（大厅、等待房、本机菜单） | 4 | `lobby_screen.gd`、`lobby_scenery.gd`、`waiting_room_panel.gd`、`local_game_menu.gd` |
| **`board/`**（登山棋盘、镜头、路线、HUD、手记） | 12 | `mountain_board.gd`、`board_camera.gd`、`board_controls.gd`、`board_icons.gd`、`map_scenery.gd`、`map_trail.gd`、`map_scroll_use.gd`、`movement_picker.gd`、`roster_panel.gd`、`journal_panel.gd`、`stage_progress.gd`、`travel_banner.gd` |
| **`battle/`**（常规战斗、巨型首领战、战报） | 8 | `battle_panel.gd`、`battle_combatant.gd`、`battle_duel.gd`、`battle_opening.gd`、`battle_scenery.gd`、`battle_journal.gd`、`giant_arena.gd`、`dragon_strike.gd` |
| **`shop/`**（商栈、货架、转盘） | 6 | `shop_casino_overlay.gd`、`shop_art.gd`、`shop_card.gd`、`shop_counter.gd`、`shop_scenery.gd`、`casino_wheel.gd` |
| **`trade/`**（旅者交易） | 2 | `trade_overlay.gd`、`trade_side.gd` |
| **`map_event/`**（地图事件弹层与配图） | 4 | `map_event_overlay.gd`、`map_event_art.gd`、`map_event_results.gd`、`journey_art.gd` |
| **`inspect/`**（角色/敌人/背包检视面板） | 4 | `inspect_overlay.gd`、`inspect_combat.gd`、`inspect_enemy_stats.gd`、`inspect_inventory.gd` |
| **`overlays/`**（阶段路由、领奖、成长、结算弹窗） | 7 | `phase_overlay_router.gd`、`phase_modal.gd`、`reward_modal.gd`、`outcome_overlay.gd`、`pve_loot_cards.gd`、`growth_card.gd`、`final_standings.gd` |

#### 3.4 必须同步更新的非脚本引用点
- 4 个场景文件：`godot/scenes/main.tscn`、`battle_panel.tscn`、`inspect_overlay.tscn`（`lobby_drawer.tscn` 无脚本外链，但需复核）。
- 根目录美术脚本：`scripts/art/import-shop-art.gd` 中对 `shop_art.gd` 的 `preload` 路径。
- 移动每个 `.gd` / `.gdshader` 时，**连同同名 `.uid` 文件一起 `git mv`**，迁移完成后执行 `godot --headless --path godot --import` 校验所有 UID 与资源引用零报错。

---

### Phase 4：显式化 `shared / client / server` 边界并简化构建脚本

**目标**：让物理目录与部署形态一一对应，彻底告别构建脚本里的手工单文件白名单。

#### 4.1 目录归位映射表

| 原路径 | 目标路径 | 归属端 |
|---|---|---|
| `scripts/data/*` | `scripts/shared/data/*` | 双端共用 |
| `scripts/rules/**` | `scripts/shared/rules/**` | 双端共用 |
| `scripts/host/local_game.gd` | `scripts/shared/session/local_game.gd` | 双端共用 |
| `scripts/net/room_protocol.gd` | `scripts/shared/net/room_protocol.gd` | 双端共用 |
| `scripts/net/room_tls.gd` | `scripts/shared/net/room_tls.gd` | 双端共用 |
| `scripts/host/room_host.gd` | `scripts/server/room_host.gd` | 仅服务端 |
| `scripts/server/*` | `scripts/server/*`（不变） | 仅服务端 |
| `scripts/host/local_host.gd` | `scripts/client/session/local_host.gd` | 仅客户端 |
| `scripts/net/game_client.gd` | `scripts/client/net/game_client.gd` | 仅客户端 |
| `scripts/main.gd` | `scripts/client/main.gd` | 仅客户端 |

#### 4.2 同步更新配置与构建脚本
1. **`godot/project.godot`**：更新 Autoload 为 `GameClient="*res://scripts/client/net/game_client.gd"`。
2. **`godot/scenes/main.tscn`**：更新根脚本为 `res://scripts/client/main.gd`。
3. **`scripts/build/build-room.ps1`**：将原来的手写文件列表收敛为声明式目录拷贝：
   ```powershell
   # 双端共用
   $files = @('data/rules_data.json', 'data/content_catalog.json', 'scripts/shared')
   if ($server) {
       $files += @('scripts/server', 'scenes/room_server.tscn')
   } else {
       $files += @('assets', 'scenes', 'shaders', 'scripts/client', 'data/room_server.pem')
   }
   ```
   > `scripts/debug/` 自然不在任何发布白名单内，无需额外剔除逻辑。
4. **`scripts/verify/check-export-isolation.ps1`**：同步更新对 `GameClient` Autoload 路径的字符串匹配，以及验证服务端/Release 客户端产物中不含 `scripts/debug/`。

---

### Phase 5（可选，按需触发）：内容数据分片策略

当前 `rules_data.json`（5074 行）与 `content_catalog.json`（2566 行）在单人或小团队维护下仍可接受，**建议暂不在本次重构中强行拆分**，避免引入额外构建步骤。

当满足以下任一条件时再启动拆分：
- 单份 JSON 超过 **8,000 行**，或频繁出现多人同时编辑导致的合并冲突；
- 需要在编辑器外接入表格/策划工具生成局部数据。

**预留拆分方案**：
- 将 `godot/data/` 拆为 `data/rules/{scrolls,equipment,enemies,events,affixes,blessings,map,economy}.json` 与对应的 `data/catalog/*.json`；
- 由 `shared/data/rules_data.gd` 和 `content_catalog.gd` 在加载时按固定文件顺序合并为与现在完全一致的 `Dictionary` 结构，并按固定顺序计算联机内容指纹（[room_protocol.gd](../godot/scripts/net/room_protocol.gd)），上层规则代码零改动。

---

## 4. 长期架构守护（防止结构回退）

在 Phase 3–4 完成后，建议在 `godot/tests/unit/test_architecture.gd` 中增加约 40 行的轻量静态扫描测试，接入 `run_tests.gd` 每次自动运行：

1. **层间依赖扫描**：扫描 `godot/scripts/**/*.gd` 中的 `preload("res://...")` / `load("res://...")`：
   - 断言 `scripts/shared/rules/` 不引用 `scripts/shared/net/`、`scripts/server/`、`scripts/client/`、`scripts/debug/`；
   - 断言 `scripts/server/` 不引用 `scripts/client/`、`scripts/debug/`；
   - 断言 `scripts/client/playback/` 不引用 `scripts/client/ui/`；
   - 断言 `scripts/client/` 不存在对 `scripts/debug/` 的静态 `preload`。
2. **文件膨胀预警（软告警）**：对超过 600 行的非测试脚本输出提示，避免新的上帝脚本悄然形成。
3. **工单命名约束**：在文档规范中明确，测试与脚本按**能力/领域**命名，不在代码文件名中带入工单号。

---

## 5. 执行安全策略与验收清单

### 5.1 批量迁移防错要点
- **全程用 `git mv`**：保留文件 Git 历史，确保 `git log --follow` 可追溯。
- **成对移动 `.uid`**：Godot 4.7 依赖 `.gd.uid` / `.gdshader.uid` 维护资源 UID，迁移时脚本与 `.uid` 必须同路径移动。
- **路径替换脚本化**：Phase 3 与 Phase 4 涉及较多 `res://scripts/...` 替换，先编写一次性映射字典批量替换 `.gd`、`.tscn`、`.ps1`、`project.godot`，替换后用全文正则检查是否残留旧路径（如 `res://scripts/ui/`、`res://scripts/anim/`、`res://scripts/host/`、`res://scripts/net/`）。
- **先跑 `--import` 再跑测试**：每次移动目录后第一时间执行 `godot --headless --path godot --import`，让引擎校验全部资源/脚本/Shader 引用无报错。

### 5.2 每阶段必跑验收门禁

每个 Phase 提交前，均需从仓库根目录按顺序执行以下命令且全部零报错：

```powershell
# 1. 重建导入缓存，校验场景与资源引用无断链
godot --headless --path godot --import

# 2. 全量单元测试与 UI/演出/数据完整性检查（含 0 runtime errors, 0 orphan nodes）
godot --headless --path godot --script res://tests/run_tests.gd

# 3. 本机双人整局回放（Phase 1 改名后使用新路径）
godot --headless --path godot --script res://tests/integration/run_local_journey_smoke.gd -- --journeys

# 4. 多人模拟、超时矩阵与主场景核验（Phase 1 改名后）
.\scripts\verify\check-multiplayer.ps1

# 5. 独立房间服与双端联调（含断线超时）
.\scripts\verify\check-room.ps1

# 6. Debug / Release 导出隔离校验（Phase 4 改动构建脚本后必跑）
.\scripts\verify\check-export-isolation.ps1
.\scripts\build\build-room.ps1 -Target All
```

---

## 6. 建议执行节奏

| 阶段 | 预计改动范围 | 风险等级 | 建议方式 |
|---|---|---|---|
| **Phase 1** 外围/文档/脚本/测试命名 | `docs/`、`scripts/`、`godot/tests/`、`README.md` | 低 | 独立 PR，不改一行游戏运行时逻辑 |
| **Phase 2** `main.gd` 拆分为 4 个协作者 | `godot/scripts/main.gd` + 4 个新协作者 | 中低 | 独立 PR，先拆最独立的 `window_fit` / `audio_director`，再拆 `overlay_coordinator` / `input_router` |
| **Phase 3** `ui/` 领域拆分 + `shaders/` + `anim/` 解耦 | `godot/scripts/ui/`、`anim/`、`scenes/*.tscn` | 中 | 独立 PR，脚本化批量替换路径 + `--import` + 全量测试 |
| **Phase 4** `shared / client / server` 端侧归位 + 构建脚本简化 | `scripts/host/`、`net/`、`data/`、`rules/`、`build-room.ps1` | 中 | 独立 PR，全量跑通双端导出与隔离校验 + 接入 `test_architecture.gd` |
