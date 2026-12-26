extends SceneTree

const ArchitectureTests = preload("res://tests/unit/test_architecture.gd")
const DataTests = preload("res://tests/unit/test_data_integrity.gd")
const DescriptionTests = preload("res://tests/unit/test_descriptions.gd")
const CoreTests = preload("res://tests/unit/test_rules_core.gd")
const MonsterTests = preload("res://tests/unit/test_monsters.gd")
const EncounterTests = preload("res://tests/unit/test_encounters.gd")
const MapTileTests = preload("res://tests/unit/test_map_tiles.gd")
const AmbushTests = preload("res://tests/unit/test_treasure_ambush.gd")
const EquipmentTests = preload("res://tests/unit/test_equipment.gd")
const EquipmentEffects = preload("res://tests/unit/test_equipment_effects.gd")
const EquipmentSaleTests = preload("res://tests/unit/test_equipment_sale.gd")
const CombatScrollTests = preload("res://tests/unit/test_combat_scrolls.gd")
const ScrollCombinations = preload("res://tests/unit/test_scroll_combinations.gd")
const UtilityScrollTests = preload("res://tests/unit/test_utility_scrolls.gd")
const TrapTests = preload("res://tests/unit/test_map_traps.gd")
const StageTests = preload("res://tests/unit/test_stage_rewards.gd")
const RewardDraftTests = preload("res://tests/unit/test_reward_draft.gd")
const MovementTests = preload("res://tests/unit/test_movement_scrolls.gd")
const ScrollHandTests = preload("res://tests/unit/test_scroll_hand.gd")
const ForgeTests = preload("res://tests/unit/test_forge.gd")
const EngineErrors = preload("res://tests/support/engine_errors.gd")
const RoomTests = preload("res://tests/unit/test_room_host.gd")
const RegistryTests = preload("res://tests/unit/test_room_registry.gd")
const LocalHostTests = preload("res://tests/unit/test_local_host.gd")
const BeatTests = preload("res://tests/unit/test_event_beats.gd")
const PlaybackTests = preload("res://tests/unit/test_playback_logic.gd")

var _checks := 0
var _failures := 0
var _errors := EngineErrors.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()


func _run() -> void:
	_run_units()
	_finish("Unit tests")


func _run_units() -> void:
	ArchitectureTests.new(_check).run()
	DataTests.new(_check).run()
	DescriptionTests.new(_check).run()
	CoreTests.new(_check).run()
	MonsterTests.new(_check).run()
	EncounterTests.new(_check).run()
	MapTileTests.new(_check).run()
	AmbushTests.new(_check).run()
	EquipmentTests.new(_check).run()
	EquipmentEffects.new(_check).run()
	EquipmentSaleTests.new(_check).run()
	CombatScrollTests.new(_check).run()
	ScrollCombinations.new(_check).run()
	UtilityScrollTests.new(_check).run()
	TrapTests.new(_check).run()
	StageTests.new(_check).run()
	RewardDraftTests.new(_check).run()
	MovementTests.new(_check).run()
	ScrollHandTests.new(_check).run()
	ForgeTests.new(_check).run()
	RoomTests.new(_check).run()
	RegistryTests.new(_check).run()
	LocalHostTests.run(_check)
	var anim := PlaybackTests.new(_check)
	anim.test_queue()
	anim.test_visuals()
	anim.test_battle()
	anim.test_captions()
	BeatTests.new(_check).run()


func _check(ok: bool, description: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", description)


func _finish(label: String) -> void:
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	OS.remove_logger(_errors)
	print("%s: %d checks, %d failed, %d runtime errors during tests, %d orphan nodes" % [label, _checks, _failures, _errors.count, orphans])
	quit(0 if _failures == 0 and _errors.count == 0 and orphans == 0 else 1)
