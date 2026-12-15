# WO23 · 地图与战斗出牌演出

玩家要能在一次动作中看清谁出了哪张卷轴，以及它影响了什么。沿用现有像素卡图、稀有度边框和玩家识别色。三个阶段分开验收。

## 第一步 · 通用出牌（2026-12-13 已完成）

- [x] 地图上，确认出牌后从手牌位置飞出，在棋盘中央放大展示。显示出牌人、牌名和简短效果，收束后接现有走格、回血、选人或战斗开场。取消选点、无效操作和被迫弃牌不亮牌。
- [x] 战斗中，按公开的结算顺序亮出双方卷轴。同一人连打多张时错开入场、并排展示，超出容量时分批。卡牌缩到出牌人一侧保留至本轮结束。普通战场和上下布局的首领战都要避开掷骰、血条和伤害提示。
- [x] 仅使用当前席位收到的公开事件。对方提交选择时不暴露牌名、牌数或手牌位置。观战、换席和本机双人都能识别出牌人。
- [x] 复用事件队列的时钟、卷轴音效和跳过逻辑。重复广播不重播，菜单暂停、1×/2×、跳过、换局和回座均正确清理。保留原规则、随机数、网络消息和战报顺序。
- [x] 核对最小画布、宽屏、跨页选牌、连续同名牌、提前击败、无牌掷骰和切换目标。记录实机截图与回归结果。

### 节奏与布局

[回放控制器](../../godot/scripts/client/playback/playback_controller.gd)只对公开的 `scrollConsumed` 事件做展示分组。同一出牌人连续使用卷轴时，每组三张，间隔 100 毫秒。其他事件或出牌人变化会结束这一组。原速下一、二、三张分别占 0.9、1.0、1.1 秒。攻方直接击败对手时，未结算的防守牌不会出现。

[共用亮牌层](../../godot/scripts/client/ui/effects/scroll_cast.gd)从本席手牌或背包飞出，其他玩家的牌从头像或角色位置飞出。战斗双方各保留最近三张小卡，额外张数用数字标记。窄画布三张同组时缩至手牌的 1.5 倍，其他情况放大至两倍。上下对峙的首领战将卡面移到左侧，小卡落在左下方。

### 实机验收

| 场景 | 截图与检查点 |
|---|---|
| 地图 | [任意门](reference/wo23/map.png)显示目的地。[背包用药](reference/wo23/inventory.png)亮牌时仍显示治疗前生命。 |
| 本机双人 | [攻方连打](reference/wo23/attack.png)、[防守亮牌](reference/wo23/defense.png)、[双方掷骰](reference/wo23/roll.png)依次播放。 |
| 峰顶巨龙 | [三张同名牌](reference/wo23/triple.png)避开旅者和生命条。[宽屏下一批](reference/wo23/boss-wide.png)保留前三张。 |

Godot 4.8 主场景回归通过 3,780 项检查，运行错误和孤立节点均为零。[出牌专项](../../godot/tests/ui/test_scroll_cast.gd)在桌面渲染下单独通过 21 项检查。联机可见性使用[三席视图](../../godot/tests/ui/test_battle_pvp.gd)验证，未连接公网服务器。以下命令在仓库根目录执行。

```powershell
godot --headless --path godot --resolution 960x540 --script res://tests/run_tests.gd
$shots = (New-Item -ItemType Directory -Force -Path builds/checks/wo23).FullName
godot --path godot --resolution 960x540 --script res://tests/integration/run_presentation_smoke.gd -- --scroll-casts --muted "--captures=$shots"
```

## 第二步 · 分类与稀有度

按攻击、防御、治疗、传送和干扰等效果安排飞向目标的轨迹与落点反馈。普通牌轻闪，R、SR、PR 逐级增加光边、粒子与音效层次。大量连用时限制粒子和叠音，保留清晰的牌名与结果。

## 第三步 · 单卡专属演出

优先评估任意门的双向门洞、突破（`rewriteFate`）的骰面锁定和巨龙打击的冲击演出。单卡演出沿用通用出牌的公开时机和播放控制。专属素材缺失时仍能正常亮牌和结算。
