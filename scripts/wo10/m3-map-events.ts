import assert from "node:assert/strict";
import { acceptDrawnBlessing } from "../../src/game/blessings";
import { mapEventDefinition, type MapEventEffectDefinition, type MapEventKind } from "../../src/game/content/events";
import { createInitialGame, gameReducer } from "../../src/game/engine";
import { applyMapEventEffect } from "../../src/game/mapEvents";
import { grantEquipment, grantScroll } from "../../src/game/resources";
import { cloneGameState, PLAYER_IDS } from "../../src/game/state";
import type { GameAction, GameState, MapRegionId } from "../../src/game/types";
import { sequence, snapshot, type SequenceInput } from "./trace";

// A forced step leaves the event draw as the first RNG consumer. Each cursor is
// pinned to a real entry in the ordered regional pool on board seed 108.
const cursors = {
  roadsideRespite: 2415085441, hotSpring: 295853258, fallingRocks: 922480543,
  mire: 2950289027, impulseBuy: 2654435769, doomPossession: 1844961086,
  lostPurse: 1161830871, travelerGift: 2858865328, fallenAdventurer: 4055616968,
  weaponInStone: 1035486403, coinRain: 3189639355, campfire: 1013904242,
  requisition: 3485492613, twinSlayer: 774553914, weaponCollector: 3576916312,
  eliteHunter: 4203543597, commerceOutpost: 1936384785, veteranGuidance: 387276957,
  guardianInscription: 1309757500, harmony: 3041712726, casinoRoulette: 3668340011,
} satisfies Record<MapEventKind, number>;

const roll: GameAction = { type: "rollMovement" };
const ack: GameAction = { type: "acknowledgeMapEvent" };
const end: GameAction = { type: "endTurn" };

function approaching(kind: MapEventKind, region: MapRegionId = "foothill", seats = 2) {
  const state = createInitialGame(108, {}, PLAYER_IDS.slice(0, seats));
  // Transfer and discard cases supply their own hands, including empty hands.
  for (const seat of state.turnOrder) state.players[seat].scrolls = [];
  const tile = state.map.tiles.filter(t => t.region === region && t.type === "event").at(-1)!;
  const player = state.players[state.activePlayerId];
  player.position = tile.id - 1;
  player.forcedMovementRoll = 1;
  state.rngSeed = cursors[kind];
  return state;
}

function visit(kind: MapEventKind, state: GameState, steps: SequenceInput[], detail = "") {
  const trace = sequence("event / " + kind + (detail && " / " + detail), state, [[roll, "mapEventNotice"], ...steps]);
  const phase = trace.steps[0].expected.state.phase;
  assert.ok(phase.kind === "mapEventNotice" && phase.notice.kind === kind, trace.label);
  return trace;
}

