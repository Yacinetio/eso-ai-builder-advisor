import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { autostartEnabled, autostartEntry, disableAutostart, enableAutostart, type AutostartTarget } from "../src/autostart.js";

const base = (platform: NodeJS.Platform, home: string): AutostartTarget => ({
  platform,
  home,
  appData: path.join(home, "Roaming"),
  nodePath: "C:\\Program Files\\nodejs\\node.exe",
  cliPath: "D:\\aiba\\companion\\dist\\src\\cli.js",
  args: ["--port", "5000"],
});

test("Windows login entry is a hidden script in the Startup folder", () => {
  const entry = autostartEntry(base("win32", "C:\\Users\\me"))!;
  assert.ok(entry.file.endsWith(path.join("Start Menu", "Programs", "Startup", "AI Build Advisor.vbs")));
  assert.ok(entry.content.includes('Run """C:\\Program Files\\nodejs\\node.exe"" ""D:\\aiba\\companion\\dist\\src\\cli.js"" ""watch"" ""--background"" ""--port"" ""5000""", 0, False'));
});

test("macOS and Linux login entries run watch in the background", () => {
  const mac = autostartEntry(base("darwin", "/Users/me"))!;
  assert.ok(mac.file.endsWith("com.aibuildadvisor.companion.plist"));
  assert.match(mac.content, /<string>--background<\/string>/);
  assert.match(mac.content, /RunAtLoad/);
  const linux = autostartEntry({ ...base("linux", "/home/me"), nodePath: "/usr/bin/node", cliPath: "/opt/my aiba/cli.js" })!;
  assert.ok(linux.file.endsWith("ai-build-advisor.desktop"));
  assert.match(linux.content, /Exec=\/usr\/bin\/node "\/opt\/my aiba\/cli.js" watch --background --port 5000/);
  assert.equal(autostartEntry(base("freebsd", "/home/me")), null);
});

test("paths that could break out of the command are refused", () => {
  assert.throws(() => autostartEntry({ ...base("win32", "C:\\u"), cliPath: 'C:\\a"b\\cli.js' }));
});

test("autostart can be turned on, detected and off again", () => {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), "aiba-autostart-"));
  try {
    const target = base("win32", home);
    assert.equal(autostartEnabled(target), false);
    assert.equal(disableAutostart(target), false);
    const entry = enableAutostart(target)!;
    assert.ok(fs.existsSync(entry.file));
    assert.equal(autostartEnabled(target), true);
    assert.equal(disableAutostart(target), true);
    assert.equal(autostartEnabled(target), false);
    assert.equal(enableAutostart(base("freebsd", home)), null);
  } finally {
    fs.rmSync(home, { recursive: true, force: true });
  }
});
