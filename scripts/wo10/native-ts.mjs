// Node 24 can strip the repository's TS syntax in process. Resolve the same
// extensionless local imports as tsx for the reference/test scripts.
import { registerHooks } from "node:module";
import { existsSync } from "node:fs";
import { extname } from "node:path";

registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier.startsWith(".") && !extname(specifier) && context.parentURL?.startsWith("file:")) {
      for (const suffix of [".ts", "/index.ts"]) {
        const url = new URL(specifier + suffix, context.parentURL);
        if (existsSync(url)) return nextResolve(url.href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});
