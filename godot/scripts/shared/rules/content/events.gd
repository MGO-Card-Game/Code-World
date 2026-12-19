extends RefCounted


static func campfire(context: Dictionary) -> String:
	return "%s在旅人的篝火旁分到%s。" % [context.playerName, context.rewardName]


static func casino_roulette(context: Dictionary) -> String:
	return "%s走进路边的赌场，转盘已经支好。" % context.playerName


static func coin_rain(context: Dictionary) -> String:
	return "天降金钱雨，%s掷出 %d 点，捡到 %d 金币。" % [context.playerName, context.roll, context.amount]


static func commerce_outpost(context: Dictionary) -> String:
	return "商会驿站邀请%s支付 %d 金币，乘坐商队前往「%s」。" % [context.playerName, context.price, context.tileLabel]


static func commerce_outpost_accepted(context: Dictionary) -> String:
	return "%s向商会驿站支付 %d 金币，随商队抵达「%s」。" % [context.playerName, context.price, context.tileLabel]


static func commerce_outpost_declined(context: Dictionary) -> String:
	return "%s谢绝了商会驿站的行程。" % context.playerName


static func commerce_outpost_empty(context: Dictionary) -> String:
	return "商会驿站暂时无法为%s找到可前往的商店。" % context.playerName


static func doom_possession(context: Dictionary) -> String:
	return "%s被厄运附体，接下来 5 个回合攻击和防御各 -1。" % context.playerName


static func elite_hunter(context: Dictionary) -> String:
	return "精英猎手为%s指出猎物踪迹，将其传送至「%s」。" % [context.playerName, context.tileLabel]


static func elite_hunter_empty(context: Dictionary) -> String:
	return "精英猎手没有为%s找到可追踪的猎物。" % context.playerName


static func fallen_adventurer(context: Dictionary) -> String:
	return "%s经过一具冒险者的尸体，搜索遗物后获得%s。" % [context.playerName, context.rewardName]


static func falling_rocks(context: Dictionary) -> String:
	return "山路落石！%s损失 %d 点生命。" % [context.playerName, context.amount]


static func guardian_inscription(context: Dictionary) -> String:
	return "%s参悟守护碑铭，基础防御永久增加 %d 点。" % [context.playerName, context.amount]


static func harmony(context: Dictionary) -> String:
	return "调和之力在%s体内流转，等待其重新分配攻守。" % context.playerName


static func harmony_converted(context: Dictionary) -> String:
	var from_stat := "基础攻击" if context.fromStat == "attack" else "基础防御"
	var to_stat := "基础攻击" if context.toStat == "attack" else "基础防御"
	return "%s完成调和，将 %d 点%s转化为%s。" % [context.playerName, context.amount, from_stat, to_stat]


static func harmony_declined(context: Dictionary) -> String:
	return "%s维持原有攻守，放弃了本次调和。" % context.playerName


static func hot_spring(context: Dictionary) -> String:
	return "%s浸入山涧温泉，掷出 %d 点，恢复 %d 点生命。" % [context.playerName, context.roll, context.amount]


static func impulse_buy_cost(context: Dictionary) -> String:
	return "%s被摊主说动，花掉 %d 金币买下一件锋利却危险的武器。" % [context.playerName, context.amount]


static func impulse_buy_attack(context: Dictionary) -> String:
	return "买回来的家伙事儿称手，%s基础攻击永久增加 %d 点。" % [context.playerName, context.amount]


static func impulse_buy_damage(context: Dictionary) -> String:
	if context.amount == 0:
		return "%s试用新武器时险些伤到自己，好在及时收手。" % context.playerName
	return "%s试用新武器时一个不慎被利刃划伤，损失 %d 点生命。" % [context.playerName, context.amount]


static func lost_purse(context: Dictionary) -> String:
	return "%s在路边捡到钱袋，获得 %d 金币。" % [context.playerName, context.amount]


static func mire(context: Dictionary) -> String:
	return "%s一脚踏进泥泞沼泽，下一回合跳过移动骰。" % context.playerName


static func requisition(context: Dictionary) -> String:
	return "%s向%s交出一张卷轴。" % [context.donorName, context.playerName]


static func requisition_empty(context: Dictionary) -> String:
	return "没有人能向%s交出一张卷轴。" % context.playerName


static func roadside_respite(context: Dictionary) -> String:
	return "奇遇带来喘息，%s恢复 %d 点生命。" % [context.playerName, context.amount]


static func traveler_gift(context: Dictionary) -> String:
	return "%s从旅人手中获得%s。" % [context.playerName, context.rewardName]


static func twin_slayer(context: Dictionary) -> String:
	return "双子杀手向%s递出一面染血的镜子，等待一张卷轴的倒影。" % context.playerName


static func twin_slayer_selected(context: Dictionary) -> String:
	return "%s借双子杀手的镜子复制了%s。" % [context.playerName, context.rewardName]


static func twin_slayer_empty(context: Dictionary) -> String:
	return "%s没有可供双子杀手复制的卷轴。" % context.playerName


static func veteran_guidance(context: Dictionary) -> String:
	return "%s得到武者指点，基础攻击永久增加 %d 点。" % [context.playerName, context.amount]


static func weapon_collector(context: Dictionary) -> String:
	return "武器收藏家邀请%s交出一件藏品，换取防身心得。" % context.playerName


static func weapon_collector_accepted(context: Dictionary) -> String:
	return "%s将%s交给武器收藏家，基础防御 +%d。" % [context.playerName, context.equipmentName, context.amount]


static func weapon_collector_declined(context: Dictionary) -> String:
	return "%s谢绝了武器收藏家的交易。" % context.playerName


static func weapon_collector_empty(context: Dictionary) -> String:
	return "%s没有可以交给武器收藏家的装备。" % context.playerName


static func weapon_in_stone(context: Dictionary) -> String:
	return "%s拔出嵌在石头中的武器，获得%s。" % [context.playerName, context.rewardName]
