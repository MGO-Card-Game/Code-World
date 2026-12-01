import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { buildGodotRulesData, serializeGodotRulesData } from "../../scripts/export-godot-rules";
import { buildGodotContentCatalog } from "../../scripts/export-godot-catalog";
import { CARD_RARITY_ORDER, REWARD_RARITY_TIERS } from "../../src/game/content/rarity";
import { drawableScrollKinds } from "../../src/game/content/scrolls";
import { roundGold } from "../../src/game/economy";
import { variableShopPrice } from "../../src/game/shop";

describe("Godot's independent rule data", () => {
  const rules = buildGodotRulesData();
  it("matches the checked-in bytes and leaves presentation on its original schema", () => {
    const bytes = readFileSync(new URL("../../godot/data/rules_data.json", import.meta.url));
    expect(bytes.equals(Buffer.from(serializeGodotRulesData(), "utf8"))).toBe(true);
    const presentation = buildGodotContentCatalog();
    expect(presentation).not.toHaveProperty("localRules");
    expect(presentation.equipment.sword).not.toHaveProperty("modifiers");
    expect(presentation.enemies.slime).not.toHaveProperty("initiative");
  });

  it("keeps rarity tiers, draw order and source-specific overrides", () => {
    expect(rules.rarity.tiers).toEqual(REWARD_RARITY_TIERS);
    expect(rules.rarity.order).toEqual(CARD_RARITY_ORDER);
    expect(rules.pools.scrolls).toEqual(drawableScrollKinds());
    expect(rules.rarity.sources).toMatchObject({ordinaryEquipment:"meager",eliteEquipment:"standard",
      bossEquipment:"premium",firstTreasure:"highQuality",repeatTreasure:"standard"});
    for (const rand of [0, 0.25, 0.5, 0.75, 0.99999]) {
      const price = 60 * (Number(rules.shop.priceMin) + Number(rules.shop.priceSpan) * rand);
      expect(roundGold(price)).toBe(variableShopPrice(60, rand));
    }
  });

  it("registers every serialized callback with its source and exports the dragon thresholds", () => {
    const references = new Set<string>();
    function visit(value: unknown) {
      if (!value || typeof value !== "object") return;
      if ("handler" in value) references.add(String(value.handler));
      Object.values(value).forEach(visit);
    }
    [rules.scrolls,rules.equipment,rules.enemies,rules.affixes,rules.events,rules.blessings].forEach(visit);
    expect([...references].sort()).toEqual(Object.keys(rules.handlers).sort());
    const dragon = rules.handlers["enemies.dragon.effects.beforeRoll"];
    expect(dragon.source).toContain("enemies/boss.ts");
    expect(Object.values(dragon.parameters)).toEqual(expect.arrayContaining([70,40]));
  });
});
