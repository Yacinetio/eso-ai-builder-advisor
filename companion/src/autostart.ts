import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { spawn } from "node:child_process";

/** Where the start-at-login entry lives and what it contains, per operating system. */
export interface AutostartEntry {
  file: string;
  content: string;
}

export interface AutostartTarget {
  platform: NodeJS.Platform;
  home: string;
  /** Windows roaming profile folder (%APPDATA%). */
  appData?: string;
  /** The node executable and the compiled cli.js that `aiba watch` runs from. */
  nodePath: string;
  cliPath: string;
  /** Extra options kept from the install command, e.g. ["--eso-dir", "D:\\ESO\\live"]. */
  args?: string[];
}

const LABEL = "com.aibuildadvisor.companion";

const xml = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

function assertSafe(value: string): void {
  if (/["\r\n\0]/.test(value)) throw new Error(`Unsupported character in path: ${value}`);
}

/** The login entry for this platform, or null when the platform has no supported mechanism. */
export function autostartEntry(target: AutostartTarget): AutostartEntry | null {
  const command = [target.nodePath, target.cliPath, "watch", "--background", ...(target.args ?? [])];
  command.forEach(assertSafe);

  if (target.platform === "win32") {
    const appData = target.appData ?? path.join(target.home, "AppData", "Roaming");
    const quoted = command.map((part) => `""${part}""`).join(" ");
    // A .vbs in the Startup folder needs no admin rights and, with window style 0, shows no console window.
    return {
      file: path.join(appData, "Microsoft", "Windows", "Start Menu", "Programs", "Startup", "AI Build Advisor.vbs"),
      content: `' Starts the AI Build Advisor companion when you log in. Remove it with: aiba autostart off\r\nCreateObject("WScript.Shell").Run "${quoted}", 0, False\r\n`,
    };
  }
  if (target.platform === "darwin") {
    const items = command.map((part) => `    <string>${xml(part)}</string>`).join("\n");
    return {
      file: path.join(target.home, "Library", "LaunchAgents", `${LABEL}.plist`),
      content:
        `<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n` +
        `<plist version="1.0">\n<dict>\n  <key>Label</key>\n  <string>${LABEL}</string>\n  <key>ProgramArguments</key>\n  <array>\n${items}\n  </array>\n` +
        `  <key>RunAtLoad</key>\n  <true/>\n</dict>\n</plist>\n`,
    };
  }
  if (target.platform === "linux") {
    const exec = command.map((part) => (/\s/.test(part) ? `"${part}"` : part)).join(" ");
    return {
      file: path.join(target.home, ".config", "autostart", "ai-build-advisor.desktop"),
      content: `[Desktop Entry]\nType=Application\nName=AI Build Advisor companion\nExec=${exec}\nTerminal=false\nX-GNOME-Autostart-enabled=true\n`,
    };
  }
  return null;
}

export function currentTarget(args: string[] = []): AutostartTarget {
  const appData = process.env.APPDATA;
  return {
    platform: process.platform,
    home: os.homedir(),
    ...(appData ? { appData } : {}),
    nodePath: process.execPath,
    cliPath: path.join(path.dirname(fileURLToPath(import.meta.url)), "cli.js"),
    args,
  };
}

export function enableAutostart(target: AutostartTarget): AutostartEntry | null {
  const entry = autostartEntry(target);
  if (!entry) return null;
  fs.mkdirSync(path.dirname(entry.file), { recursive: true });
  fs.writeFileSync(entry.file, entry.content, "utf8");
  return entry;
}

/** True when an entry was removed. */
export function disableAutostart(target: AutostartTarget): boolean {
  const entry = autostartEntry(target);
  if (!entry || !fs.existsSync(entry.file)) return false;
  fs.rmSync(entry.file);
  return true;
}

export function autostartEnabled(target: AutostartTarget): boolean {
  const entry = autostartEntry(target);
  return !!entry && fs.existsSync(entry.file);
}

/** Starts the companion now, detached from this terminal. It exits by itself when one is already running. */
export function startCompanionNow(target: AutostartTarget): void {
  spawn(target.nodePath, [target.cliPath, "watch", "--background", ...(target.args ?? [])], {
    detached: true,
    stdio: "ignore",
    windowsHide: true,
  }).unref();
}
