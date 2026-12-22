// Minimal Lua data-literal reader/writer for ESO SavedVariables and addon data files.
// Supports: `Name = value` assignments, tables, strings (short and long), numbers, booleans, nil, comments.

export type LuaValue = string | number | boolean | null | LuaValue[] | LuaTable;
export interface LuaTable {
  [key: string]: LuaValue;
}

const LUA_KEYWORDS = new Set([
  "and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto", "if", "in",
  "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while",
]);

const IDENTIFIER = /^[A-Za-z_][A-Za-z0-9_]*$/;
const NUMBER = /^-?(?:0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)/;

export class LuaParseError extends Error {
  constructor(message: string, readonly position: number) {
    super(`${message} at offset ${position}`);
  }
}

class Parser {
  private i = 0;

  constructor(private readonly s: string) {
    if (s.charCodeAt(0) === 0xfeff) this.i = 1;
  }

  parseAssignments(): Record<string, LuaValue> {
    const result: Record<string, LuaValue> = {};
    this.skip();
    while (this.i < this.s.length) {
      const name = this.readIdentifier();
      if (!name) throw new LuaParseError("Expected identifier", this.i);
      this.skip();
      this.expect("=");
      result[name] = this.parseValue();
      this.skip();
      if (this.s[this.i] === ";") this.i++;
      this.skip();
    }
    return result;
  }

  private skip(): void {
    for (;;) {
      const c = this.s[this.i];
      if (c === " " || c === "\t" || c === "\r" || c === "\n") {
        this.i++;
      } else if (c === "-" && this.s[this.i + 1] === "-") {
        this.i += 2;
        const level = this.longBracketLevel();
        if (level >= 0) {
          this.readLongBracket(level);
        } else {
          while (this.i < this.s.length && this.s[this.i] !== "\n") this.i++;
        }
      } else {
        return;
      }
    }
  }

  private expect(ch: string): void {
    if (this.s[this.i] !== ch) throw new LuaParseError(`Expected '${ch}'`, this.i);
    this.i++;
  }

  private readIdentifier(): string | null {
    const match = /^[A-Za-z_][A-Za-z0-9_]*/.exec(this.s.slice(this.i, this.i + 256));
    if (!match) return null;
    this.i += match[0].length;
    return match[0];
  }

  /** Returns level of a long bracket ([[ or [==[) starting at i, or -1. */
  private longBracketLevel(): number {
    if (this.s[this.i] !== "[") return -1;
    let j = this.i + 1;
    let level = 0;
    while (this.s[j] === "=") {
      level++;
      j++;
    }
    return this.s[j] === "[" ? level : -1;
  }

  private readLongBracket(level: number): string {
    const open = level + 2;
    const close = "]" + "=".repeat(level) + "]";
    const start = this.i + open;
    const end = this.s.indexOf(close, start);
    if (end < 0) throw new LuaParseError("Unterminated long bracket", this.i);
    this.i = end + close.length;
    let text = this.s.slice(start, end);
    if (text.startsWith("\r\n")) text = text.slice(2);
    else if (text.startsWith("\n")) text = text.slice(1);
    return text;
  }

  parseValue(): LuaValue {
    this.skip();
    const c = this.s[this.i];
    if (c === "{") return this.parseTable();
    if (c === '"' || c === "'") return this.parseString(c);
    if (c === "[") {
      const level = this.longBracketLevel();
      if (level >= 0) return this.readLongBracket(level);
    }
    const num = NUMBER.exec(this.s.slice(this.i, this.i + 64));
    if (num) {
      this.i += num[0].length;
      const raw = num[0];
      return /0[xX]/.test(raw) ? (raw.startsWith("-") ? -1 : 1) * parseInt(raw.replace("-", ""), 16) : Number(raw);
    }
    const word = this.readIdentifier();
    if (word === "true") return true;
    if (word === "false") return false;
    if (word === "nil") return null;
    throw new LuaParseError(`Unexpected token '${word ?? c ?? "EOF"}'`, this.i);
  }

  private parseString(quote: string): string {
    this.i++;
    let out = "";
    let bytes: number[] = [];
    const flush = () => {
      if (bytes.length) {
        out += Buffer.from(bytes).toString("utf8");
        bytes = [];
      }
    };
    for (;;) {
      if (this.i >= this.s.length) throw new LuaParseError("Unterminated string", this.i);
      const c = this.s[this.i++]!;
      if (c === quote) break;
      if (c !== "\\") {
        flush();
        out += c;
        continue;
      }
      const e = this.s[this.i++];
      const simple: Record<string, string> = {
        n: "\n", t: "\t", r: "\r", a: "\x07", b: "\b", f: "\f", v: "\v", "\\": "\\", '"': '"', "'": "'", "\n": "\n",
      };
      if (e !== undefined && e in simple) {
        flush();
        out += simple[e];
      } else if (e !== undefined && /[0-9]/.test(e)) {
        let digits = e;
        while (digits.length < 3 && /[0-9]/.test(this.s[this.i] ?? "")) digits += this.s[this.i++];
        bytes.push(Number(digits) & 0xff);
      } else if (e === "x") {
        bytes.push(parseInt(this.s.slice(this.i, this.i + 2), 16));
        this.i += 2;
      } else if (e === "z") {
        while (/\s/.test(this.s[this.i] ?? "")) this.i++;
      } else {
        throw new LuaParseError(`Invalid escape '\\${e}'`, this.i);
      }
    }
    flush();
    return out;
  }

