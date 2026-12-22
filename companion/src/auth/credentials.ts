import fs from "node:fs";
import path from "node:path";
import { configDir } from "../config.js";

export interface Credentials {
  provider: "openrouter";
  apiKey: string;
  createdAt: string;
}

// NOTE: stored as plain JSON with user-only permissions for the CLI MVP.
// The desktop app (roadmap phase 3) moves this to the OS keychain / Electron safeStorage.
export function credentialsFile(dir = configDir()): string {
  return path.join(dir, "credentials.json");
}

export function loadCredentials(dir = configDir()): Credentials | null {
  const file = credentialsFile(dir);
  if (!fs.existsSync(file)) return null;
  try {
    const data = JSON.parse(fs.readFileSync(file, "utf8")) as Partial<Credentials>;
    return data.provider && data.apiKey ? (data as Credentials) : null;
  } catch {
    return null;
  }
}

export function saveCredentials(credentials: Credentials, dir = configDir()): void {
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(credentialsFile(dir), JSON.stringify(credentials, null, 2), { mode: 0o600 });
}

export function clearCredentials(dir = configDir()): boolean {
  const file = credentialsFile(dir);
  if (!fs.existsSync(file)) return false;
  fs.rmSync(file);
  return true;
}
