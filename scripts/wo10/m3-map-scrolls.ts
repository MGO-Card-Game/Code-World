import assert from "node:assert/strict";
import { acceptDrawnBlessing } from "../../src/game/blessings";
import { createInitialGame } from "../../src/game/engine";
import { grantEquipment, grantScroll } from "../../src/game/resources";
import { cloneGameState, PLAYER_IDS } from "../../src/game/state";
import type { GameAction, PlayerId, ScrollKind } from "../../src/game/types";
import { hostSequence, sequence, type SequenceInput } from "./trace";

const end: GameAction = { type: "endTurn" };
const roll: GameAction = { type: "rollMovement" };
const target = (targetId: PlayerId): GameAction => ({ type: "chooseScrollTarget", targetId });
const discard = (instanceId: string): GameAction => ({ type: "chooseScrollDiscard", instanceId });
const pass = (side: "a" | "b"): GameAction => ({ type: "submitScrollChoice", side, instanceIds: [] });

function prepare(kind: ScrollKind, count = 2) {
  const state = createInitialGame(108, {}, PLAYER_IDS.slice(0, count));
  for (const seat of state.turnOrder) state.players[seat].scrolls = [];
  const [a, b] = state.turnOrder.map(id => state.players[id]);
  grantScroll(state, a, kind);
  const use = { type: "useMapScroll", instanceId: a.scrolls[0].instanceId } as const;
  return { state, a, b, use };
}

// Board 108 has gate 0, camp 1, battle 3 and spring 20 on the foothill loop.
function walking() {
  const remote = prepare("remoteDice");
  remote.a.position = 30;
  remote.a.stageProgress.foothill.laps = 1;
  remote.a.forcedMovementRoll = 1;
  remote.a.nextMovementRollPenalty = 2;
  acceptDrawnBlessing(remote.state, remote.a, { kind: "windrunner", instanceId: "blessing-wind" });
  const bad: SequenceInput[] = [undefined, 0, -1, 7, 1.5].map(distance =>
    [{ ...remote.use, distance }, "awaitingRoll", false]);
  const gate = sequence("remoteDice / selected face + blessing / gate intercept", remote.state, [
    ...bad, [{ ...remote.use, distance: 4 }, "bossGateChoice"],
  ]);
  const arrival = gate.steps.at(-1)!.expected.state;
  assert.equal(arrival.lastMovementRoll, 5);
  assert.equal(arrival.players[remote.a.id].stageProgress.foothill.laps, 2);
  assert.equal(arrival.players[remote.a.id].forcedMovementRoll, 1);
  const leap = prepare("leapForward");
  leap.a.position = 31; leap.a.hp = 4;
  grantEquipment(leap.state, leap.a, "frayedBracers");
  const battle = sequence("leapForward / pass camp then battle then pay equipment", leap.state, [[leap.use, "battle"]]);
  const landed = battle.steps[0].expected.state;
  assert.ok(landed.phase.kind === "battle" && landed.phase.battle.hpA === leap.a.maxHp);
  assert.equal(landed.players[leap.a.id].hp, leap.a.maxHp - 1);
  const flip = prepare("somersault");
  flip.a.position = 31;
  flip.a.stageProgress.foothill.laps = 1;
  const boot = prepare("remoteDice");
  grantEquipment(boot.state, boot.a, "windboundWraps");
  boot.a.position = 13;
  return [gate, battle, sequence("somersault / truncated steps", flip.state, [[flip.use, "bossGateChoice"]]),
    sequence("remoteDice / equipment grants seventh face", boot.state, [[{ ...boot.use, distance: 7 }, "turnComplete"]])];
}