  private parseTable(): LuaValue {
    this.expect("{");
    const entries: Array<[string | number, LuaValue]> = [];
    let positional = 0;
    for (;;) {
      this.skip();
      if (this.s[this.i] === "}") {
        this.i++;
        break;
      }
      let key: string | number;
      let value: LuaValue;
      if (this.s[this.i] === "[" && this.longBracketLevel() < 0) {
        this.i++;
        const k = this.parseValue();
        if (typeof k !== "string" && typeof k !== "number") throw new LuaParseError("Unsupported table key", this.i);
        key = k;
        this.skip();
        this.expect("]");
        this.skip();
        this.expect("=");
        value = this.parseValue();
      } else {
        const save = this.i;
        const ident = this.readIdentifier();
        this.skip();
        if (ident && !LUA_KEYWORDS.has(ident) && this.s[this.i] === "=" && this.s[this.i + 1] !== "=") {
          this.i++;
          key = ident;
          value = this.parseValue();
        } else {
          this.i = save;
          key = ++positional;
          value = this.parseValue();
        }
      }
      if (value !== null) entries.push([key, value]);
      this.skip();
      if (this.s[this.i] === "," || this.s[this.i] === ";") this.i++;
    }
    return toJs(entries);
  }
}

function toJs(entries: Array<[string | number, LuaValue]>): LuaValue {
  const isSequence =
    entries.length > 0 &&
    entries.every(([k]) => typeof k === "number") &&
    entries
      .map(([k]) => k as number)
      .sort((a, b) => a - b)
      .every((k, idx) => k === idx + 1);
  if (isSequence) {
    const arr: LuaValue[] = [];
    for (const [k, v] of entries) arr[(k as number) - 1] = v;
    return arr;
  }
  const obj: LuaTable = {};
  for (const [k, v] of entries) obj[String(k)] = v;
  return obj;
}

export function parseLuaAssignments(source: string): Record<string, LuaValue> {
  return new Parser(source).parseAssignments();
}

export function escapeLuaString(value: string): string {
  let out = '"';
  for (const ch of value) {
    const code = ch.codePointAt(0)!;
    if (ch === "\\") out += "\\\\";
    else if (ch === '"') out += '\\"';
    else if (ch === "\n") out += "\\n";
    else if (ch === "\r") out += "\\r";
    else if (ch === "\t") out += "\\t";
    else if (code < 0x20 || code === 0x7f) out += "\\" + String(code).padStart(3, "0");
    else out += ch;
  }
  return out + '"';
}

function formatKey(key: string): string {
  return IDENTIFIER.test(key) && !LUA_KEYWORDS.has(key) ? key : `[${escapeLuaString(key)}]`;
}

export function serializeLua(value: unknown, indent = 0): string {
  const pad = "    ".repeat(indent);
  const inner = "    ".repeat(indent + 1);
  if (value === null || value === undefined) return "nil";
  if (typeof value === "boolean") return value ? "true" : "false";
  if (typeof value === "number") {
    if (!Number.isFinite(value)) return "0";
    return String(value);
  }
  if (typeof value === "string") return escapeLuaString(value);
  if (Array.isArray(value)) {
    if (value.length === 0) return "{}";
    const items = value.map((v, idx) => `${inner}[${idx + 1}] = ${serializeLua(v, indent + 1)},`);
    return `{\n${items.join("\n")}\n${pad}}`;
  }
  if (typeof value === "object") {
    const keys = Object.keys(value as object).filter((k) => (value as Record<string, unknown>)[k] !== undefined);
    if (keys.length === 0) return "{}";
    const items = keys.map(
      (k) => `${inner}${formatKey(k)} = ${serializeLua((value as Record<string, unknown>)[k], indent + 1)},`,
    );
    return `{\n${items.join("\n")}\n${pad}}`;
  }
  throw new TypeError(`Cannot serialize ${typeof value} to Lua`);
}

export function toLuaAssignment(name: string, value: unknown, header?: string): string {
  if (!IDENTIFIER.test(name)) throw new Error(`Invalid Lua global name: ${name}`);
  const comment = header ? header.split("\n").map((l) => `-- ${l}`).join("\n") + "\n" : "";
  return `${comment}${name} = ${serializeLua(value)}\n`;
}
