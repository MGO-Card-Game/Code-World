import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { parseSync } from "rolldown/utils";

interface Ast { type: string; [key: string]: unknown }
type Scalar = number | string;
export interface Handler { source: string; parameters: Record<string, number> }

const gameRoot = new URL("../../src/game/", import.meta.url);
const modules = new Map<string, Ast>();

function isNode(value: unknown): value is Ast {
  return !!value && typeof value === "object" && typeof (value as Ast).type === "string";
}

function walk(value: unknown, visit: (node: Ast) => void) {
  if (Array.isArray(value)) {
    value.forEach(child => walk(child, visit));
  } else if (isNode(value)) {
    visit(value);
    for (const child of Object.values(value)) walk(child, visit);
  }
}

function parse(file: string, source: string) {
  const result = parseSync(file, source);
  assert.equal(result.errors.length, 0, "cannot parse " + file);
  return result.program as unknown as Ast;
}

function moduleAst(file: string) {
  if (!modules.has(file)) {
    modules.set(file, parse(file, readFileSync(new URL(file, gameRoot), "utf8")));
  }
  return modules.get(file)!;
}

const syntaxOnly = new Set(["start", "end", "raw", "typeAnnotation", "typeParameters", "parenthesized"]);
function match(pattern: unknown, actual: unknown, bindings: Record<string, Scalar>): boolean {
  if (Array.isArray(pattern)) {
    return Array.isArray(actual) && pattern.length === actual.length &&
      pattern.every((element, i) => match(element, actual[i], bindings));
  }
  if (!isNode(pattern)) return pattern === actual;
  if (!isNode(actual)) return false;
  if (pattern.type === "Identifier" && String(pattern.name).startsWith("$")) {
    const value = actual.type === "Identifier" ? actual.name : actual.type === "Literal" ? actual.value : undefined;
    if (typeof value !== "string" && typeof value !== "number") return false;
    bindings[String(pattern.name).slice(1)] = value;
    return true;
  }
  return Object.entries(pattern).every(([key, child]) => syntaxOnly.has(key) || match(child, actual[key], bindings));
}

// Only the named function and operand shape are stable. Missing or ambiguous
// sites fail generation instead of keeping the old tuning after a TS change.
export function parameters(file: string, name: string, expression: string): Record<string, Scalar> {
  const statement = (parse("pattern.ts", expression + ";").body as Ast[])[0];
  const pattern = statement.type === "ExpressionStatement" ? statement.expression : statement;
  const matches: Record<string, Scalar>[] = [];
  walk(moduleAst(file), fn => {
    if (fn.type !== "FunctionDeclaration" || (fn.id as Ast)?.name !== name) return;
    walk(fn.body, candidate => {
      const bindings: Record<string, Scalar> = {};
      if (match(pattern, candidate, bindings)) matches.push(bindings);
    });
  });
  assert.equal(matches.length, 1, `${file}#${name}: expected one match for ${expression}, got ${matches.length}`);
  return matches[0];
}

function propertyName(property: Ast) {
  const key = property.key as Ast;
  return String(key.name ?? key.value);
}

export function defaultNumber(file: string, name: string, parameter: string): number {
  const values: number[] = [];
  walk(moduleAst(file), fn => {
    if (fn.type !== "FunctionDeclaration" || (fn.id as Ast)?.name !== name) return;
    for (const argument of fn.params as Ast[]) {
      if (argument.type !== "AssignmentPattern" || (argument.left as Ast).name !== parameter) continue;
      const literal = argument.right as Ast;
      assert.ok(literal.type === "Literal" && typeof literal.value === "number");
      values.push(literal.value);
    }
  });
  assert.equal(values.length, 1, "missing or ambiguous default for " + name + "." + parameter);
  return values[0];
}

function moduleConstants(module: Ast) {
  const constants = new Map<string, number>();
  for (const statement of module.body as Ast[]) {
    const declaration = statement.type === "ExportNamedDeclaration" ? statement.declaration as Ast : statement;
    if (declaration?.type !== "VariableDeclaration") continue;
    for (const item of declaration.declarations as Ast[]) {
      const init = item.init as Ast;
      if (init?.type === "Literal" && typeof init.value === "number") {
        constants.set(String((item.id as Ast).name), init.value);
      }
    }
  }
  return constants;
}

// Use relative operand paths so offsets, comments and formatting never enter
// the asset. Named module constants (e.g. accessory memo flags) keep their names.
function callbackParameters(body: unknown, constants: Map<string, number>) {
  const values: Record<string, number> = {};
  function visit(value: unknown, path: string) {
    if (Array.isArray(value)) {
      value.forEach((child, i) => visit(child, path + "[" + i + "]"));
      return;
    }
    if (!isNode(value)) return;
    if (value.type === "Literal" && typeof value.value === "number") values[path] = value.value;
    if (value.type === "Identifier" && constants.has(String(value.name))) {
      values[String(value.name)] = constants.get(String(value.name))!;
    }
    for (const [key, child] of Object.entries(value)) visit(child, path + "." + key);
  }
  visit(body, "body");
  return values;
}

export function handlerSources(group: string, ids: string[], sourceGroup = group) {
  const sources = new Map<string, Handler>();
  const directory = "content/" + sourceGroup + "/";
  for (const file of readdirSync(new URL(directory, gameRoot)).filter(name => name.endsWith(".ts"))) {
    const module = moduleAst(directory + file);
    const constants = moduleConstants(module);
    function entry(node: Ast, path: string) {
      switch (node.type) {
        case "ObjectExpression":
          for (const property of node.properties as Ast[]) {
            if (property.type === "Property") entry(property.value as Ast, path + "." + propertyName(property));
          }
          break;
        case "ArrayExpression":
          (node.elements as Ast[]).forEach((child, i) => entry(child, path + "." + i));
          break;
        case "ArrowFunctionExpression":
        case "FunctionExpression":
          assert.ok(!sources.has(path), "ambiguous callback " + path);
          sources.set(path, { source: directory + file + "#" + path, parameters: callbackParameters(node.body, constants) });
          break;
        case "Identifier":
          sources.set(path, { source: directory + file + "#" + node.name, parameters: {} });
          break;
      }
    }
    walk(module, node => {
      if (node.type !== "Property" || !ids.includes(propertyName(node))) return;
      const definition = node.value as Ast;
      if (definition.type === "ObjectExpression") entry(definition, group + "." + propertyName(node));
    });
  }
  return sources;
}
