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

写卡、改词或评审时，先读[项目共用的卡面与规则术语](../../../.agents/skills/dicebound-card-rules/SKILL.md)。关键词、攻防总值、伤害和卷轴时机都按这份规范核对。

## 三、加一张卡

1. 按 `docs/guides/content-extension.md` 在 `content_catalog.json` 与 `rules_data.json` 使用同一 ID，核对抽取池、分类和使用条件。
2. **能用声明式 `effects` 就别写函数**。写不了才用 `custom` / 装备钩子；只有两个以上效果共享同一种稳定语义时，才把它提升成新的通用效果类型。
3. **核对多张叠加**。一轮可以打多张卷轴，按 `docs/guides/game-rules.md` §8.5 和 `battle_round.gd` 核对取值和顺序。先结算攻击方，再结算防守方。同一方按提交顺序处理，战斗提前结束时不再结算后续效果。
4. 按[共用规范](references/keywords.md)写描述，核对目录中的关键字与实际效果。
5. 从仓库根目录按 [Godot 测试入口](../../../godot/README.md#按改动选择测试)选择与改动相关的检查。

### 新增卡会打乱随机流

新增卡可能改变固定种子的对局长度。整局回归失败时保留原种子，记录操作数和结束状态，检查是否出现循环或结算异常。确认只是对局变长后，再根据实测调整步数上限。

## 四、两条容易踩的语义

- **生命代价与伤害**。「失去 N 点生命」直接走 `_lose_hp`，跳过受击与保命。普通伤害走 `deal_battle_damage`，预留的真实伤害走 `deal_true_damage`，两者共用致命判定。
- **属性与总值**。永久成长写「基础攻击 +1」。装备或赐福改变当前属性写「攻击 +2」。战斗中的 `flatBonus` 写「本次攻击总值 +3」。防御同理。

血量一律读上下文的 `ownHp` / `opponentHp`，不要读 `player.hp`——PvP 期间战斗血量在 `battle.hpA` / `hpB` 上，`player.hp` 不动。

处理器注册、数据约定和验证步骤见 `docs/guides/content-extension.md`。
