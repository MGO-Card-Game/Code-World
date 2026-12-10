import assert from "node:assert/strict";
import { acceptDrawnBlessing } from "../../src/game/blessings";
import { createInitialGame, gameReducer } from "../../src/game/engine";
import { grantEquipment } from "../../src/game/resources";
import { cloneGameState } from "../../src/game/state";
import type { GameAction } from "../../src/game/types";
import { sequence } from "./trace";

const roll: GameAction = { type: "rollMovement" };
const buyScroll: GameAction = { type: "buyShopItem", item: "scroll" };
const buyHealing: GameAction = { type: "buyShopItem", item: "healing" };
const leaveShop: GameAction = { type: "leaveShop" };
const spin: GameAction = { type: "spinCasino" };
const acknowledge: GameAction = { type: "acknowledgeCasinoResult" };
const leaveCasino: GameAction = { type: "leaveCasino" };

function buyOffer(offerId: number): GameAction {
  return { type: "buyShopOffer", offerId };
}

function campCases() {
  const camp = createInitialGame(72, {}, ["player1", "player2", "player3", "player4"]);
  const player = camp.players[camp.activePlayerId];
  player.gold = 140;
  player.hp -= 3;
  const awaiting = cloneGameState(camp);
  camp.phase = { kind: "turnComplete" };
  const gate = cloneGameState(camp);
  gate.players[player.id].position = gate.map.regions[0].gateIndex;
  const field = cloneGameState(camp);
  field.players[player.id].position = field.map.tiles.find(tile => tile.type === "battle")!.id;
  return [
    sequence("camp / capped heal, full HP, hidden scroll and insufficient gold", camp, [
      [buyHealing, "turnComplete"], [buyHealing, "turnComplete", false],
      [buyScroll, "turnComplete"], [buyScroll, "turnComplete", false],
    ]),
    sequence("gate / camp merchant", gate, [[buyScroll, "turnComplete"]]),
    sequence("camp / before movement", awaiting, [[buyScroll, "awaitingRoll", false]]),
    sequence("field / no camp merchant", field, [[buyHealing, "turnComplete", false]]),
  ];
}

function shopCases() {
  // Seed 3's first three-seat roll lands in a shop with a weapon at offer 1.
  const opening = createInitialGame(3, {}, ["player1", "player2", "player3"]);
  const stocked = cloneGameState(opening);
  const player = stocked.players[stocked.activePlayerId];
  player.gold = 1000;
  grantEquipment(stocked, player, "sword");
  const replaceSword: GameAction = { type: "chooseEquipment", replaceInstanceId: player.equipment[0].instanceId };
  const shopping = sequence("seed 3 / stock, sold scroll, full weapon slot, armor and growth", stocked, [
    [roll, "shop"], [buyOffer(0), "shop"], [buyOffer(0), "shop", false],
    [buyOffer(1), "equipmentChoice"], [replaceSword, "shop"], [buyOffer(1), "shop", false],
    [buyOffer(2), "shop"], [buyOffer(5), "shop"], [leaveShop, "turnComplete"],
  ]);
  // Bring the same customer back with the purchase counter and inventory from the first visit.
  const returning = cloneGameState(shopping.steps.at(-1)!.expected.state);
  const customer = returning.players[returning.activePlayerId];
  assert.equal(customer.statPurchases, 1);
  customer.position -= 1;
  customer.forcedMovementRoll = 1;
  returning.phase = { kind: "awaitingRoll" };
  const revisit = sequence("shop / new stock after one permanent growth purchase", returning, [[roll, "shop"]]);
  const phase = revisit.steps[0].expected.state.phase;
  assert.ok(phase.kind === "shop" && phase.shop.offers.find(o => o.stock.type === "statGrowth")?.price === 400);

  const misplaced = gameReducer(stocked, roll);
  misplaced.players[player.id].position = misplaced.map.regions[0].entryIndex;
  return [
    shopping, revisit,
    sequence("shop / invalid offer ID and insufficient funds", opening, [
      [roll, "shop"], [buyOffer(-1), "shop", false], [buyOffer(0.5), "shop", false],
      [buyOffer(5), "shop", false], [leaveShop, "turnComplete"],
    ]),
    sequence("shop / away from shelf", misplaced, [[buyOffer(0), "shop", false]]),
  ];
}

function casinoCases() {
  // Start Godot at the real post-notice phase; the map event itself belongs to the next commit.
  const notice = gameReducer(createInitialGame(815621826), roll);
  assert.ok(notice.phase.kind === "mapEventNotice" && notice.phase.notice.kind === "casinoRoulette");
  const initial = gameReducer(notice, { type: "acknowledgeMapEvent" });
  assert.ok(initial.phase.kind === "casino");
  function fundedCasino(cursor: number) {
    const state = cloneGameState(initial);
    state.rngSeed = cursor;
    state.players[state.activePlayerId].gold = 500;
    return state;
  }
  const midas = fundedCasino(2415085441);
  acceptDrawnBlessing(midas, midas.players[midas.activePlayerId], { kind: "midasTouch", instanceId: "midas" });
  const twoSpins = sequence("casino / bust then gold with midasTouch", midas, [
    [spin, "casino"], [spin, "casino", false], [leaveCasino, "casino", false],
    [acknowledge, "casino"], [acknowledge, "casino", false],
    [spin, "casino"], [acknowledge, "casino"], [leaveCasino, "turnComplete"],
  ]);
  const first = twoSpins.steps[0].expected.state.phase;
  assert.ok(first.kind === "casino" && first.casino.result?.kind === "bust");
  const second = twoSpins.steps[5].expected.state.phase;
  assert.ok(second.kind === "casino");
  assert.deepEqual(second.casino.result, { kind: "gold", price: 130, amount: 240 });

  const cases = [twoSpins, sequence("casino / insufficient stake", initial, [
    [spin, "casino", false], [leaveCasino, "turnComplete"],
  ])];
  for (const [outcome, cursor] of [["scroll", 1013904242], ["equipment", 387276957], ["statGrowth", 3668340011]] as const) {
    const trace = sequence("casino / " + outcome, fundedCasino(cursor), [
      [spin, "casino"], [acknowledge, "casino"], [leaveCasino, "turnComplete"],
    ]);
    const phase = trace.steps[0].expected.state.phase;
    assert.ok(phase.kind === "casino" && phase.casino.result?.kind === outcome);
    cases.push(trace);
  }
  const full = fundedCasino(387276957);
  const player = full.players[full.activePlayerId];
  grantEquipment(full, player, "charm");
  grantEquipment(full, player, "charm");
  cases.push(sequence("casino / full accessory slots, salvage and resume pending result", full, [
    [spin, "equipmentChoice"], [{ type: "chooseEquipment" }, "casino"],
    [spin, "casino", false], [leaveCasino, "casino", false],
    [acknowledge, "casino"], [leaveCasino, "turnComplete"],
  ]));
  const misplaced = fundedCasino(1013904242);
  misplaced.players[misplaced.activePlayerId].position = misplaced.map.regions[0].entryIndex;
  cases.push(sequence("casino / away from wheel", misplaced, [[spin, "casino", false]]));
  return cases;
}

export function shopAndCasinoCases() {
  return [...campCases(), ...shopCases(), ...casinoCases()];
}
