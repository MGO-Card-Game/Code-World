import assert from "node:assert/strict";
import { createInitialGame } from "../../src/game/engine";
import { grantEquipment, grantScroll } from "../../src/game/resources";
import { cloneGameState, PLAYER_IDS } from "../../src/game/state";
import { confirmTrade } from "../../src/game/trading";
import type { CombatSide, GameAction, GameState, Player } from "../../src/game/types";
import { hostSequence, sequence, snapshot, type SequenceInput } from "./trace";

const bid = (side: CombatSide, gold: number, scrollInstanceIds: string[] = [], equipmentInstanceIds: string[] = []) =>
  ({ type: "submitTradeOffer", side, gold, scrollInstanceIds, equipmentInstanceIds } as const);
const confirm = (side: CombatSide, accept = true) => ({ type: "confirmTrade", side, accept } as const);
const cancel = (side: CombatSide) => ({ type: "cancelTrade", side } as const);
const ids = (items: { instanceId: string }[]) => items.map(i => i.instanceId);

function approach(seats: number, type: "spring" | "elite" = "spring") {
  const state = createInitialGame(108, {}, PLAYER_IDS.slice(0, seats));
  for (const seat of state.turnOrder) state.players[seat].scrolls = [];
  const [a, b] = state.turnOrder.map(seat => state.players[seat]);
  const tile = state.map.tiles.find(t => t.region === "foothill" && t.type === type)!;
  a.position = tile.id - 1;
  a.forcedMovementRoll = 1;
  b.position = tile.id;
  return { state, a, b };
}

function enter(first: CombatSide): SequenceInput[] {
  const other = first === "a" ? "b" : "a";
  return [[{ type: "rollMovement" }, "encounterDecision"],
    [{ type: "chooseEncounterIntent", side: first, intent: "trade" }, "encounterDecision"],
    [{ type: "chooseEncounterIntent", side: other, intent: "trade" }, "tradeOffer"]];
}

function privateSale(first: CombatSide) {
  const other = first === "a" ? "b" : "a";
  const { state, a, b } = approach(first === "a" ? 3 : 4);
  grantScroll(state, a, "might");
  grantScroll(state, a, "plunder");
  grantScroll(state, b, "guard");
  for (const player of [a, b]) grantEquipment(state, player, "charm");
  grantEquipment(state, a, "sword");
  grantEquipment(state, b, "coldIronSpear");
  a.hp = a.maxHp - 1;
  b.hp = b.maxHp - 2;
  const offers = { a: bid("a", 7, ids(a.scrolls).reverse(), ids(a.equipment).reverse()),
    b: bid("b", 13, ids(b.scrolls), ids(b.equipment)) };
  const finish = confirm(other);
  const trace = hostSequence("private scroll and HP equipment exchange / first " + first, state, [
    ...enter(first), [offers[first], "tradeOffer"], [offers[first], "tradeOffer", false],
    [offers[other], "tradeConfirmation"], [confirm(first), "tradeConfirmation"],
    [confirm(first), "tradeConfirmation", false], [finish, "turnComplete"], [{ type: "endTurn" }, "awaitingRoll"],
  ]);
  const step = trace.steps.length - 2;
  const draft = cloneGameState(trace.steps[step - 1].expected.state);
  draft.lastEvents = [];
  const result = confirmTrade(draft, finish);
  assert.deepEqual(result, { resolveTile: b.position });
  assert.deepEqual([draft.players[a.id].hp, draft.players[b.id].hp], [a.hp, b.hp]);
  assert.deepEqual([draft.players[a.id].gold, draft.players[b.id].gold], [a.gold + 6, b.gold - 6]);
  assert.deepEqual(ids(draft.players[b.id].scrolls), ids(a.scrolls));
  assert.deepEqual(ids(draft.players[b.id].equipment), offers.a.equipmentInstanceIds);
  const expected = snapshot(draft, state.turnOrder);
  for (const seat of state.turnOrder) {
    const text = expected.views[seat].message.text;
    assert.ok(text.includes("交易完成"));
    if (seat === a.id || seat === b.id) assert.ok(text.includes("力量卷轴"));
    else assert.ok(text.includes("2 张卷轴") && text.includes("一张卷轴") && !text.includes("力量卷轴"));
  }
  return { ...trace, receipt: { step, result, expected } };
}

function invalidBids() {
  const { state, a, b } = approach(3);
  grantScroll(state, a, "guard");
  grantEquipment(state, a, "sword");
  grantScroll(state, b, "might");
  grantEquipment(state, b, "charm");
  const good = bid("a", 1);
  const bad: unknown[] = [
    bid("a", 0), bid("a", -1), bid("a", 1.25), bid("a", a.gold + 1), bid("a", 2 ** 53),
    { ...good, gold: "1" }, { ...good, gold: false }, { ...good, gold: null },
    bid("a", 1, [a.scrolls[0].instanceId, a.scrolls[0].instanceId]),
    bid("a", 1, [], [a.equipment[0].instanceId, a.equipment[0].instanceId]),
    bid("a", 1, ids(b.scrolls)), bid("a", 1, [], ids(b.equipment)),
    { ...good, scrollInstanceIds: null }, { ...good, equipmentInstanceIds: {} },
    { ...good, equipmentInstanceIds: [7] }, { ...good, scrollInstanceIds: [false] },
    { ...good, side: "other" }, { ...cancel("a"), side: "other" },
  ];
  const invalid: SequenceInput[] = bad.map(action => [action as GameAction, "tradeOffer", false]);
  return sequence("invalid offers preserve peer bid and allow retry", state, [
    ...enter("b"), [bid("b", 0, ids(b.scrolls)), "tradeOffer"], ...invalid, [good, "tradeConfirmation"],
    [cancel("b"), "tradeConfirmation", false], [{ ...confirm("a"), accept: 0 } as unknown as GameAction, "tradeConfirmation", false],
    [confirm("b", false), "turnComplete"],
  ]);
}

