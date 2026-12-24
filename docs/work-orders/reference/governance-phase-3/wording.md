# Phase 3 · 目录文案与数字出处

基线 `4f1c0e4`。本页随唯一一次 [content_catalog.json](../../../../godot/data/content_catalog.json) 改动提交，保留[原始逐项核对表](../governance-stage-0/content.md)。D2–D6 只影响展示。两份 JSON 分别按 ID 对照，剔除目录条目的 `description`、`descriptionBlocks` 后，其余内容完全相同。规则文件逐字节不变。运行时按 `ContentCatalog.load_catalog` 取值，统计已含关键词、同名赠牌、虚弱售价与换牌档位的最终正文。

| 类别 | ID | 改写原始 ID | 正文数 | 正文变动 | 末句号 | 结构块 | 占位符次数 | 关键词引用 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 卷轴 | 60 | 15 | 60 | 12 | 52 → 60 | 73 | 63 | 67 |
| 装备 | 88 | 9 | 88 | 8 | 88 → 88 | 143 | 41 | 26 |
| 赐福 | 12 | 10 | 12 | 6 | 12 → 12 | 13 | 16 | 0 |
| 词条 | 8 | 8 | 8 | 8 | 1 → 8 | 8 | 13 | 1 |
| 敌人 | 21 | 15 | 20 | 20 | 0 → 20 | 21 | 32 | 7 |
| 地图事件 | 25 | 17 | 25 | 15 | 23 → 23 | 15 | 25 | 0 |

21 种敌人按 20 条技能计正文。总计 214 个 ID、213 条正文，211 条以句号结尾。湖中女神和卷轴收藏家保留对白的后引号，武器名 `%s` 原样传入。名字、目标、抽取资格、品质、时机、关键词集合和顺序都不变。19 个关键词、24 条术语与 3 项成长定义沿用原值，成长仍与 `growth.stats` 完全一致。D20、D10、八面骰印沿用正式名称，说明取各自的基础面数。

[解释器](../../../../godot/scripts/shared/data/card_description.gd)先展开卷轴，再展开装备。前置标签和句中标记服从关键词声明，比点胜出、比点落败共用“比点”定义。攻守转换是标题。命运硬币提及保底与定点时仅解释处理顺序。技能和淬毒也在生成时标记，详情每个关键词追加一次定义。按钮、短摘要和实例追加的“来源 · 效果”另行验收。

## 获准变更的精确期望

[test_data_integrity.gd](../../../../godot/tests/unit/test_data_integrity.gd) 仅改变狡黠、WO36 的八个句尾和幸运之枪的乘号空格。八张仍全部排除在武器与防具铭刻之外，虚弱仍逐项核对鬼牌、售一金币和换 N 牌。新增 [test_descriptions.gd](../../../../godot/tests/unit/test_descriptions.gd) 校验展开全文、换行、标记、反例和直写数字，表内换行用分行展示。

| ID | 原句或片段 | 新句或片段 | 依据与保留行为 |
|---|---|---|---|
| `cunning` | 免除首次受到的伤害 | 免除首次受到的伤害。 | D2。只改句尾，仍为 SR、首次正伤害免除、无属性和关键词。 |
| `explosiveTrap` | 【陷阱】踩中后失去 6 点生命，最低留 1 点 | 【陷阱】踩中后失去 6 点生命，至少保留 1 点生命。 | D2、D5。只在踩中时扣血，血量下限与步数分开。 |
| `paralysisTrap` | 【陷阱】踩中后下回合跳过移动骰。仍可抽牌、出牌和交易 | 【陷阱】踩中后，下个地图回合跳过移动骰。重复中招不延长，仍可抽牌、出牌和交易。 | D2、D6。下个地图回合生效，重复触发不叠加，保留抽牌、出牌和交易。 |
| `pitfallTrap` | 【陷阱】踩中后失去 2 点生命，最低留 1 点。下次移动骰总步数 −2，最低 1 步 | 【陷阱】踩中后失去 2 点生命，至少保留 1 点生命。<br>下次移动骰总步数 −2，至少走 1 步。 | D2、D5。分别声明扣血和下次移动骰减步的下限。 |
| `plague` | 【陷阱】踩中后获得一张「虚弱」，持有时攻击 −1 | 【陷阱】踩中后获得一张「虚弱」，持有时攻击 −1。 | D2、D6。牌名与持有惩罚仍来自同一张被发放的卷轴。 |
| `steelHeartPotion` | 恢复 5 点生命。<br>当前攻击回合，防御骰上限 +2 | 防守时恢复 5 点生命。<br>本轮防御骰上限 +2。 | D2、D6。仅防守掷骰前可用，一次治疗，加面覆盖本轮各次防守。 |
| `strengthPotion` | 恢复 5 点生命。<br>当前攻击回合，攻击骰上限 +2 | 攻击时恢复 5 点生命。<br>本轮攻击骰上限 +2。 | D2、D6。仅攻击掷骰前可用，每张治疗一次，加面覆盖本轮额外攻击。 |
| `bruteThrow` | 需武器。按当前品质 N/R/SR/PR 造成 3/5/7/9 点【直接伤害】。保留武器，继续普攻 | 需武器。按当前品质 N/R/SR/PR 造成 3/5/7/9 点【直接伤害】。<br>保留武器。若战斗继续，再进行普通攻击。 | D2、D6。按武器当前品质取伤害，保留武器，战斗继续才普攻。 |
| `weakness` | 每持有一张，攻击 −1。无法打出，可在 PvP 战败后交付。可卖 1 金币或找收藏家换 N 牌 | 每持有一张，攻击 −1。<br>无法打出，可在 PvP 战败后交付。可卖 1 金币或找收藏家换 N 牌。 | D2、D6。保留每张扣攻、不能使用、可支付战败代价、出售和置换。 |
| `luckySpear` | 之和 ×2 | 之和 × 2 | D3。保留固定 2D4、异点取高、同点先求和再乘倍率。 |

