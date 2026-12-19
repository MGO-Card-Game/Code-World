# WO9 · 棋盘移动

**2026-12-01 · 已完成**　验收记录来自提交 `5f75fcb` 的 `docs/godot-migration.md`，归档时按当时的回放脚本整理。

移动骰落定后，棋子沿环路逐格行进，中央提示显示起点、终点和落点类型，随后进入遭遇或事件。

## 固定对局验收

| 种子 | 路线 | 验收结果 |
|---|---|---|
| `108` | 1 → 2 → 3 | 棋子逐格移动，先显示 3 号战斗格的落点提示，再进入[史莱姆战斗](wo8-slime-combat.md)。 |
| `175` | 从 1 号格走到 6 号隧道，再传送至 3 号出口 | 到达入口后显示传送，直接切至出口，随后恢复棋盘操作。 |

棋盘回归另查环路首尾、倒退、跨区域转移和跳过。正向从 31 号格经 0 号格到 1 号格，倒退时按反向路线过门。跨区域后显示目的地地图，跳过演出时直接显示最终位置。

当时使用 `godot/tests/run_presentation_smoke.gd` 和 `godot/tests/test_anim_playback.gd`。现行入口见[固定对局回放](../../../godot/tests/integration/run_presentation_smoke.gd)、[棋盘回归](../../../godot/tests/ui/test_anim_playback.gd)和[运行说明](../../../godot/README.md#内容同步与测试)。
