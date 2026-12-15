# WO19 · 沿途商栈与旅商补给

**2026-12-13 · Godot 客户端**　沿途商栈改为三列两行的货架。旅商补给保留两项直接购买操作。两处均可打开「我的背包」，关闭后回到原来的商品。库存、价格、掉落、装备槽和联机权限仍由房主结算。

[迁移进度](../../godot-migration.md) · [Godot 运行说明](../../../godot/README.md) · [75 个图标总览](../../work-orders/reference/wo19/gallery.png) · [图片来源与提示词](../../work-orders/reference/wo19/generation.json)

## 局内菜单

[棋盘](../../work-orders/reference/wo19/overview-960x540.png)、[战斗](../../work-orders/reference/wo19/cards-960x540.png)、商店、事件和[领奖](../../work-orders/reference/wo19/reward-speed-960x540.png)共用一个 32×32 菜单按钮，在倍速左侧留出 8 像素间距。弹层顶部不再重复显示席位和昵称。打开背包或本机暂停菜单时收起这两个按钮，返回后恢复原位。

本机双人可以在选购中暂停，继续时保留货架和预览。[联机菜单](../../work-orders/reference/wo19/online-menu-960x540.png)展开「离开房间」，再次点菜单、点外部或按 Esc 都可收起。打开菜单不会替玩家提交购买或退出房间。

## 沿途商栈

![山脚的林间杂货铺，左侧为店主，右侧为六件商品和购买后余额](../../work-orders/reference/wo19/foothill-960x540.png)

[同一货架改版前](../../work-orders/reference/wo19/before-shop.png) · [山脚大画布](../../work-orders/reference/wo19/foothill-1280x720.png) · [山腰的雪岭铁匠铺](../../work-orders/reference/wo19/mountainside-960x540.png) · [峰顶的星月遗迹](../../work-orders/reference/wo19/summit-960x540.png)

- 悬停或按 Tab 切换预览，单击或按 Enter 购买。箭头指向当前查看的商品。每件商品都有名称、类型和价格，卷轴和装备还显示稀有度。金币不足时保留图案与说明，在价格旁标出缺口。
- 查看装备时，左下角显示已穿戴的同类装备、效果和可用位置。两个饰品槽均可[同时对比](../../work-orders/reference/wo19/compare-4-960x540.png)。槽满时先提示「购买后需取舍」，购买后按原规则[选择替换或放弃](../../work-orders/reference/wo19/swap-960x540.png)。
- [支付](../../work-orders/reference/wo19/payment-960x540.png)和[入包](../../work-orders/reference/wo19/gear-receipt-960x540.png)沿用对局事件时钟。已购买的商品[原位售罄](../../work-orders/reference/wo19/sold-960x540.png)。暂时隐藏可回到棋盘，点「回到商栈」恢复。离开商栈才会结束这次选购。
- 联机中，[选购者](../../work-orders/reference/wo19/shop-owner.png)能看到卷轴，[其他玩家](../../work-orders/reference/wo19/shop-observer.png)只看到牌背。等待席可以查看公开商品或自己的背包。等待服务器回复时锁定购买和离开操作。

## 旅商补给

![篝火旁的旅商，生命已满时禁用治疗](../../work-orders/reference/wo19/camp-960x540.png)

[改版前](../../work-orders/reference/wo19/before-camp.png) · [受伤时的治疗预览](../../work-orders/reference/wo19/camp-hurt-960x540.png) · [购买卷轴后](../../work-orders/reference/wo19/camp-scroll-960x540.png) · [治疗反馈](../../work-orders/reference/wo19/healing-960x540.png) · [治疗后余额不足](../../work-orders/reference/wo19/camp-healed-960x540.png)

到达安全营地或守关门并完成结算后，在结束回合前打开旅商。神秘卷轴售价 100 金币，治疗售价 40 金币，最多恢复 5 点生命。18/20 时预览和实际治疗量都是 2 点。购买后可以继续补给，离开旅商不结束回合。

## 资源和实现

