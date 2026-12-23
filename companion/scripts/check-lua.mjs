// Static checks for the ESO addon: Lua 5.1 syntax (ESO runs a Lua 5.1 derivative)
// and accidental global assignments.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import luaparse from "luaparse";

const here = path.dirname(fileURLToPath(import.meta.url));
const addonDir = path.resolve(here, "..", "..", "addon", "AIBuildAdvisor");
const ALLOWED_GLOBALS = new Set(["AIBuildAdvisor", "AIBuildAdvisor_Status", "AIBuildAdvisor_Response", "AIBuildAdvisor_Library", "AIBuildAdvisor_EsoHub", "SLASH_COMMANDS"]);

function luaFiles(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const full = path.join(dir, e.name);
    return e.isDirectory() ? luaFiles(full) : e.name.endsWith(".lua") ? [full] : [];
  });
}

let failures = 0;
for (const file of luaFiles(addonDir)) {
  const rel = path.relative(addonDir, file);
  let ast;
  try {
    ast = luaparse.parse(fs.readFileSync(file, "utf8"), { luaVersion: "5.1", scope: true, locations: true });
  } catch (err) {
    console.error(`${rel}: syntax error: ${err.message}`);
    failures++;
    continue;
  }
  const visit = (node) => {
    if (!node || typeof node !== "object") return;
    if (Array.isArray(node)) return node.forEach(visit);
    const targets = node.type === "AssignmentStatement" ? node.variables
      : node.type === "FunctionDeclaration" && !node.isLocal && node.identifier?.type === "Identifier" ? [node.identifier] : [];
    for (const t of targets) {
      if (t.type === "Identifier" && !t.isLocal && !ALLOWED_GLOBALS.has(t.name)) {
        console.error(`${rel}:${t.loc.start.line}: assignment to global '${t.name}'`);
        failures++;
      }
    }
    for (const value of Object.values(node)) if (value && typeof value === "object") visit(value);
  };
  visit(ast.body);
}

// Every file referenced by the manifest must exist (for every language the client may load).
const LANGUAGES = ["en", "de", "fr", "es", "ru", "zh", "ja"];
const manifest = fs.readFileSync(path.join(addonDir, "AIBuildAdvisor.txt"), "utf8");
for (const line of manifest.split(/\r?\n/).map((l) => l.trim())) {
  if (!line || line.startsWith("#")) continue;
  const files = line.includes("$(language)") ? LANGUAGES.map((l) => line.replace("$(language)", l)) : [line];
  for (const file of files) {
    if (!fs.existsSync(path.join(addonDir, file))) {
      console.error(`manifest: missing file ${file}`);
      failures++;
    }
  }
}

if (failures) {
  console.error(`\n${failures} problem(s) found.`);
  process.exit(1);
}
console.log("Lua checks passed.");