## 数字来源

- [命名值](../../../../godot/scripts/shared/data/description_values.gd)区分条目、效果、常驻属性与指定回调。决斗契约读取 `limits.pvpRetreatSteps`。鬼切按品质差显示进化次数。篝火从发放对象读取牌名和治疗量。事件分开读取骰子、倍率、上下限、回合数、基础属性与可选代价。点石成金由 `multiplier` 推出增幅，先对基础金币向下取整，再乘倍率向下取整。装备回收计入，卷轴出售和玩家间转账不计入。
- [敌人和词条](../../../../godot/scripts/shared/data/encounter_values.gd)明确列出回调 ID 和读取键。霜牙巨兽严格高于半血，霜幕、负伤狂怒、濒死反扑严格低于半血。逆风长靴包含等号。巨龙用绝对生命点数，暴怒后的防御骰仍叠加龙鳞，真·巨龙打击的掷骰前伤害与同名卷轴的直接伤害分开。诡异肉块第三击若先击败旅者，战斗结束，不再触发崩解。
- [装备回调实测](../../../../godot/tests/unit/test_equipment_effects.gd)以正常参数跑一轮，再把 29 件装备 36 个回调的旧参数在独立副本中改为 999，重复断言。所有这些回调都应被调用。寒铁长枪与护卫靴以普通怪、带词条漫游怪、精英怪、首领及 PvP 对照，不新增限定标签。黑铁巨剑的两次取低与残月胸甲的首次减半也在测试内，牌面无对应直写数字。
- 卷轴与装备共 139 个文本块，纯模板 72、混合 15、纯直写数字 35、无数字无占位符 17。另有 72 个常驻属性块和 5 个同名赠牌块。生成行的“1 张”由 `equipment_effects._grants` 逐件比对开战回调的次数与目标。多行效果拆块后，直写数字的块数不等于未绑定数值的数量。

## 直写数字逐项对照

`#` 后是从 0 计的正文块序号。敌人先按技能名定位，单段叙述计为块 0。同一块保留所有字面量及其顺序。若规则新增参数或改成读取旧字段，应先核对回调，再用对应测试替换该项。执行位置相对 `godot/scripts/shared/rules/`，装备和敌人回调在 `content/` 下。测试位置 `equipment_effects._damage` 表示 `godot/tests/unit/test_equipment_effects.gd` 中的 `_damage`。