[场景和图集](../../../godot/assets/shop/)由内置 ImageGen 生成。三张商栈立绘各 160×212，旅商立绘 160×160，均按两倍显示。四张背景各 480×270，随窗口按整数倍铺满。七张透明原稿切出 69 件装备、3 项永久成长、神秘卷轴、药水和钱袋，每格 32×32。货架上的明牌卷轴沿用已有的 64×64 插画。原稿存放在项目外。

[图集索引](../../../godot/scripts/client/ui/art/shop_art.gd)指定每组的切片顺序。将 15 份原稿按[生成清单](../../work-orders/reference/wo19/generation.json)命名后，在仓库根目录运行 `godot --headless --path godot --script ../scripts/import-shop-art.gd -- <原稿目录>`，再用 Godot 导入资源。[导入脚本](../../../scripts/art/import-shop-art.gd)按透明边界校准切片，用最近邻采样输出图片。

[弹层](../../../godot/scripts/client/ui/shop/shop_casino_overlay.gd)管理购买、旁观和回执。[柜台](../../../godot/scripts/client/ui/shop/shop_counter.gd)处理布局、焦点和同槽对比。[商品卡](../../../godot/scripts/client/ui/shop/shop_card.gd)在取图之前检查卷轴可见性。[店内背景](../../../godot/scripts/client/ui/shop/shop_scenery.gd)只按已收到的事件显示付款和回血。旧 Web 版、数值表、规则和房间协议没有改动。

## 验收

| 范围 | 结果与测试条件 |
|---|---|
| [商店交互](../../../godot/tests/ui/test_shop_ui.gd) | 310 项通过。覆盖 960×540、1280×720、1920×1080 三种窗口，最后一种为 960×540 画布放大两倍。检查文字、焦点、鼠标和键盘混用、背包往返、空槽与满槽、连续购买、切速、暂停、跳过和换席。 |
| 首掷与边界 | 种子 10 首掷自然进入山脚商栈。前后对照图预置 200 金币。山腰、峰顶从当地商栈前一格掷 1 点并预置 850 金币。满槽预置 750 金币与五件装备。[长文测试](../../work-orders/reference/wo19/long-0-960x540.png)使用 16 字名字和特选商品。旅商用种子 4，从第 31 格掷 1 点，预置 200 金币，治疗分支扣掉 2 点生命。 |
| [本机 WebSocket 房间](../../../godot/tests/integration/run_shop_room.gd) | 2、3、4 席分别用种子 10、236、126，二席首掷进店，以初始 50 金币买第一张卷轴，余额分别为 10、20、0。检查断线回座、暗牌裁剪、快速双击和离店。双人房另验等待席回座。共用的地图事件联机测试也通过。未连接公网或跨设备实测。 |
| [主场景回归](../../../godot/tests/run_tests.gd) | 3,360 项通过，运行错误和孤立节点均为零。另通过 309 项棋盘操作检查与 [12 局完整回放](wo14-local-game.md#复测命令)，两席各胜 6 次，逐步核对 22,743 次输入。 |
| [Windows 导出](../../../godot/tests/integration/export_isolation_probe.gd) | Godot 4.8 Debug 和 Release 在临时目录中验证四套场景和 75 个图标，首掷进入商栈并购买卷轴。独立试玩包完成解压、文件一致性和启动检查。用 Godot 加载发行 PCK，验证[初始 50 金币的货架](../../work-orders/reference/wo19/release-shop.png)、菜单暂停、继续和购买。[正式联机测试包和公网复测](../../guides/server-and-deploy.md#2026-12-13-上线记录) |

### 复测命令

在仓库根目录使用 Godot 4.8。第一条命令启动后选择「本机双人」，点击移动骰即可到达商栈。

```powershell
godot --path godot -- --local-seed=10
$shots = (New-Item -ItemType Directory -Force -Path 'node_modules/.cache/wo19-shots').FullName
godot --path godot --resolution 960x540 --audio-driver Dummy --script res://tests/run_presentation_smoke.gd -- --shops "--captures=$shots"
godot --path godot --resolution 960x540 --audio-driver Dummy --script res://tests/run_shop_room.gd -- "--captures=$shots"
godot --headless --path godot --script res://tests/run_tests.gd
```