function baseCases() {
  return (Object.keys(cursors) as MapEventKind[]).map(kind => {
    const region = kind === "hotSpring" ? "mountainside" : kind === "campfire" ? "summit" : "foothill";
    const state = approaching(kind, region, kind === "campfire" ? 3 : 2);
    const player = state.players[state.activePlayerId];
    switch (kind) {
      case "roadsideRespite": player.hp -= 4; break;
      case "hotSpring": player.hp -= 1; break;
      case "fallingRocks": player.hp = 2; break;
      case "impulseBuy": player.gold = 37; break;
      case "coinRain":
        acceptDrawnBlessing(state, player, { kind: "midasTouch", instanceId: "midas" });
        break;
      case "mire":
        state.unavailablePlayerIds = state.turnOrder.filter(id => id !== player.id);
        return visit(kind, state, [[ack, "turnComplete"], [end, "turnComplete"]]);
      case "doomPossession": {
        // Only the owner takes turns. This cursor gives five playable turns on
        // the real board, so the refreshed penalty can expire via endTurn.
        state.unavailablePlayerIds = state.turnOrder.filter(id => id !== player.id);
        player.timedStatPenalties = [{ kind, attack: 1, defense: 1, appliedOnTurn: 0, remainingTurns: 1 }];
        const trace = visit(kind, state, [
          [ack, "turnComplete"], [end, "awaitingRoll"], [roll, "shop"], [{ type: "leaveShop" }, "turnComplete"],
          [end, "awaitingRoll"], [roll, "mapEventNotice"], [ack, "turnComplete"],
          [end, "awaitingRoll"], [roll, "mapEventNotice"], [ack, "turnComplete"],
          [end, "awaitingRoll"], [roll, "turnComplete"], [end, "awaitingRoll"],
          [roll, "treasureReward"], [{ type: "acknowledgeTreasureReward" }, "turnComplete"], [end, "awaitingRoll"],
        ]);
        const remaining = trace.steps.filter(s => s.action.type === "endTurn")
          .map(s => s.expected.state.players[player.id].timedStatPenalties?.[0].remainingTurns);
        assert.deepEqual(remaining, [5, 4, 3, 2, 1, undefined]);
        return trace;
      }
      case "eliteHunter": return visit(kind, state, [[ack, "battle"]]);
      case "commerceOutpost": return visit(kind, state, [
        [ack, "mapEventTravelChoice"], [{ type: "chooseMapEventTravel", accept: true }, "mapEventTravelChoice", false],
        [{ type: "chooseMapEventTravel", accept: false }, "turnComplete"],
      ]);
      case "harmony": return visit(kind, state, [
        [ack, "mapEventHarmonyChoice"], [{ type: "chooseMapEventHarmony", option: "decline" }, "turnComplete"],
      ]);
      case "casinoRoulette":
        player.gold = 200;
        return visit(kind, state, [
          [ack, "casino"], [{ type: "spinCasino" }, "casino"], [{ type: "acknowledgeCasinoResult" }, "casino"],
          [{ type: "leaveCasino" }, "turnComplete"],
        ]);
    }
    return visit(kind, state, [[ack, "turnComplete"]]);
  });
}

function choiceCases() {
  const copy = approaching("twinSlayer", "mountainside", 3);
  const owner = copy.players[copy.activePlayerId];
  grantScroll(copy, owner, "guard");
  grantScroll(copy, owner, "gameMeat");
  const exchange = approaching("weaponCollector");
  const trader = exchange.players[exchange.activePlayerId];
  grantEquipment(exchange, trader, "windboundWraps");
  const full = approaching("weaponInStone");
  grantEquipment(full, full.players[full.activePlayerId], "sword");
  const harmony = approaching("harmony");
  const insufficient = approaching("harmony");
  insufficient.players[insufficient.activePlayerId].baseDefense = 0;
  return [
    visit("twinSlayer", copy, [
      [ack, "mapEventScrollChoice"], [{ type: "chooseMapEventScroll", instanceId: "absent" }, "mapEventScrollChoice", false],
      [{ type: "chooseMapEventScroll", instanceId: owner.scrolls[1].instanceId }, "turnComplete"],
    ], "copy second card"),
    visit("weaponCollector", exchange, [
      [ack, "mapEventEquipmentChoice"], [{ type: "chooseMapEventEquipment", instanceId: "absent" }, "mapEventEquipmentChoice", false],
      [{ type: "chooseMapEventEquipment", instanceId: trader.equipment[0].instanceId }, "turnComplete"],
    ], "trade max-HP gear"),
    visit("weaponCollector", exchange, [
      [ack, "mapEventEquipmentChoice"], [{ type: "chooseMapEventEquipment" }, "turnComplete"],
    ], "decline"),
    visit("weaponInStone", full, [[ack, "equipmentChoice"], [{ type: "chooseEquipment" }, "turnComplete"]], "full weapon slot"),
    visit("harmony", harmony, [[ack, "mapEventHarmonyChoice"],
      [{ type: "chooseMapEventHarmony", option: "defenseToAttack" }, "turnComplete"]], "defense to attack"),
    visit("harmony", insufficient, [[ack, "mapEventHarmonyChoice"],
      [{ type: "chooseMapEventHarmony", option: "defenseToAttack" }, "mapEventHarmonyChoice", false],
      [{ type: "chooseMapEventHarmony", option: "attackToDefense" }, "turnComplete"]], "insufficient defense and retry"),
  ];
}

