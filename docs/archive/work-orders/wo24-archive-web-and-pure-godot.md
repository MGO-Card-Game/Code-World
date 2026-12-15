# WO24 · Web 版独立归档与 Godot 仓库纯化

**2026-12-14 · 四个阶段均已完成** · 基线 `2e7dbcb` · [验收记录](#验收记录)

> 主仓现仅维护 Godot。旧版保存在 [Code-World-Web](https://github.com/Rys1amNXxx/Code-World-Web)。下文保留迁移前的背景和执行清单，日常使用请看 [Godot 启动与测试](../../../godot/README.md#内容同步与测试)。

Godot 版已具备完整的离线双人、2–4 人公网独立房间服、全部正式像素美术与界面重构。原有的 React 网页前端与 Node 房间服已停用，但仓库里仍保留 `src/game/` 作为数据导出和双引擎对照源，导致每次改规则都要同时修改 TypeScript 与 GDScript 并重刷差分文件。

本工单分两步彻底完成交接：**先将当前可运行的 Web/TypeScript 工程完整剥离并推送到新建的 GitHub 归档仓库留存，再把主仓库清理为纯 Godot 工程**，为后续 WO20–WO22 的单栈开发扫清障碍。

[工单索引](../../godot-migration.md) · [WO10 整局核验](wo10-m3.md) · [WO20 分层战利品](../../work-orders/wo20-stage-rewards.md)

## 归档前的三项确认（已完成）

在真正创建远程仓库和推送前，向用户确认以下参数（未确认前不得擅自建仓或删除主仓库文件）：

1. **归档仓库归属与名称**：建在 `MGO-Card-Game` 组织下（与当前 `origin` `https://github.com/MGO-Card-Game/Code-World.git` 一致），还是建在个人 GitHub 账号下？建议仓库名：`Code-World-Web`（或 `dicebound-summit-web`）。
2. **仓库可见性**：`private` 还是 `public`？推送后是否顺手在 GitHub 设置为只读归档（Archived）？
3. **历史保留方式**：
   - **方案 A（推荐）**：使用 `git filter-repo` 从历史中剔除 `godot/`、`ops/` 等 Godot 专属大体积二进制资产，保留完整的 Web/TS 提交历史，归档仓库轻量且可追溯；
   - **方案 B（备选，无 `git-filter-repo` 时）**：基于 `2e7dbcb` 导出干净的 Web 工程，作为单次初始提交入库，在提交信息与 README 中注明源自 `Code-World@2e7dbcb`。

## 安全红线（必须遵守）

- **先归档、验证通过，再删除主仓库文件。** 在 GitHub 归档仓库推送成功、且通过独立克隆验证 `npm.cmd ci && npm.cmd run build && npm.cmd test` 之前，**禁止**删除主仓库中的任何 `src/`、`server/` 或前端配置文件。
- **主仓库打归档标签。** 操作开始前在主仓库为基线 `2e7dbcb` 打附注标签 `archive-web-ts-2026-12-14`（并随阶段一确认是否推送到 `origin`），保证随时可按标签回溯完整双栈状态。
- **不破坏 Godot 线上服务与发布链路。** `godot/`、`ops/` 以及 Godot 独立房间服的打包/部署/验证脚本必须完整保留。
- 每个阶段单独提交，提交信息沿用仓库风格（如 `test(godot): …`、`chore(repo): …`、`docs: …`）。

---

## 阶段一 · 剥离并归档 Web 版至新建 GitHub 仓库（已完成）

**1. 留存本地基线标签。**
- 确认主仓库工作区干净，位于 `main`（或最新基线提交），执行：
  ```powershell
  git tag -a archive-web-ts-2026-12-14 -m "Archive snapshot before splitting Web/TS into standalone repo"
  ```

**2. 在主仓库外的临时目录构造纯 Web 归档仓库。**
- 在临时路径（不要放在主仓库工作区内）准备归档仓库。
- **保留的 Web 运行与开发文件**：
  - `src/`、`server/`、`public/`
  - `index.html`、`package.json`、`package-lock.json`、`vite.config.ts`、`tsconfig.json`、`tsconfig.app.json`、`tsconfig.node.json`、`.npmrc`
  - `Dockerfile`、`.dockerignore`、`compose.yaml`、`deploy.ps1`、`.gitignore`（精简为仅保留 Node/Vite 规则）、`.gitattributes`
  - 规则参考文档：`docs/GameRule.md`、`docs/content-extension.md`（若需保留设计草稿可酌情保留非 Godot 文档）
- **从归档仓库中剔除的 Godot 专属内容**：
  - `godot/`、`ops/`、`builds/`
  - Godot 专属脚本：`scripts/` 下除 Web 必需项外的所有脚本（`build-room.ps1`、`check-room.ps1`、`check-wo10.ps1`、`check-wo15-export.ps1`、`check-wo16.ps1`、`deploy-room.ps1`、`deploy-remote.sh`、`export-godot-*.ts`、`export-wo*.ts`、`scripts/wo10/`、`import-*.gd`、`pixelize_asset.py`、`enemy_art_specs.json`）
  - Godot 专属文档：`docs/godot-migration.md`、`docs/godot-server.md`、`docs/work-orders/`、`docs/design/pixel-ui/`
- **调整归档仓库的 `package.json` 与 `README.md`**：
  - 删除 `package.json` 中指向已移除脚本的 `export:godot-catalog`。
  - 改写 `README.md`：顶部注明这是《骰境登峰》Web / TypeScript 原型版的独立存档（截取自 `Code-World@2e7dbcb`，2026-12-14 归档，停止维护；正式版继续在主仓库的 Godot 工程推进），保留本地热座、联机房间服、生产构建、Docker 部署与 `npm test` 说明。

**3. 推送前本地独立验证。**
在归档仓库目录执行并全部通过：
- `npm.cmd ci`
- `npm.cmd run build`（TypeScript 类型检查 + Vite 打包无报错）
- `npm.cmd test`（全部 Vitest 用例通过；注：如有专门校验 `godot/data/*.json` 逐字节一致性的测试，如 `godotRulesData.test.ts` / `godotCatalog.test.ts`，在归档仓库中一并移除，因为归档仓库不再包含 `godot/`）
- 冒烟验证：启动 `npm.cmd run dev` 与 `npm.cmd run dev:server`，确认浏览器可进入游戏并完成建房/开局。

**4. 在 GitHub 建仓并推送。**
- 使用 `gh repo create`（若本机未安装或未登录 `gh`，提示用户通过网页建仓并提供 remote URL）创建目标仓库并推送 `main`。
- 重新执行一次干净克隆（`git clone <归档仓库URL> <验证目录>`），确认体积合理、文件完整且 `npm.cmd ci && npm.cmd test` 通过。

**阶段一验收。** 记录新建的 GitHub 仓库链接、推送后的提交号、以及干净克隆复测的 Vitest 通过数。确认无误后进入阶段二。

---

## 阶段二 · 在主仓库补齐纯 Godot 数据校验与规则自测

在删除 `src/` 之前，先接管原本由 TypeScript 承担的两项保障：**静态数据一致性**与**整局/多人规则回归**。

**1. 确立 `godot/data/*.json` 为唯一权威数据。**
- `godot/data/content_catalog.json` 与 `godot/data/rules_data.json` 转为直接维护文件，不再依赖导出脚本生成。

**2. 新增 Godot 数据完整性检查 `godot/tests/test_data_integrity.gd`（接入 `run_tests.gd`）。**
覆盖以下静态约束，防止后续手工编辑 JSON 时引入拼写或悬空引用错误：
- `content_catalog.json` 与 `rules_data.json` 的核心 ID 集合完全对齐：全部卷轴（含常规池与专属池）、装备（含槽位归属）、赐福、敌人（普通/精英/首领）、精英词条、地图事件、阶段与稀有度配置。
- `rules_data.json` 中声明的所有 `handlers` 在 `godot/scripts/rules/` 的处理器注册表中均有对应实现，不存在未绑定处理器或孤立注册。
- 目录中引用的像素美术资产（卷轴卡图、装备/词条/状态图标、旅者/敌人立绘、地图事件插画、区域背景）在 `godot/assets/` 中真实存在。
- 数值基础约束：概率权重之和合法（非负、非全零）、各阶段地图格数与事件/宝箱/商店配额合法、装备与卷轴价格/基础属性为合法非负整数。

**3. 解除 Godot 整局回放脚本对 TypeScript 轨迹的依赖。**
当前有几组回放工具依赖 `scripts/export-wo14-journeys.ts` 和 `scripts/export-wo16-reference.ts` 生成的 JSONL 轨迹：
- `godot/tests/run_wo14_smoke.gd`（`--journeys=<file>`）
- `godot/tests/run_wo16_smoke.gd`、`godot/tests/run_room_replay.gd` 与 `scripts/check-wo16.ps1`

改动目标：
- 在 Godot 测试侧实现一个确定性的 **GDScript 自动决策器**（参考原 `scripts/wo10/policy.ts` 的最小出招策略），直接驱动 `LocalHost` 与 `RoomHost` 从开局打到终局并完成房主重开与新局第一手。
- 让 `scripts/check-wo16.ps1`（可保留原名或整理为统一房间服/整局验证脚本）改为**完全不调用 `node` / `tsx`**，直接在 Godot 内跑完 2、3、4 人多粒种子整局回放与全部 25 阶段超时结算检查。
- 核查 `godot/tests/run_m1_fast.gd` 中覆盖的边界场景（权限校验、满槽换装、商店/赌场、地图事件、交易、PvP 惩罚），确认已全部被 Godot 原生单元测试覆盖；若有缺口，补入 `godot/tests/test_rules_core.gd` 并接入 `run_tests.gd`。

**阶段二验收。** 不调用任何 `node` / `npm` 命令，仅用 Godot 即可跑通：`run_tests.gd`（含 `test_data_integrity.gd`）、`scripts/check-room.ps1`、纯 Godot 多人整局回放与超时检查、以及 `run_presentation_smoke.gd`。

---

## 阶段三 · 从主仓库移除 Web / Node / TypeScript 残留

确认阶段一（GitHub 归档验收通过）与阶段二（纯 Godot 测试接管完成）均已提交后，执行清理。

### 删除清单

| 类别 | 目标路径 | 说明 |
|---|---|---|
| 前端与 TS 规则源码 | `src/`、`public/`、`index.html` | 已独立归档至 Web 仓库 |
| 旧 Node 房间服 | `server/` | 公网已切至 Godot 独立房间服 |
| Node / Vite / TS 配置 | `package.json`、`package-lock.json`、`vite.config.ts`、`tsconfig.json`、`tsconfig.app.json`、`tsconfig.node.json`、`tsconfig.app.tsbuildinfo`、`tsconfig.node.tsbuildinfo`、`.npmrc` | 不再需要 Node 工具链 |
| 旧 Web 部署配置 | `Dockerfile`、`.dockerignore`、`compose.yaml`、`deploy.ps1` | 仅用于旧 Web 服务 |
| 本地前端构建缓存 | `dist/`、`node_modules/`（未跟踪，本地目录可随手删除） | 释放磁盘空间 |
| TS 导出与双引擎差分脚本 | `scripts/export-godot-catalog.ts`、`scripts/export-godot-rules.ts`、`scripts/export-wo10-reference.ts`、`scripts/export-wo10-traces.ts`、`scripts/export-wo14-journeys.ts`、`scripts/export-wo16-reference.ts`、`scripts/check-wo10.ps1`、`scripts/wo10/` | 仅用于 TS 导出与双引擎对齐 |
| 依赖旧 Node 服或 TS 参照的 Godot 测试 | `godot/tests/run_ws_smoke.gd`、`godot/tests/run_solo_debug_smoke.gd`、`godot/tests/run_local_rules.gd`、`godot/tests/run_m1_fast.gd`、`godot/tests/run_wo10_journal.gd`、`godot/tests/rule_diff.gd` | 已被阶段二与 `check-room.ps1` 替代 |
| 仅服务于双引擎对照的参照 JSON | `docs/work-orders/reference/wo10-m1-witnesses.json`、`docs/work-orders/reference/wo10-seed-108.json` | 确认无任何剩余脚本引用后再移除 |

### 明确保留清单（禁止误删）

- `godot/` 全部游戏工程、独立房间服、权威数据 JSON（`godot/data/content_catalog.json`、`rules_data.json`）、美术音频与原生测试。
- `ops/` 公网 Godot 房间服运维配置。
- `scripts/` 中的 Godot 与美术脚本：`build-room.ps1`、`check-room.ps1`、`check-wo15-export.ps1`、`check-wo16.ps1`（已纯化）、`deploy-room.ps1`、`deploy-remote.sh`、`import-event-art.gd`、`import-giant-art.gd`、`import-shop-art.gd`、`pixelize_asset.py`、`enemy_art_specs.json`。
- `docs/` 规则文档、迁移路线、房间服文档与全部工单/截图记录。

### 同步清理配置

- 清理 `.gitignore` 中仅面向 Node/Vite/TypeScript 的条目（`node_modules/`、`dist/`、`.vite/`、`coverage/`、`*.tsbuildinfo`、`vite.config.js`、`vite.config.d.ts`）。
- 全仓 grep 检查 `npm.cmd`、`dev:server`、`export-godot`、`src/game`、`server/roomStore`，确认活动代码与脚本中不再存在失效引用（历史工单正文中的归档引用可保留说明，不改写历史验收记录）。

---

## 阶段四 · 更新文档与全量验收

**1. 文档更新。**
- [README.md](../../../README.md)：移除「旧 Web 版本地运行 / 旧 Web 版联机 / Web 原型规则」段落；开头补充 Web 原型独立归档仓库链接；聚焦 Godot 版游玩、独立房间服、开发与测试指引。
- [godot/README.md](../../../godot/README.md)：移除 `npm.cmd`、`export:godot-catalog`、`export-godot-rules.ts`、`run_ws_smoke.gd`、`run_solo_debug_smoke.gd` 等过期命令；写明 `content_catalog.json` / `rules_data.json` 为直接维护数据，以及 `test_data_integrity.gd` 校验方式。
- [docs/content-extension.md](../../guides/content-extension.md)：改写为面向 Godot 工程的扩展指南（如何新增卷轴/装备/敌人/事件：编辑 `godot/data/content_catalog.json`、`godot/data/rules_data.json`、注册 `godot/scripts/rules/` 处理器、补素材并运行 `test_data_integrity.gd`），直接服务于接下来的 WO20–WO22。
- [docs/godot-migration.md](../../godot-migration.md)：更新「当前架构」「里程碑与验收」与「后续工单」，记录仓库已去 Web/TS 纯化，注明旧 Web 归档仓库链接。

**2. 全量回归与交付标准。**

| 检查项 | 命令 / 通过条件 |
|---|---|
| 主场景与数据完整性测试 | `godot --headless --path godot --script res://tests/run_tests.gd` 全部通过，0 运行错误、0 孤立节点，检查总数不低于基线 3,780（含新增数据与规则测试）。 |
| 独立 Godot 房间服验收 | `.\scripts\check-room.ps1` 通过（建房、双进程开局、断线重连、超时接管）。 |
| 纯 Godot 多人整局回放 | `.\scripts\check-wo16.ps1`（纯 Godot 版）通过 2/3/4 席整局与全部阶段超时检查，全程不调用 Node。 |
| 桌面演出与导出验证 | `run_presentation_smoke.gd` 与 `.\scripts\check-wo15-export.ps1` 通过，确认 Windows 导出包仍可离线/联机正常运行。 |
| 零 Node 依赖确认 | 仓库根目录无 `package.json`、`src/`、`server/`；任一活动脚本执行不依赖 Node/npm。 |
| 归档仓库可独立运行 | 新建的 GitHub Web 归档仓库可访问，独立克隆后 `npm.cmd ci && npm.cmd run build && npm.cmd test` 通过。 |

完成后在本文件末尾追加「验收记录」，写明：
- 主仓库归档标签名与对应基线提交；
- 新建 GitHub Web 归档仓库链接、分支与复测通过数；
- 主仓库各阶段提交号、最终 Godot 检查总数与房间服/导出验证结果。

## 验收记录

### 阶段一（2026-12-14 已完成）

- **主仓库基线标签**：`archive-web-ts-2026-12-14` → `2e7dbcb`（仅保留本地标签，尚未推送到 `origin`；按需可 `git push origin archive-web-ts-2026-12-14`）。
- **独立 Web 归档仓库**：<https://github.com/Rys1amNXxx/Code-World-Web>（公开仓库、不设只读 Archived、单次干净初始提交 `0513a7c`，共 175 个文件，`.git` 体积约 2.7 MB）。
- **剥离与清理**：剔除 `godot/`、`ops/`、Godot 专属脚本与文档、`package.json` 的 `export:godot-catalog`，以及仅服务于 Godot 数据/轨迹对照的 3 项测试（`server/__tests__/godotCatalog.test.ts`、`godotRulesData.test.ts`、`wo10Trace.test.ts`）。
- **验证结果**：
  - 推送前：`npm.cmd ci`、`npm.cmd run build`（`tsc` + Vite 507 模块构建）、`npm.cmd test`（60 个测试文件 / 707 项测试全部通过），以及 `server/index.ts` 生产静态页与服务启动冒烟通过。
  - 推送后干净克隆复测：`git clone https://github.com/Rys1amNXxx/Code-World-Web.git` → `npm.cmd ci`、`npm.cmd run build`、`npm.cmd test` 全部通过（60/60 文件，707/707 项测试）。
- 清理前再次独立克隆 `main@0513a7c`，安装、构建和 60 个文件的 707 项测试全部通过。主仓提交 `fecfb5f` 记录归档与执行计划。

### 阶段二至四（2026-12-14 已完成）

| 阶段 | 主仓提交 | 交付 |
|---|---|---|
| 二 | `d2b3813` | 新增数据完整性与规则回滚检查。GDScript 决策器接管本机及多人整局，独立房间服可直接重放 Godot 生成的轨迹。抽出共用的场景测试基类。 |
| 三 | `4ba67d0` | 移除旧网页工程、前端构建配置、旧房间服、导出和差分脚本、旧服务专属入口。修正开局发牌后的导出检查和峰顶音乐衔接测试。 |
| 四 | `1d094e3` | 更新运行、规则数据、扩展、构建与复测说明。调整 WO20–WO22 的实施入口，历史对照记录留存。 |

**测试环境**为 Windows x64、Godot 4.7.2 和对应导出模板。清理后的验证进程使用不含 Node、npm、tsx 的 PATH。主仓不再包含这些工具的项目清单、依赖目录或运行入口。

| 检查 | 结果 |
|---|---|
| 主场景、规则和数据 | 迁移前 3,780 项，新增回归后 6,774 项，清理旧联调按钮后 6,772 项全部通过。0 运行错误、0 孤立节点。两表共 179 个内容 ID，114 个处理器声明、引用和注册对齐。 |
| 本机双人 | 12 局共 33,023 次重开前操作，两席各胜 6 局，全部通过两席视图、重开和新局首手检查。棋盘 312 项、本机调试 117 项通过。 |
| 多人模拟 | 2、3、4 席各两局，四个席位均有获胜记录，每种人数都经历交易确认。17,667 次接受操作，逐手核对状态和手牌可见范围。25 个阶段的 1,607 次超时检查中，705 次推进、902 次保持原状。 |
| 独立房间服 | 源码与 Windows 导出包均通过五客户端双房间、双进程开局、断线重连和真实 30 秒超时接管。另以两席种子 26 通过真实回环 WebSocket 整局、重开和首手。地图事件与商栈的 2–4 人回座检查通过。 |
| 桌面演出和导出 | 首战、换手、地道、音乐与音效回归通过。Windows Debug、Release、带调试脚本的 Release 共五种启动组合通过。Windows 客户端、Windows 房间服、Linux 房间服均已生成并核对 SHA-256。 |

两份 JSON 的字节和联机协议版本保持不变。`handlers.source` 中的旧路径仅记录来源。保留 `ops/room/` 的线上恢复能力，旧 `scripts/deploy-remote.sh` 只提示改用 `deploy-room.ps1` 并退出。本次未更新公网服务、推送主仓提交或推送归档标签。Linux 服务端完成导出，未在 Linux 主机运行。
