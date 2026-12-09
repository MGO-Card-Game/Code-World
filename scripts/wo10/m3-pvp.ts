import assert from "node:assert/strict";
import { startBattle } from "../../src/game/battle";
import { acceptDrawnBlessing } from "../../src/game/blessings";
import { createInitialGame } from "../../src/game/engine";
import { canAct } from "../../src/game/multiplayer";
import { grantEquipment, grantScroll } from "../../src/game/resources";
import { cloneGameState, makeInstanceId, PLAYER_IDS } from "../../src/game/state";
import type { BlessingKind, CombatSide, EncounterIntent, GameAction, GameState, Player, ScrollKind } from "../../src/game/types";
import { sequence, type SequenceInput } from "./trace";

const roll: GameAction = { type: "rollMovement" };
const acknowledge: GameAction = { type: "acknowledgeMapEvent" };
const gold: GameAction = { type: "choosePvpPenalty", choice: "gold" };
const hp: GameAction = { type: "choosePvpPenalty", choice: "hp" };
const decline: GameAction = { type: "chooseBlessing", replace: false };
const intent = (side: CombatSide, intent: EncounterIntent): GameAction => ({ type: "chooseEncounterIntent", side, intent });
const cards = (side: CombatSide, ...instanceIds: string[]): GameAction => ({ type: "submitScrollChoice", side, instanceIds });
const resource = (resourceType: "scroll" | "equipment", instanceId: string): GameAction =>
  ({ type: "choosePvpPenalty", choice: "resource", resourceType, instanceId });

function giveCard(state: GameState, player: Player, kind: ScrollKind) {
  grantScroll(state, player, kind);
  return player.scrolls.at(-1)!.instanceId;
}

function bless(state: GameState, player: Player, kind: BlessingKind) {
  const instanceId = makeInstanceId(state, "blessing");
  assert.ok(acceptDrawnBlessing(state, player, { kind, instanceId }));
  return instanceId;
}

function spring(seats: number) {
  const state = createInitialGame(108, {}, PLAYER_IDS.slice(0, seats));
  const a = state.players[state.turnOrder[0]], b = state.players[state.turnOrder[1]];
  const tile = state.map.tiles.find(t => t.region === "foothill" && t.type === "spring")!;
  a.position = b.position = tile.id;
  return { state, a, b, tile };
}

function approachingSpring(seats: number) {
  const setup = spring(seats);
  setup.a.position--;
  setup.a.forcedMovementRoll = 1;
  return setup;
}

// The host repeats each step with the same request ID, and probes every unauthorized
// seat first. A new request from a side that already submitted must still be refused.
function hostSequence(label: string, initial: GameState, actions: SequenceInput[]) {
  const trace = sequence(label, initial, actions);
  let before = initial;
  const host = trace.steps.map(({ action, accepted, expected }) => {
    const allowed = before.turnOrder.filter(seat => canAct(before, action, seat));
    assert.ok(allowed.length <= 1 && (!accepted || allowed.length === 1));
    const phase = before.phase;
    let seat = allowed[0];
    if (!seat && (phase.kind === "battle" || phase.kind === "encounterDecision") && "side" in action) {
      const sides = phase.kind === "battle" ? phase.battle : phase.encounter;
      seat = action.side === "a" ? sides.aPlayerId : sides.bPlayerId!;
    }
    assert.ok(seat);
    before = expected.state;
    return { seat, allowed };
  });
  return { ...trace, host };
}

