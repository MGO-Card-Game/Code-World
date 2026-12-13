import { describe, expect, it } from "vitest";
import { createInitialGame, gameReducer, PLAYER_IDS } from "../../engine";
import { SCROLLS, drawableScrollKinds } from "../../content/scrolls";
import { viewFor } from "../../multiplayer";
import { TURN_DRAW } from "../../state";
import type { GameState } from "../../types";

function finishTurn(state: GameState) {
  return gameReducer({ ...state, phase: { kind: "turnComplete" } }, { type: "endTurn" });
}

describe("回合抽牌", () => {
  it.each([2, 3, 4])("%i 人按各自行动次数发牌，重开清除记录", (count) => {
    let game = createInitialGame(108, {}, PLAYER_IDS.slice(0, count));
    const { rngSeed, turnOrder } = game;
    for (let turn = 0; turn < count * 3; turn++) {
      const player = game.players[turnOrder[turn % count]];
      expect(game.activePlayerId).toBe(player.id);
      expect(player.scrolls).toHaveLength(5 + Math.floor(turn / count));
      const grants = game.lastEvents.filter(event => event.type === "scrollGranted");
      expect(grants).toHaveLength(turn < count ? 0 : 1);
      if (turn >= count) {
        expect(grants[0]).toMatchObject({ playerId: player.id, ...player.scrolls.at(-1) });
        const other = turnOrder.find(id => id !== player.id)!;
        const view = viewFor(game, other);
        expect(view.lastEvents.find(e => e.type === "scrollGranted")).not.toHaveProperty("kind");
        expect(view.players[player.id].scrolls.at(-1)).toMatchObject({ hidden: true });
      }
      expect(game.rngSeed).toBe(rngSeed);
      game = finishTurn(game);
      expect(gameReducer(game, { type: "endTurn" })).toBe(game);
    }
    const fresh = gameReducer(game, { type: "restart", seed: 108 });
    expect(fresh.players).toEqual(createInitialGame(108, {}, PLAYER_IDS.slice(0, count)).players);
  });

  it("离线错过首轮的席位首次行动不补牌，跳过移动仍正常补牌", () => {
    let game = createInitialGame(9, {}, PLAYER_IDS.slice(0, 3));
    const [first, absent, third] = game.turnOrder;
    game.unavailablePlayerIds = [absent];
    game = finishTurn(game);
    expect(game.activePlayerId).toBe(third);
    game.players[first].skipNextMovement = { reason: "沼泽" };
    game = finishTurn(game);
    expect(game.phase.kind).toBe("turnComplete");
    expect(game.players[first].scrolls).toHaveLength(6);
    game.unavailablePlayerIds = [];
    game = finishTurn(game);
    expect(game.activePlayerId).toBe(absent);
    expect(game.players[absent].scrolls).toHaveLength(5);
    expect(finishTurn(finishTurn(finishTurn(game))).players[absent].scrolls).toHaveLength(6);
  });

  it("只取新行动者所在层的常规卷轴，峰顶可以抽到 PR", () => {
    expect(TURN_DRAW).toEqual({
      foothill: { N: 75, R: 25, SR: 0, PR: 0 },
      mountainside: { N: 60, R: 35, SR: 5, PR: 0 },
      summit: { N: 45, R: 44, SR: 10, PR: 1 },
    });
    const pool = drawableScrollKinds();
    for (const [seed, layer, rarity] of [[3, 0, "R"], [22, 1, "SR"], [92, 2, "PR"]] as const) {
      const game = finishTurn(createInitialGame(seed));
      const owner = game.players[game.startingPlayerId];
      owner.position = game.map.regions[layer].entryIndex;
      const card = finishTurn(game).players[owner.id].scrolls.at(-1)!;
      expect(pool).toContain(card.kind);
      expect(SCROLLS[card.kind].rarity).toBe(rarity);
      expect(finishTurn(game).players[owner.id].scrolls.at(-1)).toEqual(card);
    }
  });
});
