# Phase 2 验证明细

[返回验收记录](../../../archive/work-orders/governance-phase-2.md) · [原始复测命令](../governance-stage-0/verification.md#复测命令) · [逐局参考表](../governance-stage-0/verification.md#本机双人)

2026-12-24 在 Windows x64 使用 PowerShell 7.7.0、Godot `4.7.2.stable.steam.ed1daf0bf` 和对应模板、Python 3.12.7、Pillow 10.4.0。基线 `a0b726d` 和候选 `8161a6c` 各自从 Git 归档恢复。测试在导入副本执行，正式打包和多人验证从未导入的副本取源文件。每个引擎进程单独记录日志，核对退出码、错误行和通过标志。

## A · 结构与完整入口

候选的 9,020 项单元检查包含 66 个出牌摘要检查、8 个规则顺序检查。其余新增检查分布在会话 34、地图 43、商店 12、战斗 9，合计增加 172 项。普通完整入口 15,012 项，带房间截图的完整入口 15,016 项。后者额外检查登顶结算、登顶观战、交易参与者和交易旁观者四张截图保存成功。各个入口之间有重叠，不累加为独立检查。

- 架构扫描从 151 个文件增至 164 个，仍为 0 违规。产品脚本中 `load` 和 `preload` 直接引用的 `res://` 字符串共 689 处，涉及 207 条路径，未发现缺失。两个调试动态加载例外未扩大。
- 236 个 `.uid` 和 182 个 `.import` 都有源文件，原始 418 个 UID 无冲突。引擎在隔离副本中重写 56 份导入描述，基线与候选同版本导入后的全部 182 份内容相同。原仓库未接收自动改写。
- `godot/scripts/shared/{rules,net,session}`、`godot/scripts/server`、`godot/{data,assets,scenes,shaders}`、`godot/project.godot`、构建工具及启动器均无改动。

## 规则导航

| 路径 | 输入、顺序与输出 | 补充检查 |
|---|---|---|
| [战斗推进](../../../../godot/scripts/shared/rules/battle_round.gd#L511) | 攻方消耗、效果和装备用牌钩子先执行，之后轮到守方。每段按原位置检查胜负。[对掷结算](../../../../godot/scripts/shared/rules/battle_round.gd#L435)处理掷骰前钩子、攻防投骰、掷骰后钩子、伤害和连击，仍存活才处理轮末代价与换手。 | [双边骰池](../../../../godot/tests/unit/test_combat_scrolls.gd)检查先攻后守、3+3 次随机抽取及锁定最高面时的抽取次数。 |
| [地图事件](../../../../godot/scripts/shared/rules/map_events.gd#L29) | 先按地区选取事件，缺武器时排除女神并补抽。置换、女神、检定与[事件效果](../../../../godot/scripts/shared/rules/map_events.gd#L324)共用本次操作状态，确认后接续原动作。 | [种子 362](../../../../godot/tests/unit/test_map_tiles.gd)核对无武器补抽、有武器等待及两次通知的揭晓边界。 |
| [普通移动](../../../../godot/scripts/shared/rules/map_actions.gd#L36) | 先按当前装备与限制校验，随后记录骰面、扣减结果、实际路径，再结算落点。[传送](../../../../godot/scripts/shared/rules/map_actions.gd#L228)和[指定目标](../../../../godot/scripts/shared/rules/map_actions.gd#L355)沿用各自落点与行动恢复逻辑。 | [门前拦停](../../../../godot/tests/unit/test_movement_scrolls.gd)从第 30 格出发，固定骰 6、减 2、实走 2 格停在第 0 格。不抽随机数，清除两项一次性限制。 |

## B · 对局、重发与回座

本机棋盘 363 项、调试 114 项。基线和候选各跑 12 局，逐行核对[原种子表](../governance-stage-0/verification.md#本机双人)的五个字段，均相同。每次合计 38,247 次操作、3,304 次换手，玩家一胜 3 局，玩家二胜 9 局。事件回环共 16 组，覆盖征用、检定、置换和女神。商栈回环 4 组，含 2、3、4 席买家和 2 席旁观。

两轮多人模拟分别启用和关闭房间截图。每轮房主 404 项，6 局共 25,811 次请求，25,665 次接受、146 次拒绝。超时覆盖 27 个阶段、1,813 个样本，推进 816 次，保持 997 次。两轮各 6 份 JSONL 均与本机重建的 Phase 1 文件逐字节相等，同时逐项命中 [Stage 0 记录的 6 个 SHA-256](../governance-stage-0/verification.md#多人整局)。三个 `simulation.json` 的原始 SHA-256 均为 `d96cf43b999535ae6e3ac07fd0efe9ee6c7d4bdee8d3a3693357df7b154b6ce7`，其中包含引擎版本。

[专服用例](../../../../godot/tests/integration/run_dedicated_smoke.gd#L134)重发原始投骰与交易接受帧，验证同一版本号、无新事件、资源只交换一次，并检查错误席位、过期局号和两个房间的隔离。源码回环交易断线 30,101 ms 后撤销，离线 30,063 ms 后托管，第二回合回到原座位。Windows 成品包对应为 30,062 ms 和 30,096 ms。两次都运行房主与来客双进程。

[真实 WebSocket 逐手回放](../../../../godot/tests/integration/run_room_replay.gd#L94)先校验初始状态，再按原请求顺序比较接受或拒绝、房主快照和所有席位视图的摘要。三局均为 0 运行错误，全员完赛，最终客户端无待确认动作，房间与玩家计数归零。校验点含初始状态。

| 席位 | 种子 | 请求 | 接受 | 校验点 | 冠军 |
|---:|---:|---:|---:|---:|---:|
| 2 | 6 | 3,718 | 3,694 | 3,719 | 2 |
| 3 | 108 | 3,946 | 3,922 | 3,947 | 2 |
| 4 | 1829526068 | 6,304 | 6,279 | 6,305 | 4 |

**档案与报文对照。** 在临时档案中使用同一测试身份，继承 GameClient 并只在连接和发送出口记录帧。建房、加入后，用版本 14、请求序号 9 提交投骰，连续按两次只发一次。收到其他席位的版本 15 和一次切速后，两次各推进 5.01 秒，重发原字节。版本 16 将请求序号升至 10，继续推进无重发。保存偏好后模拟回座，保留领奖阶段和请求序号，清空已播事件。两版各 6 帧按原字节加 LF 拼接，对照 SHA-256 为 `52b395cd8bae55e1146707656bcbcf69880313a9518b4abbf2c32c97358f57eb`。两版生成的测试配置也完全相同。真实网络行为另由以上回环验证。

## C · 导出与协议

5 种隔离模式覆盖 Debug、Release 及携带调试脚本的专用测试包。每次均验证 5 个着色器，4 组 Release 各拦截 14 项调试调用。三端复制清单均满足 `selected == copied`，包内主场景、自动加载和公用数据哈希与基线一致。三份压缩包均逐一核对对应的 `.sha256`。

| 包 | 源文件数 | 逻辑资源 | 差异 |
|---|---:|---:|---|
| Windows 客户端 | 660 → 686 | 332 → 345 | 新增 12 个客户端脚本与 1 个共享脚本 |
| Windows 房间服 | 112 → 114 | 57 → 58 | 仅新增 `scripts/shared/data/scroll_cast_summary.gd` |
| Linux 房间服 | 112 → 114 | 57 → 58 | 同 Windows 房间服 |

源文件数包含脚本的 UID。直接检查压缩包中的 PCK，三个 `inventory.json` 的 `problems` 均为空。客户端证书摘要未变。房间服只含共享数据、共享脚本、房间服脚本和房间服场景等对应资源。

[握手函数](../../../../godot/scripts/shared/net/room_protocol.gd#L20)先把文本的 CRLF 统一为 LF，按规则、目录的顺序分别计算 SHA-256，再拼接两串小写十六进制摘要并计算 SHA-256。`inventory.json` 记录的是原文件哈希，不能直接用其拼接结果代替协议指纹。分别通过 `--headless --main-pack <包> --script <外部探针>` 运行包内的 `Wire.versions()`，三次均返回协议 6 和 `f9786e7309ee8f596062f7b8e41a17a83ad999141722b47f10f2e7a2f8b3a7b9`。另在三个包中读取强化两次的鬼切投掷摘要，均显示 SR 与 7 点直接伤害。Linux PCK 使用本机 Godot 读取，未执行 Linux 二进制。

## D · 桌面与像素

| 入口 | 本机结果 |
|---|---|
| `--ui=session` / `map` / `shop` / `battle` | 960×540、1280×720、1920×1080 每档均为 1,253 / 1,856 / 1,379 / 1,537 项通过。 |
| `--window-fit` | F11 全屏 2880×1800、逻辑画布 960×600，退出后均恢复 960×540。 |
| 普通、`--muted`、`--double-speed` | 每组 29 张，种子 108 首战、奖励最小化、行囊与恢复、换席均通过。种子 175 从 1 到 6 格，再由地道到 3 格，恢复操作。 |
| `--scroll-casts` / `--giant-battles --double-speed` / `--pve-rewards` / `--battle-controls` | 分别通过 117 / 361 / 341 / 137 项，14 / 90 / 23 / 42 张。 |
| `--hands` / `--shops` / `--map-events` | 分别通过 139 / 794 / 676 项，48 / 27 / 89 张。 |
| 像素工具 | 战斗与图标 51/51，地图、卷轴与奖励 27/27，全部游戏 PNG 与无路径默认入口各 158/158。10 项工具测试通过。 |

**关键帧对照。** 两个版本各保存 420 张原始 PNG，按相同相对路径比较尺寸和 RGBA。400 张像素相同。额外取证不计入这 420 张。

- 7 组 `--fixed-fps 60` 的专项有 333 张，331 张一致。`scroll-casts/target.png` 只有房间码位置不同，差异边界为 `[449,52,510,64)`。外部观察脚本先核对标签与各自房间码相符，再临时使用相同的五位显示文本，截图后恢复。两个版本生成的 PNG 逐字节一致。
- `shops/camp-hurt-960x540.png` 只有治疗按钮区域 `[418,292,884,378)` 不同。额外分别将指针移到按钮中心和 `(4,4)`，先核对 `is_hovered()` 再取图。两组状态新旧均逐字节相同，原基线命中悬停图，原候选命中移开图。
- 三组实时回放中，普通 7 张、静音 5 张和双倍速 6 张落在不同采样帧，涉及行走、落地、受击、暂时隐藏奖励、换席和地道。原版实时测试均通过。额外为同一入口加 `--fixed-fps 120`，在本机三个模式各复测两版，6 次原断言均通过，87 对 PNG 逐字节一致。
- 初次额外对照将实时入口也设为 `--fixed-fps 60`，分别试过 `--frame-delay 8` 与 `17`。两版的静音测试通过，有声测试均出现播放列表切换或事件峰值失败。本机 0.75 秒游戏计时只对应约 0.375 秒墙钟，音频仍按墙钟推进。固定 120 帧时回到约 0.76 秒。该实验只用于定位采样差异，原始实时入口和 7 组专项仍按计划参数执行。未修改音量、时间门槛、断言或素材。

## 复测命令

按[原附录 A–D](../governance-stage-0/verification.md#复测命令)和[三档初始窗口](../governance-stage-0/verification.md#三档初始窗口与附加观察)运行。两版各用独立目录。先将 `godot` 和 `scripts` 归档到新目录，导入及复测在解压后的根目录执行。导出和隔离检查另取相同提交的干净副本。Windows 的图形版引擎用原附录的隐藏窗口等待函数核对退出码和日志。另在仓库根目录执行以下检查。

```powershell
git diff --check a0b726d..8161a6c
git diff --name-status a0b726d..8161a6c
git log --reverse --oneline a0b726d..8161a6c
python -B scripts/art/pixelize_asset.py check godot/assets/battle godot/assets/icons
python -B scripts/art/pixelize_asset.py check godot/assets/map godot/assets/scrolls godot/assets/rewards
python -B scripts/art/pixelize_asset.py check godot/assets
python -B scripts/art/pixelize_asset.py check
python -B -m unittest discover -s scripts/art -v
```

新增用例调试期间，曾把头像收起提示的回调也计入出牌或展开次数，现分别核对发往名册的两种业务回调。名册拆分后测试通过原图标脚本取纹理，摘要测试为两个快照字典补齐显式类型。修正后重新从候选提交导入并执行完整验收。

## 复核出牌摘要

在两份完成导入的副本上分别运行同一个包外脚本。60 种卷轴各测地图及战斗，每种场景各测无后续事件与包含落点的事件队列，共 240 条。四种陷阱分别追加两次触发，共 8 条。蛮力投掷按 24 种武器各试两场景，另加鬼切强化一、二级各两场景，共 52 条。合计 300 条。

原版、开发副本与最终候选三份结果逐字节相等，输出 SHA-256 为 `af7d1ace262f3219677784c107f4f150059881505e8eb8bd9211c37563d01ed5`。现有多行回退在行间已有标点时维持原输出，无标点的合成样例保留换行。没有新增目录模板。

将下面的脚本另存到项目外部，例如 `probe-casts.gd`。每次指定不同输出文件。等待 Godot 退出，检查 `Cast summary PASS 300 rows, 60 scrolls` 且无错误，再比较两份结果。此处使用原版和候选都提供的亮牌入口，不把临时脚本放入游戏包。

```powershell
$revision = '8161a6c'  # 基线副本使用 a0b726d
godot --headless --path godot --script "$run/probe-casts.gd" -- "$run/casts-$revision.json"
Get-FileHash -Algorithm SHA256 -Path "$run/casts-*.json"
```

```gdscript
extends SceneTree

const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Cast = preload("res://scripts/client/ui/effects/scroll_cast.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")


func _initialize() -> void:
	var output := {}
	var caster := Cast.new()
	caster._event = {"playerId":"owner"}
	var playback := Playback.new()
	var state := {"players":{"owner":{"equipment":[]}}, "map":{"tiles":[{"label":"其他人的格子"},{"label":"山路"},{"label":"营地"}]}}
	var cast := {"type":"scrollConsumed", "playerId":"owner"}
	var data := Catalog.Rules.load_rules()
	var catalog := Catalog.load_catalog()
	var source_before := catalog.duplicate(true)
	var rules_before := data.duplicate(true)
	for kind: String in catalog.scrolls:
		var info: Dictionary = catalog.scrolls[kind]
		for battle in [false, true]:
			caster._battle = battle
			var key := kind + ("/battle" if battle else "/map")
			playback.queue.reset()
			output[key + "/plain"] = caster._effect_text(kind, info, state, playback, cast)
			playback.queue.enqueue([
				{"type":"narration","id":1},
				{"type":"playerMoved","id":2,"playerId":"other","from":1,"to":0},
				{"type":"playerMoved","id":3,"playerId":"owner","from":0,"to":1},
				{"type":"trapPlaced","id":4,"playerId":"owner","kind":"other","tileIndex":0},
				{"type":"trapPlaced","id":5,"playerId":"owner","kind":kind,"tileIndex":2}])
			output[key + "/landing"] = caster._effect_text(kind, info, state, playback, cast)
			if info.mapConfig == "placeTrap":
				output[key + "/trigger"] = caster._effect_text(kind, info, state, playback, {"type":"trapTriggered","playerId":"owner"})
			if kind == "bruteThrow":
				for id: String in data.equipment:
					if data.equipment[id].category != "weapon":
						continue
					for level in (3 if id == "oniBlade" else 1):
						state.players.owner.equipment = [{"kind":"ironRimShield"},{"kind":id,"enhanceLevel":level}]
						output[key + "/" + id + "-" + str(level)] = caster._effect_text(kind, info, state, playback, cast)
				state.players.owner.equipment = []
	caster.free()
	if source_before != catalog or rules_before != data:
		push_error("cast changed source")
	var path := OS.get_cmdline_user_args()[0]
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_line(JSON.stringify(output))
	file.close()
	print("Cast summary PASS ", output.size(), " rows, ", catalog.scrolls.size(), " scrolls")
	quit()
```
