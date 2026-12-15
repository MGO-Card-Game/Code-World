---
name: game-rules
description: 骰境登峰的规则与卡面关键字。加改卷轴、装备、赐福、怪物词条、敌人或事件内容时使用；写或改卡面 description 时使用；被问「XX 规则是怎么定的」时使用；调平衡数值或 review 内容改动时使用。它管两件事：规则真相在哪一层（代码 / README / GameRule / 草稿各自算数到什么程度），以及牌面措辞与关键字该怎么写。纯 UI、动画、联机传输和构建改动不需要它。
user-invocable: true
---

# 骰境登峰：规则与关键字

规则真相散在五处，牌面措辞没有类型系统兜底。这份 skill 管的就是这两件事。

## 一、规则真相优先级

冲突时从上往下认，**上面的赢**：

| 层 | 位置 | 算什么 |
|---|---|---|
| 1 | `godot/scripts/shared/rules/` 和 `godot/data/` | 当前 Godot 规则实现和配置。下文的 `src/` 路径仅用于追溯旧 Web 原型 |
| 2 | `docs/guides/content-extension.md` | 架构与扩展约定：新东西该加在哪、为什么这么切 |
| 3 | `godot/README.md#当前能玩到哪里` | 当前版本的可玩内容与运行方式 |
| 4 | `docs/guides/game-rules.md` §26 当前已确定规则 | 企划正式内容 |
| 5 | `docs/guides/game-rules.md` 正文 + §27 当前暂定规则 | 设计意图，其中有未实现的，也有已经被实现绕过的 |
| 6 | `docs/archive/specs/*.md` | 单个特性的设计决策记录，写完那天为准 |
| 7 | `docs/archive/drafts/buff.md`、`docs/archive/drafts/newCard.md` | **草稿**。里面既有早已实现的，也有永远不会做的 |

判据只有一条：**代码与文档冲突时，先判定这是有意偏离还是 bug，不要自动改代码。**

- 有意偏离 → 在 `docs/guides/game-rules.md` §27 记录原因和适用范围
- bug → 改代码，并补一条用例

`docs/archive/drafts/寰宇之剑.md` 是试炼格设计草稿。

章节索引、已知过期段落和已知冲突见 [references/rules-map.md](references/rules-map.md)。

## 二、卡面关键字

查 `godot/data/content_catalog.json` 的 `keywords`、`keywordOrder` 和 `ruleTerms`。效果对应 `godot/data/rules_data.json` 和 `godot/scripts/shared/rules/` 中的处理器。

收词判据和措辞标准见 [references/keywords.md](references/keywords.md)。其中的 TypeScript 推导逻辑和测试清单仅记录旧 Web 原型，当前 Godot 用例见 `godot/tests/`。

## 三、加一张卡

1. 按 `docs/guides/content-extension.md` 在 `content_catalog.json` 与 `rules_data.json` 使用同一 ID，核对抽取池、分类和使用条件。
2. **能用声明式 `effects` 就别写函数**。写不了才用 `custom` / 装备钩子；只有两个以上效果共享同一种稳定语义时，才把它提升成新的通用效果类型。
3. **想清楚多张叠加怎么合并**。一回合可以打任意张卷轴（GameRule §8.5），累加类求和、`dieSides`/`minimumRoll`/`fixedRoll` 取最大、`rollTwice` 只启用一次——这几种换顺序结果不变，所以不需要优先级。带副作用的 `directDamage` 和 `custom` 按提交顺序结算。
4. 按 [references/keywords.md](references/keywords.md) 写描述，核对目录中的关键字与实际效果。
5. 从仓库根目录跑 `godot --headless --path godot --script res://tests/run_tests.gd`。首次导入、单元测试和整局验证见 `godot/README.md` 的「内容同步与测试」。

### 新增卡会打乱随机流

新增卡可能改变固定种子的对局长度。整局回归失败时保留原种子，记录操作数和结束状态，检查是否出现循环或结算异常。确认只是对局变长后，再根据实测调整步数上限。

## 四、两条容易踩的语义

这两条在引擎里是不同管线，写卡和读卡都不能混：

- **「损失生命」不是「受到伤害」**。损失走 `battle_round.gd` 的 `_lose_hp`，不触发 `beforeDamage`，减伤装备接不住；伤害走 `deal_battle_damage`。走错管线的话，灰铁胸甲会拿自损白吃掉一次充能，不灭王铠还会替你挡住自己的代价。
- **「攻击 +2」不是「本次攻击 +3」**。前者是 `statBonus`（永久属性），后者是 `flatBonus`（单次投骰）。牌面上只差两个字，量纲完全不同。

血量一律读上下文的 `ownHp` / `opponentHp`，不要读 `player.hp`——PvP 期间战斗血量在 `battle.hpA` / `hpB` 上，`player.hp` 不动。

处理器注册、数据约定和验证步骤见 `docs/guides/content-extension.md`。