function capacityCases() {
  return (["a", "b"] as const).map(full => {
    const { state, a, b } = approach(4);
    const receiver = full === "a" ? a : b;
    const giver = full === "a" ? b : a;
    const other = full === "a" ? "b" : "a";
    // Two categories overflow. The first reported category follows TS declaration order.
    for (const player of [receiver, giver]) {
      grantEquipment(state, player, "windboundWraps");
      grantEquipment(state, player, "sword");
    }
    const gifts = bid(other, 1, [], ids(giver.equipment));
    const trace = hostSequence("capacity conflict on " + full + " / adjust and retry", state, [
      ...enter(full), [bid(full, 1), "tradeOffer"], [gifts, "tradeOffer"],
      [bid(other, 0), "tradeOffer", false], [gifts, "tradeOffer"],
      [bid(full, 1, [], ids(receiver.equipment)), "tradeConfirmation"],
      [confirm(other), "tradeConfirmation"], [confirm(full), "turnComplete"],
    ]);
    const reset = trace.steps[4].expected.state.phase;
    assert.ok(reset.kind === "tradeOffer" && reset.trade.error?.includes(receiver.name + "的武器槽位不足"));
    assert.deepEqual([reset.trade.offerA.status, reset.trade.offerB.status], ["pending", "pending"]);
    return trace;
  });
}

function cancellationCases() {
  const { state, a } = approach(3, "elite");
  grantScroll(state, a, "plunder");
  const sent: SequenceInput = [bid("a", 3, ids(a.scrolls)), "tradeOffer"];
  const reveal: SequenceInput = [bid("b", 1), "tradeConfirmation"];
  return [
    hostSequence("cancel before either offer / occupied elite", state, [...enter("a"), [cancel("b"), "battle"]]),
    hostSequence("withdraw own submitted offer / occupied elite", state, [...enter("b"), sent, [cancel("a"), "battle"]]),
    hostSequence("reject revealed terms / occupied elite", state, [...enter("a"), sent, reveal, [confirm("a", false), "battle"]]),
    hostSequence("reject after peer confirmation / occupied elite", state, [...enter("b"), sent, reveal,
      [confirm("b"), "tradeConfirmation"], [confirm("a", false), "battle"]]),
  ];
}

function staleFirstBid() {
  const { state, a, b } = approach(3);
  grantEquipment(state, a, "sword");
  grantEquipment(state, b, "coldIronSpear");
  const first = sequence("prepare outstanding bid", state, [...enter("a"),
    [bid("a", 1, [], ids(a.equipment)), "tradeOffer"]]).steps.at(-1)!.expected.state;
  const initial = cloneGameState(first);
  // Another weapon now occupies the slot. The obsolete offer cannot vacate it.
  initial.players[a.id].equipment = [];
  grantEquipment(initial, initial.players[a.id], "oldKnightSword");
  const trace = sequence("stale outgoing item cannot free an equipment slot", initial, [
    [bid("b", 0, [], ids(b.equipment)), "tradeOffer"], [cancel("b"), "turnComplete"],
  ]);
  const phase = trace.steps[0].expected.state.phase;
  assert.ok(phase.kind === "tradeOffer" && phase.trade.error?.includes(a.name + "的武器槽位不足"));
  return trace;
}

function staleCases() {
  const { state, a, b } = approach(3, "elite");
  grantScroll(state, a, "guard");
  grantEquipment(state, b, "sword");
  const prepared = sequence("prepare final confirmation", state, [...enter("b"),
    [bid("a", 3, ids(a.scrolls)), "tradeOffer"], [bid("b", 4, [], ids(b.equipment)), "tradeConfirmation"],
    [confirm("a"), "tradeConfirmation"]]).steps.at(-1)!.expected.state;
  const changes: [string, (s: GameState, a: Player, b: Player) => void][] = [
    ["gold spent", (_s, _a, b) => { b.gold = 3; }],
    ["card removed", (_s, a) => { a.scrolls = []; }],
    ["card kind changed", (_s, a) => { a.scrolls[0].kind = "might"; }],
    ["equipment removed", (_s, _a, b) => { b.equipment = []; }],
    ["equipment kind changed", (_s, _a, b) => { b.equipment[0].kind = "coldIronSpear"; }],
    ["incoming equipment slot filled", (s, a) => { grantEquipment(s, a, "oldKnightSword"); }],
  ];
  return changes.map(([label, change]) => {
    const initial = cloneGameState(prepared);
    change(initial, initial.players[a.id], initial.players[b.id]);
    const trace = sequence("second confirmation cancels stale offer / " + label, initial, [[confirm("b"), "battle"]]);
    const done = trace.steps[0].expected.state;
    assert.ok(done.history.some(entry => entry.text.includes("报价中的资源已经变化")));
    assert.deepEqual(done.players, initial.players);
    assert.ok(done.phase.kind === "battle" && done.phase.battle.kind === "pve");
    return trace;
  });
}

export function tradeCases() {
  return [privateSale("a"), privateSale("b"), invalidBids(), ...capacityCases(), staleFirstBid(), ...cancellationCases(), ...staleCases()];
}