function teleports() {
  const near = prepare("withinReach");
  near.a.position = 31; near.a.stageProgress.foothill.laps = 1;
  const charm = prepare("shortRangeTeleportCharm");
  charm.a.position = 31; charm.a.hp = 5;
  const door = prepare("anywhereDoor");
  const region = door.state.map.regions[1];
  door.a.position = region.startIndex + 5; door.a.hp = 2;
  const camp = prepare("townPortal");
  camp.a.position = 24; camp.a.hp = 7;
  const back = prepare("retrace");
  back.a.position = 13; back.a.previousStopPosition = 20; back.a.hp = 6;
  const cases = [
    sequence("withinReach / one step onto unlocked gate", near.state, [
      [{ ...near.use, distance: 2 }, "awaitingRoll", false], [{ ...near.use, distance: 1 }, "bossGateChoice"]]),
    sequence("shortRangeTeleportCharm / jump over gate and camp", charm.state, [
      [{ ...charm.use, distance: 4 }, "awaitingRoll", false], [{ ...charm.use, distance: 3 }, "mapEventNotice"]]),
    sequence("anywhereDoor / absolute regional bounds / direct camp heal", door.state, [
      [{ ...door.use, targetPosition: region.startIndex - 1 }, "awaitingRoll", false],
      [{ ...door.use, targetPosition: region.endIndex + 1 }, "awaitingRoll", false],
      [{ ...door.use, targetPosition: region.entryIndex + 0.5 }, "awaitingRoll", false],
      [{ ...door.use, targetPosition: region.entryIndex }, "turnComplete"]]),
    sequence("townPortal / camp heal and extra lap", camp.state, [[camp.use, "turnComplete"]]),
    sequence("retrace / revisit spring", back.state, [[back.use, "turnComplete"]]),
  ];
  for (const previous of [undefined, back.a.position, region.entryIndex]) {
    const state = cloneGameState(back.state);
    state.players[back.a.id].previousStopPosition = previous;
    cases.push(sequence("retrace / invalid previous stop " + previous, state, [[back.use, "awaitingRoll", false]]));
  }
  return cases;
}

function emptyTargets() {
  const steal = prepare("plunder", 3);
  const empty = sequence("plunder / no hands to steal from", cloneGameState(steal.state), [[steal.use, "awaitingRoll", false]]);
  grantScroll(steal.state, steal.b, "guard");
  const picked = sequence("plunder / lock eligible hand", steal.state, [[steal.use, "scrollTargetChoice"]]);
  const changed = cloneGameState(picked.steps[0].expected.state);
  const newcomer = changed.players[changed.turnOrder[2]];
  grantScroll(changed, newcomer, "guard");
  changed.players[steal.b.id].scrolls = [];
  const locked = sequence("plunder / newly eligible peer excluded and locked hand empty", changed, [
    [target(newcomer.id), "scrollTargetChoice", false], [target(steal.b.id), "awaitingRoll"]]);
  assert.equal(locked.steps[1].expected.state.rngSeed, changed.rngSeed);
  const coin = prepare("extortion");
  coin.b.gold = 0;
  const broke = sequence("extortion / target has no gold", coin.state, [
    [coin.use, "scrollTargetChoice"], [target(coin.b.id), "awaitingRoll"]]);
  return [empty, locked, broke];
}

function healing() {
  return (["firstAidBandage", "gameMeat", "regenerativeTonic", "battlefieldMedicine"] as const).flatMap(kind => {
    const { state, a, b, use } = prepare(kind);
    const full = sequence(kind + " / full HP", state, [[use, "awaitingRoll", false]]);
    const wounded = cloneGameState(state);
    const owner = wounded.players[a.id];
    owner.hp = 1;
    grantEquipment(wounded, owner, "frayedBracers");
    grantEquipment(wounded, owner, "blackSunShard");
    grantScroll(wounded, wounded.players[b.id], kind);
    grantScroll(wounded, owner, "guard");
    const before = sequence(kind + " / heal before both equipment costs", wounded, [
      [{ ...use, instanceId: wounded.players[b.id].scrolls[0].instanceId }, "awaitingRoll", false],
      [{ ...use, instanceId: owner.scrolls[1].instanceId }, "awaitingRoll", false],
      [use, kind === "battlefieldMedicine" ? "turnComplete" : "awaitingRoll"],
    ]);
    const after = cloneGameState(wounded);
    after.phase = { kind: "turnComplete" };
    const withHookProbe = kind === "firstAidBandage" ? { ...before, hookProbe: before.steps.length - 1 } : before;
    return [full, withHookProbe, sequence(kind + " / after movement", after, [[use, "turnComplete", kind !== "battlefieldMedicine"]])];
  });
}

