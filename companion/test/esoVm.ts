import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import fengari from "fengari";

const { lua, lauxlib, lualib, to_luastring } = fengari;

const here = path.dirname(fileURLToPath(import.meta.url));
export const PROJECT_ROOT = path.resolve(here, "..", "..", "..");
export const ADDON_SOURCE = path.join(PROJECT_ROOT, "addon", "AIBuildAdvisor");
const MOCK = path.join(PROJECT_ROOT, "companion", "test", "esoMock", "eso_mock.lua");

/** A Lua VM preloaded with the strict ESO API mock. */
export class EsoVm {
  private readonly L = lauxlib.luaL_newstate();

  constructor() {
    lualib.luaL_openlibs(this.L);
    this.runFile(MOCK);
  }

  run(code: string, chunkName = "chunk"): string | undefined {
    const L = this.L;
    const top = lua.lua_gettop(L);
    try {
      if (lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring(`@${chunkName}`)) !== lua.LUA_OK) {
        throw new Error(lua.lua_tojsstring(L, -1));
      }
      if (lua.lua_pcall(L, 0, 1, 0) !== lua.LUA_OK) {
        throw new Error(lua.lua_tojsstring(L, -1));
      }
      return lua.lua_isstring(L, -1) ? lua.lua_tojsstring(L, -1) : undefined;
    } finally {
      lua.lua_settop(L, top);
    }
  }

  runFile(file: string): void {
    this.run(fs.readFileSync(file, "utf8"), path.basename(file));
  }

  eval(expression: string): string | undefined {
    return this.run(`return ${expression}`);
  }

  json<T = unknown>(expression: string): T {
    return JSON.parse(this.run(`return __json(${expression})`) ?? "null") as T;
  }

  /** Loads the addon files in manifest order (like the game client does). The large eso-hub bundle is skipped unless asked for. */
  loadAddon(addonDir = ADDON_SOURCE, language = "en", withBundled = false): void {
    const manifest = fs.readFileSync(path.join(addonDir, "AIBuildAdvisor.txt"), "utf8");
    for (const raw of manifest.split(/\r?\n/)) {
      const line = raw.trim();
      if (!line || line.startsWith("#")) continue;
      if (line.startsWith("Bundled/") && !withBundled) continue;
      if (line.endsWith(".lua")) {
        // $(language) is expanded by the client; the file may not exist for every language.
        const file = path.join(addonDir, ...line.replace("$(language)", language).split("/"));
        if (fs.existsSync(file)) this.runFile(file);
        else if (!line.includes("$(language)")) throw new Error(`missing addon file ${line}`);
      }
    }
  }

  /** Fires the load + activation events, like logging in. */
  start(): void {
    this.run('__fire(EVENT_ADD_ON_LOADED, "AIBuildAdvisor")\n__fire(EVENT_PLAYER_ACTIVATED)');
  }

  windowText(): string {
    return [this.eval("__visibleTexts(__controls.AIBA_Window)"), this.eval("__visibleTexts(__controls.AIBA_Modal)")]
      .filter((text) => text)
      .join("\n");
  }

  click(text: string): void {
    this.run(`__click(${JSON.stringify(text)})`);
  }

  hover(text: string): void {
    this.run(`__hover(${JSON.stringify(text)})`);
  }

  open(page: string): string {
    this.run(`AIBuildAdvisor.UI.Open(${JSON.stringify(page)})`);
    return this.windowText();
  }
}
