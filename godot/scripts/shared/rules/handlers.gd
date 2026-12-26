extends RefCounted

const Affixes = preload("res://scripts/shared/rules/content/affixes.gd")
const Enemies = preload("res://scripts/shared/rules/content/enemies.gd")
const Events = preload("res://scripts/shared/rules/content/events.gd")
const Scrolls = preload("res://scripts/shared/rules/content/scrolls.gd")
const Weapons = preload("res://scripts/shared/rules/content/equipment_weapons.gd")
const Shoes = preload("res://scripts/shared/rules/content/equipment_shoes.gd")
const Armor = preload("res://scripts/shared/rules/content/equipment_armor.gd")
const Accessories = preload("res://scripts/shared/rules/content/equipment_accessories.gd")

class Registry:
	var _callbacks: Dictionary = {
		"events.campfire.effects.0.narration": Events.campfire,
		"events.casinoRoulette.effects.0.narration": Events.casino_roulette,
		"events.coinRain.effects.0.narration": Events.coin_rain,
		"events.commerceOutpost.effects.0.narration": Events.commerce_outpost,
		"events.commerceOutpost.effects.0.acceptedNarration": Events.commerce_outpost_accepted,
		"events.commerceOutpost.effects.0.declinedNarration": Events.commerce_outpost_declined,
		"events.commerceOutpost.effects.0.emptyNarration": Events.commerce_outpost_empty,
		"events.doomPossession.effects.0.narration": Events.doom_possession,
		"events.eliteHunter.effects.0.narration": Events.elite_hunter,
		"events.eliteHunter.effects.0.emptyNarration": Events.elite_hunter_empty,
		"events.fallenAdventurer.effects.0.narration": Events.fallen_adventurer,
		"events.fallingRocks.effects.0.narration": Events.falling_rocks,
		"events.guardianInscription.effects.0.narration": Events.guardian_inscription,
		"events.harmony.effects.0.narration": Events.harmony,
		"events.harmony.effects.0.convertedNarration": Events.harmony_converted,
		"events.harmony.effects.0.declinedNarration": Events.harmony_declined,
		"events.hotSpring.effects.0.narration": Events.hot_spring,
		"events.impulseBuy.effects.0.narration": Events.impulse_buy_cost,
		"events.impulseBuy.effects.1.narration": Events.impulse_buy_damage,
		"events.impulseBuy.effects.2.narration": Events.impulse_buy_equipment,
		"events.lostPurse.effects.0.narration": Events.lost_purse,
		"events.mire.effects.0.narration": Events.mire,
		"events.requisition.effects.0.narration": Events.requisition,
		"events.requisition.effects.0.emptyNarration": Events.requisition_empty,
		"events.roadsideRespite.effects.0.narration": Events.roadside_respite,
		"events.travelerGift.effects.0.narration": Events.traveler_gift,
		"events.twinSlayer.effects.0.narration": Events.twin_slayer,
		"events.twinSlayer.effects.0.selectedNarration": Events.twin_slayer_selected,
		"events.twinSlayer.effects.0.emptyNarration": Events.twin_slayer_empty,
		"events.veteranGuidance.effects.0.narration": Events.veteran_guidance,
		"events.weaponCollector.effects.0.narration": Events.weapon_collector,
		"events.weaponCollector.effects.0.acceptedNarration": Events.weapon_collector_accepted,
		"events.weaponCollector.effects.0.declinedNarration": Events.weapon_collector_declined,
		"events.weaponCollector.effects.0.emptyNarration": Events.weapon_collector_empty,
		"events.weaponInStone.effects.0.narration": Events.weapon_in_stone,
		"affixes.cornered.effects.beforeRoll": Affixes.cornered_before_roll,
		"affixes.cunning.effects.beforeDamage": Affixes.cunning_before_damage,
		"affixes.venomous.effects.afterRoll": Affixes.venomous_after_roll,
		"enemies.banditLackey.effects.afterDamage": Enemies.bandit_lackey_after_damage,
		"enemies.bioSlug.effects.beforeDamage": Enemies.bio_slug_before_damage,
		"enemies.cockatrice.effects.onBattleStart": Enemies.cockatrice_on_battle_start,
		"enemies.frostOgre.effects.afterAttack": Enemies.frost_ogre_after_attack,
		"enemies.golem.effects.beforeDamage": Enemies.golem_before_damage,
		"enemies.hibernatingBear.effects.beforeRoll": Enemies.hibernating_bear_before_roll,
		"enemies.kamaitachi.effects.beforeRoll": Enemies.kamaitachi_before_roll,
		"enemies.mistSpider.effects.afterRoll": Enemies.mist_spider_after_roll,
		"enemies.ragingBear.effects.beforeRoll": Enemies.raging_bear_before_roll,
		"enemies.uncannyFlesh.effects.beforeRoll": Enemies.uncanny_flesh_before_roll,
		"enemies.uncannyFlesh.effects.afterAttack": Enemies.uncanny_flesh_after_attack,
		"enemies.frostWraith.effects.beforeRoll": Enemies.frost_wraith_before_roll,
		"enemies.mimic.effects.beforeRoll": Enemies.mimic_before_roll,
		"enemies.mireHexer.effects.afterRoll": Enemies.mire_hexer_after_roll,
		"enemies.obsidianSentinel.effects.beforeDamage": Enemies.obsidian_sentinel_before_damage,
		"enemies.razorbackAlpha.effects.beforeRoll": Enemies.razorback_alpha_before_roll,
		"enemies.rollingBoulder.effects.beforeRoll": Enemies.rolling_boulder_before_roll,
		"enemies.thunderRoc.effects.afterRoll": Enemies.thunder_roc_after_roll,
		"enemies.watcherWyvern.effects.beforeRoll": Enemies.watcher_wyvern_before_roll,
		"enemies.wyvernRider.effects.beforeRoll": Enemies.wyvern_rider_before_roll,
		"enemies.wyvernRider.effects.onDefeat": Enemies.wyvern_rider_on_defeat,
		"enemies.zombieSamurai.effects.beforeRoll": Enemies.zombie_samurai_before_roll,
		"enemies.banditChief.effects.beforeRoll": Enemies.bandit_chief_before_roll,
		"enemies.banditChief.effects.afterRoll": Enemies.bandit_chief_after_roll,
		"enemies.dragon.effects.beforeRoll": Enemies.dragon_before_roll,
		"enemies.frostFang.effects.beforeRoll": Enemies.frost_fang_before_roll,
		"enemies.frostFang.effects.afterAttack": Enemies.frost_fang_after_attack,
		"scrolls.headhuntOrder.usableAgainst": Scrolls.targets_elite_or_boss,
		"scrolls.headhuntOrder.effects.0.resolve": Scrolls.headhunt_order,
		"scrolls.decapitationOrder.usableAgainst": Scrolls.targets_elite_or_boss,
		"scrolls.decapitationOrder.effects.0.resolve": Scrolls.decapitation_order,
		"scrolls.emptySlotBonus": Scrolls.empty_slot_bonus,
		"scrolls.sunderArmor.effects.0.resolve": Scrolls.sunder_armor,
		"scrolls.sacrificialSlash.effects.0.resolve": Scrolls.sacrificial_slash,
		"scrolls.prophecy.effects.0.resolve": Scrolls.prophecy,
		"equipment.luckySpear.effects.attackRoll": Weapons.lucky_spear_roll,
		"equipment.blackIronGreatsword.effects.beforeRoll": Weapons.black_iron_before_roll,
		"equipment.blackIronGreatsword.effects.afterRoll": Weapons.black_iron_after_roll,
		"equipment.dragonFang.effects.onAttackRoundStart": Weapons.dragon_fang_attack_start,
		"equipment.oniBladeAwakened.effects.beforeRoll": Weapons.awakened_oni_before_roll,
		"equipment.shadowlessSword.effects.afterOpposedRoll": Weapons.shadowless_after_opposed_roll,
		"equipment.scoutShortbow.effects.beforeRoll": Weapons.scout_shortbow_before_roll,
		"equipment.shieldbreakerMace.effects.afterOpposedRoll": Weapons.shieldbreaker_after_opposed_roll,
		"equipment.oldKnightSword.effects.afterRoll": Weapons.old_knight_after_roll,
		"equipment.whetstoneDagger.effects.beforeRoll": Weapons.whetstone_before_roll,
		"equipment.formationBreakerAxe.effects.beforeRoll": Weapons.formation_breaker_before_roll,
		"equipment.monsterHunterBlade.effects.beforeRoll": Weapons.monster_hunter_before_roll,
		"equipment.twinRapier.effects.afterRoll": Weapons.twin_rapier_after_roll,
		"equipment.coldIronSpear.effects.afterRoll": Weapons.cold_iron_after_roll,
		"equipment.momentumHammer.effects.beforeRoll": Weapons.momentum_before_roll,
		"equipment.momentumHammer.effects.afterRoll": Weapons.momentum_after_roll,
		"equipment.dawnHalberd.effects.beforeRoll": Weapons.dawn_before_roll,
		"equipment.starbreakerSword.effects.beforeRoll": Weapons.starbreaker_before_roll,
		"equipment.starbreakerSword.effects.afterRoll": Weapons.starbreaker_after_roll,
		"equipment.echoBlade.effects.afterRoll": Weapons.echo_after_roll,
		"equipment.echoBlade.effects.beforeRoll": Weapons.echo_before_roll,
		"equipment.throneBreaker.effects.onBattleStart": Weapons.throne_breaker_battle_start,
		"equipment.travelerBoots.effects.beforeMovementRoll": Shoes.traveler_before_movement_roll,
		"equipment.vanguardBoots.effects.beforeRoll": Shoes.vanguard_before_roll,
		"equipment.iceClawBoots.effects.beforeRoll": Shoes.ice_claw_before_roll,
		"equipment.rangerBoots.effects.beforeRoll": Shoes.ranger_before_roll,
		"equipment.veteransMarchBoots.effects.beforeRoll": Shoes.veterans_march_before_roll,
		"equipment.gamekeepersBoots.effects.beforeRoll": Shoes.gamekeepers_before_roll,
		"equipment.runnersBoots.effects.beforeRoll": Shoes.runners_before_roll,
		"equipment.lynxBoots.effects.beforeRoll": Shoes.lynx_before_roll,
		"equipment.headwindBoots.effects.modifiers": Shoes.headwind_modifiers,
		"equipment.houndstepBoots.effects.beforeMovementRoll": Shoes.houndstep_before_movement_roll,
		"equipment.stormstepBoots.effects.beforeRoll": Shoes.stormstep_before_roll,
		"equipment.sunchaserBoots.effects.onBattleStart": Shoes.sunchaser_battle_start,
		"equipment.sunchaserBoots.effects.beforeRoll": Shoes.sunchaser_before_roll,
		"equipment.softArmor.effects.beforeRoll": Armor.soft_armor_before_roll,
		"equipment.ashenIronCuirass.effects.beforeDamage": Armor.ashen_iron_before_damage,
		"equipment.blacksmithsApron.effects.beforeDamage": Armor.blacksmiths_apron_before_damage,
		"equipment.bloodthirstyBattleplate.effects.afterOpposedRoll": Armor.bloodthirsty_after_opposed_roll,
		"equipment.crackedBulwark.effects.beforeRoll": Armor.cracked_bulwark_before_roll,
		"equipment.crackedBulwark.effects.beforeDamage": Armor.cracked_bulwark_before_damage,
		"equipment.duskBellPlate.effects.beforeDamage": Armor.dusk_bell_before_damage,
		"equipment.luckyCloak.effects.beforeRoll": Armor.lucky_cloak_before_roll,
		"equipment.namelessKnightArmor.effects.beforeRoll": Armor.nameless_knight_before_roll,
		"equipment.oathkeeperCloak.effects.beforeRoll": Armor.oathkeeper_before_roll,
		"equipment.parryShield.effects.beforeRoll": Armor.parry_shield_before_roll,
		"equipment.parryShield.effects.beforeDamage": Armor.parry_shield_before_damage,
		"equipment.riposteKiteShield.effects.afterDefensiveOpposedRoll": Armor.riposte_after_defensive_opposed_roll,
		"equipment.riposteKiteShield.effects.beforeRoll": Armor.riposte_before_roll,
		"equipment.slimeSuit.effects.beforeRoll": Armor.slime_suit_before_roll,
		"equipment.slimeSuit.effects.beforeDamage": Armor.slime_suit_before_damage,
		"equipment.steadfastCloak.effects.afterDefensiveOpposedRoll": Armor.steadfast_after_defensive_opposed_roll,
		"equipment.stoneheartArmor.effects.afterRoll": Armor.stoneheart_after_roll,
		"equipment.ultimateWall.effects.modifiers": Armor.ultimate_wall_modifiers,
		"equipment.undyingKingPlate.effects.beforeLethalDamage": Armor.undying_king_before_lethal_damage,
		"equipment.waningMoonCuirass.effects.beforeDamage": Armor.waning_moon_before_damage,
		"equipment.wickerVest.effects.beforeDamage": Armor.wicker_vest_before_damage,
		"equipment.wornIronArmor.effects.beforeDamage": Armor.worn_iron_before_damage,
		"equipment.blackSunShard.effects.onScrollUsed": Accessories.black_sun_on_scroll_used,
		"equipment.blankTalisman.effects.onBattleStart": Accessories.blank_talisman_battle_start,
		"equipment.blankTalisman.effects.beforeRoll": Accessories.blank_talisman_before_roll,
		"equipment.bloodOathRing.effects.beforeRoll": Accessories.blood_oath_before_roll,
		"equipment.crackedDieFace.effects.onBattleStart": Accessories.cracked_die_face_battle_start,
		"equipment.fateCoin.effects.beforeRoll": Accessories.fate_coin_before_roll,
		"equipment.fateCrown.effects.onBattleStart": Accessories.fate_crown_battle_start,
		"equipment.frayedBracers.effects.onScrollUsed": Accessories.frayed_bracers_on_scroll_used,
		"equipment.herbPouch.effects.onBattleStart": Accessories.herb_pouch_battle_start,
		"equipment.kingsRing.effects.afterRoll": Accessories.kings_ring_after_roll,
		"equipment.lureHorn.effects.onBattleStart": Accessories.lure_horn_battle_start,
		"equipment.resonanceBell.effects.beforeRoll": Accessories.resonance_bell_before_roll,
		"equipment.reverseHourglass.effects.beforeRoll": Accessories.reverse_hourglass_before_roll,
		"equipment.scavengersSatchel.effects.onBattleStart": Accessories.scavengers_satchel_battle_start,
		"equipment.stoneRing.effects.beforeDamage": Accessories.stone_ring_before_damage,
		"equipment.twinJadePendant.effects.afterRoll": Accessories.twin_jade_after_roll,
		"equipment.wolfFangPendant.effects.afterRoll": Accessories.wolf_fang_after_roll,
		"equipment.warDrumEarring.effects.beforeRoll": Accessories.war_drum_before_roll,
		"equipment.warDrumEarring.effects.afterRoll": Accessories.war_drum_after_roll,
	}

	func register_handler(id: String, callback: Callable, data: Dictionary) -> Dictionary:
		if not data.handlers.has(id):
			return rejection("Unknown handler: " + id, id)
		if not callback.is_valid():
			return rejection("Invalid callback: " + id, id)
		_callbacks[id] = callback
		return {"ok": true}

	func lookup(id: String, data: Dictionary) -> Dictionary:
		if not data.handlers.has(id):
			return rejection("Unknown handler: " + id, id)
		var callback: Callable = _callbacks.get(id, Callable())
		if not callback.is_valid():
			return rejection("Unimplemented handler: " + id, id)
		return {"ok": true, "callback": callback}

	func dispatch(id: String, arguments: Array, data: Dictionary) -> Dictionary:
		var binding := lookup(id, data)
		if not binding.ok:
			return binding
		var callback: Callable = binding.callback
		return {"ok": true, "value": callback.callv(arguments)}

	static func rejection(reason: String, id: String = "") -> Dictionary:
		return {"ok": false, "reason": reason, "handlerId": id}


static var registry := Registry.new()


static func dispatch_effect(effect: Dictionary, context: Dictionary, data: Dictionary) -> Dictionary:
	var id: String = effect.handler
	var parameters: Dictionary = data.handlers.get(id, {}).get("parameters", {})
	return registry.dispatch(id, [context, parameters, data], data)


static func supports_equipment_effects(draft: Dictionary, effects: Dictionary, data: Dictionary) -> bool:
	for effect: Variant in effects.values():
		if effect is Dictionary and effect.has("handler"):
			var binding := registry.lookup(effect.handler, data)
			if not binding.ok:
				return reject(draft, binding)
	return true


## Movement returns a bool through several callers. Carry its diagnostic on the
## rejected draft so concurrent games never share action errors.
static func reject(draft: Dictionary, detail: Dictionary) -> bool:
	draft["_ruleRejection"] = detail
	return false
