import assert from "node:assert/strict";
import { equipmentCategory } from "../../src/game/content/equipment";
import { acceptDrawnBlessing } from "../../src/game/blessings";
import { startBattle } from "../../src/game/battle";
import { createInitialGame, gameReducer } from "../../src/game/engine";
import { grantEquipment } from "../../src/game/resources";
import type { GameAction, GameState } from "../../src/game/types";
import { snapshot } from "./trace";

type Phase = GameState["phase"]["kind"];
type Input = [GameAction, Phase, accepted?: boolean];

// The directed starts isolate reward paths outside the short policy prefixes.
function sequence(label: string, initial: GameState, inputs: Input[]) {
  let state = initial;
  const steps = inputs.map(([action, phase, accepted = true]) => {
    const next = gameReducer(state, action);
    assert.equal(next !== state, accepted, label + " " + action.type);
    assert.equal(next.phase.kind, phase, label + " " + action.type);
    state = next;
    return { action, accepted, expected: snapshot(state, state.turnOrder) };
  });
  return { label, initial, steps };
}

function equipFullSet(state: GameState) {
  const player = state.players[state.activePlayerId];
  for (const kind of ["windboundWraps", "charm", "charm", "sword", "wornIronArmor"] as const) {
    grantEquipment(state, player, kind);
  }
}

const winRound: GameAction = { type: "submitScrollChoice", side: "a" };

function fullSlotBattle(seed: number, enemy: "slime" | "razorbackAlpha") {
  const state = createInitialGame(seed);
  const player = state.players[state.activePlayerId];
  equipFullSet(state);
  player.blessings = [{ kind: "midasTouch", instanceId: "midas" }];
  player.baseAttack = 100;
  startBattle(state, "pve", player.id, enemy, undefined, undefined, { stageId: "foothill" });
  assert.ok(state.phase.kind === "battle");
  state.phase.battle.attacker = "a";
  return state;
}

export function rewardCases() {
  const ordinary = fullSlotBattle(70, "slime");
  const player = ordinary.players[ordinary.activePlayerId];
  const shoeId = player.equipment.find(item => item.kind === "windboundWraps")!.instanceId;
  const weaponId = player.equipment.find(item => item.kind === "sword")!.instanceId;
  const pending = gameReducer(ordinary, winRound);
  assert.ok(pending.phase.kind === "equipmentChoice" && pending.phase.choice.offered.kind === "windboundWraps");

  const direct = createInitialGame(108);
  equipFullSet(direct);
  const owner = direct.players[direct.activePlayerId];
  grantEquipment(direct, owner, "windboundWraps", { kind: "resolveTile", tileIndex: owner.position });

  const extra = createInitialGame(108);
  equipFullSet(extra);
  grantEquipment(extra, extra.players[extra.activePlayerId], "windboundWraps",
    { kind: "grantTreasureEquipment", remaining: 1, tier: "highQuality" });

  return [
    sequence("slime / replace windboundWraps / maxHp down then up", ordinary, [
      [winRound, "equipmentChoice"],
      [{ type: "chooseEquipment", replaceInstanceId: weaponId }, "equipmentChoice", false],
      [{ type: "chooseEquipment", replaceInstanceId: shoeId }, "pveReward"],
      [{ type: "acknowledgePveReward" }, "turnComplete"],
    ]),
    sequence("razorbackAlpha / decline and salvage with midasTouch", fullSlotBattle(1, "razorbackAlpha"), [
      [winRound, "equipmentChoice"], [{ type: "chooseEquipment" }, "pveReward"],
      [{ type: "acknowledgePveReward" }, "turnComplete"],
    ]),
    sequence("equipment / deferred camp tile", direct, [[{ type: "chooseEquipment" }, "turnComplete"]]),
    sequence("extra equipment / no notice", extra, [
      [{ type: "chooseEquipment" }, "equipmentChoice"], [{ type: "chooseEquipment" }, "turnComplete"],
    ]),
  ];
}

const roll: GameAction = { type: "rollMovement" };
const closeChest: GameAction = { type: "acknowledgeTreasureReward" };

