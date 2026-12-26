# 历史工单与设计资料

当前开发入口见[在办工单](../godot-migration.md#后续工单)、[项目进度](../godot-migration.md)、[游戏规则](../guides/game-rules.md)、[内容扩展](../guides/content-extension.md)和[构建部署](../guides/server-and-deploy.md)。

## 已完成的工单

原验收日期、提交号、当时的命令与结果保留在各工单中。历史路径以当时的仓库根目录为起点，已移出的源文件和旧测试用纯文本标注。复现旧结果时应使用记录中的对应版本。旧 Web 工程见 [Code-World-Web](https://github.com/Rys1amNXxx/Code-World-Web)。原始截图、录屏、生成参数与回归报告仍在 [work-orders/reference/](../work-orders/reference/)。

| 工单 | 记录 |
|---|---|
| WO8 | [史莱姆战斗样板](work-orders/wo8-slime-combat.md) |
| WO9 | [棋盘移动与隧道传送](work-orders/wo9-board-movement.md) |
| WO10 | [规则迁移](work-orders/wo10-godot-rules-engine.md) · [M1](work-orders/wo10-m1.md) · [M2](work-orders/wo10-m2.md) · [M3 方案](work-orders/wo10-m3-plan.md) · [整局验收](work-orders/wo10-m3.md) |
| WO11 | [战斗画面精修](work-orders/wo11-battle-screen-polish.md) |
| WO12 | [像素美术资产](work-orders/wo12-pixel-art-assets.md) |
| WO13 | [地图界面优化](work-orders/wo13-map-ui-polish.md) |
| WO14 | [本机双人](work-orders/wo14-local-game.md) |
| WO15 | [本机调试](work-orders/wo15-local-debug.md)，Steam 实机复核跟随 [WO16](../work-orders/wo16-steam-multiplayer.md) |
| WO18 | [地图事件](work-orders/wo18-map-event-ui.md) |
| WO19 | [商栈与补给](work-orders/wo19-shop-ui.md) |
| WO20 | [分层战利品与沿途商栈](work-orders/wo20-stage-rewards.md) · [固定卡池对照](work-orders/wo20-stage-rewards.md#5-固定卡池对照)，扩池后由 [WO21](../work-orders/wo21-pool-depth.md) 复测 |
| WO24 | [Web 归档与 Godot 仓库清理](work-orders/wo24-archive-web-and-pure-godot.md) |
| WO25 | [首批新增卡牌与临时牌角标](work-orders/wo25-new-cards.md) |
| WO27 | [新地图事件](work-orders/wo27-bandit-raid-event.md) |
| WO28 | [宝箱奖励调整与 300 金币大奖](work-orders/wo28-treasure-rewards.md) |
| WO30 | [怪物数值调整与「狡黠的」词条](work-orders/wo30-monster-tuning.md) · [怪物图鉴](../guides/monster-bestiary.md) |
| WO31 | [鬼切动态稀有度与三次强化进化「里·鬼切」](work-orders/wo31-oni-evolution.md) |
| WO32 | [武器与防具调整（新增两件、重做四件）](work-orders/wo32-equipment-rework.md) |
| WO33 | [六张战斗卷轴与朗基努斯之枪](work-orders/wo33-new-battle-scrolls.md) |
| WO34 | [宝箱怪伏击、贪婪与固定掉落](work-orders/wo34-treasure-mimic.md) · [战利品实机图](../work-orders/reference/wo34/rewards.png) |
| WO35 | [SR 饰品王者之戒](work-orders/wo35-kings-ring.md) |
| WO36 | [八张卷轴、地图陷阱与 PvE 主动撤退](work-orders/wo36-new-utility-scrolls.md) |
| WO37 | [PvE 战后卷轴三选一与独立装备掉落](work-orders/wo37-pve-scroll-rewards.md) · [首轮模拟数据](work-orders/wo37-pve-scroll-rewards.md#首轮模拟数据) |
| WO40 | [九张怪物立绘与两阶段切换](work-orders/wo40-new-enemy-portraits.md) · [全敌人立绘对照](../work-orders/reference/wo40/lineup.png) |
| WO42 | [新增四种精英与四种漫游怪](work-orders/wo42-new-enemies.md) · [怪物图鉴](../guides/monster-bestiary.md) |
| 治理 | [结构优化与规范治理](work-orders/governance-stage-0.md) · [Phase 1](work-orders/governance-phase-1.md) · [Phase 2](work-orders/governance-phase-2.md) · [Phase 3](work-orders/governance-phase-3.md) · [Phase 4](work-orders/governance-phase-4.md) · [Phase 5](work-orders/governance-phase-5.md) · [Phase 6](work-orders/governance-phase-6.md)，听感试听跟随 [WO15.5](../work-orders/wo15.5-audio-plan.md#试听验收) |

## 设计资料

[设计草稿](drafts/)保留早期卡牌、数值与界面想法。以下三份设计记录对应原 Web 工程。核实现行规则时请查阅 [Godot 数据](../../godot/data/)及[规则实现](../../godot/scripts/shared/rules/)。

- [怪物内容结构重构](specs/2026-08-06-enemy-content-restructure-design.md)
- [商店格设计](specs/2026-08-08-shop-tile-design.md)
- [不屈意志原地复活](specs/2026-08-11-unyielding-will-respawn-design.md)
