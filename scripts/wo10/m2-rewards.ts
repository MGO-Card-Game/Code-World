import assert from "node:assert/strict";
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