function approachingTile(type: "treasure" | "blessing", cursor: number) {
  const state = createInitialGame(108);
  const tile = state.map.tiles.find(tile => tile.type === type)!;
  const player = state.players[state.activePlayerId];
  player.position = tile.id - 1;
  player.forcedMovementRoll = 1;
  state.rngSeed = cursor;
  return { state, tile, player };
}

function chestCases() {
  const outcomes = [
    [2027808484, "empty"], [2654435769, "gold"], [1013904242, "scroll"],
    [774553914, "equipment"], [3668340011, "gold+scroll"], [387276957, "gold+equipment"],
  ] as const;
  const cases = outcomes.map(([cursor, outcome]) => {
    const { state, tile, player } = approachingTile("treasure", cursor);
    const next = gameReducer(state, roll);
    assert.ok(next.phase.kind === "treasureReward");
    const { empty, rewards } = next.phase.notice;
    assert.equal(empty ? "empty" : rewards.map(r => r.resourceType).join("+"), outcome);
    assert.equal(next.players[player.id].stageProgress[tile.region].openedTreasureTileIds.includes(tile.id), !empty);
    return sequence("treasure / " + outcome, state, [[roll, "treasureReward"], [closeChest, "turnComplete"]]);
  });
  // The same cursor produces different scrolls in the two tiers.
  const repeat = approachingTile("treasure", 1013904242);
  repeat.player.stageProgress[repeat.tile.region].openedTreasureTileIds.push(repeat.tile.id);
  const first = gameReducer(approachingTile("treasure", 1013904242).state, roll);
  const again = gameReducer(repeat.state, roll);
  assert.ok(first.phase.kind === "treasureReward" && again.phase.kind === "treasureReward");
  assert.notEqual(first.phase.notice.rewards[0].name, again.phase.notice.rewards[0].name);
  cases.push(sequence("treasure / repeated standard scroll", repeat.state, [[roll, "treasureReward"]]));

  for (const cursor of [774553914, 3668340011]) {
    const { state, player } = approachingTile("treasure", cursor);
    equipFullSet(state);
    acceptDrawnBlessing(state, player, { kind: "treasureHunter", instanceId: "hunter" });
    const pending = gameReducer(state, roll);
    assert.ok(pending.phase.kind === "equipmentChoice");
    const { offered, resume } = pending.phase.choice;
    const replace = player.equipment.find(item => equipmentCategory(item.kind) === equipmentCategory(offered.kind))!;
    const twoChoices = cursor === 774553914;
    assert.equal(resume.kind, twoChoices ? "continueTreasureReward" : "showTreasureReward");
    const inputs: Input[] = [[roll, "equipmentChoice"], [
      { type: "chooseEquipment", replaceInstanceId: replace.instanceId }, twoChoices ? "equipmentChoice" : "treasureReward",
    ]];
    if (twoChoices) inputs.push([{ type: "chooseEquipment" }, "treasureReward"]);
    inputs.push([closeChest, "turnComplete"]);
    cases.push(sequence(twoChoices ? "treasureHunter / two full slots" : "treasureHunter / hidden combo scroll in resume", state, inputs));
  }
  return cases;
}

export function tileRewardCases() {
  const free = approachingTile("blessing", 2654435769);
  const next = gameReducer(free.state, roll);
  assert.ok(next.phase.kind === "blessingReward" && next.phase.notice.blessing.kind === "ancientTreeHeart");
  const full = approachingTile("blessing", 2654435769);
  acceptDrawnBlessing(full.state, full.player, { kind: "ancientTreeHeart", instanceId: "tree" });
  const cases = [
    ...chestCases(),
    sequence("ancientTreeHeart / gain +10 hp", free.state, [[roll, "blessingReward"], [{ type: "acknowledgeBlessingReward" }, "turnComplete"]]),
    sequence("ancientTreeHeart / invalid id then replace oldest", full.state, [
      [roll, "blessingChoice"], [{ type: "chooseBlessing", replace: true, replaceInstanceId: "missing" }, "blessingChoice", false],
      [{ type: "chooseBlessing", replace: true }, "turnComplete"],
    ]),
    sequence("ancientTreeHeart / retain", full.state, [[roll, "blessingChoice"], [{ type: "chooseBlessing", replace: false }, "turnComplete"]]),
  ];
  for (const option of ["attack", "defense", "maxHp"] as const) {
    const state = createInitialGame(108);
    state.phase = { kind: "statGrowthChoice", choice: { playerId: state.activePlayerId, stageId: "mountainside" } };
    cases.push(sequence("growth / " + option, state, [[{ type: "chooseStatGrowth", option }, "turnComplete"]]));
  }
  return cases;
}

