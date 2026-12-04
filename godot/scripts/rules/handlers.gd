extends RefCounted

const Affixes = preload("res://scripts/rules/content/affixes.gd")

class Registry:
	var _callbacks: Dictionary = {
		"affixes.cornered.effects.beforeRoll": Affixes.cornered_before_roll,
		"affixes.venomous.effects.afterRoll": Affixes.venomous_after_roll,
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
	for effect: Dictionary in effects.values():
		var binding := registry.lookup(effect.handler, data)
		if not binding.ok:
			return reject(draft, binding)
	# Resolution order for these hooks is supplied by the later combat slice.
	return reject(draft, Registry.rejection("Unsupported combat effect timing"))