function encounterCases() {
  const { state, a, b, tile } = approachingSpring(4);
  const [, , third, fourth] = state.turnOrder;
  state.players[third].position = state.players[fourth].position = tile.id;
  state.unavailablePlayerIds.push(fourth);
  const opponent = (opponentId: Player["id"]): GameAction => ({ type: "chooseEncounterOpponent", opponentId });
  const multi = hostSequence("four seats / locked opponents / trade interrupted by battle", state, [
    [roll, "encounterChoice"], [opponent(a.id), "encounterChoice", false],
    [opponent(fourth), "encounterChoice", false], [opponent(third), "encounterDecision"],
    [intent("b", "trade"), "encounterDecision"], [intent("b", "battle"), "encounterDecision", false],
    [intent("a", "battle"), "battle"],
  ]);
  const choice = multi.steps[0].expected.state.phase;
  assert.ok(choice.kind === "encounterChoice");
  assert.deepEqual(choice.choice.opponentIds, PLAYER_IDS.filter(id => id === b.id || id === third));
  const moved = cloneGameState(multi.steps[0].expected.state);
  moved.players[b.id].position--;
  const unavailable = cloneGameState(multi.steps[0].expected.state);
  unavailable.unavailablePlayerIds.push(b.id);

  const friendly = approachingSpring(3);
  friendly.a.hp -= 8;
  const mixed = hostSequence("three seats / trade then greet / occupied spring", friendly.state, [
    [roll, "encounterDecision"], [intent("a", "trade"), "encounterDecision"],
    [intent("a", "greet"), "encounterDecision", false], [intent("b", "greet"), "turnComplete"],
  ]);
  assert.equal(mixed.steps.at(-1)!.expected.state.players[friendly.a.id].hp, friendly.a.hp + 5);

  const elite = approachingSpring(2);
  elite.a.position = elite.state.map.tiles.filter(t => t.region === "foothill" && t.type === "event").at(-1)!.id - 1;
  elite.b.position = elite.state.map.tiles.find(t => t.region === "foothill" && t.type === "elite")!.id;
  elite.state.rngSeed = 4203543597;
  const hunt = sequence("eliteHunter / occupied elite / greet then fight the elite", elite.state, [
    [roll, "mapEventNotice"], [acknowledge, "encounterDecision"],
    [intent("b", "greet"), "encounterDecision"], [intent("a", "greet"), "battle"],
  ]);
  const notice = hunt.steps[0].expected.state.phase, final = hunt.steps.at(-1)!.expected.state.phase;
  assert.ok(notice.kind === "mapEventNotice" && notice.notice.kind === "eliteHunter");
  assert.ok(final.kind === "battle" && final.battle.kind === "pve" && final.battle.tileIndex === elite.b.position);
  return [multi, mixed, hunt,
    sequence("locked opponent moved", moved, [[opponent(b.id), "encounterChoice", false]]),
    sequence("locked opponent became unavailable", unavailable, [[opponent(b.id), "encounterChoice", false]])];
}

