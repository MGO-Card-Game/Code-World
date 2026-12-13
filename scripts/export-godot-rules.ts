import assert from "node:assert/strict";
import { readFileSync, existsSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { createInitialGame, DEAL_SEEDS, OPENING_HAND, PLAYER_IDS, TURN_DRAW } from "../src/game/state";
import { MAP_COLUMNS, MAP_REGION_SIZE, MAP_REGIONS, MAP_TILE_LIMITS, MAP_TILE_LABELS,
  MAP_EXPANSION_BATTLE_TILES, MAP_TUNNEL_PAIR_CHANCE } from "../src/game/map";
import { COMBAT_TILE_TYPES } from "../src/game/types";
import { CARD_RARITY_ORDER, DEFAULT_RARITY_TIER, REWARD_RARITY_TIERS } from "../src/game/content/rarity";
import { SCROLLS, drawableScrollKinds, scrollKeywords, scrollDefinition } from "../src/game/content/scrolls";
import { EQUIPMENT, EQUIPMENT_BY_CATEGORY, EQUIPMENT_SLOT_LIMITS } from "../src/game/content/equipment";
import { BLESSINGS } from "../src/game/content/blessings";
import { ELITE_AFFIXES, ELITE_BASE_MODIFIERS, ENEMIES, ROAMING_AFFIX_CHANCE, regionPool } from "../src/game/content/enemies";
import { MAP_EVENTS, mapEventPool } from "../src/game/content/events";
import { MAX_ATTACKS_PER_ROUND } from "../src/game/battleRound";
import { GOLD_SCALE, ECONOMY } from "../src/game/economy";
import { EQUIPMENT_CATEGORIES, SHOP_PRICES } from "../src/game/shop";
import { CASINO_PRICES, CASINO_OUTCOME_WEIGHTS } from "../src/game/casino";
import { TREASURE_OUTCOME_WEIGHTS } from "../src/game/treasure";
import { STAT_GROWTH, STAT_GROWTH_OPTIONS } from "../src/game/growth";
import { enemyDiceCountBonus, enemyDieSidesBonus } from "../src/game/selectors";
import { parameters, defaultNumber, handlerSources, type Handler } from "./wo10/rule-source";

type Json = string | number | boolean | null | Json[] | { [key: string]: Json };

function projectTable<T, U>(table: Record<string, T>, project: (definition: T, id: string) => U) {
  return Object.fromEntries(Object.entries(table).map(([id, definition]) => [id, project(definition, id)]));
}

function content(group: string, table: Record<string, unknown>, handlers: Record<string, Handler>, sourceGroup = group) {
  const sources = handlerSources(group, Object.keys(table), sourceGroup);
  function project(value: unknown, path: string): Json {
    if (typeof value === "function") {
      const source = sources.get(path);
      assert.ok(source, "missing source of " + path);
      handlers[path] = source;
      return { handler: path };
    }
    if (Array.isArray(value)) return value.map((item, index) => project(item, path + "." + index));
    if (!value || typeof value !== "object") return value as Json;
    const fields = Object.entries(value).filter(([key, field]) => key !== "description" && field !== undefined);
    return Object.fromEntries(fields.map(([key, field]) => [key, project(field, path + "." + key)]));
  }
  return projectTable(table, (definition, id) => project(definition, group + "." + id));
}

function rewardSources() {
  const rarityIn = (expression: string) => parameters("battle.ts", "finishBattle", expression).tier;
  const sources = {
    ordinaryEquipment: rarityIn("grantRandomResourceReward(state, player, undefined, {rarityWeights: REWARD_RARITY_TIERS.$tier})"),
    eliteEquipment: rarityIn("pickEquipmentKind(() => nextRandom(state), {rarityWeights: REWARD_RARITY_TIERS.$tier})"),
    bossEquipment: rarityIn("pickEquipmentKind(() => nextRandom(state), {rarityWeights: REWARD_RARITY_TIERS.$tier, minRarity: region.bossEquipmentFloor})"),
    battleScroll: DEFAULT_RARITY_TIER,
    shop: DEFAULT_RARITY_TIER,
    casino: DEFAULT_RARITY_TIER,
    eventDefault: DEFAULT_RARITY_TIER,
    ...parameters("treasure.ts", "openTreasure", "firstHaul ? $firstTreasure : $repeatTreasure"),
  };
  for (const tier of Object.values(sources)) assert.ok(tier in REWARD_RARITY_TIERS, "unknown reward tier " + tier);
  return sources;
}

export function buildGodotRulesData() {
  const opening = createInitialGame(1, {}, PLAYER_IDS);
  // The template excludes both board position and the seed-specific opening draw.
  const { id, name, color, position, ...playerTemplate } = opening.players.player1;
  const baseDie = defaultNumber("state.ts", "rollDie", "sides");
  const handlers: Record<string, Handler> = {};
  const scrolls = projectTable(SCROLLS, (definition, id) => ({
    ...definition, keywords: scrollKeywords(scrollDefinition(id as keyof typeof SCROLLS)),
  }));
  const enemies = projectTable(ENEMIES, (definition, id) => {
    const kind = id as keyof typeof ENEMIES;
    return {
      ...definition,
      attackDice: 1 + enemyDiceCountBonus(kind, undefined, "attack"),
      defenseDice: 1 + enemyDiceCountBonus(kind, undefined, "defense"),
      attackSides: baseDie + enemyDieSidesBonus(kind, undefined, "attack"),
      defenseSides: baseDie + enemyDieSidesBonus(kind, undefined, "defense"),
    };
  });
  const regions = Object.fromEntries(MAP_REGIONS.map(({ id }) => [id, {
    roaming: regionPool("roaming", id), elite: regionPool("elite", id), events: mapEventPool(id),
  }]));
  const fixedLabels = Object.fromEntries(MAP_REGIONS.map(region => [region.id, {
    gate: opening.map.tiles[region.gateIndex].label,
    start: opening.map.tiles[region.entryIndex].label,
  }]));
  const jitter = parameters("shop.ts", "variableShopPrice", "roundGold(basePrice * ($priceMin + bounded * $priceSpan))");
  assert.ok(typeof jitter.priceMin === "number" && typeof jitter.priceSpan === "number");
  return {
    schemaVersion: 1,
    initial: {
      seats: PLAYER_IDS,
      defaults: projectTable(opening.players, player => ({ name: player.name, color: player.color })),
      player: { ...playerTemplate, scrolls: [] },
      openingHand: OPENING_HAND,
      turnDraw: TURN_DRAW,
      dealSeeds: DEAL_SEEDS,
    },
    limits: {
      baseDie, maxAttacksPerRound: MAX_ATTACKS_PER_ROUND,
      ...parameters("mapActions.ts", "rollMovement", 'Math.max($minimumDie, $movementDie + getDieSidesBonus(player, "movement"))'),
      ...parameters("resources.ts", "grantRandomResourceReward", "rollDie(state, $resourceDie) === $scrollFace"),
      ...parameters("battle.ts", "finishBattle", "Math.ceil(player.maxHp / $defeatDivisor)"),
      ...parameters("state.ts", "addHistory", "[entry, ...state.history].slice(0, $history)"),
      ...parameters("battle.ts", "applyBattleHpLoss", "battle.log.slice(0, $battleLog)"),
      ...parameters("tiles.ts", "resolveTile", "Math.min($springHealing, player.maxHp - player.hp)"),
      ...parameters("selectors.ts", "pvpHpTransferAmount", "Math.min($hpTransfer, winner.maxHp - winner.hp, loser.hp - 1)"),
    },
    map: {
      columns: MAP_COLUMNS, regionSize: MAP_REGION_SIZE, regions: MAP_REGIONS, labels: MAP_TILE_LABELS,
      fixedLabels, combatTypes: COMBAT_TILE_TYPES, expansionBattles: MAP_EXPANSION_BATTLE_TILES,
      tunnelChance: MAP_TUNNEL_PAIR_CHANCE,
      quotas: Object.entries(MAP_TILE_LIMITS).map(([type, limits]) => ({ type, ...limits })),
      ...parameters("map.ts", "generateMap", "const random = makeRandom(normalized ^ $layoutSalt)"),
      ...parameters("map.ts", "generateMap", "const tunnelRandom = makeRandom(normalized ^ $tunnelSalt)"),
      ...parameters("map.ts", "makeTypePool", "attempt < $shuffleAttempts"),
    },
    rarity: { order: CARD_RARITY_ORDER, defaultTier: DEFAULT_RARITY_TIER, tiers: REWARD_RARITY_TIERS, sources: rewardSources() },
    pools: {
      regions, affixChance: ROAMING_AFFIX_CHANCE, scrolls: drawableScrollKinds(),
      equipment: Object.keys(EQUIPMENT), equipmentByCategory: projectTable(EQUIPMENT_BY_CATEGORY, table => Object.keys(table)),
      blessings: Object.keys(BLESSINGS), affixes: Object.keys(ELITE_AFFIXES),
    },
    scrolls: content("scrolls", scrolls, handlers),
    equipment: content("equipment", EQUIPMENT, handlers),
    blessings: content("blessings", BLESSINGS, handlers),
    enemies: content("enemies", enemies, handlers),
    affixes: content("affixes", ELITE_AFFIXES, handlers, "enemies"),
    eliteBaseModifiers: ELITE_BASE_MODIFIERS,
    events: content("events", MAP_EVENTS, handlers),
    handlers,
    slots: EQUIPMENT_SLOT_LIMITS,
    economy: { goldScale: GOLD_SCALE, ...ECONOMY },
    growth: { options: STAT_GROWTH_OPTIONS, stats: STAT_GROWTH },
    treasure: { outcomes: TREASURE_OUTCOME_WEIGHTS },
    casino: { prices: CASINO_PRICES, outcomes: CASINO_OUTCOME_WEIGHTS },
    shop: { prices: SHOP_PRICES, categories: EQUIPMENT_CATEGORIES, priceMin: jitter.priceMin, priceSpan: jitter.priceSpan },
  };
}

export function serializeGodotRulesData() {
  return JSON.stringify(buildGodotRulesData(), (_key, value: unknown) => {
    if (typeof value === "function") throw new Error("Unbound rule handler");
    if (!value || typeof value !== "object" || Array.isArray(value)) return value;
    const record = value as Record<string, unknown>;
    return Object.fromEntries(Object.keys(record).sort().map(key => [key, record[key]]));
  }, 2) + "\n";
}

if (process.argv[1] && pathToFileURL(resolve(process.argv[1])).href === import.meta.url) {
  const file = new URL("../godot/data/rules_data.json", import.meta.url);
  const bytes = Buffer.from(serializeGodotRulesData());
  if (!existsSync(file) || !readFileSync(file).equals(bytes)) writeFileSync(file, bytes);
}
