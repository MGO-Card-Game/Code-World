# WO15 · 本机开发调试面板

**2026-12-12 已实现。** 用 Godot 编辑器或 Debug 包进入「本机双人」，按 `F3` 或从[局内菜单](../../work-orders/reference/wo15/menu.png)打开面板。再次按 `F3` 或点「收起」返回原场景。`Esc` 先退出搜索，再收起面板。正式包和 WebSocket 模式均已验证隔离。Steam 好友局尚未接入，实机复核列入 [WO16](../../work-orders/wo16-steam-multiplayer.md)。

![本机调试面板。二席从空手获得 156 张卷轴](../../work-orders/reference/wo15/panel.png)

[Web 调试面板](https://github.com/MGO-Card-Game/Code-World/blob/2e7dbcbdf430964a137e667b24f2d768195184a3/src/DebugPanel.tsx) · [状态修改逻辑](https://github.com/MGO-Card-Game/Code-World/blob/2e7dbcbdf430964a137e667b24f2d768195184a3/src/game/debug.ts) · [Godot 本机对局](../../../godot/scripts/shared/session/local_game.gd) · [迁移路线](../../godot-migration.md)

## 功能

面板可展开和收起。目标可在一席、二席之间切换，显示该席生命、位置、手牌数和装备数。切换调试目标保留当前行动者与正在查看的席位。

| 操作 | 预期结果 |
|---|---|
| 发牌与清空 | 可按卷轴种类发牌，提供力量、护盾、D20、巨龙快捷项。支持每种各发 3 张，以及清空目标手牌。 |
| 补装备 | 按类别补齐空槽，保留已有装备。遵守武器、防具、鞋履各 1 件、饰品 2 件的限制，同步生命上限与派生属性。 |
| 修改生命 | 可设为 1 或回满，始终处于 1 至当前上限之间。 |
| 移动棋子 | 可按编号和格名选择全图 96 格。直接定位时跳过落点结算，后续正常操作继续走规则引擎。 |

调试修改只作用于离线开发局。使用独立的本机调用入口，保留正式 `GameAction`、网络协议与 33 种动作的授权范围。修改后刷新当前席位视图，新增物品使用唯一实例 ID，清空旧的待播事件。若修改会让待提交的选择失效，禁用对应操作并显示原因。

## 验收

- [x] 空手一次发放 52 种卷轴各 3 张，共 156 张。验证翻页、战斗选牌、清空和交接后的暗牌。
- [x] 验证空槽、保留已有装备、重复补装、生命上限、档案与战斗数值。三个地区均能直接定位，不发奖、开战或重播事件。
- [x] 两席均可操作。重开和离开清除调试状态。Windows Release、WebSocket 双客户端和单人双席联机调试均无法修改状态。
- [x] 通过[主场景回归](../../../godot/tests/run_tests.gd)与 [WO10 快速对照](wo10-m3.md#复测命令)，已保存面板截图和测试记录。
- [ ] Steam 实机复核随 [WO16](../../work-orders/wo16-steam-multiplayer.md#验收) 执行。当前已验证普通房主没有编辑方法，伪造调试动作不能改变状态。

### 使用和实测数据

[调试面板](../../../godot/scripts/debug/local_debug_panel.gd)首次打开时选中当前操作席。金色边框标记修改目标，「操作中」标记当前接手窗口的旅者。修改目标不会切换视角，另一席只显示手牌数量。在[搜索列表](../../../godot/scripts/debug/debug_picker.gd)点选一项或按 Enter 选择首项，回到面板再点「发 1 张」或「直接定位」执行。

| 种子与操作 | 验证结果 |
|---|---|
| 108 · 二席先攻，切换到一席 | 力量、护盾、D20、巨龙各发一张，再从 [52 种卷轴](../../work-orders/reference/wo15/scrolls.png)中搜索「任意门」并发放。一席共 5 张，二席仍是操作席。 |
| 108 · 二席从空手批量发牌 | 156 个不同实例，[地图手牌](../../work-orders/reference/wo15/hand.png)共 20 页，末页 4 张。首战筛出 75 张可用牌，在[战斗第二页](../../work-orders/reference/wo15/battle.png)点选后[禁止清空并提示原因](../../work-orders/reference/wo15/selection-lock.png)。发牌、补装、回血保留选牌，取消选择后可清空并直接投骰。 |
| 52 · 二席领取宝箱并交接 | 156 张加上正常获得的 1 张，新操作席只见 157 张暗牌。领奖中改生命，金币卡仍显示「50 → 100」，实际余额保持 100。 |
| 38 · 保留已有装备 | 二席通过事件获得旧骑士长剑，补齐其他 4 槽后原剑的种类和实例号不变。[一席按类别补齐](../../work-orders/reference/wo15/equipment.png)，两席共 10 件装备，实例号不重复。 |
| 108 · 史莱姆战中补齐空槽 | 默认装备为铁剑、木盾、疾风绑腿、生命护符和墨竹手环。生命从 1/20 到 7/26，回满后[档案](../../work-orders/reference/wo15/profile.png)和战斗均为 26/26，攻击 6、防御 3、移动 2D7。 |
| 1 · 缴械、交易和 PvP | 验证弃牌、交易报价与已提交战斗选牌的保护。相遇由用例在 02 格建立。二席决斗受伤 6 点，补装后战斗和档案显示 20/26，独立地图生命为 26/26。 |
| 108 · 跨地区定位 | [96 格列表](../../work-orders/reference/wo15/tiles.png)支持编号、格名和地区名。依次定位 00 守关之门、06 旧木宝箱、34 古道守卫、[95 登顶补给](../../work-orders/reference/wo15/teleport.png)。[峰顶仍可投骰](../../work-orders/reference/wo15/summit.png)。核对完整状态，除目标坐标和清空待播事件外没有变化。回到 34 后投骰，移动事件从 34 出发。 |

### 隔离与回归结果

[GameClient](../../../godot/scripts/client/net/game_client.gd) 仅在开发版的离线开局创建[可编辑的本机局](../../../godot/scripts/debug/local_debug_game.gd)。修改使用规则引擎的实例号与装备属性计算，随后重新生成当前席位的裁剪视图。未新增正式动作、网络消息或房主权限。普通 [LocalGame](../../../godot/scripts/shared/session/local_game.gd) 和 [LocalHost](../../../godot/scripts/client/session/local_host.gd) 保持原接口。

| 项目 | 2026-12-12 结果 |
|---|---|
| Godot 4.8 stable | 工作区和首次导入副本各 2,095 项通过。独立 [WO15 用例](../../../godot/tests/ui/test_local_debug.gd) 109 项已计入总数，覆盖 960×540、1280×720、1920×1080。运行时错误和孤儿节点均为 0。项目保留 4.7 配置。 |
| 本机整局 | [WO14 回放](wo14-local-game.md#复测命令)通过 213 项棋盘检查及 12 局对照。两席各胜 6 局，重开前共 22,743 次输入，重开和下一手一致。 |
| 联机 | 实际连接 TypeScript 房间服。[房主和访客](https://github.com/MGO-Card-Game/Code-World/blob/2e7dbcbdf430964a137e667b24f2d768195184a3/godot/tests/run_ws_smoke.gd)及[单人双席](https://github.com/MGO-Card-Game/Code-World/blob/2e7dbcbdf430964a137e667b24f2d768195184a3/godot/tests/run_solo_debug_smoke.gd)拒绝本机修改，视图不变、没有待发请求。重连、交接、7 组奖励及静音和有声演出通过。 |
| Windows x86_64 | [5 次导出启动记录](../../work-orders/reference/wo15/windows-export.json)。Debug 可打开、发 156 张并补 5 件。分别排除和保留 `scripts/debug/*` 的两种 Release 均以默认参数和 `--dev-tools` 启动，菜单和 F3 都无入口。每次拒绝两席共 14 次修改，状态不变，能继续进入首战。保留脚本时直接调用编辑方法也被拒绝。临时测试包仅用于隔离验证，正式发行验收见 [WO17](../../work-orders/wo17-desktop-release.md)。 |
| WO10 Fast 与 Vitest | 快速对照两遍通过，每遍验证 33 种正式动作和 5,168 项授权判断。Vitest 62 个文件、699 项测试通过。 |

## 复测命令

在仓库根目录运行。首次检出先用 Godot 导入项目。桌面截图使用真实窗口，输出目录可自选。Windows 导出测试需要安装匹配版本的 x86_64 Debug 与 Release 模板，[脚本](../../../scripts/verify/check-export-isolation.ps1)会在独立目录创建临时工程并挂载[测试节点](../../../godot/tests/integration/export_isolation_probe.gd)，保留本次日志与 `report.json`。

```powershell
godot --headless --path godot --script res://tests/run_tests.gd
$shots = Join-Path (Get-Location) 'builds/checks/wo15-screens'
godot --path godot --resolution 960x540 --script res://tests/run_wo15_smoke.gd -- "--captures=$shots"
.\scripts\check-wo15-export.ps1
.\scripts\check-room.ps1
```

[房间服和双客户端复测](../../../godot/README.md#内容同步与测试)
