# Godot 项目结构与可维护性重构方案

> **阶段 1–5 已完成。** [当前目录](guides/game-rules.md#24-godot-项目目录) · [阶段 1](#阶段-1-验收记录) · [阶段 2](#阶段-2-验收记录) · [阶段 3](#阶段-3-验收记录) · [阶段 4](#阶段-4-验收记录) · [阶段 5 验收记录](#阶段-5-验收记录) · [复测命令](#验收步骤)

共用规则、客户端与房间服已按目录分离，主场景、工具和测试完成拆分。历史媒体外移和规则数据分片保留为单独评估项。

## 实施顺序

| 阶段 | 独立交付内容 | 合入前最重要的证据 |
|---|---|---|
| 1 · 基线与检查 | 在现有目录建立依赖检查、导出清单和行为基线 | 能检出越界引用、漏打资源和错误打包，当前版本通过完整回归 |
| 2 · 双端目录与构建 | 先建立 `shared/`、`client/`、`server/`，同步调整导出与验证脚本 | 客户端和房间服能从独立副本导出，实际 Windows 包通过联机验证 |
| 3 · UI、演出与美术 | 消除公共组件对业务的反向依赖，再按领域迁移，独立存放 Shader | 全部映射有归属，公共层无业务反向引用，隔离工程能加载所有 Shader |
| 4 · 主场景拆分 | 按窗口、音频、弹层、输入依次迁出状态和行为 | 换席、回座、重开、快捷键和演出时序保持一致 |
| 5 · 工具、测试与文档 | 按能力命名，分开纯规则和场景测试，区分在办与归档文档 | 新入口、日志解析、文档链接和历史证据可用 |
| 6 · 按需立项 | 历史媒体外移、规则数据分片分别决策 | 有明确收益、回退路径和独立验收后再开始 |

阶段 1–5 各用独立 PR 或一组可单独回退的提交。目录移动、路径替换、对应构建脚本和当前使用说明在同一提交内生效。每阶段合入前执行完整验收。阶段内按改动范围先跑针对性检查。出现回归先在当前阶段解决，避免跨阶段叠加路径和逻辑变更。

## 保持不变的行为与边界

- **对局。** 本机双人和 2–4 席独立房间服继续共用同一套 GDScript 规则。保留随机数消耗顺序、动作授权、拒绝回滚、按席位裁剪、断线接管、重开和新局首手。UI 只能提交动作或在独立副本上预览。
- **联机。** 阶段 1–5 保持两份 [JSON](../godot/data/)、[协议版本与指纹算法](../godot/scripts/shared/net/room_protocol.gd)、证书和线上 `ops/room/` 不变。基线协议为 `1`，内容指纹为 `75d0da583dab5bcb833f49d1ad777815d7e2130a3d9acf53a31cd7eaf6322901`。验收只使用本机回环服务，不部署或重启公网服务。
- **场景。** 保留 `res://scenes/main.tscn`、`res://scenes/room_server.tscn`、主场景节点路径、`GameClient` 单例名和 `res://tests/run_tests.gd` 入口。资源文件移动时一起移动已有的同名 `.uid`。
- **调试隔离。** 仅编辑器和 Debug 包的本机双人可修改状态。正常 Release 客户端和房间服不携带调试脚本、测试脚本或私钥。联机对局中 F3 与状态修改调用始终无效。
- **范围。** 本轮不改玩法、卡池、画面设计或美术音频文件，不增加平台功能，不重写 Git 历史。目录数量和文件行数用于发现维护热点，不能替代行为验收。

## 阶段 1 · 建立检查与基线

### 1.1 记录可复现的起点

在干净的检出目录运行[验收步骤](#验收步骤)，记录提交号、Godot 和导出模板版本、实际命令、耗时、报告路径和产物校验值。WO24 在 Windows x64、Godot 4.7.2 下的结果用于对照。

| 范围 | 已有基线 | 迁移中需核对 |
|---|---|---|
| 主测试 | 6,772 项，0 失败、0 运行错误、0 孤立节点 | 保留原覆盖，新增架构测试单列。若拆分后计数变化，逐项说明迁移关系 |
| 内容 | 179 个内容 ID，114 个处理器 | 核对声明、引用、注册、数值、素材及两端指纹 |
| 本机双人 | 12 局，重开前 33,023 次操作，两席各胜 6 局 | 对照每个种子的胜席、步数、换手和新局第一手 |
| 多人模拟 | 2、3、4 席各两局，共 17,667 次接受操作 | 对照各局动作、状态和视图摘要，覆盖四个胜席、各人数交易确认及房主重开 |
| 超时 | 25 个阶段、1,607 个样本，705 次推进、902 次保持 | 保留拒绝、旁观席、秘密提交和真实 30 秒断线回座检查 |
| 导出 | Windows 客户端、Windows 和 Linux 房间服，另有 5 种 Windows 调试隔离组合 | 分别检查产物内容和运行行为。Linux 包的导出记录与 Linux 实机验证分开写 |

固定 [journey_policy.gd](../godot/tests/support/journey_policy.gd) 中的种子和决策策略。基线和迁移后都保留 `simulation.json`、每局 JSONL 与主场景日志。若相同输入出现差异，从第一处不同的动作或状态开始定位，避免用换种子或放宽断言消除失败。

### 1.2 依赖检查从第一阶段开始生效

[依赖检查](../godot/tests/unit/test_architecture.gd)已接入 `run_tests.gd`。检查范围限定在 `res://` 内，使多人验证副本也能运行。仓库根目录的脚本、文档和正式包清单由[外部验证脚本](../scripts/verify/check-refactor.ps1)检查。

阶段 1 先按原有文件映射逻辑角色。阶段 2 起按 `scripts/shared/`、`scripts/server/`、`scripts/client/` 与 `scripts/debug/` 判断归属，其他脚本目录即使没有对外引用也会报错。阶段 3 调整客户端内部映射，阶段 5 已把检查移入 `tests/unit/`。

1. 收集 `.gd` 的 `preload`、`load`、`extends` 和 `class_name` 声明。建立类名到脚本的索引，检查跨模块继承、类型标注和构造调用。同步检查 `.tscn`、`.tres` 的外部资源，以及 `project.godot` 的启动场景和 Autoload。
2. 用相对路径归一化后的目标判断所属模块。区分注释、字符串和真实依赖。动态拼接路径、通过单例或节点查找的调用，列出已知入口并用实际加载测试补足。静态扫描无法证明所有运行路径都可用。
3. 对已有的目录级双向引用列出具体来源和移除阶段。新增违规立即失败，迁移到目标目录后删除对应例外。错误信息包含来源文件、行号、目标和违反的规则。
4. 给检查器增加小型正反例，覆盖共用层引用客户端、房间服通过场景引入美术、客户端静态加载调试脚本，以及合法的开发版动态加载。用测试样本验证失败路径，避免把故意损坏的资源放进正式工程。

### 1.3 先补齐导出验证

[正式构建](../scripts/build/build-room.ps1)、[多人模拟](../scripts/verify/check-multiplayer.ps1)和 [Windows 导出隔离](../scripts/verify/check-export-isolation.ps1)共用[文件分类与复制逻辑](../scripts/build/project-files.ps1)。阶段 2 已将 `Get-DiceboundFileRole` 切换到目录判断，并同步调整必需文件、探针注入、[包外清单](../scripts/build/inspect-pack.gd)的校验规则与回归反例。

- 三个脚本共享相对路径复制和必需文件校验逻辑，分别保留各自的清单。记录复制前后的相对路径，检查缺项和禁止项。避免复制整个 `godot/` 后依赖排除规则补救。
- 对正式包另做内容检查。从包外运行检查脚本，读取最终 PCK 的资源清单，识别编译映射和导入资源，核对入口、关键资源及禁止项。检查器与临时探针不得随正式包分发。
- 保留 Windows 隔离测试的 Debug、标准 Release、故意带调试脚本的测试 Release 三种样本。后两种各跑普通启动和 `--dev-tools` 启动，共五种组合。最后一种样本验证即使脚本存在，运行时仍拒绝修改。它只用于测试。
- 先在原路径跑通，再改目录。任何关键文件缺失、Autoload 注入未匹配、日志缺少成功标记、报告缺失或进程异常退出都应判失败。

### 阶段 1 验收记录

2026-12-15 在 Windows x64 使用 PowerShell 7.7、Godot 4.7.2 Steam 编辑器和 `4.7.2.stable` 导出模板。基线为 `6417a1e`，检查器为 `a4bdb1e`，构建与隔离验证为 `9200ff3`。后两次提交的 `godot/` 目录完全相同。本机整局使用检查器提交，其余复验使用构建提交。所有运行均从独立检出目录开始。

| 验收组 | 基线耗时 | 复验耗时 | 复验结果 |
|---|---:|---:|---|
| 导入 | 13 秒 | 9 秒 | 两份验证副本均完成独立导入，无需原工作区缓存 |
| 主测试、场景与源码联机 | 164 秒 | 172 秒 | 主测试从 6,772 项增至 6,789 项，新增 17 项架构检查。扫描 124 个文件，0 违规、0 失败、0 运行错误、0 孤立节点。调试、事件和商栈、有声和静音演出、双进程开局、重连及超时通过 |
| 本机双人 | 375 秒 | 401 秒 | 12 局的种子、胜席、回合、操作和换手次数逐局一致，两席各胜 6 局，重开及下一手通过 |
| 多人模拟 | 205 秒 | 223 秒 | 6 份 JSONL 的 SHA-256 均与基线相同，含每手动作、接受结果、状态和视图摘要。25 阶段 1,607 个超时样本中 705 次推进、902 次保持。协议与内容指纹未变 |
| 三端导出、包联机与隔离 | 120 秒 | 131 秒 | 三个 PCK 内容和压缩包校验值通过。导出 Windows 服务端与客户端 PCK 完成双进程联机、30 秒超时及回座。5 种隔离组合通过。Linux 只验证导出及包内容，未在 Linux 主机运行 |

各组有并行运行，耗时用于估算复测时间。完整运行命令见[验收步骤](#验收步骤)，未执行公网部署。归档文件含时间等元数据，以下校验值仅用于核对本次产物。行为比较使用[固定种子与轨迹摘要](work-orders/reference/refactor/phase1.json)。

| 输出 | PCK 逻辑资源数 | 基线压缩包 SHA-256 | 复验压缩包 SHA-256 |
|---|---:|---|---|
| Windows 客户端 | 288 | `03b547d4bbe97d6a1080d7cde8651036be29dfc49dec3aafe7bbb8536d56ea07` | `50f68371a603196016ad589130a8de8ad1a0a90dfc049e40355bc3271ae28f1f` |
| Windows 房间服 | 51 | `f4350dca14c96819f44e9cffa1263f35f1861db022232a1ac2b348052fa329d6` | `88518e78f949dfcbea25f2c02e44801e5b37dcbfc5550cc450c9a90f47df518c` |
| Linux 房间服 | 51 | `ef7442527cbd177fc5b07c480c22d0c421b2aa36f831a3cc3573c859bdcf1e67` | `4dec750507b57cd171cce0051a48bfb56ac038b5bccb94945bc87bef73fa7a10` |

本次本机记录在 `builds/checks/refactor-1-20261215/`。`baseline/` 保存原始基线，`candidate/` 保存本机整局，`validation/` 汇总复验日志、`multiplayer/simulation.json`、逐局 JSONL、`isolation/report.json` 和 `packages/` 中的复制及 PCK 清单。原始日志和包不提交。以下复核命令使用阶段 1 的 `6b59b70` 检出目录和对应的旧路径清单。

```powershell
$checks = '.\builds\checks\refactor-1-20261215'
.\scripts\check-refactor.ps1 -RunDirectory "$checks\validation" -BaselineDirectory "$checks\baseline"
```

**已验证的失败路径。** 清单反例包括漏掉 Shader、混入测试或调试脚本、服务端带美术、编译后混入服务端文件、私钥后缀、错误启动场景、探针注入失败和缺少成功标记。另在临时副本改动一条已拒绝动作，比较脚本定位到 `game-2-26.jsonl` 第 3 行。

**后续迁移注意事项。** `pixel_sprites.gd`、`shop_art.gd`、`map_event_art.gd` 使用运行时路径查找美术，调试入口见 `DEBUG_LOADS`。移动这些文件时仍需实际加载。阶段 3 已移除 `TEMPORARY_EDGES`，特效引用按目录检查。阶段 4 已将手牌和阶段操作的派发入口改为主场景注入。

## 阶段 2 · 先落地双端目录和构建

### 2.1 目标结构

以下是阶段 4 完成后的结构。界面子目录及其职责见[项目目录](guides/game-rules.md#24-godot-项目目录)。

```text
godot/
├── project.godot
├── assets/                     美术、字体、音频
├── data/                       两份 JSON 和客户端公钥证书
├── scenes/                     主场景、界面子场景、独立房间服入口
├── shaders/                    客户端 Shader
├── scripts/
│   ├── shared/
│   │   ├── data/               数据加载
│   │   ├── rules/              规则与 content/ 处理器
│   │   ├── session/            LocalGame
│   │   └── net/                RoomProtocol、RoomTLS
│   ├── server/                 RoomHost、房间目录、WebSocket 服务和启动入口
│   ├── client/
│   │   ├── main.gd             主场景装配
│   │   ├── app/                窗口、音频、弹层、输入协调
│   │   ├── net/                GameClient
│   │   ├── session/            LocalHost
│   │   ├── playback/           事件队列、时序和视觉状态
│   │   ├── audio/              音效与配乐播放
│   │   └── ui/                 美术、通用控件、业务界面和特效
│   └── debug/                  仅用于本机开发调试
└── tests/                      测试入口、公共工具及各类用例
```

### 2.2 目录迁移表

表中路径相对 `godot/scripts/`。先整目录移动，保持原类名、节点结构和行为。此阶段暂不拆文件。

| 阶段 1 路径 | 阶段 2 路径 | 归属 |
|---|---|---|
| `data/`、`rules/` | `shared/data/`、`shared/rules/` | 双端共用，保留 `rules/content/` |
| `host/local_game.gd` | `shared/session/local_game.gd` | 规则会话 |
| `net/room_protocol.gd`、`net/room_tls.gd` | `shared/net/` 下同名文件 | 协议与 TLS 工具 |
| `host/room_host.gd` | `server/room_host.gd` | 仅独立服，现有 `server/` 其余脚本原位保留 |
| `host/local_host.gd` | `client/session/local_host.gd` | 本机双人 |
| `net/game_client.gd` | `client/net/game_client.gd` | 客户端单例 |
| `main.gd` | `client/main.gd` | 客户端主入口 |
| `ui/`、`anim/` | `client/ui/`、`client/anim/` | 临时保持原内部布局，阶段 3 再拆分 |
| `debug/` | 保持原位 | 更新对共用层和客户端的引用 |

`RoomHost` 按**当前发布形态**归入服务端。若以后 Steam 房主需要在客户端运行同一份房主逻辑，再把与传输无关的部分移到 `shared/session/`，客户端仍不得直接依赖 `server/`。

### 2.3 依赖方向

箭头从调用方指向依赖方。图中展示主要路径，以下边界由测试持续检查。

```mermaid
flowchart LR
    Server["server"] --> Wire["shared/net"]
    Server --> Game["shared/session"]
    Client["client/net + session"] --> Wire
    Client --> Game
    Wire --> Game
    Game --> Rules["shared/rules"]
    Rules --> Data["shared/data"]
    Main["client/main + app"] --> Client
    Main --> UI["业务界面"]
    Main --> Audio["client/audio"]
    Main --> Playback["client/playback"]
    UI --> Effects["ui/effects"]
    UI --> Common["ui/common"]
    UI --> Art["ui/art"]
    UI --> Playback
    UI --> Rules
    Effects --> Common
    Effects --> Playback
    Common --> Art
    Common --> Playback
    Effects --> Art
    Art --> Data
    Audio --> Playback
```

- `shared/` 只依赖共用代码和规则数据。禁止引用客户端、服务端、调试工具、测试和表现资源。`shared/rules/` 不回调会话或网络层。
- `server/` 只依赖自身和 `shared/`。`client/` 不引用 `server/`。开发调试例外限于 `GameClient` 与本机菜单已有的动态加载入口，保留构建类型和本机对局检查，禁止静态预加载。
- `client/playback/` 不引用 UI、音频或网络。`client/audio/` 可以读取演出状态，不引用 UI 控件。`ui/art/`、`ui/common/` 和 `ui/effects/` 不依赖业务目录。
- 客户端可读取规则查询和展示数据。`equipment_preview.gd` 在副本上调用装备与折价逻辑，必须保留原玩家、事件和随机游标不变的测试。动作仍经 `GameClient` 与房主提交。

### 2.4 同一提交内更新所有构建入口

| 使用方 | 工程副本必须包含 | 必须排除或单独处理 |
|---|---|---|
| 正式房间服 | 两份 JSON、`scripts/shared/`、`scripts/server/`、`scenes/room_server.tscn`，单独生成服务端项目配置 | 禁止客户端、`GameClient`、界面场景、`assets/`、`shaders/`、调试、测试和私钥 |
| 正式客户端 | 两份 JSON、`data/room_server.pem`、`scripts/shared/`、`scripts/client/`、客户端场景、`assets/`，阶段 3 起含 `shaders/` | 禁止 `scripts/server/`、`scenes/room_server.tscn`、调试、测试和私钥。保留字体许可与默认连接地址 |
| 多人验证副本 | `project.godot`、`assets/`、`data/`、`scripts/`、`scenes/`、`tests/`，阶段 3 起含 `shaders/` | 独立导入，禁止复用本机 `.godot/` 缓存 |
| 导出隔离副本 | 客户端工程、临时探针、按样本需要加入的调试代码，阶段 3 起含 `shaders/` | 探针注入只发生在临时副本，检查其实际复制位置与 Autoload 路径一致 |

- 更新 [project.godot](../godot/project.godot) 的 `GameClient="*res://scripts/client/net/game_client.gd"`、主场景根脚本及所有场景外链。同步更新导出隔离脚本中用于插入探针的匹配字符串，并断言恰好匹配一次。
- 正式构建以顶层目录决定脚本归属。服务端入口仍单独选择。客户端复制场景时排除房间服入口。保留 JSON 和公钥的导出过滤规则。
- 阶段 2 的 Shader 随 `client/ui/` 一起打包。阶段 3 起上表的三个客户端相关副本均要求 `shaders/`，目录或必需文件缺失即失败。新增 `client/app/` 后无需再改脚本白名单。
- 批量迁移先列出旧路径与新路径的逐文件映射，检查目标冲突。用 `git mv` 移动源码和 UID，更新 `.gd`、`.tscn`、`.tres`、`project.godot`、PowerShell、美术导入脚本、测试及现行文档。检查旧路径残留和孤立 UID，再从干净副本导入。

### 阶段 2 验收记录

2026-12-15 从 `6b59b70` 开始迁移，验收记录与迁移在同一提交。使用 Windows x64、PowerShell 7.7、Godot 4.7.2 Steam 和 `4.7.2.stable` 模板，从暂存区导出独立副本验证。`godot/scripts/` 的 Git 树为 `7ddb58d1d6a12f504ab98a2e8222c39a40700191`。共移动 116 个脚本和 Shader 及对应的 116 个 UID。逐文件比对确认运行代码仅更新路径，全部 122 个 UID 原值保留且无重复。

| 验收组 | 耗时 | 结果 |
|---|---:|---|
| 独立导入 | 9 秒 | 无旧缓存的副本首次导入通过 |
| 主测试、场景与源码联机 | 171 秒 | 新增 7 项跨端依赖与目录归属反例，共 6,796 项，0 失败、0 运行错误、0 孤立节点。扫描 124 个文件，0 违规。调试、事件、商栈、演出及静音、双进程开局、断线回座通过 |
| 本机双人 | 405 秒 | 12 局共 33,023 次操作，两席各胜 6 局，逐局种子、胜席、回合、步数和换手次数与基线一致，重开及首手通过 |
| 多人模拟 | 228 秒 | 164 项房主检查，6 局共接受 17,667 次操作，6 份 JSONL 与原始基线逐字节一致。25 阶段 1,607 次超时中 705 次推进、902 次保持。协议和指纹未变 |
| 导出、包联机及隔离 | 130 秒 | 三个 PCK 按迁移表还原后逻辑资源清单与阶段 1 一致。Windows 导出房间服与客户端 PCK 通过双进程联机、真实 30 秒超时和回座。5 种调试隔离组合通过 |
| 额外 TCP 回放 | 90 秒 | 在原工作区用 `run_room_replay.gd` 重放基线 `game-2-26.jsonl`。两席接受 1,157 次操作，胜席、重开和下一手通过 |

| 本次产物 | PCK 逻辑资源数 | 压缩包 SHA-256 |
|---|---:|---|
| Windows 客户端 | 288 | `9019a63d8af5e08ffd532d6349f756e358890a58cc34d76e28ecab3b8e8f8d34` |
| Windows 房间服 | 51 | `ef6063f27c3330a148194997746fc2aca514c2588975fbaa1ddd665100156d5f` |
| Linux 房间服 | 51 | `fde1920a441fd5f03898a10b6ec4726db92b82d0d237edb5c1749fcf611fa392` |

各组并行计时。Linux 仅验证导出和包内容，未在 Linux 主机运行。所有联机验证使用本机回环，未部署或重启公网服务。原工作区首次导入时，旧缓存仍引用迁移前的 `GameClient`。再次执行 `--headless --import` 后导入和主测试均通过，未提交缓存或导入器产生的素材配置差异。

本机日志、清单和包位于 `builds/checks/refactor-2-20261215/validation/`，原工作区复测日志在同级 `workspace/`。完整运行方式见[验收步骤](#验收步骤)。以下命令需要阶段 2 的 `64adfd5` 检出目录，使用当时的路径与隔离报告格式。

```powershell
.\scripts\check-refactor.ps1 -RunDirectory '.\builds\checks\refactor-2-20261215\validation' `
    -BaselineDirectory '.\builds\checks\refactor-1-20261215\baseline'
```

## 阶段 3 · 整理 UI、演出与美术

### 3.1 先处理依赖，再移动文件

阶段 2 的 `ui/` 与 `anim/` 在目录层面双向引用。阶段 3 将特效放入界面层，保留独立于 UI 的事件队列、播放控制器与视觉状态。以下记录迁移前的耦合及解决方式。

| 现有耦合 | 处理方式 | 验证点 |
|---|---|---|
| `item_choices.gd` 为取装备图标引用 `trade_side.gd` | 把 `TradeSide.equipment_icon` 的图集查找和分类回退移入 `ui/art/shop_art.gd`，交易和物品选择共用 | 有图、缺图回退、暗牌和选中状态 |
| `item_choices.gd`、交易、商栈和战斗共用 `phase_modal.gd` | 将 `phase_modal.gd`、`reward_modal.gd` 和其依赖 `pve_loot_cards.gd` 一起放入 `common/` | 弹层继承、物品说明、领奖和最小化恢复 |
| `loss_picker.gd` 依赖商栈美术和装备预览 | 与 `equipment_preview.gd` 一起归入结算弹层，图标通过公共美术层取得 | 战败代价、满槽换装预览，预览不改变对局 |
| `casino_wheel.gd` 引用 `journey_art.gd`，后者又引用 `shop_art.gd` | 两个美术提供者一起归入 `art/`。主题与基础图集也在这一层，避免基础图集回引通用控件 | 商栈、轮盘、事件和成长卡片可独立渲染 |
| `event_audio.gd` 直接读取 `RollFace.LAND_AT` | [VisualState.ROLL_LAND_AT](../godot/scripts/client/playback/visual_state.gd) 统一定义落骰进度 `0.32`，骰面、战报、攻防面板和音效共用 | 各倍速下落骰和音效同步，跳过后无重复音效 |

`inspect/` 复用棋盘的地图用牌、阶段进度和战斗场景展示。`map_event/` 复用弹层路由。这三条跨业务目录的单向依赖记录在[依赖检查](../godot/tests/unit/test_architecture.gd)的 `UI_DEPENDENCIES` 中。反向引用及其他业务目录间的直接引用会触发检查，场景外链也按所属界面判断。

### 3.2 演出和 Shader 迁移

从阶段 2 的 `scripts/client/anim/` 拆出以下八个文件。目标路径相对 `godot/scripts/client/`。

| 目录 | 原文件 | 负责内容 |
|---|---|---|
| `playback/` | `event_queue.gd`、`playback_controller.gd`、`visual_state.gd` | 队列、时序、表现快照 |
| `audio/` | `battle_music.gd`、`loop_audio.gd`、`event_audio.gd` | 战斗音乐、循环播放和事件音效 |
| `ui/effects/` | `opening_deal.gd`、`scroll_cast.gd` | 持有卡牌控件和图集的发牌、出牌演出 |

将 `battle_landscape.gdshader`、`board_shade.gdshader`、`impact_flash.gdshader`、`map_landscape.gdshader`、`trail_surface.gdshader` 及配套 UID 移至 `godot/shaders/`。同时更新以下位置。

- [inspect_overlay.tscn](../godot/scenes/inspect_overlay.tscn) 直接引用战斗背景 Shader。另查 `battle_scenery.gd`、`mountain_board.gd`、`battle_combatant.gd`、`map_scenery.gd` 和 `map_trail.gd`。
- 检查 `main.tscn`、`battle_panel.tscn`、`inspect_overlay.tscn` 和 `lobby_drawer.tscn` 的脚本与资源引用，以及 [import-shop-art.gd](../scripts/art/import-shop-art.gd) 对 `shop_art.gd` 的预加载。
- 更新阶段 2 的副本清单，验证正式客户端、多人模拟、导出隔离均能独立导入，房间服没有 Shader。桌面启动后检查棋盘、路线、战斗背景、命中闪光和敌人检视。

### 3.3 原 UI 目录的 55 个脚本

下表每个文件只出现一次。目标目录相对 `godot/scripts/client/ui/`。`effects/` 的两个文件来自原 `anim/`，不重复计入。

| 目标目录 | 数量 | 文件 |
|---|---:|---|
| `art/` | 4 | `ui_theme.gd`、`pixel_sprites.gd`、`shop_art.gd`、`journey_art.gd` |
| `common/` | 7 | `scroll_card.gd`、`hand_rail.gd`、`roll_face.gd`、`item_choices.gd`、`phase_modal.gd`、`reward_modal.gd`、`pve_loot_cards.gd` |
| `lobby/` | 4 | `lobby_screen.gd`、`lobby_scenery.gd`、`waiting_room_panel.gd`、`local_game_menu.gd` |
| `board/` | 12 | `mountain_board.gd`、`board_camera.gd`、`board_controls.gd`、`board_icons.gd`、`map_scenery.gd`、`map_trail.gd`、`map_scroll_use.gd`、`movement_picker.gd`、`roster_panel.gd`、`journal_panel.gd`、`stage_progress.gd`、`travel_banner.gd` |
| `battle/` | 8 | `battle_panel.gd`、`battle_combatant.gd`、`battle_duel.gd`、`battle_opening.gd`、`battle_scenery.gd`、`battle_journal.gd`、`giant_arena.gd`、`dragon_strike.gd` |
| `shop/` | 5 | `shop_casino_overlay.gd`、`shop_card.gd`、`shop_counter.gd`、`shop_scenery.gd`、`casino_wheel.gd` |
| `trade/` | 2 | `trade_overlay.gd`、`trade_side.gd` |
| `map_event/` | 3 | `map_event_overlay.gd`、`map_event_art.gd`、`map_event_results.gd` |
| `inspect/` | 4 | `inspect_overlay.gd`、`inspect_combat.gd`、`inspect_enemy_stats.gd`、`inspect_inventory.gd` |
| `overlays/` | 6 | `phase_overlay_router.gd`、`outcome_overlay.gd`、`loss_picker.gd`、`equipment_preview.gd`、`growth_card.gd`、`final_standings.gd` |

### 阶段 3 验收记录

2026-12-15 从 `64adfd5` 开始迁移，验收记录与迁移在同一提交。使用 Windows x64、PowerShell 7.7、Godot 4.7.2 Steam 和 `4.7.2.stable` 模板。`godot/scripts/` 的 Git 树为 `5382c9ae7f5edf7e8bb922c55faa472076fdcfb0`。55 个原 UI 脚本、8 个原 `anim/` 脚本和 5 个 Shader 均与各自 UID 一起迁移。全部 122 个 UID 与阶段 2 一致。共用层、房间服、规则数据、美术与音频资源未改动。

迁移前先独立验证装备图标回退和落骰同步。新增测试起初将掷骰中的隐藏标签误判为横线，按控件实际可见性修正断言后 6,804 项通过。迁移后再从暂存区导出独立副本，按[验收步骤](#验收步骤)复测。各组并行计时。

| 验收组 | 耗时 | 结果 |
|---|---:|---|
| 独立导入 | 8 秒 | 无旧缓存的副本首次导入通过，原工作区也完成重新导入和主测试 |
| 主测试、场景与源码联机 | 172 秒 | 6,814 项通过，比阶段 2 增加 3 项图标检查、5 项落骰检查和 10 项依赖反例。扫描 124 个文件，0 违规、0 运行错误、0 孤立节点。有声、静音、调试、事件、商栈及回环联机通过 |
| 本机双人 | 422 秒 | 12 局共 33,023 次操作，两席各胜 6 局，逐局结果与基线一致，重开与新局首手通过 |
| 多人模拟 | 247 秒 | 164 项房主检查，6 局共接受 17,667 次操作，逐局 JSONL 与基线逐字节一致。25 阶段 1,607 个超时样本中 705 次推进、902 次保持，协议和内容指纹未变 |
| 导出、包联机与隔离 | 136 秒 | 按迁移表比对三个 PCK，逻辑资源和打包数据与阶段 2 一致。5 种隔离组合均能加载全部 5 个 Shader，两个房间服均未携带 Shader。Windows 导出包通过双进程开局、真实 30 秒超时与回座 |

**桌面画面对照。** 在阶段 2 和阶段 3 的独立副本上分别运行 `run_presentation_smoke.gd`，以 `--scroll-casts` 和 `--giant-battles --double-speed` 配合 `--captures=<目录>` 保存截图。76 对截图中 74 对逐字节一致。两张首领入口图只在骰子的循环光晕处有差异。加入引擎参数 `--fixed-fps 60` 重跑首领场景后，含这两张在内的 68 对全部一致。覆盖棋盘、路线、出牌、战斗背景、受击、首领检视和结算。迁移后另跑商栈 313 项、地图事件 330 项、战斗控件 116 项，全部通过。商栈美术导入脚本通过 `--check-only`，未重新生成素材。

| 本次产物 | PCK 逻辑资源数 | 压缩包 SHA-256 |
|---|---:|---|
| Windows 客户端 | 288 | `0f95a84ce132a805f3ab87171e8a052e2953e5120c1035dec74db9ba554fb7d3` |
| Windows 房间服 | 51 | `39f42def902325922234b652bc201d139ccf287b8a0024b38bff51257df84ad2` |
| Linux 房间服 | 51 | `6780c502ae246fec2d4e772e3b2a908fb5be1d3befbdd20a91d31ceaaa466042` |

Linux 仅验证导出与包内容。联机验证均为本机回环，未部署或重启公网服务。`builds/checks/refactor-3-20261215/` 下的 `validation/` 保存日志与包，`visual/`、`fixed/` 保存截图，`audit/` 保存截图和清单比对结果。可用以下命令复核本次回归。

```powershell
.\scripts\check-refactor.ps1 -RunDirectory '.\builds\checks\refactor-3-20261215\validation' `
    -BaselineDirectory '.\builds\checks\refactor-1-20261215\baseline'
```

## 阶段 4 · 拆分主场景职责

[main.gd](../godot/scripts/client/main.gd) 从阶段 3 的 1,023 行、61 个方法缩减到 579 行、39 个方法。主场景保留房间快照、屏幕切换、通知、菜单生命周期和演出推进。输入与弹层通过只读回调取得当前快照，避免另存一份可能过期的房间状态。

### 4.1 四次小步提取

先在原场景上跑通新增行为用例，再按下表顺序迁出实现，每次用独立副本复测。四个模块位于 [scripts/client/app/](../godot/scripts/client/app/)，通过控件引用、信号和回调配合。

| 顺序与模块 | 迁出的职责 | 保留的调用约定与验证 |
|---|---|---|
| 1. [window_fit.gd](../godot/scripts/client/app/window_fit.gd) | `fit` 处理初始尺寸和居中，`fill` 处理整数缩放，`toggle_fullscreen` 切换显示模式 | 主场景逐帧调用 `fill`。覆盖 960×540、1280×720、1920×1080、非整数倍窗口和 F11 |
| 2. [audio_director.gd](../godot/scripts/client/app/audio_director.gd) | 管理大厅、篝火、区域、战斗和事件播放器，处理静音、切换、播放与重置。播放器仍挂在主场景下 | 配置读写继续经 `GameClient`。验证同屏按领先玩家选曲、首领战、峰顶两曲衔接、静音、跳过和重连 |
| 3. [overlay_coordinator.gd](../godot/scripts/client/app/overlay_coordinator.gd) | 挂在原 `OverlayHost` 上，管理四个决策弹层、最小化键、商栈检视上下文、战斗实例、恢复、遮罩与焦点 | 战斗面板与检视面板单独协调。验证领取前查看地图、商栈进背包、战斗检视、换席和回座后恢复正确待办 |
| 4. [input_router.gd](../godot/scripts/client/app/input_router.gd) | 全局按键分发、空格临时加速、地图选点的配置、校验、确认和取消 | `main.gd` 分别委托两个引擎回调，仅在返回 `true` 时消费事件。验证失焦释放空格、Esc 处理顺序和 F3 权限 |

### 4.2 主场景保留的工作

- 主场景组装节点、连接信号、处理大厅与房间生命周期、路由当前屏幕和通知。`_input` 与 `_unhandled_key_input` 分别委托，不能合并为一个回调或让两个节点同时消费一次按键。
- `_process` 统一驱动演出。偏好倍速、菜单暂停、空格临时加速分开保存。长帧跨出战斗后恢复所选倍速。跳过时完成棋子落点、手牌交接、领奖和音效清理。
- `_clear_game_ui(keep_board, keep_event)` 继续作为重置入口，按原有顺序通知协作者。分别测试新局、离房、换席、同局回座，确保旧决策键和临时状态不会带到新局，回座时也不会重复发奖或重播事件。
- 测试通过 `main.audio`、`main.overlay_host`、`main.inputs` 和 `main.board_controls` 查看各模块的状态。选点、最小化、关闭检视优先使用输入事件和控件信号，覆盖实际绑定关系。

### 4.3 容易回归的交互

| 操作 | 预期行为 |
|---|---|
| 移动选点时按 Esc 或右键 | 只取消选点，同一次输入不能再打开菜单或提交动作 |
| 检视、战斗弹窗、地图工具打开时按 Esc | 按当前上下文先关闭最上层可取消内容，保留底层待办和焦点恢复路径 |
| 本机调试选择器打开时按 Esc | 先退出选择器，再次取消才关闭菜单。联机和 Release 无调试入口 |
| 同席同局断线回座 | 保留棋盘视角与事件水位，丢弃未提交的草稿，按最新快照恢复待办 |
| 切换操作席或重开同一种子的对局 | 清除旧席的手牌详情、选牌和最小化状态。新局即使首席和回合相同也重新初始化 |

[棋盘工具栏](../godot/scripts/client/ui/board/board_controls.gd)负责地区切换、手记与地区页签互斥、工具锁定。主场景根据播放、弹层、发牌和选点状态协调棋盘中央的可用空间，并保留跨屏通用样式和本机菜单生命周期。[手牌](../godot/scripts/client/ui/board/roster_panel.gd)和[阶段操作](../godot/scripts/client/ui/overlays/phase_overlay_router.gd)默认由主场景注入 `GameClient.dispatch`，已设置的测试回调会保留。依赖检查会拒绝业务界面直接查找或调用 `GameClient`。

### 阶段 4 验收记录

2026-12-15 从 `815e9fc` 开始拆分，验收记录与实现同一提交。使用 Windows x64、PowerShell 7.7、Godot 4.7.2 Steam 与 `4.7.2.stable` 模板。最终 `godot/scripts/` 的 Git 树为 `4aff55adc490c18ac1dc208af70a95d54f320b7d`。四个新增脚本各有独立 UID，主场景 66 个节点的名称和路径均未改变。

**分步检查。** 新的选点用例首次编译时缺少窗口变量。修正后，拆分前的主场景和四次提取后的独立副本均通过 6,830 项检查。棋盘工具归位并增加派发检查后为 6,833 项。最后仅扩展 `test_battle_pvp.gd`，复用战斗结束场景检查按住空格时的长帧。400 毫秒内前 350 毫秒以 2× 完成战斗，剩余 50 毫秒按 1× 推进旁白。完整测试副本和多人隔离副本最终均通过 **6,838 项**，比阶段 3 增加 24 项。架构扫描 128 个文件，0 违规、0 运行错误、0 孤立节点。

| 验收组 | 耗时 | 结果 |
|---|---:|---|
| 独立导入复测 | 8 秒 | 首次完整验收的编辑器进程在加载布局后以 `0xc0000005` 退出。保留原日志，同一份代码重建三个干净副本，导入分别用时 8、13、13 秒，均正常退出。原工作区也通过导入，异常原因未确定 |
| 完整回归的场景与源码联机 | 176 秒 | 6,833 项主测试，另有本机调试、地图事件、商栈、有声和静音演出。双进程开局、30 秒超时和回座通过 |
| 补充长帧用例后复测 | 34 秒、33 秒 | 仅测试文件有变化，分别在独立副本和多人隔离副本验证最终 6,838 项。另用桌面 `--window-fit` 确认 F11 切到 2880×1800 时画布为 960×600，回到 960×540 后恢复原尺寸 |
| 本机双人 | 443 秒 | 12 局共 33,023 次操作，两席各胜 6 局。逐局种子、胜席、回合、步数及换手与基线一致，重开和首手通过 |
| 多人模拟 | 255 秒 | 房主检查 164 项。6 局共接受 17,667 次操作，JSONL 与基线逐字节一致。25 个阶段的 1,607 次超时中 705 次推进、902 次保持。协议与内容指纹未变 |
| 导出、包联机及隔离 | 141 秒 | 客户端 PCK 只增加 `app/` 四个脚本，两个房间服的逻辑清单不变。Windows 导出客户端 PCK 与独立房间服完成双进程联机、断线接管和回座。五种调试隔离组合均通过 |

**桌面画面对照。** 两个阶段分别用 `--fixed-fps 60` 和 `--captures=<目录>` 运行 `run_presentation_smoke.gd` 的五组场景。出牌 8 对、巨型首领 68 对、战斗控件 39 对、商栈 27 对、地图事件 47 对，共 189 对截图的 SHA-256 全部相同。首领组额外指定 `--double-speed`。

| 本次产物 | PCK 逻辑资源数 | 压缩包 SHA-256 |
|---|---:|---|
| Windows 客户端 | 292 | `9e4cee23fd00ab8cd12313bb5351df32b6fd80cc4ab003bb6bd99ddc5bba7801` |
| Windows 房间服 | 51 | `5b1c931eb7e6cefe22178c2eb89a606572c19f931a27c2ef8ea562ce4e3678ab` |
| Linux 房间服 | 51 | `7ded20811d4e2e62d5f4eecf6dd86bbab6c6d91db57308b099fdf7269a299191` |

各组并行计时。Linux 仅验证导出和包内容，所有联机验证均使用本机回环，未部署或重启公网服务。本机记录位于 `builds/checks/refactor-4-20261215/`。`validation/` 保存完整回归、清单与压缩包，`steps/boundary/` 和 `final-multiplayer/` 保存最终主测试，`visual/hashes.json` 保存截图摘要，`import-exit/` 保存首次异常日志。完整运行方式见[验收步骤](#验收步骤)。

```powershell
.\scripts\check-refactor.ps1 -RunDirectory '.\builds\checks\refactor-4-20261215\validation' `
    -BaselineDirectory '.\builds\checks\refactor-1-20261215\baseline'
```

## 阶段 5 · 工具、测试和文档

阶段 1–4 记录中的命令对应各自的检出目录和日志格式。当前工程请使用下方的[复测命令](#验收步骤)。

### 5.1 仓库根目录工具

| 阶段 4 路径 | 当前路径 |
|---|---|
| `scripts/build-room.ps1` | `scripts/build/build-room.ps1` |
| `scripts/deploy-room.ps1` | `scripts/build/deploy-room.ps1` |
| `scripts/check-room.ps1` | `scripts/verify/check-room.ps1` |
| `scripts/check-wo16.ps1` | `scripts/verify/check-multiplayer.ps1` |
| `scripts/check-wo15-export.ps1` | `scripts/verify/check-export-isolation.ps1` |
| `scripts/check-refactor.ps1` | `scripts/verify/check-refactor.ps1` |
| `scripts/project-files.ps1`、`scripts/inspect-pack.gd` | `scripts/build/` 下同名文件，更新验证脚本的相对引用 |
| `scripts/pixelize_asset.py`、`scripts/enemy_art_specs.json` | `scripts/art/` 下同名文件 |
| `scripts/import-event-art.gd`、`scripts/import-giant-art.gd`、`scripts/import-shop-art.gd` | `scripts/art/` 下同名文件 |
| `scripts/deploy-remote.sh` | 原位保留旧调用的拒绝入口，仅更新提示中的 Godot 发布路径，继续以非零状态退出 |

脚本下移后统一从 `$PSScriptRoot` 向上两级解析根目录，避免依赖调用者的工作目录。同时更新阶段 1 新增的公共脚本、命令示例、美术工具的用法提示和所有现行文档。部署脚本只做路径检查，保留默认只读行为，不把上传和激活纳入重构测试。

### 5.2 测试按实际运行环境分组

保留 [完整入口](../godot/tests/run_tests.gd)，增加可单独运行的[单元入口](../godot/tests/unit/run_unit_tests.gd)。其余路径相对 `godot/tests/`。移入 `unit/` 的代码不能依赖主场景、窗口输入或真实网络连接。

| 阶段 4 脚本或职责 | 当前位置与处理方式 |
|---|---|
| `engine_errors.gd`、`journey_policy.gd`、`room_simulation.gd`、`scene_smoke.gd` | `support/`，另将 `test_battle_pve.gd` 中被多处复用的点击、悬停等工具抽到 `support/` |
| `test_architecture.gd`、`test_rules_core.gd`、`test_room_registry.gd` | `unit/` 下同名脚本 |
| `test_data_integrity.gd` | 数据、规则与处理器检查放 `unit/`。依赖图集、贴图和界面脚本的检查放 `ui/test_art_integrity.gd` |
| `test_room_host.gd` | 协议、授权、模拟时钟放 `unit/test_room_host.gd`。依赖场景、客户端、截屏和键盘输入的用例放 `ui/test_room_views.gd` |
| `test_local_game.gd` | 本机房主权限和重试用例移至 `unit/test_local_host.gd`。经主场景操作客户端的测试放 `integration/test_local_game.gd` |
| `test_m3a_phases.gd` | `ui/test_trade_and_outcome_ui.gd`，覆盖交易、弃牌、成长和终局 |
| `test_m3b_phases.gd` | `ui/test_shop_and_router_ui.gd`，覆盖行动栏、关门、赐福、宝箱、商栈和轮盘 |
| `test_m3c_phases.gd` | 事件选择、地图用牌和检视、弹层恢复分别由 `ui/test_event_choices.gd`、`ui/test_map_scroll_and_inspect_ui.gd`、`ui/test_overlay_restore.gd` 覆盖 |
| `test_battle_pve.gd` | `ui/test_battle_presentation.gd`、`ui/test_battle_pve.gd`、`ui/test_battle_hand.gd` 依次检查战场展示、结算与手牌交互 |
| `test_anim_playback.gd` | 时序和事件队列放在 `unit/test_playback_logic.gd`，依赖场景的演出留在 `ui/test_anim_playback.gd` |
| `test_main_screen.gd`、`run_tests.gd` | 大厅操作、节点绑定和客户端配置分别放在 `ui/test_lobby.gd`、`ui/test_scene_wiring.gd` 和 `integration/test_client_profile.gd` |
| 其余 `test_*.gd` | 保留名称移至 `ui/` |
| `run_wo14_smoke.gd` | `integration/run_local_journey_smoke.gd` |
| `run_wo15_smoke.gd` | `integration/run_local_debug_smoke.gd` |
| `run_wo16_smoke.gd` | `integration/run_multiplayer_sim.gd` |
| `wo15_export_probe.gd` | `integration/export_isolation_probe.gd` |
| 除主入口外的其他 `run_*.gd` | `integration/` 下同名文件，保留脚本之间的继承关系 |

一次更新所有调用者，特别核对以下三处。

1. `check-room.ps1` 的 `res://tests/integration/$name.gd` 动态路径及 `tests/integration/run_desktop_pair.gd` 的磁盘路径分别更新。客户端通过 `--main-pack` 加载正式资源，测试脚本仍在包外。
2. 隔离副本的探针路径和 `Probe` Autoload 均使用 `tests/integration/export_isolation_probe.gd`，成功标记为 `Isolation PASS`。正式包继续排除全部测试。
3. 多人脚本与 GDScript 统一使用 `Multiplayer report`、`Multiplayer simulation PASS`、`Godot tests`、`--room-captures`。保留 `-Capture`、`-OutputDirectory`、`-ReplayDirectory` 和 `simulation.json` 的既有用途。验证有截图、无截图与报告解析路径。

### 5.3 文档与历史证据

| 目标位置 | 内容与迁移规则 |
|---|---|
| `docs/guides/` | `GameRule.md` 改名为 `game-rules.md`，`godot-server.md` 改为 `server-and-deploy.md`，`content-extension.md` 保持原名。现行指南随代码同步维护 |
| `docs/work-orders/` | 保留进行中、待设计和待验收工单。当前包括 WO15.5 及音频方案、WO16、WO17、WO20–WO22 和 WO23 |
| `docs/godot-migration.md` | 保留现有入口作为项目索引，链接现行指南、在办工单与已完成记录。重构期间本方案保持当前路径 |
| `docs/design/` | 保留像素设计源稿和资源说明 |
| `docs/archive/drafts/`、`docs/archive/specs/` | 归类 `寰宇之剑.md`、`新卷轴grok.md`、`buff.md`、`newCard.md`、`手牌UI重构.md`、`UI视觉重做.md` 和已结束的 `docs/superpowers/specs/` |
| `docs/archive/work-orders/` | 只归档已确认关闭的工单。移动文档时修正链接，保留原验收日期、版本、结果和复现上下文 |
| `docs/work-orders/reference/` | 保持现有媒体、JSON 报告、生成参数和提示词的位置，避免搬文档时一起丢失证据 |

基线中共有 237 份 PNG 和 MP4。[Godot README](../godot/README.md) 链接其中 54 份，另有 180 份被其他 Markdown 引用。该统计按不同文件去重，只覆盖可解析的相对链接。未命中的文件也可能被脚本、HTML 或人工验收使用。

阶段 5 保留全部原始媒体。新增的临时截图、录屏与运行日志默认写入已忽略的 `builds/`，需要长期引用的材料随对应文档保存。检查根 README、Godot README、指南、项目索引、工单、设计稿和脚本中的引用。历史命令可注明原提交，现行复测命令必须可用。

### 阶段 5 验收记录

2026-12-15 在 Windows x64、PowerShell 7.7、Godot 4.7.2 Steam 和 `4.7.2.stable` 模板上，从阶段 4 的 `60ffb2f` 开始。工具迁移为 `c35f9a7`，测试拆分为 `49cb9f7`，测试路径和日志切换为 `9618adc`。本记录与文档归档在同一提交。游戏脚本、场景、数据、素材、协议、证书和部署配置均未改动。

**测试规模。** 按 `godot/tests/` 下的 GDScript 物理行统计，含注释和空行，不含 UID。原有 38 个 UID 均保留，20 个新增脚本各有独立 UID。拆分后按职责查找用例，只有需要场景的检查才启动主场景。

| 项目 | 阶段 4 | 阶段 5 |
|---|---:|---:|
| 测试脚本 | 38 | 58，含 1 个完整入口、8 个单元脚本、24 个界面脚本、13 个集成脚本、12 个辅助脚本 |
| 总行数 | 12,245 | 12,109，减少 136 行 |
| 最长脚本 | 1,145 行 | 628 行 |
| `run_tests.gd` | 612 行 | 112 行 |
| 引用 PvE 用例模拟指针操作的其他脚本 | 13 | 0 |

独立入口和完整入口共用同一组单元用例。对手暗牌的生成、动作派发次数和内容校验、窗口输入、等待布局、截图与错误收集已集中复用。保留各场景的等待帧数、交易隐私、退场清理和固定种子。首次拆分时场景测试错误地从主节点查找客户端，修正为显式传入后，完整检查恢复到原有 6,838 项。

| 验收组 | 耗时 | 结果 |
|---|---:|---|
| 单元与完整测试 | 约 1–2 秒、36 秒 | 单元 3,001 项，完整 6,838 项，均为 0 失败、0 运行错误、0 孤立节点。架构扫描 128 个文件，无违规 |
| 主场景、桌面与源码联机 | 179 秒 | 含上两项。F11、调试、事件、商栈、有声与静音、双进程开局、30 秒超时与回座通过 |
| 本机双人 | 459 秒 | 12 局共 33,023 次操作，两席各胜 6 局，逐局结果和基线一致，重开与首手通过 |
| 多人模拟 | 普通 260 秒，截图 249 秒 | 两次 `simulation.json` 相同，6 份 JSONL 均与原始基线逐字节一致。2–4 席共接受 17,667 次操作，164 项房主检查，25 阶段 1,607 次超时。截图模式额外验证两张交易视图，合计 6,840 项 |
| 真实 TCP 回放 | 350 秒 | `-ReplayDirectory` 使用阶段 4 的相同轨迹，2、3、4 席分别接受 2,831、2,785、4,393 次操作。逐手比对视图和状态，均通过重开及新局首手 |
| 正式导出和隔离 | 132 秒 | 三个包的逻辑资源清单、启动入口和数据摘要与阶段 4 一致。Windows 导出包联机、断线接管和回座通过，五种隔离组合通过 |

桌面以 `--fixed-fps 60` 重跑出牌、巨型首领、战斗控件、商栈和地图事件，189 张截图与阶段 4 逐字节相同。完整回归的各组并行计时。普通多人副本导入时出现一次 Unicode 解析诊断，日志位置在字体导入附近。相同配置的独立副本未复现，源字体、导入后的字体和其余导入文件均与复测副本一致。复测的单元和完整入口均通过，原因未确定。

| 本次产物 | PCK 逻辑资源数 | 压缩包 SHA-256 |
|---|---:|---|
| Windows 客户端 | 292 | `3a9febe079153a82145c9832249ac4582c9866bcaa0a42a469699ac524651445` |
| Windows 房间服 | 51 | `5719769783cf755559d13d7a169a8cfb0116a7a5393cb65833c4a2e0ff40362e` |
| Linux 房间服 | 51 | `b13fef5b425d31cb570e95fee668cc36d0f0cb937fa9757add1c1533c7534fd3` |

归档 14 份已完成工单或验收记录、6 份草稿和 3 份旧设计。旧 Web 工程和已撤下的对照工具等 47 处失效链接已保留为历史路径。`docs/work-orders/reference/` 下 248 份文件完整保留，其中 PNG 和 MP4 共 237 份。当前文档入口见[项目索引](godot-migration.md)与[历史资料](archive/README.md)。

本机证据位于 `builds/checks/refactor-5-20261215/`。`validation/` 保存完整日志和包，`validation/with-capture/` 包含两张交易截图，`visual/hashes.json` 保存桌面截图摘要，`fresh-multiplayer/` 为导入复测。Linux 仅检查导出和包内容，未执行远端状态查询、上传或激活。下列命令复核已生成的报告。

```powershell
.\scripts\verify\check-refactor.ps1 -RunDirectory '.\builds\checks\refactor-5-20261215\validation' `
    -BaselineDirectory '.\builds\checks\refactor-1-20261215\baseline'
```

## 阶段 6 · 按需单独立项

**历史媒体归档。** 只有在检出体积或维护成本实际影响协作时才启动。先生成包含来源路径、引用者、目标地址、大小与 SHA-256 的清单。验证归档可访问、可恢复，更新引用并通过链接检查后，再决定是否移出工作树。单纯删除工作树文件不会清除历史对象。改写 Git 历史不在本方案范围内。

**内容数据分片。** 目前保留 `rules_data.json` 和 `content_catalog.json`。持续发生多人合并冲突或接入策划工具时再评估按卷轴、装备、敌人、事件等领域分片。先验证合并顺序、重复 ID、缺失字段和固定种子结果。当前握手基于两份 JSON 的文本摘要，合并后的字典相等也可能产生不同指纹。分片前须选定可复现原指纹的序列化方式，或单独安排客户端和房间服同步升级。文件行数只作观察指标。

## 验收步骤

从仓库根目录运行。以下命令适用于 Windows PowerShell 环境，需要 Godot 和匹配的 Windows、Linux 导出模板。每轮使用新的输出目录。在干净工作副本导入，检查日志和 Git 差异，避免把编辑器重写的无关导入设置带入提交。

### 选择当前阶段的入口

主测试保留原入口，单元测试与集成测试有独立脚本。引擎可通过 `GODOT_BIN` 指定，或使用 PATH 中的 `godot`。

```powershell
$ErrorActionPreference = 'Stop'
$engine = $env:GODOT_BIN
if (-not $engine) { $engine = (Get-Command godot -ErrorAction Stop).Source }
$engine = (Resolve-Path -LiteralPath $engine).Path
$run = Join-Path (Get-Location) ('builds/checks/refactor-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $run | Out-Null

$tests = 'res://tests/integration'
$local = 'run_local_journey_smoke'
$debug = 'run_local_debug_smoke'
$multi = '.\scripts\verify\check-multiplayer.ps1'
$room = '.\scripts\verify\check-room.ps1'
$export = '.\scripts\verify\check-export-isolation.ps1'
$build = '.\scripts\build\build-room.ps1'
$compare = '.\scripts\verify\check-refactor.ps1'
```

### 导入、主场景和联机

下列 PowerShell 代码沿用上面的变量。桌面演出保留图形渲染，用 Dummy 音频驱动分别验证有声混音和静音。检查日志中的脚本错误、失败标记、运行错误及孤立节点。

```powershell
function Invoke-RefactorGodotCheck([string]$Name, [string[]]$Options, [string]$Success = '^Scene smoke PASS') {
    $log = Join-Path $run "$Name.log"
    $arguments = @('--path', 'godot', '--log-file', $log) + $Options
    $quoted = $arguments | ForEach-Object { '"{0}"' -f $_ }
    $process = Start-Process -FilePath $engine -ArgumentList $quoted -WindowStyle Hidden -Wait -PassThru
    if ($process.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $log) -or
        (Select-String -LiteralPath $log -CaseSensitive -Pattern 'ERROR:|\bFAIL\b' -Quiet)) {
        throw "Godot check failed. See $log"
    }
    if ($Success -and -not (Select-String -LiteralPath $log -CaseSensitive -Pattern $Success -Quiet)) {
        throw "Missing success marker. See $log"
    }
    Get-Content -LiteralPath $log -Encoding UTF8 -Tail 3
}

Invoke-RefactorGodotCheck 'import' @('--headless', '--import') ''
Invoke-RefactorGodotCheck 'unit' @('--headless', '--script', 'res://tests/unit/run_unit_tests.gd') '^Unit tests: \d+ checks, 0 failed'
$mainPass = '\d+ checks, 0 failed, 0 runtime errors during tests, 0 orphan nodes'
Invoke-RefactorGodotCheck 'main' @('--headless', '--script', 'res://tests/run_tests.gd') $mainPass
Invoke-RefactorGodotCheck 'journeys' @('--headless', '--script', "$tests/$local.gd", '--', '--journeys')
Invoke-RefactorGodotCheck 'debug' @('--headless', '--script', "$tests/$debug.gd")
Invoke-RefactorGodotCheck 'events' @('--headless', '--script', "$tests/run_event_room.gd")
Invoke-RefactorGodotCheck 'shop' @('--headless', '--script', "$tests/run_shop_room.gd")
$desktop = @('--resolution', '960x540', '--audio-driver', 'Dummy', '--script', "$tests/run_presentation_smoke.gd")
Invoke-RefactorGodotCheck 'window' ($desktop + @('--', '--window-fit'))
Invoke-RefactorGodotCheck 'presentation' $desktop
Invoke-RefactorGodotCheck 'muted' ($desktop + @('--', '--muted'))
& $multi -Godot $engine -OutputDirectory (Join-Path $run 'multiplayer')
& $room -Godot $engine
```

核对日志中的最终成功行、12 局本机结果和 `multiplayer/simulation.json`。另用新输出目录运行 `& $multi -Godot $engine -OutputDirectory (Join-Path $run 'with-capture') -Capture` 验证交易双方和旁观席截图。涉及网络回放路径或轨迹格式时，追加 `& $room -Godot $engine -ReplayDirectory (Join-Path $run 'multiplayer')`。该选项用独立回环服务重放轨迹，不能替代下面的发布包联机验证。

### 正式产物与调试隔离

```powershell
& $export -Godot $engine -OutputDirectory (Join-Path $run 'isolation')
$packages = Join-Path $run 'packages'
& $build -Godot $engine -Target All -OutputDirectory $packages

foreach ($file in 'Dicebound-WindowsClient-x64.zip', 'Dicebound-WindowsServer-x64.zip', 'Dicebound-LinuxServer-x64.tar.gz') {
    $path = Join-Path $packages $file
    $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    $expected = (Get-Content -LiteralPath "$path.sha256" -Raw).Trim().Split(' ')[0]
    if ($hash -ne $expected) { throw "Checksum mismatch for $file" }
}
$serverDir = Join-Path $run 'server'
$clientDir = Join-Path $run 'client'
Expand-Archive -LiteralPath (Join-Path $packages 'Dicebound-WindowsServer-x64.zip') -DestinationPath $serverDir
Expand-Archive -LiteralPath (Join-Path $packages 'Dicebound-WindowsClient-x64.zip') -DestinationPath $clientDir
& $room -Godot $engine -ServerExe (Join-Path $serverDir 'DiceboundServer.exe') -ClientPack (Join-Path $clientDir 'Dicebound.pck')
& $compare -RunDirectory $run
```

检查 `isolation/report.json` 五种组合、正式包资源清单、房主和来客两个进程的成功标记、断线接管与回座结果。`-ClientPack` 由测试引擎加载已导出的客户端资源，测试脚本留在包外。记录 Linux 包的校验值，只有在 Linux 主机上实际运行过才记为实机通过。

比较脚本读取已提交的逐局基线，不会重写它。若保留了首次运行的完整输出，可加 `-BaselineDirectory <基线目录>`，在轨迹摘要不一致时报告首个不同的 JSONL 行。后续主动修改规则或升级引擎时，单独复核差异再决定是否更新基线。

### 合入记录与回退

每阶段记录基线与待合入提交、变更路径、工具版本、测试计数及差异、日志目录、包校验值和未执行项。复核 `git diff --check`、资源引用、文档链接和未跟踪文件。任一关键回归失败时暂停合入，保留失败日志。需要回退时将该阶段的目录、调用路径、配置和构建清单一起回退，按上一阶段入口复测。