function interference() {
  const cases = [];
  for (const kind of ["tripwire", "caltrop", "extortion", "moonwalk", "plunder"] as const) {
    const { state, a, b, use } = prepare(kind, 3);
    state.phase = { kind: "turnComplete" };
    a.hp = 2; b.gold = 7;
    b.position = state.map.regions[1].entryIndex;
    b.nextMovementRollPenalty = 1;
    grantEquipment(state, a, "frayedBracers");
    grantEquipment(state, a, "blackSunShard");
    grantScroll(state, b, "guard");
    grantScroll(state, b, "lightStrike");
    const inputs: SequenceInput[] = [[use, "scrollTargetChoice"], [target(a.id), "scrollTargetChoice", false],
      [target(b.id), "turnComplete"]];
    if (kind === "tripwire" || kind === "caltrop") {
      b.position = 19;
      if (kind === "caltrop") b.forcedMovementRoll = 4;
      inputs.push([end, "awaitingRoll"], [roll, "turnComplete"]);
    }
    const trace = hostSequence(kind + " / target, resume and equipment HP floor", state, inputs);
    assert.equal(trace.steps[0].expected.state.players[a.id].hp, 1);
    const choice = trace.steps[0].expected.state.phase;
    assert.ok(choice.kind === "scrollTargetChoice");
    assert.deepEqual(choice.choice.candidateIds, kind === "plunder" ? [b.id] : state.turnOrder.slice(1));
    cases.push(trace);
  }
  return cases;
}

function discardCases() {
  const { state, a, b, use } = prepare("disarm");
  const empty = sequence("disarm / no eligible hand", state, [[use, "awaitingRoll", false]]);
  const withHand = cloneGameState(state);
  grantEquipment(withHand, withHand.players[a.id], "blackSunShard");
  grantScroll(withHand, withHand.players[b.id], "might");
  const id = withHand.players[b.id].scrolls[0].instanceId;
  const pick = hostSequence("disarm / only opponent still chooses / defender discards", withHand, [
    [use, "scrollTargetChoice"], [target(b.id), "scrollDiscardChoice"], [discard("absent"), "scrollDiscardChoice", false],
    [discard(id), "awaitingRoll"],
  ]);
  const gone = cloneGameState(pick.steps[0].expected.state);
  gone.players[b.id].scrolls = [];
  const lostCard = cloneGameState(pick.steps[1].expected.state);
  lostCard.players[b.id].scrolls = [];
  return [empty, pick, sequence("disarm / target hand emptied", gone, [[target(b.id), "awaitingRoll"]]),
    sequence("disarm / selected instance no longer owned", lostCard, [[discard(id), "scrollDiscardChoice", false]])];
}

function movementTargetCases() {
  const swap = prepare("bodySwap", 4);
  swap.a.position = 3; swap.b.position = 20; swap.a.hp = 3;
  const [, , third, fourth] = swap.state.turnOrder;
  swap.state.players[third].position = 20;
  swap.state.players[fourth].position = swap.state.map.regions[1].entryIndex;
  const swapped = hostSequence("bodySwap / locked region / only caster resolves occupied spring", swap.state, [
    [swap.use, "scrollTargetChoice"], [target(fourth), "scrollTargetChoice", false],
    [target(swap.b.id), "encounterDecision"],
    [{ type: "chooseEncounterIntent", side: "a", intent: "greet" }, "encounterDecision"],
    [{ type: "chooseEncounterIntent", side: "b", intent: "greet" }, "turnComplete"],
  ]);
  const duel = prepare("duelContract", 4);
  duel.a.position = 8; duel.a.baseAttack = 40; duel.b.hp = 1;
  duel.state.rngSeed = 1;
  duel.state.unavailablePlayerIds = duel.state.turnOrder.slice(2);
  const fought = hostSequence("duelContract / only available opponent / penalty ends turn on elite", duel.state, [
    [duel.use, "scrollTargetChoice"], [target(duel.state.unavailablePlayerIds[0]), "scrollTargetChoice", false],
    [target(duel.b.id), "battle"], [pass("b"), "battle"], [pass("a"), "pvpPenalty"],
    [{ type: "choosePvpPenalty", choice: "gold" }, "turnComplete"],
  ]);
  const cases = [swapped, fought];
  const invalid = [];
  for (const { state, a, use } of [swap, duel]) {
    const after = cloneGameState(state);
    after.phase = { kind: "turnComplete" };
    invalid.push(sequence(a.scrolls[0].kind + " / move already spent", after, [[use, "turnComplete", false]]));
    const none = cloneGameState(state);
    for (const id of none.turnOrder.slice(1)) none.players[id].position = none.map.regions[1].entryIndex;
    none.unavailablePlayerIds = none.turnOrder.slice(1);
    invalid.push(sequence(a.scrolls[0].kind + " / zero eligible targets", none, [[use, "awaitingRoll", false]]));
  }
  return [...cases, ...invalid];
}

export function mapScrollCases() {
  return [...walking(), ...teleports(), ...healing(), ...interference(), ...emptyTargets(), ...discardCases(), ...movementTargetCases()];
}