function combatCases() {
  const { state, a, b } = approachingSpring(4);
  state.rngSeed = 2; // B wins initiative. A submits a defense card first.
  a.hp = 2;
  const defense = giveCard(state, a, "guard");
  const hit = giveCard(state, b, "dragonStrike"), unusedEffect = giveCard(state, b, "might");
  for (const player of [a, b]) {
    grantEquipment(state, player, "lureHorn");
    grantEquipment(state, player, "blankTalisman");
  }
  const lethal = hostSequence("four seats / B lethal attack / defender keeps chosen card", state, [
    [roll, "encounterDecision"], [intent("b", "battle"), "battle"],
    [cards("b", defense), "battle", false], [cards("b", hit, hit), "battle", false],
    [cards("a", defense), "battle"], [cards("a", defense), "battle", false],
    [cards("b", hit, unusedEffect), "pvpPenalty"], [resource("scroll", defense), "turnComplete"],
  ]);
  const start = lethal.steps[1].expected.state, settled = lethal.steps.at(-2)!.expected.state;
  assert.ok(start.phase.kind === "battle" && start.phase.battle.attacker === "b");
  assert.ok(settled.phase.kind === "pvpPenalty" && settled.phase.penalty.winnerId === b.id);
  assert.deepEqual(settled.lastEvents.filter(e => e.type === "scrollConsumed").map(e => e.instanceId), [hit, unusedEffect]);
  assert.ok(settled.players[a.id].scrolls.some(s => s.instanceId === defense));
  const reversed = hostSequence("four seats / same lethal strike / attacker submits first", start, [
    [cards("b", hit, unusedEffect), "battle"], [cards("a", defense), "pvpPenalty"],
  ]);
  assert.deepEqual(reversed.steps[1].expected, lethal.steps.at(-2)!.expected);
  for (const player of [a, b]) {
    assert.ok(start.players[player.id].scrolls.some(s => s.temporary));
    assert.ok(start.players[player.id].equipment.some(e => e.battleMemo !== undefined));
    assert.equal(settled.players[player.id].hp, player.hp);
    assert.ok(!settled.players[player.id].scrolls.some(s => s.temporary));
    assert.ok(!settled.players[player.id].equipment.some(e => e.battleMemo !== undefined));
  }

  const duel = approachingSpring(3);
  duel.state.rngSeed = 1; // Tied initiative rolls until A wins.
  for (const p of [duel.a, duel.b]) {
    p.maxHp = 60;
    p.hp = 40;
    bless(duel.state, p, "favoredByFate");
  }
  grantEquipment(duel.state, duel.a, "shadowlessSword");
  grantEquipment(duel.state, duel.a, "undyingKingPlate");
  grantEquipment(duel.state, duel.a, "reverseHourglass");
  grantEquipment(duel.state, duel.b, "steadfastCloak");
  grantEquipment(duel.state, duel.b, "echoBlade");
  grantEquipment(duel.state, duel.b, "frayedBracers");
  const attack = giveCard(duel.state, duel.a, "might");
  const guard = giveCard(duel.state, duel.b, "guard");
  const medicine = giveCard(duel.state, duel.b, "battlefieldMedicine");
  const rounds = hostSequence("three seats / A initiative / attack and defense swap", duel.state, [
    [roll, "encounterDecision"], [intent("a", "battle"), "battle"], [cards("b", medicine, guard), "battle"],
    [cards("a", attack), "battle"], [cards("a"), "battle"], [cards("b"), "battle"],
    [cards("b"), "battle"], [cards("a"), "battle"],
  ]);
  const advanced = rounds.steps[3].expected.state;
  assert.ok(advanced.phase.kind === "battle" && advanced.phase.battle.attacker === "b");
  assert.ok(advanced.lastEvents.some(e => e.type === "battleHealed" && e.targetSide === "b"));
  assert.ok(advanced.players[duel.b.id].skipNextMovement);
  assert.equal(advanced.players[duel.a.id].hp, 40);
  assert.equal(advanced.players[duel.b.id].hp, 40);
  const armor = approachingSpring(3);
  armor.state.rngSeed = 1;
  armor.a.baseAttack = 40;
  armor.b.hp = 3;
  armor.b.stageProgress.foothill.eliteVictories = 2;
  grantEquipment(armor.state, armor.a, "ultimateWall");
  grantEquipment(armor.state, armor.b, "undyingKingPlate");
  grantEquipment(armor.state, armor.b, "oniBlade");
  const saved = sequence("B survives lethal damage / both sides use dynamic modifiers", armor.state, [
    [roll, "encounterDecision"], [intent("a", "battle"), "battle"], [cards("a"), "battle"], [cards("b"), "battle"],
    [cards("b"), "battle"], [cards("a"), "battle"],
  ]);
  const shielded = saved.steps[3].expected.state;
  assert.ok(shielded.phase.kind === "battle" && shielded.phase.battle.hpB === 10);
  assert.equal(shielded.players[armor.b.id].hp, 3);
  assert.ok(saved.steps[5].expected.state.lastEvents.some(e => e.type === "attackRolled" && e.side === "b" && e.sides === 9));
  return [lethal, reversed, rounds, saved];
}