const openGate: GameAction = { type: "openBossGate" };
const buyKey: GameAction = { type: "buyBossKey" };
const challenge: GameAction = { type: "chooseBossChallenge", challenge: true };
const decline: GameAction = { type: "chooseBossChallenge", challenge: false };

function atGate(stage: number, full: boolean) {
  const state = createInitialGame(108);
  const player = state.players[state.activePlayerId];
  const region = state.map.regions[stage];
  for (const previous of state.map.regions.slice(0, stage)) player.stageProgress[previous.id].bossDefeated = true;
  if (full) equipFullSet(state);
  player.position = region.gateIndex;
  player.stageProgress[region.id].laps = 4;
  player.gold = 300;
  player.hp = 12;
  player.baseAttack = 100;
  player.baseDefense = 100;
  return { state, player, region };
}

function bossVictory(stage: number, full: boolean) {
  const { state, player, region } = atGate(stage, full);
  const inputs: Input[] = [[openGate, "bossGateChoice"], [challenge, "bossGateChoice", false],
    [buyKey, "bossGateChoice"], [buyKey, "bossGateChoice", false], [challenge, "battle"]];
  let next = state;
  for (const [action] of inputs) next = gameReducer(next, action);
  for (let round = 0; next.phase.kind === "battle" && round < 3; round++) {
    next = gameReducer(next, winRound);
    inputs.push([winRound, next.phase.kind]);
  }
  assert.ok(next.players[player.id].stageProgress[region.id].bossDefeated);
  if (stage === 2) {
    assert.ok(next.phase.kind === "gameOver" && next.phase.winnerId === player.id);
    inputs.push([{ type: "restart", seed: 108 }, "awaitingRoll"], [roll, "battle"]);
  } else {
    const camp = state.map.regions[stage + 1];
    const winner = next.players[player.id];
    assert.equal(winner.position, camp.entryIndex);
    assert.equal(winner.hp, winner.maxHp);
    if (full) {
      assert.ok(next.phase.kind === "equipmentChoice" && next.phase.choice.resume.kind === "showPveReward");
      const offered = next.phase.choice.offered;
      const replace = player.equipment.find(item => equipmentCategory(item.kind) === equipmentCategory(offered.kind))!;
      const action: GameAction = { type: "chooseEquipment", replaceInstanceId: replace.instanceId };
      inputs.push([action, "pveReward"]);
      next = gameReducer(next, action);
    }
    assert.ok(next.phase.kind === "pveReward" && next.phase.notice.statGrowth);
    assert.deepEqual(next.phase.notice.rewards.map(item => item.resourceType), ["gold", "scroll", "equipment"]);
    inputs.push([{ type: "acknowledgePveReward" }, "statGrowthChoice"],
      [{ type: "chooseStatGrowth", option: stage === 0 ? "maxHp" : "attack" }, "turnComplete"]);
  }
  return sequence(region.bossEnemyId + (full ? " / full slots" : " / free slot"), state, inputs);
}

export function bossCases() {
  const locked = atGate(0, false);
  locked.player.stageProgress.foothill.laps = 1;
  const poor = atGate(0, false);
  poor.player.gold = 99;
  const arrival = atGate(0, false);
  arrival.player.position = arrival.region.endIndex;
  arrival.player.stageProgress.foothill.laps = 1;
  arrival.player.forcedMovementRoll = 2;
  return [
    sequence("gate / insufficient progress", locked.state, [[openGate, "awaitingRoll", false]]),
    sequence("gate / insufficient gold and standing decline", poor.state, [
      [openGate, "bossGateChoice"], [buyKey, "bossGateChoice", false], [decline, "awaitingRoll"],
    ]),
    sequence("gate / intercepted arrival and decline", arrival.state, [[roll, "bossGateChoice"], [decline, "turnComplete"]]),
    bossVictory(0, true), bossVictory(1, true), bossVictory(0, false), bossVictory(2, true),
  ];
}