| ID 与块 | 数字 | 语义与保留理由 | 执行位置 | 行为测试 |
|---|---|---|---|---|
| `anywhereDoor#0` | 1 | 一次选择同阶段的一个落点。 | `map_actions._teleport` | `movement_scrolls._chain` |
| `caltrop#0` | 1 | 多项减速合并后仍走至少一步，跳过掷骰不清空。 | `map_actions.roll_movement` | `map_traps._skipped_roll` |
| `disarm#0` | 1 | 持牌目标自行弃一张，旁观者不能代选。 | `map_actions` | `room_host._targeted_scrolls` |
| `dodge#0` | 0 | 本次攻防扣减后按零截断，减伤数另读效果。 | `battle_round._settle_attack` | `combat_scrolls._dice_scrolls` |
| `explosiveTrap#0` | 1 | 地图扣血保留最后一点生命。 | `traps` | `map_traps._life_loss` |
| `pitfallTrap#0` | 1 | 地图扣血保留最后一点生命。 | `traps` | `map_traps._life_loss` |
| `pitfallTrap#1` | 1 | 下次移动骰步数至少为一，另算生命下限。 | `map_actions.roll_movement` | `map_traps._movement_effects` |
| `plunder#0` | 1 | 随机转移一张，公开去向。 | `map_actions` | `room_host._targeted_scrolls` |
| `remoteDice#0` | 1 | 最短一步，上限按当前的单颗移动骰计算。 | `map_actions._walk` | `movement_scrolls._steady_advance_limit` |
| `shortRangeTeleportCharm#0` | 1 | 距离从一格起算，另一端读 maxDistance。 | `map_actions._teleport` | `movement_scrolls._gate` |
| `thickArmor#0` | 0 | 本次攻防扣减后按零截断，减伤数另读效果。 | `battle_round._settle_attack` | `combat_scrolls._dice_scrolls` |
| `townPortal#0` | 1 | 每次回城只增加一次绕圈进度。 | `map_actions._teleport` | `movement_scrolls._chain` |
| `ashenIronCuirass#1` | 1 | 首次正伤害减一点。 | `equipment_armor` | `equipment_effects._damage` |
| `blackSunShard#1` | 1、1 | 每用一张卷轴自损一点，按次回调。 | `equipment_accessories` | `equipment_effects._opening_and_costs` |
| `blankTalisman#0` | 2、50 | 开战等概率选择攻防之一，所选骰上限加二。 | `equipment_accessories` | `equipment_effects._opening_and_costs` |
| `bloodOathRing#0` | 50 | 自身生命乘二严格低于上限。增益由 bonus 控制。 | `equipment_accessories` | `equipment_effects._targets_and_hp` |
| `bloodthirstyBattleplate#1` | 1、2、50 | 比点胜出后等概率加一或二，平局不触发。 | `equipment_armor` | `equipment_effects._opening_and_costs` |
| `coldIronSpear#1` | 3 | 精英、带词条漫游怪和首领追加三点，普通怪及 PvP 不生效。 | `equipment_weapons` | `equipment_effects._targets_and_hp` |
| `crackedBulwark#1` | 1 | 首次正伤害后，防御骰面数持续减一。 | `equipment_armor` | `equipment_effects._damage` |
| `dawnHalberd#1` | 4 | 仅首次攻击保底四点。 | `equipment_weapons` | `equipment_effects._opening_and_costs` |
| `dragonFang#1` | 50、1 | 自身生命乘二严格低于上限，在己方选牌前发一张，牌名取自回调。 | `equipment_weapons` | `combat_scrolls._handover` |
| `duskBellPlate#1` | 4、2 | 第四轮起，每次正伤害减二。 | `equipment_armor` | `equipment_effects._damage` |
| `echoBlade#1` | 50 | 攻击骰点总和除以二向下取整，下次防御使用一次。 | `equipment_weapons` | `equipment_effects._faces_and_memory` |
| `fateCoin#1` | 1、50 | 两种等概率结果为最小面与最高面，其后处理保底、定点。 | `battle_round.roll_for_side` | `rules_core._combat_equipment` |
| `formationBreakerAxe#1` | 1 | 逐张计数，实际增益与上限各有字段。 | `equipment_weapons` | `equipment._scroll_weapon` |
| `frayedBracers#1` | 1、1 | 每用一张卷轴自损一点，按次回调。 | `equipment_accessories` | `equipment_effects._opening_and_costs` |
| `gamekeepersBoots#1` | 1 | 与寒铁长枪同一目标范围，防御骰上限加一。 | `equipment_shoes` | `equipment_effects._targets_and_hp` |
| `lynxBoots#1` | 2 | 仅首次攻击保底两点。 | `equipment_shoes` | `equipment_effects._opening_and_costs` |
| `momentumHammer#1` | 1、2、2 | 首颗骰不超过二时下次攻击加二，最小面为一。 | `equipment_weapons` | `equipment_effects._faces_and_memory` |
| `luckySpear#0` | 2 | 特殊投法固定调用两次，面数与同点倍率另读。 | `equipment_weapons` | `equipment._lucky_spear` |
| `monsterHunterBlade#1` | 50、1 | 目标生命乘二严格低于上限时攻击加一。 | `equipment_weapons` | `equipment_effects._targets_and_hp` |
| `namelessKnightArmor#1` | 30、1 | 自身生命乘十严格低于上限乘三时防御骰面数再加一。 | `equipment_armor` | `equipment_effects._targets_and_hp` |
| `oldKnightSword#1` | 1 | 任一攻击骰为最高面时加一点额外伤害。 | `equipment_weapons` | `equipment_effects._faces_and_memory` |
| `parryShield#0` | 0、4 | 零伤触发一次反击，攻击骰上限加四。 | `equipment_armor` | `equipment_effects._damage` |
| `resonanceBell#0` | 1 | 根据出牌状态触发一次，多张不重复。 | `equipment_accessories` | `equipment._scrolls` |
| `reverseHourglass#0` | 1 | 首攻与首防分别多掷一颗。 | `equipment_accessories` | `equipment_effects._opening_and_costs` |
| `runnersBoots#1` | 1 | 首次防守时防御骰上限加一。 | `equipment_shoes` | `equipment_effects._opening_and_costs` |
| `starbreakerSword#1` | 1 | 任一攻击骰为最高面时下次攻击多掷一颗。 | `equipment_weapons` | `equipment_effects._faces_and_memory` |
| `steadfastCloak#1` | 2 | 比点落败时防御加二。 | `equipment_armor` | `equipment_effects._opening_and_costs` |
| `softArmor#1` | 0 | 普通攻击自减后按零截断。 | `battle_round._settle_attack` | `equipment._soft_armor` |
| `stoneheartArmor#1` | 1、3 | 防御骰出现一点时本次攻防减伤三点。 | `equipment_armor` | `equipment_effects._faces_and_memory` |
| `stormstepBoots#1` | 1、1 | 首轮由你攻击时多掷一颗。 | `equipment_shoes` | `equipment_effects._opening_and_costs` |
| `sunchaserBoots#1` | 3、3、50 | 开战时等概率选择攻击或防御加三。 | `equipment_shoes` | `equipment_effects._opening_and_costs` |
| `twinRapier#1` | 1 | 相邻攻击的首颗骰面改变时攻击加一，首击不触发。 | `equipment_weapons` | `equipment_effects._faces_and_memory` |
| `undyingKingPlate#1` | 50 | 首次致命伤害保留或恢复至一半生命，向上取整。 | `equipment_armor` | `equipment._damage` |
| `vanguardBoots#1` | 1 | 只在第一轮攻击触发。 | `equipment_shoes` | `equipment._opening` |
| `warDrumEarring#1` | 1、3 | 任一攻击骰掷出一点，下次防御加三。 | `equipment_accessories` | `equipment_effects._faces_and_memory` |
| `warDrumEarring#2` | 1、3 | 任一防御骰掷出一点，下次攻击加三。 | `equipment_accessories` | `equipment_effects._faces_and_memory` |
| `whetstoneDagger#1` | 2 | 每颗攻击骰保底两点。 | `equipment_weapons` | `equipment_effects._opening_and_costs` |
| `wornIronArmor#1` | 1 | 正伤害的最小值为一，另一端读 maxDamage。 | `equipment_armor` | `equipment._damage` |
| `scrollArsenal#0` | 1 | 首次达到 threshold 加一颗。 | `blessings.attack_dice_bonus` | `combat_scrolls._hand_thresholds` |
| `scrollArsenal#1` | 1 | 每满 step 再加一颗。 | `blessings.attack_dice_bonus` | `combat_scrolls._hand_thresholds` |
| `unlimitedBlades#0` | 1 | 选牌前从常规攻击可用池抽一张。 | `blessings.grant_attack_scrolls` | `combat_scrolls._opening` |
| `dragon/真·巨龙打击#1` | 0 | 先扣当前防御并按零截断，再处理装备。 | `battle_round._pre_roll_damage` | `monsters._dragon_strike` |
| `ragingBear/激怒#0` | 1 | 本场对手已用卷轴总数直接加到熊的攻击。 | `enemies` | `monsters._bear_rage` |
| `uncannyFlesh/崩解#0` | 0 | 前提是攻击后战斗仍在继续，扣除全部剩余生命。 | `enemies` | `monsters._flesh_attacks` |
| `uncannyFlesh/膨胀#0` | 2、3 | 已完成一次或两次攻击，下一次分别读 secondAttack 与 thirdAttack。 | `enemies` | `monsters._flesh_attacks` |
| `requisition#0` | 1 | 每名有手牌的对手随机移交一张。 | `map_events` | `scroll_hand._requisition` |