function travelCases() {
  const travel = approaching("commerceOutpost");
  travel.players[travel.activePlayerId].gold = 150;
  // Normal shops are safe. Making this occupied shop unsafe distinguishes an
  // omitted checkEncounter from true when the paid trip's tile debt settles.
  const target = travel.map.tiles.find(t => t.region === "foothill" && t.type === "shop")!;
  target.safeZone = false;
  travel.players[travel.turnOrder[1]].position = target.id;
  const cases = [visit("commerceOutpost", travel, [[ack, "mapEventTravelChoice"],
    [{ type: "chooseMapEventTravel", accept: true }, "shop"], [{ type: "leaveShop" }, "turnComplete"]], "occupied destination")];
  for (const [kind, type] of [["eliteHunter", "elite"], ["commerceOutpost", "shop"]] as const) {
    // Missing destinations are unreachable on a generated board; use a directed board for the empty narration.
    const state = approaching(kind);
    for (const tile of state.map.tiles) if (tile.region === "foothill" && tile.type === type) tile.type = "spring";
    cases.push(visit(kind, state, [[ack, "turnComplete"]], "no destination in region"));
  }
  return cases;
}

// Exercise declarative options not present on the generated board without changing the content tables.
function effectCases() {
  function sample(kind: MapEventKind, effect: MapEventEffectDefinition, cursor: number, expectedEvent: string) {
    const initial = createInitialGame(108);
    initial.rngSeed = cursor;
    initial.lastEvents = [];
    initial.phase = { kind: "turnComplete" };
    const state = cloneGameState(initial);
    const result = applyMapEventEffect(state, state.players[state.activePlayerId], effect, { eventKind: kind, effectIndex: 0 });
    assert.ok(state.lastEvents.some(event => event.type === expectedEvent));
    const { narration: _callback, ...declaration } = effect;
    return { kind, declaration, initial, result, expected: snapshot(state, state.turnOrder) };
  }
  const gift = mapEventDefinition("travelerGift").effects[0];
  const coins = mapEventDefinition("coinRain").effects[0];
  const gear = mapEventDefinition("fallenAdventurer").effects[0];
  assert.ok(gift.type === "grantResource" && coins.type === "grantGold" && gear.type === "grantEquipment");
  return [
    sample("travelerGift", { ...gift, resource: "equipment" }, 108, "equipmentGranted"),
    sample("travelerGift", { ...gift, resource: "random" }, 2415085441, "scrollGranted"),
    sample("travelerGift", { ...gift, resource: "random" }, 3668340011, "equipmentGranted"),
    sample("coinRain", { ...coins, amount: { dice: 3, sides: 6, multiplier: 1.5 } }, 108, "goldChanged"),
    sample("fallenAdventurer", { type: "grantEquipment", category: "shoes", narration: gear.narration }, 108, "equipmentGranted"),
  ];
}

export function mapEventCases() {
  const requisition = approaching("requisition", "foothill", 4);
  const [, first, , last] = requisition.turnOrder;
  grantScroll(requisition, requisition.players[first], "guard");
  grantScroll(requisition, requisition.players[first], "steadfast");
  grantScroll(requisition, requisition.players[last], "gameMeat");
  requisition.unavailablePlayerIds = [last];
  const poor = approaching("impulseBuy");
  poor.players[poor.activePlayerId].hp = 1;
  poor.players[poor.activePlayerId].gold = 0;
  const cases = [...baseCases(), ...choiceCases(), ...travelCases(),
    visit("requisition", requisition, [[ack, "turnComplete"]], "two donors including unavailable seat"),
    visit("impulseBuy", poor, [[ack, "turnComplete"]], "no charge or HP loss")];
  for (const [kind, phase] of [["lostPurse", "turnComplete"], ["casinoRoulette", "casino"], ["eliteHunter", "mapEventNotice"]] as const) {
    const state = approaching(kind);
    state.unavailablePlayerIds = [state.activePlayerId];
    cases.push(sequence(kind + " / unavailable owner", state, [[roll, phase]]));
  }
  return { sequences: cases, effects: effectCases() };
}
