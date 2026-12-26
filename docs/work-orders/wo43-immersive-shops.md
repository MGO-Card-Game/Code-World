# WO43 · 沉浸式经营场景重构

**2026-12-26 · 阶段 1～3 已完成**　三地商栈和雪岭铁匠铺已接入 960×540 构图。[山腰与峰顶](#阶段-2-山腰与峰顶) · [商栈演示](reference/wo43/markets-demo.mp4) · [雪岭铁匠铺](#阶段-3-铁匠铺) · [锻造演示](reference/wo43/forge-demo.mp4)。阶段 4～7 尚未实施。

[工单索引](../godot-migration.md#后续工单) · [WO39 构图与分层方案](wo39-ui-craft-redesign.md#山脚商栈效果图与分层方案) · [现有商栈操作](../../godot/README.md#沿途商栈铁匠铺和旅商补给) · [复测与交付](#复测与交付)

![山脚商栈实机，店主站在无招牌的柜台后，六件商品分两排陈列](reference/wo43/after-foothill-960x540.png)

上图为 Godot 实机。与 [WO39 构图稿](reference/wo39/foothill-shop-original-sprites.png)相比，取消店名招牌，保留店主和空柜台的完整光影。六个底座、商品、价签与操作入口分别绘制。下方两张为重构前的实机截图，使用同一批货，分别检查选购和满槽取舍。

| [持有 200 金币，预览八面骰印](reference/wo43/before-foothill-960x540.png) | [持有 750 金币，预览黑日碎片与两件现有饰品](reference/wo43/before-compare-4-960x540.png) |
|---|---|
| ![山脚货架与购买后余额](reference/wo43/before-foothill-960x540.png) | ![双饰品对比与取舍提示](reference/wo43/before-compare-4-960x540.png) |

## 范围与顺序

| 阶段 | 优先级 | 独立交付 |
|---|---|---|
| [1 山脚商栈](#阶段-1-山脚商栈) | P0 | 六件实物、价签、对比和完整买卖流程 |
| [2 山腰与峰顶](#阶段-2-山腰与峰顶) | P0 | 共用选购交互，分别完成云海商栈和星月遗迹 |
| [3 铁匠铺](#阶段-3-铁匠铺) | P0 | 从挂架取装备，在铁砧前预览并确认加工 |
| [4 旅商补给](#阶段-4-旅商补给) | P1 | 篝火摊布上的卷轴与药瓶，支持连续补给 |
| [5 赌场](#阶段-5-赌场) | P1 | 实体转盘、奖品木牌与停针反馈 |
| [6 交易台](#阶段-6-交易台) | P1 | 双方托盘、金币袋与成交清单 |
| [7 装备回收与卷轴出售](#阶段-7-装备回收与卷轴出售) | P2 | 收购台、实收预览和损失确认 |

各阶段独立提交、截图和复测。尚未轮到的场景保留现有入口与行为。阶段 1～4 沿用各店原有的收购服务，商栈和旅商可卖卷轴、回收装备，铁匠铺可回收装备。阶段 7 再统一改造收购流程。

**工程边界**　改动限于客户端表现、素材、相关测试与文档。沿用规则、报价、随机序列、房间服、协议、音效和播放时序。保留原生按钮的焦点、禁用状态与读屏文本。物件和文字共用一次操作，装饰层不截获输入。菜单、倍速、暂时隐藏和返回路径按原场景保留。

## 阶段 1 山脚商栈

### 先试摆，再接入

- [x] **分层构图**　店景、店主与空柜台合绘为 480×270 底图，店主按人物轮廓设置独立热区。960×540 画布上底图放大 2 倍，依次叠加投影、底座、实物、高光与价签。后续若要单独替换店主或制作人物动画，需拆出人物层。
- [x] **六种底座**　后排放防具木架、卷轴纸面、鞋履木台，前排放武器绒布、饰品软垫、成长铜盘。复用 [32×32 商品图标](../../godot/scripts/client/ui/art/shop_art.gd)和 [64×64 卷轴插图](../../godot/scripts/client/ui/art/pixel_sprites.gd)，用最近邻整数倍缩放。已检查长枪、宽盾和小饰品，首批沿用原图。
- [x] **常驻信息与收购**　价签保留短品名、价格和适用的[稀有度菱钻](../../godot/scripts/client/ui/art/rarity_mark.gd)。余额与手牌数避开右上角菜单、倍速和暂时隐藏。左下行囊打开背包，右下路牌离店。点击店主或对话气泡弹出「出售卷轴」「回收装备」，按 Esc 或点击外部安全收起。
- [x] **看货与对比**　鼠标悬停或 Tab 聚焦时，商品和价签同步突出。台沿共用一张说明纸，显示名称、品质、效果和购买后余额。选中装备时按需展开同槽对比，满饰品栏同时展示两件旧物与「购买后需取舍」。切回卷轴时收起对比，六件货物保持原位。

### 接入真实货架

- [x] [抽货规则](../../godot/scripts/shared/rules/shop.gd)当前生成一张卷轴、武器／防具／鞋具／饰品各一件和一项永久成长。按品类选择底座，以同次到店的 `offer.id` 绑定货位和动作，按 `offer.price` 标价。构图顺序与报价数组顺序可以不同，重复品类也要能分别选购。
- [x] 复用[报价与购买动作](../../godot/scripts/client/ui/shop/shop_casino_overlay.gd)、[商品状态](../../godot/scripts/client/ui/shop/shop_card.gd)及[余额与装备对比](../../godot/scripts/client/ui/shop/shop_counter.gd)。现有 [ActionList](../../godot/scripts/client/ui/common/phase_modal.gd) 使用网格布局，错落摆放只调整商栈的布局和热区，保留其他弹层的排列。商品与价签指向同一按钮，单击或 Enter 只提交一次 `buyShopOffer`。
- [x] 付款、入包、装备取舍沿用[原场景与事件](../../godot/scripts/client/ui/shop/shop_scenery.gd)。请求等待期间锁定提交，成交后原位留空托盘或售罄牌。开关背包、暂隐恢复和重复广播保持货位及预览，切换席位或离店清理本席信息。

### 山脚验收

使用[商栈实机用例](../../godot/tests/ui/test_shop_ui.gd)的种子 `10` 和预置余额。下表金额仅作复测样例。阶段 1 通过以下检查后再推广。

| 检查 | 通过条件 |
|---|---|
| [x] 选购与缺钱 | 200 金币时能直接找到买得起的两件货。八面骰印标价 40，预览余 160。逐日靴标价 490，提示差 290。键盘聚焦可购物品后移鼠标至缺钱商品，按 Enter 不扣款。 |
| [x] 满手与售罄 | 手牌 20/20 时能看卷轴效果及出售入口。卖牌后原货架恢复可买。买走一件后其余五件不移位，重复点击不再扣款。 |
| [x] 双饰品 | 预置 750 金币和满饰品栏，黑日碎片标价 260，预览余 490。两件旧物说明、取舍提示和新品效果可同时读清，完成取舍后回到原柜台。 |
| [x] 换席与旁观 | 全桌能查看未售卷轴的名称、插图、品质、价格、效果和读屏说明。旁观席能看自己的背包，不能代买、代卖或离店。换席后无上席差额和装备对比残留。 |
| [x] 布局与输入 | 三档窗口中六件商品、价签和余额同屏可见。长说明和五位数金额不截断。逐个点击商品和价签，命中与焦点一致，切换键鼠、暂停、收起再恢复均无误购。 |

**2026-12-26 实机记录**　Godot 4.8 stable。窗口 [960×540](reference/wo43/after-foothill-960x540.png)、[1280×720](reference/wo43/after-foothill-1280x720.png)、[1920×1080](reference/wo43/after-foothill-1920x1080.png) 均已复测。截图来自视口，1920×1080 窗口显示 2 倍的 960×540 逻辑画布。

| [点店主收购](reference/wo43/merchant-960x540.png) | [双饰品取舍](reference/wo43/after-compare-4-960x540.png) |
|---|---|
| ![出售卷轴与回收装备](reference/wo43/merchant-960x540.png) | ![同时查看黑日碎片和两件已装备饰品](reference/wo43/after-compare-4-960x540.png) |

[满手](reference/wo43/full-960x540.png) · [售罄](reference/wo43/after-sold-960x540.png) · [旁观](reference/wo43/after-waiting-960x540.png) · [长说明与五位数余额](reference/wo43/after-long-4-960x540.png)

- [柜台与店主交互](../../godot/scripts/client/ui/shop/market_counter.gd)复用原按钮和收购流程。[实物陈列](../../godot/scripts/client/ui/shop/market_display.gd)按商品类别选用底座，按报价 ID 固定位置。已逐件通过实物和价签两种入口购买，另测反序广播和同款商品。
- [店景](../../godot/assets/shop/forest_counter.png)、[底座](../../godot/assets/shop/displays.png)和[背包与离开](../../godot/assets/shop/forest_nav.png)使用内置 ImageGen 生成。原稿按[提示词记录](reference/wo43/generation.json)中的顺序交给[导入脚本](../../scripts/art/import-shop-counter.gd)，采用最近邻采样与二值透明。现有商品原图未改动。
- 桌面回放 `--shops` 907 项、`--hands` 175 项，无界面 `--ui=shop` 1,554 项、`--ui=session` 1,991 项。完整回归 20,344 项通过，架构检查 179 个文件，零违规、零运行时错误、零孤立节点。[回环房间测试](../../godot/tests/integration/run_shop_room.gd)通过 2、3、4 席选购与 2 席旁观。
- 素材规格 177/177、像素工具测试 12 项通过。同步补登记原有的决斗卷轴图集（六张）、朗基努斯之枪与王者之戒。四档导出清单检查通过，客户端包含新增三张贴图，房间服不包含。

## 阶段 2 山腰与峰顶

**2026-12-26 · 已完成**　[实机演示](reference/wo43/markets-demo.mp4)由 Godot 本机双人测试场景录制，时长 23.5 秒，无声。前半段在云海商栈选购无影剑并打开收购菜单，约第 9 秒切到星月遗迹，查看黑日碎片与两件旧饰品并完成替换。

| [云海商栈](reference/wo43/cloud-counter-960x540.png) | [星月遗迹](reference/wo43/star-counter-960x540.png) |
|---|---|
| ![红围巾旅商、暖炉与雪山，桌上摆放羊毛衬垫和罗盘托盘](reference/wo43/cloud-counter-960x540.png) | ![银发店主、星仪与雷云，紫晶石台面上有星轨、月牙托架和星纹绒布](reference/wo43/star-counter-960x540.png) |
| [改造前](reference/wo43/before-mountainside-960x540.png) · [同一批货改造后](reference/wo43/after-mountainside-960x540.png) · [收购](reference/wo43/cloud-merchant-960x540.png) · [缺钱](reference/wo43/mountainside-short-960x540.png) · [旁观](reference/wo43/after-mountainside-waiting-960x540.png) | [改造前](reference/wo43/before-summit-960x540.png) · [同一批货改造后](reference/wo43/after-summit-960x540.png) · [收购](reference/wo43/star-merchant-960x540.png) · [售罄](reference/wo43/summit-sold-960x540.png) · [旁观](reference/wo43/after-summit-waiting-960x540.png) |

- [x] **三地共用选购操作**　以所在格的地区选择[店景、底座与背包路牌](../../godot/scripts/client/ui/art/shop_art.gd)。店主沿用静态合绘，山腰窗外飘雪、峰顶水晶闪光跟随演出时钟。三地均无常驻招牌，点店主或气泡打开收购菜单。云海商栈的指南针和星月遗迹的浮晶也在店主热区内。
- [x] **真实报价与成交**　[商栈回放](../../godot/tests/ui/test_shop_ui.gd)用种子 `10` 将旅者预置在目标商栈前一格，按真实落点生成货架。逐件检查实物、价签、缺钱、售罄、满槽取舍、收起恢复与四人换席旁观。[收购回放](../../godot/tests/ui/test_hand_overlay.gd)覆盖满手卖牌、稀有牌确认、回收损失、取消后焦点和到账后返回原店。
- [x] **窗口适配**　复测 960×540、1280×720（[山腰](reference/wo43/after-mountainside-1280x720.png) · [峰顶](reference/wo43/after-summit-1280x720.png)）、1920×1080，并在同一货架切换 1600×900 和 1280×540（[山腰](reference/wo43/after-mountainside-resize-1280x540.png) · [峰顶](reference/wo43/after-summit-resize-1280x540.png)）。[背景绘制](../../godot/scripts/client/ui/shop/shop_scenery.gd)用侧架、夜空和空台面补足余量，保持人物与商品的整数倍缩放。

**演示条件**　测试预置位置与余额，沿用现有抽货、定价和结算。山腰种子 `237`，450 金币买入 230 金币的无影剑，余 220。峰顶种子 `175`，预置满装备栏，750 金币买入 170 金币的[黑日碎片](reference/wo43/star-comparison-960x540.png)，付款后余 580，换下生命护符回收 20，最终余额 600。

**素材与复测**　内置 ImageGen 的[参考图与完整提示词](reference/wo43/regional-art.json)按地区记录。[导入脚本](../../scripts/art/import-shop-counter.gd)依次接收店景、陈列底座和导航三张原稿，第四个参数为 `mountainside` 或 `summit`。输出 [山腰店景](../../godot/assets/shop/cloud_counter.png) · [底座](../../godot/assets/shop/cloud_displays.png) · [背包与离开](../../godot/assets/shop/cloud_nav.png) 和 [峰顶店景](../../godot/assets/shop/star_counter.png) · [底座](../../godot/assets/shop/star_displays.png) · [背包与离开](../../godot/assets/shop/star_nav.png)。

- Godot 4.8 stable 完整回归 20,928 项通过，架构扫描 179 个文件，无违规、运行时错误或孤立节点。桌面回放 `--shops` 1,431 项、`--hands` 229 项，无界面 `--ui=shop` 2,132 项、`--ui=session` 1,997 项通过。
- [回环房间测试](../../godot/tests/integration/run_shop_room.gd)通过 2～4 席选购和 2 席旁观。另在本地房间服预置山腰、峰顶位置及 850 金币，两地各跑 2、3、4 席选购和 2、4 席旁观，共 10 次。断线回座后货架、权限和购买结果均一致。
- 素材规格 183/183，像素工具测试 12 项通过。四档导出清单及 [Windows 导出隔离测试](../../scripts/verify/check-export-isolation.ps1)通过，五种运行配置均在包内打开两地柜台、与店主交谈并成功购买。

### 三地商栈窗口与悬停修正

[山脚实机，鼠标悬停店主气泡](reference/wo43/foothill-hover-2560x1348.png)使用 2560×1348 窗口，截图为 1280×674 逻辑画布。测试预置石之戒指售价 420 金币，持有 200 金币。三地商栈只延展空台面，保留柜台正面的原画纹理。背包、说明栏和离开按钮距底边均为 8 个逻辑像素。鼠标悬停时显示手形光标，键盘聚焦时点亮气泡尖角。

[商栈回放](../../godot/tests/ui/test_shop_ui.gd)检查窗口变化后的底边距离，桌面模式再采样柜面纹理和气泡悬停前后的画面。桌面商栈回放 1,642 项、完整回归 21,135 项通过。

## 阶段 3 铁匠铺

**2026-12-26 · 已完成**　[23 秒无声实机](reference/wo43/forge-demo.mp4)演示换装备、选材料、取消回收、确认铭刻与鬼切进化。使用本机测试对局，回放指针指示实际点击位置。约第 16 秒切到另一局第三次强化。沿用[加工规则](../guides/game-rules.md#57-雪岭铁匠铺)和 [WO44](wo44-resolution-and-scaling.md) 的统一缩放。

| [锤子预览强化](reference/wo43/forge-960x540.png) | [刻刀选材](reference/wo43/forge-inscribe.png) |
|---|---|
| ![铁匠、挂架、砧上的回响之剑和强化工单](reference/wo43/forge-960x540.png) | ![选中精准卷轴后工单显示消耗和余额](reference/wo43/forge-inscribe.png) |
| [改造前](reference/wo39/after-forge.png) · [试摆](reference/wo43/forge-prototype.png) · [空槽](reference/wo43/forge-empty.png) · [差 1 金币](reference/wo43/forge-short.png) | [举锤](reference/wo43/forge-strike.png) · [进化](reference/wo43/forge-awaken.png) · [强化、铭刻和湖中女神附注](reference/wo43/forge-notes.png) |

| 玩家动作 | 房间里的反馈 |
|---|---|
| 进店、点右墙挂架 | 左侧炉边站白胡子铁匠，右墙只挂自己穿戴的武器、防具和鞋。点选后，装备移到中央铁砧，原位留下挂钩、轮廓与名称。没有装备时标出部位空位。 |
| 点砧旁的锤子或刻刀 | 锤子预览强化。刻刀展开可用卷轴，选中后砧面亮起蓝光，工单显示材料和效果。鞋具只有强化，符匠刻刀只有铭刻。点铁匠或气泡打开装备回收，取消后回到当前预览。 |
| 核对工单、确认落锤 | 砧前一张工单列出变化、消耗、工费和余额。覆盖时写明新旧卷轴和损失，按钮改为「确认覆盖」。选材、换装备、取消均不扣款。 |
| 收到成交结果 | 保持铁砧位置，强化用橙色火星，铭刻用蓝色刻纹，鬼切保留专属进化。按付款事件同步锤击、音效和余额，完成后展示成品与收据。 |

实机回放使用[种子 59](../../godot/tests/ui/test_forge_ui.gd)，预置 240 金币和三件装备。回响之剑的强化报价是 140 金币，确认后会剩 100。演示中改选精准卷轴，确认铭刻花了 80，余 160。每次到店最多加工一次，分次到店可让强化和铭刻共存。回收不占加工次数。旁观者看不到待选材料和报价操作，换席清除上一个人的选材。

- [x] [挂架、工具和铁匠热区](../../godot/scripts/client/ui/shop/forge_fixtures.gd)使用原生按钮。[报价](../../godot/scripts/client/ui/shop/forge_quote.gd)和[演出](../../godot/scripts/client/ui/shop/forge_stage.gd)沿用原规则、事件与节拍。进化时夕照从砧面升起，最终回到雪山背景。
- [x] 内置 ImageGen 生成[房间和锤砧底图](../../godot/assets/shop/forge_workshop.png)及[锤子和刻刀图集](../../godot/assets/shop/forge_tools.png)。[原始提示词](reference/wo43/forge-art.json) · [最近邻导入脚本](../../scripts/art/import-forge.gd)。房间 480×270，工具每格 64×64，透明度二值化。
- [x] [铁匠铺实机回放](../../godot/tests/ui/test_forge_ui.gd)通过 133 项，覆盖缺钱、无装备、只可铭刻、材料翻页、覆盖旧铭刻的损失提示、旁观隐藏、切屏、回收返回、进化和重复广播。另以现有装备与可用材料组合检查 1,181 份工单的可见行数和边界。5 种 Windows 导出运行配置均能从本机对局进入铁匠铺、选材和完成铭刻。[全局复测记录](wo44-resolution-and-scaling.md#实机结果)

## 阶段 4 旅商补给

- [ ] 将[旅商的两行商品](reference/wo19/camp-960x540.png)摆到篝火旁的摊布上。卷轴保留神秘牌面，药瓶展示实际恢复量与前后生命。保留背包、出售、回收和离开入口。
- [ ] 验收满血、残血、缺钱、满手牌、连续购买两张同名卷轴和卖出后继续补给。检查收据与摊位切换，结算后仍可继续购买。

## 阶段 5 赌场

- [ ] 放大[转盘](reference/wo39/after-casino-wheel.png)，用奖品图标、名称和右对齐概率组成木牌清单，去掉逐行色条与进度条。常驻本次花费和转动后余额。
- [ ] [扇区与概率](../../godot/scripts/client/ui/shop/casino_wheel.gd)继续共用奖池权重。停针后突出命中项，检查指针、木牌、房主结果和领奖一致。覆盖读屏、余额不足、倍速、Esc 跳过及满槽取舍。

## 阶段 6 交易台

- [ ] 将[双方报价](reference/wo39/after-trade.png)摆在两个托盘里，分开标明各自持有和本次出价。金币袋保留精确输入、上下限与快捷金额，输入框和快捷键之间留出间距。清单固定展示交出、获得、成交后余额和属性变化，滚动物品时仍能看到确认操作。
- [ ] 复测[交易栏](../../godot/scripts/client/ui/trade/trade_side.gd)的满手牌、五位数金额、输入框边缘误触、发送锁定、还价和撤回。未发草稿只留本席，已发报价全桌可见，断线回座只恢复已发布的报价。

## 阶段 7 装备回收与卷轴出售

- [ ] [回收装备](reference/wo39/after-equipment-sale.png)时把所选物放到收购台，明确展示实收金币、卸下后的属性、生命变化及强化和铭刻损失。保留不可撤销提示和独立确认。
- [ ] [批量出售卷轴](reference/scroll-hand/sale-960x540.png)保留多选、总价、剩余张数和高稀有度二次确认。核对商栈与旅商的卖牌流程，以及商栈、旅商和铁匠铺的回收报价。取消或成交后回到原场景，铁匠铺回收不消耗加工机会。

## 复测与交付

- 每阶段在 960×540、1280×720、1920×1080 窗口复测，检查等比缩放与可选整数档、文字、热区和遮挡。将同场景改造前后截图放在 [reference/wo43](reference/wo43/)，记录实测版本、用例和结果，更新本单与[工单索引](../godot-migration.md#后续工单)。
- 改造时将旧界面专属的三列网格、固定立绘尺寸断言换成可见性、热区互斥和焦点一致性检查，保留购买、余额、隐私和回座断言。联机交易另跑 [RoomView 测试](../../godot/tests/ui/test_room_views.gd)所在的 `session` 组。
- 新增像素素材登记到 [pixel_specs.py](../../scripts/art/pixel_specs.py)，核对导入文件和客户端导出清单。各阶段执行相关专项，收尾按 [Godot 测试说明](../../godot/README.md#按改动选择测试)跑完整回归，要求零失败、零运行时错误、零孤立节点。

从仓库根目录运行。桌面回放按场景分别选择 `--shops`、`--forge` 或 `--hands`，可追加 `--captures=<目录>` 留图。

```powershell
godot --headless --path godot --script res://tests/run_tests.gd -- --ui=shop
godot --headless --path godot --script res://tests/run_tests.gd -- --ui=session
godot --path godot --resolution 960x540 --script res://tests/integration/run_presentation_smoke.gd -- --shops --muted
godot --headless --path godot --script res://tests/run_tests.gd
```