// Start at the last strike so the production battle finisher creates the blessing
// and penalty choices. Stage 5 will also reach the duel resume via its map card.
function lastStrike(duel = false) {
  const setup = spring(3);
  const { state, a, b } = setup;
  startBattle(state, "pvp", a.id, undefined, b.id, undefined, duel ? { pvpResume: "turnComplete" } : undefined);
  assert.ok(state.phase.kind === "battle");
  state.phase.battle.attacker = "a";
  state.phase.battle.hpB = 1;
  a.baseAttack = 30;
  return setup;
}

const finish = (phase: SequenceInput[1]): SequenceInput[] => [[cards("a"), "battle"], [cards("b"), phase]];

function penaltyCases() {
  const coin = lastStrike();
  coin.b.gold = 77;
  bless(coin.state, coin.a, "midasTouch");
  const paid = sequence("active winner / Midas / 77 gold pays 15", coin.state, [
    ...finish("pvpPenalty"), [hp, "pvpPenalty", false], [gold, "turnComplete"],
  ]);
  assert.equal(paid.steps.at(-1)!.expected.state.players[coin.b.id].gold, 62);
  assert.equal(paid.steps.at(-1)!.expected.state.players[coin.a.id].gold, coin.a.gold + 15);

  const life = lastStrike(true);
  life.a.hp -= 8; life.b.hp = 3; life.b.gold = 4;
  const blood = sequence("duel / capped HP / loser keeps one HP", life.state, [
    ...finish("pvpPenalty"), [gold, "pvpPenalty", false], [hp, "turnComplete"],
  ]);
  assert.equal(blood.steps.at(-1)!.expected.state.players[life.b.id].hp, 1);
  const gear = lastStrike();
  grantEquipment(gear.state, gear.b, "windboundWraps");
  const id = gear.b.equipment[0].instanceId;
  const free = sequence("free equipment slot / transfer same item and HP bonus", gear.state, [
    ...finish("pvpPenalty"), [resource("scroll", id), "pvpPenalty", false],
    [resource("equipment", id), "turnComplete"],
  ]);
  const full = [false, true].map(duel => {
    const { state, a, b } = lastStrike(duel);
    grantEquipment(state, a, "oldLeatherBoots");
    grantEquipment(state, b, "windboundWraps");
    a.hp -= 8;
    const choice: GameAction = duel ? { type: "chooseEquipment" } : { type: "chooseEquipment", replaceInstanceId: a.equipment[0].instanceId };
    return sequence(duel ? "duel / salvage transferred shoes" : "occupied spring / replace with transferred shoes", state, [
      ...finish("pvpPenalty"), [resource("equipment", b.equipment[0].instanceId), "equipmentChoice"],
      [{ type: "chooseEquipment", replaceInstanceId: "absent" }, "equipmentChoice", false], [choice, "turnComplete"],
    ]);
  });
  return [paid, blood, free, ...full];
}

