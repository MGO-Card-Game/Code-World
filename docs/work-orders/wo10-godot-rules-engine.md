# WO10 工单 · Godot 房主本机规则引擎迁移

**已立项，待实现。** Steam 版采用好友开房、房主本机结算。规则移植的第一项验收是种子 **108** 的两席对局。TypeScript 基线为 `33d422b`，已复核初始状态和六次动作。Godot 原生结算及 Steam 双机联调待验收。

## 交付目标

房主的 Godot 进程能创建对局、校验玩家动作、推进随机数并结算结果。桌面上的本地双席和 Steam 房主运行同一份规则代码。首验从 Godot 的本地入口启动，通过真实棋盘、战斗和奖励面板完成种子 108 的流程，全程无需 Node 房间服或 Steam 连接。Steam 好友局随后复用相同的动作入口和座位视图。

| 职责 | 输入和输出 |
|---|---|
| 本机规则 | 用种子、玩家名和有序席位建局。收到合法的 `GameAction` 后产生下一份完整 `GameState` 及有序 `lastEvents`。随机数用量、事件 ID、物品实例 ID 均可重放。 |
| 房主与席位 | 房主将连接绑定到座位，校验操作归属及阶段。无效动作保持状态、随机游标和事件编号。网络重发由房主按连接和请求 ID 去重。本地双席按 `currentActor` 切换操作者，联机时每位来客使用自己的座位。 |
| 视图与传输 | 房主为每席生成自己的 `RoomView`，裁剪对手手牌、秘密选择、报价、事件和旁白。Godot 面板沿用现有派发与播放入口。Steam 大厅处理发现和邀请，Steam 网络连接传递动作和各席结果。 |

移植以现有建局、动作授权、结算和座位投影为参照。Godot 的公开内容目录提供卡名、说明和骰子规格，卡牌效果、抽取权重及结算顺序以 TypeScript 规则实现为准。[建局与对局随机数](../../src/game/state.ts) · [地图生成](../../src/game/map.ts) · [动作结算](../../src/game/engine.ts) · [权限与座位视图](../../src/game/multiplayer.ts) · [客户端协议](../../src/net/protocol.ts)

## 第一项验收 · 种子 108

从新局 `createInitialGame(108, {}, ["player1", "player2"])` 开始，使用默认玩家名。地图生成与对局各有自己的随机序列，Godot 需对齐无符号 32 位运算、候选顺序和抽取次数。对照整个 96 格地图，然后从真实输入走到下一席的回合。六次动作均由二席提交，战斗里的 `side: "a"` 在此局代表二席旅者。[输入及七个参考检查点](reference/wo10-seed-108.json)

| 检查点 | 输入 | 结算结果 | 本步事件 ID |
|---|---|---|---|
| 0 建局 | 种子 108 | 开局投骰一席 1、二席 5。二席先行动，位于山脚 1 号格。 | 1–2 |
| 1 遭遇 | `rollMovement` | 移动骰 2，抵达 3 号格「岩坡兽影」。普通史莱姆 8 生命，战斗先攻 3 对 2，旅者先攻。 | 3–8 |
| 2 旅者攻击 | `submitScrollChoice`，a 方空选 | 攻骰 3、合计 8，守骰 2、合计 2。造成 6 点伤害，史莱姆生命 8 → 2。 | 9–12 |
| 3 史莱姆反击 | 同上 | 攻骰 1、合计 2，守骰 4、合计 6。伤害 0，旅者生命维持 20。 | 13–16 |
| 4 胜利 | 同上 | 旅者攻击合计 7，史莱姆防御合计 2。伤害 5，史莱姆生命 2 → 0。进入 `pveReward`，揭示边界为事件 20。二席金币 50 → 75，坚守卷轴实例为 `scroll-1`。 | 17–23 |
| 5 确认 | `acknowledgePveReward` | 进入 `turnComplete`，金币仍为 75，手牌仍为一张。 | 空，下一 ID 为 24 |
| 6 交接 | `endTurn` | 第 2 回合，一席进入 `awaitingRoll`。 | 24–25 |

**暗牌验收。** 在检查点 4，二席视图中 `scroll-1` 的 `kind` 为 `steadfast`，奖励名称为「坚守卷轴」。一席看到同一实例的 `hidden: true` 和奖励名称「一张卷轴」。一席的 `scrollGranted` 省略 `kind`，`message`、`history` 和旁白也使用公开文案。另用一席连接尝试替二席投骰，确认房主拒绝动作，随后二席的合法投骰仍能复现检查点 1。

### 如何判定首验通过

