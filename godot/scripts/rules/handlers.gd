extends RefCounted

const Affixes = preload("res://scripts/rules/content/affixes.gd")
const Enemies = preload("res://scripts/rules/content/enemies.gd")
const Scrolls = preload("res://scripts/rules/content/scrolls.gd")

class Registry:
	var _callbacks: Dictionary = {
		"affixes.cornered.effects.beforeRoll": Affixes.cornered_before_roll,
		"affixes.venomous.effects.afterRoll": Affixes.venomous_after_roll,
		"enemies.bioSlug.effects.beforeDamage": Enemies.bio_slug_before_damage,
		"enemies.mistSpider.effects.afterRoll": Enemies.mist_spider_after_roll,
		"enemies.ragingBear.effects.beforeRoll": Enemies.raging_bear_before_roll,
		"enemies.uncannyFlesh.effects.afterAttack": Enemies.uncanny_flesh_after_attack,
		"enemies.frostWraith.effects.beforeRoll": Enemies.frost_wraith_before_roll,
		"enemies.mireHexer.effects.afterRoll": Enemies.mire_hexer_after_roll,
		"enemies.obsidianSentinel.effects.beforeDamage": Enemies.obsidian_sentinel_before_damage,
		"enemies.razorbackAlpha.effects.beforeRoll": Enemies.razorback_alpha_before_roll,
		"enemies.thunderRoc.effects.afterRoll": Enemies.thunder_roc_after_roll,
		"enemies.watcherWyvern.effects.beforeRoll": Enemies.watcher_wyvern_before_roll,
		"enemies.banditChief.effects.beforeRoll": Enemies.bandit_chief_before_roll,
		"enemies.banditChief.effects.afterRoll": Enemies.bandit_chief_after_roll,
		"enemies.dragon.effects.beforeRoll": Enemies.dragon_before_roll,
		"enemies.frostFang.effects.beforeRoll": Enemies.frost_fang_before_roll,
		"enemies.frostFang.effects.afterAttack": Enemies.frost_fang_after_attack,
		"scrolls.headhuntOrder.usableAgainst": Scrolls.targets_elite_or_boss,
		"scrolls.headhuntOrder.effects.0.resolve": Scrolls.headhunt_order,
		"scrolls.decapitationOrder.usableAgainst": Scrolls.targets_elite_or_boss,
		"scrolls.decapitationOrder.effects.0.resolve": Scrolls.decapitation_order,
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


## Movement returns a bool through several callers. Carry its diagnostic on the
## rejected draft so concurrent games never share action errors.
static func reject(draft: Dictionary, detail: Dictionary) -> bool:
	draft["_ruleRejection"] = detail
	return false


static func reject_effects(draft: Dictionary, effects: Dictionary, data: Dictionary) -> bool:
	for effect: Variant in effects.values():
		if effect is not Dictionary or not effect.has("handler"):
			continue
		var binding := registry.lookup(effect.handler, data)
		if not binding.ok:
			return reject(draft, binding)
	# Resolution order for these hooks is supplied by the later combat slice.
	return reject(draft, Registry.rejection("Unsupported combat effect timing"))