function blessingCases() {
  const free = lastStrike();
  free.b.stageProgress.foothill.bossDefeated = true;
  const oldest = bless(free.state, free.b, "ancientTreeHeart");
  bless(free.state, free.b, "windrunner");
  const auto = sequence("free blessing slot / oldest of two / max HP transfer", free.state, [
    ...finish("pvpPenalty"), [gold, "turnComplete"],
  ]);
  assert.equal(auto.steps[1].expected.state.players[free.a.id].blessings[0].instanceId, oldest);
  const full = lastStrike();
  full.a.stageProgress.foothill.bossDefeated = true;
  bless(full.state, full.a, "windrunner");
  const selected = bless(full.state, full.a, "ancientTreeHeart");
  bless(full.state, full.b, "giantStrength");
  const replace = sequence("full blessing slots / replace selected slot / pay gold", full.state, [
    ...finish("blessingChoice"), [{ type: "chooseBlessing", replace: true, replaceInstanceId: "absent" }, "blessingChoice", false],
    [{ type: "chooseBlessing", replace: true, replaceInstanceId: selected }, "pvpPenalty"], [gold, "turnComplete"],
  ]);
  const waived = lastStrike(true);
  waived.b.gold = 0;
  bless(waived.state, waived.a, "ancientTreeHeart");
  bless(waived.state, waived.b, "windrunner");
  const waiveChoice = sequence("duel / waived before winner replaces max-HP blessing", waived.state, [
    ...finish("blessingChoice"), [{ type: "chooseBlessing", replace: true }, "turnComplete"],
  ]);
  const phase = waiveChoice.steps[1].expected.state.phase;
  assert.ok(phase.kind === "blessingChoice" && phase.choice.source === "pvp" && phase.choice.penaltyWaived);
  const noChoice = lastStrike();
  noChoice.a.hp -= 6; noChoice.b.gold = 0; noChoice.b.hp = 1;
  const skip = sequence("no payable penalty / resolve occupied spring", noChoice.state, finish("turnComplete"));
  assert.equal(skip.steps[1].expected.state.players[noChoice.a.id].hp, noChoice.a.hp + 5);

  // The defeated player's only payable HP comes from the offered blessing.
  // Detaching it first would incorrectly mark this choice as waived.
  const fragile = lastStrike();
  fragile.a.hp -= 6;
  fragile.b.maxHp = fragile.b.hp = 1;
  fragile.b.gold = 0;
  fragile.state.unavailablePlayerIds.push(fragile.b.id);
  bless(fragile.state, fragile.a, "windrunner");
  bless(fragile.state, fragile.b, "ancientTreeHeart");
  const beforeDetach = sequence("check affordability before detaching max-HP blessing", fragile.state, [
    ...finish("blessingChoice"), [decline, "turnComplete"],
  ]);
  const pending = beforeDetach.steps[1].expected.state.phase;
  assert.ok(pending.kind === "blessingChoice" && pending.choice.source === "pvp" && !pending.choice.penaltyWaived);
  assert.equal(beforeDetach.steps[1].expected.state.players[fragile.b.id].hp, 1);
  assert.equal(beforeDetach.steps[2].expected.state.players[fragile.a.id].hp, fragile.a.hp + 5);
  return [auto, replace, waiveChoice, skip, beforeDetach];
}

function unavailableCases() {
  return (["gold", "hp", "scroll", "equipment", "waived"] as const).map(payment => {
    const { state, a, b } = lastStrike(true);
    state.activePlayerId = b.id;
    state.unavailablePlayerIds.push(b.id);
    bless(state, a, "windrunner");
    bless(state, b, "giantStrength");
    b.gold = payment === "gold" ? 77 : 0;
    if (payment === "hp" || payment === "gold") a.hp -= 6;
    if (payment !== "waived") grantEquipment(state, b, "charm");
    if (payment !== "waived" && payment !== "equipment") {
      giveCard(state, b, "might");
      giveCard(state, b, "guard");
    }
    const trace = sequence("unavailable active loser / " + payment, state, [
      ...finish("blessingChoice"), [decline, "awaitingRoll"],
    ]);
    const last = trace.steps.at(-1)!.expected.state;
    assert.notEqual(last.activePlayerId, b.id);
    const transfer = last.lastEvents.find(e => e.type === "goldChanged" || e.type === "scrollTransferred"
      || e.type === "equipmentTransferred" || (e.type === "playerHpChanged" && e.reason === "pvpTransfer"));
    assert.equal(transfer?.type, { gold: "goldChanged", hp: "playerHpChanged", scroll: "scrollTransferred",
      equipment: "equipmentTransferred", waived: undefined }[payment]);
    return trace;
  });
}

export function pvpCases() {
  return [...encounterCases(), ...combatCases(), ...penaltyCases(), ...blessingCases(), ...unavailableCases()];
}