1. 用文末命令导出 TypeScript 参考轨迹。在 Godot headless 中从相同输入独立建局、提交相同动作。逐步比较完整状态（含地图及 RNG 游标）、事件 ID 和所有字段、`currentActor` 以及两席的游戏视图。按解析后的 JSON 值比较，对象键忽略顺序，数组保留顺序，可选字段按实际出现情况比较。发现偏差时报告首个不同的步骤、座位、字段路径和两边的值。
2. 连续跑两遍 Godot 回放。两次都应通过七个检查点，运行时错误和孤儿节点为 0。参考轨迹只作测试期对照，游戏运行时由规则进行掷骰、抽牌和结算。
3. 关闭 Node 房间服，从 Godot 本地双席入口运行同一局。通过主场景完成掷骰、三次空选、领奖确认和交接。已有网络单人调试仍可作为对照。复测现有 Web 与 Godot 回归套件，记录 headless 结果及本地窗口观察。[Godot 主场景](../../godot/scripts/main.gd) · [既有网络调试样例](../../godot/tests/run_solo_debug_smoke.gd)

## 从首验到 Steam 好友局

| 顺序 | 交付与完成条件 |
|---|---|
| 1 · 本机最小闭环 | 完成上述首验。规则与界面、WebSocket 和 Steam API 分离，同一结算入口可供 headless 和桌面窗口调用。 |
| 2 · 规则覆盖 | 扩至 2–4 席、多种种子、不同卡牌与装备组合。覆盖 PvE/PvP、暗选与交易、地图事件、商店与赌场、成长与首领，走到终局并能重开。按 25 个阶段核对动作权限、合法与拒绝分支、结果、事件及每席可见内容，记录逐项通过情况。 |
| 3 · Steam 接入与验收 | 在两个独立 Steam 账号上创建好友大厅、邀请并开局。房主本机接受来客动作并向各席回传结果，核对暗牌、秘密报价和回合交接。在包含来客断线与重连的实机用例中确认座位归属。用目标桌面导出包完成整局，再记录发行验收。 |

规则移植完成以本机规则覆盖及整局回归为准。Steam 联调时要另外核对发给来客的字段。现有 TypeScript 参考视图包含 `rngSeed` 和 `map.seed`，完整回放与随机数状态留在房主和测试环境。来客收到棋盘格和该席位显示、操作所需的数据。WO8 用同一场史莱姆战验收声画，WO9 接续棋盘移动表现。[迁移路线](../godot-migration.md) · [WO8 声画工单](wo8-slime-combat.md)

## 复现 TypeScript 参考轨迹

在已安装项目依赖的仓库根目录用 PowerShell 运行下列命令。它先核对随工单保存的七个 SHA-256 摘要，再把可逐字段比较的完整 JSON 写入系统临时目录。摘要的输入为 `{actor, state, views}` 的 UTF-8 JSON，对象键排序，数组保留原序。这里包含房主状态和两个座位的视图，供开发验收使用。若从已有房间发送 `restart`，事件 ID 会接续上一局，表中的编号以新局为准。[事件 ID 续排](../../src/game/turns.ts)

```powershell
@'
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createInitialGame, gameReducer } from './src/game/engine.ts';
import { canAct, currentActor, viewFor } from './src/game/multiplayer.ts';

const file = 'docs/work-orders/reference/wo10-seed-108.json';
const { initial, checkpoints } = JSON.parse(readFileSync(file, 'utf8'));
let state = createInitialGame(initial.seed, initial.playerNames, initial.seats);
const trace = [];

function sortKeys(key, value) {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) return value;
  return Object.fromEntries(Object.keys(value).sort().map(k => [k, value[k]]));
}

for (const [step, { input, ...expected }] of checkpoints.entries()) {
  if (input) {
    assert.ok(canAct(state, input.action, input.seat), 'seat at step ' + step);
    const next = gameReducer(state, input.action);
    assert.notStrictEqual(next, state, 'action at step ' + step);
    state = next;
  }
  const actor = currentActor(state);
  const views = Object.fromEntries(initial.seats.map(id => [id, viewFor(state, id)]));
  const snapshot = { actor, state, views };
  const sha256 = createHash('sha256').update(JSON.stringify(snapshot, sortKeys)).digest('hex');
  assert.deepStrictEqual({ phase: state.phase.kind, actor, rngSeed: state.rngSeed,
    nextEventId: state.nextEventId, sha256 }, expected, 'checkpoint ' + step);
  trace.push({ input, ...snapshot });
}

const output = join(tmpdir(), 'dicebound-wo10-seed-108.json');
writeFileSync(output, JSON.stringify(trace, null, 2), 'utf8');
console.log(trace.length + ' checkpoints passed. ' + output);
'@ | node --import tsx --input-type=module
```
